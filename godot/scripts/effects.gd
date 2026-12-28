class_name Effects
extends Node3D
## Flashes, tracers, explosions and sounds. Shapes are reused to stay smooth on a headset.

const RATE := 22050
const FLASH := Color(1, 0.85, 0.3)
const FIRE := Color(1, 0.45, 0.1)
const SMOKE := Color(0.4, 0.4, 0.4)
const TRACER := Color(1, 0.95, 0.6)

var _live: Array[Dictionary] = []
var _spare := {ball = [], box = []}
var _shapes := {}
var _materials := {}
var _sounds := {}
var _voices: Array[AudioStreamPlayer3D] = []
var _voice := 0

func _init() -> void:
	var ball := SphereMesh.new()
	ball.radial_segments = 12
	ball.rings = 6
	_shapes = {ball = ball, box = BoxMesh.new()}
	for c: Color in [FLASH, FIRE, SMOKE, TRACER]:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		_materials[c] = m
	_sounds = {
		PISTOL = _noise(0.22, 26, 190, 0.6), AR = _noise(0.15, 34, 140, 0.5), RPG = _noise(0.7, 6, 70, 0.25),
		boom = _noise(1.3, 4, 45, 0.12), click = _noise(0.05, 90, 900, 0.4), hurt = _noise(0.18, 18, 110, 0.08),
		clack = _noise(0.09, 60, 420, 0.55), slide = _noise(0.12, 40, 620, 0.7), splat = _noise(0.3, 14, 60, 0.18), whistle = _whistle(),
	}
	for i in 16:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 6.0
		v.max_distance = 80.0
		add_child(v)
		_voices.append(v)

# The officer's whistle that sends a team over the top.
static func _whistle() -> AudioStreamWAV:
	var wav := _noise(1.1, 0.0, 1, 1.0)
	var bytes := PackedByteArray()
	bytes.resize(wav.data.size())
	var phase := 0.0
	for i in bytes.size() / 2:
		var t := float(i) / RATE
		phase += TAU * (2350.0 + 130.0 * sin(TAU * 32.0 * t)) / RATE
		bytes.encode_s16(i * 2, int(sin(phase) * minf(1.0, t * 20.0) * minf(1.0, (1.1 - t) * 8.0) * 15000))
	wav.data = bytes
	return wav

# A burst of noise mixed with a falling tone. "bright" near 1 is a crack, near 0 a rumble.
static func _noise(seconds: float, fade: float, pitch: float, bright: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(pitch)
	var count := int(seconds * RATE)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var smooth := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		smooth += (rng.randf_range(-1, 1) - smooth) * bright
		phase += TAU * pitch * exp(-t * 6.0) / RATE
		var s := (smooth * 1.2 + sin(phase) * 0.7) * exp(-t * fade) * (1.0 - float(i) / count)
		bytes.encode_s16(i * 2, int(clampf(s, -1, 1) * 32000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav

func play(sound: String, at: Vector3, volume := 0.7) -> void:
	var v := _voices[_voice]
	_voice = (_voice + 1) % _voices.size()
	v.position = at
	v.stream = _sounds[sound]
	v.volume_db = linear_to_db(volume)
	v.pitch_scale = randf_range(0.94, 1.06)
	v.play()

func _take(shape: String, color: Color, at: Transform3D, from: Vector3, to: Vector3, life: float) -> void:
	var node: MeshInstance3D = _spare[shape].pop_back()
	if node == null:
		node = MeshInstance3D.new()
		node.mesh = _shapes[shape]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	node.material_override = _materials[color]
	node.transform = at.scaled_local(from)
	node.visible = true
	_live.append({node = node, shape = shape, at = at, from = from, to = to, age = 0.0, life = life})

func ball(color: Color, at: Vector3, from: float, to: float, life: float) -> void:
	_take("ball", color, Transform3D(Basis.IDENTITY, at), Vector3.ONE * from, Vector3.ONE * to, life)

func shot(kind: String, at: Vector3) -> void:
	play(kind, at)
	ball(FLASH, at, 0.12, 0.02, 0.06)

func tracer(from: Vector3, to: Vector3) -> void:
	var path := to - from
	if path.length() < 0.1:
		return
	var up := Vector3.UP if absf(path.normalized().y) < 0.98 else Vector3.BACK
	_take("box", TRACER, Transform3D(Basis.looking_at(path, up), (from + to) / 2.0),
		Vector3(0.015, 0.015, path.length()), Vector3(0.001, 0.001, path.length()), 0.07)

func explosion(at: Vector3, radius: float) -> void:
	play("boom", at, 1.0)
	ball(FLASH, at, radius * 0.7, 0.01, 0.12)
	for i in 14:
		var o := Vector3(randf_range(-1, 1), randf(), randf_range(-1, 1)).normalized() * radius * 0.35
		ball(FIRE if i % 2 == 0 else SMOKE, at + o, radius * randf_range(0.25, 0.45), 0.01, randf_range(0.3, 0.7))

func tick(dt: float) -> void:
	for i in range(_live.size() - 1, -1, -1):
		var e := _live[i]
		e.age += dt
		if e.age < e.life:
			e.node.transform = e.at.scaled_local(e.from.lerp(e.to, e.age / e.life))
		else:
			e.node.visible = false
			_spare[e.shape].append(e.node)
			_live.remove_at(i)
