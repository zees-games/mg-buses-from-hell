extends RefCounted
## The replicated half of every seated player, through gs-sim's [code]GSSimSeatWire[/code]: everybody in one call a
## tick, one player per snapshot. Movement is its own; the tables here are this game's:
## `[target, op, source, a, b]`.

const BfhNetCommand := preload("bfh_net_command.gd")
const BfhPropNet := preload("bfh_prop_net.gd")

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

## The one wire every behaviour shares, or null without the library.
static var seat: Object = _make_wire()

## Which bus, whom they watch, and the swings: what needs the world and not one player.
static var watched: Object = GSNativeHooks.make(&"GSSimBusesSeats", "no hammer swings and nobody is seen in a bus")

## The bridge's tick on both ends and a predicted player's step, all in gs-sim, or null without the library.
static var net: Object = _make_net()

## A player's input and tick, one object for every behaviour, or null without the library.
static var player_work: RefCounted = _make_work()


static func _make_wire() -> Object:
	if not GSSim.has(&"seat_wire"):
		return null

	var made: Object = ClassDB.instantiate(&"GSSimSeatWire")
	made.setup(PULLS, SERVER_PULLS, ADOPTS, COMMANDS, false)
	made.call_back(&"riding", 1, &"_on_riding_changed", &"", &"")

	return made


static func _make_net() -> Object:
	var made: Object = GSNativeHooks.make(&"GSSimBusesNet", "no match ticks: nobody moves and no input is sent or read")

	if made != null:
		made.setup(seat, _make_kit(), watched, GSGameToyNet, BfhPropNet, BfhNetCommand.BUTTON_SWING)

	return made


## The scripts [member net] makes its commands and messages of.
static func _make_kit() -> Array[Variant]:
	return [
		func() -> GSNetInput: return BfhNetCommand.new(),
		GSNetInput, GSNetWriter, GSNetReader, GSResult,
	]


static func _make_work() -> RefCounted:
	if net == null:
		return null

	var made: RefCounted = GSNativeHooks.make(&"GSSimNetPlayerWork", "players take no input and do not tick")

	if made != null:
		made.input_by(net, &"apply_input", false)
		made.step_by(net, &"simulate", GSFpsNetSync)

	return made


## One player, on registration or after a tick.
# native-twin: GSSimSeatWire.pull
static func pull(behaviour: GSNetBehaviour) -> void:
	if seat != null:
		seat.pull(behaviour, GSFpsNetSync.timer_scale)


## A snapshot, onto the player it is about. A predicted player's node is moved only while a bus carries it.
# native-twin: GSSimSeatWire.applied
static func applied(behaviour: GSNetBehaviour, tick: int, carried: bool) -> void:
	if seat != null:
		seat.applied(behaviour, tick, GSFpsNetSync.timer_scale, carried)


## A frame between snapshots, onto a remote player.
# native-twin: GSSimSeatWire.interpolated
static func interpolated(behaviour: GSNetBehaviour) -> void:
	if seat != null:
		seat.interpolated(behaviour, GSFpsNetSync.timer_scale)


## One snapshot's bus and view, onto a client's player.
# native-twin: GSSimBusesSeats.adopt
static func adopt_seat(behaviour: GSNetBehaviour, bridge: Node) -> void:
	if watched != null:
		watched.adopt(behaviour, bridge)
