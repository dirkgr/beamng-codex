-- Inspect the rear swing doors on the last connected dry van.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
if actions.cargoInstalled then return end
local base = actions.run

local function camera(data)
  base({action = "nearby", radius = 1})
  local veh = getPlayerVehicle(0)
  local id = veh:getID()
  local mode = core_camera.getActiveCamName(0)
  local cam = core_camera.getCameraDataById(id)[mode]
  if data.distance ~= nil then
    local d = data.distance
    if type(d) ~= "number" or not (d >= 2 and d <= 120) then error("Expected 2-120 metres", 0) end
    if mode ~= "orbit" then
      core_camera.setByName(0, "orbit")
      mode = core_camera.getActiveCamName(0)
      cam = core_camera.getCameraDataById(id)[mode]
    end
    if mode ~= "orbit" or not cam then error("Orbit camera unavailable", 0) end
    if cam.camMaxDist and d > cam.camMaxDist then core_camera.setMaxDistance(id, d) end
    core_camera.setDistance(id, d)
  end
  return {mode = mode, distance = cam and cam.camDist,
    actual = (core_camera.getPosition() - veh:getPosition()):length()}
end

function actions.run(data)
  if data.action == "camera" then return camera(data) end
  if data.action ~= "doors" then return base(data) end
  local train = actions.run({action = "train"}).train
  local tail = train[#train]
  if #train < 2 or tail.model ~= "dryvan" or tail.id ~= data.tail then
    error("Expected the same connected dry van at the end of the train", 0)
  end
  local obj = getObjectByID(tail.id)
  local nodes = {}
  for _, n in pairs(core_vehicle_manager.getVehicleData(tail.id).vdata.nodes) do
    if n.name then nodes[n.name] = n.cid end
  end
  local function gap(side)
    local latch, frame = nodes["cd1" .. side], nodes["dh1" .. side]
    if not latch or not frame then error("Missing swing door or latch", 0) end
    return (obj:getNodePosition(latch) - obj:getNodePosition(frame)):length()
  end
  local result = {id = tail.id, left = gap("l"), right = gap("r")}
  if data.open == true then
    if not be:getPhysicsRunning() then error("Unpause physics first", 0) end
    obj:queueLuaCommand([[
      controller.getControllerSafe('cargoDoorRLCoupler').detachGroup()
      controller.getControllerSafe('cargoDoorRRCoupler').detachGroup()
    ]])
  end
  return result
end
actions.cargoInstalled = true
