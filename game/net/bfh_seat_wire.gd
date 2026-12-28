extends RefCounted
## The replicated half of every seated player, through gs-sim's [code]GSSimSeatWire[/code]: everybody in one call a
## tick, one player per snapshot. Movement is its own; the tables here are this game's:
## `[target, op, source, a, b]`.

const BfhNetCommand := preload("bfh_net_command.gd")

## What the world left a player as, onto the behaviour.
const PULLS: Array[Array] = []

## The server's alone: a mirror's own copy is only ever what a snapshot said.
const SERVER_PULLS: Array[Array] = [
	["net_health", "copy", "health.health"],
	["net_riding", "copy", "riding"],
	["net_blind", "copy", "blinded"],
	["net_beacon", "copy", "beacon"],
	["net_flashlight", "copy", "flashlight"],
]

## A snapshot onto a mirrored player: what the server decided about it.
const ADOPTS: Array[Array] = [
	["health.health", "copy", "net_health"],
	["health.alive", "above", "net_health", 0.0],
	["riding", "copy", "net_riding"],
	["blinded", "copy", "net_blind"],
	["beacon", "copy", "net_beacon"],
	["flashlight", "copy", "net_flashlight"],
]

## What a peer asked for besides its movement.
const COMMANDS: Array[Array] = []

static var _wire: Object = null
## Which bus, whom they watch, and the swings: what needs the world and not one player.
static var _seats: Object = GSNativeHooks.make(&"GSSimBusesSeats", "no hammer swings and nobody is seen in a bus")


## The one wire every behaviour shares, or null without the library.
static func wire() -> Object:
	if _wire == null and GSSim.has(&"seat_wire"):
		_wire = ClassDB.instantiate(&"GSSimSeatWire")
		_wire.call(&"setup", PULLS, SERVER_PULLS, ADOPTS, COMMANDS, false)  # perf-lint: allow dynamic_call the library is optional
		_wire.call(&"call_back", &"riding", 1, &"_riding_changed", &"", &"")  # perf-lint: allow dynamic_call the library is optional

	return _wire


## The commands the peers sent, onto their players. A bot has no peer and is left alone.
static func commands(behaviours: Dictionary) -> void:
	var native := wire()

	if native != null:
		native.call(&"commands", behaviours)  # perf-lint: allow dynamic_call the library is optional


## One player, on registration or after a tick.
static func pull(behaviour: GSNetBehaviour) -> void:
	var native := wire()

	if native != null:
		native.call(&"pull", behaviour, GSFpsNetSync.timer_scale)  # perf-lint: allow dynamic_call the library is optional


## A snapshot, onto the player it is about. A predicted player's node is moved only while a bus carries it.
static func applied(behaviour: GSNetBehaviour, tick: int, carried: bool) -> void:
	var native := wire()

	if native != null:
		native.call(&"applied", behaviour, tick, GSFpsNetSync.timer_scale, carried)  # perf-lint: allow dynamic_call the library is optional


## A frame between snapshots, onto a remote player.
static func interpolated(behaviour: GSNetBehaviour) -> void:
	var native := wire()

	if native != null:
		native.call(&"interpolated", behaviour, GSFpsNetSync.timer_scale)  # perf-lint: allow dynamic_call the library is optional


## Everybody's swing button, after the world moved: a driver's is the horn.
static func swings(behaviours: Dictionary, game: Node) -> void:
	if _seats != null:
		_seats.call(&"swings", behaviours, game, BfhNetCommand.BUTTON_SWING)  # perf-lint: allow dynamic_call the library is optional


## Everybody's bus and view onto the wire, last before the snapshot. [param bodies] are the replicated props by net id.
static func seats(behaviours: Dictionary, bodies: Dictionary, spectate: Object) -> void:
	if _seats != null:
		_seats.call(&"pull", behaviours, bodies, spectate)  # perf-lint: allow dynamic_call the library is optional


## One snapshot's bus and view, onto a client's player.
static func adopt_seat(behaviour: GSNetBehaviour, bridge: Node) -> void:
	if _seats != null:
		_seats.call(&"adopt", behaviour, bridge)  # perf-lint: allow dynamic_call the library is optional
