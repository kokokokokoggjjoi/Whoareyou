class_name Land
extends Node3D
## The Plains map: nine copies of one square, so it looks endless when you cross an edge.

const SQUARE := 100.0
const STONES := Vector3(0, 1.62965, 0)
const MIRROR := Vector3(5.2, 1.62965, 13.5)
# Half the cover: x, z and size. The other half is the same turned around, so it's fair.
const COVER := [
	Vector3(4, 21, 1.3), Vector3(-7, 20, 1.3), Vector3(14, 16, 1.7), Vector3(-15, 14, 1.5),
	Vector3(7, 9, 1.5), Vector3(-5, 7, 1.7), Vector3(16, 4, 1.4), Vector3(2, 2.5, 1.5),
]

const GRASS := "shader_type spatial;
render_mode specular_disabled;
uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz / 4.0; }
void fragment() { ALBEDO = texture(grass, at).rgb * COLOR.rgb * 2.0; ROUGHNESS = 1.0; }"

# Every tree and tuft is a flat picture that turns to face you.
const PICTURES := "shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform;
uniform sampler2D pictures : source_color, repeat_disable, filter_linear_mipmap;
void vertex() {
	vec3 foot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 to_eye = INV_VIEW_MATRIX[3].xz - foot.xz;
	to_eye = length(to_eye) > 0.001 ? normalize(to_eye) : vec2(0.0, 1.0);
	foot += vec3(to_eye.y, 0.0, -to_eye.x) * UV2.x + vec3(0.0, UV2.y, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(foot, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec4 c = texture(pictures, UV);
	if (c.a < 0.45) discard;
	ALBEDO = c.rgb * vec3(1.12, 1.12, 1.08);
}"

func _ready() -> void:
	var ground: Mesh = load("res://assets/PlainsGround.res")
	var trees: Mesh = load("res://assets/PlainsPictures.res")
	var stones: Mesh = load("res://assets/Solid_Stones.res")
	var sign_: Mesh = load("res://assets/Solid_Sign.res")
	var letters: Mesh = load("res://assets/Leaf_Letters.res")
	var land: Resource = load("res://assets/Land.res")
	var grass := _shader(GRASS, "grass", "res://assets/Plains_Grass.png")
	var pictures := _shader(PICTURES, "pictures", "res://assets/Plains_Trees.png")
	var painted := Rig.material("Painted")

	var solid := StaticBody3D.new()
	add_child(solid)
	var shapes := [[ground.create_trimesh_shape(), Vector3.ZERO], [stones.create_trimesh_shape(), STONES],
		[sign_.create_trimesh_shape(), STONES]]
	for t: Array in land.get_meta("trunks"):
		var c := CapsuleShape3D.new()
		c.radius = t[1]
		c.height = t[2]
		shapes.append([c, t[0]])
	for x in [-1, 0, 1]:
		for z in [-1, 0, 1]:
			var at := Vector3(x, 0, z) * SQUARE
			_show(ground, grass, at)
			_show(trees, pictures, at).custom_aabb = AABB(Vector3(-58, -4, -58), Vector3(116, 20, 116))
			_show(stones, painted, at + STONES)
			_show(sign_, painted, at + STONES)
			_show(letters, painted, at + STONES)
			for s in shapes:
				_solid(solid, s[0], at + s[1])

	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.42, 0.25)
	wood.roughness = 1.0
	for crate: Array in land.get_meta("crates"):
		var box := BoxMesh.new()
		box.size = Vector3.ONE * crate[1]
		_show(box, wood, crate[0])
		var shape := BoxShape3D.new()
		shape.size = box.size
		_solid(solid, shape, crate[0])

func _shader(code: String, slot: String, picture: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	m.set_shader_parameter(slot, load(picture))
	return m

func _show(mesh: Mesh, m: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = m
	node.position = at
	add_child(node)
	return node

func _solid(body: StaticBody3D, shape: Shape3D, at: Vector3) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	body.add_child(node)
