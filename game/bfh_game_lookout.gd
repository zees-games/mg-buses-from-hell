extends "bfh_game_scan.gd"
## The bot drivers' tick: gs-sim's `GSSimBusPilot` drives every bus with a stand-in at its wheel in one call, with the bowl's
## `GSSimBusRoads` and the blocks in `GSSimBusLookout`. This file hands it what changed and sounds the horns it asks for.

## What a game may override to choose whom the bots chase; its own list is then handed over each tick.
const CHASE_HOOKS: PackedStringArray = ["runners", "_players_on"]

var _lookout: RefCounted = null
var _lookout_asked := false
var _own_chase := false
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
		runners() if _own_chase else null, arena.routes_through_streets(), delta)
	for key: Variant in horns:
		var _sounded := sound_horn(players[key])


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
		if GSSim.has(&"bus_lookout"):
			_lookout = ClassDB.instantiate(GSSim.MODULES.get(&"bus_lookout", &""))  # perf-lint: allow dynamic_call made once; MODULES.get keeps an older gs-sim parsing
	return _lookout != null


## `bfh_game.gd`, the last script this repository ships, from the chain of the one that runs.
func _shipped_script() -> Script:
	var at: Script = get_script()
	while at.get_base_script() != null and at.resource_path.get_file() != "bfh_game.gd":
		at = at.get_base_script()
	return at
