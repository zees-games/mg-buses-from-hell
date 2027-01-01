extends Node

const BfhAwards := preload("bfh_awards.gd")
const BfhContent := preload("bfh_content.gd")
const BfhPlayer := preload("bfh_player.gd")
const BfhStats := preload("bfh_stats.gd")

## What a player's round was worth: gs-stats counts it, gs-achievements decides what the counting
## earns.

const CHANNEL := "bfh.progress"

## Seconds after a hammer shove within which a bus driving into that crate credits the runner who
## moved it. Long enough for a bus that was ten metres off to arrive at cruising speed; short enough
## that a crate shoved in the first minute and hit in the third was not put there for the bus.
const SHOVE_CREDIT_SEC := 3.0

const REPORT_INTERVAL := 60.0

## Same name as the addon's default timer; spelled here because naming GSGameStatsReport from this script closes a script reference cycle that leaks at exit.
const REPORT_TIMER_NAME := "StatsReportTimer"

var _report_timer: Timer

## Somebody earned something. What the bridge tells them, and what an offline HUD shows.
signal unlocked(player_id: StringName, achievement: GSAchievement)

var stats: GSStatsTracker = null

## The skill rank, built on lifetime totals: baseline read at join, republished after each reading, forgotten on leave.
var rank: GSStatsRank = null

## Flattenings for the head-to-head table, through gs-stats' event feed; ids are player ids.
var feed: GSStatsEventFeed = null
var achievements: GSAchievementTracker = null

## The differencer between the two. See the class note.
var link: GSAchievementStatsLink = null

var _world: Node3D = null

## player id -> the round time they started standing: the top of the round, or when they
## joined it. See [method _seconds_up].
var _up_since: Dictionary = {}

## prop instance id -> {"by": player id, "at": round time}. The last hammer shove on each
## crate, until a bus hits it or [constant SHOVE_CREDIT_SEC] passes.
var _shoves: Dictionary = {}

## storage key -> player id, for turning an unlock back into somebody to tell.
var _player_of_key: Dictionary = {}

## `func(player_id: StringName) -> String`: the durable key for a person, or "" for none.
## Set by the module; see the class note.
var durable_key_fn: Callable = Callable()

## Player id -> the key fixed for them this session. See [method key_of].
var _fixed: Dictionary = {}


## The site boards over these numbers. Each holds a person's best visit; bots and people with no durable key are on none.
const BOARD_ROWS := [
	{"key": "bfh.runners_flattened", "stat": BfhStats.RUNNERS_FLATTENED, "name": "Road hog", "description": "Runners flattened in one visit.", "unit": "runners"},
	{"key": "bfh.rounds_survived", "stat": BfhStats.ROUNDS_SURVIVED, "name": "Road survivor", "description": "Rounds survived in one visit.", "unit": "rounds"},
	{"key": "bfh.crates_broken", "stat": BfhStats.CRATES_BROKEN, "name": "Crate smasher", "description": "Crates broken in one visit.", "unit": "crates"},
]
# By path: a gs-stats from before boards has no such file.
const BOARDS_SCRIPT := "res://addons/gs_stats/runtime/gs_stats_boards.gd"


## For gs-leaderboard's export_site_defs; null without the addons.
static func boards() -> Variant:
	return load(BOARDS_SCRIPT).definitions(BOARD_ROWS) if ResourceLoader.exists(BOARDS_SCRIPT) else null


## Turns the backbone report on or off at run time (the family cvar `stats_report`); the cvar is registered after this tracker is built, so attach() alone cannot see it.
func set_reporting(on: bool) -> GSResult:
	if stats == null:
		return GSResult.fail(GSError.CODE_STATE, "There is no stats tracker.")

	if achievements != null:
		achievements.report_to_backbone = on

	if not on:
		stats.report_to_backbone = false
		return GSResult.success(false)

	stats.report_to_backbone = true
	stats.define_on_start = true

	if not stats.reporter.is_available():
		stats.report_to_backbone = false
		GSLog.warn(CHANNEL, "stats reporting needs a backbone client with STATS_WRITE; staying off")
		return GSResult.fail(GSError.CODE_STATE, "No backbone client to report stats through.")

	if _report_timer == null:
		_report_timer = Timer.new()
		_report_timer.name = REPORT_TIMER_NAME
		_report_timer.wait_time = REPORT_INTERVAL
		_report_timer.autostart = true
		_report_timer.timeout.connect(func() -> void: stats.flush())
		stats.add_child(_report_timer)

	return GSResult.success(true)


## Builds both trackers and listens to [param world]. Call once, after this is in the tree
## and the world has built its props.
func attach(world: Node3D) -> GSResult:
	if world == null or world.get("props") == null or world.get("prop_damage") == null:
		return GSResult.fail(GSError.CODE_STATE, "Progress needs a world with its props built.")

	_world = world

	stats = GSStatsTracker.new()
	stats.name = "Stats"
	stats.schema = BfhStats.schema()
	# Off, and see the class note: nothing here has a key the backbone could file under.
	stats.report_to_backbone = false
	add_child(stats)

	feed = GSStatsEventFeed.new(stats)
	feed.key_of = func(id: Variant) -> StringName: return StringName(key_of(StringName(str(id))))
	feed.name_of = func(id: Variant) -> String:
		var body := _player(StringName(str(id)))
		return body.display_name if body != null else ""

	if ResourceLoader.exists(BOARDS_SCRIPT):
		var site_boards: GDScript = load(BOARDS_SCRIPT)
		site_boards.attach(stats, BOARD_ROWS, func(k: StringName) -> bool: return not String(k).begins_with("bfh-"))

	var counted := stats.start()
	if not counted.ok:
		return counted.wrap("the stats tracker")

	achievements = GSAchievementTracker.new()
	achievements.name = "Achievements"
	achievements.catalogue = BfhAwards.catalogue()
	achievements.store = GSAchievementStoreMemory.new()
	achievements.report_to_backbone = false
	# [b]Not registered.[/b] A registry name is global to the process and a server and an
	# offline world — or the suite's dozen worlds — would take it off each other. This node
	# owns both trackers and hands them to the link directly.
	achievements.register_as = &""
	add_child(achievements)

	var awarded := achievements.start()
	if not awarded.ok:
		return awarded.wrap("the achievement tracker")

	achievements.unlocked.connect(_on_unlocked)

	link = GSAchievementStatsLink.new()
	link.name = "StatsLink"
	link.tracker = achievements
	link.stats = stats
	add_child(link)

	var linked := link.start()
	if not linked.ok:
		return linked.wrap("the stats-to-achievements link")

	rank = _make_rank()

	world.connect("player_added", _on_player_added)
	world.connect("player_removed", _on_player_removed)
	world.connect("player_died", _on_player_died)
	world.connect("round_began", _on_round_began)
	world.connect("round_over", _on_round_over)
	world.connect("run_over", _on_run_over)
	world.connect("swung", _on_swung)
	world.connect("bus_struck", _on_bus_struck)
	(world.get("prop_damage") as GSPropDamage).broken.connect(_on_prop_broken)

	# Anybody already in the world. A world builds this in `_ready`, before any player
	# exists, so today this is empty — and a progress node attached late would otherwise
	# count nobody until they reconnected, with nothing saying so.
	for id: StringName in (world.get("players") as Dictionary):
		_on_player_added(id)

	return GSResult.success(self)


## The rank built from the run's stats, filed back on [member stats] under the player's key.
func _make_rank() -> GSStatsRank:
	var made := GSStatsRank.new()
	made.stat_id = BfhStats.RANK_SCORE
	made.terms = [
		{"stat": String(BfhStats.RUNNERS_FLATTENED), "weight": 3.0},
		{"stat": String(BfhStats.ROUNDS_SURVIVED), "weight": 2.0},
		{"stat": String(BfhStats.CRATES_INTO_PATH), "weight": 1.0},
		{"stat": String(BfhStats.CRATES_BROKEN), "weight": 0.5},
		{"stat": String(BfhStats.SECONDS_SURVIVED), "weight": 0.02},
	]
	# Filed straight on the tracker: going through _record would republish the rank from inside its own publish.
	made.record_fn = func(who: Variant, stat: StringName, value: float) -> void:  # hot-script: hook callback for events, setup or a script override, not on a traced tick path. Per-tick work here: WRITE IT IN RUST.
		var key := key_of(StringName(str(who)))
		if key != "" and stats != null:
			var _filed := stats.record(StringName(key), stat, value)
	made.key_fn = func(who: Variant) -> StringName: return StringName(key_of(StringName(str(who))))  # hot-script: hook callback for events, setup or a script override, not on a traced tick path. Per-tick work here: WRITE IT IN RUST.
	return made


# --- Keys

## The key a player's numbers are kept under, or empty for somebody who is not counted.
# hot-script: rules runs on an event: stats on a round, death, strike or swing event. Per-tick work here: WRITE IT IN RUST.
func key_of(player_id: StringName) -> String:
	if _fixed.has(player_id):
		return _fixed[player_id]

	var player := _player(player_id)

	if player == null or player.is_bot:
		return ""

	var key := "bfh-%s" % String(player_id)

	if durable_key_fn.is_valid():
		var durable := str(durable_key_fn.call(player_id))

		if durable != "":
			key = durable

	_fixed[player_id] = key
	return key


# hot-script: rules runs on an event: stats on a round, death, strike or swing event. Per-tick work here: WRITE IT IN RUST.
func _player(player_id: StringName) -> BfhPlayer:
	if _world == null or player_id == &"":
		return null
	return (_world.get("players") as Dictionary).get(player_id) as BfhPlayer


func _record(player_id: StringName, stat: StringName, value: float = 1.0) -> void:
	var key := key_of(player_id)

	if key == "" or stats == null:
		return

	var recorded := stats.record(StringName(key), stat, value)

	if not recorded.ok:
		# An undeclared id is a typo in this file and is the one failure worth a line: it
		# is a number the game is counting into nothing.
		GSLog.warn(CHANNEL, "a reading was refused", {
			"stat": String(stat), "why": recorded.error.message,
		})
		return

	publish_rank(player_id)


## Republishes the player's rank score from the stored lifetime totals plus this session.
func publish_rank(player_id: StringName) -> void:
	if rank == null or stats == null or key_of(player_id) == "":
		return

	var _score := rank.publish_lifetime(player_id, session_values(player_id), stats.schema)


# --- Players

func _on_player_added(player_id: StringName) -> void:
	var key := key_of(player_id)

	if key == "":
		return

	_player_of_key[key] = player_id
	_up_since[player_id] = float(_world.get("round_elapsed"))

	var player := _player(player_id)

	# Before this session's figures reach the store: reading later would count them twice.
	if rank != null and stats.store != null:
		rank.load_baseline(stats.store, player_id)

	stats.begin(StringName(key), player.display_name if player != null else "")

	# Not awaited: a join does not wait on a store.
	_begin(key)


# hot-script: rules runs once. Per-tick work here: WRITE IT IN RUST.
func _begin(key: String) -> void:
	var began: GSResult = await achievements.begin(key)

	if not began.ok:
		GSLog.warn(CHANNEL, "achievement progress could not be loaded", {
			"player": key, "why": began.error.message,
		})


func _on_player_removed(player_id: StringName) -> void:
	# The key they were counted under, which is not always one this function could build.
	var key: String = _fixed.get(player_id, "bfh-%s" % String(player_id))

	_up_since.erase(player_id)
	_fixed.erase(player_id)

	if not _player_of_key.has(key):
		return

	_player_of_key.erase(key)
	stats.end(StringName(key))
	if rank != null:
		rank.forget(player_id)
	# Without this the link holds one baseline per stat per player who has ever joined,
	# for as long as the server is up. Its own documentation says so.
	link.forget(key)
	_end(key)


func _end(key: String) -> void:
	var ended: GSResult = await achievements.end(key)

	if not ended.ok:
		GSLog.debug(CHANNEL, "achievement progress could not be saved", {
			"player": key, "why": ended.error.message,
		})


# --- What happened

## A bus touched a runner. Only a kill is a flattening, and only a driver who is a person
## is credited with one.
func _on_run_over(_player_id: StringName, by: StringName, lethal: bool) -> void:
	if lethal:
		_record(by, BfhStats.RUNNERS_FLATTENED)


## A runner is out: the seconds they stood this round go on their total.
func _on_player_died(player_id: StringName, by: StringName) -> void:
	if feed != null and by != &"":
		var _filed := feed.report_kill(by, player_id, "bus")

	_seconds_up(player_id)


func _on_round_began(_number: int) -> void:
	var now := float(_world.get("round_elapsed"))

	for id: Variant in _up_since.keys():
		_up_since[id] = now

	# Every crate is re-laid with the round, under new instance ids, so a shove from the
	# last round can never be credited — and the table would otherwise keep one row per
	# crate ever shoved for as long as the server is up.
	_shoves.clear()


## The round is over. Every runner still standing survived it.
func _on_round_over(_number: int, _winner: int) -> void:
	var runners: Array = _world.call("runners")

	for runner: BfhPlayer in runners:
		if runner.health == null or not runner.health.alive:
			continue

		_record(runner.player_id, BfhStats.ROUNDS_SURVIVED)
		_seconds_up(runner.player_id)


func _seconds_up(player_id: StringName) -> void:
	if not _up_since.has(player_id):
		return

	# Runners only, asked of the world rather than written as a side number here: a driver
	# out of their bus can be caught by a barrel, and seconds a driver "survived" are not
	# a number anybody on that side is playing for.
	var player := _player(player_id)
	if player == null or not (_world.call("runners") as Array).has(player):
		return

	var stood := float(_world.get("round_elapsed")) - float(_up_since[player_id])
	# Consumed, so a death and the round's end in one tick do not both count the round.
	_up_since.erase(player_id)

	# Whole seconds. A counter of fractions summed across a server's life accumulates the
	# rounding of every round; a second is what a player page shows anyway.
	var whole := floorf(stood)
	if whole >= 1.0:
		_record(player_id, BfhStats.SECONDS_SURVIVED, whole)


## A hammer went round. A crate it moved and did not break is remembered, in case a bus
## drives into it next.
func _on_swung(player_id: StringName, instance_id: int, broke: bool) -> void:
	if instance_id == 0 or broke:
		return

	_shoves[instance_id] = {"by": player_id, "at": float(_world.get("round_elapsed"))}


## A bus drove into a prop. If a runner shoved it there recently, that runner put it in
## the bus's path — once, however many ticks the bus spends against it.
func _on_bus_struck(instance_id: int, _by: StringName) -> void:
	if not _shoves.has(instance_id):
		return

	var shove: Dictionary = _shoves[instance_id]
	_shoves.erase(instance_id)

	if float(_world.get("round_elapsed")) - float(shove["at"]) > SHOVE_CREDIT_SEC:
		return

	_record(StringName(shove["by"]), BfhStats.CRATES_INTO_PATH)
	GSLog.debug(CHANNEL, "a shoved crate was in a bus's path", {
		"runner": String(shove["by"]), "prop": instance_id,
	})


## Anything broken, credited to whoever broke it if it was a crate. A barrel is not cover,
## and a block cannot break.
func _on_prop_broken(prop: GSPropInstance, _at: Vector3, by: StringName) -> void:
	_shoves.erase(prop.instance_id if prop != null else 0)

	if prop == null or prop.def == null or prop.def.id != BfhContent.CRATE:
		return

	_record(by, BfhStats.CRATES_BROKEN)


func _on_unlocked(key: String, achievement: GSAchievement) -> void:
	var player_id: StringName = _player_of_key.get(key, &"")

	# INFO: what an admin keeps. "I did the thing and was not told" is answered from here.
	GSLog.info(CHANNEL, "an achievement was unlocked", {
		"player": key, "achievement": String(achievement.id), "points": achievement.points,
	})

	if player_id != &"":
		unlocked.emit(player_id, achievement)


# --- Reading

## A player's numbers this session. Empty for a bot or a stranger.
# hot-script: rules runs on an event: stats on a round, death, strike or swing event. Per-tick work here: WRITE IT IN RUST.
func session_values(player_id: StringName) -> GSStatsValues:
	var key := key_of(player_id)

	if key == "" or stats == null:
		return GSStatsValues.new()

	return stats.session_values(StringName(key))


func is_unlocked(player_id: StringName, id: StringName) -> bool:
	var key := key_of(player_id)
	return key != "" and achievements != null and achievements.is_unlocked(key, id)


## What `bfh_stats` prints for one player.
func player_lines(player_id: StringName) -> PackedStringArray:
	var out := PackedStringArray()
	var key := key_of(player_id)

	if key == "":
		out.append("%s: not counted (a bot, or not in the world)" % String(player_id))
		return out

	var values := session_values(player_id)
	out.append("%s (%s), this session:" % [String(player_id), key])

	for def in BfhStats.schema().stats:
		out.append("  %-26s %s" % [def.display_name, def.format_value(values.get_value(def.id))])

	for row in achievements.listing(key):
		if row.has("at"):
			out.append("  earned: %s" % str(row.get("name", row.get("id", "?"))))

	return out


func describe() -> Dictionary:
	return {
		"players": _player_of_key.size(),
		"shoves_pending": _shoves.size(),
		"stats": stats.describe() if stats != null else {},
		"achievements": achievements.describe() if achievements != null else {},
	}


func describe_lines() -> PackedStringArray:
	var out := PackedStringArray()

	if stats != null:
		out.append_array(stats.describe_lines())

	if achievements != null:
		out.append_array(achievements.describe_lines())

	return out
