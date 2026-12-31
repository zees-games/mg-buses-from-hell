extends GSNetInput

## One tick of a player's intent, on the wire: a [GSFpsCommand] and nothing else.

## The hammer. `BUTTON_USER_0`, which is what gs-player-controller reserves for a game.
const BUTTON_SWING := GSFpsCommand.BUTTON_USER_0

var move: GSFpsCommand = GSFpsCommand.new()


func _equals(other: GSNetInput) -> bool:
	# No self-preload for the type: a script holding itself is never freed at exit.
	if other == null or other.get_script() != get_script():
		return false
	return move.equals(other.get(&"move"))
