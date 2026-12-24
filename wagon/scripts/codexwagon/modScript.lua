-- Split-screen operations only affect the selected player's camera and train.
if not FS:fileExists("/lua/ge/extensions/codexdrive/actions.lua") then return end
local actions = require("codexdrive/actions")
if actions.wagonInstalled then return end
local base = actions.run
local function check(x, msg)
  if not x then error(msg, 0) end
  return x
end

local function view(obj, index, scale)
  local id = obj:getID()
  local context = core_camera.getContextIdForPlayer(index)
  local cams = check(core_camera.getCameraDataById(id, context), "Player camera missing")
  local cam = check(cams.orbit, "Orbit unavailable")
  local old = cam.camDist
  if scale then
    check(type(scale) == "number" and scale > 0 and old*scale >= 2 and old*scale <= 120, "Expected 2-120 m")
    if core_camera.getActiveCamName(index) ~= "orbit" then core_camera.setByName(index, "orbit") end
    if cam.camMaxDist and old*scale > cam.camMaxDist then cam:setMaxDistance(old*scale) end
    cam:setDistance(old*scale)
  end
  return {id=id, previous=old, distance=cam.camDist, mode=core_camera.getActiveCamName(index), context=context}
end

-- Follow confirmed connections only. Check the seat, camera and hitch in the
-- same frame as the change so a player switching vehicles keeps their view.
local function fitView(truck, index, expected)
  local id, seen = truck:getID(), {}
  local total, trailers = 0, 0
  local links = core_trailerRespawn.getTrailerData()
  local parent = id
  while links[parent] do
    local child = links[parent].trailerId
    check(child ~= id and not seen[child], "Circular train")
    check((core_vehicles.vehsCouplings[parent] or {})[child], "Unconfirmed hitch")
    local unit = check(getObjectByID(child), "Missing trailer")
    local length = unit:getSpawnWorldOOBB():getHalfExtents().y * 2
    check(length > 0 and length < 100, "Invalid trailer length")
    total = total + length
    if unit:getJBeamFilename() ~= "dolly" then trailers = trailers + 1 end
    seen[child], parent = true, child
  end
  check(not expected or seen[expected], "Trailer or player changed")
  local mode = core_camera.getActiveCamName(index)
  local result = {id=id, mode=mode, length=total, changed=false}
  -- Allow a little variation between nominal 40 ft and the physical body.
  if trailers == 0 or (trailers == 1 and total < 12) or mode ~= "orbit" then return result end
  local ctx = core_camera.getContextIdForPlayer(index)
  local cams = check(core_camera.getCameraDataById(id, ctx), "Player camera missing")
  local cam = check(cams.orbit, "Orbit unavailable")
  local distance = math.min(120, math.ceil(total + 10))
  result.previous, result.distance = cam.camDist, cam.camDist
  if cam.camDist < distance then
    if cam.camMaxDist and cam.camMaxDist < distance then cam:setMaxDistance(distance) end
    cam:setDistance(distance)
    result.distance, result.changed = distance, true
  end
  return result
end

local function bed(obj)
  local nodes = {}
  for _, n in pairs(core_vehicle_manager.getVehicleData(obj:getID()).vdata.nodes) do
    if n.name and n.name:match("^flo") then nodes[n.name] = obj:getPosition()+obj:getNodePosition(n.cid) end
  end
  local rear = check(nodes.flo1,"Missing floor")
  local axis = nodes.flo8-rear
  local dir = axis:normalized()
  local up = dir:cross(nodes.flo1l-nodes.flo1r):normalized()
  local left = up:cross(dir):normalized()
  local count = 0
  for _, bale in ipairs(getAllVehicles()) do
    if bale:getActive() and bale:getJBeamFilename()=="haybale" then
      local d = bale:getPosition()+bale:getDirectionVectorUp()*0.5505-rear
      if math.abs(d:dot(left))<1.3 and d:dot(dir)>-0.2 and d:dot(dir)<axis:length()+0.4
        and d:dot(up)>0 and d:dot(up)<2.8 then count=count+1 end
    end
  end
  return {count=count, length=axis:length()}, rear, dir, left, up
end

local function chain(truck)
  local list, seen, obj = {}, {}, truck
  while obj do
    local id = obj:getID()
    check(not seen[id], "Circular train")
    seen[id] = true
    local state = {id=id, model=obj:getJBeamFilename(), speed=obj:getVelocity():length()}
    if state.model == "dryvan" then state.bed = bed(obj) end
    for _, tag in pairs(core_vehicles.vehsCouplerTags[id] or {}) do
      if tag == "pintle" then state.pintle = true end
    end
    table.insert(list,state)
    local link = core_trailerRespawn.getTrailerData()[id]
    if not link or not (core_vehicles.vehsCouplings[id] or {})[link.trailerId] then break end
    obj=getObjectByID(link.trailerId)
  end
  return list
end

local function create(anchor, model, config, distance, upgrade)
  local result = base({action="place", anchor=anchor, model=model, config=config, ahead=-distance,
    count=1, spacing=3, like=upgrade and anchor or nil,
    parts=upgrade and {dryvan_pintlehitch="dryvan_pintlehitch"} or nil})
  return getObjectByID(result.spawned[1])
end

local function load(obj)
  local info, rear, dir, left, up = bed(obj)
  check(info.count==0 and info.length>7, "Check existing hay or floor length")
  check(base({action="payload",id=obj:getID()}).boxes==0, "Existing box cargo")
  -- One low layer with enough space for the doors to swing and bales to roll.
  local rows = info.length > 12 and 6 or 5
  local ids = {}
  for row=0,rows-1 do
    for _, x in ipairs({-0.605,0.605}) do
      local centre=rear+dir*(1.05+row*1.32)+left*x+up*0.69
      local mat=MatrixF(true)
      mat:setColumn(0,-up)
      mat:setColumn(1,-dir)
      mat:setColumn(2,left)
      mat:setColumn(3,centre-left*0.5505)
      local bale=create(obj:getID(),"haybale","round",40)
      bale:setTransform(mat)
      bale:queueLuaCommand("obj:requestReset(RESET_PHYSICS)")
      table.insert(ids,bale:getID())
    end
  end
  return {trailer=obj:getID(), spawned=ids}
end

local function nodeFor(id, wanted)
  for node, tag in pairs(core_vehicles.vehsCouplerTags[id] or {}) do
    if tag==wanted then return node end
  end
end

local function extend(list)
  local tail = list[#list]
  local upgrade = tail.model=="dryvan" and not tail.pintle
  local dolly = tail.pintle
  local tag = dolly and "pintle" or "fifthwheel_v2"
  local parent = upgrade and list[#list-1] or tail
  if upgrade then
    check(#list==2 and tail.bed.count==0 and base({action="payload",id=tail.id}).boxes==0,
      "Fit a rear hitch before loading")
    local owned = false
    for _, item in ipairs(base({action="status"}).objects) do if item.id==tail.id then owned=true end end
    check(owned, "Only upgrade an empty gateway trailer")
    for i=0,3 do check(be:getPlayerVehicleID(i)~=tail.id,"Trailer occupied") end
  end
  local node = check(nodeFor(parent.id,tag), "Missing tow hitch")
  local child
  if upgrade then child=create(tail.id,"dryvan",nil,35,true)
  elseif dolly then child=create(tail.id,"dolly","double",20)
  else child=create(tail.id,"dryvan","28ft",24) end
  local id=child:getID()
  for other, spec in pairs(core_vehicles.vehsCouplerCache[id] or {}) do
    if spec.tag==tag and (not upgrade or nodeFor(id,"pintle")) then
      local offsets=core_vehicles.vehsCouplerOffset
      local a,b=offsets[parent.id][node],offsets[id][other]
      check(a and b,"Missing coupling geometry")
      if upgrade then getObjectByID(tail.id):delete() end
      spawn.placeTrailer(parent.id,a,id,b,tag)
      return {attaching=id, parent=parent.id}
    end
  end
  child:delete()
  error("No matching coupling",0)
end

function actions.run(data)
  if data.action~="wagon" and data.action~="view" and data.action~="fitView" then return base(data) end
  base({action="nearby",radius=1})
  check(type(data.player)=="number" and data.player%1==0 and data.player>=1 and data.player<=4,"Expected player 1-4")
  local truck=check(getPlayerVehicle(data.player-1),"Missing player")
  if data.action=="fitView" then return fitView(truck,data.player-1,data.trailer) end
  if data.action=="view" then return view(truck,data.player-1,data.scale) end
  local list=chain(truck)
  if not data.add and not data.load then return {train=list} end
  check(be:getPhysicsRunning() and core_trailerRespawn.getEnabled(),"Enable physics and trailer respawn")
  for _, unit in ipairs(list) do check(unit.speed<0.6,"Stop the train first") end
  if data.load then
    for _, unit in ipairs(list) do
      if unit.id==data.load and unit.bed then return load(getObjectByID(unit.id)) end
    end
    error("Trailer not in this train",0)
  end
  check(#list<8 and list[#list].id==data.tail,"Check the train tail")
  return extend(list)
end
actions.wagonInstalled=true
