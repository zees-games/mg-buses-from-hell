extends RefCounted

const BfhConfig := preload("bfh_config.gd")

## The only weapon in the game, and it does not hurt people.

# No `const CHANNEL`. This is a value object that swings and emits: `hit` and `missed` are
# what a caller acts on, and a line per swing at two a second per player is a log nobody
# can read. The one thing worth keeping — that a crate broke — is gs-props'.

## A swing landed on a prop.
signal hit(instance_id: int, at: Vector3, broke: bool)

## A swing landed on nothing. Worth a signal because a miss is what an animation and
## a sound are for, and a hammer that is silent when it misses feels broken.
signal missed(at: Vector3)

var damage: float = 34.0
var reach: float = 2.4
var interval: float = 0.55
var push: float = 240.0

## Seconds until it can swing again.
var cooldown: float = 0.0

## Swings taken, for the scoreboard and for the suite.
var swings: int = 0
var breaks: int = 0


func configure(config: BfhConfig) -> void:
	damage = config.hammer_damage
	reach = config.hammer_reach
	interval = config.hammer_interval
	push = config.hammer_push


func ready_to_swing() -> bool:
	return cooldown <= 0.0


## Swing from [param origin] along [param direction].
const TOY_WHACK := 45.0


# hot-script: rules runs when a weapon, its art or its effects are built, picked or used. Per-tick work here: WRITE IT IN RUST.
func swing(
	world: Node3D,
	origin: Vector3,
	direction: Vector3,
	props: GSPropSpawner,
	prop_damage: GSPropDamage,
	carry: GSPropCarry,
	by: StringName,
	mask: int,
) -> bool:
	if _native == null or not ready_to_swing():
		return false
	return _native.swing(self, world, origin, direction, props, prop_damage, carry, by, mask)


var _native: RefCounted = GSNativeHooks.make(&"GSSimBusesTick", "the hammer cannot swing")


func describe() -> Dictionary:
	return {
		"damage": damage,
		"reach": "%.1f m" % reach,
		"swings": swings,
		"breaks": breaks,
		"ready": ready_to_swing(),
	}
