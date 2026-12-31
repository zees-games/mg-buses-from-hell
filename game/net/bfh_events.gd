extends RefCounted

## The kinds of everything that is not a snapshot or an input. The bodies are native: gs-sim's buses_port/net/wire.rs.

enum Kind {
	## Who you are, how fast the server ticks, and how big the bowl is.
	HELLO,
	## A player is in the world: net id, name, side.
	JOIN,
	LEAVE,
	## A player changed sides. Every third round, everybody gets one.
	TEAM,
	## A crate, a barrel, a block or a bus now exists.
	PROP,
	## It is gone, and why — broken, driven over, or the round being re-laid.
	PROP_GONE,
	## Somebody got into or out of a bus.
	SEAT,
	## The round clock, the numbers a client cannot count for itself, and the score.
	CLOCK,
	## A round began or ended.
	ROUND,
	## Somebody was run over or caught a barrel.
	DEATH,
	## A barrel went off. The client draws it; the server decided it.
	BLAST,
	## Text for one player or for everybody.
	NOTICE,
	## One chat line, already routed, sanitised and addressed by [GSChatRouter].
	CHAT,
	## Something in the bowl made a noise: which one of `BfhSounds.WORLD`, and where.
	SOUND,
	## The bowl was rebuilt between rounds, to the one the players voted for: the same three
	## numbers the HELLO carries, so a client rebuilds exactly as it would on joining.
	BOWL,
	## The bowl's toys: their net ids in ring order (both ends place them from the arena's
	## build). After every build, and to a joiner after the HELLO.
	TOYS,
}

enum Ask {
	## I have built my world and can receive. Tell me everything in the bowl.
	READY,
	## I typed a line. The server decides what channel it lands on and who hears it.
	SAY,
	## I am out and watching: next, previous, or change the view. `BfhSpectate.ASK_*`.
	WATCH,
	## Switch my flashlight.
	FLASHLIGHT,
}

## Bits of a chat line's kind on the wire.
const CHAT_KIND_BITS := 4


static func kind_name(kind: int) -> String:
	var names := Kind.keys()
	return String(names[kind]) if kind >= 0 and kind < names.size() else "?"


static func ask_name(ask: int) -> String:
	var names := Ask.keys()
	return String(names[ask]) if ask >= 0 and ask < names.size() else "?"


## Whether every chat kind fits its field: the writer masks, so one past it goes out as a smaller one.
static func chat_kinds_fit() -> bool:
	return GSChatMessage.KIND_NAMES.size() <= (1 << CHAT_KIND_BITS)
