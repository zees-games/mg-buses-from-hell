extends GSNetInput

## One tick of a player's intent, on the wire: a [GSFpsCommand] and nothing else.

## The hammer. `BUTTON_USER_0`, which is what gs-player-controller reserves for a game.
const BUTTON_SWING := GSFpsCommand.BUTTON_USER_0

var move: GSFpsCommand = GSFpsCommand.new()


func _write(writer: GSNetWriter) -> void:
	move.write(writer)


## [method _read] as rows of kind, bits, min and max ([code]GSNetReader.Field[/code] by number), so gs-sim reads a packet's commands in one call.
## Change it with [method _write]: a debug build says so when the two differ.
func _wire_layout() -> PackedFloat64Array:
	# Empty with an older gs-player-controller: _read reads.
	return move.call(&"wire_layout") if move.has_method(&"wire_layout") else PackedFloat64Array()  # perf-lint: allow dynamic_call once per script, an older addon lacks it


func _wire_names() -> PackedStringArray:
	return move.call(&"wire_names", "move") if move.has_method(&"wire_names") else PackedStringArray()  # perf-lint: allow dynamic_call once per script, an older addon lacks it


func _read(reader: GSNetReader) -> void:
	move = GSFpsCommand.new()
	move.read(reader)


## Not optional. Quantisation bounds each field; it cannot bound the relationship between
## them, and a move vector of (1, 1) is 41% more speed than anybody else.
func _sanitise() -> void:
	move.sanitise()


func _equals(other: GSNetInput) -> bool:
	# No self-preload for the type: a script holding itself is never freed at exit.
	if other == null or other.get_script() != get_script():
		return false
	return move.equals(other.get(&"move"))
