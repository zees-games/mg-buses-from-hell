extends GSGameSimHost

## Solo play with the server tick off the client's main thread ([GSGameSimHost]): a loopback dedicated server in a second
## process ([code]bfh_sim_server.gd[/code], the public server's [code]bfh_module.gd[/code]). On by default for the launched
## game; `-- --sim_host 0` plays it in process.

const ANCHOR := "BfhSimServer"


# hot-script: launch time only, names the child script (beside this one, mounted or not)
func _server_script() -> String:
	return (get_script() as Script).resource_path.get_base_dir().path_join("bfh_sim_server.gd")


# hot-script: launch time only, names the anchor node
func _anchor_name() -> String:
	return ANCHOR


# hot-script: launch time only, child process arguments
func _child_engine_args() -> PackedStringArray:
	return GSProfilerCompanion.child_args()  # -d: it times its scripts too


## Starts the server child with [param bots] stand-ins and joins it; [param config_file] is the client's config layer.
func start(bots: int, config_file: String) -> GSResult:
	var args := PackedStringArray(["--bots", str(bots), "--config_file", config_file])
	args.append_array(forwarded(OS.get_cmdline_user_args()))
	return await start_server(args)


## The user args this process was given that the server child takes too: the game's `--bfh-*` config and
## `--bot_difficulty`, so both ends read the same numbers.
static func forwarded(args: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	for i in args.size():
		var a := args[i]
		if not a.begins_with("--bfh-") and not a.begins_with("--bot_difficulty"):
			continue
		out.append(a)
		# `--bfh-name value` as well as `--bfh-name=value`.
		if not a.contains("=") and i + 1 < args.size() and not args[i + 1].begins_with("--"):
			out.append(args[i + 1])
	return out
