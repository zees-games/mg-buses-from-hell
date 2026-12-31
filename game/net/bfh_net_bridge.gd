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

	if _wire != null:
		_wire.connect_roster(self)
		if net.is_server:
			_wire.connect_world(self)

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
	_wire.ask_watch(self, ask)

# --- Server: the tick

func server_tick(tick: int) -> void:
	if BfhSeatWire.net != null:
		BfhSeatWire.net.server_tick(self, tick, CLOCK_EVERY, BfhEvents.Kind.CLOCK)

## The whole world, once a tick, whoever asks first.
func ensure_game_ticked(tick: int) -> void:
	if BfhSeatWire.net != null:
		BfhSeatWire.net.ensure_ticked(self, tick)

# --- The client tick

func client_tick(tick: int, command: GSFpsCommand) -> void:
	if BfhSeatWire.net != null:
		BfhSeatWire.net.client_tick(self, tick, command if command != null else GSFpsCommand.new(), INPUT_COPIES)

# --- Receiving

func receive_input(peer_id: int, payload: PackedByteArray) -> GSResult:
	if BfhSeatWire.net == null:
		return GSResult.fail(GSError.CODE_FORBIDDEN, "No native match code.")

	return BfhSeatWire.net.receive_input(net, _player_of_peer, peer_id, payload, ACK_BYTES)

## One routed line to one peer. What [GSGameServices] sends through, via the link.
func send_chat(peer_id: int, wire: Dictionary) -> void:
	_wire.send_chat(self, peer_id, wire)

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

# --- What the message table is handed; the native link dispatches both (buses_port/net/events.rs)

func _on_event(_message: GSNetMessage) -> void:
	pass

func _on_request(_message: GSNetMessage) -> void:
	pass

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
