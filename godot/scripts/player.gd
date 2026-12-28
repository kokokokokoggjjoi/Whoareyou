class_name Player
extends Soldier
## You. Moves by pushing off things with your hands, using the original game's numbers.

const ARM_LENGTH := 1.5         # how far a hand can be from your head
const JUMP_POWER := 1.1         # bigger = your push gives you more speed
const MAX_SPEED := 6.5          # the fastest a push can throw you
const MIN_SPEED := 0.4          # slower pushes just stop you
const SLIP := 0.03              # 0 = hands stick completely, 1 = ice
const LET_GO := 1.0             # a hand stuck this far from your real hand lets go
const HAND_RADIUS := 0.05
const HAND_OFFSET := Vector3(0, 0, -0.04)
const SAMPLES := 8
const GRAVITY := 9.81
const SNAP := 45.0
const SMOOTH := 120.0           # degrees a second
const RESPAWN := 4.0
const EYES := 1.0               # height you drop in from
const TOUCH := {slide = 0.13, fore = 0.17, slot = 0.28, loose = 0.38}      # how close a hand must be to grab each
const HELP := "MONKEY WAR\nhold GRIP to grab: rifle over your right shoulder, pistol on your right hip\nempty?  A drops the mag, grab a new one from your left hip,\npush it in, then pull the slide back\nthree-lines button: menu"

class Hand:
	var side: String
	var controller: XRController3D
	var ball := Vector3.ZERO    # where the hand really is, which walls can stop
	var touching := false
	var normal := Vector3.UP
	var gun: Gun
	var mag: MeshInstance3D     # a magazine or rocket being carried
	var mag_kind := 0
	var mag_rounds := 0
	var helping: Gun            # the other hand's gun, when this hand is on its slide or front grip
	var on_slide := false
	var start := 0.0            # where along the gun the slide was grabbed
	var speed := Vector3.ZERO
	var closed := false
	var label := Label3D.new()

	func full() -> bool: return gun != null or mag != null or helping != null

## Somewhere on your body that a gun can hang. Measured from your head, with -z the way your body faces.
class Slot:
	var at: Vector3
	var look: Basis
	var small: bool             # pistols only
	var gun: Gun

	func _init(a: Vector3, l: Basis, s: bool) -> void:
		at = a
		look = l
		small = s

var origin := XROrigin3D.new()
var camera := XRCamera3D.new()
var hands: Array[Hand] = []
var slots: Array[Slot] = [
	Slot.new(Vector3(0.25, -0.42, -0.02), Basis(Vector3.RIGHT, -1.4), true),
	Slot.new(Vector3(0.2, -0.08, 0.2), Basis(Vector3.RIGHT, 1.4), false),
	Slot.new(Vector3(-0.2, -0.08, 0.2), Basis(Vector3.RIGHT, 1.4), false),
]
const POUCH := Vector3(-0.25, -0.42, -0.04)
var velocity := Vector3.ZERO
var smooth_turn := false
var sticky := false             # grip is press-to-grab, press-to-drop
## Tests put button values here, for example {right_trigger = 1.0}.
var fake := {}

var _body := CharacterBody3D.new()
var _sweep := PhysicsShapeQueryParameters3D.new()
var _speeds: Array[Vector3] = []
var _was := {}
var _stick_ready := true
var _rig: Rig
var _reflection: Rig
var _facing := 0.0
var _last_kind := Guns.AR
var _pouch: Array[MeshInstance3D] = []
var _wrist := Label3D.new()
var _message := Label3D.new()
var _red: MeshInstance3D
var _red_until := 0.0
var _help_until := 20.0

func _init(w: War) -> void:
	war = w
	head_radius = 0.16
	body_radius = 0.2

func _ready() -> void:
	add_child(origin)
	origin.add_child(camera)
	camera.near = 0.05
	camera.far = 200
	camera.position.y = 1.0
	camera.current = true
	for side in ["L", "R"]:
		var h := Hand.new()
		h.side = side
		h.controller = XRController3D.new()
		h.controller.tracker = "left_hand" if side == "L" else "right_hand"
		h.controller.pose = "aim"
		h.controller.position = Vector3(-0.25 if side == "L" else 0.25, 0.7, -0.35)
		origin.add_child(h.controller)
		hands.append(h)

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.12
	capsule.height = 0.72
	shape.shape = capsule
	shape.position.y = -0.24    # from just above the eyes to the bottom of the body
	_body.add_child(shape)
	_body.collision_layer = 0
	_body.collision_mask = War.WORLD
	_body.top_level = true
	add_child(_body)
	var ball := SphereShape3D.new()
	ball.radius = HAND_RADIUS
	_sweep.shape = ball
	_sweep.collision_mask = War.WORLD

	for kind in Guns.STATS.size():      # what you'd get from the pouch on your left hip
		var m := Guns.part(kind, "_Mag")
		m.top_level = true
		add_child(m)
		_pouch.append(m)
	for label: Array in [[hands[0].label, 0.0004], [hands[1].label, 0.0004], [_wrist, 0.0005], [_message, 0.0014]]:
		label[0].font_size = 64
		label[0].outline_size = 16
		label[0].pixel_size = label[1]
		label[0].billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label[0].no_depth_test = true
		label[0].top_level = true
		add_child(label[0])

	# A see-through red ball around your head, shown when you're hit.
	_red = MeshInstance3D.new()
	var bubble := SphereMesh.new()
	bubble.radius = 0.3
	bubble.height = 0.6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.albedo_color = Color(0.8, 0.1, 0.1, 0.35)
	bubble.material = m
	_red.mesh = bubble
	camera.add_child(_red)

	_rig = Rig.new()
	_reflection = Rig.new()
	for r: Rig in [_rig, _reflection]:
		r.top_level = true
		r.wear(team)
		add_child(r)
	_rig.prepare()
	_rig.head_mesh.visible = false      # you'd be looking at the inside of it
	spawn()

func head_at() -> Vector3: return camera.global_position
func body_bottom() -> Vector3: return camera.global_position + Vector3.DOWN * 0.5

# --- Buttons

func _value(h: int, action: String) -> float:
	var key := ("left_" if h == 0 else "right_") + action
	if fake.has(key):
		return float(fake[key])
	if action == "trigger" or action == "grip":
		return hands[h].controller.get_float(action)
	return 1.0 if hands[h].controller.is_button_pressed(action) else 0.0

## True once, when a button or trigger goes down.
func _pressed(h: int, action: String) -> bool:
	var key := "%d%s" % [h, action]
	var before: bool = _was.get(key, false)
	_was[key] = _value(h, action) > (0.35 if before else 0.55)
	return _was[key] and not before

func _buzz(h: int, strength: float, seconds: float) -> void:
	hands[h].controller.trigger_haptic_pulse("haptic", 0.0, strength, seconds, 0.0)

# --- Life

func join(t: int) -> void:
	team = t
	_rig.wear(t)
	_reflection.wear(t)
	spawn()

func spawn() -> void:
	go_to_base()
	for h in hands:
		if h.gun != null: h.gun.queue_free()
		if h.mag != null: h.mag.queue_free()
		h.gun = null
		h.mag = null
		h.helping = null
	for s in slots:
		if s.gun != null: s.gun.queue_free()
		s.gun = null
	slots[0].gun = _own(Gun.new(Guns.PISTOL))
	slots[1].gun = _own(Gun.new(Guns.AR))
	_last_kind = Guns.AR
	revive()

func go_to_base() -> void:
	teleport(war.spawn_point(team) + Vector3.UP * EYES, 0.0 if team == 0 else PI)

func _own(gun: Gun) -> Gun:
	gun.top_level = true
	add_child(gun)
	return gun

func on_hurt() -> void:
	_red_until = war.now + 0.15
	_buzz(0, 0.6, 0.12)

func on_died(way: Vector3, _head: bool, blast: bool) -> void:
	war.gore.spray(chest(), way, 40, 4.0)
	if blast:
		war.gore.chunks(chest(), way, 7, 5.0)
	for i in 2:
		_let_go(i)
		_buzz(i, 1.0, 0.4)

# --- Moving

func teleport(head: Vector3, facing: float) -> void:
	_turn(facing - camera.global_rotation.y)
	origin.global_position += head - camera.global_position
	_body.global_position = head
	velocity = Vector3.ZERO
	_speeds.clear()
	for h in hands:
		h.ball = _target(h)
		h.touching = false
	_facing = facing

func _shift(by: Vector3) -> void:
	origin.global_position += by
	_body.global_position += by
	for h in hands:
		h.ball += by

func _turn(radians: float) -> void:
	var head := camera.global_position
	origin.global_basis = Basis(Vector3.UP, radians) * origin.global_basis
	origin.global_position += head - camera.global_position
	for h in hands:
		h.ball = head + (h.ball - head).rotated(Vector3.UP, radians)
	velocity = velocity.rotated(Vector3.UP, radians)
	for i in _speeds.size():
		_speeds[i] = _speeds[i].rotated(Vector3.UP, radians)

func _target(h: Hand) -> Vector3:
	var head := camera.global_position
	var at := h.controller.global_transform * HAND_OFFSET
	return head + (at - head).limit_length(ARM_LENGTH)

## Moves a hand until something stops it. Returns true if something did.
func _reach(h: Hand, to: Vector3, slip: float) -> bool:
	var space := get_world_3d().direct_space_state
	var start := h.ball
	if h.touching and (to - start).dot(h.normal) > 0.0005:
		start += h.normal * 0.01        # lifting off
	_sweep.transform = Transform3D(Basis.IDENTITY, start)
	_sweep.motion = to - start
	var part := space.cast_motion(_sweep)
	if part.is_empty() or part[1] >= 1.0:
		h.ball = to
		return false
	h.ball = start + _sweep.motion * maxf(0.0, part[0] - 0.001)
	_sweep.transform.origin = start + _sweep.motion * part[1]
	_sweep.motion = Vector3.ZERO
	var rest := space.get_rest_info(_sweep)
	if rest:
		h.normal = rest.normal
	if slip > 0.0:
		var along := (to - h.ball).slide(h.normal) * slip
		_sweep.transform.origin = h.ball + h.normal * 0.004
		_sweep.motion = along
		part = space.cast_motion(_sweep)
		if not part.is_empty():
			h.ball += along * part[0]
	return true

func _move_body(by: Vector3) -> Vector3:
	var normal := Vector3.ZERO
	for i in 4:
		var hit := _body.move_and_collide(by, false, 0.005)
		if hit == null:
			break
		normal = hit.get_normal()
		by = hit.get_remainder()
		if normal.y > 0.6:      # the ground stops a fall; it doesn't turn it into a slide
			by.y = maxf(by.y, 0.0)
		by = by.slide(normal)
		velocity = velocity.slide(normal) if velocity.dot(normal) < 0.0 else velocity
		if by.length() < 0.0005:
			break
	return normal

func _locomotion(dt: float) -> void:
	var before := origin.global_position
	# Your real head may have moved since last frame.
	var by := camera.global_position - _body.global_position
	var push := Vector3.ZERO
	var touching := 0
	for h in hands:
		var to := _target(h)
		h.touching = _reach(h, to, SLIP)
		if h.touching:
			push += h.ball - to
			touching += 1
	if touching > 0:
		velocity = Vector3.ZERO
		by += push / touching
	else:
		velocity.y -= GRAVITY * dt
		by += velocity * dt
	var speed := velocity
	var normal := _move_body(by)
	if normal.y > 0.6 and touching == 0:
		# Lying on the ground: skid to a stop, and don't creep down slopes.
		var keep := exp(-5.0 * dt)
		velocity = Vector3(speed.x * keep, 0, speed.z * keep)
		if velocity.length() < 0.15:
			velocity = Vector3.ZERO
	origin.global_position += _body.global_position - camera.global_position

	for h in hands:
		var to := _target(h)
		h.touching = _reach(h, to, 0.0) or h.touching
		if h.ball.distance_to(to) > LET_GO:
			h.ball = to
			h.touching = false

	_speeds.append((origin.global_position - before) / dt)
	if _speeds.size() > SAMPLES:
		_speeds.pop_front()
	if touching > 0:        # this is the speed you leave with if you let go now
		var mean := Vector3.ZERO
		for s in _speeds:
			mean += s
		mean /= _speeds.size()
		if mean.length() > MIN_SPEED:
			velocity = (mean * JUMP_POWER).limit_length(MAX_SPEED)

	var head := camera.global_position
	var half := Land.SQUARE / 2.0
	for axis in [0, 2]:
		if absf(head[axis]) > half:
			var across := Vector3.ZERO
			across[axis] = -signf(head[axis]) * Land.SQUARE
			_shift(across)
	if head.y < -10.0:
		spawn()

func _stick(dt: float) -> void:
	var x: float = fake.get("right_stick", hands[1].controller.get_vector2("primary").x)
	if smooth_turn:
		if absf(x) > 0.2:
			_turn(-x * deg_to_rad(SMOOTH) * dt)
	elif absf(x) < 0.4:
		_stick_ready = true
	elif absf(x) > 0.7 and _stick_ready:
		_stick_ready = false
		_turn(-signf(x) * deg_to_rad(SNAP))

# --- Every frame

func tick(dt: float) -> void:
	_stick(dt)
	_locomotion(dt)
	if _pressed(0, "menu_button") or _pressed(0, "by_button"):
		war.menu.toggle()
	var pulls := [_pressed(0, "trigger"), _pressed(1, "trigger")]
	for i in 2:
		var h := hands[i]
		h.speed = h.speed.lerp((h.ball - h.get_meta("was", h.ball)) / dt, 0.35)
		h.set_meta("was", h.ball)

	_pose(dt)
	if war.menu.visible:
		war.menu.point(hands[1].ball, _aim(1) * Vector3.FORWARD, pulls[1])
	else:
		if not alive() and war.playing and war.now > died_at + RESPAWN:
			spawn()
		heal(dt)
		if alive():
			for i in 2: _grips(i)
			for i in 2: _work(i)
			_place()
			for i in 2: _use(i, pulls[i])
	_place()
	_show()

func _aim(h: int) -> Basis:
	return hands[h].controller.global_basis.orthonormalized()

# --- Grabbing, dropping and reloading

func _spot(at: Vector3) -> Vector3:
	return camera.global_position + Basis(Vector3.UP, _facing) * at

func _grips(i: int) -> void:
	var h := hands[i]
	var before: bool = _was.get("%dgrip" % i, false)
	var pressed := _pressed(i, "grip")
	var released: bool = before and not _was["%dgrip" % i]
	if pressed and not h.full():
		_grab(i)
	elif pressed and sticky and h.helping == null:
		_let_go(i)
	elif released and (not sticky or h.helping != null):
		_let_go(i)

## Takes hold of whatever is nearest, compared to how close it needs to be.
func _grab(i: int) -> void:
	var h := hands[i]
	var other := hands[1 - i]
	var best := [1.0, Callable()]
	var offer := func(at: Vector3, kind: String, action: Callable) -> void:
		var d: float = h.ball.distance_to(at) / TOUCH[kind]
		if d < best[0]:
			best[0] = d
			best[1] = action
	if other.gun != null:
		var g := other.gun
		if g.has_slide():
			offer.call(g.to_global(g.stats.slide), "slide", func() -> void:
				h.helping = g
				h.on_slide = true
				h.start = g.to_local(h.ball).z - (g.stats.pull * 1.3 if g.locked else 0.0))
		if g.stats.fore != Vector3.INF:
			offer.call(g.to_global(g.stats.fore), "fore", func() -> void:
				h.helping = g
				h.on_slide = false)
	for l in war.loose:
		var take := func() -> void:
			war.take(l)
			if l.gun != null:
				_hold(h, l.gun)
			else:
				_carry(h, l.kind, l.rounds)
		offer.call(l.global_position, "loose", take)
		if l.gun != null:       # anywhere along the barrel will do
			offer.call(l.to_global(l.gun.stats.muzzle * 0.6), "loose", take)
	for s in slots:
		if s.gun != null:
			offer.call(_spot(s.at), "slot", func() -> void:
				_hold(h, s.gun)
				s.gun = null)
	offer.call(_spot(POUCH), "slot", func() -> void:
		var kind := other.gun.kind if other.gun != null else _last_kind
		_carry(h, kind, Guns.STATS[kind].mag))
	if best[1].is_valid():
		best[1].call()
		war.effects.play("clack", h.ball, 0.4)
		_buzz(i, 0.4, 0.05)

func _hold(h: Hand, gun: Gun) -> void:
	if gun.get_parent() == null:
		_own(gun)
	h.gun = gun
	_last_kind = gun.kind

func _carry(h: Hand, kind: int, rounds: int) -> void:
	h.mag = Guns.part(kind, "_Mag")
	h.mag.top_level = true
	add_child(h.mag)
	h.mag_kind = kind
	h.mag_rounds = rounds

## Opens a hand: a gun goes on your body if there's a free place right there, or else it drops.
func _let_go(i: int) -> void:
	var h := hands[i]
	if h.helping != null:
		if h.on_slide and is_instance_valid(h.helping):
			if h.helping.pulled > 0.75:
				if h.helping.chambered:
					war.gore.fling(h.helping.to_global(h.helping.stats.port), h.helping.global_basis * Vector3(1.2, 1.2, 0), 0.018, Gore.BRASS, false)
				h.helping.rack()
				war.effects.play("slide", h.ball, 0.8)
				_buzz(1 - i, 0.6, 0.05)
			h.helping.pulled = 0.0
		h.helping = null
	if h.gun != null:
		var gun := h.gun
		h.gun = null
		if hands[1 - i].helping == gun:
			hands[1 - i].helping = null
		if alive():
			for s in slots:
				if s.gun == null and (gun.kind == Guns.PISTOL or not s.small) and h.ball.distance_to(_spot(s.at)) < TOUCH.slot:
					s.gun = gun
					war.effects.play("clack", h.ball, 0.4)
					_buzz(i, 0.3, 0.05)
					return
		war.drop_gun(gun, gun.global_transform, h.speed)
	if h.mag != null:
		war.drop_mag(h.mag_kind, h.mag_rounds, h.ball, h.speed)
		h.mag.queue_free()
		h.mag = null

## Both hands on one gun: pushing in a magazine, and pulling the slide.
func _work(i: int) -> void:
	var h := hands[i]
	var g := hands[1 - i].gun
	if h.helping != null and h.helping != g:
		h.helping = null
	if h.helping != null and h.on_slide:
		var was := g.pulled
		g.pulled = clampf((g.to_local(h.ball).z - h.start) / (g.stats.pull * 1.3), 0.0, 1.0)
		if was < 0.75 and g.pulled >= 0.75:
			war.effects.play("click", h.ball, 0.7)
			_buzz(i, 0.5, 0.04)
	if h.mag != null and g != null and g.kind == h.mag_kind and g.mag == Guns.NONE and h.ball.distance_to(g.to_global(g.stats.seat)) < 0.13:
		g.insert(h.mag_rounds)
		h.mag.queue_free()
		h.mag = null
		war.effects.play("clack", h.ball, 0.9)
		_buzz(0, 0.6, 0.06)
		_buzz(1, 0.6, 0.06)
	if h.gun != null:
		var drop := _pressed(i, "ax_button")
		if i == 1:
			drop = _pressed(i, "by_button") or drop
		if drop and h.gun.has_slide() and h.gun.mag != Guns.NONE:
			war.drop_mag(h.gun.kind, h.gun.eject(), h.gun.to_global(h.gun.stats.seat + Vector3.DOWN * 0.08), h.speed)
			war.effects.play("click", h.ball, 0.8)
			_buzz(i, 0.4, 0.04)

func _use(i: int, pull: bool) -> void:
	var h := hands[i]
	var g := h.gun
	if g == null or not war.fighting():
		return
	if g.try_fire(war.now, _was.get("%dtrigger" % i, false), pull):
		var steady := hands[1 - i].helping == g and not hands[1 - i].on_slide
		var way := g.global_basis * Vector3.FORWARD
		var from: Vector3 = h.ball + g.global_basis.y * g.stats.muzzle.y
		war.fire(self, g, from if war.can_see(h.ball, from) else h.ball, g.to_global(g.stats.muzzle), way, -g.stats.spread * 0.6 if steady else 0.0)
		_buzz(i, 1.0 if g.kind == Guns.RPG else 0.5, 0.25 if g.kind == Guns.RPG else 0.05)
	elif pull and not g.ready_to_fire():
		war.effects.play("click", h.ball, 0.6)

## Puts every gun and magazine where the hands and body are.
func _place() -> void:
	for i in 2:
		var h := hands[i]
		if h.gun != null:
			var aim := _aim(i)
			var o := hands[1 - i]
			if o.helping == h.gun and not o.on_slide and o.ball.distance_to(h.ball) > 0.08:
				# Point it from one hand to the other.
				var toward := o.ball - h.ball
				if toward.normalized().dot(-aim.z) > 0.3:
					aim = Basis.looking_at(toward, aim.y) * Basis.looking_at(h.gun.stats.fore, Vector3.UP).inverse()
			h.gun.global_transform = Transform3D(aim, h.ball)
		if h.mag != null:
			h.mag.global_transform = Transform3D(_aim(i), h.ball)
	for s in slots:
		if s.gun != null:
			s.gun.global_transform = Transform3D(Basis(Vector3.UP, _facing) * s.look, _spot(s.at))
	var kind := _last_kind
	for h in hands:
		if h.gun != null: kind = h.gun.kind
	for k in _pouch.size():
		_pouch[k].visible = k == kind and alive() and not war.menu.visible
		_pouch[k].global_transform = Transform3D(Basis(Vector3.UP, _facing) * Basis(Vector3.RIGHT, 1.2 if k == Guns.RPG else 0.0), _spot(POUCH))

func _status(g: Gun, i: int) -> String:
	var hip := "grab one at your left hip"
	if g.kind == Guns.RPG:
		return "LOADED" if g.mag > 0 else "NO ROCKET\n%s,\npush it in the front" % hip
	if g.chambered:
		return "%d / %d" % [g.rounds(), g.stats.mag] if g.mag != Guns.NONE else "1 LEFT, NO MAG\n" + hip
	if g.mag == Guns.NONE:
		return "NO MAG\n" + hip
	return "PULL THE SLIDE" if g.mag > 0 else "EMPTY\n%s drops the mag" % ("A" if i == 1 else "X")

func _pose(dt: float) -> void:
	var head := camera.global_transform
	_facing = lerp_angle(_facing, head.basis.get_euler().y, 1.0 - exp(-7.0 * dt))
	_rig.global_transform = Transform3D(Basis(Vector3.UP, _facing), head.origin + head.basis * Vector3(0, -0.02, 0.07))
	var into := _rig.global_basis.inverse()
	_rig.turn_head(into * head.basis.orthonormalized())
	for h in hands:
		var aim := into * h.controller.global_basis.orthonormalized()
		var out := Vector3.LEFT if h.side == "L" else Vector3.RIGHT
		var fingers := aim * Vector3.FORWARD
		var back := aim * (out if h.full() else out + Vector3.UP)
		if h.full() != h.closed:
			h.closed = h.full()
			for r: Rig in [_rig, _reflection]:
				if h.closed: r.grip(h.side)
				else: r.release(h.side)
		if h.touching and not h.full():      # lay the palm flat on what it touches
			back = into * h.normal
			var flat := fingers.slide(back)
			fingers = flat.normalized() if flat.length() > 0.1 else fingers
		var wrist := _rig.to_local(h.ball) - fingers * 0.07
		_rig.reach(h.side, wrist, Vector3(out.x, -0.6, 0.5), fingers, back)

	# The mirror on the arch is really a second animal standing behind it.
	var spot := head.origin - Land.MIRROR
	_reflection.visible = spot.x < 0.0 and spot.length() < 7.0
	if _reflection.visible:
		_reflection.copy_from(_rig)
		var flip := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3(2.0 * Land.MIRROR.x, 0, 0))
		_reflection.global_transform = flip * _rig.global_transform

func _show() -> void:
	var open := war.menu.visible
	for i in 2:
		var h := hands[i]
		if h.gun != null:
			h.gun.visible = not open
			h.gun.rotate_object_local(Vector3.RIGHT, h.gun.kick * 0.07)
			h.label.text = _status(h.gun, i)
			h.label.global_position = h.ball + Vector3.UP * 0.24
		h.label.visible = h.gun != null and not open
	for s in slots:
		if s.gun != null: s.gun.visible = not open and alive()
	_wrist.visible = not open
	_wrist.text = "HEALTH %d\n%s" % [ceili(health), war.score_line()]
	_wrist.modulate = Color(1, 0.35, 0.3) if health < 35 else Color.WHITE
	_wrist.global_position = hands[0].ball + Vector3.UP * (0.36 if hands[0].gun != null else 0.16)
	var words := war.banner
	if words == "" and not alive():
		words = "KNOCKED OUT\nback in %d" % maxi(1, ceili(died_at + RESPAWN - war.now))
	if words == "" and war.now < _help_until:
		words = HELP
	_message.visible = words != "" and not open
	_message.text = words
	_message.global_position = camera.global_position + Basis(Vector3.UP, camera.global_rotation.y) * Vector3(0, 0.35, -2)
	_red.visible = not alive() or war.now < _red_until
