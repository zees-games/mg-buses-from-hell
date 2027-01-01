extends RefCounted

## F9 spawn editing for mg-buses-from-hell: gs-game's [GSGameMapEditSpawns] over the bus starts, one point per driver (team "1"). The arena is the same every round; runners scatter at random and a late driver takes the ledge, neither authored, so neither is edited here.

const GAME_ID := "mg-buses-from-hell"
const META := &"spawn_model"


## The model over [param game]'s arena, kept on the game as meta so the big game script gains no field.
static func model_for(game: Node) -> GSGameMapEditSpawns:
	if not game.has_meta(META):
		var id_fn := func() -> String: return String(game.bowl_id)  # hot-script: hook callback for events, setup or a script override, not on a traced tick path. Per-tick work here: WRITE IT IN RUST.
		var base_fn := func(_map_id: String) -> Array: return make_points(game)  # hot-script: hook callback for events, setup or a script override, not on a traced tick path. Per-tick work here: WRITE IT IN RUST.
		game.set_meta(META, GSGameMapEditSpawns.make(GAME_ID, id_fn, base_fn))
	return game.get_meta(META)


## One point per bus: where it starts, facing the middle.
static func make_points(game: Node) -> Array[Variant]:
	var out: Array[Variant] = []
	if game.arena == null:
		return out
	var count := maxi(int(game.config.driver_count), 1)
	for i in count:
		var at: Vector3 = game.arena.bus_start(i, count)
		out.append({"id": "bus_%d" % i, "pos": at, "yaw": rad_to_deg(atan2(at.x, at.z)), "team": "1"})
	return out


## Where bus [param index] of [param count] starts: the arena's own, or where an F9 edit put its point.
static func make_spot(game: Node, index: int, count: int) -> Vector3:
	var own: Vector3 = game.arena.bus_start(index, count)
	if not game.has_meta(META):
		return own
	var model: GSGameMapEditSpawns = game.get_meta(META)
	var list: Variant = model.spawn_list("1", String(game.bowl_id))
	if list.size() != maxi(count, 1) or index >= list.size():
		return own
	return list[index]["pos"]


## Registers the model's profile set on [param wb] before it starts, adds [param wb] to [param host], and attaches F9 once its api exists (with_editor).
static func wire(game: Node, wb: GSGameWorkbench, host: Node, with_editor: bool) -> void:
	var model := model_for(game)
	model.register(wb)
	host.add_child(wb)
	if with_editor:
		model.attach_when_ready(host, wb, func() -> Camera3D: return host.get_viewport().get_camera_3d(), func() -> Node: return game.arena)
