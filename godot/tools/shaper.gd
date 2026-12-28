extends RefCounted
## Builds detailed low-poly shapes. Side views are drawn as (forward, up) points; forward becomes -z.

var st := SurfaceTool.new()
var at := Transform3D.IDENTITY

func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

## n only has to point roughly outward.
func tri(a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color, smooth := []) -> void:
	var face := (b - a).cross(c - a)
	if face.length() < 1e-10: return
	var flip := face.dot(n) > 0.0
	var flat := face.normalized() * (1.0 if flip else -1.0)
	for i: int in ([0, 2, 1] if flip else [0, 1, 2]):
		st.set_color(color)
		st.set_normal((at.basis * (smooth[i] if smooth else flat)).normalized())
		st.add_vertex(at * [a, b, c][i])

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, color: Color, smooth := []) -> void:
	tri(a, b, c, n, color, [smooth[0], smooth[1], smooth[2]] if smooth else [])
	tri(a, c, d, n, color, [smooth[0], smooth[2], smooth[3]] if smooth else [])

## A side view given thickness, with worn, lighter edges.
func plate(points: Array, width: float, color: Color, bevel := 0.003, x := 0.0) -> void:
	var p := PackedVector2Array(points)
	if Geometry2D.is_polygon_clockwise(p): p.reverse()
	var n := p.size()
	var inner := PackedVector2Array()
	for i in n:
		var e0 := (p[i] - p[i - 1]).normalized()
		var e1 := (p[(i + 1) % n] - p[i]).normalized()
		var inward := (e0.rotated(PI / 2) + e1.rotated(PI / 2)).normalized()
		inner.append(p[i] + inward * bevel / maxf(0.5, inward.dot(e1.rotated(PI / 2))))
	var h := width / 2.0
	var v := func(q: Vector2, side: float) -> Vector3: return Vector3(x + side, q.y, -q.x)
	var faces := Geometry2D.triangulate_polygon(inner)
	var edge := color.lightened(0.12)
	for i in range(0, faces.size(), 3):
		for s: float in [-h, h]:
			tri(v.call(inner[faces[i]], s), v.call(inner[faces[i + 1]], s), v.call(inner[faces[i + 2]], s), Vector3(s, 0, 0), color)
	for i in n:
		var j := (i + 1) % n
		var out := (p[j] - p[i]).normalized().rotated(-PI / 2)
		var o := Vector3(0, out.y, -out.x)
		quad(v.call(p[i], -h + bevel), v.call(p[j], -h + bevel), v.call(p[j], h - bevel), v.call(p[i], h - bevel), o, color)
		for s: float in [-1.0, 1.0]:
			quad(v.call(p[i], s * (h - bevel)), v.call(p[j], s * (h - bevel)), v.call(inner[j], s * h), v.call(inner[i], s * h), o + Vector3(s, 0, 0), edge)

func box(middle: Vector3, size: Vector3, color: Color, bevel := 0.002) -> void:
	var f := -middle.z
	var a := size.z / 2.0
	var b := size.y / 2.0
	plate([Vector2(f - a, middle.y - b), Vector2(f + a, middle.y - b), Vector2(f + a, middle.y + b), Vector2(f - a, middle.y + b)],
		size.x, color, minf(bevel, minf(size.x, minf(size.y, size.z)) * 0.3), middle.x)

## Spins (forward, radius) points around a line running forward.
func spin(profile: Array, y: float, color: Color, sides := 14, x := 0.0) -> void:
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		var slope := (b - a).normalized()
		for s in sides:
			var u := Vector2.from_angle(TAU * s / sides)
			var w := Vector2.from_angle(TAU * (s + 1) / sides)
			var nu := Vector3(u.x * slope.x, u.y * slope.x, slope.y)
			var nw := Vector3(w.x * slope.x, w.y * slope.x, slope.y)
			if slope.x < 0.0:
				nu = -nu; nw = -nw     # an inside surface
			var c := Vector3(x, y, 0)
			quad(c + Vector3(u.x * a.y, u.y * a.y, -a.x), c + Vector3(w.x * a.y, w.y * a.y, -a.x),
				c + Vector3(w.x * b.y, w.y * b.y, -b.x), c + Vector3(u.x * b.y, u.y * b.y, -b.x), (nu + nw) / 2.0, color, [nu, nw, nw, nu])

## A soft, squashed lump such as a sandbag.
func lump(middle: Vector3, size: Vector3, yaw: float, color: Color) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var ball := func(i: int, j: int) -> Vector3:
		var t := PI * i / 4.0
		var p := TAU * j / 8.0
		var q := Vector3(sin(t) * cos(p), cos(t), sin(t) * sin(p))
		return Vector3(signf(q.x) * pow(absf(q.x), 0.55), signf(q.y) * pow(absf(q.y), 0.7), signf(q.z) * pow(absf(q.z), 0.55))
	for i in 4:
		for j in 8:
			var c := [ball.call(i, j), ball.call(i, j + 1), ball.call(i + 1, j + 1), ball.call(i + 1, j)]
			var p := c.map(func(q: Vector3) -> Vector3: return middle + turn * (q * size / 2.0))
			var m := c.map(func(q: Vector3) -> Vector3: return (turn * (q / size)).normalized())
			quad(p[0], p[1], p[2], p[3], (m[0] + m[1] + m[2] + m[3]), color, m)

## Adds simpler versions for when it's far away.
static func with_lods(mesh: ArrayMesh) -> ArrayMesh:
	var maker := ImporterMesh.from_mesh(mesh)
	maker.generate_lods(60, 25, [])
	var made := maker.get_mesh()
	return made

## Splits what's been built into squares, so only the ones in view are drawn.
func done_in_squares(path: String, size: float, roughness := 0.5) -> void:
	var a := st.commit_to_arrays()
	var squares := {}
	for i in range(0, a[Mesh.ARRAY_VERTEX].size(), 3):
		var m: Vector3 = (a[Mesh.ARRAY_VERTEX][i] + a[Mesh.ARRAY_VERTEX][i + 1] + a[Mesh.ARRAY_VERTEX][i + 2]) / 3.0
		var key := Vector2i(roundi(m.x / size), roundi(m.z / size))
		if not squares.has(key):
			squares[key] = SurfaceTool.new()
			squares[key].begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 3:
			squares[key].set_color(a[Mesh.ARRAY_COLOR][i + k])
			squares[key].set_normal(a[Mesh.ARRAY_NORMAL][i + k])
			squares[key].add_vertex(a[Mesh.ARRAY_VERTEX][i + k])
	var meshes: Array[ArrayMesh] = []
	var count := 0
	for key: Vector2i in squares:
		squares[key].index()
		var mesh := with_lods(squares[key].commit())
		mesh.surface_set_material(0, _paint(roughness))
		count += mesh.surface_get_array_index_len(0) / 3
		meshes.append(mesh)
	var out := Resource.new()
	out.set_meta("meshes", meshes)
	ResourceSaver.save(out, path, ResourceSaver.FLAG_COMPRESS)
	print(path.get_file(), " triangles ", count, " in ", meshes.size(), " pieces")

func _paint(roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = roughness
	return m

func done(path: String, roughness := 0.5) -> ArrayMesh:
	st.index()
	var mesh := with_lods(st.commit())
	mesh.surface_set_material(0, _paint(roughness))
	ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	print(path.get_file(), " triangles ", mesh.surface_get_array_index_len(0) / 3)
	return mesh
