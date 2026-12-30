<p align="right"><a href="README.md">← Back to docs</a></p>

# Design notes moved out of the code

The longer reasoning that used to sit above code in the files below, kept here when the comment was cut to its summary. Each entry starts with the line that stayed in the code.

## `game/bfh_arena_layout.gd`

- Whether the south run is built. On in every shipped bowl; `headless_run` turns it off for the drives that need the whole south rim as open floor (a bus's straight, its brakes, a handbrake turn, which all run along z = 32) and which would otherwise have to dodge its end pillars. Layout, not a cvar, like [member hook_layout]: it travels in the HELLO and a client builds the server's.

## `game/bfh_module.gd`

- A stray doc fragment that sat above `_report_bowl` (it did not describe it): The cvar sets the world's rule objects own (ragdolls, toys, ambience, view, spectating), each bound under its addon's own names.

## `game/bfh_touch.gd`

- The phone's controls: gs-mobile's overlay driving the client's [GSFpsTouchSampler]. The buttons a phone needs to drive and swing: the hammer (the horn in a bus), jump and the handbrake. The left half of the screen is the sampler's steer pad (up and down are throttle and brake, sideways is the wheel) and the right half looks; [GSMobileControls] draws the stick, forwards the fingers and holds the buttons.

- Builds gs-mobile's overlay under [param parent] (a Control) over [param sampler]. The stick is the steer pad, the right half looks, jump and the handbrake hold their bits, the hammer goes to [param swing_fn] (takes `down: bool`). No crosshair is given, so auto-fire and aim assist have nothing to act on: this is not a shooter. [param client] fits the buttons to the phone's DPI.

## `tools/visual_qa.gd`

- Items: person_<letter>, hammer, bus, crate, barrel, bowl. `person_<letter>`: the six runners (a b c e f k) and the driver on foot (j), BfhFigure; f is a runner 2.5 m in front. `hammer`: f is the runner's own BfhViewmodel at the eye; t and o draw a runner holding and swinging it. `bus`: the bus standing, driving and turning; f is the cab eye the game spectates a driver from. `crate`, `barrel`: on a turntable; the barrel also goes off (BfhBlast) where it stood. `bowl`: the default map built in code, orbited from above; f stands on the sand by the wall.
