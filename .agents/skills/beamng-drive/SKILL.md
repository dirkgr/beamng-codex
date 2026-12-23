---
name: beamng-drive
description: Control the running BeamNG.drive game on this PC from chat. Use for live Freeroam requests such as placing props, adding traffic, hitching trailers, spawning vehicles or checking what's nearby. Skip for general gameplay advice or mod development.
---

Run `python beam.py` from the BeamNG Plugin repository root with one of the subcommands below. This talks to localhost on the gaming PC. When Codex blocks loopback networking, use its normal permission flow for the client. No game console, public server or phone-side script is needed.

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
