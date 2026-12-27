extends GSNetBehaviour

## What a crate, a barrel or a block replicates: where it is and how it is turned.

var prop: Node3D = null

var net_position: Vector3 = Vector3.ZERO
var net_rotation: Quaternion = Quaternion.IDENTITY


func _register_net_vars() -> void:
	_mirrored_as(&"prop", "bfh_prop_net.gd")
	replicate(&"net_position", GSNetVar.Type.VECTOR3_POSITION).interpolated()
	# Smallest-three, nine bits an element. A crate's orientation does not need more: the
	# error is under a degree, and nobody aligns a crate to a degree.
	replicate(&"net_rotation", GSNetVar.Type.QUATERNION).bits(9).interpolated()


## Where this body is, for anything that does not care what kind of body it is.
func replicated_position() -> Vector3:
	return net_position


## `GSSimBodyMirror`: reads every body into its behaviour before a snapshot and draws a client's from it. Null
## without a gs-sim that has it.
static var _mirror: Object = null


static func mirror() -> Object:
	if _mirror == null and ClassDB.class_exists(&"GSSimBodyMirror"):
		_mirror = ClassDB.instantiate(&"GSSimBodyMirror")

	return _mirror


## Names what gs-sim does for this script: where the body is and how it is drawn. A script that extends it keeps its own `pull` and `_draw`.
func _mirrored_as(shape: StringName, stock: String) -> void:
	var native := mirror()

	if native != null:
		native.call(&"bind", self, stock, shape)  # perf-lint: allow dynamic_call once per body


## Reads one body now, for its announcement; the bridge reads all of them every tick.
static func pull_now(behaviour: GSNetBehaviour) -> void:
	var native := mirror()

	if native != null:
		native.call(&"pull", behaviour)  # perf-lint: allow dynamic_call once per spawn


## Every body in [param nets] (values are behaviours), in one call.
static func pull_all(nets: Dictionary) -> void:
	var native := mirror()

	if native != null:
		native.call(&"pull_all", nets)  # perf-lint: allow dynamic_call one call a tick
