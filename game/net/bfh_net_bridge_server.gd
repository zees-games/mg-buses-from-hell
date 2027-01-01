extends "bfh_net_bridge_apply.gd"
## Who is in the game, as the roster, the module and the suites ask for it. The entities and the messages are native
## (gs-sim's buses_port/net/roster.rs).

## Text for one player: a refusal, a rate limit, a command's reply.
@warning_ignore("native_method_override")
# hot-script: rules runs on an event: join, leave, prop or map change. Per-tick work here: WRITE IT IN RUST.
func notice(peer_id: int, text: String) -> void:
	_wire.notice(self, peer_id, text)

## Puts a connected peer into the game. What [GSGameRoster] calls.
func add_player(peer_id: int, session_id: int, display_name: String) -> GSResult:
	return _wire.add_player(self, peer_id, session_id, display_name)

## Somebody the world drives itself: a bot driver, or a test's stand-in for one.
func add_bot(display_name: String, team: int = 0) -> BfhPlayer:
	return _wire.add_bot(self, display_name, team) as BfhPlayer

func remove_peer(peer_id: int) -> void:
	_wire.remove_peer(self, peer_id)

## Removes a player whether or not a peer is behind it: a bot has none.
func remove_player(session_id: int) -> void:
	_wire.remove_player(self, session_id)

## Tells everybody who somebody is now: a profile that arrived after they were seated, a wardrobe
## change, an operator's rename. Server only.
# hot-script: rules runs on an event: join, leave, prop or map change. Per-tick work here: WRITE IT IN RUST.
func refresh_player(session_id: int, display_name: String, avatar: GSAvatar) -> bool:
	return _wire.refresh_player(self, session_id, display_name, avatar)

## Everything in the bowl, to one peer; kept for their seat when they have none yet.
# hot-script: rules runs on an event: join, leave, prop or map change. Per-tick work here: WRITE IT IN RUST.
func _admit(peer_id: int) -> void:
	_wire.admit_peer(self, peer_id)

## How many toys are on the wire.
# hot-script: rules runs on an event: join, leave, prop or map change. Per-tick work here: WRITE IT IN RUST.
func toy_count() -> int:
	return _wire.toy_count(self)
