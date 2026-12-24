extends GSConfig

## Every cvar this game has, layered like every other [GSConfig] in the family.

@export_group("Round")

## Seconds a round runs before the runners win on the clock.
@export_range(10.0, 900.0, 5.0) var round_seconds: float = 180.0

## Seconds between rounds, for the buses to be put back.
@export_range(0.0, 60.0, 1.0) var intermission_seconds: float = 8.0

## Seconds of the round's final killcam, added to the intermission (`mp_killcam_time`); 0 is off. Not added when the intermission is 0.
@export_range(0.0, 30.0, 0.5, "or_greater") var killcam_seconds: float = 7.0

## Seconds of warmup before the first round. 0 starts immediately.
@export_range(0.0, 300.0, 1.0) var warmup_seconds: float = 10.0

## Rounds before the sides swap. 0 never swaps.
@export_range(0, 50, 1) var rounds_before_swap: int = 3

@export_group("Sides")

## How many drivers the round starts with: how many buses, and (in fill mode, the default) how many
## bots there are when nobody has taken a seat.
@export_range(1, 8, 1, "or_greater") var driver_count: int = 4

@export_group("The runners")

@export_range(1.0, 400.0, 1.0) var runner_health: float = 100.0

## How fast a runner moves, in m/s.
@export_range(1.0, 20.0, 0.1) var runner_speed: float = 6.5

## How high a runner jumps, in metres. A crate is 1 m tall, so this clears one.
@export_range(0.1, 5.0, 0.05) var runner_jump_height: float = 1.15

## A runner's mass, which is what a crate feels when they stand on it.
@export_range(20.0, 200.0, 1.0) var runner_mass: float = 80.0

@export_group("The world")

## Metres per second squared, for everything: the runners, the crates and the buses.
@export_range(1.0, 60.0, 0.5) var gravity: float = 20.0

@export_group("The hammer")

## Damage one swing does to a crate.
@export_range(1.0, 1000.0, 1.0) var hammer_damage: float = 34.0

## Metres the hammer reaches.
@export_range(0.5, 6.0, 0.1) var hammer_reach: float = 2.4

## Seconds between swings.
@export_range(0.05, 5.0, 0.05) var hammer_interval: float = 0.55

## How hard a swing shoves a crate it does not break, in newton-seconds.
@export_range(0.0, 5000.0, 10.0) var hammer_push: float = 240.0

@export_group("The buses")

## A bus's top speed, in metres per second.
@export_range(1.0, 60.0, 0.5) var bus_top_speed: float = 22.0

## Closing speed, in m/s, above which a bus kills a runner outright.
@export_range(1.0, 60.0, 0.5) var bus_lethal_speed: float = 9.0

## Damage a non-lethal bump does, per m/s of closing speed.
@export_range(0.0, 100.0, 0.5) var bus_bump_damage: float = 6.0

## A bus's mass in kilograms. Buses are server-authoritative bodies, so the feel numbers here are read on the server when a bus is built or `refresh_bus_feel` runs, and need no client copy.
@export_range(500.0, 20000.0, 50.0) var bus_mass: float = 2000.0

## Engine force in newtons.
@export_range(1000.0, 200000.0, 500.0) var bus_engine_force: float = 26000.0

## Foot brake force in newtons (a driver's S until the bus has stopped).
@export_range(1000.0, 200000.0, 500.0) var bus_brake_force: float = 30000.0

## Handbrake force in newtons (a driver's Ctrl).
@export_range(0.0, 200000.0, 500.0) var bus_handbrake_force: float = 40000.0

## Fraction of the rear tyres' grip left while the handbrake is held; below 0.2 the back end steps out, so a handbrake turn slides.
@export_range(0.02, 1.0, 0.01) var bus_handbrake_grip: float = 0.15

## Steering lock in degrees.
@export_range(5.0, 60.0, 0.5) var bus_steering_limit_deg: float = 26.0

## How fast the wheel turns towards what was asked, in degrees per second.
@export_range(10.0, 360.0, 5.0) var bus_steering_rate_deg: float = 90.0

## How much steering is lost with speed. Low on purpose: a bus that turns as fast as it accelerates is a homing missile and a runner has no counterplay.
@export_range(0.0, 1.0, 0.01) var bus_steering_falloff: float = 0.25

## Tyre friction slip; higher slides sooner.
@export_range(0.5, 10.0, 0.1) var bus_friction_slip: float = 2.6

## Spring stiffness. It has to carry the bus's mass: too soft and the hull rests on the ground and the bus sits still.
@export_range(10.0, 400.0, 5.0) var bus_suspension_stiffness: float = 150.0

## Spring travel in metres.
@export_range(0.05, 1.0, 0.01) var bus_suspension_travel: float = 0.3

## Metres the centre of mass is dropped; keeps a tall box from rolling on the first hard turn. Do not take it below the wheels' contact plane.
@export_range(0.0, 1.0, 0.05) var bus_centre_of_mass_drop: float = 0.4

## Fastest a bus may be going for its driver to get out, in m/s.
@export_range(0.0, 30.0, 0.5) var bus_exit_speed: float = 3.0

## Seconds between a driver's horn blasts.
@export_range(0.0, 10.0, 0.1) var horn_seconds: float = 0.8

## Seconds between a bot's horn blasts.
@export_range(0.0, 60.0, 0.5) var bot_horn_seconds: float = 6.0

## How close a runner has to be, in metres, before a bot sounds its horn.
@export_range(1.0, 100.0, 1.0) var bot_horn_range: float = 22.0

@export_group("The bots")

## How far past a runner the bot bus aims, in metres. The driver eases off as it nears
## its target, so a target on the runner is one the bus arrives at gently; one past them
## keeps the throttle down through the moment that matters.
@export_range(0.0, 30.0, 0.5) var bot_aim_past: float = 8.0

## How far past an obstacle's surface the bot steers a bus, in metres.
@export_range(1.5, 8.0, 0.1) var bot_steer_clearance: float = 3.6

## How far a bot bus's centre is kept off a building, the wall and the ramp when it is routed along
## a district's streets, in metres.
@export_range(1.5, 4.0, 0.1) var bot_route_clearance: float = 3.4

## Seconds between a bot bus planning its route again. The quarry moves, and so does the
## bus off the line; more is cheaper and a bus that holds a stale route longer.
@export_range(0.1, 3.0, 0.1) var bot_route_replan: float = 0.5

## Seconds a bot bus may throttle against something before it backs off (`bot_unwedge_after`), and
## how long it reverses for (`bot_unwedge_seconds`), with the wheel over so the nose swings towards
## where it wants to go.
@export_range(0.1, 3.0, 0.1) var bot_unwedge_after: float = 0.5
@export_range(0.3, 4.0, 0.1) var bot_unwedge_seconds: float = 1.4

## Seconds a bus may ask for throttle and go nowhere before whatever is under it is broken, and
## before it is given up on and put back on its start line. A person's bus as well as a bot's: it is
## the rule that frees a bus high-centred on a crate.
@export_range(0.2, 10.0, 0.1) var bus_stuck_break_seconds: float = 1.0
@export_range(0.5, 60.0, 0.5) var bus_stuck_reset_seconds: float = 5.0

## When a stuck bus hops back, in seconds (never more than half the reset time), and how far, in metres.
@export_range(0.2, 30.0, 0.1) var bus_stuck_hop_seconds: float = 2.0
@export_range(0.5, 20.0, 0.5) var bus_stuck_hop_metres: float = 4.0

## A bus asking for throttle that has not left a circle of this radius, in metres, for `bus_pinned_seconds` counts as stuck.
@export_range(0.5, 20.0, 0.5) var bus_pinned_radius: float = 3.0
@export_range(1.0, 60.0, 0.5) var bus_pinned_seconds: float = 7.0

## Speed in m/s a bot bus drives while lining up on and climbing the ramp, and the speed under which it counts as stalled on a leg of the climb.
@export_range(2.0, 30.0, 0.5) var bot_ramp_speed: float = 9.0
@export_range(1.0, 20.0, 0.5) var bot_ramp_leg_speed: float = 6.0

@export_group("The arena")

## Radius of the bowl floor, in metres. The bowl a server starts on, and `bfh_bowl` on the
## players' ballot (see `BfhBowls`).
@export_range(10.0, 200.0, 1.0) var arena_radius: float = 46.0

## Which bowls the players may vote between, by id (`bfh_bowl`, `bfh_small_bowl`,
## `bfh_big_bowl`; see `BfhBowls`). Empty offers all of them; one id is no vote at all.
@export var bowl_ids: PackedStringArray = PackedStringArray()

## The file that says which bowls this server ROTATES: `cfg/maps.yml` (gs-map's
## `GSMapRotationFile`: named rotations, `random` or `cycle`, wildcards, command names), looked for
## in the `--config` directory. Empty, or no such file, rotates every bowl.
@export var map_rotation_file: String = "cfg/maps.yml"

## How many crates are scattered at the start of a round.
@export_range(0, 200, 1) var crate_count: int = 34

## Whether the scatter keeps a lane clear in front of every bus start, and how big: a crate, barrel
## or block dropped there is the first thing a bus hits, and a block 13 m ahead of a start (it
## happened on the suite's seed) is a bus that ends its first second against it.
@export var scatter_clears_bus_lanes: bool = true
## The kept-clear lane's width and length, in metres, from the bus's start along the way it faces.
@export_range(0.0, 20.0, 0.5) var bus_lane_width: float = 6.0
@export_range(0.0, 60.0, 1.0) var bus_lane_length: float = 24.0

## Metres of floor round the scaffold's footprint that nothing is scattered into, to the prop's
## centre. A braced scaffold is a refuge from the buses, which is the opposite of what the scaffold
## is for. 4 m clears it and the block 3.74 m off that seed laid too.
@export_range(0.0, 20.0, 0.5) var scaffold_scatter_margin: float = 4.0

## How many barrels.
@export_range(0, 100, 1) var barrel_count: int = 9

## How high a barrel throws a runner standing against it, in metres of apex. Falls off with the
## blast, linearly, like the damage.
@export_range(0.0, 10.0, 0.1) var barrel_lift_height: float = 4.2

## Which hook the stacks end in (the three pillars past the dog-leg), by name. [code]tight[/code],
## the default, is the hook as built: gaps of 5.6 m that a bus fits and the bot bus never drives
## into, so a runner standing still in one is safe from bots.
@export_enum("tight", "wide") var hook_layout: String = "tight"

## The clear floor of the tank farm's courtyard's west lane, in metres: its 4.4 m drum is moved out
## along the lane's axis to leave this much. Read when the bowl is built, like [member hook_layout],
## for the same reason.
@export_range(4.8, 10.0, 0.1) var courtyard_west_lane: float = 7.6

## Whether the south rim has its colonnade (four pillars a walk's width off the wall). Read when the
## bowl is built, like [member hook_layout]. Off leaves the south rim open floor, which is where the
## suite measures a bus's straight, brakes and handbrake turn.
@export var south_run: bool = true

## Seed for where they land.
@export var arena_seed: int = 1337

## Whether a new layout is rolled each round.
@export var reseed_each_round: bool = true

## The server's movement ticks go through gs-player-controller's roster walk, in gs-sim; off is each controller's own tick.
@export var native_walk: bool = false


## `@export_group` -> the cfg file it lives in: `cfg/game/mg-buses-from-hell/config_<file>/game.yml`.
const CFG_FILES := {
	"Round": "round", "Sides": "round", "The arena": "round",
	"The runners": "players", "The world": "players", "The hammer": "players",
	"The buses": "buses", "The bots": "buses",
}


## The binder every entry point uses: [param config] layered, one cfg file per [constant CFG_FILES] entry.
static func make_binder(config: GSConfig, json_path := "") -> GSGameConfigBinder:
	var b := GSGameConfigBinder.create(config, "mg-buses-from-hell", "bfh", json_path)
	b.grouped = true
	b.group_files = CFG_FILES
	return b


func env_prefix() -> String:
	return "BFH_"


func cli_prefix() -> String:
	return "--bfh-"


func validate() -> GSResult:
	if round_seconds <= 0.0:
		return GSResult.fail(GSError.CODE_INVALID, "round_seconds must be positive.")

	if driver_count < 1:
		return GSResult.fail(GSError.CODE_INVALID, "A round needs at least one driver.")

	# A lethal speed at or above the top speed is a bus that can never kill anybody,
	# which reads as the collision code being broken rather than as two numbers that
	# disagree. Refused here, where the message can say which two.
	if bus_lethal_speed >= bus_top_speed:
		return GSResult.fail(
			GSError.CODE_INVALID,
			"bus_lethal_speed (%.1f) is at or above bus_top_speed (%.1f), so no bus could ever reach it."
				% [bus_lethal_speed, bus_top_speed],
		)

	# Breaking what is under it is the first thing the stuck rule does, so a reset sooner
	# than that would put a bus back on its start line for every crate it ever sat on.
	if bus_stuck_reset_seconds < bus_stuck_break_seconds:
		return GSResult.fail(
			GSError.CODE_INVALID,
			"bus_stuck_reset_seconds (%.1f) is below bus_stuck_break_seconds (%.1f)."
				% [bus_stuck_reset_seconds, bus_stuck_break_seconds],
		)

	if arena_radius < 8.0:
		return GSResult.fail(GSError.CODE_INVALID, "The bowl needs room to drive in.")

	return GSResult.success(null)


func describe() -> Dictionary:
	return {
		"round": "%.0f s" % round_seconds,
		"drivers": driver_count,
		"bowl": "%.0f m" % arena_radius,
		"crates": crate_count,
		"barrels": barrel_count,
		"barrel_lift": "%.1f m" % barrel_lift_height,
		"bus_top_speed": "%.1f m/s" % bus_top_speed,
		"bus_lethal_speed": "%.1f m/s" % bus_lethal_speed,
		"hook_layout": hook_layout,
		"courtyard_west_lane": "%.1f m" % courtyard_west_lane,
		"south_run": south_run,
		"bot_aim_past": "%.1f m" % bot_aim_past,
		"bot_steer_clearance": "%.1f m" % bot_steer_clearance,
		"bot_route": "%.1f m clear, replanned every %.1f s" % [bot_route_clearance, bot_route_replan],
		"bot_unwedge": "after %.1f s for %.1f s" % [bot_unwedge_after, bot_unwedge_seconds],
		"bus_stuck": "%.1f / %.1f s" % [bus_stuck_break_seconds, bus_stuck_reset_seconds],
	}


## Overridden to print what this game is tuned to rather than every field.
func describe_lines(_redact_sensitive: bool = true) -> PackedStringArray:
	var lines := PackedStringArray()
	lines.append("buses-from-hell configuration")
	var facts := describe()
	for key: String in facts:
		lines.append("  %-18s %s" % [key, facts[key]])
	return lines
