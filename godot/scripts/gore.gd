class_name Gore
extends Node3D
## Blood, wounds, torn-off pieces and limp bodies.
## Drops, stains and each kind of small piece share one draw, however many there are.
## The pictures and pieces come from tools/build_pictures.py and tools/build_gore.gd.

const DROPS := 200
const STAINS := 480
const GIBS := 24                # heads, arms and hats
const BODIES := 7
const LASTS := 30.0             # seconds a body stays
const FRESH := Color(0.62, 0.012, 0.016)
const DARK := Color(0.34, 0.004, 0.008)
const BRASS := Color(0.85, 0.62, 0.22)
# How many of each small piece there can be, and how big they are.
const BITS := {Lump1 = [34, 0.05, 0.12], Lump2 = [34, 0.04, 0.1], Bone = [14, 0.13, 0.2], Ribs = [6, 0.36, 0.42], Gut = [10, 0.3, 0.46], Shard = [16, 0.09, 0.15], Brain = [6, 0.12, 0.15]}
const FAR_AWAY := Transform3D(Basis(Vector3(0.0001, 0, 0), Vector3(0, 0.0001, 0), Vector3(0, 0, 0.0001)), Vector3(0, -50, 0))

# Rows of the blood picture.
const SPLATS := [0, 1, 2, 3, 14, 15]
const THROWN := [4, 5]
const POOLS := [6, 7]
const RUNS := [8, 9]
const SMEAR := 10
const PRINT := 11
const SPECKS := [12, 13]

const STAIN := "shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D sheet : repeat_disable, filter_linear_mipmap;
uniform float now;
varying flat vec3 when;     // age, how long it spreads for, strength
varying vec3 side;
varying vec3 along;
void vertex() {
	when = vec3(now - INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z, COLOR.a);
	float cell = floor(INSTANCE_CUSTOM.x + 0.5);
	UV = (vec2(mod(cell, 4.0), floor(cell / 4.0)) + mix(vec2(0.004), vec2(0.996), UV)) / 4.0;
	side = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	along = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	// Pulled a little toward the eye, so bumpy ground doesn't poke through it.
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(v * (1.0 - min(0.05 / max(length(v), 0.2), 0.12)), 1.0);
}
void fragment() {
	vec4 s = texture(sheet, UV);
	float spread = when.y > 0.0 ? clamp(when.x / when.y, 0.0, 1.0) : 1.0;
	float cut = mix(0.98, 0.5, sqrt(spread));
	float soft = max(fwidth(s.a), 0.02);
	float a = smoothstep(cut - soft, cut + soft, s.a);
	if (a < 0.02) discard;
	float thick = clamp((s.a - cut) / 0.4, 0.0, 1.0) * s.b + s.b * 0.3;
	float dry = smoothstep(12.0, 55.0, when.x);
	vec3 c = mix(vec3(0.42, 0.007, 0.009), vec3(0.17, 0.002, 0.004), clamp(thick, 0.0, 1.0));
	ALBEDO = mix(c, vec3(0.085, 0.014, 0.009), dry * 0.85);
	NORMAL = normalize(NORMAL + (side * (s.r - 0.5) + along * (s.g - 0.5)) * 1.7 * (1.0 - dry * 0.6));
	ROUGHNESS = mix(0.09, 0.75, dry);
	SPECULAR = mix(0.75, 0.25, dry);
	ALPHA = a * when.z * mix(0.96, 0.85, dry);
}"

class Drop:
	var at: Vector3
	var seen: Vector3           # how far along it has been checked for hits
	var v: Vector3
	var size: float
	var dies: float
	var wet: bool

class Bit:                      # a small piece
	var kind: String
	var number: int
	var at: Vector3
	var turn: Quaternion
	var size: float
	var v: Vector3
	var spin: Vector3
	var stuck := 0.0            # sliding down a wall until then
	var trail := 0.0

class Body:
	var node: Node3D
	var rig: Rig
	var doll: Ragdoll
	var dies := 0.0
	var pool := false
	var spurts := []            # [where, stops at, next at]

var war: War
var on := true
var _now := 0.0
var _drops := MultiMesh.new()
var _stains := MultiMesh.new()
var _wet := ShaderMaterial.new()
var _drop := 0
var _stain := 0
var _flying := {}               # drop number: Drop
var _puddles := []              # where each stain is, how wide the wet part is, and which picture
var _gibs: Array[Dictionary] = []
var _bits := {}                 # kind: its MultiMesh
var _next := {}
var _moving: Array[Bit] = []
var _bodies: Array[Body] = []
var _quiet := 0.0               # no more squelching until then

func _init(w: War) -> void:
	war = w
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 6
	ball.rings = 3
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.2
	_many(_drops, ball, DROPS, paint)
	_wet.shader = Shader.new()
	_wet.shader.code = STAIN
	_wet.set_shader_parameter("sheet", load("res://assets/Blood.png"))
	_wet.render_priority = -3
	var quad := QuadMesh.new()
	quad.orientation = PlaneMesh.FACE_Y
	_stains.use_custom_data = true
	_many(_stains, quad, STAINS, _wet)
	for i in STAINS: _puddles.append([Vector3(0, -50, 0), 0.0, -1])
	var parts: Dictionary = (load("res://assets/Gore.res") as Resource).get_meta("parts")
	for kind: String in BITS:
		_bits[kind] = MultiMesh.new()
		_many(_bits[kind], parts[kind], BITS[kind][0], null)

func _many(m: MultiMesh, mesh: Mesh, count: int, paint: Material) -> void:
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = paint != null
	m.mesh = mesh
	m.instance_count = count
	for i in count: m.set_instance_transform(i, FAR_AWAY)
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.custom_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 60, 120))
	node.material_override = paint
	add_child(node)
	m.set_meta("node", node)

# --- Stains

## Leaves blood on a surface. It spreads for "grow" seconds. "way" is which way the picture's bottom edge points.
func stain(at: Vector3, n: Vector3, size: float, cell: int, grow := 0.05, way := Vector3.ZERO, strength := 1.0, mirror := false) -> void:
	if not on: return
	_stain = (_stain + 1) % STAINS
	var z := way.slide(n)
	if z.length() < 0.05: z = n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).rotated(n, randf() * TAU)
	z = z.normalized()
	var x := n.cross(z) * (-1.0 if mirror else 1.0)
	# Each lies a hair above the last, so overlapping ones don't flicker.
	_stains.set_instance_transform(_stain, Transform3D(Basis(x * size, n, z * size), at + n * (0.006 + 0.00003 * _stain)))
	_stains.set_instance_color(_stain, Color(1, 1, 1, strength))
	_stains.set_instance_custom_data(_stain, Color(cell, _now, grow, 0))
	_puddles[_stain] = [at, size if cell != PRINT and not cell in SPECKS else 0.0, cell]

## Blood hitting a surface: thrown along the ground, a splat, or a splat that runs down a wall.
func splat(at: Vector3, n: Vector3, size: float, way := Vector3.ZERO) -> void:
	if absf(n.y) < 0.5:
		if size > 0.2 and randf() < 0.75: stain(at + Vector3.DOWN * size * 0.15, n, size * 1.35, RUNS.pick_random(), randf_range(2.5, 6.0), Vector3.DOWN)
		else: stain(at, n, size, SPLATS.pick_random())
	elif way.slide(n).length() > 0.75 and size > 0.25:
		stain(at + way.slide(n) * size * 0.4, n, size * 1.5, THROWN.pick_random(), 0.05, way)
	else:
		stain(at, n, size, SPLATS.pick_random() if size > 0.12 or randf() < 0.5 else SPECKS.pick_random())

## Blood thrown from somewhere onto whatever is behind.
func throw_behind(at: Vector3, way: Vector3, size: float, times := 1, reach := 3.2) -> void:
	for i in times:
		var aim := (way + Vector3.DOWN * 0.18 + (Vector3(randf_range(-1, 1), randf_range(-1, 0.6), randf_range(-1, 1)) * 0.35 if i > 0 else Vector3.ZERO)).normalized()
		var hit := war.ray(at, at + aim * reach)
		if hit: splat(hit.position, hit.normal, size * (1.0 if i == 0 else randf_range(0.3, 0.7)), way)

# --- Drops

func fling(at: Vector3, v: Vector3, size: float, color := FRESH, wet := true) -> void:
	_drop = (_drop + 1) % DROPS
	_drops.set_instance_color(_drop, color)
	var d := Drop.new()
	d.at = at
	d.seen = at
	d.v = v
	d.size = size
	d.dies = war.now + 1.8
	d.wet = wet
	_flying[_drop] = d

## A few drops that land and stain, and many more that are only for show.
func spray(at: Vector3, way: Vector3, count: int, speed: float, spread := 0.5) -> void:
	if not on: return
	var real := 3 if at.distance_squared_to(war.player.head_at()) < 400.0 else 8       # far off, nobody can tell
	for i in count:
		var aside := Vector3(randf_range(-1, 1), randf_range(-0.5, 1), randf_range(-1, 1)) * spread
		var v := (way + aside) * speed * randf_range(0.3, 1.15)
		if i % real == 0: fling(at, v, randf_range(0.012, 0.034), FRESH.lerp(DARK, randf()))
		else: war.effects.gush(Effects.DROP, Color(0.5, 0.012, 0.014, 0.95).lerp(Color(0.25, 0.0, 0.005, 0.95), randf()), at, v, randf_range(0.01, 0.026), 0.008, randf_range(0.5, 0.9), 0.4, 9.81, 0.02 + v.length() * 0.016)

func burst(at: Vector3, way: Vector3, size: float) -> void:
	if not on: return
	var red := Color(0.55, 0.012, 0.015, 0.95)
	war.effects.gush(randi() % 2, red, at, way * 1.8, size * 0.25, size, 0.22, 3.0, 3.0)
	war.effects.gush(Effects.DROPS, red.darkened(0.2), at, way * 2.6, size * 0.4, size * 1.7, 0.4, 2.0, 5.0)
	war.effects.gush(randi() % 2, red.darkened(0.35), at + way * size * 0.2, way * 3.2, size * 0.2, size * 0.8, 0.3, 3.0, 4.0)
	war.effects.smoke(at, way * 1.4, size * 0.3, size * 1.3, 0.55, Color(0.42, 0.02, 0.02, 0.4), 3.0, 0.8)

# --- Hits

## Someone has been hurt but not necessarily killed.
func wound(victim: Soldier, at: Vector3, way: Vector3, damage: float, head: bool, blast: bool) -> void:
	if not on: return
	var hard := clampf(damage / 40.0, 0.4, 2.2)
	var rig := victim.model()
	if rig != null:
		if blast: rig.splash(0.35)
		else: rig.wound(at, way, randf_range(0.05, 0.065) + 0.02 * hard, head)
	burst(at + way * 0.12, way, 0.22 + 0.13 * hard)
	burst(at - way * 0.1, -way, 0.12 + 0.05 * hard)
	spray(at, way, int(14 * hard), 3.6)
	spray(at, -way + Vector3.UP * 0.3, int(5 * hard), 1.7)
	throw_behind(at, way, 0.32 + 0.24 * hard, 1 + int(hard * 1.5))
	if damage > 45.0 or randf() < 0.25: bits(at, way, 1 + int(hard), 2.6, ["Lump1", "Lump2"])

## A bullet going past. Hits any body that's in the way.
func shot(origin: Vector3, way: Vector3, reach: float, damage: float) -> void:
	for b in _bodies:
		for i: int in [Ragdoll.CHEST, Ragdoll.HIP, Ragdoll.HEAD]:
			var head := i == Ragdoll.HEAD
			if head and b.rig._torn.has("Head"): continue
			var far := War.ray_ball(origin, way, b.doll.at[i], 0.13 if head else 0.17)
			if far < 0.0 or far > reach: continue
			var at := origin + way * (far + 0.06)
			b.doll.push(at, way * clampf(damage * 0.045, 0.8, 4.0) + Vector3.UP * 0.5)
			if not on: return
			b.rig.wound(at, way, randf_range(0.05, 0.075), head)
			burst(at, -way, 0.22)
			spray(at, -way + Vector3.UP * 0.5, 8, 2.0)
			throw_behind(at, way, 0.35)
			war.effects.play("flesh", at, 0.6)
			if head and damage * randf() > 30.0: _tear(b, "Head", way, false)
			return

## An explosion throws bodies about, and can take more off them.
func blast(at: Vector3, radius: float) -> void:
	for b in _bodies:
		var away := b.doll.middle() - at
		var near := 1.0 - away.length() / (radius * 1.2)
		if near <= 0.0: continue
		b.doll.push(b.doll.middle(), (away.normalized() + Vector3.UP * 0.8) * 7.0 * near, 1.0)
		if on and near > 0.45:
			for part: String in ["L", "R", "Head"]:
				if randf() < 0.4 and not b.rig._torn.has(part): _tear(b, part, away.normalized(), true)
	for g in _gibs:
		var away: Vector3 = g.node.global_position - at
		if away.length() < radius:
			g.v = (away.normalized() + Vector3.UP) * 5.0 * (1.0 - away.length() / radius)
			g.rest = false

# --- Pieces

func gib(node: Node3D, at: Transform3D, v: Vector3, big := false, wet := true) -> void:
	add_child(node)
	node.global_transform = at
	var spin := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 9.0
	_gibs.append({node = node, v = v, spin = spin, dies = war.now + (LASTS if big else 12.0), rest = false, bled = 0.0, big = big, wet = wet})
	if _gibs.size() > GIBS:
		_gibs.pop_front().node.queue_free()

func bits(at: Vector3, way: Vector3, count: int, speed: float, kinds := ["Lump1", "Lump2", "Lump1", "Lump2", "Bone"]) -> void:
	if not on: return
	for i in count:
		var b := Bit.new()
		b.kind = kinds.pick_random()
		var most: Array = BITS[b.kind]
		b.number = _next.get(b.kind, 0)
		_next[b.kind] = (b.number + 1) % most[0]
		for k in range(_moving.size() - 1, -1, -1):
			if _moving[k].number == b.number and _moving[k].kind == b.kind: _moving.remove_at(k)
		b.at = at
		b.size = randf_range(most[1], most[2])
		b.turn = Quaternion.from_euler(Vector3(randf(), randf(), randf()) * TAU)
		b.v = (way * 0.7 + Vector3(randf_range(-1, 1), randf_range(0, 1.3), randf_range(-1, 1))) * speed * randf_range(0.4, 1.0)
		b.spin = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 12.0
		_moving.append(b)
		_show(b)

func _show(b: Bit) -> void:
	_bits[b.kind].set_instance_transform(b.number, Transform3D(Basis(b.turn).scaled(Vector3.ONE * b.size), b.at))

## Someone has died. "node" is their model, which now belongs to us.
func kill(who: Soldier, node: Node3D, rig: Rig, way: Vector3, head: bool, blast_: bool, speed := Vector3.ZERO) -> void:
	var neck := rig.global_position
	var chest := rig.to_global(Ragdoll.REST[Ragdoll.CHEST])
	var hard := who.hit_hard
	var hat := rig.lose_hat()
	if hat: gib(hat.node, hat.at, way * 2.0 + Vector3(randf_range(-1, 1), randf_range(2.5, 4), randf_range(-1, 1)) * (1.6 if blast_ else 1.0), false, false)
	var where := rig.global_transform
	node.get_parent().remove_child(node)
	add_child(node)
	node.global_transform = Transform3D(Basis.IDENTITY, neck)
	rig.global_transform = where
	var b := Body.new()
	b.node = node
	b.rig = rig
	b.dies = war.now + LASTS
	for side: String in ["L", "R"]: rig.curl(side, 0.35, 0.45, 0.25)
	b.doll = Ragdoll.new(war, rig, speed)
	# A shot throws back whatever it hit; a blast throws everything.
	if blast_: b.doll.push(chest, way * clampf(hard * 0.055, 2.5, 6.5) + Vector3.UP * randf_range(2.0, 4.0), 1.2)
	elif head: b.doll.push(b.doll.at[Ragdoll.HEAD], way * clampf(hard * 0.05, 2.5, 5.5) + Vector3.UP * 0.8, 0.35)
	else: b.doll.push(who.hit_at, way * clampf(hard * 0.06, 1.8, 5.5) + Vector3.UP * 0.4, 0.45)
	_bodies.append(b)
	if _bodies.size() > BODIES:
		_bodies.pop_front().node.queue_free()
	if not on: return

	war.effects.play("splat", neck, 1.0 if blast_ or head else 0.7)
	_splash_near(chest, 2.0 if blast_ else 1.5)
	if blast_:
		burst(chest, Vector3.UP, 1.3)
		burst(chest, way, 1.0)
		spray(chest, Vector3.UP, 45, 6.0, 0.9)
		throw_behind(chest, Vector3.DOWN, 1.3, 1)
		throw_behind(chest, way, 0.8, 7, 4.5)
		bits(chest, way, 9, 6.0)
		bits(chest, way, 1, 3.0, ["Gut"])
		if hard > 85.0:         # right on top of it
			_scatter(b, way)
			return
		for part: String in ["Head", "L", "R", "LF", "RF"]:
			if randf() < 0.55 and not (part.length() == 2 and rig._torn.has(part.left(1))): _tear(b, part, way, true)
		if rig._torn.is_empty(): _tear(b, ["L", "R"].pick_random(), way, true)
	elif head:
		burst(neck + Vector3.UP * 0.05, way, 0.75)
		spray(neck, way * 0.6 + Vector3.UP, 26, 4.0)
		throw_behind(neck, way, 0.75, 3)
		_tear(b, "Head", way, false, who.hit_how != "SHOVEL" and randf() < 0.6)
	else:
		# Heavy guns take off whichever arm was closer, whole or from the elbow down.
		if randf() < clampf((hard - 28.0) / 90.0, 0.08, 0.75):
			var side := "L" if rig.to_local(who.hit_at).x < 0.0 else "R"
			_tear(b, side if randf() < 0.45 else side + "F", way, false)
		if hard > 70.0: bits(who.hit_at, way, 4, 4.0, ["Lump1", "Lump2", "Bone", "Gut"])

func _tear(b: Body, part: String, way: Vector3, blast_: bool, smash := false) -> void:
	var piece := b.rig.tear_off(part)
	var at: Vector3 = piece.at.origin
	war.effects.play("crack", at, 0.9)
	if smash:                   # the head comes apart
		bits(at + Vector3.UP * 0.08, way, 5, 4.0, ["Shard"])
		bits(at + Vector3.UP * 0.08, way, 2, 2.5, ["Brain"])
		bits(at + Vector3.UP * 0.08, way, 5, 3.6, ["Lump1", "Lump2"])
		piece.node.free()
	else:
		var aside := Vector3(randf_range(-1, 1), randf_range(0.6, 1.4), randf_range(-1, 1)) * (3.0 if blast_ else 1.4)
		gib(piece.node, piece.at, way * (4.0 if blast_ else 2.2) + aside, true)
		bits(at, way, 2, 2.5, ["Lump1", "Lump2"])
	b.spurts.append([part, war.now + randf_range(2.2, 3.6), 0.0])

## Nothing left but pieces.
func _scatter(b: Body, way: Vector3) -> void:
	var at := b.doll.middle()
	for part: String in ["Head", "L", "R"]: _tear(b, part, way, true, part == "Head" and randf() < 0.4)
	bits(at, way, 2, 3.0, ["Ribs"])
	bits(at, way, 3, 4.0, ["Gut"])
	bits(at, way, 5, 5.5, ["Bone"])
	bits(at, way, 14, 6.0, ["Lump1", "Lump2"])
	var hit := war.ray(at, at + Vector3.DOWN * 2.5)
	if hit: stain(hit.position, hit.normal, 2.0, POOLS.pick_random(), 3.0)
	_bodies.erase(b)
	b.node.queue_free()

## Anyone standing close gets some on them.
func _splash_near(at: Vector3, reach: float) -> void:
	for s in war.soldiers:
		if not s.alive(): continue
		var d := s.chest().distance_to(at)
		if d < reach and s.model() != null: s.model().splash(0.45 * (1.0 - d / reach))
		if s == war.player:
			for h in war.player.hands:
				if h.ball.distance_to(at) < reach * 0.7: h.blood = 1.0

## A hand has come down on something. If it lands in blood it picks some up, and leaves prints for a while after.
## Takes how bloody the hand is and returns how bloody it is now.
func press(at: Vector3, n: Vector3, fingers: Vector3, left: bool, blood: float) -> float:
	if not on: return 0.0
	for p: Array in _puddles:
		if p[1] > 0.0 and at.distance_squared_to(p[0]) < p[1] * p[1] * 0.1:
			if war.now > _quiet:
				_quiet = war.now + 0.12
				war.effects.play("squish", at, 0.5)
			return 1.0
	if blood > 0.12: stain(at, n, 0.27, PRINT, 0.0, -fingers, blood, left)
	return maxf(0.0, blood - 0.13)

func clear() -> void:
	for g in _gibs: g.node.queue_free()
	for b in _bodies: b.node.queue_free()
	_gibs.clear()
	_bodies.clear()
	_flying.clear()
	_moving.clear()
	for i in STAINS: _puddles[i] = [Vector3(0, -50, 0), 0.0, -1]
	for m: MultiMesh in [_drops, _stains] + _bits.values():
		for i in m.instance_count: m.set_instance_transform(i, FAR_AWAY)
	for s in war.soldiers:
		if s.model() != null: s.model().clean()
		if s == war.player:
			for h in war.player.hands: h.blood = 0.0

# --- Every frame

func tick(dt: float) -> void:
	_now += dt
	_wet.set_shader_parameter("now", _now)
	for i: int in _flying.keys():
		var d: Drop = _flying[i]
		d.v.y -= 9.81 * dt
		var to := d.at + d.v * dt
		# Checking the last few frames' way in one go is plenty for a drop.
		var hit := {}
		if (i + war.frame) % 3 == 0:
			hit = war.ray(d.seen, to)
			d.seen = to
		if hit or war.now > d.dies:
			if hit and d.wet: splat(hit.position, hit.normal, d.size * randf_range(5.0, 11.0), d.v.normalized())
			_flying.erase(i)
			_drops.set_instance_transform(i, FAR_AWAY)
			continue
		d.at = to
		var fast := d.v.length()
		var long := Basis.looking_at(d.v, Vector3.UP if absf(d.v.y) < 0.98 * fast else Vector3.BACK) if fast > 0.1 else Basis.IDENTITY
		_drops.set_instance_transform(i, Transform3D(long, to).scaled_local(Vector3(1, 1, 1.0 + fast * 0.45 if d.wet else 2.0) * d.size))
	for i in range(_moving.size() - 1, -1, -1):
		if _fly(_moving[i], dt): _moving.remove_at(i)
	for i in range(_gibs.size() - 1, -1, -1):
		var g := _gibs[i]
		if war.now > g.dies:
			g.node.queue_free()
			_gibs.remove_at(i)
		elif not g.rest:
			_tumble(g, dt)
	for i in range(_bodies.size() - 1, -1, -1):
		var b := _bodies[i]
		if war.now > b.dies:
			b.node.queue_free()
			_bodies.remove_at(i)
		else:
			_rot(b, dt)
	if on: _bleed(dt)

## The badly hurt leave a trail, and wounds run.
func _bleed(dt: float) -> void:
	var turn := war.frame % 24
	for i in war.soldiers.size():
		var s := war.soldiers[i]
		if not s.alive() or s.model() == null: continue
		if (war.frame + i) % 4 == 0 and s.model().hurt(): s.model().bleed(dt * 4.0)
		if turn == i % 24 and s.health < 55.0 and s.global_position.distance_to(war.player.head_at()) < 30.0:
			fling(s.chest(), Vector3(randf_range(-0.5, 0.5), 0.2, randf_range(-0.5, 0.5)), randf_range(0.014, 0.026))

func _fly(b: Bit, dt: float) -> bool:
	if b.stuck > 0.0:           # slides down the wall, then lets go
		b.stuck -= dt
		b.at.y -= dt * 0.12
		_show(b)
		return false
	b.v.y -= 9.81 * dt
	var to := b.at + b.v * dt
	var hit := war.ray(b.at, to + b.v * dt + b.v.normalized() * b.size * 0.25) if (b.number + war.frame) % 2 == 0 else {}
	if hit:
		var n: Vector3 = hit.normal
		b.at = hit.position + n * b.size * (0.12 if b.kind in ["Ribs", "Gut", "Shard"] else 0.26)
		if b.v.length() > 1.2:
			splat(hit.position, n, b.size * randf_range(2.2, 3.6) if b.size < 0.2 else 0.5, b.v.normalized())
			if war.now > _quiet and b.at.distance_to(war.player.head_at()) < 14.0:
				_quiet = war.now + 0.07
				war.effects.play("squish", b.at, 0.55)
			if absf(n.y) < 0.4 and b.stuck == 0.0 and b.kind.begins_with("Lump") and randf() < 0.6:
				b.stuck = randf_range(0.8, 2.2)
				b.v = n * 0.5
				stain(b.at + Vector3.DOWN * b.stuck * 0.06, n, b.stuck * 0.2 + 0.1, SMEAR, b.stuck, Vector3.DOWN)
				return false
		b.v = b.v.bounce(n) * 0.28
		b.spin *= 0.4
		_show(b)
		return b.v.length() < 0.6 and n.y > 0.4
	b.at = to
	b.turn = (Quaternion(b.spin.normalized(), b.spin.length() * dt) * b.turn).normalized()
	_show(b)
	return b.at.y < -40.0

func _tumble(g: Dictionary, dt: float) -> void:
	g.v.y -= 9.81 * dt
	var step: Vector3 = g.v * dt
	var at: Vector3 = g.node.global_position
	var fat := 0.09 if g.big else 0.05
	var hit := war.ray(at, at + step + step.normalized() * fat)
	if hit:
		if g.wet and g.v.length() > 1.0:
			splat(hit.position, hit.normal, randf_range(0.4, 0.7), g.v.normalized())
			war.effects.play("squish", at, 0.7)
		g.node.global_position = hit.position + hit.normal * fat
		g.v = g.v.bounce(hit.normal) * 0.32
		g.spin *= 0.45
		g.rest = g.v.length() < 0.7 and hit.normal.y > 0.5
		if g.rest and g.big:
			_lay_flat(g.node, hit.normal)
			stain(hit.position, hit.normal, randf_range(0.5, 0.75), POOLS.pick_random(), 6.0)
		return
	g.node.global_position = at + step
	g.node.global_rotate(g.spin.normalized(), g.spin.length() * dt)
	if g.big and war.now > g.bled:
		g.bled = war.now + 0.05
		fling(at, g.v * 0.4, 0.02)

## Arms don't come to rest standing on end.
func _lay_flat(node: MeshInstance3D, n: Vector3) -> void:
	var box := node.mesh.get_aabb()
	var axis := box.get_longest_axis_index()
	var long := node.global_basis[axis].normalized()
	var flat := long.slide(n)
	if flat.length() > 0.05:
		node.global_basis = Basis(Quaternion(long, flat.normalized())) * node.global_basis
	var middle := node.global_transform * box.get_center() - node.global_position
	var thin := minf(box.size.x, minf(box.size.y, box.size.z))
	node.global_position += n * (thin * 0.42 - 0.09 - middle.dot(n))

func _rot(b: Body, dt: float) -> void:
	b.doll.tick(dt)
	if (war.frame + b.node.get_index()) % 3 == 0: b.rig.bleed(dt * 3.0)
	var chest := b.doll.at[Ragdoll.CHEST]
	if war.now > b.dies - 2.0:      # sinks into the mud at the end
		b.doll.asleep = true
		b.rig.global_position.y -= dt * 0.16
	if not on: return
	if not b.pool and b.doll.age > 0.7:
		b.pool = true
		for i: int in [0, 1]:
			var from := b.doll.middle() if i == 0 else chest + (chest - b.doll.middle()).normalized() * 0.2
			var hit := war.ray(from + Vector3.UP * 0.2, from + Vector3.DOWN * 1.5)
			if hit: stain(hit.position, hit.normal, randf_range(1.2, 1.6) if i == 0 else randf_range(0.6, 1.0), POOLS.pick_random(), randf_range(7.0, 12.0))
	# An open neck or shoulder keeps pumping for a moment, in time with a heart.
	for s: Array in b.spurts:
		if war.now > s[1] or war.now < s[2]: continue
		s[2] = war.now + 0.05
		var left := clampf((s[1] - war.now) / 3.0, 0.0, 1.0)
		var beat := pow(0.5 + 0.5 * sin(b.doll.age * 15.0), 3.0) * left
		var from := _open(b, s[0])
		spray(from.origin, from.basis.y, 3 if beat > 0.3 else 1, 0.6 + 3.6 * beat, 0.16)

## Where something was torn off, with y pointing out of it.
func _open(b: Body, part: String) -> Transform3D:
	var r := b.rig
	if part == "Head": return r.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, -0.06, 0.085))
	var a: Rig.Arm = r.arms[part.left(1)]
	if part.length() == 2 and a.gone == 1 and a.stump != null: return r.global_transform * a.stump.transform
	return r.global_transform * Transform3D(Rig._along(a.out, Vector3.BACK), a.shoulder)
