# BeamNG from Codex

Start BeamNG.drive normally and enter single-player Freeroam. Open this project in Codex on the gaming PC. From your phone, use a remote Codex conversation connected to **this project on that PC**. The PC must be awake and able to run local commands.

Try asking “What am I driving?”, “Put three square hay bales across the road 30 metres ahead”, or “Give me four traffic cars”. For towing, stop a hitch-equipped vehicle on clear ground and ask “Attach an empty utility trailer”. Ask “Remove those bales” to clean up.

The [project skill](.agents/skills/beamng-drive/SKILL.md) describes the tools and limits. You can also invoke it by name with `$beamng-drive`. If the current chat predates the skill, [AGENTS.md](AGENTS.md) points to the same instructions for future sessions.

## How it works

Codex runs [beam.py](beam.py), a Python standard-library client. The [game extension](mod/lua/ge/extensions/codexdrive.lua) listens on `127.0.0.1:29841` while the mod is loaded. It checks a per-install key and rejects commands over ten seconds old. It accepts a fixed set of [game actions](mod/lua/ge/extensions/codexdrive/actions.lua). No extra background process, port forwarding or internet-facing game endpoint is needed. Keep the installed ZIP private because it contains the key. A process that can read that ZIP can issue game commands.

Commands take effect when the game receives them. The client checks asynchronous traffic, map, door and hitch operations. Use chat for setting up situations where a few seconds of delay is acceptable.

## Install, check or remove

The installer targets `%USERPROFILE%\AppData\Local\BeamNG\BeamNG.drive\current\mods\codexdrive.zip`. Set `BEAMNG_USER` to a custom user folder containing `mods` if necessary. Run the following in PowerShell from this directory using Python 3.10 or newer.

| When | Command |
| --- | --- |
| Install or update with the game closed | `python deploy.py install` |
| Check the connection after reaching the menu | `python beam.py status` |
| Show commands and options | `python beam.py --help` |
| Remove the installed ZIP with the game closed | `python deploy.py uninstall` |

Reinstalling rotates the key. The installer leaves unrelated archives alone and never edits Steam files. The skill and source stay in this repository after uninstalling.

## Combine parts, cargo and placement

The main gateway includes these tools. Try asking “Give me a copy of this van with a 5.5 L V8 and 3,900 kg of cargo” or “Park an empty 53 ft trailer sideways 70 metres ahead of the lead truck.” The examples below use PowerShell. Substitute IDs from `status` or `nearby` for 1234.

### Find parts and build a vehicle

```powershell
python beam.py parts --find engine
python beam.py parts --id 1234 --slot van_engine
python beam.py parts --model us_semi --config t83_drag --find turbo
python beam.py spawn van --config deliverytruck --part van_engine=van_engine_v8_5.5 --var tirepressure_F=48 --payload 3900 --enter
python beam.py spawn us_semi --config t83s_cargobox --copy t83_drag:us_semi_engine,us_semi_turbo_large,us_semi_engine_ecu_large --payload 7500
python beam.py spawn van --like 1234 --part van_engine=van_engine_v8_5.5 --ahead 25
```

Start with a model-local flat `.pc` configuration or use `--like ID` for the resolved parts and numeric tuning of an active vehicle of the same model. The copy starts undamaged. Paint, loose objects and attachments aren't copied. Repeat `--part SLOT=PART`, `--part SLOT=` for removal, `--copy CONFIG:SLOT,SLOT` or `--var NAME=NUMBER` as needed. Use the raw tuning units returned by `parts`. Slot candidates can depend on other installed parts.

The gateway checks requested changes against the installed parts, tuning and configured load. If a change fails verification, it removes that batch before entering any vehicle. Only `--enter` switches you into the new vehicle. Use `clear ID` after switching away to remove a specific uncoupled spawn.

### Load XL boxes

Use `--payload KG` on an empty compatible configuration. The gateway distributes a whole number of kilograms across the stock boxes, up to 800 kg each.

| Model | Example config | Boxes | Max payload |
| --- | --- | ---: | ---: |
| van | deliverytruck | 6 | 4,800 kg |
| us_semi | t83s_cargobox | 10 | 8,000 kg |
| dryvan | 28ft | 6 | 4,800 kg |
| dryvan | 48ft or 53ft | 8, front and rear bays | 6,400 kg |

`python beam.py payload --id 1234` reads configured XL cargo and sums node weights for an estimate of total mass. Boxes that have fallen out can still be part of the vehicle's physics structure. Use `vandoors` for a physical count inside the active H-Series.

### Place vehicles and props

```powershell
python beam.py spawn dryvan --config 53ft --anchor 1234 --ahead 70 --yaw 90
python beam.py spawn cones --at 30 20 0.5 --heading 90 --level smallgrid --count 5 --spacing 2
```

The default origin is 20 m ahead of the player. Use `--anchor ID` to measure from another vehicle and `--ahead`, `--right`, `--up` for signed metre offsets. Positive `--yaw` turns right. With `--at X Y Z`, supply world elevation and optionally a clockwise `--heading` from +Y toward +X. Use `--level` to guard against the wrong map. Rows extend sideways in the resulting orientation, or forward with `--along`. Check the returned reference positions and headings. Terrain and clearance can shift vehicles, and rows do not follow bends.

### Operate individual doors

```powershell
python beam.py door --id 1234
python beam.py door --id 1234 --open cargoDoorRLCoupler cargoDoorRRCoupler
python beam.py door --id 1234 --close cargoDoorRLCoupler
```

Omit the ID for the player. Use names from the vehicle's own readout. This works with recognized advanced coupler controllers that expose measurable latch nodes. The client checks gaps in metres. An open gap confirms movement, and a small closing gap confirms proximity. Damage or obstructions can prevent latching.

## Local split-screen

Install with `python deploy.py seats-install`. Check players individually with `python beam.py seat 1` and `python beam.py seat 2`. Spawn a vehicle without `--enter`. Use `python beam.py seat 2 --enter 1234` with the actual unoccupied gateway ID. To connect a matching fifth-wheel trailer before entry, add `--trailer 5678` with its spawned ID. The old vehicle remains in the world. Other commands default to Player 1. Remove this companion with `python deploy.py seats-remove` while the game is closed.

With `python deploy.py wagon-install`, use `python beam.py view 2 --scale 2` to double Player 2's orbit distance. Use `python beam.py wagon 2` to check couplings and hay counts. While stopped with space behind, `python beam.py wagon 2 --add` extends a modern fifth-wheel train. It can replace an empty gateway dry van with a matching hitch-equipped copy. Use `python beam.py wagon 2 --load ID` once per empty dry van for a loose layer of round bales. Inspect the chain again and use `door --id ID` to operate the chosen trailer. Remove with `python deploy.py wagon-remove` while the game is closed.

### Enclosed car transport

To hitch a new trailer without switching seats, install the seats companion and run `python deploy.py hitch-install`. Stop the tractor with clear space behind it, then run `python beam.py hitch 2 dryvan --config 48ft_loadingramp` for Player 2. This checks the modern fifth-wheel connection. Use `python deploy.py hitch-remove` with the game closed to remove the companion.

With the seats companion installed, use `python deploy.py carrier-install`. Stop on level ground with the loading area clear. Check the vehicle IDs with `seat 2`, `wagon 2` and `status`. For a requested replacement, `python beam.py carrier 2 --replace FIRST_ID DOLLY_ID LAST_ID --lower` swaps the listed gateway trailers and dolly for a 48 ft ramp dry van. Use actual IDs, starting with the connected trailer. This removes nearby gateway bales, including any in the approach. It leaves the tractor and player assignments in place.

Use `python beam.py carrier 2` to read ramp reach and tip heights in metres. Use `--lower` or `--raise` without `--replace` to operate the existing trailer while stopped. Check the ramp is clear before raising it. The vehicle inside remains loose. Use `python deploy.py carrier-remove` with the game closed to uninstall this companion.

## Road trains

The optional `codexroadtrain.zip` companion adds `python beam.py train` to inspect every coupled unit. Use `python beam.py train --add` while stopped with physics running and clear space behind you. Each call appends one 28-foot dry van, inserting a converter dolly if the last trailer has a pintle hitch. Start with a modern fifth-wheel tractor. Check the chain after each addition. A failed attachment can leave a loose unit, so inspect `nearby` before retrying.

Install the companion with `python deploy.py train-install` after installing the main gateway. Use `python deploy.py train-remove` with the game closed to remove just the companion. The full uninstall removes both ZIPs.

If the client cannot connect, check that the mod is active in BeamNG and that the game has reached its menu. Check `beamng.log` in the user folder for `codexdrive` and port 29841. A Codex sandbox may block loopback and require permission to run the client. If a request times out, use `status` or `nearby` to check the outcome before repeating it.

## Trailer doors and camera

The removable `codexcargo.zip` companion adds `python beam.py doors --open` for the last dry van in a road train. It uses the train companion to verify which van is last. Run `python beam.py doors` to read the distance between each door and its latch in metres.

Read the driving camera with `python beam.py camera`. Set the orbit distance with `python beam.py camera --distance 25.5`. This selects orbit mode if needed. The actual position can differ slightly as the camera follows the truck.

### Automatic trailer view

Install or update the wagon companion with `python deploy.py wagon-install` while BeamNG is closed. After a confirmed hookup, the client widens the towing player's active orbit camera for trailers measuring at least 12 m (about 40 ft) and for multi-trailer trains. It sums the lengths of the connected units, including dollies, adds 10 m for the tractor and viewing space, rounds up to whole metres and caps the target at 120 m. An existing wider view stays put. Cockpit and other camera modes stay active.

This applies to `attach`, `hitch`, entering a towing vehicle with `seat --enter`, `carrier --replace`, `train --add` and `wagon --add`. Add `--keep-camera` to skip the adjustment. For an existing trailer, run `python beam.py view 2 --fit-trailer` for Player 2 or substitute the driver's number. The client verifies changed distances. If only the camera check fails, the hitch result is still valid. Retry the view command alone.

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

Also tested on Small Grid with the Percheron, H-Series, T-Series and 28, 48 and 53 ft dry vans. Run `python -m unittest -v` for offline tests. Install `lupa` in a development virtual environment for the optional LuaJIT gateway tests. Set `$env:BEAMNG_LIVE='1'` in the same PowerShell session to include three read-only checks against the running game.
