class_name Guns
## The three guns: their numbers, their ammo, and what they look like.

enum { PISTOL, AR, RPG }

const STATS := [
	{name = "PISTOL", damage = 28.0, head = 2.0, gap = 0.18, auto = false, mag = 12, reload = 1.1, spread = 0.4, rocket = 0.0, blast = 0.0, bot_range = 9.0, muzzle = Vector3(0, 0.05, -0.18)},
	{name = "AR", damage = 14.0, head = 2.0, gap = 0.1, auto = true, mag = 30, reload = 1.8, spread = 1.4, rocket = 0.0, blast = 0.0, bot_range = 14.0, muzzle = Vector3(0, 0.055, -0.6)},
	{name = "RPG", damage = 120.0, head = 1.0, gap = 0.5, auto = false, mag = 1, reload = 2.6, spread = 0.0, rocket = 20.0, blast = 4.0, bot_range = 16.0, muzzle = Vector3(0, 0.08, -0.65)},
]
const RANGE := 80.0

## Ammo, fire rate and reloading for one gun being carried.
class Held:
	var stats: Dictionary
	var kind: int
	var ammo: int
	var reloading := false
	var _next := 0.0
	var _done := 0.0

	func _init(k: int) -> void:
		kind = k
		stats = STATS[k]
		ammo = stats.mag

	## True once, when a reload finishes.
	func tick(now: float) -> bool:
		if not reloading or now < _done:
			return false
		reloading = false
		ammo = stats.mag
		return true

	## True if a shot leaves the gun now.
	func try_fire(now: float, held: bool, pressed: bool) -> bool:
		if reloading or ammo <= 0 or now < _next or not (held if stats.auto else pressed):
			return false
		ammo -= 1
		_next = now + stats.gap
		if ammo == 0:
			reload(now)
		return true

	func reload(now: float) -> bool:
		if reloading or ammo >= stats.mag:
			return false
		reloading = true
		_done = now + stats.reload
		return true

	func refill() -> void:
		reloading = false
		ammo = stats.mag
		_next = 0.0

const METAL := Color(0.3, 0.32, 0.35)
const GRIP := Color(0.14, 0.14, 0.15)
const OLIVE := Color(0.35, 0.4, 0.2)
const SIGHT := Color(1, 0.85, 0.3)
const WARHEAD := Color(0.75, 0.3, 0.15)

# shape, color, position, size, tilt in degrees. The hand is at the origin and the barrel points along -z.
const PARTS := [
	[
		["box", GRIP, Vector3(0, -0.03, 0), Vector3(0.03, 0.11, 0.045), -12],
		["box", METAL, Vector3(0, 0.045, -0.06), Vector3(0.035, 0.045, 0.2), 0],
		["box", GRIP, Vector3(0, 0.015, -0.06), Vector3(0.028, 0.02, 0.16), 0],
		["tube", GRIP, Vector3(0, 0.05, -0.165), Vector3(0.018, 0.02, 0.018), 90],
		["box", SIGHT, Vector3(0, 0.073, -0.15), Vector3(0.006, 0.012, 0.01), 0],
	], [
		["box", GRIP, Vector3(0, -0.04, 0), Vector3(0.032, 0.12, 0.045), -15],
		["box", METAL, Vector3(0, 0.05, -0.08), Vector3(0.045, 0.075, 0.32), 0],
		["box", GRIP, Vector3(0, 0.04, 0.2), Vector3(0.036, 0.09, 0.25), 0],
		["box", GRIP, Vector3(0, 0.05, -0.33), Vector3(0.05, 0.06, 0.2), 0],
		["tube", METAL, Vector3(0, 0.055, -0.5), Vector3(0.02, 0.18, 0.02), 90],
		["box", METAL, Vector3(0, -0.05, -0.13), Vector3(0.028, 0.16, 0.06), 12],
		["box", GRIP, Vector3(0, 0.105, -0.06), Vector3(0.015, 0.035, 0.14), 0],
		["box", SIGHT, Vector3(0, 0.1, -0.4), Vector3(0.008, 0.04, 0.01), 0],
	], [
		["box", GRIP, Vector3(0, -0.03, 0), Vector3(0.032, 0.12, 0.045), -12],
		["box", GRIP, Vector3(0, -0.02, -0.2), Vector3(0.03, 0.1, 0.04), 0],
		["tube", OLIVE, Vector3(0, 0.08, -0.02), Vector3(0.085, 0.84, 0.085), 90],
		["tube", METAL, Vector3(0, 0.08, 0.42), Vector3(0.13, 0.07, 0.13), 90],
		["box", METAL, Vector3(-0.055, 0.13, -0.1), Vector3(0.02, 0.06, 0.05), 0],
	],
]
const ROCKET := [
	["tube", METAL, Vector3(0, 0, 0.08), Vector3(0.05, 0.2, 0.05), 90],
	["ball", WARHEAD, Vector3(0, 0, -0.08), Vector3(0.12, 0.12, 0.26), 0],
]
const ROCKET_IN_TUBE := Vector3(0, 0.08, -0.5)

static var _meshes := {}

## One mesh per model, so each gun is a single draw.
static func mesh(parts: Array) -> ArrayMesh:
	if _meshes.has(parts):
		return _meshes[parts]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in parts:
		var shape: PrimitiveMesh
		match p[0]:
			"box":
				shape = BoxMesh.new()
			"tube":
				shape = CylinderMesh.new()
				shape.top_radius = 0.5
				shape.bottom_radius = 0.5
				shape.height = 1.0
				shape.radial_segments = 12
				shape.rings = 0
			_:
				shape = SphereMesh.new()
				shape.radial_segments = 12
				shape.rings = 6
		var at := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(p[4])) * Basis.from_scale(p[3]), p[2])
		var normals := at.basis.inverse().transposed()
		var a := shape.get_mesh_arrays()
		for i: int in a[Mesh.ARRAY_INDEX]:
			st.set_color(p[1])
			st.set_normal((normals * a[Mesh.ARRAY_NORMAL][i]).normalized())
			st.add_vertex(at * a[Mesh.ARRAY_VERTEX][i])
	st.index()
	var made := st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.6
	made.surface_set_material(0, m)
	_meshes[parts] = made
	return made

static func model(parts: Array) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh(parts)
	return node
