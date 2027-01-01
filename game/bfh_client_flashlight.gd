extends "bfh_client_view.gd"

## The flashlight's presentation, split out of `bfh_client.gd` (which extends this): the light on the eye and the others' beams (gs-flashlight); the server owns on/off. No `class_name`.

## The light on the eye and the others' beams.
var flash: GSFlashlight = null
var flash_crowd: GSFlashlightCrowd = null
var _flash_msec := -100000
## gs-sim's `GSSimEyeLight`: our own light follows the server, and players who left lose theirs.
var _eye_light: RefCounted = GSNativeHooks.make(&"GSSimEyeLight", "the flashlight does not follow the server")
## Everybody's beam, placed in gs-sim.
var _beams: RefCounted = ClassDB.instantiate(&"GSSimPlayerBeams")


## The sound manager the flashlight clicks play through, or null before audio is up.
func _flash_audio_ref() -> GSNodeRef:
	if audio == null or audio.audio == null or not audio.audio.is_inside_tree():
		return null
	return GSNodeRef.of_path(audio.audio.get_path())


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
		bridge.call(&"ask_flashlight")
	elif game != null and player != null:
		var _switched := game.toggle_flashlight(player.player_id)
