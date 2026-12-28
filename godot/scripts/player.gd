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
const HELP := "MONKEY WAR\nright trigger: shoot     left trigger: reload\nB: change gun     three-lines button: menu"

class Hand:
	var side: String
	var controller: XRController3D
	var ball := Vector3.ZERO    # where the hand really is, which walls can stop
	var touching := false
	var normal := Vector3.UP

var origin := XROrigin3D.new()
var camera := XRCamera3D.new()
var hands: Array[Hand] = []
var velocity := Vector3.ZERO
var animal := 0
var smooth_turn := false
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
var _held: Array[Guns.Held] = []
var _guns: Array[MeshInstance3D] = []
var _rocket: MeshInstance3D
var _gun := Guns.AR
var _ammo := Label3D.new()
var _wrist := Label3D.new()
var _message := Label3D.new()
var _red: MeshInstance3D
var _red_until := 0.0
var _help_until := 12.0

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

	for kind in Guns.STATS.size():
		_held.append(Guns.Held.new(kind))
		var gun := Guns.model(Guns.PARTS[kind])
		gun.top_level = true
		add_child(gun)
		_guns.append(gun)
	_rocket = Guns.model(Guns.ROCKET)
	_rocket.position = Guns.ROCKET_IN_TUBE
	_guns[Guns.RPG].add_child(_rocket)
	for label: Array in [[_ammo, 0.0004], [_wrist, 0.0005], [_message, 0.0016]]:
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

	_choose(0)
	spawn()

func head_at() -> Vector3: return camera.global_position
func body_bottom() -> Vector3: return camera.global_position + Vector3.DOWN * 0.5

# --- Buttons

func _value(h: int, action: String) -> float:
	var key := ("left_" if h == 0 else "right_") + action
	if fake.has(key):
		return float(fake[key])
	if action == "trigger":
		return hands[h].controller.get_float("trigger")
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
	var at := war.spawn_point(team)
	teleport(at + Vector3.UP * EYES, 0.0 if team == 0 else PI)
	for g in _held:
		g.refill()
	revive()

func on_hurt() -> void:
	_red_until = war.now + 0.15
	_buzz(0, 0.6, 0.12)

func on_died() -> void:
	_buzz(0, 1.0, 0.4)
	_buzz(1, 1.0, 0.4)

func next_animal() -> void:
	_choose((animal + 1) % Rig.ANIMALS.size())

func _choose(which: int) -> void:
	animal = which
	for old: Rig in [_rig, _reflection]:
		if old != null:
			old.queue_free()
	_rig = Rig.new(Rig.ANIMALS[which])
	_reflection = Rig.new(Rig.ANIMALS[which])
	for r: Rig in [_rig, _reflection]:
		r.top_level = true
		r.grip("R")
		r.wear(team)
		add_child(r)
	_rig.head_mesh.visible = false      # you'd be looking at the inside of it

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
	if _pressed(0, "ax_button"):
		next_animal()
	var a := _pressed(1, "ax_button")
	var pull := _pressed(1, "trigger")
	var change := _pressed(1, "by_button")
	var reload := _pressed(0, "trigger")

	_pose(dt)
	if war.menu.visible:
		war.menu.point(hands[1].ball, _aim() * Vector3.FORWARD, pull)
	else:
		if a and alive():
			var at := war.spawn_point(team)
			teleport(at + Vector3.UP * EYES, 0.0 if team == 0 else PI)
		if not alive() and war.playing and war.now > died_at + RESPAWN:
			spawn()
		heal(dt)
		if alive():
			_use_gun(pull, change, reload)
	_show()

func _aim() -> Basis:
	return hands[1].controller.global_basis.orthonormalized()

func _use_gun(pull: bool, change: bool, reload: bool) -> void:
	var hand := hands[1].ball
	var g := _held[_gun]
	if g.tick(war.now):
		war.effects.play("click", hand, 0.6)
	if change:
		g.reloading = false     # it starts over when you draw it again
		_gun = (_gun + 1) % _held.size()
		g = _held[_gun]
		if g.ammo == 0:
			g.reload(war.now)
		war.effects.play("click", hand, 0.6)
	if reload and g.reload(war.now):
		war.effects.play("click", hand, 0.6)
	if not war.fighting():
		return
	if g.try_fire(war.now, _was.get("1trigger", false), pull):
		var aim := _aim()
		war.fire(self, g.stats, g.kind, hand, hand + aim * g.stats.muzzle, aim * Vector3.FORWARD)
		_buzz(1, 1.0 if g.kind == Guns.RPG else 0.5, 0.25 if g.kind == Guns.RPG else 0.05)
	elif pull and g.reloading:
		war.effects.play("click", hand, 0.4)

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
		var back := aim * (out if h.side == "R" else out + Vector3.UP)
		if h.touching and h.side == "L":      # lay the palm flat on what it touches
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
	var hand := hands[1].ball
	var open := war.menu.visible
	for i in _guns.size():
		_guns[i].visible = alive() and i == _gun and not open
	_guns[_gun].global_transform = Transform3D(_aim(), hand)
	_rocket.visible = _held[Guns.RPG].ammo > 0
	var g := _held[_gun]
	_ammo.visible = alive() and not open
	_ammo.text = "%s\n%s" % [g.stats.name, "RELOADING" if g.reloading else "%d / %d" % [g.ammo, g.stats.mag]]
	_ammo.global_position = hand + Vector3.UP * 0.2
	_wrist.visible = not open
	_wrist.text = "HEALTH %d\n%s" % [ceili(health), war.score_line()]
	_wrist.modulate = Color(1, 0.35, 0.3) if health < 35 else Color.WHITE
	_wrist.global_position = hands[0].ball + Vector3.UP * 0.14
	var words := war.banner
	if words == "" and not alive():
		words = "KNOCKED OUT\nback in %d" % maxi(1, ceili(died_at + RESPAWN - war.now))
	if words == "" and war.now < _help_until:
		words = HELP
	_message.visible = words != "" and not open
	_message.text = words
	_message.global_position = camera.global_position + Basis(Vector3.UP, camera.global_rotation.y) * Vector3(0, 0, -2)
	_red.visible = not alive() or war.now < _red_until
