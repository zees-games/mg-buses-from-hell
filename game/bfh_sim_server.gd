extends GSGameSimServer

const BfhConfig := preload("bfh_config.gd")
const BfhGame := preload("bfh_game.gd")
const BfhSimHost := preload("bfh_sim_host.gd")

## The authoritative game of a solo session in its own process ([code]bfh_sim_host.gd[/code]): the same world,
## [GSServer] and [code]bfh_module.gd[/code] a public server runs, as a loopback server the solo client spawns and joins.
## Flags after `--`: `--port N --bots N --ready PATH --config_file PATH --cvar name=value` plus `--bfh-*`.

var world: BfhGame = null


func _build(server: GSServer) -> GSGameModule:
	# The solo client's config layers (its file, the environment, the forwarded `--bfh-*`): both ends read the same numbers.
	var game_config := BfhConfig.new()
	var config_file := BfhSimHost.arg("--config_file")
	var binder := BfhConfig.make_binder(game_config, config_file if config_file != "" else "user://cfg/buses-from-hell.json")
	var loaded := binder.load_layers()
	if not loaded.ok:
		_die("config: %s" % loaded.error.message)
		return null
	world = BfhGame.new()
	world.name = "World"
	world.config = game_config
	world.config_binder = binder
	world.tick_rate = Engine.physics_ticks_per_second
	add_child(world)
	await get_tree().process_frame

	var path := (get_script() as Script).resource_path.get_base_dir().path_join("bfh_module.gd")
	var module_loaded: GSResult = await server.modules.load_module(path)
	if not module_loaded.ok:
		_die("module: %s" % module_loaded.error.message)
		return null
	return server.modules.get_module("buses") as GSGameModule


func _setup(server: GSServer) -> bool:
	# The quota counts driving seats and the player runs, so: a fixed number of drivers, kept with nobody driving.
	var bots := int(BfhSimHost.arg("--bots"))
	if not _set_cvar(server, "bot_quota_mode", "fixed") or not _set_cvar(server, "bot_quota", str(bots)) \
			or not _set_cvar(server, "bot_quota_empty", "1") or not _set_cvar(server, "bfh_bots", "1" if bots > 0 else "0"):
		return false
	var difficulty := BfhSimHost.arg("--bot_difficulty")
	if difficulty != "":
		GSLog.result(CHANNEL, "bot difficulty from the command line", GSBotSettings.of(world).set_difficulty(difficulty))
	return true


# hot-script: hook boot log only, runs once
func _ready_note() -> String:
	return "bots=%d" % int(BfhSimHost.arg("--bots"))  # perf-lint: allow string_build (boot log, runs once)
