-- Companion to codexdrive. Reuse its authenticated dispatch and spawn tracking.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
if actions.trainInstalled then return end
local base = actions.run

local function requireState(ok, message)
  if not ok then error(message, 0) end
  return ok
end

local function chain()
  -- Reuse the gateway's Freeroam and player checks.
  base({action = "nearby", radius = 1})
  local list, seen = {}, {}
  local id = getPlayerVehicle(0):getID()
  local links = requireState(core_trailerRespawn and core_trailerRespawn.getEnabled()
    and core_trailerRespawn.getTrailerData(), "Enable trailer respawn first")
  while id do
    requireState(not seen[id], "Circular trailer connection")
    seen[id] = true
    local obj = requireState(getObjectByID(id), "Trailer no longer present")
    local rear = {}
    for node, tag in pairs(core_vehicles.vehsCouplerTags[id] or {}) do
      if tag == "pintle" or tag == "fifthwheel_v2" then rear[tag] = node end
    end
    table.insert(list, {id = id, model = obj:getJBeamFilename(), hitches = rear,
      speed = obj:getVelocity():length()})
    if not links[id] then break end
    local child = links[id].trailerId
    requireState((core_vehicles.vehsCouplings[id] or {})[child], "Coupling not confirmed")
    id = child
  end
  return list
end

local function extend(data)
  local list = chain()
  local tail = list[#list]
  requireState(tail.id == data.tail, "Train changed, check train again")
  requireState(#list < 8, "Maximum train length reached")
  requireState(be:getPhysicsRunning(), "Unpause physics first")
  for _, unit in ipairs(list) do
    requireState(unit.speed < 0.5, "Stop the whole train first")
  end
  local tag, model, config
  if tail.hitches.pintle then
    tag, model, config = "pintle", "dolly", "double"
  else
    tag, model, config = "fifthwheel_v2", "dryvan", "28ft"
  end
  local node = requireState(tail.hitches[tag], "No compatible rear hitch on " .. tail.model)
  for other in pairs(core_vehicles.vehsCouplings[tail.id] or {}) do
    requireState(#list > 1 and other == list[#list - 1].id, "Tail already coupled")
  end
  local rear = getObjectByID(tail.id)
  local distance = (rear:getPosition() - getPlayerVehicle(0):getPosition()):length()
  local id = base({action = "spawn", model = model, config = config, count = 1,
    ahead = -distance - 18, right = 0, spacing = 3}).spawned[1]
  for other, spec in pairs(core_vehicles.vehsCouplerCache[id] or {}) do
    if spec.tag == tag then
      local offsets = core_vehicles.vehsCouplerOffset
      spawn.placeTrailer(tail.id, offsets[tail.id][node], id, offsets[id][other], tag)
      return {attaching = id, parent = tail.id, hitch = tag}
    end
  end
  base({action = "clear", id = id})
  error("Missing coupling on " .. model, 0)
end

function actions.run(data)
  if data.action == "train" then return {train = chain()} end
  if data.action == "extend" then return extend(data) end
  return base(data)
end
actions.trainInstalled = true
log("I", "codexroadtrain", "Road train commands ready")
