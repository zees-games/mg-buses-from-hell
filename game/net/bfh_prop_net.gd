extends GSNetBehaviour

## What a crate, a barrel or a block replicates: where it is and how it is turned.

var prop: Node3D = null

var net_position: Vector3 = Vector3.ZERO
var net_rotation: Quaternion = Quaternion.IDENTITY


func _register_net_vars() -> void:
	_setup_mirror(&"prop", "bfh_prop_net.gd")
	replicate(&"net_position", GSNetVar.Type.VECTOR3_POSITION).interpolated()
	# Smallest-three, nine bits an element. A crate's orientation does not need more: the
	# error is under a degree, and nobody aligns a crate to a degree.
	replicate(&"net_rotation", GSNetVar.Type.QUATERNION).bits(9).interpolated()


## Where this body is, for anything that does not care what kind of body it is.
func replicated_position() -> Vector3:
	return net_position


## `GSSimBodyMirror`: reads every body into its behaviour before a snapshot and draws a client's from it.
static var bodies: RefCounted = _make_mirror()


static func _make_mirror() -> RefCounted:
	return ClassDB.instantiate(&"GSSimBodyMirror")


## Names what gs-sim does for this script: where the body is and how it is drawn. A script that extends it keeps its own `pull` and `_draw`.
func _setup_mirror(shape: StringName, stock: String) -> void:
	bodies.bind(self, stock, shape)
