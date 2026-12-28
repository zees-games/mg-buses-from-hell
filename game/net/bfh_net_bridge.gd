extends "bfh_net_bridge_server.gd"

## [param p_game] and [param p_net], in the shape [GSGameNetcode] calls it.
func attach(p_game: Object, p_net: GSNetManager) -> GSResult:
	var world := p_game as BfhGame

	if world == null or p_net == null:
		return GSResult.fail(GSError.CODE_INVALID, "A bridge needs a world and a manager.")

	if world.authoritative != p_net.is_server:
		return GSResult.fail(
			GSError.CODE_STATE,
			"The world and the manager disagree about who is authoritative.",
			"world=%s net.is_server=%s" % [world.authoritative, p_net.is_server]
		)

	game = world
	net = p_net

	_entities = Node.new()
	_entities.name = "Entities"
	add_child(_entities)

	net.send_fn = _send

	var event := net.messages.register(
		BfhEvent.NAME, BfhEvent,
		GSNetMessage.Delivery.RELIABLE, GSNetMessage.Direction.TO_CLIENT
	)
	if not event.ok:
		return event

	var request := net.messages.register(
		BfhRequest.NAME, BfhRequest,
		GSNetMessage.Delivery.RELIABLE, GSNetMessage.Direction.TO_SERVER
	)
	if not request.ok:
		return request

	net.messages.on(BfhEvent.NAME, _on_event)
	net.messages.on(BfhRequest.NAME, _on_request)

	# Edited profiles reach every client, so a remote admin's panel shows what the server holds; edits themselves go through the remote workbench.
	profile_link = GSNetProfileLink.attach(net, world.ensure_runtime())

	# Both ends: a world still running its own `_physics_process` would move every player twice.
	game.external_tick = true

	# Server toys leave the registry before their nodes go; a client's mirrors stay registered.
	if net.is_server:
		game.toys_clearing.connect(_release_toys)
		game.toys_built.connect(_register_toys)
		if game.toys != null:
			_register_toys()
	else:
		game.toys_clearing.connect(_unpair_toys)
		game.toys_built.connect(_pair_pending_toys)

	if net.is_server:
		game.player_added.connect(_on_player_added)
		game.player_removed.connect(_on_player_removed)
		game.props.spawned.connect(_on_prop_spawned)
		game.props.removed.connect(_on_prop_removed)
		game.vehicles.spawned.connect(_on_vehicle_spawned)
		game.vehicles.removed.connect(_on_vehicle_removed)
		game.ride.entered.connect(_on_ride_entered)
		game.ride.exited.connect(_on_ride_exited)
		game.round_began.connect(_on_round_began)
		game.bowl_changed.connect(_on_bowl_changed)
		game.round_over.connect(_on_round_over)
		game.sides_swapped.connect(_on_sides_swapped)
		game.player_died.connect(_on_player_died)
		game.barrel_exploded.connect(_on_barrel_exploded)
		game.noise.connect(_on_noise)
		game.earned.connect(_on_earned)

	return GSResult.success(true)

## Opens the link under [param parent], whose NAME is half the RPC routing.
func open_link(parent: Node) -> void:
	if parent == null or link != null:
		return

	link = BfhNetLink.attached_to(parent, self, net != null and net.is_server) as BfhNetLink
	# Not a bare add_child: nothing would free the link when the module unloads, a reload
	# would add a second, and the live one would be renamed @Node@n and lose every RPC.
	GSGameLink.attach(link, parent, self, BfhNetLink.NODE_NAME)

## The view in this client's own snapshot (`GSSimBusesSeats.adopt` calls it). Client side.
func adopt_watch(player_id: StringName, mode: int, target_session: int) -> void:
	if game == null or game.spectate == null or net == null or net.is_server:
		return

	if local_player_id == 0 or session_of(player_id) != local_player_id:
		return

	game.spectate.adopt(
		player_id, mode, player_key(target_session) if target_session > 0 else &""
	)

## A spectator's click, sent to the server. See `BfhSpectate.ASK_*`.
func ask_watch(ask: int) -> void:
	_ask(BfhEvents.Ask.WATCH, BfhEvents.write_watch(ask))

# --- Server: the tick

func server_tick(tick: int) -> void:
	var native := BfhSeatWire.match_net()

	if native != null:
		native.call(&"server_tick", self, tick, CLOCK_EVERY, BfhEvents.Kind.CLOCK)  # perf-lint: allow dynamic_call the library is optional

## The whole world, once a tick, whoever asks first.
func ensure_game_ticked(tick: int) -> void:
	var native := BfhSeatWire.match_net()

	if native != null:
		native.call(&"ensure_ticked", self, tick)  # perf-lint: allow dynamic_call the library is optional

# --- The client tick

func client_tick(tick: int, command: GSFpsCommand) -> void:
	var native := BfhSeatWire.match_net()

	if native != null:
		native.call(&"client_tick", self, tick, command if command != null else GSFpsCommand.new(), INPUT_COPIES)  # perf-lint: allow dynamic_call the library is optional

# --- Receiving

func receive_input(peer_id: int, payload: PackedByteArray) -> GSResult:
	var native := BfhSeatWire.match_net()

	if native == null:
		return GSResult.fail(GSError.CODE_FORBIDDEN, "No native match code.")

	return native.call(&"receive_input", net, _player_of_peer, peer_id, payload, ACK_BYTES)  # perf-lint: allow dynamic_call the library is optional

## One routed line to one peer. What [GSGameServices] sends through, via the link.
func send_chat(peer_id: int, wire: Dictionary) -> void:
	_tell(peer_id, BfhEvents.Kind.CHAT, BfhEvents.write_chat(wire))

## A voice frame off [method BfhNetLink.send_voice], in whichever direction.
func receive_voice(peer_id: int, payload: PackedByteArray) -> GSResult:
	if payload.is_empty():
		return GSResult.fail(GSError.CODE_INVALID, "An empty voice frame.")

	if net != null and net.is_server:
		if peer_id <= 0 or player_for_peer(peer_id) == 0:
			# A peer with nobody in the world. Refused rather than relayed: the router
			# stamps the speaker from this id, so relaying one that belongs to nobody puts
			# a voice in the game with no name on it.
			return GSResult.fail(
				GSError.CODE_FORBIDDEN, "That peer has nobody in the world."
			)

		# [b]One path or the other, never both.[/b] [GSGameModule] assigns `voice_relay_fn` to the
		# services layer's `relay_voice`; a game that ALSO connected `voice_requested` to the same router
		# would relay every frame twice — which is a doubled talk spurt, a doubled rate limit, and a.
		if voice_relay_fn.is_valid():
			voice_relay_fn.call(peer_id, payload)
		else:
			voice_requested.emit(peer_id, payload)

		return GSResult.success(null)

	voice_arrived.emit(payload)
	return GSResult.success(null)

# --- Server: what a joining peer is told

func _on_request(message: GSNetMessage) -> void:
	var ask := message as BfhRequest

	if ask == null or net == null or not net.is_server:
		return

	# [b]From the message, which gs-net stamped from the TRANSPORT.[/b] A peer id inside
	# a body is a claim; `sender_peer_id` is what the socket said, which is the only
	# version of it a server may act on.
	var peer_id := ask.sender_peer_id

	match ask.kind:
		BfhEvents.Ask.READY:
			_admit(peer_id)
		BfhEvents.Ask.WATCH:
			_answer_watch(peer_id, BfhEvents.read_watch(ask.reader()))
		BfhEvents.Ask.FLASHLIGHT:
			var session_id := player_for_peer(peer_id)

			if session_id != 0:
				var _switched := game.toggle_flashlight(player_key(session_id))
		BfhEvents.Ask.SAY:
			var said := BfhEvents.read_say(ask.reader())

			if bool(said["ok"]):
				# Emitted rather than acted on: everything about what a line means is
				# [GSChatRouter]'s, and the router is the module's.
				say_requested.emit(
					peer_id, StringName(str(said["channel"])), str(said["text"])
				)

## A spectator's click, answered by the world's own rules. A refusal goes back to the one
## person who asked, as a notice: "a living player is playing, not watching" is theirs to
## read and nobody else's.
func _answer_watch(peer_id: int, asked: Dictionary) -> void:
	if not bool(asked["ok"]) or game == null or game.spectate == null:
		return

	var session_id := player_for_peer(peer_id)

	if session_id == 0:
		return

	var answered: GSResult = game.spectate.request(player_key(session_id), int(asked["ask"]))

	if not answered.ok:
		notice(peer_id, answered.error.message)

## Tells everybody who somebody is now: a profile that arrived after they were seated, a wardrobe
## change, an operator's rename. Server only.
func refresh_player(session_id: int, display_name: String, avatar: GSAvatar) -> bool:
	if net == null or not net.is_server or game == null:
		return false

	var player: BfhPlayer = game.players.get(player_key(session_id))

	if player == null or not _behaviours.has(session_id):
		return false

	if display_name != "":
		player.display_name = display_name

	player.avatar = avatar
	_broadcast(BfhEvents.Kind.JOIN, _join_body(session_id))
	return true

# --- Reporting

func describe() -> Dictionary:
	var out := {
		"server": net != null and net.is_server,
		"players": _behaviours.size(),
		"bodies": _bodies.size(),
		"ready_peers": _ready_peers.size(),
		"tick": _tick,
	}

	if not (net != null and net.is_server):
		out["local_player"] = local_player_id

	if link != null:
		out["link"] = link.describe()

	return out

func describe_lines() -> PackedStringArray:
	var lines := PackedStringArray([
		"bridge     %s" % ("server" if net != null and net.is_server else "client"),
		"players    %d" % _behaviours.size(),
		"bodies     %d replicated" % _bodies.size(),
		"peers      %d ready" % _ready_peers.size(),
		"tick       %d" % _tick,
	])

	if link != null:
		lines.append_array(link.describe_lines())

	return lines
