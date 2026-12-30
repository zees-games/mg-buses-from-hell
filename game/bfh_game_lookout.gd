extends "bfh_game_hazards.gd"
## The bot drivers' tick: gs-sim's `GSSimBusPilot` drives every bus with a stand-in at its wheel in one call, with the bowl's
## `GSSimBusRoads` and the blocks in `GSSimBusLookout`. This file hands it what changed and sounds the horns it asks for.

## What a game may override to choose whom the bots chase; its own list is then handed over each tick.
const CHASE_HOOKS: PackedStringArray = ["runners", "_players_on"]
## What a game may override to choose one bot's quarry, and to drive one bot's bus itself.
const QUARRY_HOOKS: PackedStringArray = ["_nearest_runner"]
const DRIVE_HOOKS: PackedStringArray = ["_autopilot"]
## Steps of the drivers and of the buses' clocks that run inside the library: an override of one is reported.
const DRIVE_STEPS: PackedStringArray = [
	"_set_pace", "_ensure_autopilot", "_horn_at_the_quarry", "_bound_for_the_ramp", "_back_off", "_street_path",
	"_turn_for_the_ramp", "_turn_round_for_the_ramp", "_ramp_turn_plan", "_ramp_turn_arrived", "_ramp_turn_begin_legs",
	"_ramp_turn_next_phase", "_ramp_turn_line", "_ramp_turn_legs", "_ramp_line_forward", "_end_blocked", "_bot_lead",
	"_round_the_blocks", "_block_ahead", "block_positions", "_hold_runners",
]
const CLOCK_STEPS: PackedStringArray = ["_unstick", "_upright"]
const TURN_STEPS: PackedStringArray = [
	"_bus_turn", "_hit_runners", "_touch", "_roof_of", "driver_of", "_break_props_under", "_is_under", "_strike",
]

var _lookout: RefCounted = null
var _lookout_asked := false
var _own_chase := false


## Reads the settings, the bowl, the props and everybody from this game, drives every bus and calls [method sound_horn].
# native-twin: GSSimBusPilot.drive_game
func _drive_buses(delta: float) -> void:
	if arena != null and _pilot != null:
		if not _lookout_asked:
			_setup_lookout()
		_pilot.drive_game(self, arena._roads if arena._has_roads() else null, GSBotSettings.of(self).profile, _MEDIUM, delta)


## One bot's command for this tick. The hook a game overrides: with an override every bot is asked here, else the library
## drives them all and this is never reached.
# native-twin: GSSimBusPilot.autopilot
func _autopilot(player: BfhPlayer, bus: GSVehicleInstance, delta: float) -> GSVehicleCommand:
	# perf-lint: allow dynamic_call only for a game that overrides this and calls it back
	if bool(_pilot.autopilot(arena, bus.instance_id, bus, _nearest_runner(bus.position()),
			arena.routes_through_streets(), delta)):
		var _sounded := sound_horn(player)
	return bus.command


## The runner a bot at [param to] chases, or null. A hook, as [method _autopilot] is.
func _nearest_runner(to: Vector3) -> BfhPlayer:
	# perf-lint: allow dynamic_call as above
	return _pilot.nearest_runner(players, sides, runners() if _own_chase else null, to) as BfhPlayer


## What the game overrides, and the library's lookout: once, before the first drive.
func _setup_lookout() -> void:
	_lookout_asked = true
	_own_chase = GSNativeHooks.overridden(self, _shipped_script(), CHASE_HOOKS, "bus drivers' quarry")
	_pilot.set_own_choices(_own_chase,
		GSNativeHooks.overridden(self, _shipped_script(), QUARRY_HOOKS, "one bus driver's quarry"))
	_pilot.set_own_bots(GSNativeHooks.overridden(self, _shipped_script(), DRIVE_HOOKS, "bus drivers"))
	GSNativeHooks.moved(self, _shipped_script(), DRIVE_STEPS, "bus drivers' steps",
		"_autopilot, _nearest_runner, runners or the bot_* settings")
	GSNativeHooks.moved(self, _shipped_script(), CLOCK_STEPS, "bus clocks", "_on_bus_freed or _on_bus_stood")
	GSNativeHooks.moved(self, _shipped_script(), TURN_STEPS, "bus hits", "_bus_hit or is_loading")
	_lookout = ClassDB.instantiate(&"GSSimBusLookout")
	_pilot.set_game(null, _lookout, GSFpsCommand.BUTTON_CROUCH, TEAM_RUNNERS, GSVehicleCommand.new)


## `bfh_game.gd`, the last script this repository ships, from the chain of the one that runs.
func _shipped_script() -> Script:
	var at: Script = get_script()
	while at.get_base_script() != null and at.resource_path.get_file() != "bfh_game.gd":
		at = at.get_base_script()
	return at
