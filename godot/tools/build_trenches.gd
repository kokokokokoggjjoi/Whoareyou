extends SceneTree
## Digs the trenches into the Plains map: godot --headless --path . --script tools/build_trenches.gd
## Only one side is laid out here. The other is the same turned half way round, so it's fair.

const Shaper := preload("res://tools/shaper.gd")
const HALF := 1.2               # half a trench's width
const DEEP := 1.25
const STEP := 0.3               # how far below the ground you stand on the fire step
const FRONT := [Vector2(-25, 10), Vector2(-19, 8), Vector2(-14, 11), Vector2(-8, 8.5), Vector2(-3, 10), Vector2(2, 7), Vector2(9, 7), Vector2(13, 10), Vector2(19, 8), Vector2(25, 10.5)]
const SUPPORT := [Vector2(-22, 20), Vector2(-14, 18), Vector2(-6, 20.5), Vector2(2, 19), Vector2(10, 21), Vector2(16, 18.5), Vector2(22, 20)]
const LINKS := [
	[Vector2(-14, 11), Vector2(-17, 14.5), Vector2(-14, 18)],
	[Vector2(-3, 10), Vector2(0, 14.5), Vector2(-2, 19.75)],
	[Vector2(13, 10), Vector2(10.5, 14.5), Vector2(16, 18.5)],
]
# Ways out at the back, sloping up from the first point to the second.
const RAMPS := [[Vector2(-23.2, 22), Vector2(-26, 28)], [Vector2(23.2, 22), Vector2(26, 28)]]
const CRATERS := [Vector3(-3, 2.2, 2.0), Vector3(7, 1.2, 2.3), Vector3(-9, 3, 1.8), Vector3(13, -1, 2.2), Vector3(-18, 1.5, 2.6), Vector3(22.5, 1, 1.9), Vector3(29, 3, 2.2)]

const STUMPS := [Vector2(10.2, 3.0), Vector2(-15.4, -2.2), Vector2(26, -1)]
const NEST := 3                 # which stretch of the front line has the machine gun
const CANNONS := [Vector2(-10, 25.5), Vector2(8, 26)]
const GRAVES := Vector2(16, 25.5)
const TANK_WAY := Vector2(0.59, 0.81)
const LAMP_REACH := 4.2

const STEEL := Color(0.3, 0.31, 0.32)
const RUST := Color(0.36, 0.23, 0.15)
const HULL := Color(0.3, 0.3, 0.22)
const BAG := Color(0.52, 0.45, 0.32)
const TIMBER := Color(0.33, 0.25, 0.17)
const WIRE := Color(0.3, 0.27, 0.25)

var faces := PackedVector3Array()       # the original ground, three corners a triangle
var shades := PackedColorArray()
var outer := PackedVector2Array()
var holes: Array[PackedVector2Array] = []
var craters: Array[Vector3] = []
var ramps := []
var lines := []                         # every trench's middle line
var walk := NavigationMeshSourceGeometryData3D.new()
var hard := {dirt = PackedVector3Array(), wood = PackedVector3Array(), metal = PackedVector3Array()}
var lamps := [[], []]                   # lanterns, for each side

func _init() -> void:
	seed(11)
	var a := (load("res://assets/PlainsGround.res") as Mesh).surface_get_arrays(0)
	for i: int in a[Mesh.ARRAY_INDEX]:
		faces.append(a[Mesh.ARRAY_VERTEX][i])
		shades.append(a[Mesh.ARRAY_COLOR][i])
	var turned := func(p: Array) -> Array: return p.map(func(q: Vector2) -> Vector2: return -q)
	for c: Vector3 in CRATERS:
		craters.append(c)
		craters.append(Vector3(-c.x, -c.y, c.z))
	var shapes: Array[PackedVector2Array] = []
	for side in 2:
		var parts := []
		for p: Array in [FRONT] + LINKS + [SUPPORT, [SUPPORT[0], RAMPS[0][0], RAMPS[0][1]], [SUPPORT[-1], RAMPS[1][0], RAMPS[1][1]]]:
			parts.append(p if side == 0 else turned.call(p))
		for r: Array in RAMPS: ramps.append(r if side == 0 else turned.call(r))
		outer = PackedVector2Array()
		holes.clear()
		for p: Array in parts:
			lines.append(p)
			_join(Geometry2D.offset_polyline(PackedVector2Array(p), HALF, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)[0])
		shapes.append(outer)
		for h in holes: shapes.append(h)
	var sides := [shapes.slice(0, shapes.size() / 2), shapes.slice(shapes.size() / 2)]
	_ground(sides)
	_props()
	quit()

func _join(b: PackedVector2Array) -> void:
	if Geometry2D.is_polygon_clockwise(b): b.reverse()
	if outer.is_empty():
		outer = b
		return
	var left: Array[PackedVector2Array] = []
	for h in holes:
		for piece in Geometry2D.clip_polygons(h, b): left.append(piece)
	var got := Geometry2D.merge_polygons(outer, b)
	var count := 0
	for g in got:
		if Geometry2D.is_polygon_clockwise(g):
			g.reverse()
			left.append(g)
		else:
			outer = g
			count += 1
	assert(count == 1, "every trench must touch the ones before it")
	holes = left

# --- Heights

func corner(i: int) -> Vector2: return Vector2(faces[i].x, faces[i].z)

## The triangle of the original ground under a point, as [first corner, weights].
func under(p: Vector2) -> Array:
	var cell := Vector2i(clampi(int((p.x + 50) / 2.5), 0, 39), clampi(int((p.y + 50) / 2.5), 0, 39))
	var best := []
	var closest := -INF
	for i: int in cells.get(cell, []):
		var w := weights(p, i)
		var least := minf(w.x, minf(w.y, w.z))
		if least > closest:
			closest = least
			best = [i, w]
	return best

var cells := {}
func _index() -> void:
	for i in range(0, faces.size(), 3):
		var m := (corner(i) + corner(i + 1) + corner(i + 2)) / 3.0
		var c := Vector2i(int((m.x + 50) / 2.5), int((m.y + 50) / 2.5))
		if not cells.has(c): cells[c] = []
		cells[c].append(i)

func weights(p: Vector2, i: int) -> Vector3:
	var a := corner(i)
	var ab := corner(i + 1) - a
	var ac := corner(i + 2) - a
	var d := ab.cross(ac)
	var v := (p - a).cross(ac) / d
	var w := ab.cross(p - a) / d
	return Vector3(1 - v - w, v, w)

func top(p: Vector2) -> float:
	var u := under(p)
	return faces[u[0]].y * u[1].x + faces[u[0] + 1].y * u[1].y + faces[u[0] + 2].y * u[1].z

func trench_depth(p: Vector2) -> float:
	for r: Array in ramps:
		var way: Vector2 = r[1] - r[0]
		var t: float = (p - r[0]).dot(way) / way.length_squared()
		if t > 0.0 and absf((p - r[0]).cross(way.normalized())) < HALF + 0.1:
			return DEEP * (1.0 - minf(t, 1.0))
	return DEEP

func crater_depth(p: Vector2, c: Vector3) -> float:
	return c.z * 0.36 * maxf(0.0, 1.0 - pow(p.distance_to(Vector2(c.x, c.y)) / (c.z * cos(PI / 18)), 2.0))

func to_trench(p: Vector2) -> float:
	var best := INF
	for line: Array in lines:
		for i in line.size() - 1:
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return best

func shade(p: Vector2) -> Color:
	var u := under(p)
	var c: Color = shades[u[0]] * u[1].x + shades[u[0] + 1] * u[1].y + shades[u[0] + 2] * u[1].z
	var field := clampf((14.0 - absf(p.y)) / 5.0, 0, 1) * clampf((36.0 - absf(p.x)) / 8.0, 0, 1) * 0.85
	c.a = maxf(field, clampf(1.6 - to_trench(p) / 2.4, 0, 0.95))
	return c

# --- The ground

func _ground(sides: Array) -> void:
	_index()
	_hang_lamps()
	var g := Shaper.new()
	var discs := []
	for c in craters:
		var ring := PackedVector2Array()
		for k in 18: ring.append(Vector2(c.x, c.y) + Vector2.from_angle(TAU * k / 18) * c.z)
		discs.append(ring)
	for i in range(0, faces.size(), 3):
		var t := PackedVector2Array([corner(i), corner(i + 1), corner(i + 2)])
		if Geometry2D.is_polygon_clockwise(t): t.reverse()
		var keep: Array[PackedVector2Array] = [t]
		for disc: PackedVector2Array in discs: keep = _minus(keep, disc)
		for s: Array in sides:
			var cut := _minus(keep, s[0])
			for k in range(1, s.size()):
				for piece in keep: cut.append_array(Geometry2D.intersect_polygons(piece, s[k]))
			keep = cut
		for piece in keep: _lay(g, piece, func(_p: Vector2) -> float: return 0.0, false)
		for k in craters.size():
			for piece in Geometry2D.intersect_polygons(t, discs[k]):
				for bit in _dice(piece, 0.7): _lay(g, bit, crater_depth.bind(craters[k]), true)
		for s: Array in sides:
			var floor_ := Geometry2D.intersect_polygons(t, s[0])
			for k in range(1, s.size()): floor_ = _minus(floor_, s[k])
			for piece in floor_:
				for bit in _dice(piece, 1.1): _lay(g, bit, trench_depth, true)
	# Walls.
	var timber := SurfaceTool.new()
	timber.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: Array in sides:
		for k in s.size():
			var ring: PackedVector2Array = s[k]
			var along := 0.0
			for i in ring.size():
				var p := ring[i]
				var q := ring[(i + 1) % ring.size()]
				var n := (q - p).orthogonal().normalized() * (1.0 if k > 0 else -1.0)    # into the trench
				if to_trench((p + q) / 2 + n * 0.1) > HALF: n = -n
				var parts := maxi(1, ceili(p.distance_to(q) / 0.6))
				for j in parts:
					var a := p.lerp(q, float(j) / parts)
					var b := p.lerp(q, float(j + 1) / parts)
					var da := trench_depth(a - n * 0.02)
					var db := trench_depth(b - n * 0.02)
					var ha := top(a)
					var hb := top(b)
					var l := a.distance_to(b)
					_board(timber, [Vector3(a.x, ha - da, a.y), Vector3(b.x, hb - db, b.y), Vector3(b.x, hb, b.y), Vector3(a.x, ha, a.y)],
						[Vector2(da, along), Vector2(db, along + l), Vector2(0, along + l), Vector2(0, along)], Vector3(n.x, 0, n.y))
					along += l
	_steps(timber)
	timber.index()
	var wood := timber.commit()
	ResourceSaver.save(wood, "res://assets/TrenchTimber.res", ResourceSaver.FLAG_COMPRESS)
	g.st.index()
	var ground: ArrayMesh = g.st.commit()
	ResourceSaver.save(ground, "res://assets/TrenchGround.res", ResourceSaver.FLAG_COMPRESS)
	print("ground ", ground.get_faces().size() / 3, "  timber ", wood.get_faces().size() / 3)
	hard.wood.append_array(wood.get_faces())
	walk.add_faces(ground.get_faces(), Transform3D.IDENTITY)

func _minus(from: Array[PackedVector2Array], cut: PackedVector2Array) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for piece in from: out.append_array(Geometry2D.clip_polygons(piece, cut))
	return out

func _dice(piece: PackedVector2Array, size: float) -> Array[PackedVector2Array]:
	var box := Rect2(piece[0], Vector2.ZERO)
	for p in piece: box = box.expand(p)
	var out: Array[PackedVector2Array] = []
	for x in range(floori(box.position.x / size), ceili(box.end.x / size)):
		for y in range(floori(box.position.y / size), ceili(box.end.y / size)):
			var o := Vector2(x, y) * size
			out.append_array(Geometry2D.intersect_polygons(piece, PackedVector2Array([o, o + Vector2(size, 0), o + Vector2(size, size), o + Vector2(0, size)])))
	return out

func _lay(g: Shaper, piece: PackedVector2Array, depth: Callable, dug: bool) -> void:
	var tris := Geometry2D.triangulate_polygon(piece)
	var spots := []
	for p in piece:
		var h := func(q: Vector2) -> float: return top(q) - depth.call(q)
		var e := 0.15
		var n := Vector3(h.call(p - Vector2(e, 0)) - h.call(p + Vector2(e, 0)), 2 * e, h.call(p - Vector2(0, e)) - h.call(p + Vector2(0, e))).normalized()
		var c := shade(p)
		if dug: c = Color(c.r, c.g, c.b, 1.0).darkened(clampf(depth.call(p) * 0.3, 0, 0.35))
		spots.append([Vector3(p.x, h.call(p), p.y), n, c])
	for i in range(0, tris.size(), 3):
		var t := [spots[tris[i]], spots[tris[i + 1]], spots[tris[i + 2]]]
		var face: Vector3 = (t[1][0] - t[0][0]).cross(t[2][0] - t[0][0])
		if face.length() < 1e-6: continue
		if face.y > 0: t.reverse()
		for v: Array in t:
			g.st.set_color(v[2])
			g.st.set_normal(v[1])
			g.st.set_uv(Vector2(glow(v[0]) if dug else 0.0, 0))
			g.st.add_vertex(v[0])

## A piece of planking. Boards run along the second number of "uv", which is in metres.
func _board(st: SurfaceTool, p: Array, uv: Array, n: Vector3) -> void:
	var order := [0, 1, 2, 0, 2, 3]
	if (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0: order.reverse()
	for i: int in order:
		st.set_uv(uv[i])
		st.set_color(Color(glow(p[i]), 0, 0))
		st.set_normal(n)
		st.add_vertex(p[i])

# --- Lanterns

func _hang_lamps() -> void:
	var per := lines.size() / 2
	for side in 2:
		var spots := []
		for k: int in [0, 4]:
			var line: Array = lines[side * per + k]
			var rail := _rail(line, _side(line) * -(HALF - 0.14))
			for i in range(1 if k == 0 else 0, rail.size() - 1, 2): spots.append([rail[i].lerp(rail[i + 1], 0.3), 0.25])
		for k in 3:
			var m: Vector2 = lines[side * per + 1 + k][1]
			spots.append([m, 0.22])
		for s: Array in spots:
			if to_trench(s[0]) < HALF: lamps[side].append(Vector3(s[0].x, top(s[0]) - s[1], s[0].y))

## How much lantern light reaches a place, kept with each corner of the walls and floor.
func glow(p: Vector3) -> float:
	var sum := 0.0
	for side: Array in lamps:
		for l: Vector3 in side: sum += pow(clampf(1.0 - p.distance_to(l) / LAMP_REACH, 0, 1), 1.6)
	return minf(sum, 1.0)

# --- Fire steps and duckboards

func _rail(line: Array, off: float) -> Array:
	var out := []
	for i in line.size():
		var a: Vector2 = (line[i] - line[maxi(i - 1, 0)]).normalized()
		var b: Vector2 = (line[mini(i + 1, line.size() - 1)] - line[i]).normalized()
		if i == 0: a = b
		if i == line.size() - 1: b = a
		var n := (a + b).orthogonal().normalized()
		out.append(line[i] + n * off / n.dot(b.orthogonal()))
	return out

func _along(rail: Array, every: float) -> Array:
	var out := []
	for i in rail.size() - 1:
		var parts := maxi(1, roundi(rail[i].distance_to(rail[i + 1]) / every))
		for j in parts: out.append(rail[i].lerp(rail[i + 1], float(j) / parts))
	out.append(rail[-1])
	return out

## A plank walkway between two rails, at some depth, with a front face going down.
func _deck(st: SurfaceTool, near: Array, far: Array, depth: float, drop: float, skip := []) -> void:
	var along := 0.0
	for i in near.size() - 1:
		for j in 6:
			var a: Vector2 = near[i].lerp(near[i + 1], j / 6.0)
			var b: Vector2 = near[i].lerp(near[i + 1], (j + 1) / 6.0)
			var c: Vector2 = far[i].lerp(far[i + 1], (j + 1) / 6.0)
			var d: Vector2 = far[i].lerp(far[i + 1], j / 6.0)
			var l := a.distance_to(b)
			along += l
			var blocked := false
			for s: Array in skip:
				for k in s.size() - 1:
					if ((a + c) / 2).distance_to(Geometry2D.get_closest_point_to_segment((a + c) / 2, s[k], s[k + 1])) < 1.7: blocked = true
			if blocked: continue
			var v := func(p: Vector2, down: float) -> Vector3: return Vector3(p.x, top(p) - depth - down, p.y)
			var w := a.distance_to(d)
			_board(st, [v.call(a, 0), v.call(b, 0), v.call(c, 0), v.call(d, 0)], [Vector2(0, along - l), Vector2(0, along), Vector2(w, along), Vector2(w, along - l)], Vector3.UP)
			var out := (a - d).normalized()
			_board(st, [v.call(a, 0), v.call(b, 0), v.call(b, drop), v.call(a, drop)], [Vector2(0, along - l), Vector2(0, along), Vector2(drop, along), Vector2(drop, along - l)], Vector3(out.x, 0, out.y))
			for end: Array in [[a, d, a - b], [b, c, b - a]]:
				_board(st, [v.call(end[0], 0), v.call(end[1], 0), v.call(end[1], drop), v.call(end[0], drop)], [Vector2(0, 0), Vector2(0, w), Vector2(drop, w), Vector2(drop, 0)], Vector3(end[2].x, 0, end[2].y).normalized())

func _side(line: Array) -> float:       # which way along the normal the enemy is
	var n: Vector2 = (line[1] - line[0]).orthogonal()
	return 1.0 if n.y * line[0].y < 0 else -1.0

func _steps(st: SurfaceTool) -> void:
	var per := lines.size() / 2
	for side in 2:
		var links: Array = lines.slice(side * per + 1, side * per + 4)
		for k: int in [0, 4]:
			var line: Array = lines[side * per + k]
			var e := _side(line)
			var skip := links if k == 4 else []
			_deck(st, _rail(line, e * 0.5), _rail(line, e * HALF), STEP, DEEP - STEP, skip)
			_deck(st, _rail(line, e * 0.05), _rail(line, e * 0.5), 0.78, DEEP - 0.78, skip)
			_deck(st, _rail(line, e * -0.2), _rail(line, e * -0.95), DEEP - 0.04, 0.05)
		for link: Array in links: _deck(st, _rail(link, -0.4), _rail(link, 0.4), DEEP - 0.045, 0.05)

# --- Sandbags, stakes, wire, tables

func _props() -> void:
	var s := Shaper.new()
	var posts := [[], []]
	var spawns := [[], []]
	var racks := [[], []]
	var mounts := []
	var cannons := [[], []]
	var signs := []
	var stumps := []
	var block := {wood = Shaper.new(), metal = Shaper.new(), dirt = Shaper.new()}      # plain shapes that stop bullets
	var per := lines.size() / 2
	var at3 := func(p: Vector2, up: float) -> Vector3: return Vector3(p.x, top(p) + up, p.y)
	for side in 2:
		s.at = Transform3D.IDENTITY
		for k: int in [0, 4]:
			var line: Array = lines[side * per + k]
			var e := _side(line)
			for row in 2:
				var spots := _along(_rail(line, e * (HALF + 0.24 + row * 0.03)), 0.5)
				for i in spots.size() - 1:
					var p: Vector2 = spots[i].lerp(spots[i + 1], 0.5 * row + 0.02)
					if to_trench(p) < HALF + 0.15: continue
					var way: Vector2 = spots[i + 1] - spots[i]
					s.lump(at3.call(p, 0.06 + row * 0.115), Vector3(0.52, 0.15, 0.3), -way.angle() + randf_range(-0.12, 0.12), BAG.darkened(randf() * 0.25))
			# What stops bullets is a simple low ridge, not every bag.
			var a := _along(_rail(line, e * (HALF + 0.12)), 1.2)
			var b := _along(_rail(line, e * (HALF + 0.38)), 1.2)
			for i in mini(a.size(), b.size()) - 1:
				if minf(to_trench(a[i]), to_trench(a[i + 1])) < HALF + 0.05: continue
				var q := [at3.call(a[i], -0.1), at3.call(a[i + 1], -0.1), at3.call(a[i + 1], 0.23), at3.call(a[i], 0.23),
					at3.call(b[i], -0.1), at3.call(b[i + 1], -0.1), at3.call(b[i + 1], 0.23), at3.call(b[i], 0.23)]
				for f: Array in [[0, 1, 2, 3], [4, 5, 6, 7], [3, 2, 6, 7], [0, 3, 7, 4], [1, 2, 6, 5]]:
					hard.dirt.append_array(PackedVector3Array([q[f[0]], q[f[1]], q[f[2]], q[f[0]], q[f[2]], q[f[3]]]))
			# Stakes holding up the walls.
			for w: float in [-1.0, 1.0]:
				for p: Vector2 in _along(_rail(line, w * (HALF - 0.05)), 1.6):
					if absf(to_trench(p) - (HALF - 0.05)) > 0.06: continue
					s.at = Transform3D(Basis(Vector3.UP, randf() * 0.2), at3.call(p, 0))
					s.box(Vector3(0, -0.6, 0), Vector3(0.09, 1.36, 0.09), TIMBER.darkened(randf() * 0.2), 0.01)
				s.at = Transform3D.IDENTITY
			if k == 0:
				for p: Vector2 in _along(_rail(line, e * 0.85), 2.4).slice(1, -1): posts[side].append(at3.call(p, -STEP))
			else:
				for p: Vector2 in _along(_rail(line, e * -0.4), 3.0).slice(1, -1): spawns[side].append(at3.call(p, -DEEP + 0.05))
				# Tables of spare guns against the back wall.
				for i: int in [1, 2, 4]:
					var m: Vector2 = line[i].lerp(line[i + 1], 0.5)
					var way: Vector2 = (line[i + 1] - line[i]).normalized()
					m += way.orthogonal() * e * -(HALF - 0.34)
					var turn := Basis(Vector3.UP, -way.angle())
					var base := Transform3D(turn, at3.call(m, -DEEP))
					s.at = base
					s.box(Vector3(0, 0.5, 0), Vector3(2.0, 0.05, 0.56), TIMBER.lightened(0.12), 0.01)
					for x: float in [-0.85, 0.85]:
						for z: float in [-0.22, 0.22]: s.box(Vector3(x, 0.23, z), Vector3(0.07, 0.5, 0.07), TIMBER, 0.008)
					s.box(Vector3(0.55, 0.14, 0), Vector3(0.5, 0.26, 0.34), Color(0.27, 0.31, 0.18), 0.015)     # ammo box
					s.box(Vector3(0.55, 0.28, 0), Vector3(0.53, 0.04, 0.37), Color(0.22, 0.26, 0.15), 0.01)
					s.at = Transform3D.IDENTITY
					block.wood.at = base
					block.wood.box(Vector3(0, 0.265, 0), Vector3(2.0, 0.52, 0.56), TIMBER)
					racks[side].append(base * Transform3D(Basis.IDENTITY, Vector3(0, 0.55, 0)))
		# Barbed wire in front of the front line, with gaps to run through.
		var front: Array = lines[side * per]
		var spots := _along(_rail(front, _side(front) * 3.6), 1.0)
		for i in range(2, spots.size() - 5, 9):
			var clear := true
			for j in 5:
				for c in craters:
					if spots[i + j].distance_to(Vector2(c.x, c.y)) < c.z + 0.3: clear = false
			if clear: _wire(s, spots.slice(i, i + 5))
		var turn_ := func(p: Vector2) -> Vector2: return p if side == 0 else -p
		var ahead := Vector3(0, 0, -1 if side == 0 else 1)
		# The machine-gun nest.
		var a: Vector2 = front[NEST]
		var b: Vector2 = front[NEST + 1]
		var n := (b - a).orthogonal().normalized() * _side(front)
		var nest: Vector2 = a.lerp(b, 0.5) + n * (HALF + 0.2)
		var facing := Basis.looking_at(Vector3(n.x, 0, n.y))
		mounts.append(Transform3D(facing, at3.call(nest, 0.46)))
		s.at = Transform3D(facing, at3.call(nest, 0))
		for leg: Vector3 in [Vector3(-0.22, 0.2, -0.16), Vector3(0.22, 0.2, -0.16), Vector3(0, 0.2, 0.2)]:
			var foot := Transform3D(Basis(Quaternion(Vector3.UP, (Vector3(0, 0.42, 0) - leg * Vector3(1.6, 0, 1.6)).normalized())), leg * Vector3(0.8, 1, 0.8))
			s.at = Transform3D(facing, at3.call(nest, 0)) * foot
			s.box(Vector3(0, 0.02, 0), Vector3(0.03, 0.5, 0.03), STEEL, 0.004)
		for x: float in [-0.95, -0.55, 0.55, 0.95]:
			s.at = Transform3D(facing, at3.call(nest + Vector2(facing.x.x, facing.x.z) * x, 0))
			s.lump(Vector3(0, 0.29, -0.05), Vector3(0.46, 0.17, 0.32), randf() * 0.3, BAG.darkened(randf() * 0.2))
			block.dirt.at = s.at
			block.dirt.box(Vector3(0, 0.29, -0.05), Vector3(0.42, 0.18, 0.3), BAG)
		posts[side] = posts[side].filter(func(p: Vector3) -> bool: return Vector2(p.x, p.z).distance_to(nest) > 1.5)
		for link: Array in lines.slice(side * per + 1, side * per + 4): _dugout(s, block.wood, link)
		for l: Vector3 in lamps[side]:
			s.at = Transform3D(Basis.IDENTITY, l)
			s.box(Vector3(0, -0.055, 0), Vector3(0.085, 0.02, 0.085), STEEL, 0.004)
			s.box(Vector3(0, 0.055, 0), Vector3(0.095, 0.02, 0.095), STEEL, 0.004)
			s.box(Vector3(0, 0.09, 0), Vector3(0.03, 0.05, 0.03), STEEL, 0.004)
			for x: float in [-0.036, 0.036]:
				for z: float in [-0.036, 0.036]: s.box(Vector3(x, 0, z), Vector3(0.01, 0.1, 0.01), STEEL, 0.001)
			s.box(Vector3.ZERO, Vector3(0.05, 0.085, 0.05), Color(1, 0.86, 0.5), 0.004)
		for c: Vector2 in CANNONS:
			var p: Vector2 = turn_.call(c)
			cannons[side].append(_cannon(s, block.metal, Transform3D(Basis.looking_at(ahead), at3.call(p, 0))))
		for i in 9:
			var p: Vector2 = turn_.call(GRAVES + Vector2((i % 5) * 1.25 + randf() * 0.2, (i / 5) * 1.6))
			s.at = Transform3D(Basis(Vector3.UP, randf_range(-0.2, 0.2)) * Basis(Vector3.BACK, randf_range(-0.12, 0.12)), at3.call(p, 0))
			s.box(Vector3(0, 0.36, 0), Vector3(0.07, 0.8, 0.05), TIMBER.lightened(0.1), 0.006)
			s.box(Vector3(0, 0.55, 0), Vector3(0.42, 0.07, 0.045), TIMBER.lightened(0.1), 0.006)
			s.lump(Vector3(0, 0, 0.55 * -ahead.z), Vector3(0.5, 0.22, 1.0), 0, Color(0.2, 0.14, 0.09))
		for c: Vector2 in STUMPS:
			var p: Vector2 = turn_.call(c)
			stumps.append(_stump(s, at3.call(p, 0)))
		var links: Array = lines.slice(side * per + 1, side * per + 4)
		for i in 3:     # where the links leave the back trench
			var p: Vector2 = links[i][2].lerp(links[i][1], 0.3)
			var way2: Vector2 = (links[i][1] - links[i][2]).normalized()
			p += way2.orthogonal() * (HALF - 0.05)
			signs.append(_board_sign(s, Transform3D(Basis.looking_at(Vector3(way2.x, 0, way2.y)), at3.call(p, 0)), ["TO THE FRONT", "KEEP YOUR HEAD DOWN", "MIND THE MUD"][i]))
	_tank(s, block.metal, Transform3D(Basis.looking_at(Vector3(TANK_WAY.x, 0, TANK_WAY.y)) * Basis(Vector3.BACK, 0.07) * Basis(Vector3.RIGHT, 0.06), at3.call(Vector2.ZERO, -0.12)))
	s.at = Transform3D.IDENTITY
	for what: String in block: hard[what].append_array(block[what].st.commit().get_faces())
	s.done_in_squares("res://assets/TrenchProps.res", 15.0, 1.0)

	# Trees and tufts that would float over a trench or crater go.
	var old := (load("res://assets/PlainsPictures.res") as Mesh).surface_get_arrays(0)
	var keep := PackedInt32Array()
	var gone := {}
	var index: PackedInt32Array = old[Mesh.ARRAY_INDEX]
	for i in range(0, index.size(), 3):
		var v: Vector3 = old[Mesh.ARRAY_VERTEX][index[i]]
		var p := Vector2(v.x, v.z)
		var tall: bool = maxf(old[Mesh.ARRAY_TEX_UV2][index[i]].y, maxf(old[Mesh.ARRAY_TEX_UV2][index[i + 1]].y, old[Mesh.ARRAY_TEX_UV2][index[i + 2]].y)) > 5.0
		var bad := to_trench(p) < HALF + (0.7 if tall else 0.35) or (not tall and absf(p.y) < 6.0 and absf(p.x) < 28.0)
		for c in craters: bad = bad or p.distance_to(Vector2(c.x, c.y)) < c.z + 0.2
		for c: Vector2 in CANNONS + [GRAVES + Vector2(2.5, 1)]: bad = bad or minf(p.distance_to(c), p.distance_to(-c)) < 2.6
		if tall: bad = bad or p.length() < 4.0
		if bad: gone[p.snappedf(0.1)] = tall
		else: keep.append_array(index.slice(i, i + 3))
	old[Mesh.ARRAY_INDEX] = keep
	var pictures := ArrayMesh.new()
	pictures.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, old)
	ResourceSaver.save(pictures, "res://assets/TrenchPictures.res", ResourceSaver.FLAG_COMPRESS)
	var trunks := []
	for t: Array in load("res://assets/Land.res").get_meta("trunks"):
		if not gone.get(Vector2(t[0].x, t[0].z).snappedf(0.1), false): trunks.append(t)
	print("trees left: ", trunks.size(), " of ", load("res://assets/Land.res").get_meta("trunks").size())

	# Where bots can walk.
	for what: String in hard: walk.add_faces(hard[what], Transform3D.IDENTITY)
	trunks.append_array(stumps)
	for n: String in ["Solid_Stones", "Solid_Sign"]:
		walk.add_faces((load("res://assets/%s.res" % n) as Mesh).get_faces(), Transform3D(Basis.IDENTITY, Land.STONES))
	for t: Array in trunks:
		var c := CylinderMesh.new()
		c.top_radius = t[1]; c.bottom_radius = t[1]; c.height = t[2]; c.radial_segments = 8
		walk.add_faces(c.get_faces(), Transform3D(Basis.IDENTITY, t[0]))
	var nav := NavigationMesh.new()
	nav.cell_size = 0.15
	nav.cell_height = 0.1
	nav.agent_radius = 0.3
	nav.agent_height = 1.0
	nav.agent_max_climb = 0.6
	nav.agent_max_slope = 50
	nav.filter_baking_aabb = AABB(Vector3(-36, -10, -34), Vector3(72, 20, 68))
	NavigationServer3D.bake_from_source_geometry_data(nav, walk)
	print("walkable polygons: ", nav.get_polygon_count())
	ResourceSaver.save(nav, "res://assets/Walkable.res")

	var solid := {}
	for what: String in hard:
		solid[what] = ConcavePolygonShape3D.new()
		solid[what].set_faces(hard[what])
	# Three flags to fight over: one in each front trench and one at the tank.
	var line: Array = lines[0]
	var mid: Vector2 = line[5].lerp(line[6], 0.5)
	var flags := [at3.call(mid + Vector2(0, HALF + 0.35), 0.0), at3.call(Vector2(1.9, -1.4), 0.0), at3.call(-mid - Vector2(0, HALF + 0.35), 0.0)]
	var goals := [at3.call(mid, -DEEP), at3.call(Vector2(1.9, -1.4), 0.0), at3.call(-mid, -DEEP)]
	var homes := [at3.call(Vector2(2, 22), 0.0), at3.call(Vector2(-2, -22), 0.0)]
	var out := Resource.new()
	out.set_meta("trenches", {trunks = trunks, posts = posts, spawns = spawns, racks = racks, solid = solid, mounts = mounts, cannons = cannons,
		signs = signs, lamps = lamps[0] + lamps[1], flags = flags, goals = goals, homes = homes})
	ResourceSaver.save(out, "res://assets/Trenches.res", ResourceSaver.FLAG_COMPRESS)

## A log roof with sacks and earth on it, over the bend in a link.
func _dugout(s: Shaper, block: Shaper, link: Array) -> void:
	for part in 2:
		var way: Vector2 = (link[part * 2] - link[1]).normalized()
		var n := way.orthogonal()
		for i in 8:
			var p: Vector2 = link[1] + way * (0.1 + i * 0.235)
			var h := maxf(top(p), maxf(top(p + n * 1.4), top(p - n * 1.4))) + 0.09
			var spot := Transform3D(Basis.looking_at(Vector3(n.x, 0, n.y)), Vector3(p.x, h, p.y))
			s.at = spot
			s.spin([Vector2(-1.65, 0), Vector2(-1.65, 0.115), Vector2(1.65, 0.115), Vector2(1.65, 0)], 0, TIMBER.lightened(randf() * 0.12), 7)
			if i % 2 == 0: s.lump(Vector3(0, 0.14, randf_range(-0.7, 0.7)), Vector3(0.75, 0.2, 1.5), randf_range(-0.3, 0.3), Color(0.23, 0.16, 0.1).lightened(randf() * 0.06))
			if i == 7:
				for x in 5: s.lump(Vector3(0, 0.17, -1.1 + x * 0.55), Vector3(0.3, 0.16, 0.54), 0, BAG.darkened(randf() * 0.25))
			block.at = spot
			block.box(Vector3(0, 0.03, 0), Vector3(0.24, 0.26, 3.3), TIMBER)
		# Props holding it up.
		for x: float in [-1.0, 1.0]:
			var p: Vector2 = link[1] + way * 1.75 + n * x * (HALF - 0.08)
			s.at = Transform3D(Basis.IDENTITY, Vector3(p.x, top(p), p.y))
			s.box(Vector3(0, -0.6, 0), Vector3(0.13, 1.3, 0.13), TIMBER, 0.012)

func _cannon(s: Shaper, block: Shaper, spot: Transform3D) -> Transform3D:
	var tube := spot * Transform3D(Basis(Vector3.RIGHT, 0.42), Vector3(0, 0.82, 0))
	s.at = tube
	s.spin([Vector2(-0.55, 0), Vector2(-0.55, 0.13), Vector2(-0.2, 0.13), Vector2(-0.18, 0.1), Vector2(0.5, 0.09), Vector2(1.55, 0.066), Vector2(1.57, 0.085), Vector2(1.68, 0.085), Vector2(1.68, 0.05), Vector2(1.2, 0.045)], 0, HULL, 14)
	s.box(Vector3(0, -0.14, -0.1), Vector3(0.18, 0.12, 1.1), HULL.darkened(0.2), 0.01)
	s.at = spot
	s.plate([Vector2(0.28, 0.35), Vector2(0.38, 0.35), Vector2(0.2, 1.35), Vector2(0.12, 1.35)], 1.25, HULL, 0.01)
	for x: float in [-0.13, 0.13]:
		s.at = spot * Transform3D(Basis(Vector3.UP, x * 1.2), Vector3(x, 0, 0))
		s.plate([Vector2(0.2, 0.42), Vector2(0.2, 0.62), Vector2(-1.9, 0.12), Vector2(-1.95, -0.05)], 0.1, HULL.darkened(0.1), 0.01)
	for x: float in [-0.72, 0.72]:
		s.at = spot * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(x, 0.48, 0))
		s.spin([Vector2(-0.05, 0.4), Vector2(-0.05, 0.5), Vector2(0.05, 0.5), Vector2(0.05, 0.4), Vector2(-0.05, 0.4)], 0, TIMBER, 18)
		s.spin([Vector2(-0.09, 0), Vector2(-0.09, 0.08), Vector2(0.09, 0.08), Vector2(0.09, 0)], 0, STEEL, 10)
		for i in 5:
			s.at = spot * Transform3D(Basis(Vector3.RIGHT, PI * i / 5), Vector3(x, 0.48, 0))
			s.box(Vector3.ZERO, Vector3(0.04, 0.84, 0.05), TIMBER, 0.006)
	block.at = spot
	block.box(Vector3(0, 0.55, 0.1), Vector3(1.55, 1.1, 1.0), HULL)
	return tube * Transform3D(Basis.IDENTITY, Vector3(0, 0, -1.7))

func _stump(s: Shaper, foot: Vector3) -> Array:
	var tall := randf_range(1.5, 2.6)
	var bark := Color(0.17, 0.14, 0.12)
	s.at = Transform3D(Basis(Vector3.RIGHT, PI / 2) * Basis(Vector3.BACK, randf() * TAU), foot)
	s.spin([Vector2(-0.2, 0.36), Vector2(0.15, 0.25), Vector2(tall * 0.6, 0.18), Vector2(tall, 0.15), Vector2(tall - 0.1, 0)], 0, bark, 9)
	for i in 6:     # splinters where the shell took the top off
		s.at = Transform3D(Basis(Vector3.UP, i * 1.05), foot + Vector3(0, tall, 0))
		s.plate([Vector2(0.05, -0.15), Vector2(0.15, -0.15), Vector2(0.13, randf_range(0.15, 0.5))], 0.07, Color(0.42, 0.32, 0.2) if i % 2 else bark, 0.004)
	for i in 2:
		s.at = Transform3D(Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, 0.7), foot + Vector3(0, tall * (0.5 + 0.25 * i), 0))
		s.spin([Vector2(0.05, 0.08), Vector2(randf_range(0.5, 0.9), 0.04), Vector2(1.0, 0.0)], 0, bark, 6)
	return [foot + Vector3(0, tall / 2 - 0.1, 0), 0.24, tall + 0.2]

func _board_sign(s: Shaper, spot: Transform3D, text: String) -> Array:
	s.at = spot
	s.box(Vector3(0, 0.1, 0), Vector3(0.06, 1.0, 0.05), TIMBER, 0.006)
	s.box(Vector3(0, 0.42, 0.03), Vector3(0.92, 0.24, 0.03), Color(0.5, 0.4, 0.27), 0.008)
	return [spot * Transform3D(Basis.IDENTITY, Vector3(0, 0.42, 0.052)), text]

func _tank(s: Shaper, block: Shaper, spot: Transform3D) -> void:
	var side := [Vector2(-2.3, 0.4), Vector2(-1.8, 0.02), Vector2(1.1, 0.0), Vector2(2.15, 0.75), Vector2(2.3, 1.02), Vector2(1.85, 1.5), Vector2(-0.6, 1.42), Vector2(-2.2, 0.85)]
	var belly := [Vector2(-1.9, 0.45), Vector2(-1.6, 0.22), Vector2(1.0, 0.2), Vector2(1.75, 0.8), Vector2(1.6, 1.28), Vector2(-0.6, 1.3), Vector2(-1.9, 0.9)]
	var cab := [Vector2(0.75, 1.2), Vector2(1.5, 1.2), Vector2(1.42, 1.72), Vector2(0.8, 1.72)]
	s.at = spot
	s.plate(belly, 1.35, HULL, 0.02)
	s.plate(cab, 1.0, HULL.lightened(0.04), 0.02)
	for x: float in [-0.25, 0.25]: s.box(Vector3(x, 1.52, -1.47), Vector3(0.24, 0.07, 0.03), Color(0.03, 0.03, 0.03), 0.004)
	s.spin([Vector2(-1.2, 0.0), Vector2(-1.2, 0.07), Vector2(0.4, 0.07), Vector2(0.4, 0.0)], 1.45, RUST, 8, 0.35)       # exhaust
	for x: float in [-0.88, 0.88]:
		s.at = spot
		s.plate(side, 0.4, HULL.darkened(0.08), 0.02, x)
		# Track plates all the way round.
		for i in side.size():
			var a: Vector2 = side[i]
			var b: Vector2 = side[(i + 1) % side.size()]
			var many := maxi(1, int(a.distance_to(b) / 0.21))
			for k in many:
				if x > 0 and i == 5 and k > 3 and k < 9: continue      # a broken stretch
				var p := a.lerp(b, (k + 0.5) / many)
				s.at = spot * Transform3D(Basis(Vector3.RIGHT, (b - a).angle()), Vector3(x, p.y, -p.x))
				s.box(Vector3(0, -0.015, 0), Vector3(0.46, 0.06, 0.17), RUST.lerp(STEEL, randf() * 0.7).darkened(0.25), 0.012)
		s.at = spot
		for i in 9: s.spin([Vector2(-1.35 + i * 0.28, 0), Vector2(-1.35 + i * 0.28, 0.03), Vector2(-1.33 + i * 0.28, 0.03)], 0.95, RUST, 6, x * 1.24)
		# The gun turret on each side.
		var u := signf(x)
		s.plate([Vector2(-0.75, 0.42), Vector2(0.55, 0.42), Vector2(0.8, 0.62), Vector2(0.8, 1.05), Vector2(0.5, 1.15), Vector2(-0.75, 1.15)], 0.5, HULL.lightened(0.05), 0.03, x + u * 0.42)
		s.at = spot * Transform3D(Basis(Vector3.UP, -u * 0.25) * Basis(Vector3.RIGHT, -0.08 if u > 0 else 0.1), Vector3(x + u * 0.42, 0.8, -0.75))
		s.spin([Vector2(-0.1, 0.14), Vector2(0.1, 0.13), Vector2(0.12, 0.06), Vector2(0.95, 0.05), Vector2(0.96, 0.065), Vector2(1.05, 0.065), Vector2(1.05, 0.0)], 0, STEEL.darkened(0.2), 12)
		block.at = spot
		block.plate(side, 0.46, HULL, 0.001, x)
		block.box(Vector3(x + u * 0.42, 0.78, -0.02), Vector3(0.5, 0.74, 1.5), HULL)
	s.at = spot
	s.lump(Vector3(-0.1, 1.28, 0.75), Vector3(0.8, 0.1, 0.7), 0.4, Color(0.05, 0.045, 0.04))       # where it was hit
	block.at = spot
	block.plate(belly, 1.4, HULL, 0.001)
	block.plate(cab, 1.0, HULL, 0.001)

func _wire(s: Shaper, spots: Array) -> void:
	for p: Vector2 in [spots[0], spots[2], spots[4]]:
		for lean: float in [-0.5, 0.5]:
			s.at = Transform3D(Basis(Vector3.UP, randf() * 0.5) * Basis(Vector3.RIGHT, lean), Vector3(p.x, top(p) + 0.3, p.y))
			s.box(Vector3.ZERO, Vector3(0.05, 0.95, 0.05), TIMBER, 0.006)
	s.at = Transform3D.IDENTITY
	var before := []
	var turns := 14
	for i in turns * 9 + 1:
		var t := float(i) / (turns * 9)
		var k := mini(int(t * 4), 3)
		var a: Vector2 = spots[k].lerp(spots[k + 1], t * 4 - k)
		var n: Vector2 = (spots[k + 1] - spots[k]).normalized().orthogonal()
		var u := Vector2.from_angle(i * TAU / 9)
		var r := 0.27 + 0.04 * sin(i * 1.7)
		var out := Vector3(n.x * u.x, u.y, n.y * u.x)
		var m := Vector3(a.x, top(a) + 0.32, a.y) + out * r
		var w := Vector3(n.y, 0, -n.x) * 0.009
		var now := [m - w, m + w, m - out * 0.009, m + out * 0.009, out]
		if before:
			for f in [1.0, -1.0]:
				s.quad(before[0], now[0], now[1], before[1], out * f, WIRE)
			if i % 3 == 0: s.quad(m + Vector3(-0.004, -0.03, 0), m + Vector3(0.004, -0.03, 0), m + Vector3(0.012, 0.03, 0.01), m + Vector3(0.004, 0.03, 0.01), Vector3.BACK, WIRE.lightened(0.2))       # barbs
		before = now
	var box := BoxMesh.new()        # bots go round it
	box.size = Vector3(0.6, 1.0, 0.6)
	for i in 17:
		var p: Vector2 = spots[i / 4].lerp(spots[mini(i / 4 + 1, 4)], (i % 4) / 4.0)
		walk.add_faces(box.get_faces(), Transform3D(Basis.IDENTITY, Vector3(p.x, top(p) + 0.4, p.y)))
