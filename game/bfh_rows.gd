extends RefCounted

## The players' movement tick as one native loop: gs-player-controller's roster rows (its API 88), one row a player.
## Riding a prop comes after everybody has moved, for those on one (gs-sim's [code]GSSimBusesTick[/code]).
## On an older addon without the rows, everybody ticks through their own controllers, also in gs-sim.
## A subclass that declares [code]ready[/code], [code]tick[/code] or [code]each[/code] is called instead.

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

