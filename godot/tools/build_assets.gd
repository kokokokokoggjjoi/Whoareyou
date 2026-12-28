extends SceneTree
## Turns the models exported from the original APK into Godot resources, and works out where bots can walk.
## godot --headless --path . --script tools/build_assets.gd -- /path/to/data.json

func v3(a: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, a.size(), 3): out.append(Vector3(a[i], a[i + 1], a[i + 2]))
	return out

func v2(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2): out.append(Vector2(a[i], a[i + 1]))
	return out

func _init() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	for name: String in data.meshes:
		var m: Dictionary = data.meshes[name]
		var made := ArrayMesh.new()
		for tris: Array in m.tri:
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = v3(m.v)
			if m.has("n"): a[Mesh.ARRAY_NORMAL] = v3(m.n)
			if m.has("uv"): a[Mesh.ARRAY_TEX_UV] = v2(m.uv)
			if m.has("uv2"): a[Mesh.ARRAY_TEX_UV2] = v2(m.uv2)
			if m.has("c"):
				var c := PackedColorArray()
				# The land's colors go above 1, which vertex colors can't store, so they are halved here.
				var k := 0.5 if name == "PlainsGround" else 1.0
				for i in range(0, m.c.size(), 4): c.append(Color(m.c[i] * k, m.c[i + 1] * k, m.c[i + 2] * k))
				a[Mesh.ARRAY_COLOR] = c
			if m.has("bi"):
				a[Mesh.ARRAY_BONES] = PackedInt32Array(m.bi)
				a[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array(m.bw)
			a[Mesh.ARRAY_INDEX] = PackedInt32Array(tris)
			made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		ResourceSaver.save(made, "res://assets/%s.res" % name, ResourceSaver.FLAG_COMPRESS)
	for name: String in data.skel:
		var s: Dictionary = data.skel[name]
		var rests: Array[Transform3D] = []
		for r: Array in s.rest:
			var b := Basis(Vector3(r[0], r[4], r[8]), Vector3(r[1], r[5], r[9]), Vector3(r[2], r[6], r[10]))
			rests.append(Transform3D(b.orthonormalized(), Vector3(r[3], r[7], r[11])))
		var holder := Resource.new()
		holder.set_meta("rig", {names = PackedStringArray(s.names), parents = PackedInt32Array(s.par), rest = rests})
		ResourceSaver.save(holder, "res://assets/%s.res" % name)
	var trunks := []
	for t: Array in data.trunks: trunks.append([Vector3(t[0], t[1], t[2]), t[3], t[4]])
	var land := Resource.new()
	land.set_meta("trunks", trunks)

	# Where bots can walk.
	var ground := (load("res://assets/PlainsGround.res") as Mesh).get_faces()
	var source := NavigationMeshSourceGeometryData3D.new()
	source.add_faces(ground, Transform3D.IDENTITY)
	source.add_faces((load("res://assets/Solid_Stones.res") as Mesh).get_faces(), Transform3D(Basis.IDENTITY, Land.STONES))
	source.add_faces((load("res://assets/Solid_Sign.res") as Mesh).get_faces(), Transform3D(Basis.IDENTITY, Land.STONES))
	for t: Array in trunks:
		var c := CylinderMesh.new()
		c.top_radius = t[1]; c.bottom_radius = t[1]; c.height = t[2]; c.radial_segments = 8
		source.add_faces(c.get_faces(), Transform3D(Basis.IDENTITY, t[0]))
	var heights := TriangleMesh.new()
	heights.create_from_faces(ground)
	var crates := []
	for spot: Vector3 in Land.COVER:
		for turn: float in [1.0, -1.0]:
			var x := spot.x * turn
			var z := spot.y * turn
			var hit: Dictionary = heights.intersect_ray(Vector3(x, 50, z), Vector3.DOWN)
			var at := Vector3(x, hit.position.y + spot.z / 2.0 - 0.2, z)
			crates.append([at, spot.z])
			var box := BoxMesh.new()
			box.size = Vector3.ONE * spot.z
			source.add_faces(box.get_faces(), Transform3D(Basis.IDENTITY, at))
	land.set_meta("crates", crates)
	ResourceSaver.save(land, "res://assets/Land.res")
	var nav := NavigationMesh.new()
	nav.cell_size = 0.2
	nav.cell_height = 0.2
	nav.agent_radius = 0.4
	nav.agent_height = 1.0
	nav.agent_max_climb = 0.4
	nav.agent_max_slope = 45
	nav.filter_baking_aabb = AABB(Vector3(-38, -10, -38), Vector3(76, 20, 76))
	NavigationServer3D.bake_from_source_geometry_data(nav, source)
	print("walkable polygons: ", nav.get_polygon_count())
	ResourceSaver.save(nav, "res://assets/Walkable.res")
	quit()
