extends SceneTree
## Builds the lobby, a hollow tree stump in a clearing: godot --headless --path . --script tools/build_lobby.gd
## The stump has sixteen flat sides. Side 0 is straight ahead (-z) and they go round clockwise.

const Shaper := preload("res://tools/shaper.gd")
const SIDES := 16
const INSIDE := 3.2             # from the middle to the flat of a wall
const OUTSIDE := 3.75
const DOOR := 2
const GLASS := 4                # the mirror
const TEAMS := 14
const RANK := 12
const FRIENDS := 11
const CODE := 10
const DOOR_TALL := 1.5
const LAMP_REACH := 3.4

const TIMBER := Color(0.33, 0.25, 0.17)
const BARK := Color(0.2, 0.155, 0.12)
const PALE := Color(0.56, 0.43, 0.27)
const SLATE := Color(0.15, 0.125, 0.105)
const GOLD := Color(0.6, 0.45, 0.18)
const BAG := Color(0.52, 0.45, 0.32)
const GREEN := Color(0.27, 0.31, 0.18)

var wide := 2.0 * INSIDE * tan(PI / SIDES)
var timber := SurfaceTool.new()
var s := Shaper.new()
var tops := PackedFloat32Array()        # three heights along each side, for a broken rim
var bumps := FastNoiseLite.new()
var lamps := []

func _init() -> void:
	seed(4)
	bumps.seed = 4
	bumps.frequency = 0.06
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SIDES * 3:
		var side := (i / 3.0) - 0.5
		var low := smoothstep(2.6, 1.0, absf(side - 8.0))       # you can climb out at the back
		tops.append(lerpf(2.55 + 0.35 * sin(side * 1.3), 1.75, low) + randf() * lerpf(0.75, 0.25, low))
	for l: Array in [[1, Vector3(0, 1.72, -2.98)], [15, Vector3(0, 1.72, -2.98)], [12, Vector3(0, 1.85, -2.98)], [6, Vector3(0, 1.72, -2.98)], [DOOR, Vector3(0, 1.28, -4.6)]]:
		lamps.append(turn(l[0]) * l[1])
	_walls()
	_floor()
	_door()
	_glass()
	_boards()
	_climbing()
	for l: Vector3 in lamps: _lantern(l)
	timber.index()
	var wood := timber.commit()
	s.st.index()
	var props := Shaper.with_lods(s.st.commit())
	props.surface_set_material(0, s._paint(0.9))
	var ground := _ground()
	var trees := _trees()
	var solid := {}
	for part: Array in [["wood", wood.get_faces()], ["dirt", ground.get_faces()]]:
		var faces: PackedVector3Array = part[1]
		if part[0] == "wood":
			faces.append_array(props.get_faces())
			faces.append_array(_pane())
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true
		solid[part[0]] = shape
	var out := Resource.new()
	out.set_meta("lobby", {timber = wood, props = props, ground = ground, pictures = trees[0], trunks = trees[1], solid = solid, lamps = lamps})
	ResourceSaver.save(out, "res://assets/Lobby.res", ResourceSaver.FLAG_COMPRESS)
	print("lobby: timber ", wood.get_faces().size() / 3, "  props ", props.get_faces().size() / 3, "  ground ", ground.get_faces().size() / 3)
	quit()

## A side's own space: -z points out through it and x runs along it.
func turn(side: float) -> Transform3D: return Transform3D(Basis(Vector3.UP, -TAU * side / SIDES), Vector3.ZERO)

func glow(p: Vector3) -> float:
	var sum := 0.0
	for l: Vector3 in lamps: sum += pow(clampf(1.0 - p.distance_to(l) / LAMP_REACH, 0, 1), 1.6)
	return minf(sum, 1.0)

## A piece of planking. Boards run along the second number of "uv", in metres. n is roughly outward.
func board(at: Transform3D, p: Array, uv: Array, n: Vector3) -> void:
	var order := [0, 1, 2, 0, 2, 3]
	if (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0: order.reverse()
	for i: int in order:
		var to: Vector3 = at * p[i]
		timber.set_uv(uv[i])
		timber.set_color(Color(glow(to), 0, 0))
		timber.set_normal((at.basis * n).normalized())
		timber.add_vertex(to)

## The same, cut into pieces small enough for the lantern light to look round.
func planks(at: Transform3D, corner: Vector3, along: Vector3, across: Vector3, n: Vector3) -> void:
	var a := maxi(1, ceili(along.length() / 0.6))
	var b := maxi(1, ceili(across.length() / 0.6))
	for i in a:
		for j in b:
			var p := []
			var uv := []
			for c: Vector2 in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
				p.append(corner + along * c.x / a + across * c.y / b)
				uv.append(Vector2(across.length() * c.y / b, along.length() * c.x / a))
			board(at, p, uv, n)

func _walls() -> void:
	for k in SIDES:
		var t := turn(k)
		var opening := DOOR_TALL if k == DOOR or k == GLASS else 0.0
		for j in 3:
			var i := k * 3 + j
			var x0 := wide * (j / 3.0 - 0.5)
			var x1 := wide * ((j + 1) / 3.0 - 0.5)
			var h0 := tops[i]
			var h1 := tops[(i + 1) % tops.size()]
			# Inside: raw planks, standing up.
			var rows := [opening, maxf(opening, 0.7), maxf(opening, 1.5), 0.0]
			for r in 3:
				var a0: float = rows[r]
				var a1: float = rows[r]
				var b0: float = h0 if r == 2 else rows[r + 1]
				var b1: float = h1 if r == 2 else rows[r + 1]
				if b0 - a0 < 0.01: continue
				var u := k * wide
				board(t, [Vector3(x0, a0, -INSIDE), Vector3(x1, a1, -INSIDE), Vector3(x1, b1, -INSIDE), Vector3(x0, b0, -INSIDE)],
					[Vector2(u + x0, a0), Vector2(u + x1, a1), Vector2(u + x1, b1), Vector2(u + x0, b0)], Vector3.BACK)
			# The broken top, and the bark outside with roots spreading at the foot.
			var f := OUTSIDE / INSIDE
			s.at = t
			s.quad(Vector3(x0, h0, -INSIDE), Vector3(x1, h1, -INSIDE), Vector3(x1 * f, h1 - 0.1, -OUTSIDE), Vector3(x0 * f, h0 - 0.1, -OUTSIDE), Vector3.UP, PALE.darkened(randf() * 0.25))
			var root := 0.0 if k in [1, 2, 3, 4, 5] else 0.35 + 0.3 * sin(i * 1.7)
			var ring := func(n: int, y: float) -> Vector3:
				var x := (x0 if n == j else x1)
				var ridge := 0.07 * (1 if (k * 3 + n) % 2 else -1) if n % 3 != 0 else 0.0
				var out := OUTSIDE + ridge + root * pow(clampf(1.0 - (y + 0.3) / 1.1, 0, 1), 2.0)
				return Vector3(x * out / INSIDE, y, -out)
			var heights := [opening if opening > 0.0 else -0.4, maxf(opening, 0.15), maxf(opening, 0.7), 0.0]
			var color := BARK.darkened(randf() * 0.35)
			for r in 3:
				var low: float = heights[r]
				var a: Vector3 = ring.call(j, low)
				var b: Vector3 = ring.call(j + 1, low)
				var c: Vector3 = ring.call(j + 1, h1 - 0.1 if r == 2 else heights[r + 1])
				var d: Vector3 = ring.call(j, h0 - 0.1 if r == 2 else heights[r + 1])
				if d.y - a.y > 0.01: s.quad(a, b, c, d, Vector3.FORWARD, color)
	s.at = Transform3D.IDENTITY

func _floor() -> void:
	# Strips of planks, cut off at the round wall.
	var ring := PackedVector2Array()
	for k in SIDES: ring.append(Vector2.from_angle(TAU * (k + 0.5) / SIDES) * INSIDE / cos(PI / SIDES))
	for x in range(-6, 6):
		for z in range(-6, 6):
			var o := Vector2(x, z) * 0.6
			for piece in Geometry2D.intersect_polygons(ring, PackedVector2Array([o, o + Vector2(0.6, 0), o + Vector2(0.6, 0.6), o + Vector2(0, 0.6)])):
				for i in range(1, piece.size() - 1):
					var p := [piece[0], piece[i], piece[i + 1]]
					if (p[1] - p[0]).cross(p[2] - p[0]) < 0: p.reverse()
					for q: Vector2 in p:
						var at := Vector3(q.x, 0, q.y)
						timber.set_uv(Vector2(q.x + 20.0, q.y))
						timber.set_color(Color(glow(at), 0, 0))
						timber.set_normal(Vector3.UP)
						timber.add_vertex(at)

## The way to the war: a timbered passage out through the wall.
func _door() -> void:
	var t := turn(DOOR)
	var h := wide / 2.0
	var far := 3.4
	var start := -INSIDE
	planks(t, Vector3(-h, 0, start), Vector3(0, 0, -far), Vector3(wide, 0, 0), Vector3.UP)
	planks(t, Vector3(-h, 0, start), Vector3(0, 0, -far), Vector3(0, DOOR_TALL, 0), Vector3.RIGHT)
	planks(t, Vector3(h, 0, start), Vector3(0, 0, -far), Vector3(0, DOOR_TALL, 0), Vector3.LEFT)
	planks(t, Vector3(-h, DOOR_TALL, start), Vector3(0, 0, -far), Vector3(wide, 0, 0), Vector3.DOWN)
	s.at = t
	s.quad(Vector3(-h, 0, start - far), Vector3(h, 0, start - far), Vector3(h, DOOR_TALL, start - far), Vector3(-h, DOOR_TALL, start - far), Vector3.BACK, Color(0.012, 0.011, 0.01))
	for x: float in [-1.0, 1.0]:
		s.box(Vector3(x * (h + 0.09), 0.6, start - 0.4 - far / 2.0), Vector3(0.14, 2.0, far), BARK, 0.01)
		s.box(Vector3(x * (h - 0.04), DOOR_TALL / 2.0, start + 0.03), Vector3(0.14, DOOR_TALL, 0.16), TIMBER, 0.012)
	s.box(Vector3(0, DOOR_TALL + 0.09, start - 0.4 - far / 2.0), Vector3(wide + 0.4, 0.14, far), BARK, 0.01)
	s.box(Vector3(0, DOOR_TALL + 0.05, start + 0.04), Vector3(wide + 0.3, 0.16, 0.2), TIMBER.lightened(0.05), 0.012)
	for i in 3:
		for x: float in [-1.0, 1.0]: s.box(Vector3(x * (h - 0.04), DOOR_TALL / 2.0, start - 0.9 - i * 0.9), Vector3(0.09, DOOR_TALL, 0.1), TIMBER.darkened(0.2), 0.01)
		s.box(Vector3(0, DOOR_TALL - 0.05, start - 0.9 - i * 0.9), Vector3(wide, 0.1, 0.1), TIMBER.darkened(0.2), 0.01)
	# The sign over it, and sandbags beside it.
	s.box(Vector3(0, DOOR_TALL + 0.38, start + 0.06), Vector3(1.24, 0.34, 0.05), Color(0.5, 0.4, 0.27), 0.01)
	s.at = Transform3D.IDENTITY
	for side: float in [1.15, 2.85]:
		s.at = turn(side)
		for row in 3:
			for n in 3 - row:
				s.lump(Vector3((n - (2 - row) / 2.0) * 0.3 * (1.0), 0.07 + row * 0.12, -INSIDE + 0.2), Vector3(0.36, 0.15, 0.26), randf_range(-0.15, 0.15), BAG.darkened(randf() * 0.25))
	s.at = Transform3D.IDENTITY

## The room your reflection stands in.
func _glass() -> void:
	s.at = turn(GLASS)
	var h := wide / 2.0
	var a := -INSIDE
	var b := -INSIDE - 2.7
	var up := DOOR_TALL
	var tint := Color(0.36, 0.43, 0.5)
	s.quad(Vector3(-h, 0, a), Vector3(h, 0, a), Vector3(h, 0, b), Vector3(-h, 0, b), Vector3.UP, tint.darkened(0.35))
	s.quad(Vector3(-h, up, a), Vector3(h, up, a), Vector3(h, up, b), Vector3(-h, up, b), Vector3.DOWN, tint.darkened(0.2))
	s.quad(Vector3(-h, 0, b), Vector3(h, 0, b), Vector3(h, up, b), Vector3(-h, up, b), Vector3.BACK, tint)
	for x: float in [-1.0, 1.0]:
		s.quad(Vector3(x * h, 0, a), Vector3(x * h, 0, b), Vector3(x * h, up, b), Vector3(x * h, up, a), Vector3(-x, 0, 0), tint.darkened(0.12))
		s.box(Vector3(x * (h + 0.09), 0.55, a - 0.4 - 1.25), Vector3(0.14, 2.1, 2.5), BARK, 0.01)
		s.box(Vector3(x * (h - 0.03), up / 2.0, a + 0.03), Vector3(0.1, up, 0.1), GOLD, 0.015)
	s.box(Vector3(0, up + 0.09, a - 0.4 - 1.25), Vector3(wide + 0.4, 0.14, 2.5), BARK, 0.01)
	s.box(Vector3(0, 0.55, b - 0.08), Vector3(wide + 0.4, 2.1, 0.14), BARK, 0.01)
	s.box(Vector3(0, up + 0.02, a + 0.03), Vector3(wide + 0.06, 0.1, 0.1), GOLD, 0.015)
	s.box(Vector3(0, 0.03, a + 0.03), Vector3(wide + 0.06, 0.08, 0.1), GOLD, 0.015)
	s.box(Vector3(0, up + 0.24, a + 0.05), Vector3(0.62, 0.22, 0.05), SLATE, 0.01)
	s.at = Transform3D.IDENTITY

## The mirror itself, which you can't walk through.
func _pane() -> PackedVector3Array:
	var t := turn(GLASS)
	var h := wide / 2.0
	var p := [t * Vector3(-h, 0, -INSIDE), t * Vector3(h, 0, -INSIDE), t * Vector3(h, DOOR_TALL, -INSIDE), t * Vector3(-h, DOOR_TALL, -INSIDE)]
	return PackedVector3Array([p[0], p[1], p[2], p[0], p[2], p[3]])

## What the gamemodes, teams and your rank are written on.
func _boards() -> void:
	_frame(0, Vector2(2.1, 1.36), 1.05, -INSIDE + 0.21)
	s.at = turn(0)
	s.box(Vector3(0, 0.17, -INSIDE + 0.27), Vector3(1.5, 0.24, 0.05), Color(0.5, 0.4, 0.27), 0.01)       # how to move
	_frame(RANK, Vector2(1.24, 1.3), 1.0, -INSIDE + 0.07)
	for side: int in [FRIENDS, CODE]: _frame(side, Vector2(1.12, 1.42), 1.01, -INSIDE + 0.07)
	s.at = turn(TEAMS)
	s.box(Vector3(0, 0.12, -2.8), Vector3(1.5, 0.24, 0.7), TIMBER.darkened(0.15), 0.012)       # what the two monkeys stand on
	s.box(Vector3(0, 0.26, -2.28), Vector3(1.5, 0.52, 0.16), TIMBER, 0.012)
	s.box(Vector3(0, 0.53, -2.28), Vector3(1.58, 0.05, 0.24), TIMBER.lightened(0.1), 0.01)
	s.box(Vector3(0, 1.72, -INSIDE + 0.05), Vector3(1.2, 0.24, 0.05), SLATE, 0.01)
	# Odds and ends.
	s.at = turn(6.0)
	s.box(Vector3(-0.1, 0.2, -2.75), Vector3(0.62, 0.4, 0.42), GREEN, 0.015)
	s.box(Vector3(-0.1, 0.42, -2.75), Vector3(0.66, 0.05, 0.46), GREEN.darkened(0.2), 0.01)
	s.box(Vector3(0.0, 0.57, -2.78), Vector3(0.4, 0.26, 0.3), GREEN.lightened(0.06), 0.012)
	s.at = Transform3D.IDENTITY

func _frame(side: float, size: Vector2, y: float, z: float) -> void:
	s.at = turn(side)
	s.box(Vector3(0, y, z), Vector3(size.x, size.y, 0.05), SLATE, 0.008)
	for e: float in [-1.0, 1.0]:
		s.box(Vector3(e * size.x / 2.0, y, z + 0.01), Vector3(0.07, size.y + 0.07, 0.09), TIMBER.lightened(0.06), 0.012)
		s.box(Vector3(0, y + e * size.y / 2.0, z + 0.01), Vector3(size.x + 0.07, 0.07, 0.09), TIMBER.lightened(0.06), 0.012)
		if size.x > 1.5: s.box(Vector3(e * (size.x / 2.0 - 0.25), (y - size.y / 2.0) / 2.0, z - 0.02), Vector3(0.09, y - size.y / 2.0, 0.09), TIMBER.darkened(0.1), 0.01)
	s.at = Transform3D.IDENTITY

## Broken branches up the back wall, for climbing out.
func _climbing() -> void:
	for b: Array in [[7.0, -0.2, 0.55], [7.35, 0.1, 1.05], [8.0, -0.25, 0.8], [8.3, 0.2, 1.4], [8.9, 0.0, 0.6], [9.1, 0.1, 1.15], [7.7, 0.0, 1.65]]:
		s.at = turn(roundf(b[0]))
		var long := randf_range(0.5, 0.75)
		s.spin([Vector2(INSIDE - long, 0.0), Vector2(INSIDE - long + 0.01, 0.05), Vector2(INSIDE + 0.05, 0.085)], b[2], Color(0.3, 0.23, 0.17), 8, b[1] + (b[0] - roundf(b[0])) * 0.8)
		s.spin([Vector2(INSIDE - long - 0.004, 0.0), Vector2(INSIDE - long, 0.045)], b[2], PALE, 8, b[1] + (b[0] - roundf(b[0])) * 0.8)
	s.at = Transform3D.IDENTITY

func _lantern(at: Vector3) -> void:
	s.at = Transform3D(Basis.IDENTITY, at)
	var iron := Color(0.13, 0.12, 0.11)
	s.box(Vector3(0, -0.09, 0), Vector3(0.12, 0.02, 0.12), iron, 0.003)
	s.box(Vector3(0, 0.09, 0), Vector3(0.13, 0.025, 0.13), iron, 0.003)
	s.box(Vector3.ZERO, Vector3(0.075, 0.13, 0.075), Color(1, 0.78, 0.4), 0.004)
	for x: float in [-0.05, 0.05]:
		for z: float in [-0.05, 0.05]: s.box(Vector3(x, 0, z), Vector3(0.012, 0.17, 0.012), iron, 0.001)
	s.box(Vector3(0, 0.14, 0), Vector3(0.015, 0.09, 0.015), iron, 0.001)
	s.at = Transform3D.IDENTITY

# --- Outside

func height(p: Vector2) -> float:
	var r := p.length()
	return -0.03 + bumps.get_noise_2dv(p) * 1.6 * smoothstep(5.0, 14.0, r) + smoothstep(15.0, 42.0, r) * 8.0

func _ground() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [2.6, 4.0, 5.2, 7.0, 9.5, 12.5, 16.0, 20.0, 25.0, 31.0, 38.0, 48.0]
	const ROUND := 44
	for r in rings.size():
		for i in ROUND:
			var p: Vector2 = Vector2.from_angle(TAU * (i + 0.5 * (r % 2)) / ROUND) * rings[r]
			var e := 0.3
			var mud := smoothstep(7.5, 4.5, p.length() + bumps.get_noise_2dv(p * 9.0) * 3.0)
			var tint := 0.5 + bumps.get_noise_2dv(p * 2.0) * 0.12
			st.set_color(Color(tint, tint, tint * 0.95, 0.75 * mud))
			st.set_uv(Vector2.ZERO)
			st.set_normal(Vector3(height(p - Vector2(e, 0)) - height(p + Vector2(e, 0)), 2 * e, height(p - Vector2(0, e)) - height(p + Vector2(0, e))).normalized())
			st.add_vertex(Vector3(p.x, height(p), p.y))
	for r in rings.size() - 1:
		for i in ROUND:
			var a := r * ROUND + i
			var b := r * ROUND + (i + 1) % ROUND
			var c := a + ROUND
			var d := b + ROUND
			for v: int in ([a, c, b, b, c, d] if r % 2 == 0 else [a, c, d, a, d, b]): st.add_index(v)
	return st.commit()

## Flat pictures that turn to face you, like the ones on the map. Returns the mesh and the solid trunks.
func _trees() -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunks := []
	var count := 0
	var grown: Array[Vector2] = []
	var picture := func(cell: Vector2, p: Vector2, size: float, sink: float, n: int) -> void:
		var foot := Vector3(p.x, height(p) - sink, p.y)
		for c: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			st.set_uv(cell + Vector2(lerpf(0.0015, 0.2485, c.x * 0.5 + 0.5), lerpf(0.4985, 0.0015, c.y)))
			st.set_uv2(Vector2(c.x * size / 2.0, c.y * size))
			st.add_vertex(foot)
		for k: int in [0, 1, 2, 0, 2, 3]: st.add_index(n * 4 + k)
	var kinds := [Vector2(0, 0), Vector2(0.25, 0), Vector2(0.5, 0), Vector2(0, 0), Vector2(0.5, 0), Vector2(0.25, 0), Vector2(0, 0.5), Vector2(0.25, 0.5)]
	while grown.size() < 46:
		var p: Vector2 = Vector2.from_angle(randf() * TAU) * lerpf(8.5, 36.0, pow(randf(), 0.8))
		if grown.any(func(q: Vector2) -> bool: return q.distance_to(p) < 3.6): continue
		# Not in front of the door and the mirror's outsides.
		if p.length() < 11.0 and absf(angle_difference(p.angle(), -PI / 8)) < 0.6: continue
		grown.append(p)
		var n := grown.size()
		var kind: Vector2 = kinds[n % 6] if n > 4 else kinds[6 + n % 2]
		picture.call(kind, p, randf_range(8.5, 11.5), 0.25, count)
		count += 1
		trunks.append(Vector3(p.x, height(p) + 2.5, p.y))
	for i in 170:
		var p: Vector2 = Vector2.from_angle(randf() * TAU) * lerpf(5.0, 26.0, randf())
		var tall := i % 9 == 0
		# Not in the passage or behind the mirror.
		if p.length() < 7.5 and absf(angle_difference(p.angle(), -PI / 8)) < 0.7: continue
		picture.call(Vector2(0.75, 0.5) if tall else Vector2(0.5, 0.5), p, randf_range(1.0, 1.4) if tall else randf_range(0.5, 0.85), 0.04, count)
		count += 1
	return [st.commit(), trunks]
