-- Hirochi's short, medium and full layouts share the hr_start checkpoint.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
if actions.circuitInstalled then return end
local base = actions.run
local line = vec3(-402.287415, 244.471298, 24.9909)
local along = vec3(0.53326875, -0.845945954, 0):normalized()
local across = vec3(-along.y, along.x, 0)
local last

local function section(pos)
  local delta = pos - line
  return {across = delta:dot(across), along = delta:dot(along), height = delta.z}
end

local function inspect(obj)
  local nodes = core_vehicle_manager.getVehicleData(obj:getID()).vdata.nodes
  local ends = {}
  for _, n in pairs(nodes) do
    if n.name == "flo1" or n.name == "flo8" then
      ends[n.name] = section(obj:getPosition() + obj:getNodePosition(n.cid))
    end
  end
  return {id = obj:getID(), front = ends.flo8, rear = ends.flo1, speed = obj:getVelocity():length()}
end

local function finish(data)
  base({action = "nearby", radius = 1})
  if getCurrentLevelIdentifier() ~= "hirochi_raceway" then error("Hirochi Raceway only", 0) end
  local existing = last and getObjectByID(last)
  if existing and existing:getJBeamFilename() == "dryvan" then
    local result = inspect(existing)
    if not data.place or (result.front and result.rear and
      math.abs(result.front.along + result.rear.along) < 8 and
      math.abs(result.front.across + result.rear.across) < 18) then return result end
  end
  if not data.place then return {placed = false} end
  for _, obj in ipairs(getAllVehicles()) do
    if obj:getActive() then
      local p = section(obj:getPosition())
      if math.abs(p.across) < 10 and math.abs(p.along) < 6 and math.abs(p.height) < 6 then
        error("Finish line occupied", 0)
      end
    end
  end
  -- Keep normal ownership for clear. Move the prop before the next physics step.
  last = base({action = "spawn", model = "dryvan", config = "53ft", ahead = -35,
    right = 0, count = 1, spacing = 3}).spawned[1]
  local obj = getObjectByID(last)
  -- The stock 53 ft van's floor midpoint is 1.29 m left and 2.235 m
  -- ahead of its reference node (flo14r). Put the wheels just above the road.
  local mat = MatrixF(true)
  mat:setColumn(0, along)
  mat:setColumn(1, across)
  mat:setColumn(2, vec3(0, 0, 1))
  mat:setColumn(3, line - along * 1.29 + across * 2.235 + vec3(0, 0, 1.18))
  obj:setTransform(mat)
  obj:queueLuaCommand("obj:requestReset(RESET_PHYSICS)")
  return {spawned = last}
end

function actions.run(data)
  if data.action == "finish" then return finish(data) end
  return base(data)
end
actions.circuitInstalled = true
