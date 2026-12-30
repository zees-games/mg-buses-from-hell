extends RefCounted

## The players' movement tick as one native loop: gs-player-controller's roster rows (its API 88), one row a player.
## Riding a prop comes after everybody has moved, for those on one (gs-sim's [code]GSSimBusesTick[/code]).
## [method ready] is false on an older addon or without the native class: the game then calls [method each].

const BfhPlayer := preload("bfh_player.gd")
const ROSTER_ROWS := "res://addons/gs_player_controller/fp/nodes/gs_fps_roster_rows.gd"

var _rows: RefCounted = null
## The game's half of the tick (gs-sim).
var _native: Object = GSNativeHooks.make(&"GSSimBusesTick", "nobody rides a prop")
var _seated: Array[BfhPlayer] = []
var _stale := true
## Whether the players' own `simulated` handler is off, the after-move being done here.
var _taken := false


func _init() -> void:
	if ResourceLoader.exists(ROSTER_ROWS):
		_rows = (load(ROSTER_ROWS) as GDScript).new()


## Somebody joined or left: the rows are made again before the next tick.
# hot-script: runs when somebody joins or leaves, not per tick
func reseat() -> void:
	_stale = true
	release()


## Whether [method tick] may run for [param players] now.
# hot-script: one question to the addon a tick, no loop over players
func ready(players: Dictionary) -> bool:  # perf-lint: allow untyped_array the game's own table
	if _rows == null or _native == null:
		return false
	if _stale:
		_seat(players)
	var able: bool = _rows.call(&"ready")  # perf-lint: allow dynamic_call an addon script older pins lack; once a tick
	if able != _taken:
		_take(able)
	return able


## Hands the players' after-move to the rows, or back to each controller's signal.
# hot-script: one flag test a tick; acts only when the rows stop being used
func release() -> void:
	if _taken:
		_take(false)


# hot-script: runs when the rows start or stop being used, not per tick
func _take(taken: bool) -> void:
	_taken = taken
	for player in _seated:
		if is_instance_valid(player):
			player.hear_ticks(not taken)


# hot-script: runs once after a join or a leave, not per tick
func _seat(players: Dictionary) -> void:  # perf-lint: allow untyped_array the game's own table
	_stale = false
	_seated.clear()
	var controllers: Array[GSFpsController] = []  # perf-lint: allow alloc once per join
	var nodes: Array[Node3D] = []  # perf-lint: allow alloc once per join
	for key: StringName in players:
		var player: BfhPlayer = players[key]
		_seated.append(player)
		controllers.append(player.controller)
		nodes.append(player)
	_rows.call(&"set_rows", controllers, nodes)  # perf-lint: allow dynamic_call an addon script older pins lack; once per join


## Ticks everybody: commands, the movement, then the rides and the hammers, all in gs-sim.
# native-twin: GSSimBusesTick.tick
func tick(tick_number: int, delta: float) -> void:
	_native.tick(_rows, _seated, tick_number, delta)


## Everybody's tick through their own controllers, for a world where [method tick] may not run.
# native-twin: GSSimBusesTick.each
func each(players: Dictionary, tick_number: int, delta: float) -> void:  # perf-lint: allow untyped_array the game's own table
	if _native != null:
		_native.each(players, tick_number, delta)
