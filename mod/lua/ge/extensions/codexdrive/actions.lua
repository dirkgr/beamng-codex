-- Positions in metres. Heading is clockwise from world +Y.
local M = {}
local build = require("codexdrive/build")
local owned = {}
local loading = false
local function check(value, message)
  if not value then error(message, 0) end
  return value
end

local function number(x, lo, hi, integer)
  check(type(x) == "number" and x >= lo and x <= hi and (not integer or x % 1 == 0),
    "Expected " .. (integer and "integer" or "number") .. " in " .. lo .. ".." .. hi)
  return x
end

local function identifier(name)
  check(type(name) == "string" and #name <= 100 and name:match("^[%w_%.%- ]+$")
    and name:find("[%w_]") and not name:find("..", 1, true), "Expected a model or config key")
  return name
end

local function modelInfo(name)
  check(core_vehicles.getModelsData()[identifier(name)], "Unknown model")
  return core_vehicles.getModel(name)
end

local function info(veh)
  local p = veh:getPosition()
  local dir = veh:getDirectionVector()
  return {id = veh:getID(), model = veh:getJBeamFilename(),
    heading = math.deg(math.atan2(dir.x, dir.y)) % 360,
    pos = {p.x, p.y, p.z}, speed = veh:getVelocity():length()}
end

local function target(veh, id)
  if not id then return veh end
  local obj = getObjectByID(number(id, 1, 2147483647, true))
  check(obj and obj:getClassName() == "BeamNGVehicle" and obj:getActive(), "No active vehicle at that ID")
  return obj
end

local function trailerLink(id)
  return core_trailerRespawn and core_trailerRespawn.getTrailerData()[id]
end

local function hitches(id)
  local tags = {}
  for _, tag in pairs(core_vehicles.vehsCouplerTags[id] or {}) do
    if core_vehicles.couplerTagsOptions[tag] then table.insert(tags, tag) end
  end
  return tags
end

local function status(veh)
  local result = {mode = core_gamestate.state.state or "menu", objects = {},
    loading = loading, physicsRunning = be:getPhysicsRunning()}
  if getMissionFilename() ~= "" then result.level = getCurrentLevelIdentifier() end
  if veh then
    result.player = info(veh)
    result.hitches = hitches(veh:getID())
    local link = trailerLink(veh:getID())
    result.trailer = link and link.trailerId or false
  end
  if gameplay_traffic then
    result.traffic = {state = gameplay_traffic.getState(), active = gameplay_traffic.getTrafficAmount(true),
      total = gameplay_traffic.getTrafficAmount()}
  end
  for id in pairs(owned) do
    local obj = getObjectByID(id)
    if obj then table.insert(result.objects, info(obj)) end
  end
  return result
end

local function nearby(veh, data)
  local radius = number(data.radius, 1, 500)
  local found = {}
  local dir = veh:getDirectionVector()
  local right = dir:cross(veh:getDirectionVectorUp())
  for _, obj in ipairs(getAllVehicles()) do
    local delta = obj:getPosition() - veh:getPosition()
    if obj:getID() ~= veh:getID() and obj:getActive() and delta:length() <= radius then
      local item = info(obj)
      item.ahead, item.right = delta:dot(dir), delta:dot(right)
      item.owned = owned[item.id] == true
      table.insert(found, item)
    end
  end
  return {nearby = found}
end

local function spawnOne(data, pos, dir, up, config)
  modelInfo(data.model)
  if data.config then
    check(core_vehicles.getConfig(data.model, identifier(data.config)), "Unknown configuration")
  end
  local obj = check(core_vehicles.spawnNewVehicle(data.model, {
    config = config, autoEnterVehicle = false, removeTraffic = false,
    pos = pos,
    rot = quatFromDir(dir, up)
  }), "BeamNG could not spawn the requested model")
  owned[obj:getID()] = true
  return obj
end

local function frame(veh, data)
  if data.level then check(data.level == getCurrentLevelIdentifier(), "Wrong level") end
  local origin, forward, up
  if data.at then
    check(not data.anchor and not data.ahead and not data.right and not data.up and not data.yaw,
      "World coordinates cannot use relative offsets")
    check(type(data.at) == "table" and #data.at == 3, "Expected X Y Z")
    origin = vec3(number(data.at[1], -100000, 100000), number(data.at[2], -100000, 100000),
      number(data.at[3], -10000, 10000))
    forward, up = vec3(0,1,0), vec3(0,0,1)
  else
    check(not data.heading, "Use yaw for relative placement")
    local ref = target(veh, data.anchor)
    forward, up = ref:getDirectionVector(), ref:getDirectionVectorUp()
    origin = ref:getPosition() + forward * number(data.ahead or 20, -500, 500)
      + forward:cross(up) * number(data.right or 0, -500, 500) + up * number(data.up or 0, -100, 100)
  end
  local angle = math.rad(number(data.heading or data.yaw or 0, -360, 360))
  return origin, forward * math.cos(angle) + forward:cross(up) * math.sin(angle), up
end

local function place(veh, data)
  local count = number(data.count, 1, 12, true)
  local spacing = number(data.spacing, 0.5, 50)
  check(not data.enter or count == 1, "Enter only one vehicle")
  local origin, dir, up = frame(veh, data)
  local source = data.like and target(veh, data.like)
  local axis = data.along and dir or dir:cross(up)
  local ids, positions, objects = {}, {}, {}
  for i = 1, count do
    local offset = (i - (count + 1) / 2) * spacing
    positions[i] = origin + axis * offset
    check((positions[i] - veh:getPosition()):length() >= 3, "Keep spawns at least 3 m away")
  end
  local ok, err = pcall(function()
    for _, pos in ipairs(positions) do
      local config, expected = build.prepare(data, source)
      local obj = spawnOne(data, pos, dir, up, config)
      table.insert(ids, obj:getID())
      if expected then build.verify(obj, expected) end
      local state = info(obj)
      state.applied = expected
      table.insert(objects, state)
    end
  end)
  if not ok then
    for _, id in ipairs(ids) do
      owned[id] = nil
      local obj = getObjectByID(id)
      if obj then obj:delete() end
    end
    error(err, 0)
  end
  if data.enter then
    be:enterVehicle(0, getObjectByID(ids[1]))
    check(getPlayerVehicle(0):getID() == ids[1], "Check player switch to " .. ids[1])
  end
  return {spawned = ids, objects = objects}
end

local function attach(veh, data)
  local id = veh:getID()
  check(veh:getVelocity():length() < 0.5, "Stop the tow vehicle first")
  check(core_trailerRespawn and core_trailerRespawn.getEnabled(), "Enable trailer respawn first")
  check(not trailerLink(id), "Already towing a trailer")
  check(#hitches(id) > 0, "No hitch fitted on the current vehicle")
  local trailer
  if data.id then
    trailer = check(getObjectByID(number(data.id, 1, 2147483647, true)), "Trailer not found")
    check(trailer:getClassName() == "BeamNGVehicle" and trailer:getActive() and trailer:getID() ~= id
      and modelInfo(trailer:getJBeamFilename()).model.Type == "Trailer",
      "Select a trailer other than the player")
    check(not next(core_vehicles.vehsCouplings[data.id] or {}), "Trailer already coupled")
    check(trailer:getVelocity():length() < 0.5, "Stop the trailer first")
  else
    check(modelInfo(data.model).model.Type == "Trailer", "Expected a trailer model")
    local dir = veh:getDirectionVector()
    trailer = spawnOne(data, veh:getPosition() - dir * 12, dir, veh:getDirectionVectorUp(), data.config)
  end
  local tid = trailer:getID()
  -- The tow vehicle has a couplerTag, whereas the tongue has a passive tag.
  for node, tag in pairs(core_vehicles.vehsCouplerTags[id] or {}) do
    if core_vehicles.couplerTagsOptions[tag] then
      for other, spec in pairs(core_vehicles.vehsCouplerCache[tid] or {}) do
        if spec.tag == tag then
          local offsets = core_vehicles.vehsCouplerOffset
          spawn.placeTrailer(id, offsets[id][node], tid, offsets[tid][other], tag)
          return {attaching = tid, hitch = tag}
        end
      end
    end
  end
  if not data.id then trailer:delete() end
  error("No matching trailer coupling", 0)
end

local function clear(veh, data)
  local ids = {}
  if data.id then check(owned[data.id], "ID is not a gateway spawn") end
  for id in pairs(owned) do
    if not data.id or id == data.id then
      if id ~= veh:getID() and not next(core_vehicles.vehsCouplings[id] or {}) then
        table.insert(ids, id)
      elseif data.id then
        error("Switch vehicles or detach first", 0)
      end
    end
  end
  for _, id in ipairs(ids) do
    local obj = getObjectByID(id)
    if obj then obj:delete() end
    owned[id] = nil
  end
  return {removed = ids}
end

local function traffic(_, data)
  local count = number(data.count, 0, 20, true)
  local state = gameplay_traffic.getState()
  check(state == "off" or state == "on", "Traffic is still loading")
  if count == 0 then
    gameplay_traffic.deleteVehicles()
  else
    check(gameplay_traffic.setupTraffic(count, {activeAmount = count}), "Traffic setup failed")
  end
  return {requested = count}
end

local function detach(veh)
  local link = check(trailerLink(veh:getID()), "No trailer attached")
  local tag = core_vehicles.vehsCouplerTags[veh:getID()][link.node]
  check(tag == "tow_hitch" or tag == "gooseneck_hitch" or tag == "fifthwheel" or tag == "pintle",
    "Use the vehicle's manual release for this hitch")
  veh:queueLuaCommand(string.format('beamstate.detachCouplers("%s", true)', tag))
  return {detaching = link.trailerId}
end

local commands = {spawn = place, place = place, clear = clear, traffic = traffic, attach = attach,
  detach = detach, nearby = nearby}
function M.run(data)
  local veh = getPlayerVehicle(0)
  if data.action == "status" then return status(veh) end
  if data.action == "levels" then
    local levels = {}
    for _, level in ipairs(core_levels.getList()) do table.insert(levels, level.levelName) end
    return {levels = levels}
  end
  if data.action == "models" then
    return {models = tableKeysSorted(core_vehicles.getModelsData())}
  end
  if data.action == "configs" then
    local md = modelInfo(data.model)
    local keys = {}
    for _, cfg in pairs(md.configs) do table.insert(keys, cfg.key) end
    table.sort(keys)
    return {type = md.model.Type, configs = keys}
  end
  check(not multiplayer_vehicleSync and not (career_career and career_career.isActive()),
    "Single-player Freeroam only")
  check(not loading, "Map still loading")
  if data.action == "freeroam" then
    check(getMissionFilename() == "", "Return to the main menu first")
    local level = identifier(data.level)
    -- The fadeout hook can run inside startFreeroamByName before it returns.
    loading = true
    local ok, started = pcall(freeroam_freeroam.startFreeroamByName, level)
    if not ok or not started then
      loading = false
      error(ok and "Unknown level" or tostring(started), 0)
    end
    return {loading = data.level}
  end
  check(veh and core_gamestate.state.state == "freeroam", "Enter Freeroam with a vehicle first")
  if data.action == "parts" then return build.inspect(target(veh, data.id), data) end
  if data.action == "payload" then return require("codexdrive/payload").inspect(target(veh, data.id)) end
  if data.action == "door" then return require("codexdrive/doors").run(target(veh, data.id), data) end
  if data.action == "pause" or data.action == "resume" then
    be:setPhysicsRunning(data.action == "resume")
    return {physicsRunning = be:getPhysicsRunning()}
  end
  if data.action == "attach" or data.action == "detach" then
    check(be:getPhysicsRunning(), "Unpause physics for coupling")
  end
  local fn = check(commands[data.action], "Unknown command")
  return fn(veh, data)
end

function M.onFadeout()
  if loading then
    loading = false
    extensions.ui_router.navigate("play")
  end
end

function M.forget(id) owned[id] = nil end
function M.reset() owned, loading = {}, false end
return M
