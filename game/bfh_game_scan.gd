extends "bfh_game_hazards.gd"
## The buses' turn with gs-sim's `GSSimBuses`: one call a tick answers which runners and props each bus is near, and the
## script tests only those, in its own order. The script turn (`bfh_game_hazards.gd`) runs with no library, for a game that
## overrides one of [constant BUS_HOOKS], and for the buses after one whose hit, break or clearing moved the world.

## What a game may override that the native scan would step around.
const BUS_HOOKS: PackedStringArray = [
	"_bus_turn", "_hit_runners", "_touch", "_bus_hit", "_roof_of", "driver_of", "is_loading",
	"_break_props_under", "_is_under", "_strike", "_clear_props_under", "_unstick", "_upright",
]

## Off runs every turn in script.
var native_buses := true

## Asks the script the same question after each scan, over every pair, and counts what the scan left out.
var compare_buses := false

## Scans made, turns taken from one, turns run in script, pairs handed back; pairs compared and pairs left out wrongly.
var bus_counts: Dictionary[StringName, int] = {
	&"scans": 0, &"native_turns": 0, &"script_turns": 0, &"candidates": 0, &"compared": 0, &"missed": 0}

var _scan: RefCounted = null
var _scan_asked := false
## The live list whose bodies the library holds.
var _scan_props: Array[GSPropInstance] = []
var _scan_buses: Array[GSVehicleInstance] = []
var _scan_bodies: Array[Node3D] = []
var _scan_speeds := PackedFloat64Array()
var _scan_ids: Array[StringName] = []
var _scan_feet := PackedVector3Array()
## Bus instance id -> its driver, the first player in it as [method driver_of] finds.
var _scan_drivers: Dictionary[int, StringName] = {}
var _scan_rows := PackedInt32Array()
## Set once something in this tick's turns may have moved or removed what the scan read.
var _scan_stale := false


func _check_bus_impacts(delta: float) -> void:
	if not native_buses or not _has_scan():
		bus_counts[&"script_turns"] += _bus_ids.size()
		super(delta)
		return

	_gather_scan()
	if _scan_buses.is_empty():
		return
	_ask_scan()
	_scan_stale = false
	var cursor := 0
	for row in _scan_buses.size():
		if _scan_stale:
			bus_counts[&"script_turns"] += 1
			_bus_turn(_scan_buses[row].instance_id, delta)
		else:
			bus_counts[&"native_turns"] += 1
			cursor = _scanned_turn(row, cursor, delta)


## The library's scanner, asked for once: null with none, or for a game with its own bus rules.
func _has_scan() -> bool:
	if not _scan_asked:
		_scan_asked = true
		if GSSim.has(&"buses") and not GSNativeHooks.overridden(self, _stock_script(), BUS_HOOKS, "buses"):
			_scan = ClassDB.instantiate(GSSim.MODULES.get(&"buses", &""))  # perf-lint: allow dynamic_call made once; MODULES.get keeps an older gs-sim parsing
	return _scan != null


## This file's own script, from the chain of the one that runs.
func _stock_script() -> Script:
	var at: Script = get_script()
	while at.get_base_script() != null and at.resource_path.get_file() != "bfh_game_scan.gd":
		at = at.get_base_script()
	return at


## The buses that take a turn and the runners one can hit.
func _gather_scan() -> void:
	_scan_buses.clear()
	_scan_bodies.clear()
	_scan_speeds.clear()
	for instance_id in _bus_ids:
		var bus := vehicles.get_vehicle(instance_id)
		if bus == null or not bus.is_alive():
			continue
		var body := bus.body()
		if body == null:
			continue
		_scan_buses.append(bus)
		_scan_bodies.append(body)
		_scan_speeds.append(bus.velocity().length())

	_scan_ids.clear()
	_scan_feet.clear()
	_scan_drivers.clear()
	for id: StringName in players:
		var aboard := ride.vehicle_id_of(id)
		if not _scan_drivers.has(aboard):
			_scan_drivers[aboard] = id
		var player: BfhPlayer = players[id]
		if player.riding or player.health == null or not player.health.alive or int(sides.get(id, 0)) == TEAM_DRIVERS:
			continue
		_scan_ids.append(id)
		_scan_feet.append(player.global_position)


func _ask_scan() -> void:
	var live := props.live_props()
	if not is_same(live, _scan_props):
		_scan_props = live
		var _held: int = _scan.call(&"set_props", live) # perf-lint: allow dynamic_call only when the props changed
	var half := Vector3(BUS_HALF_WIDTH, BUS_HALF_HEIGHT, BUS_HALF_LENGTH)
	_scan_rows = _scan.call(&"scan", _scan_bodies, _scan_speeds, _scan_feet, BUS_REACH, half, BUS_BREAK_SPEED) # perf-lint: allow dynamic_call one a tick
	bus_counts[&"scans"] += 1
	bus_counts[&"candidates"] += _scan_rows.size() - 2 * _scan_buses.size()
	if compare_buses:
		_compare_scan()


## One bus's turn over the scan's rows from [param cursor]; returns where the next bus's start.
func _scanned_turn(row: int, cursor: int, delta: float) -> int:
	var bus := _scan_buses[row]
	var body := _scan_bodies[row]
	var bus_velocity := bus.velocity()
	var by: StringName = _scan_drivers.get(bus.instance_id, &"")

	var last := cursor + _scan_rows[cursor]
	if last > cursor:
		var roof := _roof_of(body)
		for at in range(cursor + 1, last + 1):
			var id := _scan_ids[_scan_rows[at]]
			if _touch(id, body, roof, bus_velocity, by):
				# A hit can kill, throw or unseat somebody: the rest are asked in script.
				_scan_stale = true
				_hit_runners(body, bus_velocity, by, id)
				break
	cursor = last + 1

	last = cursor + _scan_rows[cursor]
	if _scan_stale:
		_break_props_under(bus, bus_velocity.length(), by)
	elif last > cursor and prop_damage != null:
		var into_bus := body.global_transform.affine_inverse()
		for at in range(cursor + 1, last + 1):
			if _strike(_scan_props[_scan_rows[at]], into_bus, bus_velocity.length(), by):
				_scan_stale = true

	_unstick(bus, by, delta)
	_upright(bus, delta)
	return last + 1


func _clear_props_under(bus: GSVehicleInstance, by: StringName) -> void:
	_scan_stale = true
	super(bus, by)


## Every pair the script's own bounds accept has to be in the scan's rows.
func _compare_scan() -> void:
	var cursor := 0
	for row in _scan_buses.size():
		var at := _scan_bodies[row].global_position
		var last := cursor + _scan_rows[cursor]
		var near := _scan_rows.slice(cursor + 1, last + 1)
		for i in _scan_feet.size():
			if (_scan_feet[i] - at).length() <= BUS_REACH and not near.has(i):
				bus_counts[&"missed"] += 1
		cursor = last + 1

		last = cursor + _scan_rows[cursor]
		near = _scan_rows.slice(cursor + 1, last + 1)
		bus_counts[&"compared"] += _scan_feet.size()
		if _scan_speeds[row] >= BUS_BREAK_SPEED:
			var into_bus := _scan_bodies[row].global_transform.affine_inverse()
			bus_counts[&"compared"] += _scan_props.size()
			for i in _scan_props.size():
				if _is_under(_scan_props[i], into_bus) and not near.has(i):
					bus_counts[&"missed"] += 1
		cursor = last + 1
