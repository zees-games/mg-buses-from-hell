extends "bfh_game_lookout.gd"
## The bowl's loose toys: built from the arena's ring, pushed by the people who walk into them.

## gs-props' `sv_toys*`, bound by the module (REPLICATED) and followed by a client.
var toy_rules: GSPropBodyRules = GSPropBodyRules.new()

## The bowl's toys (gs-props' loose ones: beach balls, barrels, a tyre), on a ring the arena works
## out from its build (`BfhArena.toy_placements`), so both ends place the same toys in the same
## order.
var toys: GSPropBodyBox = null

## The bowl's toys are about to go (the arena is rebuilt), and are built: what the bridge
## releases and pairs their entities on.
signal toys_clearing()
signal toys_built()

## A toy made a sound, on whichever end draws it.
signal toy_sound(id: StringName, at: Vector3, strength: float)

## The collision bit a loose toy is on (layer 10): nothing else here uses it, and a person's
## motor (layer 1) never collides with it. Buses, crates and the bowl are all on layer 1.
const TOY_LAYER := 1 << 9

func _build_toys() -> void:
	# The box stays across rebuilds (`reuse_toys`): last layout's toys are moved to this one's
	# slots rather than freed and made again. The bridge takes its entities off them first.
	if toys != null:
		toys_clearing.emit()
	if toys == null:
		toys = _make_toy_box()
	toys.authoritative = authoritative
	toys.rules = toy_rules
	toys.gravity = 20.0
	toys.kill_y = -30.0
	toys.loose_layer = TOY_LAYER
	toys.loose_mask = 1 | TOY_LAYER
	toys.solid_layer = 1
	toys.solid_mask = 1
	toys.footprint_layer = 0
	toys.aim_mask = 1 | TOY_LAYER
	var built := toys.build(arena.toy_placements())
	if not built.ok:
		GSLog.warn(CHANNEL, "the bowl's toys would not build", {"why": built.error.message})
	toys_built.emit()


## The toy box, made once and kept: in the tree, reusing its toys, its sounds passed on.
func _make_toy_box() -> GSPropBodyBox:
	var box := GSPropBodyBox.new()
	box.name = "Toys"
	box.reuse_toys = true
	add_child(box)
	var _sounds := box.sound.connect(_on_toy_sound)
	return box


func _on_toy_sound(id: StringName, at: Vector3, strength: float) -> void:
	toy_sound.emit(id, at, strength)

## Who walks into the toys this tick, one row each.
var _push_feet := PackedVector3Array()
var _push_velocities := PackedVector3Array()
var _push_radii := PackedFloat64Array()
var _push_heights := PackedFloat64Array()

## Everybody against the toys after they moved: a walk into a ball sends it on. Buses and crates
## meet them in the solver; a person, whose motor never sees them, through this. Server side.
func _advance_toys(delta: float) -> void:
	if toys == null or toys.count() == 0:
		return
	_push_feet.clear()
	_push_velocities.clear()
	_push_radii.clear()
	_push_heights.clear()
	for id: StringName in players:
		var player: BfhPlayer = players[id]
		if player.riding or (player.health != null and not player.health.alive):
			continue
		var state := player.controller.state
		var tunables := player.controller.tunables
		_push_feet.append(state.position)
		_push_velocities.append(state.velocity)
		_push_radii.append(tunables.radius if tunables != null else 0.35)
		_push_heights.append(lerpf(tunables.stand_height, tunables.crouch_height, state.crouch_fraction) if tunables != null else 1.8)
	if toys.has_method(&"push_all"): # perf-lint: allow dynamic_call one a tick; gs-props before API 15 has no push_all
		var _pushed: int = toys.call(&"push_all", _push_feet, _push_velocities, _push_radii, _push_heights) # perf-lint: allow dynamic_call one a tick
	else:
		for i in _push_feet.size():
			var _pushed := toys.push_from(_push_feet[i], _push_velocities[i], _push_radii[i], _push_heights[i])
	toys.advance(delta)
