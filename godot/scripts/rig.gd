class_name Rig
extends Node3D
## The game's ape model, and the maths that moves its arms.
## The origin is the neck. It faces -z.

## The joints of each finger: the first, the second and the thumb.
const FINGERS := {
	L = [["010", "011", "012"], ["014", "015", "016"], ["018", "019", "020"]],
	R = [["026", "027", "028"], ["030", "031", "032"], ["034", "035", "036"]],
}
const MOST_WOUNDS := 6
const LONGEST := 2.2            # how far an arm can stretch
const SWIVEL := 9.0             # radians a second an elbow can swing round
const GLIDE := 16.0             # bigger = hands get to a new job sooner
const QUICKEST := 9.0           # but no faster than this, in metres a second
const QUICKEST_TURN := 16.0     # and radians a second

# Where a hat sits, from the neck.
const HAT := Vector3(0, 0.03, 0.065)

const SKIN := "shader_type spatial;
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
// Each wound goes right through: a point on the resting model and how wide, then which way and how far it has run.
uniform int wounds = 0;
uniform vec4 spots[6];
uniform vec4 ways[6];
uniform float soak = 0.0;       // splashed all over, 0 to 1
uniform vec2 hands = vec2(0.0); // blood on the left and right hand
varying vec3 at;
void vertex() { at = CUSTOM0.xyz; }
void fragment() {
	vec3 c = texture(skin, UV).rgb;
	float red = 0.0;
	float hole = 0.0;
	if (float(wounds) + soak + hands.x + hands.y > 0.0) {
		vec3 n = texture(noise, at.xy * 3.1 + at.zz * 2.3).rgb;
		float fine = texture(noise, at.xy * 9.0 - at.zz * 7.0).b;
		for (int i = 0; i < wounds; i++) {
			vec3 v = at - spots[i].xyz;
			float size = spots[i].w;
			float along = dot(v, ways[i].xyz);
			vec3 off = v - ways[i].xyz * along;
			float near = 1.0 - smoothstep(0.26, 0.34, abs(along));
			float d = length(off) + (n.g - 0.5) * size * 1.5 + (fine - 0.5) * size * 0.5;
			red = max(red, near * (1.0 - smoothstep(size * 0.55, size * 0.8, d)));
			hole = max(hole, near * (1.0 - smoothstep(0.013, 0.02, length(off) + (fine - 0.5) * 0.012)));
			// It runs down the fur, further in some places than others.
			vec3 side = normalize(cross(ways[i].xyz, vec3(0.0, 1.0, 0.001)));
			float x = dot(off, side);
			float lane = texture(noise, vec2(x * 4.0 + size * 13.0, spots[i].x)).b;
			float run = ways[i].w * smoothstep(0.35, 0.75, lane);
			float down = -off.y;
			red = max(red, near * step(0.0, down) * (1.0 - smoothstep(size * 0.35, size * 0.6, abs(x))) * (1.0 - smoothstep(run, run + 0.015, down)));
		}
		float splash = n.b * 0.45 + fine * 0.55;
		red = max(red, smoothstep(0.72 - soak * 0.5, 0.75 - soak * 0.5, splash) * step(0.001, soak));
		float hand = at.x < 0.0 ? hands.x : hands.y;
		red = max(red, hand * smoothstep(0.7, 0.86, abs(at.x)) * smoothstep(0.75 - hand * 0.5, 0.85 - hand * 0.5, splash + smoothstep(0.78, 0.92, abs(at.x)) * 0.3));
		c = mix(c, mix(vec3(0.33, 0.006, 0.008), vec3(0.15, 0.002, 0.004), fine), red * 0.94);
		c = mix(c, vec3(0.035, 0.0, 0.002), hole);
	}
	ALBEDO = c;
	ROUGHNESS = mix(1.0, 0.42, red);
	SPECULAR = red * 0.45;
}"

class Arm:
	var out: Vector3
	var bones: PackedInt32Array     # upper arm, forearm, hand
	var shoulder: Vector3
	var long: PackedFloat32Array    # upper arm, forearm
	var frames: Array[Basis] = []   # turns "along this, hinged on that" into each bone's own axes
	var palm: Basis                 # and the same for the hand
	var follow: Basis               # how the hand sits on the forearm at rest
	var middle: Vector3             # the direction an arm most likely points
	var bend: Vector3               # and where its elbow goes then
	var elbow := Vector3.ZERO       # which way it's bent now
	var job := -1
	var aim := Vector3.ZERO         # where the wrist was last told to go
	var at := Vector3.ZERO          # the wrist
	var turn := Quaternion.IDENTITY # and the hand, in the rig's space
	var was := Vector3.INF          # the wrist in the world, for hands with a top speed
	var off := Vector3.ZERO         # what's left of a jump from one job to another
	var twist := Quaternion.IDENTITY
	var curl := PackedFloat32Array([-1, -1, -1])
	var gone := 0                   # 1 = torn off at the elbow, 2 = at the shoulder
	var stump: Node3D

static var _materials := {}
static var _data := {}
static var _skin: Shader
static var _parts: Dictionary

var fastest := INF              # metres a second a hand can go. Only for bots: people's hands go where they go
var team := 0
var head_mesh: MeshInstance3D
var arms := {}
var soak := 0.0
var _skeleton: Skeleton3D
var _meshes: Array[MeshInstance3D] = []
var _rest: Array[Transform3D] = []
var _head := -1
var _hat: MeshInstance3D
var _torn := {}
var _skins: Array[ShaderMaterial] = []      # fur and chest, then the head's fur and face
var _hits := [[], []]                       # wounds on the body and on the head
var _bloody := Vector2.ZERO

func _init() -> void:
	if _data.is_empty():
		_data = (load("res://assets/Ape.res") as Resource).get_meta("rig")
		_parts = (load("res://assets/Gore.res") as Resource).get_meta("parts")
		_skin = Shader.new()
		_skin.code = SKIN
	var data := _data
	_skeleton = Skeleton3D.new()
	add_child(_skeleton)
	for i in data.names.size():
		_skeleton.add_bone(data.names[i])
		_rest.append(data.rest[i])
	for i in data.names.size():
		var name_: String = data.names[i]
		# Arms are worked out whole, so each of their bones is free of the one before it. It lets them stretch cleanly.
		var parent: int = -1 if name_.begins_with("UpperArm") or name_.begins_with("Forearm") or name_.begins_with("Hand") else data.parents[i]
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
		node.custom_aabb = AABB(Vector3(-1.6, -1.6, -1.6), Vector3(3.2, 3.2, 3.2))
		_meshes.append(node)
		for s in 2:
			var m := ShaderMaterial.new()
			m.shader = _skin
			m.set_shader_parameter("noise", load("res://assets/Clouds.png"))
			node.set_surface_override_material(s, m)
			_skins.append(m)
	head_mesh = _meshes[1]
	for side: String in ["L", "R"]: arms[side] = _measure(side)

func _measure(side: String) -> Arm:
	var a := Arm.new()
	a.out = Vector3.LEFT if side == "L" else Vector3.RIGHT
	var at: Array[Transform3D] = []
	for name_: String in ["UpperArm.", "Forearm.", "Hand."]:
		a.bones.append(_skeleton.find_bone(name_ + side))
		at.append(_rest[a.bones[-1]])
	a.shoulder = at[0].origin
	a.long = [at[1].origin.distance_to(at[0].origin), at[2].origin.distance_to(at[1].origin)]
	# At rest the arms are straight out to the sides, thumbs up, palms forward, elbows a little back.
	var hinge := a.out.cross(Vector3.BACK)
	for i in 2: a.frames.append(_along(at[i + 1].origin - at[i].origin, hinge).inverse() * at[i].basis)
	a.palm = Basis.looking_at(a.out, Vector3.BACK).inverse() * at[2].basis
	a.follow = a.frames[1] * at[1].basis.inverse() * at[2].basis
	# Elbows have to flip somewhere. This puts it behind your own chest, where a hand can't go.
	a.middle = Vector3(a.out.x * 0.75, -0.15, -0.65).normalized()
	a.bend = Vector3(a.out.x * 0.53, -0.5, 0.62).slide(a.middle).normalized()
	return a

static func _along(way: Vector3, hinge: Vector3) -> Basis:
	var y := way.normalized()
	var z := hinge.slide(y).normalized()
	return Basis(y.cross(z), y, z)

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
	for i in 4:
		_skins[i].set_shader_parameter("skin", load("res://assets/Ape_%s_%s.png" % [["Fur", "Chest", "Fur", "Face"][i], "Black" if t == 0 else "White"]))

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

# --- Arms

## Closes each finger by some amount, from 0 to 1: the first, the second and the thumb.
func curl(side: String, first: float, second := first, thumb := first) -> void:
	var a: Arm = arms[side]
	var want := [first, second, thumb]
	for f in 3:
		if absf(a.curl[f] - want[f]) < 0.03: continue
		a.curl[f] = want[f]
		for number: String in FINGERS[side][f]:
			var b := _skeleton.find_bone("Bone." + number)
			if b < 0: continue
			# Toward the palm, which faces forward at rest.
			var hinge := Vector3.UP * a.out.x if f < 2 else (Vector3.LEFT + Vector3.UP * a.out.x * 0.5).normalized()
			var parent := _rest[_skeleton.get_bone_parent(b)].basis
			var turn := Basis(hinge, want[f] * (1.15 if f < 2 else 0.6))
			_skeleton.set_bone_pose_rotation(b, (parent.inverse() * turn * _rest[b].basis).get_rotation_quaternion())

func has_arm(side: String) -> bool: return arms[side].gone < 2

## Like reach(), but when the hand starts another job it glides there instead of jumping.
func move(side: String, job: int, wrist: Vector3, look: Basis, dt: float) -> void:
	var a: Arm = arms[side]
	var turn := look.get_rotation_quaternion()
	# The same goes for a hand that was stuck and has just come free.
	if a.job != job or a.aim.distance_squared_to(wrist) > 0.05:
		if a.job >= 0:
			a.off = a.at - wrist
			a.twist = a.turn * turn.inverse()
			if a.twist.w < 0.0: a.twist = -a.twist
		a.job = job
	a.aim = wrist
	var keep := exp(-GLIDE * dt)
	a.off *= maxf(keep, 1.0 - QUICKEST * dt / maxf(a.off.length(), 0.001))
	# Running, climbing, turning and swinging can all add up. The hand goes as fast as it can and catches up after.
	if fastest < INF:
		var here := global_transform * (wrist + a.off)
		var gone := here - a.was
		if gone.length() > fastest * dt and gone.length() < 1.0:
			here = a.was + gone.limit_length(fastest * dt)
			a.off = global_transform.affine_inverse() * here - wrist
		a.was = here
	a.twist = Quaternion.IDENTITY.slerp(a.twist, maxf(keep, 1.0 - QUICKEST_TURN * dt / maxf(a.twist.get_angle(), 0.001)))
	_solve(a, wrist + a.off, a.twist * turn, dt)

## Two bones reaching for a point, and a hand that points its fingers one way and its back another.
## Everything is in this rig's space.
func reach(side: String, wrist: Vector3, fingers: Vector3, back: Vector3) -> void:
	_solve(arms[side], wrist, palm(fingers, back).get_rotation_quaternion())

## A hand's basis: fingers along -z, y out of the back of it.
static func palm(fingers: Vector3, back: Vector3) -> Basis:
	if absf(fingers.normalized().dot(back.normalized())) > 0.995:
		back = Vector3.UP if absf(fingers.normalized().y) < 0.9 else Vector3.BACK
	return Basis.looking_at(fingers, back)

## Where a hand goes on a gun: [wrist, hand basis], in whatever space the gun is given.
static func on_grip(side: String, g: Transform3D) -> Array:
	var b := g.basis.orthonormalized()
	var out := b.x * (-1.0 if side == "L" else 1.0)
	var look := palm(-b.z - b.y * 0.22, out + b.y * 0.12)
	return [g.origin + out * 0.02 - b.y * 0.012 + look.z * 0.062, look]

static func on_fore(side: String, g: Transform3D, spot: Vector3) -> Array:
	var b := g.basis.orthonormalized()
	var out := b.x * (-1.0 if side == "L" else 1.0)
	var look := palm(-b.z * 0.75 - out * 0.65, -b.y + out * 0.25)
	return [g * spot - b.y * 0.04 + look.z * 0.06, look]

## From above, fingers over the far side.
static func on_slide(side: String, g: Transform3D, spot: Vector3) -> Array:
	var b := g.basis.orthonormalized()
	var out := b.x * (-1.0 if side == "L" else 1.0)
	var look := palm(-out * 0.8 - b.z * 0.6, b.y + out * 0.3)
	return [g * spot + b.y * 0.02 + look.z * 0.065, look]

func _solve(a: Arm, wrist: Vector3, turn: Quaternion, dt := 0.0) -> void:
	a.at = wrist
	a.turn = turn
	if a.gone > 1: return
	var to := wrist - a.shoulder
	var d := maxf(to.length(), 0.03)
	var way := to / d if d > 0.03 else Vector3.DOWN
	# As it straightens it starts to stretch, so the elbow never snaps and the hand is always where it should be.
	var full := a.long[0] + a.long[1]
	var r := d / full
	var longer := 1.0
	if r > 0.9: longer = minf(r / (0.9 + 0.095 * (1.0 - exp((0.9 - r) / 0.095))), LONGEST)
	var u := a.long[0] * longer
	var f := a.long[1] * longer
	d = clampf(d, absf(u - f) + 0.03, (u + f) * 0.9999)
	var bend := Quaternion(a.middle, way) * a.bend if way.dot(a.middle) > -0.9999 else a.bend
	var last := a.elbow.slide(way)
	if dt > 0.0 and last.length() > 0.2:
		last = last.normalized()
		bend = last.rotated(way, clampf(last.signed_angle_to(bend, way), -SWIVEL * dt, SWIVEL * dt))
	a.elbow = bend
	var x := (u * u - f * f + d * d) / (2.0 * d)
	limb(a, a.shoulder + way * x + bend * sqrt(maxf(0.0, u * u - x * x)), a.shoulder + way * d, turn, way.cross(bend), longer)

## Puts an arm's bones between known points.
func limb(a: Arm, elbow: Vector3, wrist: Vector3, turn: Quaternion, hinge: Vector3, longer := 1.0) -> void:
	var scale_ := Vector3(1, longer, 1)
	var upper := _along(elbow - a.shoulder, hinge)
	var fore := _along(wrist - elbow, hinge)
	_bone(a.bones[0], a.shoulder, upper * a.frames[0], scale_)
	if a.gone > 0:
		if a.stump != null: a.stump.transform = Transform3D(upper, elbow)
		for i in [1, 2]: _bone(a.bones[i], elbow, Basis.IDENTITY, Vector3.ONE * 0.001)
		return
	# The forearm rolls half as far as the hand does.
	var hand := Basis(turn) * a.palm
	var q := (hand * (fore * a.follow).inverse()).get_rotation_quaternion()
	var roll := wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(fore.y), q.w), -PI, PI)
	roll *= 0.5 * (1.0 - smoothstep(1.9, PI, absf(roll)))
	_bone(a.bones[1], elbow, Basis(fore.y, roll) * fore * a.frames[1], scale_)
	_bone(a.bones[2], wrist, hand, Vector3.ONE)

func _bone(b: int, at: Vector3, basis_: Basis, scale_: Vector3) -> void:
	_skeleton.set_bone_pose_position(b, at)
	_skeleton.set_bone_pose_rotation(b, basis_.get_rotation_quaternion())
	_skeleton.set_bone_pose_scale(b, scale_)

## Where a joint is, in this rig's space.
func joint(name_: String) -> Vector3:
	return _skeleton.get_bone_global_pose(_skeleton.find_bone(name_)).origin

func hand_position(side: String) -> Vector3: return joint("Hand." + side)

## Copies another rig's pose, for the mirror.
func copy_from(other: Rig) -> void:
	for i in _skeleton.get_bone_count():
		_skeleton.set_bone_pose_rotation(i, other._skeleton.get_bone_pose_rotation(i))
	for side: String in arms:
		for b: int in arms[side].bones:
			_skeleton.set_bone_pose_position(b, other._skeleton.get_bone_pose_position(b))
			_skeleton.set_bone_pose_scale(b, other._skeleton.get_bone_pose_scale(b))
	_hits = other._hits
	soak = other.soak
	_bloody = other._bloody
	_paint()

# --- Damage

## A bullet hole that goes right through. "at" and "way" are in the world.
func wound(at: Vector3, way: Vector3, size: float, head: bool) -> void:
	var b := _head if head else _skeleton.find_bone("Body")
	var back := _rest[b] * (_skeleton.global_transform * _skeleton.get_bone_global_pose(b)).affine_inverse()
	var list: Array = _hits[int(head)]
	if list.size() >= MOST_WOUNDS: list.pop_front()
	# Hit shapes are rounder than the ape, so bring it in to where the fur is.
	var middle := Vector3(0, 0.0, 0.05) if head else Vector3(0, -0.34, 0.08)
	var line := (back.basis * way).normalized()
	var spot := back * at
	spot += line * (middle - spot).dot(line)
	var most := 0.09 if head else 0.13
	spot.x = clampf(spot.x, -most, most)
	spot.y = clampf(spot.y, -0.06, 0.1) if head else clampf(spot.y, -0.48, -0.2)
	list.append([Vector4(spot.x, spot.y, spot.z, size), line, 0.0])
	_paint()

func splash(much: float) -> void:
	soak = clampf(soak + much, 0.0, 1.0)
	_paint()

func bloody(left: float, right: float) -> void:
	if Vector2(left, right).distance_to(_bloody) < 0.02: return
	_bloody = Vector2(left, right)
	_paint()

## Blood runs down for a few seconds. True while anything is still moving.
func bleed(dt: float) -> bool:
	var moving := false
	for list: Array in _hits:
		for h: Array in list:
			var most: float = h[0].w * 4.0
			if h[2] < most:
				h[2] = minf(most, h[2] + dt * 0.11)
				moving = true
	if moving: _paint()
	return moving

func hurt() -> bool: return soak > 0.0 or _hits[0].size() + _hits[1].size() > 0

func clean() -> void:
	_hits = [[], []]
	soak = 0.0
	_bloody = Vector2.ZERO
	_paint()

func _paint() -> void:
	for part in 2:
		var spots := PackedVector4Array()
		var ways := PackedVector4Array()
		for i in MOST_WOUNDS:
			var h: Array = _hits[part][i] if i < _hits[part].size() else [Vector4.ZERO, Vector3.ZERO, 0.0]
			spots.append(h[0])
			ways.append(Vector4(h[1].x, h[1].y, h[1].z, h[2]))
		for s in 2:
			var m := _skins[part * 2 + s]
			m.set_shader_parameter("wounds", _hits[part].size())
			m.set_shader_parameter("spots", spots)
			m.set_shader_parameter("ways", ways)
			m.set_shader_parameter("soak", soak)
			if part == 0: m.set_shader_parameter("hands", _bloody)

## Takes off "Head", an arm ("L", "R") or just a forearm ("LF", "RF"), and returns it as a loose model and where it was.
func tear_off(part: String) -> Dictionary:
	_torn[part] = true
	var a: Arm = arms.get(part.left(1))
	var bone := _head if part == "Head" else a.bones[0 if part.length() == 1 else 1]
	var at := _skeleton.global_transform * _skeleton.get_bone_global_pose(bone)
	var node := MeshInstance3D.new()
	node.mesh = _parts[part]
	node.set_surface_override_material(0, _skins[2 if part == "Head" else 0])
	if part == "Head": node.set_surface_override_material(1, _skins[3])
	var loose := _stump()       # the end of what came off
	node.add_child(loose)
	var hole := _stump()        # and the one left on the body
	add_child(hole)
	if part == "Head":
		head_mesh.visible = false
		var under := _rest[_head].affine_inverse()
		loose.transform = under * Transform3D(Basis(Vector3.RIGHT, PI).scaled(Vector3(1.05, 0.8, 1.35)), Vector3(0, -0.118, 0.07))
		hole.transform = Transform3D(Basis.from_scale(Vector3(1.2, 1.1, 1.75)), Vector3(0, -0.088, 0.085))
	else:
		var inward := -Vector3.UP
		loose.transform = Transform3D(Basis(Vector3.RIGHT, PI), inward * -0.03)
		if part.length() == 1:
			a.gone = 2
			hole.transform = Transform3D(_along(a.out, Vector3.BACK), a.shoulder + a.out * 0.005)
			if a.stump != null: a.stump.visible = false
			for b in a.bones: _bone(b, a.shoulder - a.out * 0.05, Basis.IDENTITY, Vector3.ONE * 0.001)
		else:
			a.gone = 1
			a.stump = hole
			var up := at.basis.orthonormalized().y
			hole.transform = Transform3D(_along(global_basis.inverse() * up, Vector3.BACK), to_local(at.origin))
			for i in [1, 2]: _bone(a.bones[i], to_local(at.origin), Basis.IDENTITY, Vector3.ONE * 0.001)
	return {node = node, at = at.orthonormalized()}

static func _stump() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _parts.Stump
	return node
