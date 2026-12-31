extends GSNetBehaviour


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


## Both halves of a tick, a peer's command and the step, in gs-sim. The server and the predictor call it directly; the two
## methods below are for a script that calls or extends them.
var _work: RefCounted = BfhSeatWire.player_work
var _seat_wire: Object = BfhSeatWire.seat
var _watched: Object = BfhSeatWire.watched
var _scale: Script = GSFpsNetSync
