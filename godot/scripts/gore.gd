class_name Gore
extends Node3D
## Blood, gibs and bodies. Drops and stains share two draws, however many there are.

const DROPS := 260
const STAINS := 140
const GIBS := 36
const BODIES := 6
const BLOOD := Color(0.6, 0.015, 0.02)
const DARK := Color(0.32, 0.005, 0.01)
const FLESH := Color(0.62, 0.12, 0.11)
const BONE := Color(0.85, 0.78, 0.65)
const BRASS := Color(0.85, 0.62, 0.22)

var war: War
var on := true
var _drops := MultiMesh.new()
var _stains := MultiMesh.new()
var _drop := 0
var _stain := 0
var _flying := {}           # drop number: {at, v, size, dies, wet}
var _growing := {}          # stain number: {at, to, age}
var _gibs: Array[Dictionary] = []
var _bodies: Array[Dictionary] = []
var _lump: ArrayMesh

func _init(w: War) -> void:
	war = w
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 6
	ball.rings = 3
	_many(_drops, ball, DROPS, 0.35)
	_many(_stains, _blot(), STAINS, 0.12)
	_lump = _chunk()

func _many(m: MultiMesh, mesh: Mesh, count: int, roughness: float) -> void:
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.mesh = mesh
	m.instance_count = count
	for i in count:
		m.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0)))
		m.set_instance_color(i, BLOOD)
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.custom_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 60, 120))
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = roughness
	node.material_override = paint
	add_child(node)

## A flat, ragged splash about a metre across.
static func _blot() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var count := 44
	var runs := []      # a few places where it ran further
	for k in 6: runs.append([rng.randf() * TAU, rng.randf_range(0.06, 0.16), rng.randf_range(0.1, 0.2)])
	var ring := []
	for i in count:
		var a := TAU * i / count
		var r := 0.31 + 0.035 * sin(3 * a + 1.0) + 0.02 * sin(7 * a)
		for run: Array in runs: r += run[1] * exp(-pow(angle_difference(a, run[0]) / run[2], 2.0))
		ring.append(Vector3(cos(a) * r, 0, sin(a) * r))
	for i in count:
		for p: Vector3 in [Vector3.ZERO, ring[i], ring[(i + 1) % count]]: st.add_vertex(p)
	for k in 9:     # stray spots
		var a := rng.randf() * TAU
		var c := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.46, 0.66)
		var r := rng.randf_range(0.012, 0.035)
		for i in 9:
			for p: Vector3 in [c, c + Vector3(cos(TAU * i / 9), 0, sin(TAU * i / 9)) * r, c + Vector3(cos(TAU * (i + 1) / 9), 0, sin(TAU * (i + 1) / 9)) * r]: st.add_vertex(p)
	return st.commit()

## A torn lump of meat with a bit of bone in it.
static func _chunk() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in 2:
		var ball := SphereMesh.new()
		ball.radial_segments = 7
		ball.rings = 4
		var a := ball.get_mesh_arrays()
		var moved := {}
		for i: int in a[Mesh.ARRAY_INDEX]:
			var v: Vector3 = a[Mesh.ARRAY_VERTEX][i]
			var key := v.snappedf(0.01)
			if not moved.has(key): moved[key] = v * rng.randf_range(0.7, 1.25)
			st.set_smooth_group(0)
			st.set_color((FLESH if key.y > 0.1 else BLOOD) if part == 0 else BONE)
			st.add_vertex(moved[key] * Vector3(1, 0.7, 0.8) if part == 0 else moved[key] * Vector3(0.2, 0.2, 1.1) + Vector3(0.1, 0.15, 0.2))
	st.generate_normals()
	var mesh := st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.3
	mesh.surface_set_material(0, m)
	return mesh

# --- Blood

func fling(at: Vector3, v: Vector3, size: float, color := BLOOD, wet := true) -> void:
	_drop = (_drop + 1) % DROPS
	_drops.set_instance_color(_drop, color)
	_flying[_drop] = {at = at, v = v, size = size, dies = war.now + 1.6, wet = wet}

func spray(at: Vector3, way: Vector3, count: int, speed: float) -> void:
	if not on: return
	for i in count:
		var aside := Vector3(randf_range(-1, 1), randf_range(-0.4, 1), randf_range(-1, 1)) * 0.55
		fling(at, (way + aside) * speed * randf_range(0.3, 1.1), randf_range(0.025, 0.075), BLOOD if randf() < 0.6 else DARK)

func stain(at: Vector3, n: Vector3, size: float, grow := 0.0) -> void:
	if not on: return
	_stain = (_stain + 1) % STAINS
	var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized().rotated(n, randf() * TAU)
	# Each lies a hair above the last, so overlapping ones don't flicker.
	var t := Transform3D(Basis(side, n, side.cross(n)), at + n * (0.008 + 0.0001 * _stain))
	_stains.set_instance_color(_stain, BLOOD.lerp(DARK, randf_range(0.55, 1.0)))
	_stains.set_instance_transform(_stain, t.scaled_local(Vector3.ONE * (0.05 if grow > 0.0 else size)))
	_growing.erase(_stain)
	if grow > 0.0:
		_growing[_stain] = {at = t, to = size, age = 0.0, life = grow}

## A bullet or blast hurting someone.
func wound(at: Vector3, way: Vector3, damage: float) -> void:
	if not on: return
	war.effects.smoke(at, way * 1.2, 0.06, 0.32, 0.35, Color(0.55, 0.02, 0.02, 0.5), 3.0, 1.0)
	var hard := clampf(damage / 40.0, 0.4, 2.0)
	spray(at, way, int(9 * hard), 3.5)
	spray(at, -way, int(3 * hard), 1.5)
	# Out of the other side and onto whatever is behind.
	var hit := war.ray(at, at + (way + Vector3.DOWN * 0.15) * 3.0)
	if hit:
		stain(hit.position, hit.normal, 0.5 * hard + randf() * 0.4)

func clear() -> void:
	for g in _gibs: g.node.queue_free()
	for b in _bodies: b.node.queue_free()
	_gibs.clear()
	_bodies.clear()
	_flying.clear()
	_growing.clear()
	for m: MultiMesh in [_drops, _stains]:
		for i in m.instance_count:
			m.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0)))

# --- Pieces

func gib(node: Node3D, at: Transform3D, v: Vector3, big := false, wet := true) -> void:
	add_child(node)
	node.global_transform = at
	var spin := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 9.0
	_gibs.append({node = node, v = v, spin = spin, dies = war.now + (20.0 if big else 10.0), rest = false, bled = 0.0, big = big, wet = wet})
	if _gibs.size() > GIBS:
		_gibs.pop_front().node.queue_free()

func chunks(at: Vector3, way: Vector3, count: int, speed: float) -> void:
	for i in count:
		var node := MeshInstance3D.new()
		node.mesh = _lump
		var aside := Vector3(randf_range(-1, 1), randf_range(0, 1.3), randf_range(-1, 1))
		gib(node, Transform3D(Basis.from_scale(Vector3.ONE * randf_range(0.05, 0.13)), at), (way * 0.6 + aside) * speed * randf_range(0.4, 1.0))

## Someone has died. "body" is their model, which now belongs to us. Blasts tear it apart,
## and a bullet to the head takes that off.
func kill(body: Node3D, rig: Rig, way: Vector3, head: bool, blast: bool) -> void:
	var neck := rig.global_position
	var hat := rig.lose_hat()
	if hat: gib(hat.node, hat.at, way * 2.0 + Vector3(randf_range(-1, 1), randf_range(2.5, 4), randf_range(-1, 1)) * (1.6 if blast else 1.0), false, false)
	var parts: Array[String] = []
	if on:
		war.effects.play("splat", neck, 1.0 if blast or head else 0.6)
		war.effects.smoke(neck, way * 1.5 + Vector3.UP * 0.4, 0.12, 0.9 if head or blast else 0.6, 0.6, Color(0.5, 0.02, 0.02, 0.55), 2.5, 1.0)
		spray(neck, way + Vector3.UP * 0.5, 22, 4.0)
		if blast:
			parts = ["Head", "L", "R"]
			spray(neck, Vector3.UP, 40, 6.0)
			chunks(neck + Vector3.DOWN * 0.25, way, 9, 6.0)
		elif head:
			parts = ["Head"]
			spray(neck, Vector3.UP, 26, 4.0)
			chunks(neck, way, 4, 3.5)
		elif randf() < 0.3:
			parts = ["L"]
	for part in parts:
		var piece := rig.tear_off(part)
		if blast or part != "Head" or randf() < 0.6:
			var aside := Vector3(randf_range(-1, 1), randf_range(0.6, 1.4), randf_range(-1, 1)) * (3.0 if blast else 1.4)
			gib(piece.node, piece.at, way * (4.0 if blast else 2.0) + aside, true)
		else:       # burst
			chunks(piece.at.origin, way, 5, 3.0)
			piece.node.free()
	var where := body.global_transform
	body.get_parent().remove_child(body)
	add_child(body)
	body.global_transform = where
	var flat := Vector3(way.x, 0, way.z).normalized() if Vector2(way.x, way.z).length() > 0.05 else Vector3.BACK
	var up := Basis(Vector3.UP.cross(flat).normalized(), deg_to_rad(84))
	_bodies.append({node = body, rig = rig, from = body.global_basis, to = up * body.global_basis, age = 0.0, v = flat * (3.0 if blast else 0.9) + Vector3.UP * (3.0 if blast else 0.0),
		dies = war.now + 25.0, landed = false, spurt = 0.0, open = not parts.is_empty(), arms = {L = rig.hand_position("L"), R = rig.hand_position("R")},
		flop = {L = Vector3(randf_range(-0.75, -0.3), randf_range(-0.5, 0.3), randf_range(-0.2, 0.35)), R = Vector3(randf_range(0.3, 0.75), randf_range(-0.5, 0.3), randf_range(-0.2, 0.35))}})
	if _bodies.size() > BODIES:
		_bodies.pop_front().node.queue_free()

func tick(dt: float) -> void:
	for i: int in _flying.keys():
		var d: Dictionary = _flying[i]
		d.v.y -= 9.81 * dt
		var to: Vector3 = d.at + d.v * dt
		# Checking every second frame is plenty for a drop.
		var hit := war.ray(d.at, to + d.v * dt) if (i + war.frame) % 2 == 0 else {}
		if hit or war.now > d.dies:
			if hit and d.wet and d.size > 0.05:
				stain(hit.position, hit.normal, d.size * randf_range(3.0, 7.0))
			_flying.erase(i)
			_drops.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0)))
			continue
		d.at = to
		var long := Basis.looking_at(d.v, Vector3.UP if absf(d.v.normalized().y) < 0.98 else Vector3.BACK) if d.v.length() > 0.1 else Basis.IDENTITY
		_drops.set_instance_transform(i, Transform3D(long, to).scaled_local(Vector3(1, 1, 2.2) * d.size))
	for i: int in _growing.keys():
		var g: Dictionary = _growing[i]
		g.age += dt
		_stains.set_instance_transform(i, g.at.scaled_local(Vector3.ONE * maxf(0.05, g.to * sqrt(minf(1.0, g.age / g.life)))))
		if g.age > g.life: _growing.erase(i)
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
			_fall(b, dt)

func _tumble(g: Dictionary, dt: float) -> void:
	g.v.y -= 9.81 * dt
	var step: Vector3 = g.v * dt
	var at: Vector3 = g.node.global_position
	var hit := war.ray(at, at + step + step.normalized() * 0.05)
	if hit:
		if g.wet: stain(hit.position, hit.normal, randf_range(0.25, 0.6) if g.big else randf_range(0.12, 0.3))
		g.node.global_position = hit.position + hit.normal * 0.05
		g.v = g.v.bounce(hit.normal) * 0.3
		g.spin *= 0.4
		g.rest = g.v.length() < 0.7 and hit.normal.y > 0.5
		if g.rest and g.big: _lay_flat(g.node, hit.normal)
		return
	g.node.global_position = at + step
	g.node.global_rotate(g.spin.normalized(), g.spin.length() * dt)
	if g.big and war.now > g.bled:
		g.bled = war.now + 0.05
		fling(at, g.v * 0.4, 0.03)

## Arms don't come to rest standing on end.
func _lay_flat(node: MeshInstance3D, n: Vector3) -> void:
	var box := node.mesh.get_aabb()
	var axis := box.get_longest_axis_index()
	var long := node.global_basis[axis].normalized()
	var flat := long.slide(n)
	if flat.length() > 0.05:
		node.global_basis = Basis(Quaternion(long, flat.normalized())) * node.global_basis
	var middle := node.global_transform * box.get_center() - node.global_position
	node.global_position += n * (0.05 - middle.dot(n))

func _fall(b: Dictionary, dt: float) -> void:
	b.age += dt
	var node: Node3D = b.node
	var t := minf(b.age / 0.45, 1.0)
	if t < 1.0:     # the arms go limp as it falls
		for side: String in b.flop:
			if not b.rig.has_arm(side): continue
			var hand: Vector3 = b.arms[side].lerp(b.flop[side], t * t * (3.0 - 2.0 * t))
			var out := Vector3(-1 if side == "L" else 1, 0, 0)
			b.rig.reach(side, hand, Vector3(out.x, -0.4, 0.5), (hand - out * 0.14 + Vector3.UP * 0.2).normalized(), Vector3.BACK)
	node.global_basis = Basis(b.from.get_rotation_quaternion().slerp(b.to.get_rotation_quaternion(), t * t))
	if not b.landed:
		b.v.y -= 9.81 * dt
		var to: Vector3 = node.global_position + b.v * dt
		if war.ray(node.global_position + Vector3.UP * 0.3, to + Vector3.UP * 0.3):
			to = Vector3(node.global_position.x, to.y, node.global_position.z)      # a wall
			b.v.x = 0.0
			b.v.z = 0.0
		var floor_ := war.ground_at(to) + 0.16 * t
		if to.y <= floor_:
			to.y = floor_
			b.v = b.v.move_toward(Vector3.ZERO, 8.0 * dt)
			b.v.y = 0.0
			if t >= 1.0 and b.v.length() < 0.1:
				b.landed = true
				var hit := war.ray(to + Vector3.UP * 0.3, to + Vector3.DOWN)
				if hit: stain(hit.position, hit.normal, 1.7 if b.open else 1.2, 5.0)
		node.global_position = to
	# An open neck or shoulder keeps pumping for a moment.
	if on and b.open and b.age < 2.5 and war.now > b.spurt:
		b.spurt = war.now + 0.09
		var beat: float = (0.5 + 0.5 * sin(b.age * 14.0)) * (1.0 - b.age / 2.5)
		spray(b.rig.global_position, b.rig.global_basis.y, 2, 0.8 + 3.0 * beat)
