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
