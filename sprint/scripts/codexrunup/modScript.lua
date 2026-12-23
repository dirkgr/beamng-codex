-- Loaded T-Series at the start of the Hirochi finish straight.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
local payload = require("codexdrive/payload")
if actions.sprintInstalled == 2 then return end
local base = actions.run
local line = vec3(-402.287415, 244.471298, 24.9909)
local dir = vec3(0.53326875, -0.845945954, 0):normalized()
local across = vec3(-dir.y, dir.x, 0)

local function build()
  local cfg = jsonReadFile("/vehicles/us_semi/t83s_cargobox.pc")
  local drag = jsonReadFile("/vehicles/us_semi/t83_drag.pc")
  local auto = jsonReadFile("/vehicles/us_semi/t84s_destroyer.pc")
  local parts = cfg.parts
  for _, key in ipairs({"us_semi_engine", "us_semi_engine_ecu_large", "us_semi_engine_internals_large",
      "us_semi_enginemounts_large", "us_semi_oilpan_large", "us_semi_turbo_large", "us_semi_exhaust",
      "us_semi_conv_exhauststack_L", "us_semi_conv_exhauststack_R", "n2o_system", "n2o_bottle", "n2o_shot"}) do
    parts[key] = drag.parts[key]
  end
  for _, key in ipairs({"us_semi_transmission", "us_semi_converter", "us_semi_conventional_shifter",
      "us_semi_differential_R_1", "us_semi_differential_R_2"}) do
    parts[key] = auto.parts[key]
  end
  cfg.vars["$n2o_power"] = drag.vars["$n2o_power"]
  cfg.vars["$n2o_rpm"] = drag.vars["$n2o_rpm"]
  payload.load(cfg, "us_semi", 8000)
  return cfg
end

local function inspect(veh)
  local bundle = core_vehicle_manager.getVehicleData(veh:getID())
  local v = bundle.vdata
  local load = payload.inspect(veh)
  local fitted = {}
  local chosen = {}
  for _, name in pairs(bundle.chosenParts or {}) do chosen[name] = true end
  for _, part in ipairs({"us_semi_engine_V8", "us_semi_turbo_large_race", "us_semi_transmission_5A",
      "us_semi_converter_hi", "n2o_system", "n2o_bottle_20lb"}) do
    if chosen[part] or (v.activePartsData and v.activePartsData[part]) then table.insert(fitted, part) end
  end
  local distance = line - veh:getPosition()
  return {id = veh:getID(), model = veh:getJBeamFilename(), parts = fitted, boxes = load.boxes,
    distanceToLine = distance:length(),
    cargoKg = load.kg, totalKg = load.totalKg,
    runup = distance:dot(dir), lateral = distance:dot(across),
    heading = veh:getDirectionVector():dot(dir), speed = veh:getVelocity():length()}
end

function actions.run(data)
  if data.action ~= "sprint" then return base(data) end
  base({action = "nearby", radius = 1})
  if getCurrentLevelIdentifier() ~= "hirochi_raceway" then error("Hirochi Raceway only", 0) end
  if not data.spawn then return inspect(getPlayerVehicle(0)) end
  local pos
  for _, dist in ipairs({180, 163, 146, 129}) do
    local spot = line - dir * dist + vec3(0, 0, 0.7)
    local clear = true
    for _, veh in ipairs(getAllVehicles()) do
      if veh:getActive() and (veh:getPosition() - spot):length() < 13 then clear = false end
    end
    if clear then pos = spot break end
  end
  if not pos then error("Run-up occupied", 0) end
  local truck = core_vehicles.spawnNewVehicle("us_semi", {config = build(), pos = pos,
    rot = quatFromDir(dir, vec3(0,0,1)), autoEnterVehicle = false, removeTraffic = false})
  if not truck then error("T-Series spawn failed", 0) end
  local result = inspect(truck)
  if result.boxes ~= 10 or result.cargoKg ~= 8000 then
    truck:delete()
    error("Unexpected truck load " .. jsonEncode(result), 0)
  end
  be:enterVehicle(0, truck)
  return result
end
actions.sprintInstalled = 2
