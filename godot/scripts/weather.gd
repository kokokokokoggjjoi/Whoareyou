class_name Weather
extends Node3D
## The sky, sun, fog, rain and time of day.

const NAMES := ["DAY", "DAWN", "NIGHT", "STORM"]
const TIMES := [
	{top = Color(0.42, 0.56, 0.7), haze = Color(0.79, 0.83, 0.81), sun = Color(1, 0.97, 0.9), power = 0.85, way = Vector3(-50, -25, 0), fill = Color(0.66, 0.69, 0.7), fill_power = 0.72,
		near = 18.0, far = 92.0, clouds = 0.55, cloud = Color(1, 1, 1), shade = Color(0.62, 0.67, 0.72), stars = 0.0, rain = 0.0, trees = Color(1.12, 1.12, 1.08), lamps = 0.25,
		sound = {wind = 0.35, front = 0.55}},
	{top = Color(0.32, 0.38, 0.58), haze = Color(0.93, 0.68, 0.48), sun = Color(1, 0.72, 0.42), power = 1.15, way = Vector3(-13, -48, 0), fill = Color(0.6, 0.55, 0.64), fill_power = 0.62,
		near = 12.0, far = 88.0, clouds = 0.5, cloud = Color(1, 0.76, 0.56), shade = Color(0.52, 0.4, 0.5), stars = 0.0, rain = 0.0, trees = Color(1.1, 0.86, 0.7), lamps = 0.8,
		sound = {wind = 0.3, front = 0.6, night = 0.12}},
	{top = Color(0.02, 0.03, 0.075), haze = Color(0.07, 0.095, 0.15), sun = Color(0.55, 0.68, 1.0), power = 0.36, way = Vector3(-42, 35, 0), fill = Color(0.32, 0.4, 0.62), fill_power = 0.42,
		near = 10.0, far = 80.0, clouds = 0.42, cloud = Color(0.17, 0.2, 0.28), shade = Color(0.04, 0.05, 0.09), stars = 1.0, rain = 0.0, trees = Color(0.24, 0.29, 0.4), lamps = 2.2,
		sound = {wind = 0.22, front = 0.6, night = 0.7}},
	{top = Color(0.2, 0.24, 0.28), haze = Color(0.4, 0.45, 0.48), sun = Color(0.75, 0.82, 0.9), power = 0.4, way = Vector3(-60, 20, 0), fill = Color(0.52, 0.58, 0.64), fill_power = 0.62,
		near = 8.0, far = 66.0, clouds = 0.95, cloud = Color(0.44, 0.48, 0.52), shade = Color(0.17, 0.2, 0.23), stars = 0.0, rain = 1.0, trees = Color(0.62, 0.66, 0.68), lamps = 1.3,
		sound = {wind = 0.75, front = 0.4, rain = 0.8}},
]

const DOME := "shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled, shadows_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 top; uniform vec3 haze; uniform vec3 sun; uniform vec3 sun_way;
uniform vec3 cloud; uniform vec3 shade;
uniform float clouds; uniform float stars; uniform float flash;
uniform vec3 flash_way = vec3(0.0, 0.0, -1.0);
varying vec3 way;
void vertex() { way = VERTEX; }
void fragment() {
	vec3 d = normalize(way);
	float up = clamp(d.y, 0.0, 1.0);
	vec3 c = mix(haze, top, smoothstep(0.02, 0.55, up));
	float s = max(dot(d, sun_way), 0.0);
	c += sun * (pow(s, 6.0) * 0.16 + pow(s, 60.0) * 0.3) * (0.3 + 0.7 * smoothstep(-0.05, 0.25, d.y));
	c = mix(c, sun * 1.6, smoothstep(0.9988, 0.9993, s));
	vec2 at = d.xz / (up + 0.18);
	if (stars > 0.0) c += vec3(smoothstep(0.83, 0.92, texture(noise, at * 1.7).b)) * stars * up;
	float a = texture(noise, at * 0.11 + TIME * 0.0016).r * 0.65 + texture(noise, at * 0.33 - TIME * 0.0011).g * 0.35;
	float thick = smoothstep(1.0 - clouds * 0.72, 1.12 - clouds * 0.55, a + 0.12);
	float lit = smoothstep(0.75, 0.25, texture(noise, at * 0.12 + sun_way.xz * 0.03 + TIME * 0.0016).r);
	c = mix(c, mix(shade, cloud, lit) + sun * pow(s, 8.0) * 0.25, thick * smoothstep(0.03, 0.3, up) * 0.92);
	c += vec3(1.0, 0.92, 0.8) * flash * pow(max(dot(d, normalize(flash_way)), 0.0), 5.0) * (1.0 - up);
	ALBEDO = c;
}"

const RAIN := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
uniform vec3 color;
varying float k;
float hash(float n) { return fract(sin(n * 91.345) * 47453.5453); }
void vertex() {
	float id = float(INSTANCE_ID);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 box = vec3(14.0, 9.0, 14.0);
	vec3 p = vec3(hash(id), hash(id + 0.37), hash(id + 0.71)) * box;
	p.y -= TIME * (10.0 + 3.0 * hash(id + 0.13));
	p.x += TIME * 1.5;
	p = mod(p - eye, box) - box * 0.5 + eye;
	vec3 v = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	vec3 along = (VIEW_MATRIX * vec4(0.12, -1.0, 0.0, 0.0)).xyz;
	vec3 side = normalize(cross(along, v));
	v += side * VERTEX.x * 0.007 + along * VERTEX.y * 0.42;
	k = smoothstep(0.4, 1.2, -v.z) * smoothstep(7.5, 4.0, length(v));
	VERTEX = v;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() { ALBEDO = color; ALPHA = 0.3 * k; }"

var war: War
var which := 0
var _air := Environment.new()
var _sun := DirectionalLight3D.new()
var _dome := MeshInstance3D.new()
var _look := ShaderMaterial.new()
var _rain := MultiMeshInstance3D.new()
var _flash := 0.0
var _next_flash := 6.0
var _flare := OmniLight3D.new()         # the drifting light shells sent up at night
var _flare_out := 0.0
var _next_flare := 8.0

func _init(w: War) -> void:
	war = w
	_air.background_mode = Environment.BG_COLOR
	_air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_air.fog_enabled = true
	_air.fog_mode = Environment.FOG_MODE_DEPTH
	_air.fog_density = 1.0
	_air.fog_depth_curve = 1.0
	_air.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = _air
	add_child(world)
	add_child(_sun)
	var ball := SphereMesh.new()
	ball.radius = 150.0
	ball.height = 300.0
	ball.radial_segments = 32
	ball.rings = 16
	_look.shader = Shader.new()
	_look.shader.code = DOME
	_look.set_shader_parameter("noise", load("res://assets/Clouds.png"))
	_look.render_priority = -100    # after the land, so only the sky you can see is drawn, but before smoke and words
	_dome.mesh = ball
	_dome.material_override = _look
	_dome.top_level = true
	add_child(_dome)
	var drops := MultiMesh.new()
	drops.transform_format = MultiMesh.TRANSFORM_3D
	drops.mesh = QuadMesh.new()
	drops.instance_count = 420
	_rain.multimesh = drops
	_rain.custom_aabb = AABB(Vector3(-80, -30, -80), Vector3(160, 90, 160))
	var wet := ShaderMaterial.new()
	wet.shader = Shader.new()
	wet.shader.code = RAIN
	_rain.material_override = wet
	add_child(_rain)
	_flare.light_color = Color(1, 0.86, 0.7)
	_flare.omni_range = 60.0
	_flare.omni_attenuation = 0.7
	_flare.light_specular = 0.1
	_flare.visible = false
	add_child(_flare)

func choose(i: int) -> void:
	which = i
	var t: Dictionary = TIMES[i]
	_air.background_color = t.haze
	_air.fog_light_color = t.haze
	_air.fog_depth_begin = t.near
	_air.fog_depth_end = t.far
	_air.ambient_light_color = t.fill
	_air.ambient_light_energy = t.fill_power
	_sun.light_color = t.sun
	_sun.light_energy = t.power
	_sun.rotation_degrees = t.way
	for key: String in ["top", "haze", "sun", "cloud", "shade"]:
		var c: Color = t[key]
		_look.set_shader_parameter(key, Vector3(c.r, c.g, c.b))
	for key: String in ["clouds", "stars"]: _look.set_shader_parameter(key, t[key])
	_look.set_shader_parameter("sun_way", Basis.from_euler(t.way * PI / 180.0) * Vector3.BACK)
	_rain.visible = t.rain > 0.0
	var c: Color = t.haze.lightened(0.35)
	(_rain.material_override as ShaderMaterial).set_shader_parameter("color", Vector3(c.r, c.g, c.b))
	_flare.visible = false
	_flare_out = 0.0
	_next_flare = war.now + 6.0
	war.land.light(t.trees, t.lamps, t.rain)
	war.effects.tint(t.fill.lerp(t.sun, 0.4) * clampf(t.fill_power + t.power * 0.5, 0.25, 1.05))
	noise()

## The background sounds. The front is far away from the lobby.
func noise() -> void:
	var levels: Dictionary = TIMES[which].sound.duplicate()
	if war.in_lobby: levels.front *= 0.25
	war.sounds.background(levels)

func tick(dt: float) -> void:
	_dome.global_position = war.player.camera.global_position * Vector3(1, 0, 1) + Vector3.UP * (Lobby.AT.y if war.in_lobby else 0.0)
	_flash = move_toward(_flash, 0.0, dt * (_flash * 6.0 + 0.4))
	if war.now > _next_flash:       # guns on the horizon, or lightning
		var storm := which == 3
		_next_flash = war.now + (randf_range(6, 16) if storm else randf_range(1.5, 7))
		_flash = randf_range(0.7, 1.2) if storm else randf_range(0.15, 0.6) * (1.0 if which == 2 else 0.35)
		_look.set_shader_parameter("flash_way", Vector3(randf_range(-1, 1), 0.12, randf_range(-1, 1)).normalized())
		if storm:
			war.after(randf_range(0.6, 2.5), func() -> void: war.sounds.tell("thunder", 0.6, randf_range(0.8, 1.1)))
	_look.set_shader_parameter("flash", _flash)
	if which != 2:
		return
	if _flare_out <= 0.0 and war.now > _next_flare:
		_flare_out = 13.0
		_flare.position = Vector3(randf_range(-14, 14), 20, randf_range(-8, 8))
		_flare.visible = true
		war.effects.play("far_boom", _flare.position, 0.5, 2.0)
	if _flare_out > 0.0:
		_flare_out -= dt
		_flare.position += Vector3(0.5, -0.95, 0.2) * dt
		_flare.light_energy = 1.5 * minf(1.0, minf(_flare_out * 0.6, (13.0 - _flare_out) * 2.0)) * randf_range(0.88, 1.0)
		if randf() < dt * 26.0:
			war.effects.fire(Effects.GLOW, Color(1, 0.88, 0.7), _flare.position, Vector3.ZERO, 1.6, 0.8, 0.12)
			war.effects.sparks(_flare.position, Vector3.DOWN * 0.3, 1, 1.5, Color(1, 0.8, 0.5))
			war.effects.smoke(_flare.position, Vector3.UP * 0.4, 0.2, 0.9, 2.0, Color(0.7, 0.68, 0.65, 0.3))
		if _flare_out <= 0.0:
			_flare.visible = false
			_next_flare = war.now + randf_range(9, 18)
