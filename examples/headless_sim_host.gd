extends GSGameCheckSuite

const BfhClient := preload("../game/bfh_client.gd")
const BfhSimHost := preload("../game/bfh_sim_host.gd")

## The server tick off the main thread: the switch's rules (on for the launched game, `--sim_host 0` off, never on a shell
## linked to a server), then a real solo client launched as the current scene with nothing forced, as the menu starts it:
## the server process boots, the client joins it over loopback, its player and stand-ins arrive from the server, and the
## process ends with the client. Fails when a launched solo game ticks its server in the client process.

const SECTIONS := 2
const CHECKS := 18
const BOTS := 2
## The server's boot (map load included) and the join; the host's own limits are the same order.
const JOIN_LIMIT_SEC := 180.0

var _entered := 0
var _finished := 0


func _ready() -> void:
	GSLog.set_level(GSLog.Level.ERROR)
	_run.call_deferred()


func _run() -> void:
	_test_switch()
	await _test_hosted()
	_report_sections(_entered, _finished, SECTIONS, CHECKS)


func _test_switch() -> void:
	_entered += 1
	print("sim host: the switch")
	var was := BfhSimHost.forced
	BfhSimHost.forced = -1
	var none := PackedStringArray()
	_check(BfhSimHost.unavailable_reason(none, true) == "", "on by default for the launched game", BfhSimHost.unavailable_reason(none, true))
	_check(BfhSimHost.unavailable_reason(none, false) != "", "off, with a reason, for a client a suite or tool drives")
	_check(BfhSimHost.unavailable_reason(PackedStringArray(["--sim_host=1"]), false) == "", "on for --sim_host=1")
	_check(BfhSimHost.unavailable_reason(PackedStringArray(["--sim_host", "0"]), true) != "", "off for --sim_host 0")
	BfhSimHost.forced = 0
	_check(BfhSimHost.unavailable_reason(PackedStringArray(["--sim_host=1"]), true) != "", "a tool's forced 0 wins over the flag")
	BfhSimHost.forced = was
	var fwd := BfhSimHost.forwarded(PackedStringArray(["--bfh-course-ids=a", "--bfh-rounds", "4", "--sim_host=1", "--other", "x"]))
	_check(fwd == PackedStringArray(["--bfh-course-ids=a", "--bfh-rounds", "4"]), "only the game's --bfh-* config goes to the server", str(fwd))
	_finished += 1


func _test_hosted() -> void:
	_entered += 1
	print("sim host: a solo game in a second process")
	BfhSimHost.forced = -1
	BfhSimHost.extra_args = PackedStringArray()
	var client := BfhClient.new()
	client.name = "Client"
	client.force_offline = true
	client.offline_bots = BOTS
	# Launched as the game is: the current scene, under the root.
	var suite_scene := get_tree().current_scene
	get_tree().root.child_entered_tree.connect(func(n: Node) -> void:
		if n == client:
			get_tree().current_scene = client, CONNECT_ONE_SHOT)
	get_tree().root.add_child(client)

	var t0 := Time.get_ticks_msec()
	while client.player == null and Time.get_ticks_msec() - t0 < int(JOIN_LIMIT_SEC * 1000.0):
		await get_tree().create_timer(0.1).timeout
	var host: BfhSimHost = client._sim_host
	_check(host != null and host.up, "a launched solo game ticks its server in a second process, not on this main thread")
	_check(client.platform != null and not client.platform.offline, "the client is connected, not playing in process")
	_check(client.game != null and not client.game.authoritative, "the client's world is a mirror")
	_check(client.player != null, "the player arrived from the server", "%.0f s" % ((Time.get_ticks_msec() - t0) / 1000.0))

	# The stand-ins are the server's: they show up in the mirror.
	t0 = Time.get_ticks_msec()
	while client.game != null and client.game.players.size() < 1 + BOTS and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().create_timer(0.1).timeout
	var seated := client.game.players.size() if client.game != null else 0
	_check(seated >= 1 + BOTS, "the server's stand-ins are seated beside the player", "%d players" % seated)

	await _test_solo_only(client, host)

	var pid: int = host._pid if host != null else -1
	_check(pid > 0 and OS.is_process_running(pid), "the server process is running")
	get_tree().root.remove_child(client)
	client.free()
	get_tree().current_scene = suite_scene
	t0 = Time.get_ticks_msec()
	while pid > 0 and OS.is_process_running(pid) and Time.get_ticks_msec() - t0 < 10000:
		await get_tree().create_timer(0.1).timeout
	_check(pid > 0 and not OS.is_process_running(pid), "the server process ends with the client")
	BfhSimHost.extra_args = PackedStringArray()
	_finished += 1


## What only a solo player has: the `bot_*` settings and the map menu's change, both run in the server process.
func _test_solo_only(client: Node, host: GSGameSimHost) -> void:
	_check(client.platform.own_host, "the client of its own server process counts as solo")
	var names: GSResult = await host.call_server("names")
	_check(names.ok and (names.value as Array).has("bot_difficulty"), "the server process has the bot settings", str(names.value))
	# Typed at the client's console, read back from the server's.
	var _typed: GSResult = client.console.submit("bot_difficulty hard")
	var said := ""
	var t0 := Time.get_ticks_msec()
	while not said.contains("hard") and Time.get_ticks_msec() - t0 < 10000:
		await get_tree().create_timer(0.2).timeout
		var got: GSResult = await host.call_server("line", {"line": "bot_difficulty"})
		said = str(got.value)
	_check(said.contains("hard"), "a bot_ line at the console is applied in the server process", said)

	var other := &""
	var maps: Object = client.platform.maps
	for row: Dictionary in maps.rows_fn.call():
		if str(row.get("id", "")) != str(client.game.bowl_id):
			other = StringName(str(row.get("id", "")))
			break
	var changed: GSResult = await maps.change_fn.call(other)
	t0 = Time.get_ticks_msec()
	while str(client.game.bowl_id) != String(other) and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().create_timer(0.2).timeout
	_check(changed.ok and str(client.game.bowl_id) == String(other),
			"a map chosen solo is changed by the server process", "%s %s" % [other, str(client.game.bowl_id)])

	var proof := host.proof
	host.proof = "somebody else"
	var refused: GSResult = await host.call_server("names")
	host.proof = proof
	_check(not refused.ok, "without the proof the server process refuses")
