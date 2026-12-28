extends SceneTree
## Turns the models exported from the original APK into Godot resources.
## Run build_trenches.gd after it.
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
		if name.begins_with("Frog") or name.begins_with("RedPanda"): continue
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
		if name.begins_with("Ape"): made = preload("res://tools/shaper.gd").with_lods(made)
		ResourceSaver.save(made, "res://assets/%s.res" % name, ResourceSaver.FLAG_COMPRESS)
	for name: String in ["Ape"]:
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

	ResourceSaver.save(land, "res://assets/Land.res")
	quit()
