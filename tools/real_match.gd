extends GSGameRealMatch

## Buses-from-Hell's real-match capture on gs-game's shared GSGameRealMatch (docs/real-match.md there): the shipped client offline with bots, one stretch of play.
## The game has no map picker, so it plays the map it boots into.

var _background_asks := 0


## A menu still is of the runner and the buses bearing down: drivers sit hidden inside, so the bus bodies stand for them.
func _background_actors() -> Array:
	var game: Object = client.get("game")
	var out: Array = []
	var me: Node3D = client.get("player") as Node3D
	if me != null and is_instance_valid(me):
		out.append(me)
	for id: int in game.get("_bus_ids"):
		var bus: Object = game.vehicles.get_vehicle(id)
		if bus != null and bus.is_alive() and bus.body() != null:
			out.append(bus.body())
	if _background_asks % 10 == 0:
		print("REALMATCH_BG buses %d live %s at %s" % [out.size() - 1, game.match_node.is_live(),
			out.map(func(n: Node3D) -> Vector3: return n.global_position.round())])
	_background_asks += 1
	return out
