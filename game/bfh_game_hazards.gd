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


## How far above the roof a runner's feet can be and still be hit: a bus bouncing on
## its springs, and a runner a few centimetres off the crate they are running across.
const BUS_ROOF_MARGIN := 0.25

## How near a bus's centre a runner is touched, how far above or below it a prop is, and the speed it breaks one at.
const BUS_REACH := 4.2
const BUS_HALF_HEIGHT := 2.5
const BUS_BREAK_SPEED := 4.0

## gs-sim's `GSSimBuses`: which runners each bus hits and which props it drives into. A game changes what a hit does
## in [method _bus_hit] and [method is_loading], or writes a step of the turn itself: [method driver_of],
## [method _hit_runners], [method _roof_of], [method _touch] and [method _break_props_under] are called when overridden.
var _turns: RefCounted = _make_turns()


func _make_turns() -> RefCounted:
	var made: RefCounted = GSNativeHooks.make(&"GSSimBuses", "a bus drives through everybody and everything")
	if made != null:
		made.set_shape(Vector3(BUS_HALF_WIDTH, BUS_HALF_HEIGHT, BUS_HALF_LENGTH),
			BUS_REACH, BUS_BREAK_SPEED, BUS_ROOF_MARGIN, TEAM_DRIVERS)
	return made


## What every bus drives into this tick, then their stuck clocks.
# native-twin: GSSimBuses.take_turns
func _check_bus_impacts(delta: float) -> void:
	if _turns != null:
		_turns.take_turns(self)
	_run_clocks(delta)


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

## Every runner against one bus, each asked of [method _touch].
# native-twin: GSSimBuses.hit_runners
func _hit_runners(body: RigidBody3D, bus_velocity: Vector3, by: StringName) -> void:
	if _turns != null:
		_turns.hit_runners(self, body, bus_velocity, by)


## One player against one bus whose hull ends at [param roof]: [method _bus_hit] when it hits, and whether it did.
# native-twin: GSSimBuses.touch_runner
func _touch(id: StringName, body: RigidBody3D, roof: float, bus_velocity: Vector3, by: StringName) -> bool:
	return _turns != null and bool(_turns.touch_runner(self, id, body, roof, bus_velocity, by))


## The top of a bus's hull, in world height.
# native-twin: GSSimBuses.roof_of
func _roof_of(body: RigidBody3D) -> float:
	return _turns.roof_of(body) if _turns != null else body.global_position.y


## The props under one bus, hit at [param speed].
# native-twin: GSSimBuses.break_under
func _break_props_under(bus: GSVehicleInstance, speed: float, by: StringName) -> void:
	if _turns != null:
		_turns.break_under(self, bus, speed, by)


## Breaks whatever lies under the bus's footprint.
# native-twin: GSSimBuses.clear_under
func _clear_props_under(bus: GSVehicleInstance, by: StringName) -> void:
	if _turns != null:
		_turns.clear_under(self, bus, by)


## Every bus's stuck and upside-down clock, kept by gs-sim's `GSSimBusPilot`, and what each that ran out asks for.
## It calls [method _on_bus_freed] for each.
# native-twin: GSSimBusPilot.run_clocks
func _run_clocks(delta: float) -> void:
	if _pilot != null:
		_pilot.run_clocks(self, delta)

## What `GSSimBusPilot.clocks` asks for a bus that is throttling and going nowhere, or lies on its roof.
const CLOCK_HOP := 2
const CLOCK_RESTART := 3
const CLOCK_UPRIGHT := 4

func _on_bus_freed(bus: GSVehicleInstance, event: int) -> void:
	if event == CLOCK_UPRIGHT:
		_on_bus_rolled(bus)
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
		_on_bus_stood(body, Vector3(-at.x, 0.0, -at.z), at)
		GSLog.info(CHANNEL, "a bus was put back on its start line", {"bus": bus.instance_id})

## A bus that has rolled over is put back on its wheels where it lies, facing the way it was.
func _on_bus_rolled(bus: GSVehicleInstance) -> void:
	var body := bus.body()
	var facing := -body.global_basis.z
	facing.y = 0.0
	_on_bus_stood(body, facing, body.global_position + Vector3(0.0, 1.0, 0.0))
	GSLog.info(CHANNEL, "a bus was rolled back onto its wheels", {"bus": bus.instance_id})

func _on_bus_stood(body: RigidBody3D, facing: Vector3, at: Vector3) -> void:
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
