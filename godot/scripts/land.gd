class_name Land
extends Node3D
## The Plains map dug into trenches: nine copies of one square, so it looks endless when you cross an edge.
## The digging itself is done by tools/build_trenches.gd.

const SQUARE := 100.0
const STONES := Vector3(0, 1.62965, 0)
const MIRROR := Vector3(5.2, 1.62965, 13.5)

# The grass picture turns to churned mud where the color's alpha says so.
const GRASS := "shader_type spatial;
render_mode specular_disabled;
uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float lamps;
uniform float wet;
varying vec2 at;
varying vec3 spot;
void vertex() { spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz / 4.0; }
void fragment() {
	vec3 g = texture(grass, at).rgb;
	float light = dot(g, vec3(0.35, 0.5, 0.15));
	float patches = dot(texture(grass, at * 0.13).rgb, vec3(0.5)) - 0.25;
	vec3 mud = vec3(0.17, 0.115, 0.07) * (0.55 + light * 2.6);
	float k = smoothstep(0.35, 0.75, COLOR.a + (light - 0.18) * -0.9 + patches * 0.5);
	ALBEDO = mix(g, mud, k) * COLOR.rgb * 2.0;
	ALBEDO *= 1.0 - 0.35 * wet;
	EMISSION = ALBEDO * vec3(1.0, 0.62, 0.28) * UV.x * lamps;
	ROUGHNESS = 1.0;
}"

# Planks: boards run along UV.y and are 18 cm wide.
const TIMBER := "shader_type spatial;
render_mode specular_disabled;
uniform sampler2D grass : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float lamps;
uniform float wet;
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 4375.85); }
void fragment() {
	float row = UV.x / 0.18;
	float board = floor(row);
	float along = UV.y / 1.7 + hash(vec2(board, 3.0));
	vec2 edge = vec2(fract(row), fract(along));
	float soft = fwidth(row) * 1.5;
	float gap = smoothstep(0.0, 0.05 + soft, edge.x) * smoothstep(0.0, 0.05 + soft, 1.0 - edge.x);
	gap = mix(gap, 0.8, clamp(soft, 0.0, 1.0)) * mix(1.0, smoothstep(0.0, 0.012, edge.y), 0.7);
	float grain = texture(grass, vec2(UV.x * 1.7 + hash(vec2(board, 1.0)), UV.y * 0.09)).g;
	float tint = 0.75 + 0.5 * hash(vec2(board, floor(along)));
	ALBEDO = vec3(0.20, 0.135, 0.08) * (0.5 + grain * 2.0) * tint * mix(0.18, 1.0, gap) * (1.0 - 0.3 * wet);
	EMISSION = ALBEDO * vec3(1.0, 0.62, 0.28) * COLOR.r * lamps * 1.4;
	ROUGHNESS = 1.0;
}"

# Every tree and tuft is a flat picture that turns to face you.
const PICTURES := "shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform;
uniform sampler2D pictures : source_color, repeat_disable, filter_linear_mipmap;
uniform vec3 light = vec3(1.0);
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
	ALBEDO = c.rgb * light;
}"

# The glow around each lantern.
const LANTERN := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
uniform sampler2D sheet : source_color, repeat_disable, filter_linear_mipmap;
uniform float lamps;
varying float k;
void vertex() {
	vec3 at = (VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float n = float(INSTANCE_ID);
	k = 0.85 + 0.1 * sin(TIME * 11.0 + n * 3.0) + 0.08 * sin(TIME * 23.0 + n * 7.0);
	VERTEX = at + VERTEX * 0.75 + normalize(-at) * 0.12;
	NORMAL = vec3(0.0, 0.0, 1.0);
	k *= smoothstep(60.0, 20.0, -at.z);
	UV = (vec2(1.0, 1.0) + UV) / vec2(3.0, 2.0);
}
void fragment() {
	ALBEDO = vec3(1.0, 0.6, 0.25) * texture(sheet, UV).rgb;
	ALPHA = texture(sheet, UV).a * k * min(1.0, 0.15 + lamps * 0.4);
}"

## Where people start, the fire steps they shoot from, and the tables of spare guns, for each team.
var trenches: Dictionary = load("res://assets/Trenches.res").get_meta("trenches")

var _looks: Array[ShaderMaterial] = []
# The lobby is made of these too.
var grass := _shader(GRASS, "grass", "res://assets/Plains_Grass.png")
var wood := _shader(TIMBER, "grass", "res://assets/Plains_Grass.png")
var pictures := _shader(PICTURES, "pictures", "res://assets/Plains_Trees.png")
var lantern := _shader(LANTERN, "sheet", "res://assets/Puffs.png")

func _ready() -> void:
	var ground: Mesh = load("res://assets/TrenchGround.res")
	var timber: Mesh = load("res://assets/TrenchTimber.res")
	var props: Array = load("res://assets/TrenchProps.res").get_meta("meshes")
	var trees: Mesh = load("res://assets/TrenchPictures.res")
	var stones: Mesh = load("res://assets/Solid_Stones.res")
	var sign_: Mesh = load("res://assets/Solid_Sign.res")
	var painted := Rig.material("Painted")

	# One solid body for each material, so bullets and hands know what they've hit.
	var bodies := {}
	for what in ["dirt", "wood", "metal"]:
		bodies[what] = StaticBody3D.new()
		bodies[what].set_meta("what", what)
		add_child(bodies[what])
		trenches.solid[what].backface_collision = true
	var shapes := [[ground.create_trimesh_shape(), Vector3.ZERO, "dirt"], [stones.create_trimesh_shape(), STONES, "dirt"], [sign_.create_trimesh_shape(), STONES, "wood"]]
	for what: String in trenches.solid: shapes.append([trenches.solid[what], Vector3.ZERO, what])
	for t: Array in trenches.trunks:
		var c := CapsuleShape3D.new()
		c.radius = t[1]
		c.height = t[2]
		shapes.append([c, t[0], "wood"])
	for x in [-1, 0, 1]:
		for z in [-1, 0, 1]:
			var at := Vector3(x, 0, z) * SQUARE
			_show(ground, grass, at)
			_show(timber, wood, at).visibility_range_end = 90.0
			for piece: Mesh in props: _show(piece, null, at).visibility_range_end = 62.0
			_show(trees, pictures, at).custom_aabb = AABB(Vector3(-58, -4, -58), Vector3(116, 20, 116))
			_show(stones, painted, at + STONES)
			_show(sign_, painted, at + STONES)
			# The board by the mirror.
			var board := _words("CHANGE YOUR HAT\nIN THE MENU", Transform3D(Basis(Vector3(0.596, 0, 0.803), Vector3.UP, Vector3(-0.803, 0, 0.596)), at + STONES + Vector3(3.592, 1.28, 10.77)))
			board.font_size = 64
			board.pixel_size = 0.0019
			board.width = 700
			for s in shapes:
				_solid(bodies[s[2]], s[0], at + s[1])
	var glows := MultiMesh.new()
	glows.transform_format = MultiMesh.TRANSFORM_3D
	glows.mesh = QuadMesh.new()
	glows.instance_count = trenches.lamps.size() * 9
	for i in glows.instance_count:
		var square := Vector3(i % 9 / 3 - 1, 0, i % 9 % 3 - 1) * SQUARE
		glows.set_instance_transform(i, Transform3D(Basis.IDENTITY, trenches.lamps[i / 9] + square))
	var shine := MultiMeshInstance3D.new()
	shine.multimesh = glows
	shine.material_override = lantern
	add_child(shine)
	for s: Array in trenches.signs:
		_words(s[1], s[0])

func _words(text: String, at: Transform3D) -> Label3D:
	var words := Label3D.new()
	words.text = text
	words.transform = at
	words.font_size = 48
	words.pixel_size = 0.0016
	words.outline_size = 0
	words.modulate = Color(0.12, 0.08, 0.05)
	words.shaded = true
	words.width = 540
	words.autowrap_mode = TextServer.AUTOWRAP_WORD
	words.visibility_range_end = 14.0
	add_child(words)
	return words

## Time of day: how bright the trees are, how much the lanterns show, and whether it's raining.
func light(trees: Color, lamps: float, wet: float) -> void:
	for m in _looks:
		m.set_shader_parameter("light", Vector3(trees.r, trees.g, trees.b))
		m.set_shader_parameter("lamps", lamps)
		m.set_shader_parameter("wet", wet)

func _shader(code: String, slot: String, picture: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	m.set_shader_parameter(slot, load(picture))
	_looks.append(m)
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
