extends Node3D

## A barrel going off, as a client draws it: a fireball, a shock ring on the sand out to exactly the
## blast's reach, a flash of light and a few puffs of smoke.

## How far the blast reached, in metres. Set by [method configure]; one metre until then,
## rather than the barrel's shipped reach, so a blast nobody sized is visibly wrong.
var radius: float = 1.0
var _native: RefCounted = GSNativeHooks.make(&"GSSimBusesDraw", "the blast is still")

## Seconds since it went off.
var age: float = 0.0

const PUFFS := 7

var _core: MeshInstance3D = null
var _fireball: MeshInstance3D = null
var _area: MeshInstance3D = null
var _ring: MeshInstance3D = null
var _light: OmniLight3D = null
var _puffs: Array[MeshInstance3D] = []
var _built: bool = false


func _ready() -> void:
	if _native != null:
		_native.attach_blast(self)
	_build()
	_apply()


## Sizes it to [param reach]. Called by [BfhFx] the moment gs-fx hands the node over.
func configure(reach: float) -> void:
	radius = maxf(reach, 0.1)
	age = 0.0
	_build()
	_apply()


## How far the drawn ring reaches from the centre, in metres, measured off the mesh.
func drawn_reach() -> float:
	if _ring == null:
		return 0.0
	var box := _ring.global_transform * _ring.get_aabb()
	return maxf(box.size.x, box.size.z) * 0.5


func _build() -> void:
	if _built:
		return
	_built = true

	# [b]Alpha-blended, not additive, and the first render is why.[/b] Additive over a
	# bright sand bowl under a pale sky saturates to white: the fireball read as a white
	# ball and the ring as a white line. Blended orange reads over both.
	_core = _mesh("Core", _sphere(1.0), Color(1.0, 0.93, 0.55))
	_fireball = _mesh("Fireball", _sphere(1.0), Color(1.0, 0.42, 0.08))

	# The area it reached, faintly, and its edge, strongly: "was I inside it" is the
	# question, and a ring alone is an edge somebody has to judge the inside of.
	_area = _mesh("Area", _disc(), Color(0.95, 0.45, 0.12))
	_ring = _mesh("Ring", _torus(), Color(0.98, 0.5, 0.1))

	_light = OmniLight3D.new()
	_light.name = "Flash"
	_light.light_color = Color(1.0, 0.62, 0.3)
	_light.shadow_enabled = false
	add_child(_light)

	for i in range(PUFFS):
		_puffs.append(_mesh("Smoke%d" % i, _sphere(1.0), Color(0.3, 0.27, 0.25)))


func _apply() -> void:
	if _native != null:
		_native.apply_blast(self)


static func _sphere(r: float) -> SphereMesh:
	var sphere := SphereMesh.new()
	sphere.radius = r
	sphere.height = r * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	return sphere


static func _disc() -> CylinderMesh:
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 48
	return disc


static func _torus() -> TorusMesh:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 64
	torus.ring_segments = 6
	return torus


static func _material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = colour
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## The meshes a blast draws (sphere, disc, torus), each carrying the blast material, for the first-spawn prewarm: the
## first barrel blast otherwise compiled their pipelines mid-round (a 38.9 ms frame and 6 pipelines, perf-first-spawn-1).
static func warm_items() -> Array[Resource]:
	var out: Array[Resource] = []  # perf-lint: allow alloc once, under the loading cover
	for mesh: Mesh in [_sphere(1.0), _disc(), _torus()]:  # perf-lint: allow alloc once, under the loading cover
		mesh.surface_set_material(0, _material(Color(1.0, 0.42, 0.08)))
		out.append(mesh)
	return out


func _mesh(node_name: String, mesh: Mesh, colour: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = _material(colour)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

