# BeamNG from Codex

Start BeamNG.drive normally and enter single-player Freeroam. Open this project in Codex on the gaming PC. From your phone, use a remote Codex conversation connected to **this project on that PC**. The PC must be awake and able to run local commands.

Try asking “What am I driving?”, “Put three square hay bales across the road 30 metres ahead”, or “Give me four traffic cars”. For towing, stop a hitch-equipped vehicle on clear ground and ask “Attach an empty utility trailer”. Ask “Remove those bales” to clean up.

The [project skill](.agents/skills/beamng-drive/SKILL.md) describes the tools and limits. You can also invoke it by name with `$beamng-drive`. If the current chat predates the skill, [AGENTS.md](AGENTS.md) points to the same instructions for future sessions.

## How it works

Codex runs [beam.py](beam.py), a Python standard-library client. The [game extension](mod/lua/ge/extensions/codexdrive.lua) listens on `127.0.0.1:29841` while the mod is loaded. It checks a per-install key and rejects commands over ten seconds old. It accepts a fixed set of [game actions](mod/lua/ge/extensions/codexdrive/actions.lua). No extra background process, port forwarding or internet-facing game endpoint is needed. Keep the installed ZIP private because it contains the key. A process that can read that ZIP can issue game commands.

Commands take effect relative to your vehicle when the game receives them. The client checks the result of asynchronous traffic, map and hitch operations. Use chat for setting up situations where a few seconds of delay is acceptable. Spawns follow the vehicle's heading in a straight line, so a row placed beyond a bend can land off the road. The game may adjust positions for obstacles or terrain.

## Install, check or remove

The installer targets `%USERPROFILE%\AppData\Local\BeamNG\BeamNG.drive\current\mods\codexdrive.zip`. Set `BEAMNG_USER` to a custom user folder containing `mods` if necessary. Run the following in PowerShell from this directory using Python 3.10 or newer.

| When | Command |
| --- | --- |
| Install or update with the game closed | `python deploy.py install` |
| Check the connection after reaching the menu | `python beam.py status` |
| Show commands and options | `python beam.py --help` |
| Remove the installed ZIP with the game closed | `python deploy.py uninstall` |

Reinstalling rotates the key. The installer leaves unrelated archives alone and never edits Steam files. The skill and source stay in this repository after uninstalling.

## Road trains

The optional `codexroadtrain.zip` companion adds `python beam.py train` to inspect every coupled unit. Use `python beam.py train --add` while stopped with physics running and clear space behind you. Each call appends one 28-foot dry van, inserting a converter dolly if the last trailer has a pintle hitch. Start with a modern fifth-wheel tractor. Check the chain after each addition. A failed attachment can leave a loose unit, so inspect `nearby` before retrying.

Install the companion with `python deploy.py train-install` after installing the main gateway. Use `python deploy.py train-remove` with the game closed to remove just the companion. The full uninstall removes both ZIPs.

If the client cannot connect, check that the mod is active in BeamNG and that the game has reached its menu. Check `beamng.log` in the user folder for `codexdrive` and port 29841. A Codex sandbox may block loopback and require permission to run the client. If a request times out, use `status` or `nearby` to check the outcome before repeating it.

## Trailer doors and camera

The removable `codexcargo.zip` companion adds `python beam.py doors --open` for the last dry van in a road train. It uses the train companion to verify which van is last. Run `python beam.py doors` to read the distance between each door and its latch in metres.

Read the driving camera with `python beam.py camera`. Set the orbit distance with `python beam.py camera --distance 25.5`. This selects orbit mode if needed. The actual position can differ slightly as the camera follows the truck.

Use `python deploy.py cargo-install` to install this companion or `python deploy.py cargo-remove` to remove it with the game closed.

## Loose hay

With the train and cargo companions installed, `python deploy.py hay-install` adds the hay loader. Stop with an empty 28 ft dry van at the end of the train and open both doors. Run `python beam.py hay --load` once to place loose round bales on their sides. Use `python beam.py hay` to count the bales remaining in the trailer and read their positions in metres from the rear floor. The bales are separate physics objects, so performance can drop and they can roll out as soon as the trailer tilts.

Use `python deploy.py hay-remove` with the game closed to remove this companion.

## Freight

Run `python deploy.py freight-install` to add the freight companion. With the train companion present, `python beam.py release` disconnects all modern fifth-wheel and pintle links in the current road train and checks every connection. Vehicles stay in place.

Use `python beam.py heavyvan --spawn` to spawn and drive an H-Series delivery van with six boxes carrying 800 kg each. Use `--ahead` and `--right` to choose a clear spot. Run `python beam.py heavyvan` without the spawn flag to check the active vehicle's XL cargo. This custom van stays outside the generic cleanup list.

Use `python deploy.py freight-remove` with the game closed to remove the companion.

For the H-Series box van, install the door controls with `python deploy.py van-install`. Use `python beam.py vandoors --open` to open both rear doors or `python beam.py vandoors` to measure door gaps and count XL boxes whose centers are still inside the cargo bay. Use `python deploy.py van-remove` with the game closed to remove the companion. A full uninstall removes the main mod and all companions.

## Hirochi Raceway

The [circuit map](hirochi.svg) marks the shared start and finish line. Install the two optional companions with `python deploy.py circuit-install` and `python deploy.py sprint-install`.

- Run `python beam.py finish --place` to put an empty 53 ft dry van across the line. Use `python beam.py finish` to inspect its ends and `python beam.py clear ID` with its returned ID to remove it.
- Run `python beam.py sprint --spawn` to enter a T-Series with a race-turbo V8, five-speed automatic and ten 800 kg boxes. It tries 180 m of run-up first, then shorter distances if occupied. Each spawn creates a new truck outside the generic cleanup list. Use `python beam.py sprint` to inspect the current vehicle. Cargo figures describe the configured load, even if boxes fall out. Speed is in m/s and run-up is measured along the straight.

With BeamNG closed, use `python deploy.py circuit-remove` or `python deploy.py sprint-remove` to remove either companion.

## Verification

Tested with BeamNG.drive 0.41.0.0 on Windows using Small Island, a D-Series pickup with the `d25_crew_4wd_A` configuration, and a `boxutility` trailer. Other vehicles need matching hitch nodes. The detach tool supports ordinary tow hitches, gooseneck, pintle and legacy fifth-wheel tags. Some specialized hitches require an in-game release.

Run `python -m unittest -v` for offline tests. Set `$env:BEAMNG_LIVE='1'` in the same PowerShell session to include three read-only checks against the running game.
