-- Release an entire articulated train and spawn a stock box van with XL cargo.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
local payload = require("codexdrive/payload")
if actions.freightInstalled then return end
local base = actions.run
local released = {}

local function release()
  local train = actions.run({action = "train"}).train
  if #train < 2 then error("No connected trailers", 0) end
  if not be:getPhysicsRunning() then error("Resume physics first", 0) end
  local links = core_trailerRespawn.getTrailerData()
  local pending = {}
  for i = #train - 1, 1, -1 do
    local parent = train[i].id
    local tag = core_vehicles.vehsCouplerTags[parent][links[parent].node]
    if tag ~= "fifthwheel_v2" and tag ~= "pintle" then error("Unsupported coupling", 0) end
    table.insert(pending, {parent = parent, child = train[i+1].id, tag = tag})
  end
  released = pending
  for _, link in ipairs(released) do
    local veh = getObjectByID(link.parent)
    if link.tag == "pintle" then
      veh:queueLuaCommand('beamstate.detachCouplers("pintle", true)')
    else
      veh:queueLuaCommand("extensions.couplings.onBeamstateDetachCouplers()")
    end
  end
  return {requested = #released}
end

local function checkRelease()
  local remaining = 0
  for _, link in ipairs(released) do
    local linked = core_trailerRespawn.getTrailerData()[link.parent]
    if (core_vehicles.vehsCouplings[link.parent] or {})[link.child]
        or (linked and linked.trailerId == link.child) then remaining = remaining + 1 end
  end
  return {checked = #released, connected = remaining}
end

local function heavyVan(data)
  local player = getPlayerVehicle(0)
  if not data.spawn then return payload.inspect(player) end
  local ahead, right = data.ahead, data.right
  if type(ahead) ~= "number" or type(right) ~= "number" or math.abs(ahead) > 100 or
    math.abs(right) > 50 or ahead*ahead + right*right < 36 then error("Invalid van offset", 0) end
  local cfg = jsonReadFile("/vehicles/van/deliverytruck.pc")
  payload.load(cfg, "van", 4800)
  local dir, up = player:getDirectionVector(), player:getDirectionVectorUp()
  local van = core_vehicles.spawnNewVehicle("van", {
    config = cfg, autoEnterVehicle = false, removeTraffic = false,
    pos = player:getPosition() + dir * ahead + dir:cross(up) * right,
    rot = quatFromDir(dir, up)
  })
  if not van then error("Van spawn failed", 0) end
  local result = payload.inspect(van)
  if result.kg ~= 4800 or result.boxes ~= 6 then
    van:delete()
    error("Cargo verification failed: " .. jsonEncode(result), 0)
  end
  be:enterVehicle(0, van)
  return result
end

function actions.run(data)
  if data.action == "releaseTrain" or data.action == "checkRelease" or data.action == "heavyvan" then
    base({action = "nearby", radius = 1})
    if data.action == "releaseTrain" then return release() end
    if data.action == "checkRelease" then return checkRelease() end
    return heavyVan(data)
  end
  return base(data)
end
actions.freightInstalled = true
