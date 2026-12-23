# Playing BeamNG.drive

For live game requests in this project, use the [beamng-drive skill](.agents/skills/beamng-drive/SKILL.md) and run `python beam.py` from this directory. Treat gameplay instructions as requests to operate the running game. Keep the player in control of the keyboard and mouse. Check the result before reporting success.

For mod development, `python -m unittest -v` runs offline. Changes under `mod/` need a fresh `python deploy.py install` with the game closed. Keep generated keys and installed ZIPs out of Git.
