---
name: beamng-drive
description: Control the running BeamNG.drive game on this PC from chat. Use for live Freeroam requests such as customizing engines and cargo, placing props at coordinates, operating doors, adding traffic, hitching trailers, adjusting split-screen cameras or checking what's nearby. Skip for general gameplay advice or mod development.
---

Launch through Steam for controller support when asked to start BeamNG. Run `python beam.py` from the BeamNG Plugin repository root with one of the subcommands below. This talks to localhost on the gaming PC. When Codex blocks loopback networking, use its normal permission flow for the client. No game console, public server or phone-side script is needed.

Use `status` for context when needed. It reports player ID, speed in m/s, hitches, attached trailer ID, active traffic and gateway objects. A clear placement request can go straight to `spawn`. Positions are measured at execution. Keep replies short while the player drives.

| Request | Example arguments after `python beam.py` |
| --- | --- |
| Find a prop, vehicle or variant | `models`, `configs haybale` |
| See objects within 60 m | `nearby 60` |
| Three square bales across the road | `spawn haybale --config square --count 3 --ahead 35 --spacing 3` |
| Five cones along the left side | `spawn cones --count 5 --along --ahead 30 --right -3 --spacing 6` |
| Spawn and drive a tow-equipped pickup | `spawn pickup --config d25_crew_4wd_A --ahead 12 --enter` |
| Hitch a new utility trailer | `attach boxutility` |
| Hitch an existing trailer | `attach --id 1234` using the actual ID from `nearby` |
| Check the entire road train | `train` |
| Add one 28 ft dry van at the tail, inserting a dolly as needed | `train --add` |
| Open the active H-Series box van or check its cargo | `vandoors --open` or `vandoors` to count XL boxes physically inside |
| Open both rear doors of the last dry van | `doors --open` or `doors` to check latch gaps |
| Read the camera or set orbit distance in metres | `camera` or `camera --distance 25.5` |
| Stack 22 loose rounds in an empty last 28 ft dry van | Stop, open both doors, then `hay --load` once. Use `hay` to count remaining bales. |
| Release all fifth-wheel and pintle links in the road train | `release` |
| Enter a box van with 4,800 kg cargo | `heavyvan --spawn --ahead 15` or `heavyvan` to verify cargo |
| Span the Hirochi finish line with an empty 53 ft dry van | `finish --place` or `finish` to inspect the ends. See [map](../../../hirochi.svg). |
| Enter a race-turbo T-Series with 8 t of cargo on the Hirochi finish straight | `sprint --spawn` once or `sprint` to inspect installed parts and configured load. Each spawn adds a truck outside generic cleanup. |
| Release the trailer | `detach` |
| Set traffic to six or stop traffic | `traffic 6` or `traffic 0` |
| Pause or resume physics | `pause` or `resume` |
| Remove one gateway spawn | `clear 1234` using the actual ID |
| List maps or load from the main menu | `levels` or `freeroam small_island` |

- Distances are metres. Negative ahead means behind and negative right means left. Rows are centered on the requested point. BeamNG can shift spawns for clearance. Use `nearby` to check exact placement.
- Keep the current car unless asked to switch. Omit `--enter` for normal placements. Spawn 1–12 items per call. Use returned IDs to undo just the requested objects. Bare `clear` removes all eligible gateway spawns, skipping the player and coupled objects.
- Traffic replaces the AI group, up to 20 vehicles. For a relative change, check the active count first. Traffic is separate from `clear`.
- Hitch while stopped with physics running. If the car lacks a hitch, explain and offer the pickup. Existing trailer IDs move that trailer to the player. Avoid spawning a duplicate when a trailer is already present.
- The client waits for traffic, map and coupling confirmation. If a call times out, check `status` and `nearby` before taking further action. A trailer may have spawned without latching. Report any unconfirmed outcome clearly.

- For a road train, inspect `train` first. A fifthwheel_v2 tractor takes a 28 ft dry van directly. Its rear pintle hitch takes a converter dolly and another van. Use `train --add` once per additional van while stopped with clear space behind the tail. Verify the full chain before reporting success.

## Towing and split-screen

- After giving anyone a long trailer (about 40 ft or longer) or multiple trailers, check the towing player's third-person view as part of the hookup. The wagon companion automatically widens an active orbit view after a confirmed hitch. Read the returned `camera` result. Preserve cockpit and other modes and any already wider view. An explicit camera preference wins. Pass `--keep-camera` to leave framing alone or when applying a separate requested zoom.
- For an existing rig or if the camera check failed, run `view 2 --fit-trailer` with the correct player number. This uses the connected length plus 10 m and verifies any change. Never repeat a successful hitch just to adjust a camera. If the wagon companion is unavailable, use `camera` in single-player only and increase an active orbit distance to roughly 23 m for 40 ft, 25 m for 48 ft or 27 m for 53 ft. Avoid repeated doubling. In split-screen, use the player's own `view` command exclusively.
- Check `seat 1` and `seat 2` before split-screen changes. Plain `spawn --enter`, `attach` and presets target Player 1. For an existing tractor with an empty modern fifth wheel, use `hitch 2 dryvan --config 48ft_loadingramp`. Stop with about 20 m clear behind it. For a new truck, spawn without entry using `--at` or `--anchor`, then `seat 2 --enter TRUCK_ID --trailer TRAILER_ID` with unoccupied gateway IDs. Verify the requested player, trailer and view for each driver separately.
- Use `view 2` for a readout and `view 2 --scale 2` for an explicitly requested doubling. Use `wagon 2` to check all links and hay counts. Extend with `wagon 2 --add` while stopped with room behind the tail, before loading. It can replace an empty gateway dry van with a rear-hitch copy. Use `wagon 2 --load ID` once per empty dry van for loose bales, then verify counts. Use `door --id ID` for a specific trailer.
- For an enclosed car hauler use `dryvan --config 48ft_loadingramp`. On request to replace an existing gateway train, stop with the loading lane clear, verify IDs with `wagon 2` and `status`, then use `carrier 2 --replace FIRST_ID DOLLY_ID LAST_ID --lower` with applicable IDs only. This removes listed units and nearby gateway hay. Check `carrier 2` for reach and both edge heights. Use `carrier 2 --lower` or `carrier 2 --raise` while stopped with the ramp clear.

## Compose new setups

Prefer existing tools over new Lua. Use IDs from the current session. Run `status` or `nearby` to identify objects and read position and heading. For a connected trailer use its ID from `train`. Replace example ID 1234 with the real ID. The main gateway handles parts, placement, payloads and individual doors.

- Inspect `parts` for the player, `parts --id 1234 --find engine` for a vehicle, `parts --id 1234 --slot van_engine` for slot candidates, or `parts --model us_semi --config t83_drag --find turbo` for stock parts. Use raw tuning units and the reported ranges.
- Start a new build with `spawn MODEL --config CONFIG` or `spawn MODEL --like 1234` to copy parts and tuning of a live vehicle of that model. This leaves the original intact. Use `--enter` only when the player wants to drive the new vehicle. Copying does not carry over damage, paint or attachments.
- Combine repeatable `--part SLOT=PART`, `--part SLOT=` for removal, `--var NAME=NUMBER`, and `--copy CONFIG:SLOT,SLOT` for donor parts of the same model. Try `spawn us_semi --config t83s_cargobox --copy t83_drag:us_semi_engine,us_semi_turbo_large,us_semi_engine_ecu_large --payload 7500 --enter`. Check the returned applied settings and player ID. A failed verification removes the batch before entry.
- Add `--payload KG` to an empty box body. For `van --config deliverytruck` and `dryvan --config 28ft` use 1–4800 kg, for `us_semi --config t83s_cargobox` use 1–8000, for `dryvan --config 48ft` or `53ft` use 1–6400. To hitch a loaded trailer spawn it separately and use `attach --id` with its returned ID. `payload --id 1234` reports configured XL load even after a spill. Use `vandoors` for a physical check in an H-Series.
- For a specific door use `door` or `door --id 1234`, then pass the exact names to `door --id 1234 --open cargoDoorRLCoupler cargoDoorRRCoupler` or `--close`. Check latch gaps. A small gap alone cannot prove a damaged door locked.
- Add `--anchor 1234` to position relative to another vehicle. Adjust height with `--up` and rotate clockwise with `--yaw`. For example `spawn dryvan --config 53ft --anchor 1234 --ahead 70 --yaw 90`. To place at known world coordinates use `--at X Y Z --heading DEG --level MAP` instead of relative options. Heading is clockwise from +Y toward +X. Check the returned position and heading. The reference point can be offset from the center.
