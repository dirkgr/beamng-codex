-- Loaded T-Series at the start of the Hirochi finish straight.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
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
  parts.us_semi_cargobox_load = "us_semi_cargobox_cargo_load_box_10XL"
  for _, slot in ipairs({"FA","FB","FC","FD","A","B","RA","RB","RC","RD"}) do
    local key = "cargo_load_box_XL_" .. slot .. "_90deg"
    parts[key] = key
    cfg.vars["$box_" .. slot .. "_weight"] = 800
  end
  return cfg
end

local function inspect(veh)
  local bundle = core_vehicle_manager.getVehicleData(veh:getID())
  local v = bundle.vdata
  local mass, cargo, count = 0, 0, 0
  local fitted = {}
  local chosen = {}
  for _, name in pairs(bundle.chosenParts or {}) do chosen[name] = true end
  for _, n in pairs(v.nodes) do
    mass = mass + (n.nodeWeight or 0)
    if type(n.name) == "string" and n.name:match("^box_[FR]?[A-D]_6$") then
      count = count + 1
      cargo = cargo + n.nodeWeight - 1.7
    end
  end
  for _, part in ipairs({"us_semi_engine_V8", "us_semi_turbo_large_race", "us_semi_transmission_5A",
      "us_semi_converter_hi", "n2o_system", "n2o_bottle_20lb"}) do
    if chosen[part] or (v.activePartsData and v.activePartsData[part]) then table.insert(fitted, part) end
  end
  local distance = line - veh:getPosition()
  return {id = veh:getID(), model = veh:getJBeamFilename(), parts = fitted, boxes = count,
    distanceToLine = distance:length(),
    cargoKg = math.floor(cargo + 0.5), totalKg = math.floor(mass + 0.5),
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
