extends "bfh_game_pilot.gd"
## What the buses do to the bowl: run runners over, break props, get unstuck and upright, and what a blast does.

const BfhReach := preload("bfh_reach.gd")
const BfhSounds := preload("bfh_sounds.gd")

const CHANNEL := "bfh.game"

const TEAM_DRIVERS := 1
const TEAM_RUNNERS := 2

## A barrel went off. The client draws it; this decides it.
signal barrel_exploded(at: Vector3, radius: float)

## Something in the bowl made a noise worth hearing: one of `BfhSounds.WORLD`, where it happened.
signal noise(id: StringName, at: Vector3)

## A bus touched a runner. [param lethal] is whether they are out, read AFTER the damage
## rather than predicted from the speed — a runner an admin has put in god mode is hit at
## a lethal speed and is not flattened.
signal run_over(player_id: StringName, by: StringName, lethal: bool)

## A bus drove into a prop, at speed or stuck on it. [param by] is its driver, or empty.
signal bus_struck(instance_id: int, by: StringName)

var props: GSPropSpawner = null
var prop_damage: GSPropDamage = null

var combat: GSCombatManager = null

## player id -> team, for the sides that outlive a round.
var sides: Dictionary = {}

var _bus_ids: Array[int] = []

## Whether a player's client is still behind its loading cover: `func(player_key: StringName) -> bool`.
## The server module fills it from gs-game's roster; unset (offline, a suite, a bot) nobody is
## loading, so every offline suite is unchanged. A covered client froze itself and cannot see.
var loading_fn: Callable = Callable()

## Whether this instance decides anything. A client sets this false.
@export var authoritative: bool = true

static var _who: RefCounted = GSNativeHooks.make(&"GSSimSides", "nobody is counted on a side")


## A bus that touched somebody, and what that costs them. `bfh_game_scan.gd` asks gs-sim who is near first; this is the spec.
func _check_bus_impacts(delta: float) -> void:
	for instance_id in _bus_ids:
		_bus_turn(instance_id, delta)

## One bus's whole turn: who and what it drove into.
func _bus_turn(instance_id: int, _delta: float) -> void:
	var bus := vehicles.get_vehicle(instance_id)
	if bus == null or not bus.is_alive():
		return
	var body := bus.body()
	if body == null:
		return

	var bus_velocity := bus.velocity()
	var driver_id := driver_of(instance_id)
	_hit_runners(body, bus_velocity, driver_id)
	_break_props_under(bus, bus_velocity.length(), driver_id)

## Every runner against one bus, or only those listed after [param after].
func _hit_runners(body: Node3D, bus_velocity: Vector3, by: StringName, after: StringName = &"") -> void:
	var roof := _roof_of(body)
	var waiting := after != &""
	for id: StringName in players:
		if waiting:
			waiting = id != after
			continue
		var _hit := _touch(id, body, roof, bus_velocity, by)

## One player against one bus; true when it hit them.
func _touch(id: StringName, body: Node3D, roof: float, bus_velocity: Vector3, by: StringName) -> bool:
	var player: BfhPlayer = players[id]

	if player.riding or player.health == null or not player.health.alive:
		return false
	if int(sides.get(id, 0)) == TEAM_DRIVERS:
		return false

	var offset := player.global_position - body.global_position
	# A crude bound rather than a physics contact: the bus is a 2.5 x 2.6 x 9 box and this is the
	# sphere around it. Deliberately generous, because a miss that should have been a hit is the
	# complaint this game would actually get, and a hit is checked against closing speed anyway.
	if offset.length() > BUS_REACH:
		return false

	# [b]And nothing above the roof, which the sphere cannot tell.[/b] A sphere round a box that is
	# wider than it is tall reaches over the top of it: a runner standing three crates up, with a bus
	# driving past the foot of the stack, was 3.2 m from its centre and killed — by a vehicle whose.
	if player.global_position.y > roof + BUS_ROOF_MARGIN:
		return false

	# [b]Along the offset, not against it.[/b] `offset` runs from the bus to the player, so a bus
	# moving toward them has a POSITIVE component along it.
	var closing := (bus_velocity - player.controller.state.velocity).dot(offset.normalized())
	if closing < 1.0:
		return false

	_bus_hit(player, by, closing, offset)
	return true

## The top of a bus's hull in world height, from its own collider.
func _roof_of(body: Node3D) -> float:
	var hull := body.get_node_or_null(^"Collision") as CollisionShape3D
	if hull == null or not (hull.shape is BoxShape3D):
		return body.global_position.y + 3.0
	var top := hull.position + Vector3(0.0, (hull.shape as BoxShape3D).size.y * 0.5, 0.0)
	return (body.global_transform * top).y

## How far above the roof a runner's feet can be and still be hit: a bus bouncing on
## its springs, and a runner a few centimetres off the crate they are running across.
const BUS_ROOF_MARGIN := 0.25

## How near a bus's centre a runner is touched, how far above or below it a prop is, and the speed it breaks one at.
const BUS_REACH := 4.2
const BUS_HALF_HEIGHT := 2.5
const BUS_BREAK_SPEED := 4.0

## Whether [param player] is behind a loading cover and so may not be hurt. Only the two
## hazards (a bus, a barrel's blast) ask; an admin's slay or slap goes straight to gs-combat.
func is_loading(player: BfhPlayer) -> bool:
	return loading_fn.is_valid() and bool(loading_fn.call(player.player_id))

func _bus_hit(player: BfhPlayer, by: StringName, closing: float, offset: Vector3) -> void:
	# Before the damage, the knock and the sound: a hit that did not happen leaves no trace.
	if is_loading(player):
		return

	var lethal := closing >= config.bus_lethal_speed
	var amount := config.runner_health * 2.0 if lethal else closing * config.bus_bump_damage

	var attacker := 0
	if players.has(by):
		attacker = (players[by] as BfhPlayer).entity_id

	var damage := GSDamage.make(attacker, player.entity_id, amount, null)
	damage.point = player.global_position
	damage.direction = offset.normalized()
	# What killed them, for how the body falls (`decide_death`): a bus throws it.
	damage.context = {"why": KILLED_BY_BUS}
	combat.apply_damage(damage)

	# Whether it put them down, from the health rather than from `lethal`: a runner in an
	# admin's god mode is hit at a killing speed and is not out, and a sound or a statistic
	# that said otherwise would be describing a different game from the one on screen.
	var down := player.health != null and not player.health.alive
	run_over.emit(player.player_id, by, down)
	noise.emit(BfhSounds.RUNNER_DOWN if down else BfhSounds.RUNNER_HIT, player.global_position)

	# Knocked away whether or not it killed them, because a bus that passes through
	# somebody standing still and leaves them standing still is the one thing in this
	# game that would look broken from every angle.
	player.controller.state.velocity += offset.normalized() * closing * 0.6

func _break_props_under(bus: GSVehicleInstance, speed: float, by: StringName) -> void:
	if speed < BUS_BREAK_SPEED or prop_damage == null:
		return
	var into_bus := bus.body().global_transform.affine_inverse()
	for prop in props.live_props():
		var _broke := _strike(prop, into_bus, speed, by)

## Whether [param prop] stands inside the bus's box.
func _is_under(prop: GSPropInstance, into_bus: Transform3D) -> bool:
	if not prop.is_alive():
		return false
	var prop_body := prop.body()
	if prop_body == null:
		return false

	var local := into_bus * prop_body.global_position
	if absf(local.x) > BUS_HALF_WIDTH or absf(local.z) > BUS_HALF_LENGTH:
		return false
	# Vertically too, or a bus passing under a ledge takes out whatever is standing
	# on top of it.
	return absf(local.y) <= BUS_HALF_HEIGHT

## One prop against one bus at [param speed]; true when it broke.
func _strike(prop: GSPropInstance, into_bus: Transform3D, speed: float, by: StringName) -> bool:
	if not _is_under(prop, into_bus):
		return false
	# Before the impact, which may break it: whoever put this crate here is credited
	# with the bus finding it, whether or not it survives the finding.
	bus_struck.emit(prop.instance_id, by)
	return prop_damage.impact(prop.instance_id, speed, by)

## Breaks whatever lies under the bus's footprint.
func _clear_props_under(bus: GSVehicleInstance, by: StringName) -> void:
	if prop_damage == null:
		return
	var into_bus := bus.body().global_transform.affine_inverse()
	for prop in props.live_props():
		if not _is_under(prop, into_bus):
			continue
		bus_struck.emit(prop.instance_id, by)
		prop_damage.break_now(prop.instance_id, by)

## Every bus's stuck and upside-down clock, kept by gs-sim's `GSSimBusPilot`, and what each that ran out asks for.
func _run_clocks(delta: float) -> void:
	if not _has_pilot():
		return
	# perf-lint: allow dynamic_call one a tick
	_pilot.call(&"set_patience", config.bus_pinned_radius, config.bus_pinned_seconds, config.bus_stuck_break_seconds,
		config.bus_stuck_hop_seconds, config.bus_stuck_reset_seconds)
	var due: PackedInt64Array = _pilot.call(&"clocks", vehicles._vehicles, _bus_ids, delta) # perf-lint: allow dynamic_call one a tick
	for at in range(0, due.size(), 2):
		_free_bus(vehicles.get_vehicle(due[at]), due[at + 1])

## What `GSSimBusPilot.clocks` asks for a bus that is throttling and going nowhere, or lies on its roof.
const CLOCK_HOP := 2
const CLOCK_RESTART := 3
const CLOCK_UPRIGHT := 4

func _free_bus(bus: GSVehicleInstance, event: int) -> void:
	if event == CLOCK_UPRIGHT:
		_roll_back(bus)
		return
	# Whatever is under it, at any speed: the bus is not hitting the crate, it is sitting on it.
	_clear_props_under(bus, driver_of(bus.instance_id))
	var body := bus.body()
	if event == CLOCK_HOP:
		# A short hop back the way it came, off a concrete block that cannot be broken or pushed.
		var behind := body.global_basis.z
		behind.y = 0.0
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.global_position += behind.normalized() * config.bus_stuck_hop_metres + Vector3.UP * 0.4
		GSLog.debug(CHANNEL, "a stuck bus hopped back", {"bus": bus.instance_id})
	elif event == CLOCK_RESTART:
		var at := arena.bus_start(maxi(_bus_ids.find(bus.instance_id), 0), maxi(_bus_ids.size(), 1))
		_stand_bus(body, Vector3(-at.x, 0.0, -at.z), at)
		GSLog.info(CHANNEL, "a bus was put back on its start line", {"bus": bus.instance_id})

## A bus that has rolled over is put back on its wheels where it lies, facing the way it was.
func _roll_back(bus: GSVehicleInstance) -> void:
	var body := bus.body()
	var facing := -body.global_basis.z
	facing.y = 0.0
	_stand_bus(body, facing, body.global_position + Vector3(0.0, 1.0, 0.0))
	GSLog.info(CHANNEL, "a bus was rolled back onto its wheels", {"bus": bus.instance_id})

func _stand_bus(body: RigidBody3D, facing: Vector3, at: Vector3) -> void:
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.global_transform = Transform3D(
		Basis.looking_at(facing.normalized()) if facing.length() > 0.01 else Basis.IDENTITY, at)

## Who is driving the bus with this instance id, or an empty name.
func driver_of(instance_id: int) -> StringName:
	return _who.rider_of(players, ride._rider_vehicle, instance_id) if _who != null and ride != null else &""

## A barrel went off. gs-props described the blast; this is what it does to people.
func _on_prop_exploded(
	at: Vector3, radius: float, damage_amount: float, force: float, by: StringName
) -> void:
	barrel_exploded.emit(at, radius)

	var attacker := 0
	if players.has(by):
		attacker = (players[by] as BfhPlayer).entity_id

	for id: StringName in players:
		var player: BfhPlayer = players[id]

		if player.health == null or not player.health.alive or player.riding or is_loading(player):
			continue

		var offset := player.global_position - at
		var distance := offset.length()

		if distance > radius:
			continue

		var falloff := 1.0 - (distance / radius)
		var damage := GSDamage.make(
			attacker, player.entity_id, damage_amount * falloff, null
		)
		damage.point = player.global_position
		damage.direction = offset.normalized() if distance > 0.01 else Vector3.UP
		damage.context = {"why": KILLED_BY_BARREL}
		combat.apply_damage(damage)

		# Thrown, and a barrel is the only thing in the game that throws a runner UPWARD — two metres from
		# the hammer's reach, past any jump, which is why a barrel is worth standing near as well as away
		# from. See docs/map.md, "What a runner can climb".
		var push := damage.direction * force * falloff * 0.004
		push.y = 0.0
		var state := player.controller.state
		state.velocity += push
		state.velocity.y = maxf(
			state.velocity.y, BfhReach.launch_speed(config.gravity, config.barrel_lift_height * falloff)
		)
		# [b]And off the ground, or none of that survives the tick.[/b] A velocity added to a runner the
		# motor still has as GROUND is snapped back onto the sand before it moves them — which is what
		# this did for nine days, and a barrel lifted people 7 cm.
		state.mode = GSFpsState.Mode.AIR
		state.time_since_grounded = 1000.0

## What a lethal hit was, on [member GSDamage.context] as `why`: run over, or thrown by a blast.
const KILLED_BY_BUS := &"bus"
const KILLED_BY_BARREL := &"barrel"
