extends GSGameSimHost

## Solo play with the server tick off the client's main thread ([GSGameSimHost]): a loopback dedicated server in a second
## process ([code]bfh_sim_server.gd[/code], the public server's [code]bfh_module.gd[/code]). On by default for the launched
## game; `-- --sim_host 0` plays it in process.

const ANCHOR := "BfhSimServer"


# hot-script: hook launch time only, names the child script (beside this one, mounted or not)
func _server_script() -> String:
	return (get_script() as Script).resource_path.get_base_dir().path_join("bfh_sim_server.gd")


# hot-script: hook launch time only, names the anchor node
func _anchor_name() -> String:
	return ANCHOR


# hot-script: hook launch time only, child process arguments
func _child_engine_args() -> PackedStringArray:
	return GSProfilerCompanion.child_args()  # -d: it times its scripts too


## The user args the server child starts with: [param bots] stand-ins and the client's [param config_file] layer.
# hot-script: hook launch time only, child process arguments
func server_args(bots: int, config_file: String) -> PackedStringArray:
	var args := PackedStringArray(["--bots", str(bots), "--config_file", config_file])  # perf-lint: allow all launch time only
	args.append_array(forwarded(OS.get_cmdline_user_args()))
	return args


## The user args this process was given that the server child takes too: the game's `--bfh-*` config and
## `--bot_difficulty`, so both ends read the same numbers.
# hot-script: hook launch time only, child process arguments
static func forwarded(args: PackedStringArray) -> PackedStringArray:
	return forwarded_args(args, ["--bfh-", "--bot_difficulty"])  # perf-lint: allow all launch time only
