-- Load a car via the stock 48 ft ramp. Never reset or reposition the tractor.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
if actions.carrierInstalled then return end
local base = actions.run
local function check(x, msg)
  if not x then error(msg,0) end
  return x
end

local function ramp(obj)
  local pos = obj:getPosition()
  local n = {}
  for _, node in pairs(core_vehicle_manager.getVehicleData(obj:getID()).vdata.nodes) do
    if node.name then n[node.name] = pos + obj:getNodePosition(node.cid) end
  end
  check(n.ce1l and n.ce1r and n.cd3 and n.cl1ll and n.cd1ll,"No loading ramp fitted")
  local endPos = (n.ce1l+n.ce1r)*0.5
  local delta = endPos-n.cd3
  local dir = obj:getDirectionVector()
  local function height(p)
    return castRayStatic(p+vec3(0,0,0.5),vec3(0,0,-1),10)-0.5
  end
  return {id=obj:getID(), reach=-delta:dot(dir), tipHeight=height(endPos),
    leftHeight=height(n.ce1ll), rightHeight=height(n.ce1rr),
    gap=(n.cl1ll-n.cd1ll):length(), tip={endPos.x,endPos.y,endPos.z},
    heading=math.deg(math.atan2(dir.x,dir.y))%360}
end

local function swap(truck, data, seat)
  local tid = truck:getID()
  check(tid==data.truck and seat.trailer==data.replace[1],"Check the current first trailer")
  local owned, remove, bales = {}, {}, {}
  for _, item in ipairs(base({action="status"}).objects) do owned[item.id]=item.model end
  for _, id in ipairs(data.replace) do
    check((owned[id]=="dryvan" or owned[id]=="dolly") and not remove[id],"Expected unique gateway trailers")
    remove[id]=true
  end
  local origin, dir = truck:getPosition(), truck:getDirectionVector()
  local function inLane(obj)
    local offset = obj:getPosition()-origin
    local back = -offset:dot(dir)
    return back>3 and back<27 and (offset+dir*back):length()<4
  end
  for i=0,3 do
    local obj=getPlayerVehicle(i)
    if obj and obj:getID()~=tid then
      check(not remove[obj:getID()] and not inLane(obj),"Other player in the loading area")
    end
  end
  for id in pairs(remove) do
    local old=getObjectByID(id)
    check((old:getPosition()-origin):length()<65, "Old trailer too far from tow vehicle")
    for other in pairs(core_vehicles.vehsCouplings[id] or {}) do
      check(other==tid or remove[other],"Another vehicle is coupled")
    end
  end
  for id, model in pairs(owned) do
    if model=="haybale" then
      local bale=getObjectByID(id)
      local inside=inLane(bale)
      for old in pairs(remove) do
        if (bale:getPosition()-getObjectByID(old):getPosition()):length()<11 then inside=true end
      end
      if inside then table.insert(bales,id) end
    end
  end
  local hitch
  for node, tag in pairs(core_vehicles.vehsCouplerTags[tid] or {}) do
    if tag=="fifthwheel_v2" then hitch=node end
  end
  check(hitch,"Need a modern fifth wheel")
  local id=base({action="place",model="dryvan",config="48ft_loadingramp",
    anchor=tid,ahead=-50,count=1,spacing=3}).spawned[1]
  local obj=getObjectByID(id)
  local pin
  for node, spec in pairs(core_vehicles.vehsCouplerCache[id] or {}) do
    if spec.tag=="fifthwheel_v2" then pin=node end
  end
  local offsets=core_vehicles.vehsCouplerOffset
  local a,b=offsets[tid][hitch],offsets[id][pin]
  if not a or not b or not pcall(ramp,obj) then
    obj:delete()
    error("Unable to validate the new trailer",0)
  end
  for _, bale in ipairs(bales) do base({action="clear",id=bale}) end
  for i=#data.replace,1,-1 do getObjectByID(data.replace[i]):delete() end
  spawn.placeTrailer(tid,a,id,b,"fifthwheel_v2")
  return {attaching=id}
end

function actions.run(data)
  if data.action~="carrier" then return base(data) end
  local seat=base({action="seat",player=data.player})
  local obj=check(getObjectByID(check(seat.trailer,"No coupled trailer")),"Missing trailer")
  if data.operation~="inspect" then
    check(be:getPhysicsRunning() and seat.speed<0.6 and obj:getVelocity():length()<0.7,"Stop the truck first")
  end
  if data.replace then return swap(getObjectByID(seat.id),data,seat) end
  local state=ramp(obj)
  if data.operation=="lower" then
    obj:queueLuaCommand("electrics.values.doorR=1; beamstate.detachCouplers('ramp_latch'); electrics.values.ramp=1")
  elseif data.operation=="raise" then
    obj:queueLuaCommand("electrics.values.ramp=0; electrics.values.doorR=0")
  end
  return state
end
actions.carrierInstalled=true
