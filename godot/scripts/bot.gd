class_name Bot
extends Soldier
## A computer-controlled ape. It pops up from the fire step to shoot until its team goes over the top, then charges.

const RESPAWN := 4.0
const SPEED := 4.0
const NECK := 0.74
const DUCK := 0.45
# [aim spread in degrees, seconds before shooting, damage]
const SKILL := [[6.0, 1.0, 0.45], [3.8, 0.65, 0.65], [2.0, 0.35, 0.9]]
# How likely each is to go over the top when the whistle blows.
const NERVE := {Guns.PISTOL: 0.8, Guns.AR: 0.8, Guns.RPG: 0.5, Guns.SMG: 1.0, Guns.SHOTGUN: 1.0, Guns.SNIPER: 0.05, Guns.MG: 0.0}

static var _next_bark := 0.0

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

func _init(w: War, t: int, j: int) -> void:
	war = w
	team = t
	job = j
	kind = Guns.PISTOL if j == Guns.MG else j
	_voice = randf_range(0.82, 1.2)

func head_at() -> Vector3: return global_position + Vector3.UP * 0.8
func body_bottom() -> Vector3: return global_position + Vector3.UP * 0.35
func eyes() -> Vector3: return global_position + Vector3.UP * 0.75
func nerve() -> float: return NERVE[job]

func _build() -> void:
	if _model != null:
		_model.queue_free()
	_model = Node3D.new()
	add_child(_model)
	_rig = Rig.new()
	_rig.position.y = NECK
	_rig.wear(team)
	_rig.grip("R")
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

func on_died(way: Vector3, head: bool, blast: bool) -> void:
	_leave_nest()
	war.drop_gun(gun, gun.global_transform, velocity + way * (4.0 if blast else 1.0) + Vector3.UP * 1.5)
	gun = null
	if not head: war.effects.play("scream", head_at(), 0.6, _voice)
	war.gore.kill(_model, _rig, way, head, blast)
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
	if alive() and (victim == war.player or randf() < 0.25): _bark("laugh")

func _bark(sound: String, sure := false) -> void:
	if sure or war.now > _next_bark or war.now < _next_bark - 20.0:
		_next_bark = war.now + randf_range(0.8, 2.0)
		war.effects.play(sound, head_at(), 0.75, _voice)

func charge() -> void:
	charging = true
	_think_at = war.now + randf() * 0.6
	_bark("charge", randf() < 0.5)
	if randf() < 0.4:       # go round the side
		_via = Vector3(clampf(global_position.x + randf_range(12, 20) * (1 if randf() < 0.5 else -1), -42, 42), 1.0, randf_range(-3, 3))

func _nest() -> Mount: return war.mounts[team]
func _leave_nest() -> void:
	if job == Guns.MG and _nest().held_by == self: _nest().held_by = null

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
		if at_post() and _nest().held_by == null: _nest().held_by = self
		elif not at_post(): _leave_nest()
		gun.visible = _nest().held_by != self
	if _sees and war.now > _duck_until:
		_aim_and_shoot(dt)
	else:
		gun.basis = gun.basis.orthonormalized().slerp(Basis(Vector3.RIGHT, -0.25), 1.0 - exp(-8.0 * dt)).orthonormalized()
	# Someone far away doesn't need moving every single frame.
	var far := global_position.distance_to(war.player.head_at())
	var every := 1 if far < 14.0 else 2 if far < 28.0 else 4
	if (war.frame + shadow) % every == 0:
		_swing(dt * every)
	if _floor: war.effects.shadow(shadow, _floor.position, _floor.normal, 0.0)

func _reload() -> void:
	if gun.stats.manual and not gun.chambered and gun.mag > 0 and war.now > gun._next:
		gun.rack()      # works the bolt or the pump
		gun._next = war.now + (1.8 if kind == Guns.SNIPER else 0.6)
		war.effects.play(gun.stats.slide_sound + "_home", gun.global_position, 0.6)
	if gun.rounds() > 0:
		return
	if _loaded_at < war.now - 0.1:
		_loaded_at = war.now + gun.stats.bot_reload
		if gun.eject() != Guns.NONE and gun.stats.feed == "mag":
			war.drop_mag(kind, 0, gun.global_position, velocity)
		war.effects.play("mag_out", gun.global_position, 0.6)
	elif war.now >= _loaded_at - 0.05:
		gun.refill()
		war.effects.play("mag_in", gun.global_position, 0.6)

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
	war.drop(l, Transform3D(Basis.IDENTITY, from), Vector3.ZERO)
	l.pull_pin()
	l.throw((flat / d + Vector3.UP).normalized() * speed)
	war.effects.play("swing", from, 0.7)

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
			if other == self or not other is Bot or other.health <= 0.0: continue
			var away := global_position - other.global_position
			away.y = 0
			if away.length_squared() < 0.64:
				_push += away.normalized() * 2.0 if away.length() > 0.01 else Vector3(randf() - 0.5, 0, randf() - 0.5)
	velocity = velocity.move_toward(want + _push, 14.0 * dt)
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
	gun.global_basis = Basis.looking_at(aim, Vector3.UP if absf(aim.normalized().y) < 0.98 else Vector3.BACK)
	var flat := Vector3(aim.x, 0, aim.z)
	if not ready or (-global_basis.z).angle_to(flat) > 0.26:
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
func _swing(dt: float) -> void:
	var speed := velocity.length()
	var effort := clampf(speed / SPEED, 0, 1)
	_stride += speed * dt * 3.2
	_flinch = move_toward(_flinch, 0.0, dt * 5.0)
	var lift := maxf(0.0, sin(_stride)) * effort
	var neck := Vector3(0, NECK, 0)
	_model.position.y = lift * 0.06
	_model.rotation = Vector3(-0.22 * effort + _flinch * 0.3, 0, sin(_stride) * 0.06 * effort)
	# Eyes on whoever it's after, or looking about.
	var look := Basis(Vector3.UP, sin(war.now * 0.7 + _voice * 40.0) * 0.6)
	if _sees and _target != null:
		var way := (global_basis.inverse() * (_target.head_at() - head_at())).normalized()
		way.z = minf(way.z, -0.3)
		look = Basis.looking_at(way)
	_rig.turn_head(look)
	var aim := -gun.basis.z
	if job == Guns.MG and _nest().held_by == self:
		for side: String in ["L", "R"]:
			var x := -0.055 if side == "L" else 0.055
			var at: Vector3 = _model.to_local(_nest().gun.to_global(Mount.HANDLES + Vector3(x, 0, 0)))
			_rig.reach(side, at + Vector3(0, 0, 0.07) - neck, Vector3(x * 12.0, -1, 0.3), Vector3.FORWARD, Vector3.UP)
		return
	_rig.reach("R", gun.position - aim * 0.07 - neck, Vector3(0.6, -1, 0.2), aim, gun.basis.x)
	var arm := (war.now - _throw_at) / 0.45
	if arm < 1.6:       # over the shoulder and away
		var a := lerpf(2.4, 0.2, clampf(arm - 0.35, 0, 1))
		_rig.reach("L", Vector3(-0.2, 0.15 + 0.45 * sin(a), -0.55 * cos(a)), Vector3(-1, 0, 0.3), Vector3(0, 0.6, -0.8), Vector3.BACK)
		return
	var hand := Vector3(-0.3, 0.07 + lift * 0.22, -0.1 - cos(_stride) * 0.3 * effort) - neck
	var fingers := Vector3(-0.2, 0, -1)
	var back := Vector3.UP
	if gun.stats.fore != Vector3.INF:       # standing still, both hands on the gun
		var k := smoothstep(1.4, 0.4, speed)
		var fore: Vector3 = gun.position + gun.basis * (gun.stats.fore + Vector3(-0.02, -0.03, 0.05)) - neck
		hand = hand.lerp(fore, k)
		if k > 0.5:
			fingers = (aim + gun.basis.x * 0.5).normalized()
			back = -gun.basis.y
	_rig.reach("L", hand, Vector3(-1, -0.2, 0.4), fingers, back)
