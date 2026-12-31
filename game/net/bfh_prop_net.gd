extends GSNetBehaviour

## What a crate, a barrel or a block replicates: where it is and how it is turned.

var prop: Node3D = null

var net_position: Vector3 = Vector3.ZERO
var net_rotation: Quaternion = Quaternion.IDENTITY


static var bodies: RefCounted = _make_mirror()


static func _make_mirror() -> RefCounted:
	return ClassDB.instantiate(&"GSSimBodyMirror")


## Names what gs-sim does for this script: where the body is and how it is drawn. A script that extends it keeps its own `pull` and `_draw`.
func _setup_mirror(shape: StringName, stock: String) -> void:
	bodies.bind(self, stock, shape)
