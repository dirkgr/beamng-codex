-- Stack stock round bales across the bed, with their axes across the van.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
if actions.hayInstalled then return end
local base = actions.run

local function bed(veh)
  local nodes = {}
  local origin = veh:getPosition()
  for _, node in pairs(core_vehicle_manager.getVehicleData(veh:getID()).vdata.nodes) do
    if node.name and node.name:match("^flo") then
      nodes[node.name] = origin + veh:getNodePosition(node.cid)
    end
  end
  local rear = nodes.flo1
  if not rear or not nodes.flo8 or not nodes.flo1l or not nodes.flo1r then
    error("Cannot identify the trailer floor", 0)
  end
  local forward = nodes.flo8 - rear
  if math.abs(forward:length() - 7.72) > 0.15 then error("Expected a 28 ft dry van", 0) end
  forward = forward:normalized()
  local up = forward:cross(nodes.flo1l - nodes.flo1r):normalized()
  local left = up:cross(forward):normalized()
  return rear, forward, left, up
end

local function hay(data)
  local train = actions.run({action = "train"}).train
  local tail = train[#train]
  if #train < 2 or tail.model ~= "dryvan" or tail.id ~= data.tail then
    error("Last trailer changed or missing", 0)
  end
  local rear, forward, left, up = bed(getObjectByID(tail.id))
  local inside = {}
  for _, obj in ipairs(getAllVehicles()) do
    if obj:getJBeamFilename() == "haybale" and obj:getActive() then
      local delta = obj:getPosition() + obj:getDirectionVectorUp() * 0.5505 - rear
      local x, y, z = delta:dot(left), delta:dot(forward), delta:dot(up)
      if math.abs(x) < 1.3 and y > -0.2 and y < 8.3 and z > 0 and z < 2.8 then
        table.insert(inside, {id = obj:getID(), left = x, forward = y, height = z})
      end
    end
  end
  if not data.load then return {tail = tail.id, count = #inside, bales = inside} end
  if #inside > 0 then error("Hay already inside, check the load", 0) end
  if tail.speed > 0.5 or train[1].speed > 0.5 then error("Stop the train to load", 0) end
  local doors = actions.run({action = "doors", tail = tail.id})
  if math.min(doors.left, doors.right) < 0.8 then error("Open both rear doors first", 0) end

  -- Place in the live floor frame before the next physics step. The round
  -- bale's reference node is at the centre of one circular end.
  local ids = {}
  for layer = 0, 1 do
    for row = 0, 5 - layer do
      for _, x in ipairs({-0.605, 0.605}) do
        local centre = rear + forward * (0.65 + (row + layer * 0.5) * 1.32)
          + left * x + up * (0.69 + layer * 1.16)
        local mat = MatrixF(true)
        mat:setColumn(0, -up)
        mat:setColumn(1, -forward)
        mat:setColumn(2, left)
        mat:setColumn(3, centre - left * 0.5505)
        local id = base({action = "spawn", model = "haybale", config = "round",
          ahead = -35, right = 0, count = 1, spacing = 2}).spawned[1]
        local bale = getObjectByID(id)
        bale:setTransform(mat)
        bale:queueLuaCommand("obj:requestReset(RESET_PHYSICS)")
        table.insert(ids, id)
      end
    end
  end
  return {tail = tail.id, spawned = ids}
end

function actions.run(data)
  if data.action == "hay" then return hay(data) end
  return base(data)
end
actions.hayInstalled = true
