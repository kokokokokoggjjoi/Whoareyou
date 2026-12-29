class_name Pose
extends RefCounted
## Where one person's head and hands are at one moment, and what they're holding. Packs down to 72 bytes.

enum { NOTHING, GUN, AMMO, THING, MOUNT, HELP }
const THINGS := ["grenade", "canister", "banana"]
const SIZE := 72
const PLACE := 300.0            # steps in a metre. Whole numbers up to 32767 have to reach past the map's edge
const ARM := 8000.0

class Held:                     # one hand
	var ball: Vector3
	var aim: Quaternion         # the hand, or the gun in it
	var pull := 0.0
	var squeeze := 0.0
	var touching := false
	var up := Vector3.UP
	var item := NOTHING
	var kind := 0               # which gun, ammunition, thing or mount. For HELP: 0 = front grip, 1 = slide
	var state := 0              # a gun: 1 = has a magazine, 2 = slide locked back. A grenade: 1 = the pin is out
	var pulled := 0.0           # its slide

var t := 0.0
var life := 0
var alive := true
var in_lobby := true
var menu := false
var lefty := false
var head: Vector3
var look: Quaternion
var hands: Array[Held] = [Held.new(), Held.new()]
var slots := [-1, -1, -1, -1]

static func of(p: Player, when: float) -> Pose:
	var o := Pose.new()
	o.t = when
	o.life = p.life
	o.alive = p.alive()
	o.in_lobby = p.war.in_lobby
	o.menu = p.war.menu.visible
	o.lefty = p.lefty
	o.head = p.head_at()
	o.look = p.camera.global_basis.get_rotation_quaternion()
	for i in 2:
		var h := p.hands[i]
		var q := o.hands[i]
		q.ball = h.ball
		q.aim = h.aim.get_rotation_quaternion()
		q.pull = h.pull
		q.squeeze = h.squeeze
		q.touching = h.touching
		q.up = h.up
		if h.gun != null:
			q.item = GUN
			q.kind = h.gun.kind
			q.aim = h.gun.global_basis.get_rotation_quaternion()
			q.state = int(h.gun.mag != Guns.NONE) + 2 * int(h.gun.locked)
			q.pulled = h.gun.pulled
		elif h.mag != null:
			q.item = AMMO
			q.kind = h.mag_kind
		elif h.thing != null:
			q.item = THING
			q.kind = THINGS.find(h.thing.what)
			q.state = int(h.thing.armed)
		elif h.mount != null:
			q.item = MOUNT
			q.kind = h.mount.team
			q.aim = h.mount.gun.global_basis.get_rotation_quaternion()
		elif h.helping != null:
			q.item = HELP
			q.kind = int(h.on_slide)
	for i in 4: o.slots[i] = p.slots[i].gun.kind if p.slots[i].gun != null else -1
	return o

func pack() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(SIZE)
	b.encode_u32(0, int(t * 1000.0))
	b[4] = life & 255
	b[5] = int(alive) + 2 * int(in_lobby) + 4 * int(menu) + 8 * int(lefty)
	_place(b, 6, head, PLACE)
	_turn(b, 12, look)
	for i in 2:
		var q := hands[i]
		var at := 18 + i * 25
		_place(b, at, q.ball - head, ARM)
		_turn(b, at + 6, q.aim)
		b[at + 12] = int(clampf(q.pull, 0, 1) * 255.0)
		b[at + 13] = int(clampf(q.squeeze, 0, 1) * 255.0)
		_place(b, at + 14, q.up, 30000.0)
		b[at + 20] = q.item + 128 * int(q.touching)
		b[at + 21] = q.kind & 255
		b[at + 22] = q.state
		b[at + 23] = int(clampf(q.pulled, 0, 1) * 255.0)
	for i in 4: b[68 + i] = slots[i] + 1
	return b

## Null if it makes no sense.
static func unpack(b: PackedByteArray) -> Pose:
	if b.size() != SIZE: return null
	var o := Pose.new()
	o.t = b.decode_u32(0) / 1000.0
	o.life = b[4]
	o.alive = b[5] & 1
	o.in_lobby = b[5] & 2
	o.menu = b[5] & 4
	o.lefty = b[5] & 8
	o.head = _placed(b, 6, PLACE)
	o.look = _turned(b, 12)
	for i in 2:
		var q := o.hands[i]
		var at := 18 + i * 25
		q.ball = o.head + _placed(b, at, ARM)
		q.aim = _turned(b, at + 6)
		q.pull = b[at + 12] / 255.0
		q.squeeze = b[at + 13] / 255.0
		q.up = _placed(b, at + 14, 30000.0)
		q.up = q.up.normalized() if q.up.length() > 0.1 else Vector3.UP
		q.item = b[at + 20] & 127
		q.touching = b[at + 20] & 128
		q.kind = b[at + 21]
		q.state = b[at + 22]
		q.pulled = b[at + 23] / 255.0
		var most: int = [255, Guns.MG - 1, Guns.MG - 1, THINGS.size() - 1, 1, 1][q.item] if q.item <= HELP else -1
		if q.kind > most: return null
		if q.item == AMMO and Guns.STATS[q.kind].feed == "": return null
	for i in 4:
		o.slots[i] = b[68 + i] - 1
		if o.slots[i] >= Guns.MG: return null
	return o

static func _place(b: PackedByteArray, at: int, v: Vector3, steps: float) -> void:
	for i in 3: b.encode_s16(at + i * 2, clampi(roundi(v[i] * steps), -32767, 32767))
static func _placed(b: PackedByteArray, at: int, steps: float) -> Vector3:
	return Vector3(b.decode_s16(at), b.decode_s16(at + 2), b.decode_s16(at + 4)) / steps
static func _turn(b: PackedByteArray, at: int, q: Quaternion) -> void:
	if q.w < 0.0: q = -q
	_place(b, at, Vector3(q.x, q.y, q.z), 32767.0)
static func _turned(b: PackedByteArray, at: int) -> Quaternion:
	var v := _placed(b, at, 32767.0)
	return Quaternion(v.x, v.y, v.z, sqrt(maxf(0.0, 1.0 - v.length_squared()))).normalized()

## Keeps the last second of something that arrives in lumps, and says what lies either side of a moment.
class Track:
	var list: Array = []        # each has a "t"
	func add(o: Object) -> void:
		var i := list.size()
		while i > 0 and list[i - 1].t > o.t: i -= 1
		if i > 0 and list[i - 1].t == o.t: return
		list.insert(i, o)
		while list.size() > 30: list.pop_front()
	## [before, after, how far between them]
	func at(when: float) -> Array:
		if list.is_empty(): return []
		for i in range(list.size() - 1, -1, -1):
			if list[i].t <= when:
				if i == list.size() - 1: return [list[i], list[i], 0.0]
				return [list[i], list[i + 1], (when - list[i].t) / maxf(0.001, list[i + 1].t - list[i].t)]
		return [list[0], list[0], 0.0]

## Works out what time it was over there when what we should be showing now was sent.
## It stays just far enough behind that the next lump has nearly always arrived.
class Clock:
	const LEAST := 0.075
	const MOST := 0.35
	var now := 0.0
	var heard := false
	var behind := LEAST
	var _ahead := 0.0           # their clock compared to ours, for the quickest message lately
	var _late := 0.0            # how much slower the slow ones are
	func hear(sent: float, ours: float) -> void:
		var gap := sent - ours
		if not heard or absf(gap - _ahead) > 2.0:
			heard = true
			_ahead = gap
			_late = 0.0
			behind = LEAST
			now = ours + _ahead - behind
		elif gap > _ahead: _ahead = gap
		else: _ahead = lerpf(_ahead, gap, 0.004)
		_late = maxf(_late * 0.985, _ahead - gap)
	func tick(dt: float, ours: float) -> void:
		behind = move_toward(behind, clampf(LEAST + _late * 1.1, LEAST, MOST), dt * 0.1)
		now += dt
		var off := ours + _ahead - behind - now
		now = now + off if absf(off) > 0.5 else now + off * minf(1.0, dt * 3.0)
