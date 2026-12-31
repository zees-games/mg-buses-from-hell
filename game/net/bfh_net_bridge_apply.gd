extends "bfh_net_bridge_base.gd"
## The bowl a client builds from the server's word. What every other message does is native (gs-sim's
## buses_port/net/events.rs and roster.rs).

## The round whose swap this client's world has announced.
var _swap_heard_for: int = -1

## The server's bowl, built here if it is not the one this client has: from the HELLO on joining,
## and from a BOWL when the players' vote changed it between rounds.
# hot-script: hook join and bowl change only
func _adopt_map(radius: float, hook: String, west: float, district: String = "",
		south: bool = true, bowl: String = "") -> void:
	# Before the build: what hangs off `built` (the map menu's current row) reads the id.
	var renamed := bowl != "" and StringName(bowl) != game.bowl_id  # perf-lint: allow all join and bowl change only
	if renamed:
		game.bowl_id = StringName(bowl)  # perf-lint: allow all join and bowl change only
	if game.arena != null and (absf(game.arena.radius - radius) > 0.01
			or game.arena.district != district
			or game.arena.hook_layout != hook
			or game.arena.south_run != south
			or absf(game.arena.courtyard_west_lane - west) > 0.005):
		game.arena.hook_layout = hook
		game.arena.courtyard_west_lane = west
		game.arena.district = district
		game.arena.south_run = south
		game.arena.build(radius)
	if renamed:
		game.bowl_changed.emit(game.bowl_id)
