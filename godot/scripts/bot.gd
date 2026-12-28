class_name Bot
extends Soldier
## A computer-controlled ape. It shoots from the fire step until its team goes over the top, then charges.

const RESPAWN := 4.0
const SPEED := 4.0
const NECK := 0.74
const HOLD := Vector3(0.17, 0.54, -0.4)
const DUCK := 0.45
# [aim spread in degrees, seconds before shooting, damage]
const SKILL := [[6.0, 1.0, 0.5], [3.6, 0.6, 0.75], [2.0, 0.35, 1.0]]

var kind := 0
var gun: Gun
var charging := false
var velocity := Vector3.ZERO
var _model: Node3D
var _rig: Rig
var _target: Soldier
var _sees := false
var _aim_high := false      # only their head shows
var _saw_at := 0.0
var _think_at := 0.0
var _strafe_at := 0.0
var _burst_end := 0.0
var _burst_next := 0.0
var _loaded_at := 0.0       # when the reload finishes
var _stride := 0.0
var _post := Vector3.ZERO
## Where we are on the walkable map. It's rougher than the ground, so its height differs a little.
var _walk := Vector3.ZERO
var _path := PackedVector3Array()
var _step := 0

func _init(w: War, t: int, k: int) -> void:
	war = w
	team = t
	kind = k

func head_at() -> Vector3: return global_position + Vector3.UP * 0.8
func body_bottom() -> Vector3: return global_position + Vector3.UP * 0.35
func eyes() -> Vector3: return global_position + Vector3.UP * 0.75

func _build() -> void:
	if _model != null:
		_model.queue_free()
	_model = Node3D.new()
	add_child(_model)
	_rig = Rig.new()
	_rig.position.y = NECK
	_rig.wear(team)
	_rig.grip("R")
	_model.add_child(_rig)
	gun = Gun.new(kind)
	gun.position = HOLD
	_model.add_child(gun)

func join(t: int) -> void:
	team = t
	spawn()

func spawn() -> void:
	_build()
	_walk = NavigationServer3D.map_get_closest_point(war.nav_map, war.spawn_point(team))
	global_position = Vector3(_walk.x, war.ground_at(_walk), _walk.z)
	rotation = Vector3(0, 0.0 if team == 0 else PI, 0)
	velocity = Vector3.ZERO
	_path.clear()
	_target = null
	_sees = false
	charging = false
	_post = war.free_post(self)
	_think_at = war.now + randf() * 0.25
	_go(_post)
	revive()

func on_died(way: Vector3, head: bool, blast: bool) -> void:
	war.drop_gun(gun, gun.global_transform, velocity + way * (4.0 if blast else 1.0) + Vector3.UP * 1.5)
	gun = null
	war.gore.kill(_model, _rig, way, head, blast)
	_model = null

func charge() -> void:
	charging = true
	_think_at = war.now + randf() * 0.6

func tick(dt: float) -> void:
	if not alive():
		if war.now > died_at + RESPAWN:
			spawn()
		return
	heal(dt)
	_reload()
	if war.now >= _think_at:
		_think_at = war.now + 0.25
		_think()
	if _target != null and not _target.alive():
		_target = null
		_sees = false
	_run(dt)
	if _sees:
		_aim_and_shoot(dt)
	else:
		gun.basis = Basis.IDENTITY
	_swing(dt)

func _reload() -> void:
	if gun.rounds() > 0:
		return
	if _loaded_at < war.now - 0.1:
		_loaded_at = war.now + gun.stats.bot_reload
		if gun.eject() != Guns.NONE:
			war.drop_mag(kind, 0, gun.global_position, velocity)
	elif war.now >= _loaded_at - 0.05:
		gun.refill()
		war.effects.play("slide", gun.global_position, 0.5)

func at_post() -> bool:
	return not charging and Vector2(_walk.x - _post.x, _walk.z - _post.z).length() < 0.6

func _think() -> void:
	var best := INF
	var best_seen := INF
	var nearest: Soldier
	var seen: Soldier
	var high := false
	for other in war.soldiers:
		if not other.alive() or other.team == team:
			continue
		var d := eyes().distance_to(other.head_at())
		if d < best:
			best = d
			nearest = other
		if d < best_seen and d < gun.stats.bot_range * 1.3:
			var chest_shows := war.can_see(eyes(), other.chest())
			if chest_shows or war.can_see(eyes(), other.head_at()):
				best_seen = d
				seen = other
				high = not chest_shows
	var chosen := seen if seen != null else nearest
	if seen != null and (not _sees or chosen != _target):
		_saw_at = war.now
	_target = chosen
	_aim_high = high
	_sees = seen != null
	if not charging:
		if not at_post() and _step >= _path.size():
			_go(_post)
		return
	if _target == null:
		return
	if not _sees or best_seen > gun.stats.bot_range * 0.6:
		_go(_target.body_bottom())
	elif war.now >= _strafe_at:
		_strafe_at = war.now + randf_range(0.8, 2.0)
		_go(global_position + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)))

func _go(to: Vector3) -> void:
	_path = NavigationServer3D.map_get_path(war.nav_map, _walk, to, true)
	_step = 1

func _run(dt: float) -> void:
	var want := Vector3.ZERO
	while _step < _path.size():
		var to := _path[_step] - global_position
		to.y = 0
		if to.length() > 0.3:
			want = to.normalized() * SPEED
			break
		_step += 1
	for other in war.soldiers:     # don't stand inside each other
		var away := global_position - other.global_position if other is Bot else Vector3.ONE * 9.0
		away.y = 0
		if other != self and other.alive() and away.length() < 0.8:
			want += away.normalized() * 2.0 if away.length() > 0.01 else Vector3(randf() - 0.5, 0, randf() - 0.5)
	velocity = velocity.move_toward(want, 14.0 * dt)
	if velocity.length() > 0.05:
		_walk = NavigationServer3D.map_get_closest_point(war.nav_map, _walk + velocity * dt)
		if not _sees:
			_face(velocity, dt)
	elif at_post() and not _sees:
		_face(Vector3(0, 0, -1 if team == 0 else 1), dt)
	# Steps are climbed quickly rather than in one jump. Reloading on the fire step is done ducked.
	var y := war.ground_at(_walk)
	if at_post() and gun.rounds() == 0:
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
	gun.global_basis = Basis.looking_at(aim, Vector3.UP if absf(aim.normalized().y) < 0.98 else Vector3.BACK)
	var skill: Array = SKILL[war.skill]
	var flat := Vector3(aim.x, 0, aim.z)
	if war.now < _saw_at + skill[1] or (-global_basis.z).angle_to(flat) > 0.26:
		return
	# Shooting in bursts gives everyone a chance to move.
	if war.now >= _burst_next:
		_burst_end = war.now + randf_range(0.4, 0.9)
		_burst_next = _burst_end + randf_range(0.5, 1.3)
	if war.now < _burst_end and gun.try_fire(war.now, true, true):
		war.fire(self, gun, origin, gun.to_global(gun.stats.muzzle), aim, skill[0], skill[2])

# Apes have no legs, so they run on the hand that isn't holding the gun.
func _swing(dt: float) -> void:
	var speed := velocity.length()
	var effort := clampf(speed / SPEED, 0, 1)
	_stride += speed * dt * 3.2
	var lift := maxf(0.0, sin(_stride)) * effort
	var down := Vector3(0, NECK, 0)
	_rig.reach("L", Vector3(-0.3, 0.07 + lift * 0.22, -0.1 - cos(_stride) * 0.3 * effort) - down,
		Vector3(-1, 0.2, 0.4), Vector3(-0.2, 0, -1), Vector3.UP)
	var aim := -gun.basis.z
	_rig.reach("R", HOLD - aim * 0.07 - down, Vector3(0.6, -1, 0.2), aim, gun.basis.x)
	_model.position.y = lift * 0.06
