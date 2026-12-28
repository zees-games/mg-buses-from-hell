extends GSNetBehaviour

const BfhNetCommand := preload("bfh_net_command.gd")

const BfhPlayer := preload("../bfh_player.gd")
const BfhSeatWire := preload("bfh_seat_wire.gd")

## Hooks whose work moved into gs-sim: declaring one no longer changes anything, so it is said once.
const MOVED: Array[StringName] = [&"_adopt"]

## What a networked player replicates: the movement state, their health, their side, and whether
## they are driving.

var player: BfhPlayer = null
var bridge: Node = null

var net_position: Vector3 = Vector3.ZERO
var net_velocity: Vector3 = Vector3.ZERO
var net_yaw: float = 0.0
var net_pitch: float = 0.0
var net_crouch: float = 0.0
var net_flags: int = 0
var net_modifiers: int = 0

## The jump timers (coyote, jump buffer, cooldown), owner only, for the owner's rewind. Opt-in on gs-player-controller API 10; see its docs/networking.md.
var net_timers: int = 0

## Hit points, and the one field with a hard cap on the wire.
var net_health: float = 100.0

## Whether they are in a bus. See [method _net_simulate] for what a client does with it.
var net_riding: bool = false

# --- An administrator's marks, and where to draw them

## `BfhPlayer.blinded`. Owner only: see [method _register_net_vars].
var net_blind: bool = false

## `BfhPlayer.beacon`. Everybody's.
var net_beacon: bool = false

## `BfhPlayer.flashlight`. Everybody's: the beam is drawn for the others.
var net_flashlight: bool = false

## The net id of the bus they are driving, or 0 on foot.
var net_bus: int = 0

# --- Where they look while they are out

## `GSSpectatorView.Mode` of the view the server has them in; 0 when they are playing.
var net_watch: int = 0

## Who that view is on: the session id of the target, or of the killer a death camera looks
## at. 0 for nobody.
var net_watch_target: int = 0

## Retained, not cleared: a player whose packet was lost keeps moving in a straight line
## rather than stopping dead. The controller says the same of its own command.
var last_move: GSFpsCommand = GSFpsCommand.new()
var last_state_tick: int = -1


func _register_net_vars() -> void:
	GSNativeHooks.moved(self, GSNativeHooks.stock(self, "bfh_player_net.gd"), MOVED, "player snapshots", "pull, _net_state_applied or _net_interpolated")

	# `net_bus` is turned back into a bus node on the client (gs-sim's `GSSimBusesSeats`), and that node can go missing
	# (a SEAT never seen, a bus not yet spawned) while `net_bus` stays the same, so run it every snapshot.
	state_applied_every_snapshot = true

	for spec in GSFpsNetSync.state_specs():
		var declaration := replicate(spec["property"], GSNetVar.Type[spec["type"]])
		if int(spec["bits"]) > 0:
			declaration.bits(int(spec["bits"]))
		if bool(spec["interpolated"]):
			declaration.interpolated()
		if spec["property"] == &"net_crouch":
			declaration.range_of(0.0, 1.0)

	# Owner-only jump timers, appended after the movement specs (declaration order is wire order).
	# Guarded: a shell without API 10 has no GSFpsNetSync.rewind_specs().
	if GSAddonApi.build_level("gs_player_controller") >= 10:
		for spec in GSFpsNetSync.rewind_specs():
			var _timers := replicate(spec["property"], GSNetVar.Type[spec["type"]]).bits(int(spec["bits"])).to_owner_only()

	# Server-driven: only the game writes these, never the owner's prediction, so a change is not a misprediction.
	replicate(&"net_health", GSNetVar.Type.FLOAT_RANGE).range_of(0.0, 1000.0).bits(12).server_driven()
	replicate(&"net_riding", GSNetVar.Type.BOOL).server_driven()

	# [b]Per-player state rather than an event, and that is what makes both of these survive what an
	# event does not.[/b] A client that joins after the admin typed `beacon`, a snapshot lost on the
	# way, a round re-laying the bowl: each is a baseline the next snapshot corrects, where an event.
	replicate(&"net_blind", GSNetVar.Type.BOOL).to_owner_only().server_driven()
	replicate(&"net_beacon", GSNetVar.Type.BOOL).server_driven()
	replicate(&"net_flashlight", GSNetVar.Type.BOOL).server_driven()
	replicate(&"net_bus", GSNetVar.Type.VARINT).server_driven()

	# Seven modes fit in three bits. The owner's alone: see [member net_watch].
	replicate(&"net_watch", GSNetVar.Type.UINT).bits(3).to_owner_only().server_driven()
	replicate(&"net_watch_target", GSNetVar.Type.VARINT).to_owner_only().server_driven()


func _net_apply_input(input: GSNetInput, _tick: int) -> void:
	var command := input as BfhNetCommand
	if command != null:
		last_move = command.move


## On the authority the whole game ticks as one — every player moves, then the buses are driven,
## then what a bus hit is decided — so the first behaviour through drives the whole world and the
## rest find it done.
func _net_simulate(tick: int, delta: float) -> void:
	if player == null:
		return

	if identity != null and identity.is_authoritative:
		if bridge != null:
			bridge.ensure_game_ticked(tick)
	elif player.riding:
		# [b]A rider is not predicted, because a rider is not walking.[/b] The controller is the thing
		# that would be predicting and while its owner is in a bus it has no answer to predict: the bus's
		# position comes from the server, it is not reproducible across machines, and a controller.
		player.controller.apply_command(last_move.duplicate_command())
	else:
		player.controller.apply_command(last_move.duplicate_command())
		player.controller.simulate_tick(tick, delta)

	pull()


## What the simulation left this player as, onto the wire's columns, all in gs-sim. Ping, warps and whatever else only the server
## decides stay as the snapshot said on a predicting client: its own copy differs (a predicted pad, a replay), and copying it
## made the prediction disagree with every snapshot, a replay storm.
func pull() -> void:
	if player != null:
		BfhSeatWire.pull(self)


## The server's answer, adopted wholesale. On the owner it is the rewind half of reconciliation and the predictor replays
## every unacknowledged command on top. A predicted entity's node is not moved: the predictor reads the node as what the
## client is showing. A teleport is a warp the interpolator must forget.
func _net_state_applied(tick: int) -> void:
	if player != null:
		BfhSeatWire.applied(self, tick, net_riding)
		BfhSeatWire.adopt_seat(self, bridge)


## Every frame on a remote player. Without this the interpolator's work sits in a property nothing reads.
func _net_interpolated(_tick: int) -> void:
	if player != null:
		BfhSeatWire.interpolated(self)
