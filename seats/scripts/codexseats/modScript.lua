-- Local split-screen. CLI seats are one-based, game player indices are zero-based.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
if actions.seatsInstalled then return end
local base = actions.run

local function occupied(id)
  for index = 0, 3 do
    local obj = getPlayerVehicle(index)
    if obj and obj:getID() == id then return true end
  end
end

local function available(status, id)
  for _, item in ipairs(status.objects) do
    if item.id == id and not occupied(id) then
      local obj = getObjectByID(id)
      if obj and obj:getActive() then return obj end
    end
  end
  error("Select an unoccupied gateway spawn", 0)
end

local function linked(id)
  local link = core_trailerRespawn.getTrailerData()[id]
  if link and (core_vehicles.vehsCouplings[id] or {})[link.trailerId] then return link.trailerId end
  return false
end

local function seat(data)
  base({action="nearby",radius=1})
  local index = data.player
  if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > 4 then error("Expected player 1-4",0) end
  local obj = getPlayerVehicle(index - 1)
  if not obj then error("No vehicle assigned to that seat",0) end
  if data.enter or data.hitch then
    local status = base({action="status"})
    local truck = available(status, data.enter or data.hitch)
    local id = truck:getID()
    if data.hitch then
      if not be:getPhysicsRunning() or not core_trailerRespawn.getEnabled() then error("Enable physics and trailer respawn",0) end
      local trailer = available(status, data.trailer)
      if id == data.trailer or next(core_vehicles.vehsCouplings[id] or {})
        or next(core_vehicles.vehsCouplings[data.trailer] or {}) then error("Select two uncoupled vehicles",0) end
      for node, tag in pairs(core_vehicles.vehsCouplerTags[id] or {}) do
        if tag == "fifthwheel_v2" then
          for other, spec in pairs(core_vehicles.vehsCouplerCache[data.trailer] or {}) do
            if spec.tag == tag then
              local offsets = core_vehicles.vehsCouplerOffset
              spawn.placeTrailer(id, offsets[id][node], data.trailer, offsets[data.trailer][other], tag)
              return {truck=id, attaching=data.trailer}
            end
          end
        end
      end
      error("No matching fifth wheel",0)
    end
    if data.trailer and linked(id) ~= data.trailer then error("Trailer not connected",0) end
    if data.previous ~= obj:getID() then error("Player changed vehicles",0) end
    be:enterVehicle(index - 1, truck)
    obj = getPlayerVehicle(index - 1)
  elseif data.check then
    obj = available(base({action="status"}), data.check)
  end
  local p = obj:getPosition()
  return {player=index, id=obj:getID(), model=obj:getJBeamFilename(), trailer=linked(obj:getID()),
    speed=obj:getVelocity():length(), pos={p.x,p.y,p.z}}
end

function actions.run(data)
  if data.action == "seat" then return seat(data) end
  if data.action == "clear" then
    for _, item in ipairs(base({action="status"}).objects) do
      if (not data.id or item.id == data.id) and occupied(item.id) and item.id ~= getPlayerVehicle(0):getID() then
        error("Another player is using a gateway spawn. Clear an unoccupied ID instead",0)
      end
    end
  end
  return base(data)
end
actions.seatsInstalled = true
