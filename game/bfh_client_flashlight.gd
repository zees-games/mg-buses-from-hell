extends "bfh_client_view.gd"

## The flashlight's presentation, split out of `bfh_client.gd` (which extends this): the light on the eye and the others' beams (gs-flashlight); the server owns on/off. No `class_name`.

## Metres over a driver's bus origin that their beam is drawn from: the cab.
const BUS_BEAM_RISE := 2.6

## The light on the eye and the others' beams.
var flash: GSFlashlight = null
var flash_crowd: GSFlashlightCrowd = null
var _flash_msec := -100000
## gs-sim's `GSSimEyeLight`: our own light follows the server, and players who left lose theirs.
var _eye_light: RefCounted = GSNativeHooks.make(&"GSSimEyeLight", "the flashlight does not follow the server")
## Everybody's beam, placed in gs-sim.
var _beams: RefCounted = ClassDB.instantiate(&"GSSimPlayerBeams")


func _process(delta: float) -> void:
	super(delta)
	_present_flashlights()


func _unhandled_input(event: InputEvent) -> void:
	if InputMap.has_action(BfhBindings.FLASHLIGHT) and event.is_action_pressed(BfhBindings.FLASHLIGHT) \
			and not _covered() and player != null and _can_switch_light():
		if flash != null:
			var _asked := flash.toggle()
		get_viewport().set_input_as_handled()
		return

	super(event)


## Whether this player may use the switch: alive, not watching.
func _can_switch_light() -> bool:
	return player.health != null and player.health.alive and not is_roaming() \
		and not (game.spectate != null and game.spectate.is_spectating(player.player_id))


## Whether the camera is this player's own eye (first person, not watching anybody).
func _eye_is_ours() -> bool:
	return not third_person and not is_roaming() \
		and not (game.spectate != null and game.spectate.is_spectating(player.player_id))


## The sound manager the flashlight clicks play through, or null before audio is up.
func _flash_audio_ref() -> GSNodeRef:
	if audio == null or audio.audio == null or not audio.audio.is_inside_tree():
		return null
	return GSNodeRef.of_path(audio.audio.get_path())


## The light on the eye follows the server's state (but not for 0.4 s after our own switch, which is shown at once); everybody else's beam, and ours when the camera is not our eye, comes from the crowd.
func _present_flashlights() -> void:
	if camera == null or player == null or game == null:
		return
	if flash == null or not is_instance_valid(flash) or flash_crowd == null:
		_make_flashlights()

	var own_eye := _eye_is_ours()
	var allowed: bool = _eye_light != null and _eye_light.step(flash, flash_crowd, player, game.players, camera, own_eye, String(game.bowl_id), _flash_msec)
	_beams.place(game.players, player if own_eye else null, allowed, Vector2.ONE * BfhPlayer.EYE_HEIGHT, BUS_BEAM_RISE, flash_crowd)


## The light on the eye and the crowd that draws everybody else's, whichever is missing.
func _make_flashlights() -> void:
	if flash == null or not is_instance_valid(flash):
		flash = GSFlashlight.new()
		flash.name = "Flashlight"
		flash.config = game.flashlight_conf()
		flash.handle_input = false
		flash.authoritative = false
		flash.audio = _flash_audio_ref()
		if not flash.switch_requested.is_connected(_on_flash_switch):
			flash.switch_requested.connect(_on_flash_switch)
		camera.add_child(flash)
	if flash_crowd == null:
		flash_crowd = GSFlashlightCrowd.new()
		flash_crowd.name = "Flashlights"
		flash_crowd.config = game.flashlight_conf()
		flash_crowd.audio = _flash_audio_ref()
		add_child(flash_crowd)


## Our own switch: shown at once, asked of the server (or done here, offline).
func _on_flash_switch(_want: bool) -> void:
	_flash_msec = Time.get_ticks_msec()
	if bridge != null:
		bridge.ask_flashlight()
	elif game != null and player != null:
		var _switched := game.toggle_flashlight(player.player_id)
