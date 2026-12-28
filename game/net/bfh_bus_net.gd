extends "bfh_prop_net.gd"

## What a bus replicates, through [GSVehicleNetSync].

const BfhBus := preload("../../props/bfh_bus.gd")

## The instance, on the authority only. Null on a client, where a bus is a body being
## drawn where the server says it is and nothing more.
var vehicle: GSVehicleInstance = null

# The replicated properties, named by [GSVehicleNetSync]. Declared here because GDScript
# has no dynamic properties: `specs()` says what to send, and these are what it sends.
var net_x: float = 0.0
var net_y: float = 0.0
var net_z: float = 0.0
var net_orientation: Quaternion = Quaternion.IDENTITY
var net_speed: int = 0
var net_steering: int = 0
var net_health: int = 100
var net_occupancy: int = 0


## Declared from the addon's own table.
func _register_net_vars() -> void:
	_mirrored_as(&"bus", "bfh_bus_net.gd")

	for spec in GSVehicleNetSync.specs():
		var declaration := replicate(spec["property"], GSNetVar.Type[spec["type"]])

		if int(spec["bits"]) > 0:
			declaration.bits(int(spec["bits"]))

		if bool(spec["interpolated"]):
			declaration.interpolated()


## The vehicle layout's three floats, as the one vector everything else reads.
func replicated_position() -> Vector3:
	return Vector3(net_x, net_y, net_z)


## Whether a seat is taken, from the replicated mask. What a "get in" prompt reads.
func seat_occupied(seat_index: int) -> bool:
	return GSVehicleNetSync.is_seat_occupied(net_occupancy, seat_index)
