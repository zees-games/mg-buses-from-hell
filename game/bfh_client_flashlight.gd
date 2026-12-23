extends "bfh_client_view.gd"

## The flashlight's presentation, split out of `bfh_client.gd` (which extends this): the light on the eye and the others' beams (gs-flashlight); the server owns on/off. No `class_name`.

## Metres over a driver's bus origin that their beam is drawn from: the cab.
const BUS_BEAM_RISE := 2.6

## The light on the eye and the others' beams.
var flash: GSFlashlight = null
var flash_crowd: GSFlashlightCrowd = null
var _flash_msec := -100000
var _flash_retain := 0.0
## The bowl the cached [member _flash_allowed] was worked out for (the answer only changes with the bowl or the settings, so it is asked again every second, not every frame).
var _flash_allowed_bowl: StringName = &""
var _flash_allowed_left := 0.0
var _flash_allowed := false
## Player key -> the beam last asked of the crowd, which is told only when it changes.
var _flash_lit: Dictionary[StringName, bool] = {}
## This frame's shown beams, a row each.
var _beam_keys: Array[StringName] = []
var _beam_origins := PackedVector3Array()
var _beam_directions := PackedVector3Array()


func _process(delta: float) -> void:
	super(delta)
	_present_flashlights(delta)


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


## Where a player's beam starts: their eyes on foot, the cab over their bus while they drive.
func _beam_origin(other: BfhPlayer) -> Vector3:
	if other.riding:
		return other.drawn_position() + Vector3(0.0, BUS_BEAM_RISE, 0.0)
	return other.eye_position()


## The light on the eye follows the server's state (but not for 0.4 s after our own switch, which is shown at once); everybody else's beam, and ours when the camera is not our eye, comes from the crowd.
func _present_flashlights(delta: float) -> void:
	if camera == null or player == null or game == null:
		return

	var cfg := game.flashlight_conf()
	_flash_allowed_left -= delta
	if _flash_allowed_left <= 0.0 or _flash_allowed_bowl != game.bowl_id:
		_flash_allowed_left = 1.0
		_flash_allowed_bowl = game.bowl_id
		_flash_allowed = GSFlashlightRules.allowed_on(cfg, String(game.bowl_id))
	var allowed := _flash_allowed

	if flash == null or not is_instance_valid(flash):
		flash = GSFlashlight.new()
		flash.name = "Flashlight"
		flash.config = cfg
		flash.handle_input = false
		flash.authoritative = false
		flash.audio = _flash_audio_ref()
		if not flash.switch_requested.is_connected(_on_flash_switch):
			flash.switch_requested.connect(_on_flash_switch)
		camera.add_child(flash)

	flash.allowed = allowed

	if flash_crowd == null:
		flash_crowd = GSFlashlightCrowd.new()
		flash_crowd.name = "Flashlights"
		flash_crowd.config = cfg
		flash_crowd.audio = _flash_audio_ref()
		add_child(flash_crowd)
		_flash_lit.clear()

	var own_eye := _eye_is_ours()
	var lit := player.flashlight and player.health != null and player.health.alive and own_eye

	if own_eye and Time.get_ticks_msec() - _flash_msec > 400:
		flash.apply_state({"on": lit})
	elif not own_eye:
		flash.apply_state({"on": false})

	flash_crowd.set_viewer(camera.global_position)

	_present_beams(allowed, own_eye)

	_flash_retain -= delta
	if _flash_retain <= 0.0:
		_flash_retain = 2.0
		flash_crowd.retain(game.players.keys())
		for key: StringName in _flash_lit.keys():
			if not game.players.has(key):
				var _gone := _flash_lit.erase(key)


## Every beam the crowd draws: switched when it changes, all of them placed in one call where the crowd takes one.
func _present_beams(allowed: bool, own_eye: bool) -> void:
	_beam_keys.clear()
	_beam_origins.clear()
	_beam_directions.clear()
	for key: StringName in game.players:
		var other: BfhPlayer = game.players[key]
		var alive := other.health == null or other.health.alive
		var shown := allowed and other.flashlight and alive and (other != player or not own_eye)
		if not _flash_lit.has(key) or _flash_lit[key] != shown:
			_flash_lit[key] = shown
			flash_crowd.set_lit(key, shown)
		if shown:
			_beam_keys.append(key)
			_beam_origins.append(_beam_origin(other))
			_beam_directions.append(other.aim_direction())
	if _beam_keys.is_empty():
		return
	var ids := flash_crowd.beam_ids(_beam_keys)
	if ids.size() == _beam_keys.size():
		flash_crowd.place_beams(ids, _beam_origins, _beam_directions)
		return
	for i in _beam_keys.size():
		flash_crowd.place(_beam_keys[i], _beam_origins[i], _beam_directions[i])


## Our own switch: shown at once, asked of the server (or done here, offline).
func _on_flash_switch(_want: bool) -> void:
	_flash_msec = Time.get_ticks_msec()
	if bridge != null:
		bridge.ask_flashlight()
	elif game != null and player != null:
		var _switched := game.toggle_flashlight(player.player_id)
