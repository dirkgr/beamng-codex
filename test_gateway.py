"""Optional LuaJIT tests. Install lupa in a development venv, never in the game."""
import unittest
from pathlib import Path

try:
    from lupa.luajit21 import LuaRuntime, LuaError
except ImportError:
    LuaRuntime = None


@unittest.skipUnless(LuaRuntime, "install lupa for offline gateway tests")
class GatewayTests(unittest.TestCase):
    def setUp(self):
        self.lua = LuaRuntime()
        root = Path(__file__).resolve().parent.as_posix()
        self.lua.globals().root = root
        self.lua.execute("""
            package.path = root .. "/mod/lua/ge/extensions/?.lua;" .. package.path
            local vec = {}
            vec.__index = vec
            function vec3(x,y,z) return setmetatable({x=x,y=y,z=z}, vec) end
            function vec.__add(a,b) return vec3(a.x+b.x, a.y+b.y, a.z+b.z) end
            function vec.__sub(a,b) return vec3(a.x-b.x, a.y-b.y, a.z-b.z) end
            function vec.__mul(a,k) return vec3(a.x*k,a.y*k,a.z*k) end
            function vec:length() return math.sqrt(self.x^2 + self.y^2 + self.z^2) end
            function vec:cross(b)
              return vec3(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x)
            end
            function quatFromDir(dir,up) return dir end
            function getCurrentLevelIdentifier() return "test" end
            function getMissionFilename() return "test" end
            core_gamestate = {state={state="freeroam"}}
            be = {getPhysicsRunning=function() return true end,
                  enterVehicle=function(_,_,obj) player=obj end}
            fleet = {}
            function getAllVehicles() return fleet end
            local function create(model,opts)
              local id = #fleet+1
              local obj = {
                getID=function() return id end, getClassName=function() return "BeamNGVehicle" end,
                getActive=function() return true end, getPosition=function() return opts.pos end,
                getDirectionVector=function() return opts.rot end,
                getDirectionVectorUp=function() return vec3(0,0,1) end,
                getJBeamFilename=function() return model end,
                getVelocity=function() return vec3(0,0,0) end,
                delete=function() fleet[id]=nil end,
                queueLuaCommand=function(_,cmd) lastCommand=cmd end,
                config=opts.config
              }
              fleet[id]=obj
              if opts.autoEnterVehicle then player=obj end
              return obj
            end
            player=create("van",{pos=vec3(1,2,3),rot=vec3(0,1,0)})
            function getPlayerVehicle() return player end
            function getObjectByID(id) return fleet[id] end
            core_vehicles={spawnNewVehicle=create,vehsCouplings={},vehsCouplerTags={},
              getModelsData=function() return {van=true,dryvan=true,us_semi=true} end,
              getConfig=function() return true end, getModel=function() return {} end}
            bundle = {vdata={nodes={}},config={}}
            core_vehicle_manager = {getVehicleData=function() return bundle end}
            actions=require("codexdrive/actions")
        """)

    def run_lua(self, action="spawn", **kwargs):
        if action == "spawn":
            kwargs = {"model": "van", "count": 1, "spacing": 3, **kwargs}
        return self.lua.globals().actions.run(self.lua.table_from(
            dict(action=action, **kwargs), recursive=True))

    def setup_camera(self):
        self.lua.execute("""
            FS={fileExists=function() return true end}
            dofile(root.."/wagon/scripts/codexwagon/modScript.lua")
            function getPlayerVehicle(i) return fleet[i+1] end
            core_vehicles.spawnNewVehicle("us_semi",{pos=vec3(10,0,0)})
            function connect(parent, length, model)
              local obj=core_vehicles.spawnNewVehicle(model,{pos=vec3(20,0,0)})
              obj.getSpawnWorldOOBB=function()
                return {getHalfExtents=function() return vec3(1,length/2,2) end}
              end
              links[parent]={trailerId=obj:getID()}
              core_vehicles.vehsCouplings[parent]={[obj:getID()]=true}
            end
            links={}
            core_trailerRespawn={getTrailerData=function() return links end}
            mode="orbit"
            cam={camDist=9.5,camMaxDist=15,
                 setMaxDistance=function(self,d) self.camMaxDist=d end,
                 setDistance=function(self,d) self.camDist=math.min(d,self.camMaxDist) end}
            core_camera={getActiveCamName=function(i) assert(i==1) return mode end,
              getContextIdForPlayer=function(i) assert(i==1) return "splitscreen1" end,
              getCameraDataById=function(id,ctx)
                assert(id==2 and ctx=="splitscreen1")
                return {orbit=cam}
              end}
        """)

    def test_fit_only_widens_selected_camera_once(self):
        self.setup_camera()
        self.lua.execute('connect(2,40*0.3048,"dryvan")')
        state = self.run_lua("fitView", player=2, trailer=3)
        self.assertTrue(state.changed)
        self.assertEqual(self.lua.eval("cam.camDist"), 23)
        self.assertFalse(self.run_lua("fitView", player=2, trailer=3).changed)
        self.lua.execute("cam.camDist=40")
        self.assertFalse(self.run_lua("fitView", player=2).changed)
        self.assertEqual(self.lua.eval("cam.camDist"), 40)

    def test_fit_skips_short_unhitched_and_non_orbit_views(self):
        self.setup_camera()
        self.assertFalse(self.run_lua("fitView", player=2).changed)
        self.lua.execute('connect(2,8.5,"dryvan")')
        self.assertFalse(self.run_lua("fitView", player=2, trailer=3).changed)
        self.lua.execute('connect(3,3,"dolly"); connect(4,8.5,"dryvan"); mode="driver"')
        self.assertFalse(self.run_lua("fitView", player=2, trailer=5).changed)
        self.assertEqual(self.lua.eval("cam.camDist"), 9.5)
        self.lua.execute('mode="orbit"')
        self.assertEqual(self.run_lua("fitView", player=2, trailer=5).distance, 30)

    def test_camera_rejects_changed_or_unverified_hitches(self):
        self.setup_camera()
        self.lua.execute('connect(2,16,"flatbed")')
        with self.assertRaisesRegex(LuaError, "Trailer or player changed"):
            self.run_lua("fitView", player=2, trailer=4)
        self.lua.execute("core_vehicles.vehsCouplings[2]={}")
        with self.assertRaisesRegex(LuaError, "Unconfirmed hitch"):
            self.run_lua("fitView", player=2, trailer=3)
        self.assertEqual(self.lua.eval("cam.camDist"), 9.5)

    def test_world_row_and_anchor(self):
        row = self.run_lua(at=[30, 40, 9], heading=90, count=3, along=True, level="test")
        self.assertEqual(list(row.spawned.values()), [2, 3, 4])
        self.assertAlmostEqual(row.objects[1].pos[1], 27)
        p = self.run_lua(anchor=3, ahead=5, right=7, up=1, yaw=-90).objects[1]
        self.assertAlmostEqual(p.heading, 0)
        self.assertEqual(list(p.pos.values()), [35, 33, 10])
        self.assertEqual(self.run_lua("clear", id=3).removed[1], 3)

    def test_preflight_entire_row(self):
        for opts in [dict(level="wrong"), dict(anchor=70), dict(at=[1, 2, 3]),
                     dict(at=[0, 0, 1], ahead=4), dict(ahead=0, right=6, count=5)]:
            with self.assertRaises(LuaError):
                self.run_lua(**opts)
        self.assertEqual(self.lua.eval("#fleet"), 1)

    def test_stock_copy_override_and_live_parts_tree(self):
        self.lua.execute("""
            function jsonReadFile(path)
              if path == "/vehicles/van/base.pc" then return {parts={motor="small"}} end
              if path == "/vehicles/van/race.pc" then return {parts={motor="big"}} end
            end
            bundle.config.partsTree={children={motor={chosenPartName="big",
              children={turbo={chosenPartName="race"},exhaust={chosenPartName=""}}}}}
            bundle.vdata.variables={["$boost"]={val=12,min=3,max=20}}
        """)
        self.assertEqual(self.run_lua("parts", model="van", config="base").parts.motor, "small")
        row = self.run_lua(config="base", copy=[dict(config="race", slots=["motor"])],
                           parts={"turbo": "race", "exhaust": ""}, vars={"$boost": 12}, enter=True)
        self.assertEqual(self.lua.eval("player.config.parts.motor"), "big")
        self.assertEqual(self.lua.eval("player.config.vars['$boost']"), 12)
        state = self.run_lua("parts", id=row.spawned[1])
        self.assertEqual(state.parts.turbo, "race")
        self.assertEqual(state.vars["$boost"].max, 20)

    def test_invalid_build_never_switches_or_leaves_a_spawn(self):
        self.lua.execute("function jsonReadFile(path) return {parts={}} end")
        for opts in [dict(parts={"engine": "wrong"}), dict(vars={"$boost": 50}),
                     dict(copy=[dict(config="../bad", slots=["motor"])]),
                     dict(parts={"engine": "../path"})]:
            with self.assertRaises(LuaError):
                self.run_lua(config="base", enter=True, **opts)
            self.assertTrue(self.lua.eval("player==fleet[1] and #fleet==1"))

    def test_live_base_is_independent_and_supports_decimal_part_names(self):
        self.lua.execute("""
          bundle.config.partsTree={children={
            van_engine={chosenPartName="van_engine_v8_4.5"},
            a={id="wheel",path="/a/wheel",chosenPartName="left"},
            b={id="wheel",path="/b/wheel",chosenPartName="right"}}}
          bundle.vdata.variables={["$boost"]={val=8}}
          bundle.vdata.nodes={{name="box_A_6",nodeWeight=5,partOrigin="cargo_load_box_L_A"}}
        """)
        self.assertEqual(self.run_lua("payload").boxes, 0)
        row = self.run_lua(like=1, parts={"van_engine": "van_engine_v8_4.5"})
        self.assertEqual(row.objects[1].applied.source, 1)
        self.assertEqual(self.lua.eval("fleet[2].config.parts['/b/wheel']"), "right")
        self.assertEqual(self.lua.eval("fleet[2].config.vars['$boost']"), 8)
        with self.assertRaises(LuaError):
            self.run_lua(model="dryvan", like=1)

    def test_xl_distribution_and_load_readback(self):
        self.lua.execute("""
          function jsonReadFile(path)
            return {parts={dryvan=path:match("dryvan/(%w+).pc") and "dryvan_"..path:match("dryvan/(%w+).pc")}}
          end
          local original=core_vehicles.spawnNewVehicle
          function core_vehicles.spawnNewVehicle(model, opts)
            bundle.vdata.nodes={}
            for name, value in pairs(opts.config.vars) do
              local id=name:match("^%$box_(%u+)_weight$")
              assert(opts.config.parts["cargo_load_box_XL_"..id.."_90deg"])
              table.insert(bundle.vdata.nodes,{name="box_"..id.."_6",nodeWeight=value+1.7})
            end
            return original(model,opts)
          end
        """)
        for model, cfg, count in [("van", "deliverytruck", 6), ("us_semi", "t83s_cargobox", 10),
                                  ("dryvan", "28ft", 6), ("dryvan", "48ft", 8), ("dryvan", "53ft", 8)]:
            kg = count * 800 - 1
            row = self.run_lua(model=model, config=cfg, payload=kg)
            self.assertEqual(row.objects[1].applied.payload.boxes, count)
            self.assertEqual(self.run_lua("payload", id=row.spawned[1]).kg, kg)
            with self.assertRaises(LuaError):
                self.run_lua(model=model, config=cfg, payload=kg + 2)

    def test_reject_missing_or_conflicting_loads(self):
        self.lua.execute("function jsonReadFile(path) return {parts={}} end")
        for opts in [{}, {"vars": {"$box_A_weight": 9}}, {"payload": 0}]:
            with self.assertRaises(LuaError):
                self.run_lua(**dict(dict(config="base", payload=960), **opts))
        self.assertEqual(self.lua.eval("#fleet"), 1)

    def test_door_discovery_and_validated_commands(self):
        self.lua.execute("""
          local v = bundle.vdata
          v.nodes={{name="a",cid=0},{name="b",cid=1}}
          function player:getNodePosition(i) return vec3(i*gap,0,0) end
          gap=0
          v.controller={{name="door_FL_coupler",fileName="advancedCouplerControl"},
                        {name="towCoupler",fileName="advancedCouplerControl"}}
          v.door_FL_coupler={couplerNodes={{"cid1","cid2"},{"a","b"}}}
          v.towCoupler=v.door_FL_coupler
        """)
        name = "door_FL_coupler"
        self.assertEqual(dict(self.run_lua("door").gaps), {name: 0})
        for wrong in ["towCoupler", 'door");other()', name]:
            with self.assertRaises(LuaError):
                self.run_lua("door", id=1, names=[name, wrong], operation="open")
            self.assertIsNone(self.lua.globals().lastCommand)
        self.run_lua("door", id=1, names=[name], operation="open")
        self.assertIn(".detachGroup()", self.lua.globals().lastCommand)
        self.lua.globals().gap = 0.62
        self.run_lua("door", id=1, names=[name], operation="close")
        self.assertIn(".tryAttachGroupImpulse()", self.lua.globals().lastCommand)
