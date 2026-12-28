class_name Ragdoll
extends RefCounted
## A limp body: nine points that fall, bump into the world, and are kept the right distance apart.
## The ape model is then laid over them.

enum { CHEST, HIP, SL, SR, HEAD, EL, HL, ER, HR }
const FAT := [0.13, 0.135, 0.08, 0.08, 0.12, 0.055, 0.025, 0.055, 0.025]       # how thick each is
const STEP := 1.0 / 72.0
const TWITCH := 1.6             # seconds
const ARM := {L = [SL, EL, HL], R = [SR, ER, HR]}
# On the resting model.
const REST := [Vector3(0, -0.2, 0.08), Vector3(0, -0.47, 0.09), Vector3.ZERO, Vector3.ZERO, Vector3(0, 0.02, 0.06)]

var war: War
var rig: Rig
var at := PackedVector3Array()
var asleep := false
var age := 0.0
var _was := PackedVector3Array()
var _links := []                # two points and how far apart they are
var _apart := []                # two points and the closest they can be
var _turn := Basis.IDENTITY     # undoes the resting model's own chest direction
var _loll := randf_range(-0.7, 0.7)
var _hinge := {}
var _still := 0
var _seen := PackedVector3Array()       # where each point was last checked for hits
var _count := 0
var _topple := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
var _left := 0.0

func _init(w: War, r: Rig, v: Vector3) -> void:
	war = w
	rig = r
	var places := REST.duplicate()
	for side: String in ARM:
		var a: Rig.Arm = rig.arms[side]
		places[ARM[side][0]] = a.shoulder
	for i in 5: at.append(rig.to_global(places[i]))
	for side: String in ARM:
		at.append(rig.to_global(rig.joint("Forearm." + side)))
		at.append(rig.to_global(rig.joint("Hand." + side)))
		_hinge[side] = Vector3.ZERO
	for p in at: _was.append(p - v * STEP)
	_seen = at.duplicate()
	_turn = _frame(places[CHEST] - places[HIP], places[SR] - places[SL]).inverse()
	for pair: Array in [[CHEST, HIP], [CHEST, SL], [CHEST, SR], [SL, SR], [HIP, SL], [HIP, SR], [CHEST, HEAD]]:
		_links.append([pair[0], pair[1], places[pair[0]].distance_to(places[pair[1]])])
	for side: String in ARM:
		var a: Rig.Arm = rig.arms[side]
		_links.append([ARM[side][0], ARM[side][1], a.long[0]])
		_links.append([ARM[side][1], ARM[side][2], a.long[1]])
	_apart = [[HEAD, HIP, 0.38], [HEAD, SL, 0.17], [HEAD, SR, 0.17], [EL, CHEST, 0.22], [ER, CHEST, 0.22], [EL, HIP, 0.2], [ER, HIP, 0.2], [HL, HIP, 0.17], [HR, HIP, 0.17], [HL, CHEST, 0.18], [HR, CHEST, 0.18], [HL, SL, 0.2], [HR, SR, 0.2]]

static func _frame(up: Vector3, right: Vector3) -> Basis:
	var y := up.normalized()
	var z := right.cross(y).normalized()
	return Basis(y.cross(z), y, z)

## Shoves whatever is close to some place.
func push(where: Vector3, v: Vector3, reach := 0.3) -> void:
	asleep = false
	_still = 0
	for i in at.size():
		_was[i] -= v * exp(-pow(at[i].distance_to(where) / reach, 2.0)) * STEP

func tick(dt: float) -> void:
	if asleep: return
	_left = minf(_left + dt, STEP * 2.01)
	while _left >= STEP * 0.99:
		_left -= STEP
		_step()
	_lay()

func _step() -> void:
	age += STEP
	if age < TWITCH and randf() < 0.05:
		var side: String = "L" if randf() < 0.5 else "R"
		_was[ARM[side][2]] -= Vector3(randf_range(-1, 1), randf_range(0, 1.5), randf_range(-1, 1)) * (TWITCH - age) * STEP
	var from := at.duplicate()
	for i in at.size():
		var v := (at[i] - _was[i]).limit_length(14.0 * STEP) * 0.995
		_was[i] = at[i]
		at[i] += v + Vector3.DOWN * 9.81 * STEP * STEP
	# Nobody balances on their backside.
	var lean: Vector3 = at[CHEST] - at[HIP]
	if lean.y > 0.13 and age > 0.15:
		var flat := Vector3(lean.x, 0, lean.z)
		if flat.length() > 0.02: _topple = flat.normalized()
		at[CHEST] += _topple * 9.0 * STEP * STEP
		at[HEAD] += _topple * 9.0 * STEP * STEP
	for k in 5:
		for l: Array in _links:
			var gap: Vector3 = at[l[1]] - at[l[0]]
			var far := gap.length()
			var part: Vector3 = gap * (0.5 * (far - l[2]) / maxf(far, 0.001))
			at[l[0]] += part
			at[l[1]] -= part
		for l: Array in _apart:
			var gap: Vector3 = at[l[1]] - at[l[0]]
			var far := gap.length()
			if far < l[2]:
				var part: Vector3 = gap * (0.5 * (far - l[2]) / maxf(far, 0.001))
				at[l[0]] += part
				at[l[1]] -= part
	var moved := 0.0
	for i in at.size():
		if not _uses(i): continue
		# The heavy parts are checked every step, the arms by turns.
		if i in [CHEST, HIP, HEAD] or (i + _count) % 2 == 0:
			_bump(i, _seen[i])
			_seen[i] = at[i]
		moved = maxf(moved, at[i].distance_to(from[i]))
	_still = _still + 1 if moved < 0.0022 else 0
	_count += 1
	asleep = age > 1.0 and (_still > 14 and lean.y < 0.16 or age > 7.0)

func _uses(i: int) -> bool:
	if i < EL: return true
	var gone: int = rig.arms["L" if i < ER else "R"].gone
	return gone == 0 or (gone == 1 and i in [EL, ER])

func _bump(i: int, from: Vector3) -> void:
	var fat: float = FAT[i]
	var move := at[i] - from
	if move.length() > 0.012:       # walls
		_stop(i, war.ray(from, at[i] + move.normalized() * fat), fat)
	_stop(i, war.ray(at[i] + Vector3.UP * 0.3, at[i] + Vector3.DOWN * fat), fat)

func _stop(i: int, hit: Dictionary, fat: float) -> void:
	if not hit: return
	var deep: float = fat - (at[i] - hit.position).dot(hit.normal)
	if deep <= 0.0: return
	var v := at[i] - _was[i]
	at[i] += hit.normal * minf(deep, 0.25)
	_was[i] = at[i] - v.slide(hit.normal) * 0.45

func middle() -> Vector3: return (at[CHEST] + at[HIP]) / 2.0

## Puts the model where the points are.
func _lay() -> void:
	var turn := _frame(at[CHEST] - at[HIP], at[SR] - at[SL]) * _turn
	rig.global_transform = Transform3D(turn, at[CHEST] - turn * REST[CHEST])
	var into := turn.inverse()
	var to := (into * (at[HEAD] - at[CHEST])).normalized()
	rig.turn_head(Basis(Quaternion((REST[HEAD] - REST[CHEST]).normalized(), to)) * Basis(Vector3.UP, _loll * smoothstep(0.1, 0.7, age)))
	var up := into * Vector3.UP
	for side: String in ARM:
		var a: Rig.Arm = rig.arms[side]
		if a.gone > 1: continue
		var elbow := into * (at[ARM[side][1]] - rig.global_position)
		var wrist := into * (at[ARM[side][2]] - rig.global_position)
		var fore := (wrist - elbow).normalized()
		var hinge := (elbow - a.shoulder).cross(wrist - elbow)
		var last: Vector3 = _hinge[side]
		if last == Vector3.ZERO: last = a.shoulder.cross(a.bend) if hinge.length() < 0.01 else hinge.normalized()
		hinge = last if hinge.length() < 0.01 else hinge.normalized() * (-1.0 if hinge.dot(last) < 0.0 else 1.0)
		_hinge[side] = last.lerp(hinge, 0.3).normalized()
		# Hands lie flat once the arm is down.
		var fingers := fore.lerp(fore.slide(up), 0.6)
		var look := Rig.palm(fingers if fingers.length() > 0.1 else fore, up if absf(fore.dot(up)) < 0.8 else a.out)
		rig.limb(a, elbow, wrist, look.get_rotation_quaternion(), _hinge[side])
