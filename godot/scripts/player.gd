class_name Player
extends Soldier
## You. Moves by pushing off things with your hands, using the original game's numbers.

const ARM_LENGTH := 1.5         # how far a hand can be from your head
const JUMP_POWER := 1.1         # bigger = your push gives you more speed
const MAX_SPEED := 6.5          # the fastest a push can throw you
const MIN_SPEED := 0.4          # slower pushes just stop you
const MOST_PUSH := 9.0         # metres a second your hands can move you, so a hand that comes unstuck doesn't throw you
const HAND_OFFSET := Vector3(0, 0, -0.04)
const SAMPLES := 8
const GRAVITY := 9.81
const SNAP := 45.0
const SMOOTH := 120.0           # degrees a second
const SPIN := 18.0              # radians a second a hand can turn to lie on something
const RESPAWN := 4.0
const EYES := 1.0               # height you drop in from
const TOUCH := {slide = 0.13, fore = 0.17, slot = 0.28, belt = 0.19, loose = 0.38, mount = 0.3}      # how close a hand must be to grab each
const MOST_GRENADES := 3
## Shown one at a time to new players. Each stays until you've done it.
const TIPS := [
	"Push off the ground with your hands to move,\nlike in the original. Go for a run!",
	"There's a rifle over your %s shoulder.\nReach back and hold GRIP to take it.",
	"TRIGGER shoots.\nHold the front of the gun with your other hand to steady it.",
	"Reloading: press A (or X) to drop the empty mag,\ngrip a new one at your %s hip and push it in,\nthen grip the slide, pull it back and let go.",
	"Grenades hang on your chest. Grip one,\npull the TRIGGER to take the pin out, and throw.",
	"The three-lines button opens the menu:\ngame modes, teams, time of day and more.",
]

class Hand:
	var side: String
	var controller: XRController3D
	var ball := Vector3.ZERO    # where the hand really is, which walls can stop
	var touching := false
	var lost := false           # your real hand is inside something. This one waits outside, and doesn't push you
	var normal := Vector3.UP
	var gun: Gun
	var mag: MeshInstance3D     # a magazine or rocket being carried
	var mag_kind := 0
	var mag_rounds := 0
	var thing: Loose            # a grenade, canister or banana
	var mount: Mount            # a machine gun it has hold of
	var anchor := Vector3.ZERO  # where it took hold
	var swing := Vector3.ZERO   # speed compared to your body
	var hit_at := -10.0
	var helping: Gun            # the other hand's gun, when this hand is on its slide or front grip
	var on_slide := false
	var slack := Vector3.ZERO   # what's left of a sudden move, so what you see glides instead of jumping
	var seen := Vector3.ZERO    # where this one was from your head
	var real := Vector3.ZERO    # where your real hand is from your head
	var was_real := Vector3.ZERO
	var start := 0.0            # where along the gun the slide was grabbed
	var speed := Vector3.ZERO
	var turned := false         # you turned this frame, so it's somewhere else now and needn't glide there
	var bend := Quaternion.IDENTITY     # how it's turned from the way your real hand points, to lie on things
	var up := Vector3.UP        # the surface it's lying on
	var flat := 0.0             # how flat it's lying, 0 to 1
	var touched_at := -10.0
	var landed := false
	var printed_at := -10.0
	var curl := Vector3.ZERO    # first finger, second finger and thumb
	var blood := 0.0            # on the palm
	var aim := Basis.IDENTITY   # which way it points
	var pull := 0.0             # the trigger and the grip
	var squeeze := 0.0
	var label: Label3D

	func full() -> bool: return gun != null or mag != null or helping != null or thing != null or mount != null

## Somewhere on your body that a gun can hang. Measured from your head, with -z the way your body faces.
class Slot:
	var at: Vector3
	var look: Basis
	var only: int               # the one kind that fits, or NONE for any
	var gun: Gun

	func _init(a: Vector3, l: Basis, o := Guns.NONE) -> void:
		at = a
		look = l
		only = o

var origin := XROrigin3D.new()
var camera := XRCamera3D.new()
var hands: Array[Hand] = []
## Where guns hang, which way round, and the one kind that fits.
static var HANGS := [[Vector3(0.25, -0.42, -0.02), Basis(Vector3.RIGHT, -1.4), Guns.PISTOL], [Vector3(0.2, -0.08, 0.2), Basis(Vector3.RIGHT, 1.4), Guns.NONE],
	[Vector3(-0.2, -0.08, 0.2), Basis(Vector3.RIGHT, 1.4), Guns.NONE], [Vector3(0, -0.5, 0.2), Basis(Vector3.UP, 1.3), Guns.SHOVEL]]
var slots: Array[Slot] = []
const POUCH := Vector3(-0.25, -0.42, -0.04)
const GRENADES := Vector3(0.1, -0.3, -0.15)
const SIGNAL := Vector3(-0.1, -0.28, -0.15)
## What a hand is busy with, which decides how it's held.
enum { FREE, GRIP, FORE, SLIDE, MOUNT, POINT }
var velocity := Vector3.ZERO
var smooth_turn := false
var sticky := false             # grip is press-to-grab, press-to-drop
var lefty := false
var tunnel := true              # darkens the edges while you move fast
var grenades := MOST_GRENADES
var canisters := 0              # calls to the artillery, earned with kill streaks
var streak := 0
## Tests put button values here, for example {right_trigger = 1.0}.
var fake := {}

var _body := CharacterBody3D.new()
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
var _veil: MeshInstance3D       # the red, the dark and the tunnel around your eyes
var _look: ShaderMaterial
var _red := 0.0
var _dark := 1.0
var _narrow := 0.0
var _belt: Array[MeshInstance3D] = []
var _feed: Array[Label3D] = []
var _bar: MeshInstance3D        # health, on your wrist
var _scope: SubViewport
var _eye := Camera3D.new()
var _lens: MeshInstance3D
var _last_kill := -10.0
var _five_at := 0.0
var _swoosh_at := 0.0
var _went := 0.0                # how far you've moved, for the tips

const VEIL := "shader_type spatial;
render_mode unshaded, blend_mix, cull_front, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float red;
uniform float dark;
uniform float narrow;
uniform vec3 from;
void fragment() {
	vec3 d = normalize(VERTEX);
	float off = acos(clamp(-d.z, -1.0, 1.0));
	vec3 way = normalize((VIEW_MATRIX * vec4(from, 0.0)).xyz + vec3(0.0001));
	float side = 0.35 + 0.65 * smoothstep(-0.2, 0.9, dot(normalize(d.xy + vec2(0.0001)), way.xy));
	float r = red * (0.12 + 0.88 * smoothstep(0.25, 0.85, off)) * side;
	float t = narrow * smoothstep(0.55, 0.85, off);
	float a = max(max(r, t), dark);
	ALBEDO = vec3(0.55, 0.02, 0.02) * r / max(r + t + dark * 3.0, 0.001);
	ALPHA = a;
}"
const LENS := "shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D view : source_color, repeat_disable, filter_linear;
uniform float on;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) discard;
	vec3 c = texture(view, UV).rgb;
	float line = step(abs(p.x), 0.008) + step(abs(p.y), 0.008);
	line += step(abs(p.y), 0.03) * step(0.35, abs(p.x)) + step(abs(p.x), 0.03) * step(0.35, abs(p.y));
	c = mix(c, vec3(0.0), min(line, 1.0));
	c *= smoothstep(1.0, 0.86, r);
	ALBEDO = mix(vec3(0.03, 0.05, 0.07), c, on);
}"

func _init(w: War) -> void:
	war = w
	head_radius = 0.16
	body_radius = 0.2
	title = "YOU"
	for h: Array in HANGS: slots.append(Slot.new(h[0], h[1], h[2]))
	var s: Dictionary = war.record.settings
	smooth_turn = s.smooth
	sticky = s.sticky
	lefty = s.lefty
	tunnel = s.tunnel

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
		h.label = Label3D.new()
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

	for kind in Guns.STATS.size():      # what you'd get from the pouch on your hip
		var m := Guns.part(kind, "_Mag") if Guns.STATS[kind].feed != "" else MeshInstance3D.new()
		m.top_level = true
		add_child(m)
		_pouch.append(m)
	for label: Array in [[hands[0].label, 0.0004], [hands[1].label, 0.0004], [_wrist, 0.0005], [_message, 0.0014]]:
		label[0].font_size = 64
		label[0].outline_size = 16
		label[0].pixel_size = label[1]
		label[0].billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label[0].no_depth_test = true
		label[0].render_priority = 21
		label[0].outline_render_priority = 20
		label[0].top_level = true
		add_child(label[0])

	for i in 4:
		var line := Label3D.new()
		line.font_size = 56
		line.outline_size = 14
		line.pixel_size = 0.0013
		line.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		line.no_depth_test = true
		line.render_priority = 21
		line.outline_render_priority = 20
		line.top_level = true
		add_child(line)
		_feed.append(line)
	for name_: String in ["Grenade", "Canister"]:
		var m := Guns.model(name_)
		if name_ == "Grenade": m.add_child(Guns.model("Pin"))
		m.top_level = true
		add_child(m)
		_belt.append(m)
	_bar = MeshInstance3D.new()
	var strip := QuadMesh.new()
	strip.size = Vector2(0.12, 0.016)
	_bar.mesh = strip
	_bar.material_override = _shader("shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, fog_disabled, shadows_disabled;
uniform float full;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec3 c = mix(vec3(0.9, 0.12, 0.08), vec3(0.25, 0.85, 0.3), smoothstep(0.25, 0.7, full));
	ALBEDO = UV.x < full ? c : vec3(0.05);
	ALPHA = 0.9;
}")
	_bar.top_level = true
	add_child(_bar)

	# Shown around your eyes when you're hurt, moving fast or waking up.
	_veil = MeshInstance3D.new()
	var bubble := SphereMesh.new()
	bubble.radius = 0.3
	bubble.height = 0.6
	_veil.mesh = bubble
	_look = _shader(VEIL)
	_look.render_priority = 100
	_veil.material_override = _look
	camera.add_child(_veil)

	# What you see down the sniper rifle's scope. Only drawn while it's at your eye.
	_scope = SubViewport.new()
	_scope.size = Vector2i(384, 384)
	_scope.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_scope)
	_eye.fov = 7.0
	_eye.near = 0.65       # past the end of the barrel
	_eye.far = 200
	_scope.add_child(_eye)
	_lens = MeshInstance3D.new()
	var glass := QuadMesh.new()
	glass.size = Vector2(0.034, 0.034)
	_lens.mesh = glass
	var see := _shader(LENS)
	see.set_shader_parameter("view", _scope.get_texture())
	_lens.material_override = see
	_lens.top_level = true
	_lens.visible = false
	add_child(_lens)

	_rig = Rig.new()
	_reflection = Rig.new()
	for r: Rig in [_rig, _reflection]:
		r.top_level = true
		r.wear(team)
		add_child(r)
	_reflection.hat(war.record.settings.hat)
	_rig.head_mesh.visible = false      # you'd be looking at the inside of it

func _shader(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m

func wear_hat(which: String) -> void:
	_reflection.hat(which)
	war.net.looks_changed()

func next_hat() -> void:
	var hats := war.record.hats()
	var set_ := war.record.settings
	set_.hat = hats[(hats.find(set_.hat) + 1) % hats.size()]
	wear_hat(set_.hat)

func main() -> int: return 0 if lefty else 1
func head_at() -> Vector3: return camera.global_position
func model() -> Rig: return _rig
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
	if not war.in_lobby: spawn()

## In the lobby: nothing in your hands or on your belt.
func rest() -> void:
	# With company, you each get your own spot.
	var aside := Vector3.ZERO if id <= Net.HOST_ID else Vector3(0.75 * (1 if id % 2 else -1), 0, 0.5 * ((id / 2 - 1) % 4))
	teleport(Lobby.AT + Lobby.START + aside, 0.0)
	_dark = 1.0
	_empty()
	revive()

func spawn() -> void:
	go_to_base()
	_empty()
	slots[0].gun = _own(Gun.new(Guns.PISTOL))
	slots[1].gun = _own(Gun.new(Guns.AR))
	slots[3].gun = _own(Gun.new(Guns.SHOVEL))
	_last_kind = Guns.AR
	grenades = MOST_GRENADES
	revive()

func _empty() -> void:
	for h in hands:
		if h.gun != null: h.gun.queue_free()
		if h.mag != null: h.mag.queue_free()
		if h.thing != null: h.thing.queue_free()
		if h.mount != null and h.mount.held_by == self: war.man(h.mount, null)
		h.gun = null
		h.mag = null
		h.thing = null
		h.mount = null
		h.helping = null
	for s in slots:
		if s.gun != null: s.gun.queue_free()
		s.gun = null
	streak = 0
	_red = 0.0

## Between waves: healed, grenades back, and sometimes a call to the big guns.
func resupply(signal_too: bool) -> void:
	if not alive(): return
	health = MAX_HEALTH
	grenades = MOST_GRENADES
	if signal_too: canisters = mini(canisters + 1, 2)

func go_to_base() -> void:
	teleport(war.spawn_point(team) + Vector3.UP * EYES, 0.0 if team == 0 else PI)
	_dark = 1.0

func _own(gun: Gun) -> Gun:
	gun.top_level = true
	add_child(gun)
	return gun

func on_hurt(_way: Vector3) -> void:
	_red = 1.0
	for i in 2: _buzz(i, 0.6, 0.12)

## Someone else got to it first.
func lose(what: Object) -> void:
	if not is_instance_valid(what): return
	for h in hands:
		if h.gun == what: h.gun = null
		if h.thing == what: h.thing = null
		if h.helping == what: h.helping = null
	for s in slots:
		if s.gun == what: s.gun = null
	(what as Node).queue_free()

func on_died(way: Vector3, _head: bool, blast: bool) -> void:
	_red = 1.0
	war.record.totals.deaths += 1
	war.sounds.tell("scream", 0.35)
	war.gore.spray(chest(), way, 30, 4.0)
	war.gore.throw_behind(chest(), way, 0.8, 3)
	_rig.splash(0.7)
	if blast:
		war.gore.bits(chest(), way, 9, 5.0)
	for i in 2:
		_let_go(i)
		_buzz(i, 1.0, 0.4)

## Your shot found someone.
func hit(victim: Soldier, at: Vector3, head: bool) -> void:
	if victim.alive():
		war.sounds.tell("hit_head" if head else "hit", 0.4)
		war.effects.say("x", at, Color(1, 0.8, 0.3) if head else Color.WHITE, 1.0, 0.25)

func killed(victim: Soldier, at: Vector3, head: bool) -> void:
	var totals := war.record.totals
	totals.kills += 1
	streak += 1
	totals.best_streak = maxi(totals.best_streak, streak)
	war.sounds.tell("hit_head" if head else "kill", 0.55)
	if head: totals.heads += 1
	war.effects.say("HEADSHOT +150" if head else "+100", victim.head_at() + Vector3.UP * 0.3, Color(1, 0.8, 0.3), 1.0, 1.2)
	var up := war.record.earn(150 if head else 100)
	if up != "": war.tell("PROMOTED TO %s!" % up, Color(0.6, 0.95, 1), "streak")
	if war.now < _last_kill + 3.0: war.reward(50, "DOUBLE KILL")
	_last_kill = war.now
	if streak == 3:
		grenades = MOST_GRENADES
		war.reward(100, "KILLING SPREE")
		war.sounds.tell("streak", 0.5)
	elif streak % 5 == 0:
		canisters = mini(canisters + 1, 2)
		war.reward(200, "%d IN A ROW" % streak)
		war.tell("ARTILLERY READY: red canister on your chest", Color(1, 0.55, 0.45), "streak")

## An explosion nearby: ringing ears and rattling hands, but never a shaking view.
func shake(at: Vector3, radius: float) -> void:
	var near := 1.0 - head_at().distance_to(at) / (radius * 3.0)
	if near <= 0.0: return
	for i in 2: _buzz(i, near, 0.1 + 0.3 * near)
	war.sounds.stun((near - 0.4) * 1.6)

# --- Moving

func teleport(head: Vector3, facing: float) -> void:
	_turn(facing - camera.global_rotation.y)
	origin.global_position += head - camera.global_position
	_body.global_position = head
	velocity = Vector3.ZERO
	_lying = false
	_speeds.clear()
	for h in hands:
		war.paw.place(h, head, _target(h))
		h.set_meta("was", h.ball)
		h.set_meta("off", h.ball - head)
		h.real = _target(h) - head
		h.was_real = h.real
		h.seen = h.ball - head
		h.slack = Vector3.ZERO
	_facing = facing
	_was_head = head

var _was_head := Vector3.ZERO
var _lying := false             # at rest on the ground

func _shift(by: Vector3) -> void:
	origin.global_position += by
	_body.global_position += by
	_message.global_position += by
	for h in hands:
		h.ball += by
		h.set_meta("was", h.get_meta("was", h.ball) + by)     # or it would look like a very fast hand

func _turn(radians: float) -> void:
	var head := camera.global_position
	origin.global_basis = Basis(Vector3.UP, radians) * origin.global_basis
	origin.global_position += head - camera.global_position
	for h in hands:
		h.ball = head + (h.ball - head).rotated(Vector3.UP, radians)
		h.set_meta("was", head + (h.get_meta("was", h.ball) - head).rotated(Vector3.UP, radians))
		h.set_meta("off", h.get_meta("off", h.ball - head).rotated(Vector3.UP, radians))
		h.up = h.up.rotated(Vector3.UP, radians)
		h.normal = h.normal.rotated(Vector3.UP, radians)
		h.real = h.real.rotated(Vector3.UP, radians)
		h.was_real = h.was_real.rotated(Vector3.UP, radians)
		if h.mount == null: war.paw.turned(h, head, _target(h))
		h.seen = h.ball - head
		h.slack = Vector3.ZERO
		h.turned = true
	_facing += radians      # your shoulders come with you
	velocity = velocity.rotated(Vector3.UP, radians)
	for i in _speeds.size():
		_speeds[i] = _speeds[i].rotated(Vector3.UP, radians)

func _target(h: Hand) -> Vector3:
	var head := camera.global_position
	var at := h.controller.global_transform * HAND_OFFSET
	return head + (at - head).limit_length(ARM_LENGTH)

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
	var head := camera.global_position
	# Your real head may have moved since last frame.
	var by := camera.global_position - _body.global_position
	var push := Vector3.ZERO
	var going := velocity
	var touching := 0
	for i in 2:
		var h := hands[i]
		var to := _target(h)
		if h.mount != null and h.mount.held_by != self: h.mount = null      # someone else has it
		if h.mount != null:     # hanging on to something fixed holds you up
			h.ball = h.anchor
			h.touching = true
			push += h.ball - to
			if h.ball.distance_to(to) > Paw.TOO_FAR: _let_go(i)
		else:
			if (to - head).distance_to(h.real) > Paw.LEAP: h.lost = true
			push += war.paw.reach(h, head, to, going)
		h.real = to - head
		if h.touching: touching += 1
	if touching > 0:
		velocity = Vector3.ZERO
		by += (push / touching).limit_length(MOST_PUSH * dt)
		_lying = false
	else:
		# Gravity on something that's already lying still would only make your view shake.
		_lying = _lying and _body.test_move(_body.global_transform, Vector3.DOWN * 0.02)
		if not _lying: velocity.y -= GRAVITY * dt
		by += velocity * dt
	var speed := velocity
	var normal := _move_body(by)
	if normal.y > 0.6 and touching == 0:
		# Lying on the ground: skid to a stop, and don't creep down slopes.
		var keep := exp(-5.0 * dt)
		velocity = Vector3(speed.x * keep, 0, speed.z * keep)
		if velocity.length() < 0.15:
			velocity = Vector3.ZERO
			_lying = true
	origin.global_position += _body.global_position - camera.global_position

	for i in 2:
		var h := hands[i]
		if h.mount == null:
			war.paw.settle(h, camera.global_position, _target(h))
			if h.touching and not h.landed: _slap(i, h.speed.length())
		h.landed = h.touching

		var now := h.ball - camera.global_position
		h.slack *= exp(-18.0 * dt)
		if now.distance_to(h.seen) > (_target(h) - camera.global_position).distance_to(h.was_real) * 1.5 + 0.03: h.slack = (h.slack + h.seen - now).limit_length(0.5)
		h.seen = now
		h.was_real = _target(h) - camera.global_position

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

	head = camera.global_position
	var half := Land.SQUARE / 2.0
	for axis in [0, 2]:
		if absf(head[axis]) > half:
			var across := Vector3.ZERO
			across[axis] = -signf(head[axis]) * Land.SQUARE
			_shift(across)
	if head.y < -10.0:
		spawn()

## A hand landing on something: louder the harder it lands.
func _slap(i: int, speed: float) -> void:
	var h := hands[i]
	if war.now > h.printed_at + 0.22:
		h.printed_at = war.now
		h.blood = war.gore.press(h.ball - h.normal * Paw.RADIUS, h.normal, flat_fingers(_aim(i), h.normal), h.side == "L", h.blood)
	if speed < 0.4: return
	var on := war.ray(h.ball + h.normal * 0.02, h.ball - h.normal * 0.15)
	var hard: bool = on and on.collider.get_meta("what", "dirt") != "dirt"
	war.effects.play("knock" if hard else "slap", h.ball, clampf(speed * 0.14, 0.1, 0.6))
	_buzz(i, clampf(speed * 0.1, 0.1, 0.5), 0.03)
	if speed > 2.5 and not hard: war.effects.smoke(h.ball, h.normal * 0.6, 0.08, 0.4, 0.6, Color(0.4, 0.33, 0.25, 0.35), 2.5)

func _stick(dt: float) -> void:
	var a := hands[0].controller.get_vector2("primary").x
	var b := hands[1].controller.get_vector2("primary").x
	var x: float = fake.get("right_stick", a if absf(a) > absf(b) else b)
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
		h.aim = _aim(i)
		h.pull = _value(i, "trigger")
		h.squeeze = _value(i, "grip")
		h.speed = h.speed.lerp((h.ball - h.get_meta("was", h.ball)) / dt, 0.35)
		h.set_meta("was", h.ball)
		var off := h.ball - head_at()
		h.swing = h.swing.lerp((off - h.get_meta("off", off)) / dt, 0.4)
		h.set_meta("off", off)

	for h in hands:
		if h.gun != null: h.gun.tick(dt)
	for s in slots:
		if s.gun != null: s.gun.tick(dt)
	_face_body(dt)
	if war.menu.visible:
		war.menu.point(hands[main()].ball, _aim(main()) * Vector3.FORWARD, pulls[main()], main())
	else:
		if not alive() and war.playing and war.now > died_at + RESPAWN:
			spawn()
		heal(dt)
		if war.in_lobby:
			_tips()
		elif alive():
			for i in 2: _grips(i)
			for i in 2: _work(i)
			_place()
			for i in 2: _use(i, pulls[i], dt)
			for i in 2: _strike(i)
			_tips()
	_place()
	_pose(dt)
	_show(dt)

func _aim(h: int) -> Basis:
	return hands[h].controller.global_basis.orthonormalized()

## The next tip, once you've done what the last one said.
func _tips() -> void:
	var at: int = war.record.settings.tips
	if at >= TIPS.size() or (war.in_lobby and at > 0): return
	_went += minf(head_at().distance_to(_was_head), 0.2)
	_was_head = head_at()
	var g: Gun = hands[0].gun if hands[0].gun != null else hands[1].gun
	var done := false
	match at:
		0: done = _went > 8.0
		1: done = g != null and g.stats.melee == 0.0
		2: done = _done.has("shot")
		3: done = _done.has("reload")
		4: done = _done.has("grenade")
		5: done = _done.has("menu")
	if done:
		war.record.settings.tips = at + 1
		war.sounds.tell("ui_click", 0.4)

var _done := {}

func _tip() -> String:
	var at: int = war.record.settings.tips
	if at >= TIPS.size() or war.in_lobby: return ""
	var words: String = TIPS[at]
	return words % (["left", "right"][main()] if at == 1 else ["right", "left"][main()]) if "%s" in words else words

# --- Grabbing, dropping and reloading

func _spot(at: Vector3) -> Vector3:
	return camera.global_position + Basis(Vector3.UP, _facing) * (at * Vector3(-1 if lefty else 1, 1, 1))

func _grips(i: int) -> void:
	var h := hands[i]
	var before: bool = _was.get("%dgrip" % i, false)
	var pressed := _pressed(i, "grip")
	var released: bool = before and not _was["%dgrip" % i]
	if h.thing != null and war.now > h.thing.goes:       # too late
		var bang := h.thing
		h.thing = null
		war.go_off(bang.what, bang.global_position, self)
		bang.queue_free()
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
		if g.stats.fore != Vector3.INF and g.stats.fore != g.stats.slide:
			offer.call(g.to_global(g.stats.fore), "fore", func() -> void:
				h.helping = g
				h.on_slide = false)
	for l in war.loose:
		var take := func() -> void:
			war.take(l)
			if l.what == "gun":
				l.remove_child(l.gun)
				_hold(h, l.gun)
				l.queue_free()
			elif l.what == "mag":
				_carry(h, l.kind, l.rounds)
				l.queue_free()
			else:
				_keep(h, l)
		offer.call(l.global_position, "loose", take)
		if l.gun != null:       # anywhere along the barrel will do
			offer.call(l.to_global(l.gun.stats.muzzle * 0.6), "loose", take)
	for s in slots:
		if s.gun != null:
			offer.call(_spot(s.at), "slot", func() -> void:
				_hold(h, s.gun)
				s.gun = null)
	offer.call(_spot(POUCH), "slot", func() -> void:
		var kind := _ammo_kind()
		_carry(h, kind, 2 if Guns.STATS[kind].feed == "shells" else Guns.STATS[kind].mag))
	if grenades > 0:
		offer.call(_spot(GRENADES), "belt", func() -> void:
			grenades -= 1
			_keep(h, Loose.of_thing(war, "grenade")))
	if canisters > 0:
		offer.call(_spot(SIGNAL), "belt", func() -> void:
			canisters -= 1
			_keep(h, Loose.of_thing(war, "canister")))
	for m in war.mounts:
		if m.held_by != self and m.free_for(self):
			offer.call(m.handles(), "mount", func() -> void:
				h.mount = m
				h.anchor = h.ball
				war.man(m, self))
	if best[1].is_valid():
		best[1].call()
		war.shout("grab", h.ball, 0.6)
		_buzz(i, 0.4, 0.05)

func _hold(h: Hand, gun: Gun) -> void:
	if gun.get_parent() == null:
		_own(gun)
	h.gun = gun
	if gun.stats.feed != "": _last_kind = gun.kind

func _keep(h: Hand, l: Loose) -> void:
	if l.get_parent() != null: l.get_parent().remove_child(l)
	l.top_level = true
	add_child(l)
	h.thing = l

## What the pouch gives you: whatever fits the gun in your hands, or the last one you used.
func _ammo_kind() -> int:
	for h in hands:
		if h.gun != null and h.gun.stats.feed != "": return h.gun.kind
	return _last_kind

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
			_slide(i, h.helping, 0.0)      # it springs home by itself
		h.helping = null
	if h.gun != null:
		var gun := h.gun
		h.gun = null
		if hands[1 - i].helping == gun:
			hands[1 - i].helping = null
		if alive():
			for s in slots:
				if s.gun == null and (s.only == Guns.NONE or s.only == gun.kind) and h.ball.distance_to(_spot(s.at)) < TOUCH.slot:
					s.gun = gun
					war.effects.play("grab", h.ball, 0.6)
					_buzz(i, 0.3, 0.05)
					return
		war.drop_gun(gun, gun.global_transform, h.speed)
	if h.mag != null:
		war.drop_mag(h.mag_kind, h.mag_rounds, h.ball, h.speed)
		h.mag.queue_free()
		h.mag = null
	if h.mount != null:
		war.man(h.mount, null)
		h.mount = null
	if h.thing != null:
		var l := h.thing
		h.thing = null
		if not l.armed and alive():
			if l.what == "grenade" and grenades < MOST_GRENADES and h.ball.distance_to(_spot(GRENADES)) < TOUCH.belt:
				grenades += 1
				l.queue_free()
				return
			if l.what == "canister" and h.ball.distance_to(_spot(SIGNAL)) < TOUCH.belt:
				canisters += 1
				l.queue_free()
				return
		l.by = self
		l.dies = war.now + 40.0
		if l.armed: _done["grenade"] = true
		if h.speed.length() > 2.0: war.shout("swing", h.ball, 0.5)
		war.drop(l, l.global_transform, h.speed * 1.45)

## Moves a gun's slide, bolt or pump, with the noise and the empty case that go with it.
func _slide(i: int, g: Gun, to: float) -> void:
	var had: bool = g.chambered or g.stats.manual
	var got := g.work(to)
	if got == "": return
	war.shout(g.stats.slide_sound + "_" + got, hands[i].ball, 0.9)
	_buzz(i, 0.6, 0.04)
	if got == "back":
		if had: war.gore.fling(g.to_global(g.stats.port), g.global_basis * Vector3(1.6, 1.3, 0.2), 0.02, Color(0.62, 0.08, 0.06) if g.kind == Guns.SHOTGUN else Gore.BRASS, false)
		if g.stats.manual: war.effects.play("casing", g.global_position, 0.5)
		g.chambered = false
	else:
		_buzz(1 - i, 0.5, 0.04)
		if g.chambered: _done["reload"] = true

## Both hands on one gun: pushing in a magazine, and pulling the slide.
func _work(i: int) -> void:
	var h := hands[i]
	var g := hands[1 - i].gun
	if h.helping != null and h.helping != g:
		h.helping = null
	if h.helping != null and h.on_slide:
		_slide(i, g, (g.to_local(h.ball).z - h.start) / (g.stats.pull * 1.3))
	if h.mag != null and g != null and g.kind == h.mag_kind and g.wants(h.mag_rounds) and h.ball.distance_to(g.to_global(g.stats.seat)) < 0.13:
		g.insert(h.mag_rounds)
		h.mag.queue_free()
		h.mag = null
		war.shout("mag_in", h.ball, 0.9)
		if not g.has_slide(): _done["reload"] = true
		_buzz(0, 0.6, 0.06)
		_buzz(1, 0.6, 0.06)
	if h.gun != null:
		var drop := _pressed(i, "ax_button")
		if i == 1:
			drop = _pressed(i, "by_button") or drop
		if drop and h.gun.stats.feed == "mag" and h.gun.mag != Guns.NONE:
			war.drop_mag(h.gun.kind, h.gun.eject(), h.gun.to_global(h.gun.stats.seat + Vector3.DOWN * 0.08), h.speed)
			war.shout("mag_out", h.ball, 0.8)
			_buzz(i, 0.4, 0.04)

func _use(i: int, pull: bool, dt: float) -> void:
	var h := hands[i]
	var held: bool = _was.get("%dtrigger" % i, false)
	if h.thing != null:
		if h.thing.what == "banana":
			if h.ball.distance_to(head_at() + Vector3.DOWN * 0.08) < 0.17:
				health = minf(MAX_HEALTH, health + 60.0)
				war.net.ate()
				war.shout("munch", h.ball, 0.9)
				_buzz(i, 0.4, 0.2)
				h.thing.queue_free()
				h.thing = null
		elif pull and not h.thing.armed:
			h.thing.pull_pin()
			_buzz(i, 0.6, 0.05)
		return
	if h.mount != null:
		h.mount.aim(_aim(i) * Vector3.FORWARD, dt)
		if held and war.fighting() and h.mount.shoot(self): _buzz(i, 0.7, 0.06)
		return
	var g := h.gun
	if g == null or g.stats.melee > 0.0 or not war.fighting():
		return
	if g.try_fire(war.now, held, pull):
		_done["shot"] = true
		var o := hands[1 - i]
		var steady: bool = o.helping == g and (not o.on_slide or g.stats.manual)
		var way := g.global_basis * Vector3.FORWARD
		var from: Vector3 = h.ball + g.global_basis.y * g.stats.muzzle.y
		war.fire(self, g, from if war.can_see(h.ball, from) else h.ball, g.to_global(g.stats.muzzle), way, -g.stats.spread * (0.15 if g.stats.pellets > 1 else 0.6) if steady else 0.0)
		g.recoil(steady)
		var heavy: bool = g.stats.kick > 4.0
		_buzz(i, 1.0 if heavy else 0.55, 0.16 if heavy else 0.05)
		if steady: _buzz(1 - i, 0.7 if heavy else 0.3, 0.1 if heavy else 0.04)
	elif pull and not g.ready_to_fire():
		war.effects.play("dry", h.ball, 0.7)

## Hitting things with your fists, your gun or a shovel. Slap a friend and they'll hoot at you.
func _strike(i: int) -> void:
	var h := hands[i]
	var speed := h.swing.length()
	if speed < 2.2 or war.now < h.hit_at + 0.4 or h.mount != null or h.helping != null or not war.fighting():
		return
	var tip := h.ball
	var harm := 28.0
	var how := "FIST"
	if h.gun != null:
		tip = h.gun.to_global(h.gun.stats.muzzle * (1.0 if h.gun.stats.melee > 0.0 else 0.6))
		harm = h.gun.stats.melee if h.gun.stats.melee > 0.0 else 45.0
		how = "SHOVEL" if h.gun.stats.melee > 0.0 else "GUN BUTT"
	for s in war.soldiers:
		if s == self or not s.alive(): continue
		var line := Geometry3D.get_closest_points_between_segments(h.ball, tip, s.body_bottom(), s.head_at())
		if line[0].distance_to(line[1]) > s.body_radius + 0.08: continue
		if s.team == team:
			if h.gun == null and war.now > _five_at:
				_five_at = war.now + 1.2
				h.hit_at = war.now
				war.shout("slap", h.ball, 0.7)
				if s is Bot and not war.net.guest(): s._bark("hoot", true)
				else: war.shout("hoot", s.head_at(), 0.7)
				_buzz(i, 0.6, 0.08)
			continue
		h.hit_at = war.now
		var head := line[1].distance_to(s.head_at()) < 0.12
		if s.hurt(harm * clampf(speed / 3.5, 0.7, 1.5) * (1.5 if head else 1.0), self, line[1], h.swing.normalized(), head, false, how):
			war.shout("metal" if how == "SHOVEL" else "slap", line[1], 0.8)
			_buzz(i, 1.0, 0.12)
		return
	if how == "SHOVEL" and speed > 4.0 and war.now > _swoosh_at:
		_swoosh_at = war.now + 0.5
		war.effects.play("swing", tip, 0.5)

## Puts every gun and magazine where the hands and body are.
func _place() -> void:
	for i in 2:
		var h := hands[i]
		if h.gun != null:
			var aim := _aim(i)
			var o := hands[1 - i]
			if o.helping == h.gun and (not o.on_slide or h.gun.stats.slide == h.gun.stats.fore) and o.ball.distance_to(h.ball) > 0.08:
				# Point it from one hand to the other.
				var toward := o.ball - h.ball
				if toward.normalized().dot(-aim.z) > 0.3:
					aim = Basis.looking_at(toward, aim.y) * Basis.looking_at(h.gun.stats.fore, Vector3.UP).inverse()
			var climb := h.gun.climb
			aim = aim * Basis(Vector3.UP, deg_to_rad(climb.x)) * Basis(Vector3.RIGHT, deg_to_rad(climb.y))
			h.gun.global_transform = Transform3D(aim, h.ball + h.slack + aim.z * h.gun.kick * 0.012)
		if h.mag != null:
			h.mag.global_transform = Transform3D(_aim(i), h.ball + h.slack)
		if h.thing != null:
			h.thing.global_transform = Transform3D(_aim(i), h.ball + h.slack)
	for s in slots:
		if s.gun != null:
			s.gun.global_transform = Transform3D(Basis(Vector3.UP, _facing) * s.look, _spot(s.at))
	for k in 2:
		_belt[k].visible = (grenades if k == 0 else canisters) > 0 and alive() and not war.menu.visible and not war.in_lobby
		_belt[k].global_transform = Transform3D(Basis(Vector3.UP, _facing), _spot(GRENADES if k == 0 else SIGNAL))
	var kind := _ammo_kind()
	for k in _pouch.size():
		_pouch[k].visible = k == kind and alive() and not war.menu.visible and not war.in_lobby
		_pouch[k].global_transform = Transform3D(Basis(Vector3.UP, _facing) * Basis(Vector3.RIGHT, 1.2 if k == Guns.RPG else 0.0), _spot(POUCH))

func _status(g: Gun, i: int) -> String:
	var hip := "grab one at your %s hip" % ("right" if lefty else "left")
	match g.stats.feed:
		"": return ""
		"rocket": return "LOADED" if g.mag > 0 else "NO ROCKET\n%s,\npush it in the front" % hip
		"shells":
			if g.chambered: return "%d / %d" % [g.rounds(), g.stats.mag]
			return "PUMP IT" if g.mag > 0 else "EMPTY\ngrab shells at your hip,\npush them in underneath"
	if g.chambered:
		return "%d / %d" % [g.rounds(), g.stats.mag] if g.mag != Guns.NONE else "1 LEFT, NO MAG\n" + hip
	if g.mag == Guns.NONE:
		return "NO MAG\n" + hip
	if g.mag > 0: return "%d LEFT\nPULL THE BOLT" % g.mag if g.stats.manual else "PULL THE SLIDE"
	return "EMPTY\n%s drops the mag" % ("A" if i == 1 else "X")

## Which way a body should face under a head. Looking straight down or up, "forward" doesn't say, but the top of the head does.
static func faces(b: Basis, now_: float) -> float:
	var ahead := (-b.z + b.y * b.z.y).slide(Vector3.UP)
	return atan2(-ahead.x, -ahead.z) if ahead.length() > 0.1 else now_

## Your body turns to follow your head.
func _face_body(dt: float) -> void:
	var b := camera.global_basis
	_facing = lerp_angle(_facing, faces(b, _facing), 1.0 - exp(-7.0 * dt))
	_rig.global_transform = Transform3D(Basis(Vector3.UP, _facing), camera.global_position + b * Vector3(0, -0.02, 0.07))
	_rig.turn_head(_rig.global_basis.inverse() * b.orthonormalized())

## Which way the fingers point when a hand is flat on something.
static func flat_fingers(aim: Basis, up: Vector3) -> Vector3:
	var flat := (aim * Vector3.FORWARD).slide(up) + (aim * Vector3.UP).slide(up) * 0.5
	return flat.normalized() if flat.length() > 0.05 else (aim * Vector3.RIGHT).cross(up).normalized()

## What a hand is doing, how far each finger is closed for it, and where that puts the wrist and hand if it's holding on to something.
static func holding(h: Hand) -> Array:
	var out := Vector3.LEFT if h.side == "L" else Vector3.RIGHT
	if h.gun != null:
		return [GRIP, Vector3(0.5 + h.pull * 0.35, 0.95, 0.75), Rig.on_grip(h.side, h.gun.global_transform)]
	if h.mount != null:
		var b := h.mount.gun.global_basis.orthonormalized()
		return [MOUNT, Vector3(0.9, 0.9, 0.5), [h.mount.gun.to_global(Mount.HANDLES + Vector3(out.x * 0.055, 0, 0.07)), Rig.palm(-b.z, b.y)]]
	if h.helping != null:
		var s := h.helping.stats
		var pump: bool = s.slide == s.fore
		var job := SLIDE if h.on_slide and not pump else FORE
		var moved := Vector3(0, 0, h.helping._slide.position.z) if h.helping._slide != null and (h.on_slide or pump) else Vector3.ZERO
		return [job, Vector3(0.55, 0.55, 0.45), Rig.on_slide(h.side, h.helping.global_transform, s.slide + moved) if job == SLIDE else Rig.on_fore(h.side, h.helping.global_transform, s.fore + moved)]
	if h.full(): return [FREE, Vector3(0.7, 0.75, 0.6), []]
	return [FREE, Vector3(0.12 + h.pull * 0.8, 0.15 + h.squeeze * 0.8, 0.1 + maxf(h.pull, h.squeeze) * 0.7), []]

## Moves one of a model's hands to where it should be. "into" goes from the world to the model.
static func lay(rig: Rig, into: Transform3D, h: Hand, what: Array, war: War, dt: float) -> void:
	var curl: Vector3 = what[1]
	var held: Array = what[2]
	# Contact comes and goes many times a second, so the palm eases down and up again instead of flicking.
	if h.touching and not h.full():
		h.touched_at = war.now
		h.up = h.normal if h.flat < 0.05 else h.up.lerp(h.normal, 1.0 - exp(-25.0 * dt)).normalized()
	if h.turned and not h.touching: h.flat = 0.0
	h.flat = move_toward(h.flat, 1.0 if war.now < h.touched_at + 0.08 and not h.full() else 0.0, dt * 7.5)
	var flat := smoothstep(0.0, 1.0, h.flat)
	if held.is_empty():
		var out := Vector3.LEFT if h.side == "L" else Vector3.RIGHT
		var look := Rig.palm(h.aim * Vector3.FORWARD, h.aim * (out + Vector3.UP * 0.6)).get_rotation_quaternion()
		if flat > 0.0: look = look.slerp(Rig.palm(flat_fingers(h.aim, h.up), h.up).get_rotation_quaternion(), flat)
		# The ball that touches things is thicker than the hand, so the palm comes down to meet them.
		var palm := h.ball - h.up * (Paw.RADIUS - Paw.PALM) * flat
		var fingers := look * Vector3.FORWARD
		var bent := war.paw.bend(h.ball, palm, fingers)
		if bent != fingers: look = Quaternion(fingers, bent) * look
		# A hand can't spin round in an instant, except when your real one does.
		var bend := (look * h.aim.get_rotation_quaternion().inverse()).normalized()
		var by := h.bend.angle_to(bend)
		h.bend = h.bend.slerp(bend, minf(1.0, SPIN * dt / by)) if by > 0.01 and not h.turned else bend
		look = h.bend * h.aim.get_rotation_quaternion()
		palm += war.paw.nudge(h.ball, palm, look * Vector3.FORWARD)
		held = [palm + h.slack + look * Vector3(0, 0, 0.06), Basis(look)]
		curl *= 1.0 - flat
	h.turned = false
	h.curl = h.curl.lerp(curl, 1.0 - exp(-20.0 * dt))
	rig.curl(h.side, h.curl.x, h.curl.y, h.curl.z)
	rig.move(h.side, what[0], into * held[0], into.basis * held[1], dt)

func _pose(dt: float) -> void:
	var into := _rig.global_transform.affine_inverse()
	for i in 2:
		var h := hands[i]
		h.aim = _aim(i)         # you may have turned since
		lay(_rig, into, h, [POINT, Vector3(0, 0.95, 0.8), []] if war.menu.visible else holding(h), war, dt)
		h.blood = maxf(0.0, h.blood - dt * 0.012)
	_rig.bloody(hands[0].blood, hands[1].blood)

	var head := camera.global_transform
	# The mirrors are really a second animal standing behind them.
	var glass := Lobby.MIRROR if war.in_lobby else Land.MIRROR
	var spot := head.origin - glass
	_reflection.visible = spot.x < 0.0 and spot.length() < 7.0 and (not war.in_lobby or (spot.x > -2.5 and absf(spot.z) < 1.6))
	if _reflection.visible:
		_reflection.copy_from(_rig)
		var flip := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3(2.0 * glass.x, 0, 0))
		_reflection.global_transform = flip * _rig.global_transform

func _show(dt: float) -> void:
	var open := war.menu.visible
	if open: _done["menu"] = true
	for i in 2:
		var h := hands[i]
		if h.gun != null:
			h.gun.visible = not open
			h.label.text = _status(h.gun, i)
		elif h.mount != null:
			h.label.text = "TOO HOT" if h.mount.gun.steam else "HEAT " + "|".repeat(int(h.mount.gun.heat * 20))
		elif h.thing != null:
			h.label.text = "let go to THROW" if h.thing.armed else "bring it to your mouth" if h.thing.what == "banana" else "TRIGGER pulls the pin" + ("\nred smoke calls the big guns" if h.thing.what == "canister" else "")
		h.label.global_position = h.ball + Vector3.UP * 0.24
		h.label.visible = (h.gun != null or h.mount != null or h.thing != null) and not open
	for s in slots:
		if s.gun != null: s.gun.visible = not open and alive()
	_look_down_scope(open)

	var watch := hands[1 - main()]
	var lift := 0.36 if watch.gun != null or watch.thing != null else 0.17
	_wrist.visible = not open and not war.in_lobby
	_wrist.text = war.score_line()
	_wrist.global_position = watch.ball + Vector3.UP * (lift + 0.03)
	_bar.visible = not open and not war.in_lobby
	_bar.global_position = watch.ball + Vector3.UP * lift
	(_bar.material_override as ShaderMaterial).set_shader_parameter("full", health / MAX_HEALTH)

	# Words in front of you drift after your head instead of being stuck to it.
	var turn := Basis(Vector3.UP, camera.global_rotation.y)
	var words := war.banner
	if words != "": words += "\n" + war.table()
	if words == "" and not alive():
		words = "KNOCKED OUT BY %s\nback in %d" % [killer, maxi(1, ceili(died_at + RESPAWN - war.now))]
	if war.net.silence() > 3.0: words = "WAITING FOR THE HOST..."
	if words == "": words = _tip()
	_message.visible = words != "" and not open
	_message.text = words
	var to := camera.global_position + turn * Vector3(0, 0.32, -2)
	_message.global_position = to if _message.global_position.distance_to(to) > 3.0 else _message.global_position.lerp(to, 1.0 - exp(-9.0 * dt))
	while war.feed.size() > 0 and war.now > war.feed[0][2]: war.feed.pop_front()
	for i in _feed.size():
		var line := _feed[i]
		line.visible = i < war.feed.size() and not open and war.banner == ""
		if line.visible:
			line.text = war.feed[i][0]
			line.modulate = war.feed[i][1]
			line.modulate.a = clampf(war.feed[i][2] - war.now, 0, 1)
			line.global_position = _message.global_position + Vector3.UP * (0.62 - 0.1 * i)

	_red = move_toward(_red, 0.75 if not alive() else 0.3 * (1.0 - health / 35.0) if health < 35.0 else 0.0, dt * 1.6)
	_dark = move_toward(_dark, 0.0, dt * 1.3)
	var fast := clampf((velocity.length() - 2.5) / 3.5, 0.0, 1.0) if tunnel and not open else 0.0
	_narrow = move_toward(_narrow, fast * 0.92, dt * 3.0)
	_veil.visible = _red > 0.01 or _dark > 0.01 or _narrow > 0.01
	if _veil.visible:
		_look.set_shader_parameter("red", _red * 0.8)
		_look.set_shader_parameter("dark", _dark)
		_look.set_shader_parameter("narrow", _narrow)
		_look.set_shader_parameter("from", hit_from - head_at())
	var under := war.ray(head_at(), head_at() + Vector3.DOWN * 4.0)
	if under and alive(): war.effects.shadow(shadow, under.position, under.normal, head_at().y - under.position.y - 0.6)
	else: war.effects.no_shadow(shadow)

func _look_down_scope(open: bool) -> void:
	var g: Gun
	for h in hands:
		if h.gun != null and h.gun.stats.scope != Vector3.INF: g = h.gun
	_lens.visible = g != null and not open
	var near := false
	if _lens.visible:
		var at := g.to_global(g.stats.scope)
		var off := head_at() - at
		near = off.length() < 0.36 and off.normalized().dot(g.global_basis.z) > 0.8
		# It grows when you bring it to your eye, so you don't need to line it up exactly.
		_lens.global_transform = Transform3D(g.global_basis.orthonormalized(), at + g.global_basis.z * 0.002).scaled_local(Vector3.ONE * (2.4 if near else 1.0))
		_eye.global_transform = Transform3D(g.global_basis.orthonormalized(), g.to_global(g.stats.scope + Vector3(0, -0.05, -0.35)))
	(_lens.material_override as ShaderMaterial).set_shader_parameter("on", 1.0 if near else 0.0)
	_scope.render_target_update_mode = SubViewport.UPDATE_ALWAYS if near else SubViewport.UPDATE_DISABLED
