extends "bfh_game_scan.gd"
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

var _lookout: RefCounted = null
var _lookout_asked := false
var _own_chase := false
var _own_quarry := false
var _own_drive := false
## The live list whose blocks the library holds.
var _lookout_props: Array[GSPropInstance] = []
## The bowl the pilot was handed.
var _pilot_roads: RefCounted = null
var _pilot_ready := false
var _knobs := PackedFloat64Array()


func _drive_buses(delta: float) -> void:
	if arena == null or vehicles == null or ride == null or not _has_pilot():
		return
	_set_pilot()
	# perf-lint: allow dynamic_call one a tick
	var horns: Array = _pilot.call(&"drive", arena, players, ride._rider_vehicle, vehicles._vehicles, sides,
		_chased(), arena.routes_through_streets(), delta)
	for key: Variant in horns:
		var _sounded := sound_horn(players[key])
	if _own_drive:
		_drive_own(delta)


## Whom the bots chase: null for the library to gather the runners, a game's own list, or a game's own pick for each bot.
func _chased() -> Variant:
	if _own_quarry and not _own_drive:
		var picked := {}  # perf-lint: allow all only for a game that overrides _nearest_runner
		var bots := _bot_drivers()
		for bot: BfhPlayer in bots:
			picked[bot.player_id] = _nearest_runner(bots[bot].position())
		return picked
	return runners() if _own_chase else null


## The bots at a wheel, each with its bus. Only for a game that overrides how they pick or drive.
func _bot_drivers() -> Dictionary[BfhPlayer, GSVehicleInstance]:
	var out: Dictionary[BfhPlayer, GSVehicleInstance] = {}
	for id: StringName in players:
		var player: BfhPlayer = players[id]
		if not player.riding or not player.is_bot:
			continue
		var bus := vehicles.get_vehicle(ride.vehicle_id_of(player.player_id))
		if bus != null and bus.is_alive():
			out[player] = bus
	return out


## The bots' buses, driven by the game's own [method _autopilot].
func _drive_own(delta: float) -> void:
	var bots := _bot_drivers()
	for bot: BfhPlayer in bots:
		var bus := bots[bot]
		var command := _autopilot(bot, bus, delta)
		bus.command = command
		if bus.chassis != null:
			(bus.chassis as GSVehicleChassis).drive(command, delta)


## One bot's command for this tick. The hook a game overrides: with an override every bot is asked here, else the library
## drives them all and this is never reached.
func _autopilot(player: BfhPlayer, bus: GSVehicleInstance, delta: float) -> GSVehicleCommand:
	# perf-lint: allow dynamic_call only for a game that overrides this and calls it back
	if bool(_pilot.call(&"autopilot", arena, bus.instance_id, bus, _nearest_runner(bus.position()),
			arena.routes_through_streets(), delta)):
		var _sounded := sound_horn(player)
	return bus.command


## The runner a bot at [param to] chases, or null. A hook, as [method _autopilot] is.
func _nearest_runner(to: Vector3) -> BfhPlayer:
	# perf-lint: allow dynamic_call as above
	return _pilot.call(&"nearest_runner", players, sides, runners() if _own_chase else null, to) as BfhPlayer


## The knobs may be turned while the game runs, so they go over every tick; the bowl and the blocks only when they changed.
func _set_pilot() -> void:
	arena.steer_clearance = config.bot_steer_clearance
	arena.route_clearance = config.bot_route_clearance
	var has_lookout := _has_lookout()
	var roads := arena.roads()
	if not _pilot_ready or not is_same(roads, _pilot_roads):
		_pilot_ready = true
		_pilot_roads = roads
		_pilot.call(&"set_game", roads, _lookout, GSFpsCommand.BUTTON_CROUCH, TEAM_RUNNERS, GSVehicleCommand.new) # perf-lint: allow dynamic_call only when the bowl changed
	if has_lookout and props != null:
		var live := props.live_props()
		if not is_same(live, _lookout_props):
			_lookout_props = live
			_hold_blocks()
	_turn_knobs(GSBotSettings.of(self).profile)


func _turn_knobs(skill: GSBotProfile) -> void:
	_knobs.resize(11)
	_knobs[0] = config.bus_top_speed
	_knobs[1] = config.bot_aim_past
	_knobs[2] = config.bot_horn_range
	_knobs[3] = config.bot_steer_clearance
	_knobs[4] = config.bot_ramp_speed
	_knobs[5] = config.bot_ramp_leg_speed
	_knobs[6] = config.bot_unwedge_after
	_knobs[7] = config.bot_unwedge_seconds
	_knobs[8] = config.bot_route_replan
	_knobs[9] = skill.aggression - _MEDIUM.aggression
	_knobs[10] = skill.prediction - _MEDIUM.prediction
	_pilot.call(&"set_knobs", _knobs) # perf-lint: allow dynamic_call one a tick


func _hold_blocks() -> void:
	var blocks: Array[Node3D] = []
	for prop in _lookout_props:
		if prop.def.id == &"block" and prop.body() != null:
			blocks.append(prop.body())
	var _held: int = _lookout.call(&"set_blocks", blocks) # perf-lint: allow dynamic_call only when the props changed


## The library's lookout, asked for once.
func _has_lookout() -> bool:
	if not _lookout_asked:
		_lookout_asked = true
		_own_chase = GSNativeHooks.overridden(self, _shipped_script(), CHASE_HOOKS, "bus drivers' quarry")
		_own_quarry = GSNativeHooks.overridden(self, _shipped_script(), QUARRY_HOOKS, "one bus driver's quarry")
		_own_drive = GSNativeHooks.overridden(self, _shipped_script(), DRIVE_HOOKS, "bus drivers")
		_pilot.call(&"set_own_bots", _own_drive)  # perf-lint: allow dynamic_call once
		GSNativeHooks.moved(self, _shipped_script(), DRIVE_STEPS, "bus drivers' steps",
			"_autopilot, _nearest_runner, runners or the bot_* settings")
		GSNativeHooks.moved(self, _shipped_script(), CLOCK_STEPS, "bus clocks", "_run_clocks, _free_bus or _stand_bus")
		if GSSim.has(&"bus_lookout"):
			_lookout = ClassDB.instantiate(GSSim.MODULES.get(&"bus_lookout", &""))  # perf-lint: allow dynamic_call made once; MODULES.get keeps an older gs-sim parsing
	return _lookout != null


## `bfh_game.gd`, the last script this repository ships, from the chain of the one that runs.
func _shipped_script() -> Script:
	var at: Script = get_script()
	while at.get_base_script() != null and at.resource_path.get_file() != "bfh_game.gd":
		at = at.get_base_script()
	return at
