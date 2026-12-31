extends Node


## The killcam at a round's end. Client side: every frame drawn goes into gs-replay's
## [GSKillcamBuffer], every decisive moment (a runner going under a bus) is noted, and when the
## round ends [GSKillcam] replays the last one from the eyes of whoever caused it.

const CHANNEL := "bfh.killcam"

## Skip keys: jump and Escape.
const SKIP_ACTIONS: PackedStringArray = ["gs_fps_jump", "ui_cancel"]

## The killcam is over (or never began); the end-of-round flow goes on from here.
signal over(skipped: bool)

## `func() -> Dictionary`: the players by id, all of them recorded each drawn frame.
var players_fn: Callable = Callable()
var _client: Object = null

## `func(key: StringName) -> BfhPlayer` or null.
var player_for_fn: Callable = Callable()

## `func(p: BfhPlayer) -> bool`: whether the player is dressed as a driver.
var driver_fn: Callable = func(_p: Node) -> bool: return false

## The killcam's length in seconds; 0 disables.
var seconds_fn: Callable = func() -> float: return 7.0

## Seconds, monotonic. Injected by a test.
var now_fn: Callable = func() -> float: return Time.get_ticks_usec() / 1000000.0

## Nodes hidden while the replay runs (the HUD, the chat box, the lying bodies).
var hide_while_playing: Array = []

var buffer := GSKillcamBuffer.new()
var killcam: GSKillcam = null
var camera: Camera3D = null

## Where the camera sits ([enum GSKillViewRules.Camera]): the server's `mp_killview_camera`.
var camera_mode_fn: Callable = func() -> int: return GSKillViewRules.Camera.EYE

## Layers the camera boom stops against (the level's).
var world_mask: int = 1

var _previous_camera: Camera3D = null
var _framing: GSKillcamFraming = null
var _base_fov: float = 75.0
var _touched: Dictionary = {}
var _buses: Dictionary = {}
var _hidden: Dictionary = {}
var _replay: Object = GSNativeHooks.make(&"GSSimRoundReplay", "the round's killcam")


func _ready() -> void:
	killcam = GSKillcam.new()
	killcam.name = "Killcam"
	killcam.skip_actions = SKIP_ACTIONS
	add_child(killcam)
	killcam.started.connect(_on_started)
	killcam.frame_drawn.connect(_apply)
	killcam.finished.connect(_on_finished)
	camera = Camera3D.new()
	camera.name = "KillcamCamera"
	add_child(camera)


func is_playing() -> bool:
	return killcam != null and killcam.is_active()


## Records this frame, once a frame after every body is presented; while the replay runs it
## re-applies the replayed frame instead, over what presentation just drew.
func frame() -> void:
	if is_playing():
		if killcam.state == GSKillcam.State.WAITING:
			_record()
		return
	_record()


## A moment worth replaying: [param subject] is whose eyes the replay is behind, [param what]
## the banner's words, [param victim] the one it happened to or "".
func note_moment(subject: StringName, what: String, victim: String = "") -> void:
	buffer.note_event(now_fn.call(), &"moment", {"subject": String(subject), "what": what, "victim": victim})


## The round ended: replay its last moment if there is one to show. False means [signal over]
## has already been emitted and nothing will play.
func round_ended() -> bool:
	if killcam == null or is_playing():
		return is_playing()
	killcam.max_seconds = maxf(float(seconds_fn.call()), 0.0)
	var moment := buffer.last_event(&"moment")
	var subject: Node = _player(StringName(String(moment["data"].get("subject", "")))) if not moment.is_empty() else null
	if not killcam.enabled() or subject == null:
		over.emit(false)
		return false
	var played := killcam.play(buffer, moment, {
		"title": "THE LAST MOMENT",
		"killer": String(subject.get(&"display_name")),
		"victim": String(moment["data"].get("victim", "")),
		"weapon": String(moment["data"].get("what", "")),
		"hint": "Jump to skip",
	})
	if not played.ok:
		GSLog.debug(CHANNEL, "no killcam", {"why": played.error.message})
		over.emit(false)
		return false
	return true


func skip() -> void:
	if killcam != null:
		killcam.skip()


func _player(key: StringName) -> Node:
	if key == &"" or not player_for_fn.is_valid():
		return null
	var p: Variant = player_for_fn.call(key)
	return p as Node if p is Node and is_instance_valid(p) else null


func _record() -> void:
	if _replay == null or not players_fn.is_valid():
		return
	var _kept := buffer.push_frame(now_fn.call(), _replay.record(players_fn.call(), null, false, 1))


func _on_started(_kill: Dictionary) -> void:
	_previous_camera = get_viewport().get_camera_3d() if is_inside_tree() else null
	if _previous_camera != null and _previous_camera != camera:
		camera.fov = _previous_camera.fov
		camera.cull_mask = _previous_camera.cull_mask
	_base_fov = camera.fov
	if _framing != null:
		_framing.reset()
	camera.make_current()
	for n: Variant in hide_while_playing:
		if n is Object and is_instance_valid(n) and (n as Object).get(&"visible") != null:
			_hidden[n] = bool((n as Object).get(&"visible"))
			(n as Object).set(&"visible", false)
	GSLog.info(CHANNEL, "round killcam", killcam.describe())


func _apply(s: Dictionary) -> void:
	if _replay == null or not players_fn.is_valid():
		return
	var kill: Dictionary = killcam.kill()["data"]
	var behind := int(camera_mode_fn.call()) == GSKillViewRules.Camera.BEHIND
	if not camera.current:
		camera.make_current()
	var seen: Dictionary = _replay.pose(players_fn.call(), s, String(kill.get("subject", "")),
			String(kill.get("victim", "")), behind, _touched, _buses, _build_body, 1)
	if seen["eye"] != null:
		if _framing == null:
			_framing = GSKillcamFraming.new(camera.get_world_3d() if is_inside_tree() else null, world_mask)
		_framing.probe.collision_mask = world_mask
		var v := _framing.place(int(camera_mode_fn.call()), seen["eye"], _base_fov, seen["target"], get_process_delta_time())
		camera.global_transform = v["transform"]
		camera.fov = v["fov"]


# Builds the figure the way a normal frame would; the replayed pose then goes over it.
func _build_body(p: Node, _at: Vector3) -> void:
	var _built: Variant = p.call(&"present_body", false, bool(driver_fn.call(p)))


func _on_finished(skipped: bool) -> void:
	for p: Variant in _touched:
		if is_instance_valid(p):
			var figure: Node3D = (p as Node).get(&"figure")
			if figure != null:
				figure.transform = _touched[p][0]
				figure.visible = _touched[p][1]
	_touched.clear()
	for bus: Variant in _buses:
		if is_instance_valid(bus):
			(bus as Node3D).global_transform = _buses[bus]
	_buses.clear()
	for n: Variant in _hidden:
		if is_instance_valid(n):
			(n as Object).set(&"visible", _hidden[n])
	_hidden.clear()
	if _previous_camera != null and is_instance_valid(_previous_camera):
		_previous_camera.make_current()
	_previous_camera = null
	over.emit(skipped)


func describe_lines() -> PackedStringArray:
	var out := buffer.describe_lines()
	if killcam != null:
		out.append_array(killcam.describe_lines())
	return out
