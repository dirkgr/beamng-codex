"""Send one command to the running BeamNG game on this computer."""

import argparse
import http.client
import json
import math
import sys
import time
import zipfile

from deploy import access_key, mod_path


class GatewayError(Exception):
    pass


def request(action, **params):
    key = access_key(mod_path())
    body = json.dumps(dict(params, action=action, sent=int(time.time()), key=key), allow_nan=False)
    conn = http.client.HTTPConnection("127.0.0.1", 29841, timeout=2)
    try:
        # Fail quickly if the game is offline or the sandbox blocks loopback.
        # Once connected, allow time for loading meshes and maps.
        conn.connect()
        conn.sock.settimeout(90 if action == "freeroam" else 30)
        conn.request("POST", "/codexdrive", body, {"Content-Type": "application/json"})
        response = conn.getresponse()
        data = json.loads(response.read(1024 * 1024))
        if not isinstance(data, dict):
            raise GatewayError("Unexpected reply from the game")
        if response.status != 200 or data.get("error"):
            raise GatewayError(data.get("error", f"HTTP {response.status}"))
        # The game's JSON encoder renders empty Lua arrays as {}.
        for name in ("objects", "removed", "hitches", "configs", "nearby", "levels", "models", "options"):
            if data.get(name) == {}:
                data[name] = []
        return data
    finally:
        conn.close()


def add_trailer():
    """Extend the current train one trailer, inserting a dolly if needed."""
    units = request("train")["train"]
    for _ in range(2):
        parent = units[-1]["id"]
        link = request("extend", tail=parent)
        end = time.monotonic() + 7
        while time.monotonic() < end:
            time.sleep(0.4)
            updated = request("train")["train"]
            if [u["id"] for u in updated] == [u["id"] for u in units] + [link["attaching"]]:
                break
        else:
            raise GatewayError(f"Unconfirmed {link}. Check train and nearby before retrying.")
        units = updated
        if units[-1]["model"] == "dryvan":
            return {"train": units}
    raise GatewayError("Only the dolly was attached. Check train before retrying.")


def door(id=None, operation=None, names=None):
    state = request("door", **({"id": id} if id is not None else {}))
    if not operation:
        return state
    if not names or not set(names).issubset(state["gaps"]):
        raise GatewayError(f"Choose installed door names from {state['gaps']}")
    target = state["id"]
    request("door", id=target, operation=operation, names=names)
    for _ in range(16):
        time.sleep(0.25)
        state = request("door", id=target)
        if state["id"] != target or not set(names).issubset(state["gaps"]):
            raise GatewayError("Door target changed during verification")
        gaps = [state["gaps"][name] for name in names]
        if (operation == "open" and min(gaps) >= 0.15) or (operation == "close" and max(gaps) <= 0.04):
            return state
    raise GatewayError(f"Door {operation} unconfirmed. Latch gaps in metres: {state}")


def fit_view(player, trailer=None):
    target = {"trailer": trailer} if trailer else {}
    result = request("fitView", player=player, **target)
    if result["changed"]:
        time.sleep(0.5)
        state = request("view", player=player)
        if (state["id"] != result["id"] or state["mode"] != "orbit"
                or abs(state["distance"] - result["distance"]) > 0.05):
            raise GatewayError(f"Camera change unconfirmed for player {player}: {state}")
    return result


def run(action, keep_camera=False, **params):
    if action == "view" and params.pop("fit_trailer", False):
        return fit_view(params["player"])
    result = execute(action, **params)
    if keep_camera:
        return result
    trailer = None
    if action == "attach":
        trailer = result["attached"]
    elif action == "hitch" or (action == "seat" and params.get("enter")):
        trailer = result["trailer"]
    elif action == "carrier" and params.get("replace"):
        trailer = result["id"]
    elif action in ("train", "wagon") and params.get("add"):
        trailer = result["train"][-1]["id"]
    if trailer:
        # A camera failure must never invite a second spawn or hitch.
        try:
            camera = fit_view(params.get("player", 1), trailer)
        except (GatewayError, OSError, http.client.HTTPException, ValueError, zipfile.BadZipFile) as exc:
            camera = {"warning": f"Hitch confirmed. Check the wagon companion and camera: {exc}"}
        return dict(result, camera=camera)
    return result


def execute(action, **params):
    if action == "hitch":
        player = params["player"]
        truck = request("seat", player=player)["id"]
        trailer = request("seatHitch", truck=truck, **params)["attaching"]
        for _ in range(20):
            time.sleep(0.3)
            seat = request("seat", player=player)
            if seat["id"] == truck and seat["trailer"] == trailer:
                return seat
        raise GatewayError(f"Check player {player} and trailer {trailer} before retrying")
    if action == "carrier":
        player = params["player"]
        if params.get("replace"):
            truck = request("seat", player=player)["id"]
            result = request("carrier", player=player, truck=truck, replace=params["replace"])
            for _ in range(24):
                time.sleep(0.3)
                seat = request("seat", player=player)
                if seat["id"] == truck and seat["trailer"] == result["attaching"]:
                    break
            else:
                raise GatewayError(f"Check the fifth wheel before continuing: {result}")
        op = params.get("operation", "inspect")
        state = request("carrier", player=player, operation=op)
        if op == "inspect":
            return state
        for _ in range(36):
            time.sleep(0.4)
            current = request("carrier", player=player, operation="inspect")
            if current["id"] != state["id"]:
                raise GatewayError("Ramp trailer changed while moving the ramp")
            if op == "lower" and current["reach"] > 3.7 and abs(current["tipHeight"]) < 0.15:
                return current
            if op == "raise" and current["gap"] < 0.04:
                return current
        raise GatewayError(f"Ramp {op} unconfirmed. Check the trailer: {current}")
    if action == "view" and "scale" in params:
        first = request("view", **params)
        time.sleep(0.5)
        state = request("view", player=params["player"])
        if state["id"] != first["id"] or abs(state["distance"] - first["distance"]) > 0.05:
            raise GatewayError(f"Check camera: {state}")
        return dict(state, previous=first["previous"])
    if action == "wagon" and params.get("add"):
        player = params["player"]
        state = request("wagon", player=player)
        initial = len(state["train"])
        for _ in range(3):
            step = request("wagon", player=player, add=True, tail=state["train"][-1]["id"])
            for _ in range(25):
                time.sleep(0.3)
                state = request("wagon", player=player)
                if state["train"][-1]["id"] == step["attaching"]:
                    break
            else:
                raise GatewayError(f"Hitch unconfirmed: {step}, {state}")
            if len(state["train"]) > initial and state["train"][-1]["model"] == "dryvan":
                return state
        raise GatewayError(f"Check train: {state}")
    if action == "seat" and "enter" in params:
        player, truck = params["player"], params["enter"]
        previous = request("seat", player=player)["id"]
        trailer = params.get("trailer")
        if trailer and request("seat", player=player, check=truck)["trailer"] != trailer:
            request("seat", player=player, hitch=truck, trailer=trailer)
            for _ in range(20):
                time.sleep(0.3)
                if request("seat", player=player, check=truck)["trailer"] == trailer:
                    break
            else:
                raise GatewayError("Hitch unconfirmed. Seat left unchanged.")
        request("seat", **params, previous=previous)
        time.sleep(0.5)
        result = request("seat", player=player)
        if result["id"] != truck or (trailer and result["trailer"] != trailer):
            raise GatewayError(f"Check player {player}: {result}")
        return result
    if action == "door":
        return door(**params)
    if action == "parts":
        find = params.pop("find", "").casefold()
        result = request(action, **params)
        if find:
            for key in ("parts", "vars"):
                if key in result:
                    result[key] = {k: v for k, v in result[key].items()
                                   if find in k.casefold() or find in str(v).casefold()}
            if "options" in result:
                result["options"] = [p for p in result["options"] if find in p.casefold()]
        return result
    # Older gateways must reject new options instead of silently ignoring them.
    if action == "spawn" and params.keys() - {"model", "config", "ahead", "right", "count",
                                             "spacing", "along", "enter"}:
        return request("place", **params)
    if action == "sprint" and params.get("spawn"):
        result = request("sprint", spawn=True)
        time.sleep(0.7)
        current = request("sprint")
        required = {"us_semi_engine_V8", "us_semi_turbo_large_race", "us_semi_transmission_5A"}
        if (current["id"] != result["id"] or current["heading"] < 0.98
                or current["cargoKg"] != 8000 or current["boxes"] != 10
                or not required.issubset(current["parts"])):
            raise GatewayError(f"Check the spawned truck {result['id']} and player state {current}")
        return current
    if action == "finish" and params.get("place"):
        result = request("finish", place=True)
        if "spawned" in result:
            trailer = result["spawned"]
            time.sleep(1)
            result = request("finish")
            if result.get("id") != trailer:
                raise GatewayError(f"Could not confirm the finish trailer {trailer}")
        ends = [result.get(key, {}) for key in ("front", "rear")]
        if (any(abs(end.get("along", 99)) > 1 for end in ends)
                or min(end.get("across", 0) for end in ends) > -6
                or max(end.get("across", 0) for end in ends) < 6):
            raise GatewayError(f"Trailer does not span the finish line: {result}")
        return result
    if action == "release":
        count = request("releaseTrain")["requested"]
        for _ in range(12):
            time.sleep(0.25)
            state = request("checkRelease")
            if state["checked"] == count and state["connected"] == 0:
                return {"released": count}
        raise GatewayError(f"Some couplings still registered: {state}")
    if action == "heavyvan" and params.get("spawn"):
        van = request("heavyvan", **params)
        time.sleep(0.5)
        current = request("heavyvan")
        if current["id"] != van["id"] or current["kg"] != 4800:
            raise GatewayError(f"Van {van['id']} spawned, check the current vehicle: {current}")
        return current
    if action == "hay":
        tail = request("train")["train"][-1]["id"]
        return request("hay", tail=tail, **params)
    if action in ("doors", "vandoors"):
        if action == "vandoors":
            player = request("status").get("player")
            if not player or player["model"] != "van":
                raise GatewayError("Enter an H-Series box van first")
            target = {"id": player["id"]}
        else:
            target = {"tail": request("train")["train"][-1]["id"]}
        state = request(action, **target, **params)
        if params.get("open"):
            for _ in range(12):
                time.sleep(0.25)
                state = request(action, **target)
                if min(state["left"], state["right"]) > 0.35:
                    break
            else:
                raise GatewayError(f"Door opening unconfirmed, latch distances in metres: {state}")
        return state
    if action == "camera" and "distance" in params:
        request("camera", **params)
        time.sleep(0.65)
        return request("camera")
    if action == "train" and params.get("add"):
        return add_trailer()
    result = request(action, **params)
    if action not in ("traffic", "attach", "detach", "freeroam"):
        return result
    # Physics, world loading and traffic all complete on future frames.
    end = time.monotonic() + {"traffic": 35, "freeroam": 90}.get(action, 6)
    while time.monotonic() < end:
        time.sleep(0.4)
        state = request("status")
        if (action == "freeroam" and not state.get("loading")
                and state.get("mode") == "freeroam" and state.get("player")):
            return state
        if action == "attach" and state.get("trailer") == result["attaching"]:
            return dict(attached=state["trailer"], hitch=result["hitch"])
        if action == "detach" and state.get("trailer") is False:
            return dict(detached=result["detaching"])
        if action == "traffic":
            traffic = state.get("traffic", {})
            if traffic.get("active") == params["count"] and traffic["state"] in ("on", "off"):
                return traffic
    raise GatewayError(f"Unconfirmed {result}. Check status before retrying.")


def parse_build(parser, args):
    for option, field in (("part", "parts"), ("var", "vars")):
        for item in args.pop(option, []):
            key, sep, value = item.partition("=")
            if not sep or not key:
                parser.error(f"--{option} expects NAME=VALUE")
            if field == "vars":
                key = "$" + key.removeprefix("$")
                try:
                    value = float(value)
                except ValueError:
                    parser.error("Expected a numeric tuning value")
                if not math.isfinite(value):
                    parser.error("Expected a finite tuning value")
            if key in args.setdefault(field, {}):
                parser.error(f"Duplicate override for {key}")
            args[field][key] = value
    if "copy" in args:
        donors = []
        for source in args["copy"]:
            config, _, slots = source.partition(":")
            if not config or not all(slots.split(",")):
                parser.error("--copy expects CONFIG:SLOT[,SLOT...]")
            donors.append(dict(config=config, slots=slots.split(",")))
        args["copy"] = donors
    if args.keys() & {"parts", "vars", "copy", "payload"} and not (args.get("config") or args.get("like")):
        parser.error("Specify a base --config or --like vehicle ID for custom builds")


def parse(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    actions.add_parser("status", help="Read player, hitch, trailer, traffic and gateway objects")
    seat = actions.add_parser("seat", help="Inspect or switch one local player")
    seat.add_argument("player", type=int, choices=range(1, 5))
    seat.add_argument("--enter", type=int, help="Unoccupied gateway vehicle ID")
    seat.add_argument("--trailer", type=int, help="Attach this fifth-wheel trailer first")
    hitch = actions.add_parser("hitch", help="Hitch a fresh fifth-wheel trailer to one player's tractor")
    hitch.add_argument("player", type=int, choices=range(1, 5))
    hitch.add_argument("model")
    hitch.add_argument("--config")
    view = actions.add_parser("view", help="Read or scale a player's orbit camera")
    view.add_argument("player", type=int, choices=range(1, 5))
    adjustment = view.add_mutually_exclusive_group()
    adjustment.add_argument("--scale", type=float)
    adjustment.add_argument("--fit-trailer", action="store_true", default=None,
                            help="Widen an active orbit view for a long trailer or road train")
    wagon = actions.add_parser("wagon", help="Inspect, extend or load a specific local player's train")
    carrier = actions.add_parser("carrier", help="Fit or operate a player's 48 ft loading ramp trailer")
    carrier.add_argument("player", type=int, choices=range(1, 5))
    carrier.add_argument("--replace", type=int, nargs="+", metavar="ID",
                         help="Replace the listed gateway trailer and dolly IDs with a ramp trailer")
    ramp = carrier.add_mutually_exclusive_group()
    for verb in ("lower", "raise"):
        ramp.add_argument("--" + verb, action="store_const", const=verb, dest="operation")
    wagon.add_argument("player", type=int, choices=range(1, 5))
    op = wagon.add_mutually_exclusive_group()
    op.add_argument("--add", action="store_true")
    op.add_argument("--load", type=int, metavar="TRAILER_ID")
    actions.add_parser("finish", help="Inspect the Hirochi finish line trailer").add_argument(
        "--place", action="store_true", help="Set an empty 53 ft dry van across hr_start")
    actions.add_parser("sprint", help="Inspect run-up and truck load at Hirochi").add_argument(
        "--spawn", action="store_true", help="Enter a race-turbo T-Series with 8 t cargo")
    actions.add_parser("nearby", help="Locate vehicles and props relative to the player").add_argument(
        "radius", type=float, nargs="?", default=50)
    actions.add_parser("levels", help="List installed maps")
    actions.add_parser("pause", help="Pause physics")
    actions.add_parser("resume", help="Resume physics")
    actions.add_parser("models", help="List installed model keys")
    actions.add_parser("configs", help="List configuration keys").add_argument("model")
    actions.add_parser("payload", help="Read configured XL box count and weight").add_argument(
        "--id", type=int, help="Vehicle ID (default player)")
    parts = actions.add_parser("parts", help="Inspect installed parts, tuning or a stock build")
    source = parts.add_mutually_exclusive_group()
    source.add_argument("--id", type=int, help="Vehicle ID (default player)")
    source.add_argument("--model", help="Read a stock build with --config")
    parts.add_argument("--config")
    parts.add_argument("--slot", help="List candidates for a live slot type")
    parts.add_argument("--find", help="Filter by substring")
    actions.add_parser("freeroam", help="Start a map from the menu").add_argument("level")
    actions.add_parser("traffic", help="Replace AI traffic with 0-20 vehicles").add_argument("count", type=int)
    actions.add_parser("detach", help="Release the player's trailer")
    actions.add_parser("release", help="Release all fifth-wheel and pintle links in the road train")
    heavy = actions.add_parser("heavyvan", help="Inspect or spawn and drive a 4800 kg payload box van")
    heavy.add_argument("--spawn", action="store_true")
    heavy.add_argument("--ahead", type=float, default=15)
    heavy.add_argument("--right", type=float, default=0)
    actions.add_parser("hay", help="Inspect loose hay in the last 28 ft dry van").add_argument(
        "--load", action="store_true", help="Stack two layers of loose round bales")
    actions.add_parser("doors", help="Check the last van's door gaps in metres").add_argument(
        "--open", action="store_true", help="Open both rear doors")
    actions.add_parser("vandoors", help="Check H-Series doors and XL cargo inside").add_argument(
        "--open", action="store_true", help="Open both rear doors on the active box van")
    door_cmd = actions.add_parser("door", help="List latch gaps or operate installed doors by name")
    door_cmd.add_argument("--id", type=int, help="Vehicle ID (default player)")
    operation = door_cmd.add_mutually_exclusive_group()
    for verb in ("open", "close"):
        operation.add_argument("--" + verb, nargs="+", metavar="NAME")
    actions.add_parser("camera", help="Read camera or set orbit distance in metres").add_argument(
        "--distance", type=float)
    train = actions.add_parser("train", help="Inspect the coupled road train")
    train.add_argument("--add", action="store_true", help="Append a 28 ft van with a dolly if needed")
    attach = actions.add_parser("attach", help="Hitch a fresh trailer or an existing trailer by ID")
    source = attach.add_mutually_exclusive_group()
    source.add_argument("model", nargs="?")
    source.add_argument("--id", type=int)
    attach.add_argument("--config")
    for command in (attach, hitch, seat, carrier, train, wagon):
        command.add_argument("--keep-camera", action="store_true", default=None,
                             help="Skip automatic orbit framing after coupling")
    clear = actions.add_parser("clear", help="Remove gateway spawns except player and coupled vehicles")
    clear.add_argument("id", type=int, nargs="?")
    spawn = actions.add_parser("spawn", help="Place a row relative to a vehicle or at world coordinates")
    spawn.add_argument("model")
    base = spawn.add_mutually_exclusive_group()
    base.add_argument("--config")
    base.add_argument("--like", type=int, metavar="ID", help="Start from this vehicle's parts and tuning")
    spawn.add_argument("--part", action="append", metavar="SLOT=PART", help="Repeatable. SLOT= to remove")
    spawn.add_argument("--copy", action="append", metavar="CONFIG:SLOT[,SLOT...]",
                       help="Copy named slots from another configuration of this model")
    spawn.add_argument("--var", action="append", metavar="NAME=NUMBER", help="Repeatable tuning override")
    spawn.add_argument("--payload", type=int, metavar="KG", help="Total XL cargo on an empty box body")
    frame = spawn.add_mutually_exclusive_group()
    frame.add_argument("--at", nargs=3, type=float, metavar=("X", "Y", "Z"))
    frame.add_argument("--anchor", type=int, help="Reference vehicle ID (defaults to player)")
    spawn.add_argument("--level", help="Require this map key before spawning")
    spawn.add_argument("--heading", type=float, help="World degrees clockwise from +Y, with --at")
    spawn.add_argument("--yaw", type=float, help="Degrees right of the reference vehicle")
    spawn.add_argument("--ahead", type=float, help="Negative for behind (default 20 m)")
    spawn.add_argument("--right", type=float, help="Negative for left")
    spawn.add_argument("--up", type=float, help="Height above the reference vehicle in metres")
    spawn.add_argument("--count", type=int, default=1)
    spawn.add_argument("--spacing", type=float, default=3)
    spawn.add_argument("--along", action="store_true", help="Line up front to back")
    spawn.add_argument("--enter", action="store_true", help="Switch into the new vehicle")
    args = {k: v for k, v in vars(parser.parse_args(argv)).items() if v is not None}
    if args["action"] == "seat" and "trailer" in args and "enter" not in args:
        parser.error("--trailer requires --enter")
    if args["action"] == "door":
        for verb in ("open", "close"):
            if verb in args:
                args.update(operation=verb, names=args.pop(verb))
    if args["action"] == "parts":
        if ("model" in args) != ("config" in args) or ("model" in args and "slot" in args):
            parser.error("Specify both --model and --config for a stock build, or use --slot live")
    if args["action"] == "spawn":
        parse_build(parser, args)
        if "at" in args:
            if args.keys() & {"ahead", "right", "up", "yaw"}:
                parser.error("--at accepts --heading, not relative offsets")
        else:
            if "heading" in args:
                parser.error("--heading requires --at")
            args.setdefault("ahead", 20)
            args.setdefault("right", 0)
    if args["action"] == "attach":
        if "id" not in args:
            args.setdefault("model", "boxutility")
        elif "config" in args:
            parser.error("--config requires a new trailer")
    return args


def main():
    try:
        print(json.dumps(run(**parse(sys.argv[1:])), indent=2))
    except FileNotFoundError:
        sys.exit(f"Missing mod at {mod_path()}. Run python deploy.py install first.")
    except (OSError, http.client.HTTPException) as exc:
        sys.exit(f"Cannot reach BeamNG ({exc}). Check the game and mod, then check status before retrying.")
    except (GatewayError, ValueError, zipfile.BadZipFile) as exc:
        sys.exit(str(exc))


if __name__ == "__main__":
    main()
