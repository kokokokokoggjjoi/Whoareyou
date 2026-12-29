class_name Bot
extends Soldier
## A computer-controlled ape. It pops up from the fire step to shoot until its team goes over the top, then charges.
## In someone else's room only the host's copy thinks. Ours follows what it's told, and works out its own arms.

const RESPAWN := 4.0
const SPEED := 4.0
const NECK := 0.74
const DUCK := 0.45
const PACE := 4.0               # bigger = shorter, quicker strides
# [aim spread in degrees, seconds before shooting, damage]
const SKILL := [[6.0, 1.0, 0.45], [3.8, 0.65, 0.65], [2.0, 0.35, 0.9]]
# How likely each is to go over the top when the whistle blows.
const NERVE := {Guns.PISTOL: 0.8, Guns.AR: 0.8, Guns.RPG: 0.5, Guns.SMG: 1.0, Guns.SHOTGUN: 1.0, Guns.SNIPER: 0.05, Guns.MG: 0.0}

const SIZE := 20                # bytes one takes in a packet

static var _next_bark := 0.0

class Moment:                   # where the host's copy was at some time
	var t := 0.0
	var at: Vector3
	var yaw := 0.0
	var v: Vector3
	var aim: Quaternion
	var after := 0              # who it's looking at
	var flags := 0
enum { NESTED = 1, SEES = 2, LOADING = 4, THROWING = 8 }

var job := 0                # what it joined with. MG means it mans the nest and carries a pistol
var kind := 0
var gun: Gun
var charging := false
var benched := false        # sitting this wave out
var errand := Vector3.INF
var velocity := Vector3.ZERO
var _model: Node3D
var _rig: Rig
var _hold := Vector3.ZERO
var _target: Soldier
var _sees := false
var _aim_high := false      # only their head shows
var _saw_at := 0.0
var _think_at := 0.0
var _strafe_at := 0.0
var _burst_end := 0.0
var _burst_next := 0.0
var _loaded_at := 0.0       # when the reload finishes
var _duck_until := 0.0
var _flee_until := 0.0
var _flinch := 0.0
var _stride := 0.0
var _lean := Vector3.ZERO
var _look := Quaternion.IDENTITY
var _running := false
var _plant := 0.0           # how high the ground is where it last came down
var _height := 0.0
var _pin := Vector3.INF       # the very spot it's planted on
var _drift := Vector3.ZERO    # and how far that ended up from where it would be
var _down := false          # the running hand is on the ground
var _blood := 0.0           # and this much is on its palm
var _voice := 1.0
var _grenades := 0
var _throw_at := -10.0      # when the arm started its swing
var _throw_to := Vector3.INF
var _via := Vector3.INF     # a way round the side
var _post := Vector3.ZERO
var _floor := {}            # what the feet would stand on, if there were any
## Where we are on the walkable map. It's rougher than the ground, so its height differs a little.
var _walk := Vector3.ZERO
var _path := PackedVector3Array()
var _step := 0
var _push := Vector3.ZERO    # away from anyone too close
var _track := Pose.Track.new()
var _since := 0.0           # when this life started, by the host's clock
var _flags := 0

func _init(w: War, t: int, j: int) -> void:
	war = w
	team = t
	job = j
	kind = Guns.PISTOL if j == Guns.MG else j
	_voice = randf_range(0.82, 1.2)

func head_at() -> Vector3: return global_position + Vector3.UP * 0.8
func body_bottom() -> Vector3: return global_position + Vector3.UP * 0.35
func model() -> Rig: return _rig if _model != null else null
func gun_out(k: int) -> Gun: return _nest().gun if k == Guns.MG else gun
func eyes() -> Vector3: return global_position + Vector3.UP * 0.75
func nerve() -> float: return NERVE[job]

func _build() -> void:
	if _model != null:
		_model.queue_free()
	_model = Node3D.new()
	add_child(_model)
	_rig = Rig.new()
	_rig.fastest = 13.0
	_rig.position.y = NECK
	_rig.wear(team)
	_rig.curl("R", 0.6, 0.95, 0.75)
	_blood = 0.0
	_rig.hat({Guns.RPG: "Cap", Guns.SNIPER: ""}.get(job, War.HELMETS[team]))
	_model.add_child(_rig)
	gun = Gun.new(kind)
	_hold = Vector3(0.12, 0.56, -0.42) if kind == Guns.PISTOL else Vector3(0.19, 0.6, -0.24) if kind == Guns.RPG else Vector3(0.13, 0.52, -0.27)
	gun.position = _hold
	_model.add_child(gun)

## Out of play until the next wave.
func bench() -> void:
	health = 0.0
	benched = true
	died_at = war.now
	_leave_nest()
	if _model != null:
		_model.queue_free()
		_model = null
		gun = null
	war.effects.no_shadow(shadow)

func spawn() -> void:
	benched = false
	_build()
	_walk = NavigationServer3D.map_get_closest_point(war.nav_map, war.spawn_point(team))
	global_position = Vector3(_walk.x, war.ground_at(_walk), _walk.z)
	rotation = Vector3(0, 0.0 if team == 0 else PI, 0)
	velocity = Vector3.ZERO
	_path.clear()
	_target = null
	_sees = false
	errand = Vector3.INF
	_via = Vector3.INF
	_duck_until = 0.0
	_flee_until = 0.0
	_throw_to = Vector3.INF
	_grenades = 2 if job == Guns.AR else 1
	charging = war.modes.which == Modes.STAND and team != war.player.team
	_post = NavigationServer3D.map_get_closest_point(war.nav_map, _nest().behind()) if job == Guns.MG else war.free_post(self)
	_think_at = war.now + randf() * 0.25
	if not charging: _go(_post)
	revive()
	_swing(0.0)
	war.net.spawned(self)

func on_died(way: Vector3, head: bool, blast: bool) -> void:
	_leave_nest()
	if war.net.guest(): gun.queue_free()        # the host drops it
	else: war.drop_gun(gun, gun.global_transform, velocity + way * (4.0 if blast else 1.0) + Vector3.UP * 1.5)
	gun = null
	if not head: war.effects.play("scream", head_at(), 0.6, _voice)
	war.gore.kill(self, _model, _rig, way, head, blast, velocity)
	_model = null
	war.effects.no_shadow(shadow)

func on_hurt(_way: Vector3) -> void:
	_flinch = 1.0
	flinch(0.7)

## Something came close. Get down, if there's anything to get down behind.
func flinch(chance: float) -> void:
	if at_post() and job != Guns.MG and randf() < chance:
		_duck_until = maxf(_duck_until, war.now + randf_range(0.7, 1.6))

func gloat(victim: Soldier) -> void:
	if alive() and not war.net.guest() and (not victim is Bot or randf() < 0.25): _bark("laugh")

func _bark(sound: String, sure := false) -> void:
	if sure or war.now > _next_bark or war.now < _next_bark - 20.0:
		_next_bark = war.now + randf_range(0.8, 2.0)
		war.shout(sound, head_at(), 0.75, _voice)

func charge() -> void:
	charging = true
	_think_at = war.now + randf() * 0.6
	_bark("charge", randf() < 0.5)
	if randf() < 0.4:       # go round the side
		_via = Vector3(clampf(global_position.x + randf_range(12, 20) * (1 if randf() < 0.5 else -1), -42, 42), 1.0, randf_range(-3, 3))

func _nest() -> Mount: return war.mounts[team]
func _leave_nest() -> void:
	if job == Guns.MG and _nest().held_by == self and not war.net.guest(): war.man(_nest(), null)

func tick(dt: float) -> void:
	if not alive():
		if not benched and war.now > died_at + RESPAWN and war.modes.may_return(self):
			spawn()
		return
	heal(dt)
	gun.tick(dt)
	_reload()
	if war.now >= _think_at:
		_think_at = war.now + 0.25
		_think()
	if _target != null and not _target.alive():
		_target = null
		_sees = false
	_run(dt)
	_throw()
	if job == Guns.MG:
		if at_post() and _nest().held_by == null: war.man(_nest(), self)
		elif not at_post(): _leave_nest()
		gun.visible = _nest().held_by != self
	if _sees and war.now > _duck_until:
		_aim_and_shoot(dt)
	else:
		gun.basis = gun.basis.orthonormalized().slerp(Basis(Vector3.RIGHT, -0.25), 1.0 - exp(-8.0 * dt)).orthonormalized()
	_animate(dt)

func _animate(dt: float) -> void:
	# Someone far away doesn't need moving every single frame.
	var far := global_position.distance_to(war.player.head_at())
	var every := 1 if far < 14.0 else 2 if far < 28.0 else 4
	if (war.frame + shadow) % every == 0:
		_swing(dt * every)
	if _floor: war.effects.shadow(shadow, _floor.position, _floor.normal, 0.0)

# --- In someone else's room

func pack() -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(SIZE)
	b[0] = id
	b[1] = NESTED * int(job == Guns.MG and _nest().held_by == self) + SEES * int(_sees) + LOADING * int(gun.rounds() == 0) + THROWING * int(war.now < _throw_at + 0.45)
	Pose._place(b, 2, global_position, Pose.PLACE)
	b.encode_s16(8, int(wrapf(rotation.y, -PI, PI) * 10000.0))
	b.encode_s8(10, clampi(roundi(velocity.x * 20.0), -127, 127))
	b.encode_s8(11, clampi(roundi(velocity.z * 20.0), -127, 127))
	Pose._turn(b, 12, (_nest().gun if b[1] & NESTED else gun).global_basis.get_rotation_quaternion())
	b[18] = _target.id if _sees and _target != null else 0
	b[19] = ceili(health)
	return b

## The host has said where it was.
func saw(b: PackedByteArray, i: int, when: float) -> void:
	if not alive() or when < _since: return
	var m := Moment.new()
	m.t = when
	m.flags = b[i + 1]
	m.at = Vector3(b.decode_s16(i + 2), b.decode_s16(i + 4), b.decode_s16(i + 6)) / Pose.PLACE
	m.yaw = b.decode_s16(i + 8) / 10000.0
	m.v = Vector3(b.decode_s8(i + 10), 0, b.decode_s8(i + 11)) / 20.0
	m.aim = Pose._turned(b, i + 12)
	m.after = b[i + 18]
	if b[i + 19] > 0: health = b[i + 19]
	_track.add(m)

## The host has put it on the map.
func appear(at: Vector3, yaw: float, when: float) -> void:
	benched = false
	_build()
	global_position = at
	rotation = Vector3(0, yaw, 0)
	velocity = Vector3.ZERO
	_target = null
	_sees = false
	_floor = {}
	_flags = 0
	_since = when
	_track.list.clear()
	revive()
	_swing(0.0)

func follow(dt: float) -> void:
	if not alive(): return
	var at := _track.at(war.net.clock.now)
	if not at.is_empty():
		var a: Moment = at[0]
		var b: Moment = at[1]
		var k: float = at[2] if at[0].at.distance_to(at[1].at) < 4.0 else roundf(at[2])
		global_position = a.at.lerp(b.at, k)
		rotation.y = lerp_angle(a.yaw, b.yaw, k)
		velocity = a.v.lerp(b.v, k)
		var now_ := a if k < 0.5 else b
		_target = war.who(now_.after) if now_.after > 0 else null
		_sees = now_.flags & SEES and _target != null
		if now_.flags & LOADING and not _flags & LOADING:
			gun.mag = Guns.NONE
			gun.chambered = false
			gun.locked = gun.has_slide() and not gun.stats.manual
			_loaded_at = war.now + gun.stats.bot_reload
		elif _flags & LOADING and not now_.flags & LOADING: gun.refill()
		if now_.flags & THROWING and not _flags & THROWING: _throw_at = war.now
		_flags = now_.flags
		var aim := Basis(a.aim.slerp(b.aim, k))
		if job == Guns.MG:
			gun.visible = not _flags & NESTED
			if _flags & NESTED and _nest().held_by == self: _nest().aim(-aim.z, dt)
		if not _flags & NESTED: gun.global_basis = aim
	gun.tick(dt)
	if velocity.length() > 0.05 or _floor.is_empty():
		_floor = war.ray(global_position + Vector3.UP * 0.8, global_position + Vector3.DOWN * 4)
	_animate(dt)

func _reload() -> void:
	if gun.stats.manual and not gun.chambered and gun.mag > 0 and war.now > gun._next:
		gun.rack()      # works the bolt or the pump
		gun._next = war.now + (1.8 if kind == Guns.SNIPER else 0.6)
		war.shout(gun.stats.slide_sound + "_home", gun.global_position, 0.6)
	if gun.rounds() > 0:
		return
	if _loaded_at < war.now - 0.1:
		_loaded_at = war.now + gun.stats.bot_reload
		if gun.eject() != Guns.NONE and gun.stats.feed == "mag":
			war.drop_mag(kind, 0, gun.global_position, velocity)
		war.shout("mag_out", gun.global_position, 0.6)
	elif war.now >= _loaded_at - 0.05:
		gun.refill()
		war.shout("mag_in", gun.global_position, 0.6)

func at_post() -> bool:
	return not charging and errand == Vector3.INF and Vector2(_walk.x - _post.x, _walk.z - _post.z).length() < 0.6

func _think() -> void:
	if war.now < _flee_until:
		return
	if _run_from_danger():
		return
	var best := INF
	var best_seen := INF
	var nearest: Soldier
	var seen: Soldier
	var high := false
	var reach: float = Guns.STATS[job].bot_range * (1.3 if job != Guns.MG or at_post() else 0.4)
	for other in war.soldiers:
		if not other.alive() or other.team == team:
			continue
		var d := eyes().distance_to(other.head_at())
		if d < best:
			best = d
			nearest = other
		if d < best_seen and d < reach:
			var chest_shows := war.can_see(eyes(), other.chest())
			if chest_shows or war.can_see(eyes(), other.head_at()):
				best_seen = d
				seen = other
				high = not chest_shows
	var chosen := seen if seen != null else nearest
	if seen != null and (not _sees or chosen != _target):
		_saw_at = war.now
		if randf() < 0.15: _bark("hoot")
	_target = chosen
	_aim_high = high
	_sees = seen != null
	if nerve() > 0.1: errand = war.modes.errand(self)
	if _grenades > 0 and _target != null and war.now > _throw_at + 9.0 and best > 7.0 and best < 21.0 and randf() < (0.03 if _sees else 0.07):
		_grenades -= 1
		_throw_at = war.now
		_throw_to = _target.body_bottom()
		_bark("hoot", true)
	if errand != Vector3.INF:
		if global_position.distance_to(errand) > 2.0: _go(errand)
		elif war.now >= _strafe_at:
			_strafe_at = war.now + randf_range(1.0, 2.5)
			_go(errand + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2)))
		return
	if not charging:
		if not at_post() and _step >= _path.size():
			_go(_post)
		return
	if _target == null:
		return
	if _via != Vector3.INF:
		if best < 9.0 or Vector2(_walk.x - _via.x, _walk.z - _via.z).length() < 3.0: _via = Vector3.INF
		elif _step >= _path.size() or not _path or _path[-1].distance_to(_via) > 4.0:
			_go(_via)
			if _path.size() > 0: _via = _path[-1]
		if _via != Vector3.INF: return
	if not _sees or best_seen > gun.stats.bot_range * 0.6:
		_go(_target.body_bottom())
	elif war.now >= _strafe_at:
		_strafe_at = war.now + randf_range(0.8, 2.0)
		_go(global_position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)))

## A live grenade at your feet, or red smoke, is a good reason to leave.
func _run_from_danger() -> bool:
	for l in war.loose:
		if not l.armed: continue
		var away := global_position - l.global_position
		if away.length() < (4.5 if l.what == "grenade" else War.CANNON_REACH) and randf() < 0.7:
			away.y = 0
			away = away.normalized() if away.length() > 0.2 else Vector3.BACK if team == 0 else Vector3.FORWARD
			_flee_until = war.now + (1.8 if l.what == "grenade" else 3.5)
			_sees = false
			_duck_until = 0.0
			_go(global_position + away.rotated(Vector3.UP, randf_range(-0.6, 0.6)) * 7.0)
			_bark("hurt")
			return true
	return false

func _throw() -> void:
	if _throw_to == Vector3.INF or war.now < _throw_at + 0.45:
		return
	var from := head_at() + global_basis * Vector3(-0.25, 0.25, -0.2)
	var miss: float = SKILL[war.skill][0] * 0.35
	var to := _throw_to + Vector3(randf_range(-miss, miss), 0, randf_range(-miss, miss)) - from
	_throw_to = Vector3.INF
	var flat := Vector3(to.x, 0, to.z)
	var d := maxf(flat.length(), 1.0)
	var speed := sqrt(9.81 * d * d / maxf(d - to.y, 0.5))      # thrown up at 45 degrees
	var l := Loose.of_thing(war, "grenade")
	l.by = self
	l.armed = true
	l._pin.visible = false
	war.drop(l, Transform3D(Basis.IDENTITY, from), (flat / d + Vector3.UP).normalized() * speed)
	war.shout("pin", from, 0.8)
	war.shout("swing", from, 0.7)

func _go(to: Vector3) -> void:
	_path = NavigationServer3D.map_get_path(war.nav_map, _walk, to, true)
	_step = 1

func _run(dt: float) -> void:
	var want := Vector3.ZERO
	while _step < _path.size():
		var to := _path[_step] - global_position
		to.y = 0
		if to.length() > 0.3:
			want = to.normalized() * SPEED * (1.25 if war.now < _flee_until else 1.0)
			break
		_step += 1
	# Finding your place on the map is slow, so each bot does it every third frame and glides in between.
	var turn := (war.frame + shadow) % 3 == 0
	if turn:
		_push = Vector3.ZERO
		for other in war.soldiers:     # don't stand inside each other
			if other == self or other.health <= 0.0: continue
			var away := global_position - other.head_at()
			away.y = 0
			if away.length_squared() < 0.64:
				_push += away.normalized() * 2.0 if away.length() > 0.01 else Vector3(randf() - 0.5, 0, randf() - 0.5)
	velocity = velocity.move_toward((want + _push).limit_length(SPEED * 1.25), 14.0 * dt)      # a crowd can't shove anyone faster than they can run
	if velocity.length() > 0.05:
		_walk += velocity * dt
		if turn: _walk = NavigationServer3D.map_get_closest_point(war.nav_map, _walk)
		if not _sees:
			_face(velocity, dt)
	elif at_post() and not _sees:
		_face(Vector3(0, 0, -1 if team == 0 else 1), dt)
	# Steps are climbed quickly rather than in one jump. Reloading on the fire step is done ducked.
	if velocity.length() > 0.05 or _floor.is_empty():
		_floor = war.ray(_walk + Vector3.UP * 0.8, _walk + Vector3.DOWN * 4)
	var y: float = _floor.position.y if _floor else _walk.y
	if at_post() and job != Guns.MG and (gun.rounds() == 0 or war.now < _duck_until):
		y -= DUCK
	global_position = Vector3(_walk.x, move_toward(global_position.y, y, 5.0 * dt), _walk.z)

func _face(way: Vector3, dt: float) -> void:
	rotation.y = rotate_toward(rotation.y, atan2(-way.x, -way.z), deg_to_rad(500) * dt)

func _aim_and_shoot(dt: float) -> void:
	var at := _target.head_at() if _aim_high else _target.chest()
	if kind == Guns.RPG and not _aim_high:
		at = _target.body_bottom()      # the blast catches a target that dodges
	var origin := global_position + Vector3.UP * 0.65
	var aim := at - origin
	if aim.length() < 0.1:
		return
	_face(aim, dt)
	var skill: Array = SKILL[war.skill]
	var ready: bool = war.now > _saw_at + skill[1] * (1.8 if kind == Guns.SNIPER else 1.0)
	if job == Guns.MG and _nest().held_by == self:
		var way := at - _nest().gun.global_position
		if _nest().covers(way):
			_nest().aim(way, dt)
			if ready and _in_burst(0.7, 1.6) and (-_nest().gun.global_basis.z).angle_to(way) < 0.08:
				_nest().shoot(self, skill[0] * 0.55, skill[2] * 0.6)
		return
	var want := Basis.looking_at(aim, Vector3.UP if absf(aim.normalized().y) < 0.98 else Vector3.BACK)
	gun.global_basis = Basis(gun.global_basis.get_rotation_quaternion().slerp(want.get_rotation_quaternion(), 1.0 - exp(-16.0 * dt)))
	var flat := Vector3(aim.x, 0, aim.z)
	if not ready or (-gun.global_basis.z).angle_to(aim) > 0.15 or (-global_basis.z).angle_to(flat) > 0.26:
		return
	if kind == Guns.SNIPER and randf() < dt * 5.0:      # light catching the scope gives it away
		war.effects.fire(Effects.FLASH, Color(0.8, 0.9, 1.0), gun.to_global(gun.stats.scope + Vector3(0, 0, -0.35)), Vector3.ZERO, 0.5, 0.2, 0.12)
	if (kind == Guns.SNIPER or _in_burst(0.4, 0.9)) and gun.try_fire(war.now, true, true):
		var steady := 0.25 if kind == Guns.SNIPER else 1.0
		war.fire(self, gun, origin, gun.to_global(gun.stats.muzzle), aim, skill[0] * steady, skill[2] * (0.75 if gun.stats.manual else 1.0))

## Shooting in bursts gives everyone a chance to move. Between them, someone on a fire step often gets down.
func _in_burst(shortest: float, longest: float) -> bool:
	if war.now >= _burst_next:
		_burst_end = war.now + randf_range(shortest, longest)
		_burst_next = _burst_end + randf_range(0.5, 1.3)
		if randf() < 0.35 and _burst_end > shortest and job != Guns.MG and at_post() and war.now > _saw_at + 2.0:
			_duck_until = war.now + randf_range(0.8, 1.8)
			return false
	return war.now < _burst_end

# Apes have no legs, so they run on the hand that isn't holding the gun.
enum { FORE, RUN, REST, THROW, LOAD, NEST }

func _swing(dt: float) -> void:
	var speed := velocity.length()
	var effort := clampf(speed / SPEED, 0, 1)
	_stride += speed * dt * PACE
	_flinch = move_toward(_flinch, 0.0, dt * 5.0)
	# From 0 to 1 the free hand swings forward. From 1 to 2 it's planted and the body goes over it.
	var step := fposmod(_stride / PI, 2.0)
	var air := sin(minf(step, 1.0) * PI) * effort
	var way := global_basis.inverse() * velocity / maxf(speed, 0.01)
	_lean = _lean.lerp(way * effort, 1.0 - exp(-9.0 * dt))
	_model.position.y = air * 0.05
	_model.rotation = Vector3(_lean.z * 0.22 + _flinch * 0.3, 0, -_lean.x * 0.16)
	# Eyes on whoever it's after, or looking about.
	var look := Basis(Vector3.UP, sin(war.now * 0.7 + _voice * 40.0) * 0.6)
	if _sees and _target != null:
		var to := (global_basis.inverse() * (_target.head_at() - head_at())).normalized()
		to.z = minf(to.z, -0.3)
		look = Basis.looking_at(to)
	_look = _look.slerp(look.get_rotation_quaternion(), 1.0 - exp(-10.0 * dt))
	_rig.turn_head(Basis(_look))

	var neck := Vector3(0, NECK, 0)
	if job == Guns.MG and _nest().held_by == self:
		var g := _model.global_transform.affine_inverse() * _nest().gun.global_transform
		for side: String in ["L", "R"]:
			var x := -0.055 if side == "L" else 0.055
			_rig.curl(side, 0.9, 0.9, 0.5)
			_rig.move(side, NEST, g * (Mount.HANDLES + Vector3(x, 0, 0.07)) - neck, Rig.palm(-g.basis.z, g.basis.y), dt)
		return
	var on := gun.transform
	on.origin -= neck
	var held := Rig.on_grip("R", on)
	_rig.move("R", FORE, held[0], held[1], dt)

	_running = speed > (0.5 if _running else 1.1)
	var arm := (war.now - _throw_at) / 0.45
	if arm < 1.6:       # over the shoulder and away
		var a := lerpf(2.4, 0.2, smoothstep(0.35, 1.25, arm))
		_rig.curl("L", 0.7 if arm < 1.0 else 0.1)
		_rig.move("L", THROW, Vector3(-0.2, 0.05 + 0.5 * sin(a), -0.5 * cos(a)), Rig.palm(Vector3(0, sin(a + 0.7), -cos(a + 0.7)), Vector3(0, cos(a + 0.7), sin(a + 0.7))), dt)
	elif gun.rounds() == 0 and _loaded_at > war.now and gun.stats.seat != Vector3.INF:
		# Down to the hip for a fresh one, and up into the gun.
		var t: float = 1.0 - (_loaded_at - war.now) / gun.stats.bot_reload
		held = Rig.on_fore("L", on, gun.stats.seat + Vector3(0, -0.06, 0))
		_rig.curl("L", 0.7)
		_rig.move("L", LOAD, Vector3(-0.24, -0.44, 0.02).lerp(held[0], smoothstep(0.45, 0.85, t)), held[1], dt)
	elif gun.stats.fore != Vector3.INF and not _running:       # standing still, both hands on the gun
		held = Rig.on_fore("L", on, gun.stats.fore)
		_rig.curl("L", 0.5, 0.5, 0.4)
		_rig.move("L", FORE, held[0], held[1], dt)
	else:
		_run_hand(step, air, way, effort, dt)

## The free hand on the ground. While it's down it stays where it is and the body moves past it.
func _run_hand(step: float, air: float, way: Vector3, effort: float, dt: float) -> void:
	const HALF := PI / PACE / 2.0
	var along := lerpf(-HALF, HALF, smoothstep(0.0, 1.0, step)) if step < 1.0 else lerpf(HALF, -HALF, step - 1.0)
	var spot := Vector3(-0.27, 0, -0.08) + way * along * minf(1.0, effort * 3.0)
	var up: Vector3 = global_basis.inverse() * _floor.normal if _floor else Vector3.UP
	var fingers := (Vector3.FORWARD + way * effort * 0.7).slide(up)
	fingers = fingers.normalized()
	var down := step >= 1.0 and effort > 0.3
	var near := global_position.distance_to(war.player.head_at()) < 24.0
	var ground: float = (_floor.position.y if _floor else global_position.y) - (up.x * spot.x + up.z * spot.z) / maxf(up.y, 0.3)
	if near and down != _down:
		# Look at the ground under the hand itself, which may be a step up or down from the body.
		var ahead := global_position + global_basis * (spot + way * (0.0 if down else HALF * 2.0))
		var hit := war.ray(ahead + Vector3.UP * 0.55, ahead + Vector3.DOWN * 0.5)
		if hit: ground = hit.position.y
		_plant = ground
	elif not near or effort < 0.3: _plant = ground
	_height = move_toward(_height, _plant, dt * 4.0) if absf(_height - _plant) < 1.0 else _plant
	spot.y = _height - global_position.y
	var natural := global_transform * spot
	if down:
		if _pin == Vector3.INF: _pin = natural + _drift
		_drift = _pin - natural
		if _drift.length() > 0.3:       # turned too far to keep it there, or been moved somewhere else
			_drift = _drift.normalized() * 0.3 if _drift.length() < 1.0 else Vector3.ZERO
			_pin = Vector3.INF
	else:
		_pin = Vector3.INF
		_drift *= exp(-10.0 * dt)
	spot += global_basis.inverse() * _drift
	if down and not _down and near:
		_blood = war.gore.press(global_transform * spot, _floor.normal if _floor else Vector3.UP, global_basis * fingers, true, _blood)
		_rig.bloody(_blood, _blood)
	_down = down
	# The wrist leads as it swings, and the fingers trail.
	var look := Rig.palm((fingers - up * air * 0.9).normalized(), (up + fingers * air * 0.9).normalized())
	var into := _model.transform.affine_inverse()
	var wrist := spot + up * (0.014 + air * 0.17) - fingers * 0.06
	_rig.curl("L", air * 0.5)
	_rig.move("L", RUN if _running else REST, into * wrist - Vector3(0, NECK, 0), into.basis * look, dt)
