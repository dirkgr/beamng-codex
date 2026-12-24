"""Offline checks for the package lifecycle and command confirmations."""

import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import beam
import deploy


class PackageTests(unittest.TestCase):
    def test_companion_preserves_main_mod(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / deploy.NAME
            deploy.deploy(path)
            original = path.read_bytes()
            for install, name in ((deploy.circuit, "codexcircuit"), (deploy.sprint, "codexrunup"),
                                  (deploy.seats, "codexseats"), (deploy.wagon, "codexwagon"),
                                  (deploy.carrier, "codexcarrier"), (deploy.hitch, "codexhitch")):
                install(path)
                package = path.with_name(name + ".zip")
                with zipfile.ZipFile(package) as archive:
                    self.assertIn(f"scripts/{name}/modScript.lua", archive.namelist())
                install(path, remove=True)
                self.assertFalse(package.exists())
            deploy.roadtrain(path)
            deploy.cargo(path)
            deploy.hay(path)
            with zipfile.ZipFile(path.with_name("codexhay.zip")) as archive:
                self.assertIn("scripts/codexhay/modScript.lua", archive.namelist())
            deploy.hay(path, remove=True)
            deploy.freight(path)
            with zipfile.ZipFile(path.with_name("codexfreight.zip")) as archive:
                self.assertIn("scripts/codexfreight/modScript.lua", archive.namelist())
            deploy.freight(path, remove=True)
            with zipfile.ZipFile(path.with_name("codexcargo.zip")) as archive:
                self.assertIn("scripts/codexcargo/modScript.lua", archive.namelist())
            deploy.cargo(path, remove=True)
            companion = path.with_name("codexroadtrain.zip")
            with zipfile.ZipFile(companion) as archive:
                self.assertIn("scripts/codexroadtrain/modScript.lua", archive.namelist())
            deploy.roadtrain(path, remove=True)
            self.assertFalse(companion.exists())
            self.assertEqual(original, path.read_bytes())

    def test_deploy_rotate_and_remove(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / deploy.NAME
            deploy.deploy(path)
            first = deploy.access_key(path)
            with zipfile.ZipFile(path) as archive:
                self.assertEqual(archive.read("lua/ge/extensions/codexdrive.lua"),
                                 (deploy.SOURCE / "lua/ge/extensions/codexdrive.lua").read_bytes())
                self.assertIn("scripts/codexdrive/modScript.lua", archive.namelist())
                self.assertIn("lua/ge/extensions/codexdrive/actions.lua", archive.namelist())
            deploy.deploy(path)
            self.assertNotEqual(first, deploy.access_key(path))
            deploy.deploy(path, remove=True)
            self.assertFalse(path.exists())

    def test_foreign_archive_untouched(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / deploy.NAME
            with zipfile.ZipFile(path, "w") as archive:
                archive.writestr("foreign.lua", "return {}")
            original = path.read_bytes()
            for remove in (False, True):
                with self.assertRaises(ValueError):
                    deploy.deploy(path, remove=remove)
                self.assertEqual(original, path.read_bytes())


class CommandTests(unittest.TestCase):
    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_fit_player_two_once_after_confirmed_hitch(self, request, sleep):
        fitted = {"id": 7, "distance": 25, "changed": True}
        request.side_effect = [{"id": 7}, {"attaching": 23}, {"id": 7, "trailer": 23},
                               fitted, {"id": 7, "mode": "orbit", "distance": 25}]
        result = beam.run(**beam.parse(["hitch", "2", "dryvan", "--config", "48ft_loadingramp"]))
        self.assertEqual(result["camera"], fitted)
        self.assertEqual([call.args[0] for call in request.call_args_list],
                         ["seat", "seatHitch", "seat", "fitView", "view"])
        self.assertEqual(request.call_args_list[3].kwargs, {"player": 2, "trailer": 23})
        request.assert_called_with("view", player=2)

    @patch("beam.request")
    def test_fit_existing_trailer_and_leave_cockpit_alone(self, request):
        request.return_value = {"mode": "driver", "changed": False}
        self.assertFalse(beam.run(**beam.parse(["view", "2", "--fit-trailer"]))["changed"])
        request.assert_called_once_with("fitView", player=2)

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_camera_error_preserves_hitch_confirmation(self, request, sleep):
        request.side_effect = [{"attaching": 40, "hitch": "fifthwheel_v2"}, {"trailer": 40},
                               beam.GatewayError("Unknown command")]
        result = beam.run("attach", id=40)
        self.assertEqual(result["attached"], 40)
        self.assertIn("warning", result["camera"])
        request.assert_called_with("fitView", player=1, trailer=40)

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_hitch_waits_for_same_truck_and_new_trailer(self, request, sleep):
        final = {"id": 7, "trailer": 23}
        request.side_effect = [{"id": 7}, {"attaching": 23}, {"id": 7, "trailer": False}, final]
        result = beam.run(**beam.parse(["hitch", "2", "dryvan", "--config", "48ft_loadingramp", "--keep-camera"]))
        self.assertEqual(result, final)
        self.assertEqual(request.call_args_list[1].kwargs,
                         dict(truck=7, player=2, model="dryvan", config="48ft_loadingramp"))
        request.assert_called_with("seat", player=2)

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_carrier_waits_for_correct_hitch_then_road_contact(self, request, sleep):
        down = {"id": 52, "reach": 4.1, "tipHeight": 0.05}
        request.side_effect = [{"id": 11}, {"attaching": 52}, {"id": 11, "trailer": False},
                               {"id": 11, "trailer": 52}, {"id": 52}, dict(down, tipHeight=1), down,
                               {"changed": False}]
        result = beam.run(**beam.parse(["carrier", "2", "--replace", "9", "13", "21", "--lower"]))
        self.assertEqual(result, dict(down, camera={"changed": False}))
        request.assert_called_with("fitView", player=2, trailer=52)
        self.assertEqual(request.call_args_list[1].kwargs,
                         {"player": 2, "truck": 11, "replace": [9, 13, 21]})
        self.assertEqual(request.call_args_list[4].kwargs, {"player": 2, "operation": "lower"})

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_wagon_fits_hitch_before_dolly_and_second_van(self, request, sleep):
        def train(*ids):
            return {"train": [{"id": i, "model": "dolly" if i == 4 else "dryvan"} for i in ids]}
        final = train(1, 3, 4, 5)
        request.side_effect = [train(1, 2), {"attaching": 3}, train(1, 3),
                               {"attaching": 4}, train(1, 3, 4), {"attaching": 5}, final, {"changed": False}]
        self.assertEqual(beam.run(**beam.parse(["wagon", "2", "--add"]))["train"], final["train"])
        request.assert_called_with("fitView", player=2, trailer=5)
        self.assertTrue(all(call.kwargs["player"] == 2 for call in request.call_args_list))
        self.assertEqual([c.kwargs["tail"] for c in request.call_args_list if "tail" in c.kwargs], [2, 3, 4])

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_seat_waits_for_hitch_before_switching_player_two(self, request, sleep):
        final = {"id": 20, "trailer": 30}
        request.side_effect = [{"id": 11}, {"trailer": False}, {}, {"trailer": False},
                               final, final, final, {"changed": False}]
        self.assertEqual(beam.run(**beam.parse(["seat", "2", "--enter", "20", "--trailer", "30"])),
                         dict(final, camera={"changed": False}))
        request.assert_called_with("fitView", player=2, trailer=30)
        self.assertTrue(all(call.kwargs["player"] == 2 for call in request.call_args_list))
        self.assertEqual(request.call_args_list[-3].kwargs,
                         {"player": 2, "previous": 11, "enter": 20, "trailer": 30})

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_door_keeps_initial_target_and_checks_all_gaps(self, request, sleep):
        start = {"id": 7, "gaps": {"a": 1, "b": 1}}
        closed = {"id": 7, "gaps": {"a": 0, "b": 0.02}}
        request.side_effect = [start, start, {"id": 7, "gaps": {"a": 0, "b": 0.3}}, closed]
        self.assertEqual(beam.run(**beam.parse(["door", "--close", "a", "b"])), closed)
        self.assertEqual(request.call_args_list[1].kwargs,
                         {"id": 7, "operation": "close", "names": ["a", "b"]})
        request.assert_called_with("door", id=7)

    def test_build_arguments(self):
        args = beam.parse(["spawn", "van", "--config", "deliverytruck", "--part", "door=",
                           "--part", "turbo=race", "--copy", "race:motor,ecu", "--var", "boost=12.3"])
        self.assertEqual(args["copy"], [{"config": "race", "slots": ["motor", "ecu"]}])
        self.assertEqual(args["parts"], {"door": "", "turbo": "race"})
        self.assertEqual(args["vars"], {"$boost": 12.3})

    @patch("beam.request")
    def test_search_config(self, request):
        request.return_value = {"parts": {"engine": "V8", "gearbox": "auto"}, "vars": {}}
        result = beam.run(**beam.parse(["parts", "--model", "us_semi", "--config", "t83_drag",
                                         "--find", "v8"]))
        self.assertEqual(result["parts"], {"engine": "V8"})
        request.assert_called_once_with("parts", model="us_semi", config="t83_drag")

    @patch("beam.request")
    def test_extended_placement_fails_closed_on_old_gateway(self, request):
        beam.run(**beam.parse(["spawn", "van", "--at", "10", "20", "30", "--heading", "90"]))
        self.assertEqual(request.call_args.args, ("place",))
        self.assertNotIn("ahead", request.call_args.kwargs)
        beam.run(**beam.parse(["spawn", "van"]))
        self.assertEqual(request.call_args.args, ("spawn",))
        self.assertEqual(request.call_args.kwargs["ahead"], 20)

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_finish_checks_both_sides_and_never_repeats(self, request, sleep):
        state = {"id": 42, "front": {"along": 0, "across": -7.7},
                 "rear": {"along": 0, "across": 7.7}}
        request.side_effect = [{"spawned": 42}, state, dict(state, rear=state["front"])]
        self.assertEqual(beam.run(**beam.parse(["finish", "--place"])), state)
        request.assert_called_with("finish")
        with self.assertRaises(beam.GatewayError):
            beam.run("finish", place=True)
        self.assertEqual(request.call_count, 3)

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_sprint_checks_driver_load_and_parts(self, request, sleep):
        state = {"id": 17, "heading": 1, "cargoKg": 8000, "boxes": 10,
                 "parts": ["us_semi_engine_V8", "us_semi_turbo_large_race", "us_semi_transmission_5A"]}
        request.side_effect = [{"id": 17}, state]
        self.assertEqual(beam.run(**beam.parse(["sprint", "--spawn"])), state)
        for invalid in (dict(id=5), dict(heading=-1), dict(cargoKg=0), dict(parts={})):
            request.side_effect = [{"id": 17}, dict(state, **invalid)]
            with self.assertRaises(beam.GatewayError):
                beam.run("sprint", spawn=True)

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_h_series_doors_follow_player(self, request, sleep):
        request.side_effect = [{"player": {"id": 9, "model": "van"}},
                               {"left": 0, "right": 0},
                               {"left": 1, "right": 1, "inside": 6, "kg": 4800}]
        state = beam.run(**beam.parse(["vandoors", "--open"]))
        self.assertEqual(state["inside"], 6)
        self.assertEqual(request.call_args_list[1].kwargs, {"id": 9, "open": True})
        request.assert_called_with("vandoors", id=9)

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_release_checks_every_link(self, request, sleep):
        request.side_effect = [{"requested": 3}, {"checked": 3, "connected": 1},
                               {"checked": 3, "connected": 0}]
        self.assertEqual(beam.run("release"), {"released": 3})

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_heavyvan_requires_driver_switch(self, request, sleep):
        request.side_effect = [{"id": 31, "kg": 4800}, {"id": 17, "kg": 0}]
        with self.assertRaises(beam.GatewayError):
            beam.run("heavyvan", spawn=True)

    @patch("beam.request")
    def test_hay_targets_current_tail(self, request):
        request.side_effect = [{"train": [{"id": 1}, {"id": 2}, {"id": 3}, {"id": 4}]},
                               {"tail": 4, "spawned": [5, 6]}]
        beam.run(**beam.parse(["hay", "--load"]))
        request.assert_called_with("hay", tail=4, load=True)

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_open_last_only_and_wait_for_both_doors(self, request, sleep):
        request.side_effect = [{"train": [{"id": 1}, {"id": 2}, {"id": 3}]},
                               {"left": 0, "right": 0}, {"left": 1, "right": 0},
                               {"left": 2, "right": 1}]
        self.assertEqual(beam.run("doors", open=True), {"left": 2, "right": 1})
        calls = request.call_args_list[1:]
        self.assertEqual([c.kwargs["tail"] for c in calls], [3, 3, 3])
        self.assertEqual([c.kwargs.get("open", False) for c in calls], [True, False, False])

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_dolly_then_trailer(self, request, sleep):
        initial = [{"model": "percheron", "id": 1}, {"model": "dryvan", "id": 2}]
        middle = initial + [{"model": "dolly", "id": 3}]
        final = middle + [{"model": "dryvan", "id": 4}]
        request.side_effect = [{"train": initial}, {"attaching": 3}, {"train": initial},
                               {"train": middle}, {"attaching": 4}, {"train": final}, {"changed": False}]
        self.assertEqual(beam.run("train", add=True)["train"], final)
        request.assert_called_with("fitView", player=1, trailer=4)
        self.assertEqual([c.kwargs["tail"] for c in request.call_args_list if c.args[0] == "extend"],
                         [2, 3])

    def test_existing_trailer_has_no_model(self):
        self.assertEqual(beam.parse(["attach", "--id", "42"]), {"action": "attach", "id": 42})
        self.assertEqual(beam.parse(["attach"])["model"], "boxutility")

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_wait_for_specific_trailer(self, request, sleep):
        request.side_effect = [{"attaching": 50, "hitch": "tow_hitch"},
                               {"trailer": 42}, {"trailer": 50}, {"changed": False}]
        self.assertEqual(beam.run("attach", id=50)["attached"], 50)
        self.assertEqual([c.args[0] for c in request.call_args_list], ["attach", "status", "status", "fitView"])

    @patch("beam.time.sleep")
    @patch("beam.request")
    def test_wait_for_ui(self, request, sleep):
        state = {"mode": "freeroam", "player": {"id": 3}}
        request.side_effect = [{"loading": "small_island"}, dict(state, loading=True),
                               dict(state, loading=False)]
        self.assertFalse(beam.run("freeroam", level="small_island")["loading"])

    @patch("beam.time.monotonic", side_effect=[0, 40])
    @patch("beam.request", return_value={"requested": 4})
    def test_timeout_does_not_repeat_command(self, request, clock):
        with self.assertRaisesRegex(beam.GatewayError, "Unconfirmed"):
            beam.run("traffic", count=4)
        request.assert_called_once_with("traffic", count=4)


@unittest.skipUnless(os.environ.get("BEAMNG_LIVE") == "1", "requires the running mod")
class LiveReadTests(unittest.TestCase):
    def test_status(self):
        self.assertIn("mode", beam.request("status"))

    @patch("beam.access_key", return_value="wrong-key")
    def test_rejects_wrong_key(self, key):
        with self.assertRaisesRegex(beam.GatewayError, "Access denied"):
            beam.request("status")

    @patch("beam.time.time", return_value=1)
    def test_rejects_expired_request(self, now):
        with self.assertRaisesRegex(beam.GatewayError, "Stale command"):
            beam.request("status")
