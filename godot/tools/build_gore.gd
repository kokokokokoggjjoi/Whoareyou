extends SceneTree
## Makes the ape's loose pieces, the insides, and teaches the ape model where blood goes.
## Run after build_assets.gd:  godot --headless --path . --script tools/build_gore.gd

const Shaper := preload("res://tools/shaper.gd")
const MEAT := Color(0.5, 0.05, 0.05)
const RAW := Color(0.66, 0.13, 0.1)
const DEEP := Color(0.24, 0.01, 0.015)
const FAT := Color(0.86, 0.66, 0.42)
const BONE := Color(0.88, 0.82, 0.68)
const WET := "shader_type spatial;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float n = texture(noise, at.xy * 6.0 + at.zz * 4.0).g;
	float f = texture(noise, at.zy * 14.0 - at.xx * 9.0).b;
	vec3 c = COLOR.rgb * COLOR.rgb;      // near enough to turning it linear
	float pale = smoothstep(0.35, 0.6, c.g);
	c *= 0.55 + 0.9 * n;
	c = mix(c, vec3(0.2, 0.004, 0.006), smoothstep(0.55, 0.7, f) * mix(0.5, 0.75, pale));
	ALBEDO = c;
	ROUGHNESS = 0.16 + 0.35 * f;
	SPECULAR = 0.6;
}"

var rng := RandomNumberGenerator.new()
var st: SurfaceTool
var wet := ShaderMaterial.new()

func begin(s: int) -> void:
	rng.seed = s
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)

func done(material: Material = wet) -> ArrayMesh:
	st.generate_normals()
	st.index()
	var m := Shaper.with_lods(st.commit())
	m.surface_set_material(0, material)
	return m

func face(points: Array, colors: Array) -> void:
	for i in points.size():
		st.set_color(colors[i])
		st.add_vertex(points[i])

## A lumpy ball. "paint" gets a direction and gives a colour.
func ball(middle: Vector3, size: Vector3, rough: float, paint: Callable, rows := 7, sides := 10) -> void:
	var p := []
	for i in rows + 1:
		var line := []
		for j in sides:
			var a := PI * i / rows
			var b := TAU * j / sides
			line.append(Vector3(sin(a) * cos(b), cos(a), sin(a) * sin(b)))
		var k := rng.randf_range(1 - rough, 1 + rough)
		for j in sides:
			if i > 0 and i < rows: k = rng.randf_range(1 - rough, 1 + rough)
			line[j] = [middle + line[j] * k * size / 2.0, paint.call(line[j])]
		p.append(line)
	for i in rows:
		for j in sides:
			var a: Array = p[i][j]; var b: Array = p[i][(j + 1) % sides]; var c: Array = p[i + 1][(j + 1) % sides]; var d: Array = p[i + 1][j]
			if i > 0: face([a[0], b[0], c[0]], [a[1], b[1], c[1]])
			if i < rows - 1: face([a[0], c[0], d[0]], [a[1], c[1], d[1]])

## A pipe along some points, each with its own thickness and colour.
func tube(points: Array, thick: Array, colors: Array, sides := 7, ragged := 0.0) -> void:
	var rings := []
	var side := Vector3.ZERO
	for i in points.size():
		var way: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		side = (side if side != Vector3.ZERO else way.cross(Vector3(0.3, 0.9, 0.2))).slide(way).normalized()
		var ring := []
		for j in sides:
			var q := side.rotated(way, TAU * j / sides)
			var end := way * rng.randf_range(-ragged, ragged) if i == points.size() - 1 else Vector3.ZERO
			ring.append(points[i] + q * thick[i] + end)
		rings.append(ring)
	for i in points.size() - 1:
		for j in sides:
			var k := (j + 1) % sides
			face([rings[i][j], rings[i + 1][j], rings[i + 1][k]], [colors[i], colors[i + 1], colors[i + 1]])
			face([rings[i][j], rings[i + 1][k], rings[i][k]], [colors[i], colors[i + 1], colors[i]])
	for i: int in [0, points.size() - 1]:
		var middle := Vector3.ZERO
		for q: Vector3 in rings[i]: middle += q / sides
		for j in sides:
			var a: Vector3 = rings[i][j]; var b: Vector3 = rings[i][(j + 1) % sides]
			face([middle, a, b] if i == 0 else [middle, b, a], [DEEP, colors[i], colors[i]])

## Where something came off. The bone sticks out along +y.
func stump() -> ArrayMesh:
	begin(11)
	var sides := 18
	var rings := []     # torn skin, fat, muscle, and down to the bone
	for r: Array in [[0.05, -0.035, MEAT, 0.004], [0.069, -0.004, DEEP, 0.004], [0.066, 0.014, RAW, 0.012], [0.052, 0.006, FAT, 0.003], [0.047, 0.012, MEAT, 0.004], [0.03, 0.019, RAW, 0.005], [0.017, 0.008, DEEP, 0.002]]:
		var ring := []
		for j in sides:
			var a := TAU * j / sides
			ring.append(Vector3(cos(a) * (r[0] + rng.randf_range(-r[3], r[3]) * 0.6), r[1] + rng.randf_range(-r[3], r[3]), sin(a) * (r[0] + rng.randf_range(-r[3], r[3]) * 0.6)))
		rings.append([ring, r[2]])
	for i in rings.size() - 1:
		for j in sides:
			var k := (j + 1) % sides
			var a: Array = rings[i][0]; var b: Array = rings[i + 1][0]
			var c: Color = rings[i][1]; var d: Color = rings[i + 1][1]
			face([a[j], a[k], b[k]], [c, c, d])
			face([a[j], b[k], b[j]], [c, d, d])
	tube([Vector3(0, -0.01, 0), Vector3(0.001, 0.03, 0), Vector3(0.003, 0.05, 0.001)], [0.017, 0.015, 0.017], [BONE, BONE, BONE], 8, 0.01)
	for i in 5:         # sinews and pipes hanging out
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var long := rng.randf_range(0.02, 0.05)
		tube([out * 0.032, out * 0.036 + Vector3.UP * (0.012 + long * 0.5), out * (0.045 + long * 0.4) + Vector3.UP * (0.01 + long * 0.55)], [0.005, 0.004, 0.0025], [MEAT, RAW, FAT if i % 2 else DEEP], 5)
	return done()

func lump(s: int, size: Vector3) -> ArrayMesh:
	begin(s)
	var fat := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
	ball(Vector3.ZERO, size, 0.24, func(d: Vector3) -> Color:
		return FAT.lerp(RAW, 0.3) if d.dot(fat) > 0.72 else RAW if rng.randf() < 0.35 else MEAT if rng.randf() < 0.7 else DEEP, 6, 9)
	for i in 3:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6), rng.randf_range(-1, 1)).normalized()
		var start := d * size * 0.4
		tube([start, start + d * 0.18, start + d * 0.3 + Vector3.DOWN * 0.12], [0.07, 0.05, 0.02], [MEAT, RAW, DEEP], 5)
	return done()

func bone() -> ArrayMesh:
	begin(21)
	tube([Vector3(0, 0, -0.5), Vector3(0, 0.01, -0.3), Vector3(0.01, 0, 0.1), Vector3(0, 0, 0.42)], [0.085, 0.06, 0.055, 0.07], [BONE, BONE, BONE, BONE.lerp(RAW, 0.6)], 8, 0.14)
	for x: float in [-0.07, 0.07]: ball(Vector3(x, 0, -0.52), Vector3(0.18, 0.17, 0.17), 0.05, func(_d: Vector3) -> Color: return BONE, 5, 8)
	ball(Vector3(0.02, 0.01, 0.2), Vector3(0.2, 0.18, 0.34), 0.25, func(_d: Vector3) -> Color: return MEAT if rng.randf() < 0.6 else RAW, 5, 8)
	return done()

func ribs() -> ArrayMesh:
	begin(31)
	for i in 5: ball(Vector3(0, 0, (i - 2) * 0.17), Vector3(0.17, 0.17, 0.14), 0.12, func(d: Vector3) -> Color: return BONE if d.y > -0.2 else RAW, 5, 7)
	for i in 4:
		for x: float in [-1.0, 1.0]:
			if i == 1 and x > 0: continue        # one got lost
			var z := (i - 1.5) * 0.19
			var points := []; var thick := []; var colors := []
			var most := rng.randi_range(4, 6)
			for k in most:
				var a := k / 5.0 * 2.3
				points.append(Vector3(x * sin(a) * 0.42, -0.36 * (1.0 - cos(a)), z + k * 0.02))
				thick.append(0.036 - k * 0.002)
				colors.append(BONE if k > 1 else BONE.lerp(RAW, 0.5))
			tube(points, thick, colors, 6, 0.03)
	for i in 3:         # meat still between them
		var x := -1.0 if i % 2 == 0 else 1.0
		ball(Vector3(x * 0.27, -0.11, (i - 1) * 0.2), Vector3(0.24, 0.1, 0.24), 0.2, func(_d: Vector3) -> Color: return MEAT if rng.randf() < 0.6 else RAW, 5, 8)
	ball(Vector3(0, -0.06, 0.05), Vector3(0.3, 0.2, 0.6), 0.25, func(_d: Vector3) -> Color: return DEEP if rng.randf() < 0.5 else MEAT, 5, 8)
	return done()

func gut() -> ArrayMesh:
	begin(41)
	var pink := Color(0.76, 0.36, 0.32)
	var points := []; var thick := []; var colors := []
	for i in 26:
		var t := i / 25.0
		points.append(Vector3(sin(t * 15.0) * 0.26 + t * 0.2, sin(t * 9.0) * 0.07, (t - 0.5) * 1.1 + cos(t * 15.0) * 0.1))
		thick.append(0.05 + 0.01 * sin(i * 2.4))
		colors.append(pink.lerp(RAW, 0.5 + 0.5 * sin(i * 1.3)))
	tube(points, thick, colors, 7)
	return done()

func shard() -> ArrayMesh:
	begin(51)
	var n := 6
	for layer in 2:
		var grid := []
		for i in n + 1:
			var line := []
			for j in n + 1:
				var u := (i / float(n) - 0.5) * 1.7
				var v := (j / float(n) - 0.5) * 1.5
				if i in [0, n] or j in [0, n]: u *= rng.randf_range(0.7, 1.05); v *= rng.randf_range(0.7, 1.05)
				line.append(Vector3(sin(u), cos(u) * cos(v) - 0.75, sin(v)) * (0.5 if layer == 0 else 0.44))
			grid.append(line)
		for i in n:
			for j in n:
				var c := [grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]]
				if layer == 1: c.reverse()
				var paint: Color = BONE if layer == 0 else DEEP
				face([c[0], c[1], c[2]], [paint, paint, paint]); face([c[0], c[2], c[3]], [paint, paint, paint])
	return done()

func brain() -> ArrayMesh:
	begin(61)
	for x: float in [-0.2, 0.2]:
		ball(Vector3(x, 0, 0), Vector3(0.5, 0.52, 0.8), 0.12, func(d: Vector3) -> Color:
			return Color(0.85, 0.5, 0.46) if sin(d.z * 17.0 + d.y * 9.0) > -0.3 else Color(0.55, 0.14, 0.14), 11, 14)
	return done()

# --- The ape

var data: Dictionary

func _belongs(a: Array, v: int, per: int, top: String) -> bool:
	var best := 0
	for i in per:
		if a[Mesh.ARRAY_WEIGHTS][v * per + i] > a[Mesh.ARRAY_WEIGHTS][v * per + best]: best = i
	var b: int = a[Mesh.ARRAY_BONES][v * per + best]
	while b >= 0:
		if data.names[b] == top: return true
		b = data.parents[b]
	return false

## Part of the model, measured from some bone.
func piece(source: Mesh, bone_name: String, all: bool) -> ArrayMesh:
	var made := ArrayMesh.new()
	var back: Transform3D = data.rest[data.names.find(bone_name)].affine_inverse()
	for s in source.get_surface_count():
		var a := source.surface_get_arrays(s)
		var per: int = a[Mesh.ARRAY_BONES].size() / a[Mesh.ARRAY_VERTEX].size()
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_custom_format(0, SurfaceTool.CUSTOM_RGB_FLOAT)
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var any := false
		for i in range(0, index.size(), 3):
			if not all and not _belongs(a, index[i], per, bone_name): continue
			any = true
			for k in 3:
				var v := index[i + k]
				var p: Vector3 = a[Mesh.ARRAY_VERTEX][v]
				tool.set_normal((back.basis * a[Mesh.ARRAY_NORMAL][v]).normalized())
				tool.set_uv(a[Mesh.ARRAY_TEX_UV][v])
				tool.set_custom(0, Color(p.x, p.y, p.z))
				tool.add_vertex(back * p)
		if any:
			tool.index()
			tool.commit(made)
	return Shaper.with_lods(made)

func _init() -> void:
	data = (load("res://assets/Ape.res") as Resource).get_meta("rig")
	wet.shader = Shader.new()
	wet.shader.code = WET
	wet.set_shader_parameter("noise", load("res://assets/Clouds.png"))
	var parts := {}
	for part: String in ["Body", "Head"]:
		var path := "res://assets/Ape_%s.res" % part
		var source: ArrayMesh = load(path)
		if part == "Head": parts.Head = piece(source, "Head", true)
		else:
			for side: String in ["L", "R"]:
				parts[side] = piece(source, "UpperArm." + side, false)
				parts[side + "F"] = piece(source, "Forearm." + side, false)
		# Every point remembers where it was at rest, so wounds stay put however the ape moves.
		var made := ArrayMesh.new()
		for s in source.get_surface_count():
			var a := source.surface_get_arrays(s)
			var rest := PackedFloat32Array()
			for p: Vector3 in a[Mesh.ARRAY_VERTEX]: rest.append_array([p.x, p.y, p.z])
			a[Mesh.ARRAY_CUSTOM0] = rest
			made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		ResourceSaver.save(Shaper.with_lods(made), path, ResourceSaver.FLAG_COMPRESS)
	parts.Stump = stump()
	parts.Lump1 = lump(71, Vector3(1.0, 0.7, 0.85))
	parts.Lump2 = lump(74, Vector3(0.75, 0.55, 1.15))
	parts.Bone = bone()
	parts.Ribs = ribs()
	parts.Gut = gut()
	parts.Shard = shard()
	parts.Brain = brain()
	var out := Resource.new()
	out.set_meta("parts", parts)
	ResourceSaver.save(out, "res://assets/Gore.res", ResourceSaver.FLAG_COMPRESS)
	for k: String in parts: print("gore: ", k, " ", parts[k].surface_get_array_index_len(0) / 3, " triangles")
	quit()
