extends "bfh_game_scan.gd"
## What a bot driver looks for each tick, with gs-sim's `GSSimBusLookout`: the block lying across its way and the runner
## nearest it. The script searches (`bfh_game_pilot.gd`) run with no library and for a game that overrides one of
## [constant LOOKOUT_HOOKS]; a game that overrides [method _block_ahead] or [method _nearest_runner] itself is asked instead.

## What a game may override that the native searches would step around.
const LOOKOUT_HOOKS: PackedStringArray = ["runners", "_players_on", "block_positions"]

## Off runs both searches in script.
var native_lookout := true

var _lookout: RefCounted = null
var _lookout_asked := false
## The live list whose blocks the library holds.
var _lookout_props: Array[GSPropInstance] = []
var _lookout_blocks: Array[Node3D] = []
## The living runners whose places the library holds, and only while the buses are being driven.
var _lookout_runners: Array[BfhPlayer] = []
var _lookout_feet := PackedVector3Array()
var _lookout_held := false


func _drive_buses(delta: float) -> void:
	_hold_runners()
	super(delta)
	_lookout_held = false


func _nearest_runner(to: Vector3) -> BfhPlayer:
	if not _lookout_held:
		return super(to)
	var row: int = _lookout.call(&"nearest", to) # perf-lint: allow dynamic_call one per bot bus, for a loop over the runners
	return _lookout_runners[row] if row >= 0 else null


func _block_ahead(at: Vector3, forward: Vector3, reach: float, to_goal: float) -> Vector3:
	if props == null or not native_lookout or not _has_lookout():
		return super(at, forward, reach, to_goal)
	var live := props.live_props()
	if not is_same(live, _lookout_props):
		_lookout_props = live
		_hold_blocks()
	if _lookout_blocks.is_empty():
		return Vector3.INF
	return _lookout.call(&"block_ahead", at, forward, reach, to_goal, BUS_HALF_WIDTH + BLOCK_ROOM) # perf-lint: allow dynamic_call one per bot bus, for a loop over the props


func _hold_blocks() -> void:
	_lookout_blocks.clear()
	for prop in _lookout_props:
		if prop.def.id == &"block" and prop.body() != null:
			_lookout_blocks.append(prop.body())
	var _held: int = _lookout.call(&"set_blocks", _lookout_blocks) # perf-lint: allow dynamic_call only when the props changed


## The runners stand still while the buses are driven, so one gathering serves every bus.
func _hold_runners() -> void:
	_lookout_held = false
	if not native_lookout or not _has_lookout():
		return
	_lookout_runners.clear()
	_lookout_feet.clear()
	for id: StringName in players:
		if int(sides.get(id, 0)) != TEAM_RUNNERS:
			continue
		var player: BfhPlayer = players[id]
		if player.health == null or not player.health.alive:
			continue
		_lookout_runners.append(player)
		_lookout_feet.append(player.global_position)
	_lookout.call(&"set_feet", _lookout_feet) # perf-lint: allow dynamic_call one a tick
	_lookout_held = true


## The library's lookout, asked for once: null with none, or for a game with its own runners or blocks.
func _has_lookout() -> bool:
	if not _lookout_asked:
		_lookout_asked = true
		if GSSim.has(&"bus_lookout") and not GSNativeHooks.overridden(self, _shipped_script(), LOOKOUT_HOOKS, "bus lookout"):
			_lookout = ClassDB.instantiate(GSSim.MODULES.get(&"bus_lookout", &""))  # perf-lint: allow dynamic_call made once; MODULES.get keeps an older gs-sim parsing
	return _lookout != null


## `bfh_game.gd`, the last script this repository ships, from the chain of the one that runs.
func _shipped_script() -> Script:
	var at: Script = get_script()
	while at.get_base_script() != null and at.resource_path.get_file() != "bfh_game.gd":
		at = at.get_base_script()
	return at
