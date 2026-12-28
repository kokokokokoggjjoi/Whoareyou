class_name Sounds
extends Node3D
## Plays sounds in the world, plus the battlefield's background noise.
## The files are made by tools/build_sounds.py. Ones ending _0, _1... are variations of one sound.

# How far each carries. Anything not listed is a small sound near your hands.
const LOUD := {pistol = 9.0, smg = 9.0, ar = 11.0, mg = 13.0, shotgun = 13.0, sniper = 16.0, rpg = 14.0, boom = 22.0, incoming = 16.0,
	whistle = 10.0, charge = 9.0, scream = 8.0, hoot = 7.0, hurt = 6.0, laugh = 6.0, ricochet = 5.0, metal = 5.0, crack = 6.0, splat = 5.0}
const LOOPS := ["wind", "front", "rain", "night"]
const VOICES := 30

var ears: Node3D
var _sets := {}
var _voices: Array[AudioStreamPlayer3D] = []
var _started := PackedFloat64Array()
var _next := 0
var _flat: Array[AudioStreamPlayer] = []
var _loops := {}
var _muffle := AudioEffectLowPassFilter.new()
var _muffled := 0.0
var _heart_at := 0.0

func _init() -> void:
	if AudioServer.get_bus_index("World") < 0:
		for bus in ["World", "Close"]:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
		var limit := AudioEffectHardLimiter.new()
		limit.ceiling_db = -0.5
		AudioServer.add_bus_effect(0, limit)
	var world := AudioServer.get_bus_index("World")
	while AudioServer.get_bus_effect_count(world) > 0:
		AudioServer.remove_bus_effect(world, 0)
	AudioServer.add_bus_effect(world, _muffle)
	_muffle.cutoff_hz = 20000
	for file in ResourceLoader.list_directory("res://assets/sounds"):
		if not file.ends_with(".wav"):
			continue
		var name_ := file.get_basename()
		var stream: AudioStreamWAV = load("res://assets/sounds/" + file)
		var cut := name_.rfind("_")
		var key := name_.left(cut) if cut > 0 and name_.substr(cut + 1).is_valid_int() else name_
		if not _sets.has(key): _sets[key] = []
		_sets[key].append(stream)
	for i in VOICES:
		var v := AudioStreamPlayer3D.new()
		v.max_distance = 140.0
		v.attenuation_filter_cutoff_hz = 3500.0
		v.attenuation_filter_db = -18.0
		v.bus = "World"
		add_child(v)
		_voices.append(v)
		_started.append(-100.0)
	for i in 5:
		var f := AudioStreamPlayer.new()
		f.bus = "Close"
		add_child(f)
		_flat.append(f)
	for l: String in LOOPS:
		var p := AudioStreamPlayer.new()
		var s: AudioStreamWAV = _sets[l][0]
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate) - 1
		p.stream = s
		p.bus = "World"
		p.volume_db = -80.0
		add_child(p)
		_loops[l] = p

func has(sound: String) -> bool: return _sets.has(sound)

func play(sound: String, at: Vector3, volume := 0.7, pitch := 1.0) -> void:
	var size: float = LOUD.get(sound, 3.0)
	var far := ears.global_position.distance_to(at) if ears != null else 0.0
	if far > size * 14.0:
		return      # nobody would hear it
	# Use a voice that has finished, or else take over the one that started longest ago.
	var pick := -1
	for i in VOICES:
		var k := (_next + i) % VOICES
		if not _voices[k].playing:
			pick = k
			break
	if pick < 0:
		pick = 0
		for k in VOICES:
			if _started[k] < _started[pick]: pick = k
	_next = (pick + 1) % VOICES
	_started[pick] = Time.get_ticks_msec() / 1000.0
	var v := _voices[pick]
	v.position = at
	v.stream = _sets[sound].pick_random()
	v.unit_size = size
	v.volume_db = linear_to_db(volume)
	v.pitch_scale = pitch * randf_range(0.95, 1.05)
	v.play()

## A sound that isn't anywhere, such as the menu or a bugle call.
func tell(sound: String, volume := 0.6, pitch := 1.0) -> void:
	var f: AudioStreamPlayer = _flat.pop_front()
	_flat.append(f)
	f.stream = _sets[sound][0]
	f.volume_db = linear_to_db(volume)
	f.pitch_scale = pitch
	f.play()

func set_volume(volume: float) -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))

func background(levels: Dictionary) -> void:
	for l: String in LOOPS:
		var p: AudioStreamPlayer = _loops[l]
		var volume: float = levels.get(l, 0.0)
		p.volume_db = linear_to_db(maxf(volume, 0.0001))
		if volume > 0.0 and not p.playing: p.play(randf() * 5.0)
		elif volume <= 0.0: p.stop()

## A blast went off beside you: everything goes dull and your ears ring.
func stun(strength: float) -> void:
	if strength > 0.25 and strength > _muffled:
		_muffled = strength
		tell("ring", 0.3 * strength)

func tick(dt: float, health: float, now: float) -> void:
	_muffled = move_toward(_muffled, 0.0, dt * 0.4)
	_muffle.cutoff_hz = lerpf(20000.0, 500.0, sqrt(clampf(_muffled, 0, 1)))
	if health > 0.0 and health < 35.0 and now > _heart_at:
		_heart_at = now + 0.85
		tell("heart", 0.8)
