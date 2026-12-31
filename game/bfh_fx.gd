extends Node

const BfhPaths := preload("bfh_paths.gd")
const BfhSounds := preload("bfh_sounds.gd")
const BfhBlast := preload("../fx/bfh_blast.gd")

## What a client draws that nothing simulates: today, a barrel going off.

const CHANNEL := "bfh.fx"

## The catalogue id of a barrel's blast.
const BLAST := &"barrel_blast"

## Where this game's effect scenes are, wherever it is mounted. Rebased where it is
## defined, for the reason docs/delivery.md gives.
static var BLAST_SCENE := BfhPaths.rebase("res://fx/bfh_blast.tscn")

## A blast's lifetime in gs-fx, in milliseconds. The scene fades out inside it.
const BLAST_MS := 1400

var fx: GSFxManager = null

## Splinters where a crate breaks. The crate's crack is already BfhAudio's, so this draws only.
var break_fx: GSFxBreak = null

## The last blast this client drew, or null. For a check and for `describe`.
var last_blast: Node3D = null

## How many blasts the world announced, and how many gs-fx drew.
var heard: int = 0
var drawn: int = 0

var _world: Node = null

## Draws the effects' frame and the third-person swings (gs-sim).
var _native: RefCounted = GSNativeHooks.make(&"GSSimBusesDraw", "nobody is seen swinging")

## How far from a swinging player's eye the swing's sound may be, metres: the swing is heard at the
## eye, so anything near it is the same player.
const SWING_MATCH_M := 0.5

## Third-person swings drawn, for the suite.
var swings_drawn: int = 0


## What the first blast would otherwise build and compile mid-round, for the first-spawn prewarm.
func warm_items() -> Array[Resource]:
	return BfhBlast.warm_items()


static func catalogue() -> GSFxCatalogue:
	var c := GSFxCatalogue.new()

	var blast := GSFxDef.new()
	blast.id = BLAST
	blast.scene_path = BLAST_SCENE
	blast.lifetime_ms = BLAST_MS
	blast.cost = 6
	blast.priority = 80
	# The whole bowl and then some: a runner on the far side still wants to see which
	# stack a barrel just took apart. Nine barrels are the most there ever are.
	blast.max_distance = 160.0
	blast.max_concurrent = 9
	c.add(blast)

	return c


## Builds the manager and listens to [param world].
func setup(world: Node) -> GSResult:
	_world = world

	fx = GSFxManager.new()
	fx.name = "Manager"
	fx.catalogue = catalogue()
	fx.config = GSFxConfig.new()
	# Not registered: a server and a client in one process, and the net suite, are two of
	# these, and a registry name is the last one's.
	fx.register_as_service = false
	add_child(fx)

	var built := fx.setup()
	if not built.ok:
		return built.wrap("the bowl's effects")

	# [b]Said out loud, because gs-fx will not.[/b] A scene it cannot find is a refusal
	# it logs at DEBUG — right for a pack still arriving, and exactly how an effect that
	# was never shipped goes unnoticed for good.
	var missing := fx.catalogue.missing_scenes()
	if not missing.is_empty():
		GSLog.warn(CHANNEL, "effect scenes missing; those effects will not draw", {
			"paths": ", ".join(missing),
		})

	break_fx = GSFxBreak.new()
	break_fx.name = "Break"
	break_fx.config.sounds = false
	add_child(break_fx)

	world.connect("barrel_exploded", _on_blast)
	world.connect("noise", _on_noise)
	return GSResult.success(self)


func _on_blast(at: Vector3, radius: float) -> void:
	heard += 1
	var node := fx.spawn(BLAST, Transform3D(Basis.IDENTITY, at))

	if node == null:
		return

	drawn += 1
	last_blast = node as Node3D
	if node.has_method("configure"):
		node.call("configure", radius)


func _on_noise(id: StringName, at: Vector3) -> void:
	if id == BfhSounds.CRATE_BREAK and break_fx != null:
		var _b := break_fx.burst("wood", at, Vector3.UP, 1.0)
	elif id == BfhSounds.HAMMER_SWING:
		# The noise carries only where the eye was, so the figure is found from it.
		if _native != null and _world != null and _native.draw_swing(_world, at, SWING_MATCH_M):
			swings_drawn += 1


func describe() -> Dictionary:
	return {
		"breaks": break_fx.spawned if break_fx != null else 0,
		"heard": heard,
		"drawn": drawn,
		"swings": swings_drawn,
		"live": fx.live_count() if fx != null else 0,
	}
