extends "bfh_client_round_end.gd"

const BfhAudio := preload("bfh_audio.gd")
const BfhBindings := preload("bfh_bindings.gd")
const BfhFx := preload("bfh_fx.gd")
const BfhNetBridge := preload("net/bfh_net_bridge.gd")
const BfhNetCommand := preload("net/bfh_net_command.gd")

const BfhConfig := preload("bfh_config.gd")
const BfhMapConfig := preload("bfh_map_config.gd")
const BfhTouch := preload("bfh_touch.gd")
const BfhSpectate := preload("bfh_spectate.gd")
const BfhViewmodel := preload("bfh_viewmodel.gd")

## One local player, a camera and a HUD over a [BfhGame] — offline, or against a server.

const CHANNEL := "bfh.client"

@export var config_file: String = "user://cfg/buses-from-hell.json"

## Play alone even when a link is available. `--offline`.
@export var force_offline: bool = false

## How many bot drivers the offline bowl gets. One bus is a game; two is a demonstration.
@export_range(0, 8, 1) var offline_bots: int = 1

## gs-sim's camera on this client's own eyes (`GSSimEyeRig`), made on first use.
var _eyes: RefCounted = null

var player: BfhPlayer = null
var camera: Camera3D = null

## The hammer in the local runner's hand, under [member camera].
var viewmodel: BfhViewmodel = null

## Keeps the screen covered, and the local body and the input still, until the bowl, the
## player and the camera are all in. See [member GSGameClient.gate].
var gate: GSLoadGate = null

## gs-game's client platform: the cover, settings and menu, console, Tab, M, the pointer and
## the input block. See [GSGameClient].
var platform: GSGameClient = null

## What this client hears. See [BfhAudio]. Null only if gs-audio refused its catalogue.
var audio: BfhAudio = null

## What this client draws that nothing simulates: a barrel going off. See [BfhFx]. Null
## only if gs-fx refused its catalogue.
var fx: BfhFx = null

## The player's console, the platform's.
var console: GSConsoleController = null

## The per-frame input and camera loops, in gs-sim's `GSSimClientFrame`.
static var _client_frame: Object = _make_client_frame()

## Whether the camera was last put on somebody else's eyes. See [method _process].
var _spectating: bool = false

## Third person: the camera swept back from the eye by gs-core's probe, the own runner
## drawn. Presentation only; the server's `mp_forceview` decides whether the key may.
var third_person: bool = false
var _probe: GSCameraProbe = null
var _fade: GSCameraFade = null

## Behind the eye, in the view's axes (right, up, back). gs-sim's client draws it, further back from over a bus.
const THIRD_PERSON_OFFSET := Vector3(0.45, 0.35, 2.8)

var net: GSNetManager = null
var bridge: BfhNetBridge = null
## Asks a server whether this player may edit it (sv_workbench_remote); null offline.
var workbench_remote: GSGameWorkbenchRemoteClient = null
## The tuning panel's host: F9 solo or hosting, the admin's remote panel on a server that allows it.
var workbench: GSGameWorkbench = null

var _offline: bool = true
var _sampler: GSFpsSampler = null

## The phone's on-screen buttons; null off a touch device.
var _touch: BfhTouch = null

## Which session this client is, once the server has said. -1 until then, so nothing
## matches before it does.
var _watch_id: int = -1

static func _make_client_frame() -> Object:
	var frame := GSNativeHooks.make(&"GSSimClientFrame", "the client sends no input and its cameras do not move")
	if frame != null:
		frame.setup([GSFpsCommand, GSSpectatorFreeCam, GSCameraProbe])
	return frame

## The view key: the other view if the server's `mp_forceview` allows it.
func toggle_view() -> void:
	var wanted := game.view_rules.toggled(third_person)
	if wanted == third_person:
		var menu: Object = settings.menu if settings != null else null
		if menu != null and game.view_rules.refusal() != "" and menu.has_method(&"toast"):
			menu.call(&"toast", game.view_rules.refusal())
		return
	third_person = wanted

## Puts [param eye] where a runner who is out is looking. Returns whether it did.
static func present_spectator_camera(p_game: BfhGame, own: BfhPlayer, eye: Camera3D) -> bool:
	return _client_frame != null and _client_frame.buses_spectator_camera(p_game, own, eye)

static var _draw: Object = GSNativeHooks.make(&"GSSimBusesDraw", "nobody is drawn")


## Everything a frame draws that a tick does not, in this order: the netcode's interpolation, then
## every player's body, then every beacon. Returns how many bodies are shown. Static so the net
## suite drives exactly this and not a copy of it.
# hot-script: hook the native tick asks it only where a game overrides it. Per-tick work here: WRITE IT IN RUST.
static func present_frame(
	p_net: GSNetManager, p_game: BfhGame, own: BfhPlayer, delta: float, alpha: float = -1.0,
	own_seen: bool = false
) -> int:
	return _draw.present_frame(p_net, p_game, own, delta, alpha, own_seen) if _draw != null else 0


## Whether the mouse button is down this frame. Read by [method _physics_process].
var _swinging: bool = false

func _active_sampler() -> GSFpsSampler:
	if _offline and player != null and player.sampler != null:
		return player.sampler
	return _sampler

## The swing button, from the mouse or the screen.
func _set_swing(pressed: bool) -> void:
	if _draw != null:
		_draw.press_swing(self, pressed)

## Offline the world answers; connected, the server does, and a refusal comes back as a
## notice like every other one.
func _ask_to_watch(ask: int) -> void:
	if audio != null:
		audio.click()

	if _offline:
		var answered: GSResult = game.spectate.request(player.player_id, ask)
		if not answered.ok and chat != null:
			chat.notice(answered.error.message)
	elif bridge != null:
		bridge.ask_watch(ask)

# --- The free camera

## The pose the free camera holds between frames, seeded from the camera as it was the frame
## the roam began, so the spectator starts where they were looking.
var _free_cam: GSSpectatorFreeCam = null
var _roam_seeded := false
var _roam_look := Vector2.ZERO

func is_roaming() -> bool:
	return player != null and game != null and game.spectate != null \
		and game.spectate.is_roaming(player.player_id)

## The free-camera key: into one from watching, back onto a player from one. Only for somebody
## already out; a stray press must not turn a runner into a spectator.
func toggle_roam() -> void:
	if player == null or game == null or game.spectate == null \
			or not game.spectate.is_spectating(player.player_id):
		return

	if not is_roaming() and not game.spectate.can_roam(player.player_id):
		if chat != null:
			chat.notice("Free camera is off on this server.")
		return

	if audio != null:
		audio.click()

	if _offline:
		var res: GSResult = game.spectate.request(player.player_id, BfhSpectate.ASK_ROAM)
		if not res.ok and chat != null:
			chat.notice(res.error.message)
	elif bridge != null:
		bridge.ask_watch(BfhSpectate.ASK_ROAM)

func describe() -> Dictionary:
	var out := {
		"offline": _offline,
		"session": _watch_id,
		"player": player != null,
	}

	if bridge != null:
		out["bridge"] = bridge.describe()

	if chat != null:
		out["chat"] = chat.describe()

	if audio != null:
		out["audio"] = audio.describe()

	if fx != null:
		out["fx"] = fx.describe()

	if settings != null:
		out["settings"] = settings.describe()

	if player != null and game != null and game.spectate != null:
		out["watching"] = game.spectate.describe_view(player.player_id)

	if game != null:
		out["world"] = game.describe()

	return out

## Where a roster row's player stands, for gs-game's look-to-gag key (G, K).
func _look_position(row: Dictionary) -> Variant:
	if game == null:
		return null
	for who: BfhPlayer in game.players.values():
		if who != player and who.display_name == row["name"]:
			return who.global_position + Vector3.UP * 1.5
	return null
