class_name Effects
extends Node3D
## Smoke, fire, sparks, tracers, marks on the ground, shadows and words that float up.
## Each particle is set once and then moved by the graphics chip, so hundreds cost next to nothing.

enum { PUFF, PUFF_B, PUFF_C, FLASH, GLOW, RING }
const SMOKES := 150
const FIRES := 200
const MARKS := 90
const SHADOWS := 24
const GUSHES := 260
## Pictures of blood in the air.
enum { BURST, BURST_B, DROPS, DROP }

const FLY := "
uniform sampler2D sheet : source_color, repeat_disable, filter_linear_mipmap;
uniform float now;
uniform vec3 tint = vec3(1.0);
uniform vec2 grid = vec2(3.0, 2.0);
varying vec4 paint;
// The instance's matrix isn't a real one: it holds speed, sizes, gravity, birth, life and drag.
void vertex() {
	vec3 speed = MODEL_MATRIX[0].xyz;
	float size_a = MODEL_MATRIX[1].x, size_b = MODEL_MATRIX[1].y, fall = MODEL_MATRIX[1].z;
	float born = MODEL_MATRIX[2].x, life = MODEL_MATRIX[2].y, drag = MODEL_MATRIX[2].z;
	float age = now - born;
	float t = age / max(life, 0.001);
	float gone = drag > 0.01 ? (1.0 - exp(-drag * age)) / drag : age;
	vec3 at = MODEL_MATRIX[3].xyz + speed * gone + vec3(0.0, -0.5 * fall * age * age, 0.0);
	vec3 eye = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	float size = mix(size_a, size_b, sqrt(clamp(t, 0.0, 1.0)));
	vec2 corner = VERTEX.xy * 2.0;
	if (INSTANCE_CUSTOM.z > 0.0) {      // a streak lying along its own flight
		vec3 way = (VIEW_MATRIX * vec4(speed * exp(-drag * age) - vec3(0.0, fall * age, 0.0), 0.0)).xyz;
		vec3 along = normalize(way + vec3(0.0001));
		vec3 side = normalize(cross(along, eye));
		eye += side * corner.x * size * 0.5 + along * corner.y * INSTANCE_CUSTOM.z * 0.5;
	} else {
		float turn = INSTANCE_CUSTOM.y * 6.283 + INSTANCE_CUSTOM.w * age;
		eye.xy += mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * corner * size * 0.5;
	}
	if (t < 0.0 || t >= 1.0) eye = vec3(0.0, 0.0, 9999.0);
	VERTEX = eye;
	NORMAL = vec3(0.0, 0.0, 1.0);
	float cell = floor(INSTANCE_CUSTOM.x + 0.5);
	UV = (vec2(mod(cell, grid.x), floor(cell / grid.x)) + mix(vec2(0.01), vec2(0.99), UV)) / grid;
	paint = COLOR;
	paint.a *= min(1.0, (1.0 - t) * 1.6) * smoothstep(0.0, 0.04, t + 0.03);
	paint.a *= smoothstep(0.1, 0.5, -eye.z);      // don't fill your eyes with it
}"
const SMOKE := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;" + FLY + "
void fragment() {
	vec4 c = texture(sheet, UV);
	ALBEDO = c.rgb * paint.rgb * tint;
	ALPHA = c.a * paint.a;
}"
const FIRE := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;" + FLY + "
void fragment() {
	vec4 c = texture(sheet, UV);
	ALBEDO = c.rgb * paint.rgb;
	ALPHA = c.a * paint.a;
}"
const FLAT := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D sheet : source_color, repeat_disable, filter_linear_mipmap;
void vertex() {
	float cell = floor(INSTANCE_CUSTOM.x + 0.5);
	UV = (vec2(mod(cell, 3.0), floor(cell / 3.0)) + mix(vec2(0.01), vec2(0.99), UV)) / vec2(3.0, 2.0);
}
void fragment() { ALBEDO = COLOR.rgb; ALPHA = texture(sheet, UV).a * COLOR.a; }"

var war: War
var _now := 0.0
var _smoke: MultiMesh
var _fire: MultiMesh
var _marks: MultiMesh
var _blood: MultiMesh
var _shadows: MultiMesh
var _count := {}
var _looks: Array[ShaderMaterial] = []
var _lights: Array[OmniLight3D] = []
var _light := 0
var _words: Array[Label3D] = []
var _word := 0

func _init(w: War) -> void:
	war = w
	_smoke = _many(SMOKE, SMOKES, 2)
	_blood = _many(SMOKE, GUSHES, 1, "Splash", Vector2(2, 2))
	_fire = _many(FIRE, FIRES, 3)
	_marks = _many(FLAT, MARKS, -2)
	_shadows = _many(FLAT, SHADOWS, -1)
	for i in 2:
		var l := OmniLight3D.new()
		l.omni_attenuation = 1.4
		l.light_specular = 0.2
		l.light_energy = 0.0
		l.visible = false
		add_child(l)
		_lights.append(l)
	for i in 8:
		var label := Label3D.new()
		label.font_size = 64
		label.outline_size = 14
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.render_priority = 21
		label.outline_render_priority = 20
		label.fixed_size = true
		label.visible = false
		add_child(label)
		_words.append(label)

func _many(code: String, count: int, order: int, sheet := "Puffs", grid := Vector2(3, 2)) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.use_custom_data = true
	var quad := QuadMesh.new()
	if code == FLAT:
		quad.orientation = PlaneMesh.FACE_Y
	m.mesh = quad
	m.instance_count = count
	for i in count:
		m.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -60, 0)))
		m.set_instance_custom_data(i, Color(0, 0, 0, 0))
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = code
	look.set_shader_parameter("sheet", load("res://assets/%s.png" % sheet))
	if code != FLAT: look.set_shader_parameter("grid", grid)
	look.render_priority = order
	if code != FLAT: _looks.append(look)
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.material_override = look
	node.custom_aabb = AABB(Vector3(-70, -30, -70), Vector3(140, 90, 140))
	add_child(node)
	return m

func play(sound: String, at: Vector3, volume := 0.7, pitch := 1.0) -> void:
	war.sounds.play(sound, at, volume, pitch)

# --- One particle

func _put(m: MultiMesh, cell: int, color: Color, at: Vector3, v: Vector3, from: float, to: float, life: float, drag := 0.0, fall := 0.0, long := 0.0, spin := 0.0) -> void:
	var i: int = (_count.get(m, -1) + 1) % m.instance_count
	_count[m] = i
	m.set_instance_transform(i, Transform3D(Basis(v, Vector3(from, to, fall), Vector3(_now, life, drag)), at))
	m.set_instance_color(i, color)
	m.set_instance_custom_data(i, Color(cell, randf(), long, spin))

func smoke(at: Vector3, v: Vector3, from: float, to: float, life: float, color := Color(0.55, 0.54, 0.52, 0.5), drag := 1.5, fall := -0.15) -> void:
	_put(_smoke, randi() % 3, color, at, v, from, to, life, drag, fall, 0.0, randf_range(-0.6, 0.6))

func fire(cell: int, color: Color, at: Vector3, v: Vector3, from: float, to: float, life: float, drag := 0.0, fall := 0.0, long := 0.0) -> void:
	_put(_fire, cell, color, at, v, from, to, life, drag, fall, long, randf_range(-2, 2))

## Blood in the air. A "long" one is stretched along its path.
func gush(cell: int, color: Color, at: Vector3, v: Vector3, from: float, to: float, life: float, drag := 0.0, fall := 9.81, long := 0.0) -> void:
	_put(_blood, cell, color, at, v, from, to, life, drag, fall, long, 0.0)

func sparks(at: Vector3, way: Vector3, count: int, speed: float, color := Color(1, 0.75, 0.3)) -> void:
	for i in count:
		var aside := Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1)) * 0.8
		fire(GLOW, color, at, (way + aside) * speed * randf_range(0.4, 1.2), 0.025, 0.01, randf_range(0.2, 0.55), 1.0, 9.0, 0.16)

func light(at: Vector3, color: Color, power: float, reach: float, seconds: float) -> void:
	if war.player != null and at.distance_to(war.player.head_at()) > 45.0:
		return
	_light = (_light + 1) % _lights.size()
	var l := _lights[_light]
	l.position = at
	l.light_color = color
	l.light_energy = power
	l.omni_range = reach
	l.set_meta("fade", power / seconds)
	l.visible = true

# --- Things that happen

func muzzle(at: Vector3, way: Vector3, size: float, sideways := Vector3.ZERO) -> void:
	fire(FLASH, Color(1, 0.82, 0.5), at + way * 0.06 * size, sideways, 0.3 * size, 0.42 * size, 0.045)
	fire(GLOW, Color(1, 0.55, 0.2, 0.7), at, sideways, 0.7 * size, 0.9 * size, 0.06)
	smoke(at + way * 0.1, way * 1.6 + Vector3.UP * 0.2, 0.08 * size, 0.5 * size, 0.7, Color(0.7, 0.7, 0.68, 0.22), 3.0)
	if randf() < 0.5: sparks(at, way * 1.4, 2, 5.0)
	light(at, Color(1, 0.75, 0.4), 1.6 * size, 5.0 + size, 0.07)

func tracer(from: Vector3, to: Vector3) -> void:
	var path := to - from
	if path.length() > 1.5:
		fire(GLOW, Color(1, 0.85, 0.5), from, path.normalized() * 220.0, 0.045, 0.045, path.length() / 220.0, 0.0, 0.0, minf(2.4, path.length() * 0.5))

## A bullet meeting something hard. "what" is what it's made of: dirt, wood or metal.
func impact(at: Vector3, n: Vector3, what: String) -> void:
	play(what, at, 0.5)
	match what:
		"dirt":
			smoke(at, n * 1.6 + Vector3.UP * 0.5, 0.06, 0.55, 0.8, Color(0.36, 0.27, 0.19, 0.6), 2.5, 0.6)
			for i in 3: war.gore.fling(at + n * 0.03, (n + Vector3(randf_range(-0.6, 0.6), 0.6, randf_range(-0.6, 0.6))) * randf_range(1, 3), randf_range(0.015, 0.03), War.DIRT, false)
		"wood":
			smoke(at, n * 0.9, 0.05, 0.3, 0.5, Color(0.5, 0.42, 0.32, 0.45), 2.5)
			for i in 3: war.gore.fling(at + n * 0.03, (n + Vector3(randf_range(-0.7, 0.7), 0.5, randf_range(-0.7, 0.7))) * randf_range(1, 3), 0.018, Color(0.5, 0.36, 0.2), false)
		"metal":
			sparks(at, n, 7, 4.0)
			fire(GLOW, Color(1, 0.8, 0.4), at, Vector3.ZERO, 0.25, 0.05, 0.08)
			if randf() < 0.5: play("ricochet", at, 0.5)
	mark(at, n, randf_range(0.05, 0.08), Color(0.03, 0.025, 0.02, 0.9), GLOW)

func explosion(at: Vector3, radius: float) -> void:
	play("boom", at, 1.0)
	fire(GLOW, Color(1, 0.9, 0.7), at, Vector3.ZERO, radius * 2.4, radius * 1.4, 0.16)
	fire(FLASH, Color(1, 0.85, 0.55), at, Vector3.ZERO, radius * 1.1, radius * 1.7, 0.09)
	fire(RING, Color(0.9, 0.8, 0.65, 0.4), at, Vector3.ZERO, 0.4, radius * 2.6, 0.28)
	for i in 9:
		var o := Vector3(randf_range(-1, 1), randf_range(-0.1, 1), randf_range(-1, 1)).normalized()
		fire(randi() % 3, Color(1, randf_range(0.35, 0.6), 0.12, 0.95), at + o * radius * 0.12, o * radius * 1.6, radius * 0.35, radius * 0.8, randf_range(0.28, 0.6), 4.0, -1.0)
	for i in 6:
		var o := Vector3(randf_range(-1, 1), randf_range(0.1, 1), randf_range(-1, 1)).normalized()
		var k := randf_range(0.1, 0.24)
		smoke(at + o * radius * 0.15, o * radius * 0.9 + Vector3.UP, radius * 0.4, radius * randf_range(0.8, 1.2), randf_range(1.6, 3.4), Color(k * 1.1, k, k * 0.9, 0.75), 2.2, -0.35)
	sparks(at, Vector3.UP * 0.6, 16, 9.0)
	light(at, Color(1, 0.65, 0.3), 5.0, radius * 4.0, 0.4)
	for i in 22:
		war.gore.fling(at, Vector3(randf_range(-1, 1), randf_range(0.8, 2.2), randf_range(-1, 1)) * 4.0, randf_range(0.04, 0.12), War.DIRT, false)
	var hit := war.ray(at + Vector3.UP * 0.4, at + Vector3.DOWN * 1.5)
	if hit: mark(hit.position + hit.normal * 0.02, hit.normal, minf(radius * 0.45, 2.0), Color(0.03, 0.025, 0.02, 0.8), GLOW)

func mark(at: Vector3, n: Vector3, size: float, color: Color, cell: int) -> void:
	var i: int = (_count.get(_marks, -1) + 1) % MARKS
	_count[_marks] = i
	_lay(_marks, i, at + n * (0.006 + 0.0002 * (i % 30)), n, size, color, cell, randf() * TAU)

func _lay(m: MultiMesh, i: int, at: Vector3, n: Vector3, size: float, color: Color, cell: int, turn: float) -> void:
	var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized().rotated(n, turn)
	m.set_instance_transform(i, Transform3D(Basis(side, n, side.cross(n)).scaled_local(Vector3.ONE * size), at))
	m.set_instance_color(i, color)
	m.set_instance_custom_data(i, Color(cell, 0, 0, 0))

## A soft shadow on the ground under someone. "which" is theirs to keep.
func shadow(which: int, at: Vector3, n: Vector3, high: float) -> void:
	if which < SHADOWS:
		_lay(_shadows, which, at + n * 0.02, n, 1.15 + high * 0.3, Color(0, 0, 0, 0.6 * clampf(1.0 - high / 2.5, 0, 1)), GLOW, 0.0)

func no_shadow(which: int) -> void:
	if which < SHADOWS:
		_shadows.set_instance_transform(which, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -60, 0)))

## Words that float up from a place, the same size however far away.
func say(text: String, at: Vector3, color := Color.WHITE, size := 1.0, seconds := 0.9) -> void:
	_word = (_word + 1) % _words.size()
	var label := _words[_word]
	label.text = text
	label.position = at
	label.modulate = color
	label.pixel_size = 0.00055 * size
	label.set_meta("ends", _now + seconds)
	label.visible = true

func clear() -> void:
	for m: MultiMesh in [_smoke, _fire, _marks, _blood]:
		for i in m.instance_count:
			m.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -60, 0)))

func tint(color: Color) -> void:
	for look in _looks: look.set_shader_parameter("tint", Vector3(color.r, color.g, color.b))

func tick(dt: float) -> void:
	_now += dt
	for look in _looks: look.set_shader_parameter("now", _now)
	for l in _lights:
		if l.visible:
			l.light_energy -= l.get_meta("fade") * dt
			l.visible = l.light_energy > 0.0
	for label in _words:
		if label.visible:
			var left: float = label.get_meta("ends") - _now
			label.position.y += dt * 0.35
			label.modulate.a = clampf(left * 4.0, 0, 1)
			label.outline_modulate.a = label.modulate.a
			label.visible = left > 0.0
