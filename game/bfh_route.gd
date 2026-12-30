extends RefCounted

## A route for a bot bus through a town: the streets between the buildings, found on a grid laid
## over the one obstacle description and pulled straight.

## Grid pitch in metres. A street leaves 0.8 m of open centre line at the default clearance, so
## a cell must be narrower than that or a street could fall between two columns of cells.
const CELL := 0.8

## How far (in cells) the nearest open cell is searched for when a point is inside a solid one.
const SEARCH := 8

## What a subclass may answer for itself. This script has none of them, so only an override is ever asked.
const ROUTE_HOOKS: PackedStringArray = [
	"_clear", "_farthest_from_origin", "_segment_hits_rect", "_cell_of", "_centre", "_open_near",
]

var _grid := AStarGrid2D.new()
## Holds the same grid and every line test; null without gs-sim, and then nothing is planned.
var _streets: RefCounted = null


## Lays the grid over a bowl of [param radius] with [param obstacles] (axis and
## [param radii]) and [param slabs] (the ramp's and the deck's, in plan), for a
## bus kept [param clearance] off all of them. [param slabs] are the ramp's and the deck's footprints.
func build(radius: float, obstacles: PackedVector3Array, radii: PackedFloat32Array,
		slabs: Array[Rect2], clearance: float) -> void:
	var size := int(ceil(radius * 2.0 / CELL)) + 1
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, size, size)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()

	_streets = _native_streets()
	if _streets == null:
		return
	var runs: PackedInt32Array = _streets.call(&"lay", radius, obstacles, radii, slabs, clearance, CELL, _make_asked()) # perf-lint: allow dynamic_call once a grid
	for at in range(0, runs.size(), 3):
		_grid.fill_solid_region(Rect2i(runs[at], runs[at + 1], 1, runs[at + 2]))


func _make_asked() -> Dictionary[Variant, Variant]:
	var own: Dictionary[Variant, Variant] = {}
	for hook in ROUTE_HOOKS:
		if has_method(hook):
			own[hook] = Callable(self, hook)
	return own


func _native_streets() -> RefCounted:
	if not GSSim.has(&"bus_streets"):
		return null
	return ClassDB.instantiate(GSSim.MODULES.get(&"bus_streets", &""))  # perf-lint: allow dynamic_call once a grid; MODULES.get keeps an older gs-sim parsing


## Waypoints from [param from] to [param to], not including [param from], or empty when the
## straight line between them is already clear (or no way was found: the caller drives at
## the target and the stuck rule is what is left, as before).
func plan(from: Vector3, to: Vector3) -> PackedVector3Array:
	if _streets == null:
		return PackedVector3Array()
	var ends: PackedInt32Array = _streets.call(&"ends", from, to, SEARCH) # perf-lint: allow dynamic_call one a plan
	if ends.is_empty():
		return PackedVector3Array()
	var path := _grid.get_id_path(Vector2i(ends[0], ends[1]), Vector2i(ends[2], ends[3]))
	return _streets.call(&"pull", from, to, path) # perf-lint: allow dynamic_call one a plan
