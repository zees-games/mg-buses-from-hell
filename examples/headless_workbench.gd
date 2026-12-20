extends GSGameWorkbenchSuite

## mg-buses-from-hell: the workbench over the config binder, one edit per profile set, the export and its cfg round trip.
## Run: godot --headless --path . res://examples/headless_workbench.tscn

const BfhConfig := preload("../game/bfh_config.gd")


func _make_config() -> GSConfig:
	return BfhConfig.new()


func _make_binder(config: GSConfig) -> GSGameConfigBinder:
	return BfhConfig.make_binder(config)


## Two bus starts, so the F9 section moves one.
func _make_spawn_model() -> GSGameMapEditSpawns:
	var points: Array = [{"id": "bus_0", "pos": Vector3(0, 0, 0), "yaw": 0.0, "team": "1"}, {"id": "bus_1", "pos": Vector3(4, 0, 2), "yaw": 90.0, "team": "1"}]
	return GSGameMapEditSpawns.make("mg-buses-from-hell", func() -> String: return "bowl", func(_map_id: String) -> Array: return points)
