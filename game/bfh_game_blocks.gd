extends Node3D
## How a stand-in driver goes round the concrete blocks lying across its way.

const BfhPlayer := preload("bfh_player.gd")

## Half the width and length of a bus, in metres.
const BUS_HALF_WIDTH := 1.5
const BUS_HALF_LENGTH := 3.2


const NO_BLOCKS: Array[Vector3] = []


## Overridden by the game: where the concrete blocks lie. A bus cannot break one and can climb onto one.
func block_positions() -> Array[Vector3]:
	return NO_BLOCKS


## How far ahead a bot looks for a block (more at speed: a bus doing 14 m/s needs the room), the
## room it leaves beside one past the bus's half width, and the speed it allows itself at a block
## `ahead` metres off: `BLOCK_SPEED_BASE + ahead * BLOCK_SPEED_PER_M`.
const BLOCK_LOOK_AHEAD := 12.0
const BLOCK_LOOK_SECONDS := 1.2
const BLOCK_ROOM := 2.5
const BLOCK_SPEED_BASE := 4.0
const BLOCK_SPEED_PER_M := 0.8


## Bus instance id -> the block a bot is passing (xyz) and the side it chose (w: -1 left, 1 right).
var _bus_block_side: Dictionary[int, Vector4] = {}


## [param aim] (on the way to [param goal]) swung round the nearest block lying across the bus's way, or [param aim] itself, and slows the bot's driver for it.
## A block cannot be broken, so a bus that drives onto one sits high-centred on it until the stuck rule hops it off (`bfh_downtown`, `--pace-seed=12`:
## two seconds on open floor where an avenue crosses a street). Judged against the bus's heading, so a block beside the way is left alone.
func _round_the_blocks(player: BfhPlayer, bus: GSVehicleInstance, aim: Vector3, goal: Vector3) -> Vector3:
	var at := bus.position()
	var forward := -bus.body().global_basis.z
	forward.y = 0.0
	if forward.length() < 0.01:
		return aim
	forward = forward.normalized()
	var right := Vector3(-forward.z, 0.0, forward.x)
	var to_goal := Vector2(goal.x - at.x, goal.z - at.z).length()
	var nearest := _block_ahead(at, forward, maxf(BLOCK_LOOK_AHEAD, bus.speed() * BLOCK_LOOK_SECONDS), to_goal)
	if nearest == Vector3.INF:
		return aim
	var nearest_ahead := Vector3(nearest.x - at.x, 0.0, nearest.z - at.z).dot(forward)
	player.autopilot.target_speed = minf(player.autopilot.target_speed,
		BLOCK_SPEED_BASE + nearest_ahead * BLOCK_SPEED_PER_M)
	# The side nearer the aim when the block is first met, and the same side after: the aim moves as
	# the bus turns, and a bus swung back and forth between the two sides drives along the block.
	var room := BUS_HALF_WIDTH + BLOCK_ROOM + 1.0
	var held: Vector4 = _bus_block_side.get(bus.instance_id, Vector4.ZERO)
	var side_sign := held.w
	if side_sign == 0.0 or Vector3(held.x, held.y, held.z).distance_to(nearest) > 1.0:
		var left := nearest - right * room
		var right_of := nearest + right * room
		side_sign = -1.0 if left.distance_squared_to(aim) < right_of.distance_squared_to(aim) else 1.0
		_bus_block_side[bus.instance_id] = Vector4(nearest.x, nearest.y, nearest.z, side_sign)
	var detour := nearest + right * room * side_sign
	detour.y = aim.y
	return detour


## Where the nearest block lies across the way of a bus at [param at] facing the level unit [param forward]: a metre to
## [param reach] ahead and no further than [param to_goal]. [constant Vector3.INF] with none.
func _block_ahead(at: Vector3, forward: Vector3, reach: float, to_goal: float) -> Vector3:
	var right := Vector3(-forward.z, 0.0, forward.x)
	var nearest := Vector3.INF
	var nearest_ahead := reach
	for block in block_positions():
		var rel := block - at
		rel.y = 0.0
		var ahead := rel.dot(forward)
		if ahead < 1.0 or ahead >= nearest_ahead or ahead > to_goal:
			continue
		if absf(rel.dot(right)) > BUS_HALF_WIDTH + BLOCK_ROOM:
			continue
		nearest = block
		nearest_ahead = ahead
	return nearest
