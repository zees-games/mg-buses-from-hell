extends RefCounted

## The players' movement tick as one native loop: gs-player-controller's roster rows (its API 88), one row a player.
## Riding a prop comes after everybody has moved, for those on one ([method BfhPlayer.after_tick]).
## [method ready] is false on an older addon or without the native class: the game then ticks each player itself.

const BfhPlayer := preload("bfh_player.gd")
const ROSTER_ROWS := "res://addons/gs_player_controller/fp/nodes/gs_fps_roster_rows.gd"
## The rows' `After` values.
const AFTER_NEVER := 0
const AFTER_ALWAYS := 1
const AFTER_NEW_GROUND := 2

var _rows: RefCounted = null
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
	if _rows == null:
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


## Ticks everybody: commands, one native call for the movement, then the rides and the hammers.
# hot-script: gathers the game's own state (keys, carry) into columns; the walk is GSSimRosterLanes.run
func tick(tick_number: int, delta: float) -> void:
	var on := PackedByteArray()
	var after := PackedByteArray()
	for player in _seated:
		on.append(int(player.before_tick(delta)))
		var carry := player.carry
		after.append(AFTER_NEVER if carry == null else AFTER_ALWAYS if carry.toys != null else AFTER_NEW_GROUND)
	_rows.set(&"on", on)  # perf-lint: allow dynamic_call one column for everybody, once a tick
	_rows.set(&"after_rows", after)  # perf-lint: allow dynamic_call one column for everybody, once a tick

	var due: PackedInt64Array = _rows.call(&"tick", tick_number, delta)  # perf-lint: allow dynamic_call an addon script older pins lack; once a tick
	if not due.is_empty():
		var grounds: PackedInt64Array = _rows.get(&"grounds")  # perf-lint: allow dynamic_call one column for everybody, once a tick
		for row in due:
			var player := _seated[row]
			if player.after_tick():
				grounds[row] = player.controller.state.ground_id
		_rows.set(&"grounds", grounds)  # perf-lint: allow dynamic_call one column for everybody, once a tick

	for row in _seated.size():
		if on[row] != 0 and _seated[row].hammer != null:
			_seated[row].hammer.advance(delta)
