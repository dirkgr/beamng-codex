-- Attach a fresh trailer to an existing split-screen tractor without changing seats.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
if actions.hitchInstalled then return end
local base = actions.run

function actions.run(data)
  if data.action ~= "seatHitch" then return base(data) end
  local seat = base({action="seat", player=data.player})
  local id = seat.id
  if id ~= data.truck or seat.trailer or next(core_vehicles.vehsCouplings[id] or {}) then
    error("Check seat and existing couplings",0)
  end
  if not be:getPhysicsRunning() or not core_trailerRespawn.getEnabled() or seat.speed >= 0.5 then
    error("Stop the tractor with physics and trailer respawn enabled",0)
  end
  local hitch
  for node, tag in pairs(core_vehicles.vehsCouplerTags[id] or {}) do
    if tag == "fifthwheel_v2" then hitch = node end
  end
  if not hitch then error("No modern fifth wheel",0) end
  local truck = getObjectByID(id)
  local dir = truck:getDirectionVector()
  for _, other in ipairs(getAllVehicles()) do
    if other:getActive() and other:getID() ~= id then
      local offset = other:getPosition() - truck:getPosition()
      local behind = -offset:dot(dir)
      if behind > 1 and behind < 21 and (offset + dir * behind):length() < 3.5 then
        error("Clear the space behind the truck first",0)
      end
    end
  end
  local trailer = base({action="place", anchor=id, model=data.model, config=data.config,
    ahead=-26, count=1, spacing=3}).spawned[1]
  for node, spec in pairs(core_vehicles.vehsCouplerCache[trailer] or {}) do
    if spec.tag == "fifthwheel_v2" then
      local offsets = core_vehicles.vehsCouplerOffset
      spawn.placeTrailer(id, offsets[id][hitch], trailer, offsets[trailer][node], spec.tag)
      return {attaching=trailer}
    end
  end
  base({action="clear", id=trailer})
  error("No matching fifth-wheel pin",0)
end
actions.hitchInstalled = true
