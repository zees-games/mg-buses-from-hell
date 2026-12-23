extends GSGameCheckSuite

const BfhConfig := preload("../game/bfh_config.gd")
const BfhGame := preload("../game/bfh_game.gd")

## A bot match with the buses' turn in gs-sim ([code]bfh_game_scan.gd[/code]): the library made the scans, and every pair
## the script's own bounds accept was in them. With no library the same match has to run its turns in script.
## [code]GS_SIM_REQUIRE_NATIVE=1[/code] fails when this gs-sim lists the module and its library lacks it.

const SECTIONS := 1
const CHECKS := 4
const BUSES := 6
const RUNNERS := 6
const TICK_RATE := 64
const TICKS := 64 * 60


func _ready() -> void:
	GSLog.set_level(GSLog.Level.ERROR)
	_run.call_deferred()


func _run() -> void:
	print("Buses from Hell native buses")
	print("")
	print("a bot match, %d buses and %d runners for %d ticks" % [BUSES, RUNNERS, TICKS])
	var config := BfhConfig.new()
	config.warmup_seconds = 0.0
	config.intermission_seconds = 0.0
	config.driver_count = BUSES
	var game := BfhGame.new()
	game.name = "World"
	game.config = config
	game.tick_rate = TICK_RATE
	game.authoritative = true
	game.register_service = false
	add_child(game)
	game.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for i in BUSES:
		game.add_player(StringName("d%d" % i), "Driver %d" % i, BfhGame.TEAM_DRIVERS, false, true)
	for i in RUNNERS:
		game.add_player(StringName("r%d" % i), "Runner %d" % i, BfhGame.TEAM_RUNNERS)
	game.compare_buses = true
	game.start()
	for _i in TICKS:
		game.simulate(1.0 / float(TICK_RATE))
		await get_tree().physics_frame

	var counts := game.bus_counts
	print("  buses: %s, rounds %d, toys push_all %s" % [
		counts, game.round_number, game.toys != null and game.toys.has_method(&"push_all")])
	if GSSim.has(&"buses"):
		_check(counts[&"scans"] > 0, "gs-sim made the scans", str(counts[&"scans"]))
		_check(counts[&"native_turns"] > counts[&"script_turns"], "most turns came from a scan")
		_check(counts[&"candidates"] > 0 and counts[&"compared"] > 0, "buses came near something, and it was compared")
		_check(counts[&"missed"] == 0, "no pair the script accepts was left out", "%d missed" % counts[&"missed"])
	else:
		print("  this gs-sim has no buses module: the script takes every turn")
		var wanted := GSSim.MODULES.has(&"buses") and OS.get_environment("GS_SIM_REQUIRE_NATIVE") == "1"
		_check(not wanted, "the library is loaded (GS_SIM_REQUIRE_NATIVE=1)")
		_check(counts[&"script_turns"] > 0, "the script took the buses' turns")
		_check(counts[&"scans"] == 0, "no scan was made")
		_check(counts[&"native_turns"] == 0, "no turn came from a scan")
	game.queue_free()
	for _i in 3:
		await get_tree().process_frame
	_report_sections(1, 1, SECTIONS, CHECKS)
