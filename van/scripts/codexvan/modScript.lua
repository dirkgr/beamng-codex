-- H-Series cargo box swing doors and live cargo check.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
if actions.vanInstalled then return end
local base = actions.run

function actions.run(data)
  if data.action ~= "vandoors" then return base(data) end
  base({action = "nearby", radius = 1})
  local van = getPlayerVehicle(0)
  if van:getID() ~= data.id or van:getJBeamFilename() ~= "van" then
    error("Expected the same H-Series van", 0)
  end
  local nodes = {}
  for _, n in pairs(core_vehicle_manager.getVehicleData(data.id).vdata.nodes) do
    if n.name then nodes[n.name] = n end
  end
  local function pos(key)
    if not nodes[key] then error("No matching box van door or floor node", 0) end
    return van:getNodePosition(nodes[key].cid)
  end
  local rear = pos("cf1")
  local left = (pos("cf1l") - pos("cf1r")):normalized()
  local up = ((pos("cf4l") + pos("cf4r")) * 0.5 - rear):cross(left):normalized()
  local forward = left:cross(up)
  local count, kg = 0, 0
  for name, n in pairs(nodes) do
    if type(name) == "string" and name:match("^box_[A-F]_6$") then
      local offset = pos(name) - rear
      local depth, height = offset:dot(forward), offset:dot(up)
      if depth > 0 and depth < 4.45 and math.abs(offset:dot(left)) < 1.2
        and height > 0 and height < 2.3 then
        count = count + 1
        kg = kg + n.nodeWeight - 1.7
      end
    end
  end
  local result = {id = data.id, inside = count, kg = math.floor(kg + 0.5),
    left = (pos("cd6l") - pos("cd1l")):length(), right = (pos("cd6r") - pos("cd1r")):length()}
  if data.open == true then
    if not be:getPhysicsRunning() then error("Resume physics first", 0) end
    van:queueLuaCommand([[
      controller.getControllerSafe("cargoDoorRLCoupler").detachGroup()
      controller.getControllerSafe("cargoDoorRRCoupler").detachGroup()
    ]])
  end
  return result
end
actions.vanInstalled = true
