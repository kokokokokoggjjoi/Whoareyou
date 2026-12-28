class_name Rig
extends Node3D
## The game's ape model, and the maths that moves its arms.
## The origin is the neck. It faces -z.

const FINGERS := {
	"R": ["026", "027", "028", "030", "031", "032", "034", "035"],
	"L": ["010", "011", "012", "014", "015", "016", "018", "019"],
}

# Where a hat sits, from the neck.
const HAT := Vector3(0, 0.03, 0.065)

static var _materials := {}
static var _pieces := {}
static var _data := {}

var team := 0
var head_mesh: MeshInstance3D
var _skeleton: Skeleton3D
var _meshes: Array[MeshInstance3D] = []
var _rest: Array[Transform3D] = []
var _head := -1
var _hat: MeshInstance3D
var _torn := {}

func _init() -> void:
	if _data.is_empty():
		_data = (load("res://assets/Ape.res") as Resource).get_meta("rig")
	var data := _data
	_skeleton = Skeleton3D.new()
	add_child(_skeleton)
	for i in data.names.size():
		_skeleton.add_bone(data.names[i])
		_rest.append(data.rest[i])
	for i in data.names.size():
		var parent: int = data.parents[i]
		_skeleton.set_bone_parent(i, parent)
		_skeleton.set_bone_rest(i, _rest[i] if parent < 0 else _rest[parent].affine_inverse() * _rest[i])
	_skeleton.reset_bone_poses()
	_head = _skeleton.find_bone("Head")
	var skin := _skeleton.create_skin_from_rest_transforms()
	for part in ["Body", "Head"]:
		var node := MeshInstance3D.new()
		node.mesh = load("res://assets/Ape_%s.res" % part)
		node.skin = skin
		_skeleton.add_child(node)
		node.skeleton = NodePath("..")
		node.custom_aabb = AABB(Vector3(-1.2, -1.2, -1.2), Vector3(2.4, 2.4, 2.4))
		_meshes.append(node)
	head_mesh = _meshes[1]

static func material(which: String) -> StandardMaterial3D:
	if not _materials.has(which):
		var m := StandardMaterial3D.new()
		m.roughness = 1.0
		m.metallic_specular = 0.0
		if which == "Painted":
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
		else:
			m.albedo_texture = load("res://assets/%s.png" % which)
		_materials[which] = m
	return _materials[which]

func wear(t: int) -> void:
	team = t
	for node in _meshes:
		var color := "Black" if team == 0 else "White"
		node.set_surface_override_material(0, material("Ape_Fur_" + color))
		node.set_surface_override_material(1, material(("Ape_Face_" if node == head_mesh else "Ape_Chest_") + color))

## Puts on a hat, or takes it off with "".
func hat(which: String) -> void:
	if _hat == null:
		var hook := BoneAttachment3D.new()
		hook.bone_name = "Head"
		_skeleton.add_child(hook)
		_hat = MeshInstance3D.new()
		_hat.transform = _rest[_head].affine_inverse() * Transform3D(Basis.IDENTITY, HAT)
		hook.add_child(_hat)
	_hat.mesh = load("res://assets/Hat_%s.res" % which) if which != "" else null

## Takes the hat off and returns it, loose, or null.
func lose_hat() -> Dictionary:
	if _hat == null or _hat.mesh == null:
		return {}
	var node := MeshInstance3D.new()
	node.mesh = _hat.mesh
	_hat.mesh = null
	return {node = node, at = _hat.global_transform.orthonormalized()}

func turn_head(look: Basis) -> void:
	var parent := _skeleton.get_bone_parent(_head)
	_skeleton.set_bone_pose_rotation(_head, (_rest[parent].basis.inverse() * look * _rest[_head].basis).get_rotation_quaternion())

## Closes a hand around a grip. It stays closed.
func grip(side: String) -> void:
	for number: String in FINGERS[side]:
		var b := _skeleton.find_bone("Bone." + number)
		if b < 0:
			continue
		var hinge := Vector3.UP.cross(Vector3.LEFT if side == "L" else Vector3.RIGHT)
		var parent := _rest[_skeleton.get_bone_parent(b)].basis
		var local := parent.inverse() * Basis(hinge, deg_to_rad(55)) * parent
		_skeleton.set_bone_pose_rotation(b, (local * _skeleton.get_bone_rest(b).basis).get_rotation_quaternion())

func release(side: String) -> void:
	for number: String in FINGERS[side]:
		var b := _skeleton.find_bone("Bone." + number)
		if b >= 0:
			_skeleton.reset_bone_pose(b)

func has_arm(side: String) -> bool: return not _torn.has(side)

## Two bones reaching for a point, with the elbow bending toward "elbow". Everything is in this rig's space.
func reach(side: String, wrist: Vector3, elbow: Vector3, fingers: Vector3, back: Vector3) -> void:
	var u := _skeleton.find_bone("UpperArm." + side)
	var f := _skeleton.find_bone("Forearm." + side)
	var h := _skeleton.find_bone("Hand." + side)
	var shoulder := _rest[u].origin
	var ab := _rest[f].origin - shoulder
	var bc := _rest[h].origin - _rest[f].origin
	var a := ab.length()
	var b := bc.length()
	var to := wrist - shoulder
	var d := clampf(to.length(), absf(a - b) + 0.02, (a + b) * 0.995)
	var along := to.normalized() if to.length() > 0.001 else Vector3.DOWN
	var x := (a * a - b * b + d * d) / (2.0 * d)
	var bend := (elbow - along * elbow.dot(along)).normalized()
	var elbow_at := along * x + bend * sqrt(maxf(0.0, a * a - x * x))
	var hand_at := along * d

	var turn_u := _arc(ab, elbow_at)
	var turn_f := _arc(turn_u * bc, hand_at - elbow_at) * turn_u
	var gu := Transform3D(turn_u * _rest[u].basis, shoulder)
	var gf := Transform3D(turn_f * _rest[f].basis, shoulder + elbow_at)
	# At rest the arms are straight out to the sides with the palms down.
	var palm := Basis.looking_at(Vector3.LEFT if side == "L" else Vector3.RIGHT, Vector3.UP)
	if absf(fingers.normalized().dot(back.normalized())) > 0.98:
		back = Vector3.UP if absf(fingers.normalized().y) < 0.9 else Vector3.BACK
	var gh := Basis.looking_at(fingers, back) * palm.inverse() * _rest[h].basis
	var shoulder_bone := _skeleton.get_bone_parent(u)
	_skeleton.set_bone_pose_rotation(u, (_rest[shoulder_bone].basis.inverse() * gu.basis).get_rotation_quaternion())
	_skeleton.set_bone_pose_rotation(f, (gu.basis.inverse() * gf.basis).get_rotation_quaternion())
	_skeleton.set_bone_pose_rotation(h, (gf.basis.inverse() * gh).get_rotation_quaternion())

## Works out the loose pieces ahead of time, so the first death doesn't cause a hitch.
func prepare() -> void:
	for part in ["Head", "L", "R"]:
		_piece(part, _rest[_head if part == "Head" else _skeleton.find_bone("UpperArm." + part)])

## Takes off "Head", "L" or "R" (an arm) and returns it as a loose model and where it was.
func tear_off(part: String) -> Dictionary:
	_torn[part] = true
	var bone := _head if part == "Head" else _skeleton.find_bone("UpperArm." + part)
	var node := MeshInstance3D.new()
	node.mesh = _piece(part, _rest[bone])
	var look := _meshes[1 if part == "Head" else 0]
	node.set_surface_override_material(0, look.get_surface_override_material(0))
	if part == "Head":
		node.set_surface_override_material(1, look.get_surface_override_material(1))
	var at := _skeleton.global_transform * _skeleton.get_bone_global_pose(bone)
	node.add_child(_stump())
	var hole := _stump()        # and the one left on the body
	add_child(hole)
	hole.position = _rest[bone].origin + (Vector3(0, -0.03, -0.05) if part == "Head" else Vector3(0.02 if part == "L" else -0.02, 0, 0))
	if part == "Head":
		head_mesh.visible = false
	else:
		_skeleton.set_bone_pose_scale(bone, Vector3.ONE * 0.001)
	return {node = node, at = at.orthonormalized()}

static func _stump() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.055
	ball.height = 0.09
	ball.radial_segments = 8
	ball.rings = 4
	var m := StandardMaterial3D.new()
	m.albedo_color = Gore.FLESH.darkened(0.35)
	m.roughness = 0.2
	ball.material = m
	node.mesh = ball
	return node

## The part of the model that moves with some bone, measured from that bone.
func _piece(part: String, rest: Transform3D) -> ArrayMesh:
	if _pieces.has(part):
		return _pieces[part]
	var source: Mesh = _meshes[1 if part == "Head" else 0].mesh
	var made := ArrayMesh.new()
	var back := rest.affine_inverse()
	for s in source.get_surface_count():
		var a := source.surface_get_arrays(s)
		var per: int = a[Mesh.ARRAY_BONES].size() / a[Mesh.ARRAY_VERTEX].size()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var any := false
		for i in range(0, index.size(), 3):
			if part != "Head" and not _belongs(a, index[i], per, "UpperArm." + part):
				continue
			any = true
			for k in 3:
				var v := index[i + k]
				st.set_normal((back.basis * a[Mesh.ARRAY_NORMAL][v]).normalized())
				st.set_uv(a[Mesh.ARRAY_TEX_UV][v])
				st.add_vertex(back * a[Mesh.ARRAY_VERTEX][v])
		if any:
			st.index()
			st.commit(made)
	_pieces[part] = made
	return made

func _belongs(a: Array, v: int, per: int, ancestor: String) -> bool:
	var best := 0
	for i in per:
		if a[Mesh.ARRAY_WEIGHTS][v * per + i] > a[Mesh.ARRAY_WEIGHTS][v * per + best]:
			best = i
	var b: int = a[Mesh.ARRAY_BONES][v * per + best]
	while b >= 0:
		if _skeleton.get_bone_name(b) == ancestor:
			return true
		b = _skeleton.get_bone_parent(b)
	return false

## Copies another rig's pose, for the mirror.
func copy_from(other: Rig) -> void:
	for i in _skeleton.get_bone_count():
		_skeleton.set_bone_pose_rotation(i, other._skeleton.get_bone_pose_rotation(i))

func hand_position(side: String) -> Vector3:
	return _skeleton.get_bone_global_pose(_skeleton.find_bone("Hand." + side)).origin

static func _arc(from: Vector3, to: Vector3) -> Basis:
	var a := from.normalized()
	var b := to.normalized()
	if a.dot(b) < -0.9999:
		return Basis(a.cross(Vector3.UP if absf(a.y) < 0.9 else Vector3.RIGHT).normalized(), PI)
	return Basis(Quaternion(a, b))
