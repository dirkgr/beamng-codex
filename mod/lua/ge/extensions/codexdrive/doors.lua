-- Resolve installed doors from the vehicle, not a client-supplied controller path.
local M = {}

local function doorName(name)
  if type(name) ~= "string" or not name:match("^[%w_]+$") then return false end
  local lower = name:lower()
  for _, token in ipairs({"door", "hood", "trunk", "tailgate", "hatch", "liftgate", "boot", "bonnet"}) do
    if lower:find(token, 1, true) then return true end
  end
  return false
end

local function measure(obj, nodes, rows)
  local gap
  for _, row in pairs(rows or {}) do
    -- These controller tables can be raw header rows or already keyed.
    local first, second = row.cid1 or row[1], row.cid2 or row[2]
    if nodes[first] and nodes[second] then
      local a, b = obj:getNodePosition(nodes[first]), obj:getNodePosition(nodes[second])
      gap = math.max(gap or 0, (a - b):length())
    end
  end
  return gap
end

function M.run(obj, data)
  local v = core_vehicle_manager.getVehicleData(obj:getID()).vdata
  local nodes, gaps = {}, {}
  for _, node in pairs(v.nodes) do
    if node.name then nodes[node.name] = node.cid end
  end
  for _, c in pairs(v.controller or {}) do
    if c.fileName == "advancedCouplerControl" and doorName(c.name) then
      local rows = (v[c.name] or {}).couplerNodes or c.couplerNodes
      gaps[c.name] = measure(obj, nodes, rows)
    end
  end
  local result = {id = obj:getID(), model = obj:getJBeamFilename(), gaps = gaps}
  if not data.operation then return result end
  if not be:getPhysicsRunning() then error("Resume physics first", 0) end
  if not data.id or type(data.names) ~= "table" or #data.names == 0 then
    error("Specify a vehicle and installed door names", 0)
  end
  local method = ({open = "detachGroup", close = "tryAttachGroupImpulse"})[data.operation]
  if not method then error("Expected open or close", 0) end
  local seen, commands = {}, {}
  for _, name in ipairs(data.names) do
    if not gaps[name] or seen[name] then error("Unknown or duplicate door. Inspect door gaps first", 0) end
    seen[name] = true
    if (data.operation == "open" and gaps[name] < 0.15)
        or (data.operation == "close" and gaps[name] > 0.04) then
      table.insert(commands, string.format("controller.getControllerSafe(%q).%s()", name, method))
    end
  end
  if #commands > 0 then obj:queueLuaCommand(table.concat(commands, "\n")) end
  return result
end

return M
