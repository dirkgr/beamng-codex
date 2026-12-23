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
