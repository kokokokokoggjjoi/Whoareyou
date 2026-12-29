class_name Friend
extends Soldier
## Another person's monkey. They move it; we show where they were a moment ago.

const NAME_FAR := 28.0          # how far off you can read a teammate's name
const NAME_NEAR := 7.0          # and an enemy's

var hat := ""
var dead_life := -1             # the life they were killed in. They're back when they send a different one
var in_lobby := true
var lefty := false
var hands: Array[Player.Hand] = []
var speed := Vector3.ZERO
var clock := Pose.Clock.new()
var track := Pose.Track.new()
var _latest: Pose
var _model: Node3D
var _rig: Rig
var _facing := 0.0
var _slots: Array[Gun] = [null, null, null, null]
var _slot_kinds := [-1, -1, -1, -1]
var _held := [[Pose.NOTHING, 0], [Pose.NOTHING, 0]]
var _name := Label3D.new()
var _was_head := Vector3.INF
var _floor := {}

func _init(w: War) -> void:
	war = w
	head_radius = 0.16
	body_radius = 0.2
	for side in ["L", "R"]:
		var h := Player.Hand.new()
		h.side = side
		hands.append(h)
	_name.font_size = 56
	_name.outline_size = 14
	_name.pixel_size = 0.0016
	_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name.visible = false
	add_child(_name)

func head_at() -> Vector3: return global_position
func body_bottom() -> Vector3: return global_position + Vector3.DOWN * 0.5
func model() -> Rig: return _rig if _model != null else null

func join(t: int) -> void:
	team = t
	if _rig != null: _rig.wear(t)

func wear_hat(which: String) -> void:
	hat = which
	if _rig != null: _rig.hat(which)

## They've told us where they are.
func saw(p: Pose, ours: float) -> void:
	clock.hear(p.t, ours)
	track.add(p)
	if _latest != null and p.t < _latest.t: return
	_latest = p
	if p.alive and p.life != dead_life and (not alive() or p.life != life):
		life = p.life
		_appear()

func _appear() -> void:
	_vanish()
	_model = Node3D.new()
	add_child(_model)
	_rig = Rig.new()
	_rig.wear(team)
	_rig.hat(hat)
	_model.add_child(_rig)
	_was_head = Vector3.INF
	health = MAX_HEALTH
	_safe_until = war.now + SPAWN_PROTECTION
	# Whatever came before this life happened somewhere else.
	track.list = track.list.filter(func(p: Pose) -> bool: return p.life == life)
	clock.now = maxf(clock.now, track.list[0].t if not track.list.is_empty() else clock.now)

func _vanish() -> void:
	for i in 2: _give(i, Pose.NOTHING, 0)
	for i in 4: _hang(i, -1)
	if _model != null: _model.queue_free()
	_model = null
	_rig = null
	_name.visible = false
	war.effects.no_shadow(shadow)

## A new match. They'll start it with a new life.
func spawn() -> void:
	dead_life = life
	health = 0.0
	died_at = war.now
	_vanish()

func on_died(way: Vector3, head: bool, blast: bool) -> void:
	dead_life = life
	if not head: war.effects.play("scream", head_at(), 0.6)
	if _model != null and visible: war.gore.kill(self, _model, _rig, way, head, blast, speed.limit_length(6.0))
	elif _model != null: _model.queue_free()
	_model = null
	_vanish()

## The gun they'd fire one of these from, if we're showing it.
func gun_out(kind: int) -> Gun:
	for h in hands:
		if kind == Guns.MG and h.mount != null: return h.mount.gun
		if h.gun != null and h.gun.kind == kind: return h.gun
	return null

func tick(dt: float) -> void:
	clock.tick(dt, war.net.time)
	if war.net.hosting() and not war.in_lobby: heal(dt)
	if not alive() or _model == null: return
	var at := track.at(clock.now)
	if at.is_empty(): return
	var a: Pose = at[0]
	var b: Pose = at[1]
	var k: float = at[2]
	if a.head.distance_to(b.head) > 5.0: k = roundf(k)      # over the edge of the map, or put somewhere else
	var now_: Pose = a if k < 0.5 else b
	in_lobby = now_.in_lobby
	lefty = now_.lefty
	visible = in_lobby == war.in_lobby
	global_position = a.head.lerp(b.head, k)
	if not visible:
		_name.visible = false
		return
	var head := head_at()
	if _was_head == Vector3.INF or _was_head.distance_to(head) > 3.0:
		_was_head = head
		_facing = Player.faces(Basis(a.look), 0.0)
	speed = speed.lerp((head - _was_head) / maxf(dt, 0.001), 0.3)
	_was_head = head
	var look := Basis(a.look.slerp(b.look, k))
	_facing = lerp_angle(_facing, Player.faces(look, _facing), 1.0 - exp(-7.0 * dt))
	_rig.global_transform = Transform3D(Basis(Vector3.UP, _facing), head + look * Vector3(0, -0.02, 0.07))
	_rig.turn_head(_rig.global_basis.inverse() * look)

	for i in 2:
		var h := hands[i]
		var p := a.hands[i]
		var q := b.hands[i]
		var s := now_.hands[i]
		if _held[i][0] != s.item or _held[i][1] != s.kind: _give(i, s.item, s.kind)
		h.ball = p.ball.lerp(q.ball, k)
		h.aim = Basis(p.aim.slerp(q.aim, k))
		h.pull = lerpf(p.pull, q.pull, k)
		h.squeeze = lerpf(p.squeeze, q.squeeze, k)
		h.normal = s.up
		if s.touching and not h.touching: _landed(h)
		h.touching = s.touching
		if h.gun != null:
			h.gun.mag = 1 if s.state & 1 else Guns.NONE
			h.gun.locked = s.state & 2
			h.gun.pulled = lerpf(p.pulled, q.pulled, k) if p.item == Pose.GUN and q.item == Pose.GUN else s.pulled
			h.gun.global_transform = Transform3D(h.aim, h.ball + h.aim.z * h.gun.kick * 0.012)
			h.gun.tick(dt)
		if h.mag != null: h.mag.global_transform = Transform3D(h.aim, h.ball)
		if h.thing != null:
			h.thing.global_transform = Transform3D(h.aim, h.ball)
			if h.thing._pin != null: h.thing._pin.visible = not s.state & 1
		if h.mount != null: h.mount.aim(-h.aim.z, dt)
	for i in 2:             # now that both hands' guns are known
		var h := hands[i]
		h.helping = hands[1 - i].gun if _held[i][0] == Pose.HELP else null
		h.on_slide = _held[i][1] == 1
	for i in 4:
		if _slot_kinds[i] != now_.slots[i]: _hang(i, now_.slots[i])
		if _slots[i] != null:
			var place: Array = Player.HANGS[i]
			_slots[i].global_transform = Transform3D(Basis(Vector3.UP, _facing) * place[1], head + Basis(Vector3.UP, _facing) * (place[0] * Vector3(-1 if lefty else 1, 1, 1)))
	var into := _rig.global_transform.affine_inverse()
	for h in hands:
		Player.lay(_rig, into, h, Player.holding(h), war.now, dt)
		h.blood = maxf(0.0, h.blood - dt * 0.012)
	_rig.bloody(hands[0].blood, hands[1].blood)
	_label(now_)
	if (war.frame + shadow) % 3 == 0 or _floor.is_empty(): _floor = war.ray(head, head + Vector3.DOWN * 4.0)
	if _floor: war.effects.shadow(shadow, Vector3(head.x, _floor.position.y, head.z), _floor.normal, maxf(0.0, head.y - _floor.position.y - 0.6))

func _label(p: Pose) -> void:
	var far := war.player.head_at().distance_to(head_at())
	var mate := team == war.player.team or war.in_lobby
	_name.visible = far < (NAME_FAR if mate else NAME_NEAR) and not war.menu.visible
	if not _name.visible: return
	_name.text = title + ("  (menu)" if p.menu else "")
	_name.modulate = Color(0.75, 1.0, 0.75) if mate else Color(1, 0.6, 0.55)
	_name.position = Vector3.UP * (0.36 + far * 0.012)
	_name.pixel_size = 0.0016 * maxf(1.0, far / 5.0)

## A hand coming down on something.
func _landed(h: Player.Hand) -> void:
	if war.now < h.printed_at + 0.22: return
	h.printed_at = war.now
	var on := war.ray(h.ball + h.normal * 0.02, h.ball - h.normal * 0.15)
	h.blood = war.gore.press(h.ball - h.normal * Player.HAND_RADIUS, h.normal, Player.flat_fingers(h.aim, h.normal), h.side == "L", h.blood)
	var hard: bool = on and on.collider.get_meta("what", "dirt") != "dirt"
	war.effects.play("knock" if hard else "slap", h.ball, 0.35)

## Puts something in a hand, or takes it away.
func _give(i: int, item: int, kind: int) -> void:
	var h := hands[i]
	_held[i] = [item, kind]
	for node: Node in [h.gun, h.mag, h.thing]:
		if node != null: node.queue_free()
	h.gun = null
	h.mag = null
	h.thing = null
	h.mount = null
	h.helping = null
	match item:
		Pose.GUN:
			h.gun = _own(Gun.new(kind))
		Pose.AMMO:
			h.mag = _own(Guns.part(kind, "_Mag"))
		Pose.THING:
			h.thing = _own(Loose.of_thing(war, Pose.THINGS[kind]))
		Pose.MOUNT: h.mount = war.mounts[kind]

func _hang(i: int, kind: int) -> void:
	_slot_kinds[i] = kind
	if _slots[i] != null: _slots[i].queue_free()
	_slots[i] = _own(Gun.new(kind)) if kind >= 0 else null

func _own(node: Node3D) -> Node3D:
	node.top_level = true
	add_child(node)
	return node
