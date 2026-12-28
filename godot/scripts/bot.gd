class_name Bot
extends Soldier
## A computer-controlled ape: finds the nearest enemy, runs to them and shoots.

const RESPAWN := 4.0
const SPEED := 4.0
const NECK := 0.74
const HOLD := Vector3(0.17, 0.54, -0.4)
# [aim spread in degrees, seconds before shooting, damage]
const SKILL := [[7.0, 1.0, 0.5], [4.5, 0.6, 0.75], [2.5, 0.35, 1.0]]

var held: Guns.Held
var velocity := Vector3.ZERO
var _model := Node3D.new()
var _rig: Rig
var _gun: MeshInstance3D
var _target: Soldier
var _sees := false
var _saw_at := 0.0
var _think_at := 0.0
var _strafe_at := 0.0
var _burst_end := 0.0
var _burst_next := 0.0
var _stride := 0.0
## Where we are on the walkable map. It's rougher than the ground, so its height differs a little.
var _walk := Vector3.ZERO
var _path := PackedVector3Array()
var _step := 0

func _init(w: War, t: int, kind: int) -> void:
	war = w
	team = t
	held = Guns.Held.new(kind)
	add_child(_model)
	_rig = Rig.new("Ape")
	_rig.position.y = NECK
	_rig.wear(team)
	_rig.grip("R")
	_model.add_child(_rig)
	_gun = Guns.model(Guns.PARTS[kind])
	_gun.position = HOLD
	_model.add_child(_gun)

func head_at() -> Vector3: return global_position + Vector3.UP * 0.8
func body_bottom() -> Vector3: return global_position + Vector3.UP * 0.35

func join(t: int) -> void:
	team = t
	_rig.wear(t)
	spawn()

func spawn() -> void:
	global_position = war.spawn_point(team)
	_walk = NavigationServer3D.map_get_closest_point(war.nav_map, global_position)
	rotation = Vector3(0, 0.0 if team == 0 else PI, 0)
	velocity = Vector3.ZERO
	_path.clear()
	_model.visible = true
	_model.transform = Transform3D.IDENTITY
	held.refill()
	_target = null
	_sees = false
	_think_at = war.now + randf() * 0.25
	revive()

func on_died() -> void:
	_model.position.y = 0.2
	_model.rotation.x = deg_to_rad(85)

func tick(dt: float) -> void:
	if not alive():
		_model.visible = war.now < died_at + 1.5
		if war.now > died_at + RESPAWN:
			spawn()
		return
	heal(dt)
	held.tick(war.now)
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
		_gun.basis = Basis.IDENTITY
	_swing(dt)

func _think() -> void:
	var best := INF
	var best_seen := INF
	var nearest: Soldier
	var seen: Soldier
	for other in war.soldiers:
		if not other.alive() or other.team == team:
			continue
		var d := head_at().distance_to(other.head_at())
		if d < best:
			best = d
			nearest = other
		if d < best_seen and war.can_see(head_at(), other.chest()):
			best_seen = d
			seen = other
	var chosen := seen if seen != null else nearest
	if seen != null and (not _sees or chosen != _target):
		_saw_at = war.now
	_target = chosen
	_sees = seen != null
	if _target == null:
		return
	if not _sees or best_seen > held.stats.bot_range:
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
		global_position = Vector3(_walk.x, war.ground_at(_walk), _walk.z)
		if not _sees:
			_face(velocity, dt)

func _face(way: Vector3, dt: float) -> void:
	rotation.y = rotate_toward(rotation.y, atan2(-way.x, -way.z), deg_to_rad(500) * dt)

func _aim_and_shoot(dt: float) -> void:
	# Rockets go for the feet, where the blast catches a target that dodges.
	var at := _target.body_bottom() if held.kind == Guns.RPG else _target.chest()
	var origin := global_position + Vector3.UP * 0.65
	var aim := at - origin
	if aim.length() < 0.1:
		return
	_face(aim, dt)
	_gun.global_basis = Basis.looking_at(aim, Vector3.UP if absf(aim.normalized().y) < 0.98 else Vector3.BACK)
	var skill: Array = SKILL[war.skill]
	var flat := Vector3(aim.x, 0, aim.z)
	if war.now < _saw_at + skill[1] or (-global_basis.z).angle_to(flat) > 0.26:
		return
	# Shooting in bursts gives everyone a chance to move.
	if war.now >= _burst_next:
		_burst_end = war.now + randf_range(0.4, 0.9)
		_burst_next = _burst_end + randf_range(0.5, 1.3)
	if war.now < _burst_end and held.try_fire(war.now, true, true):
		war.fire(self, held.stats, held.kind, origin, _gun.to_global(held.stats.muzzle), aim, skill[0], skill[2])

# Apes have no legs, so they run on the hand that isn't holding the gun.
func _swing(dt: float) -> void:
	var speed := velocity.length()
	var effort := clampf(speed / SPEED, 0, 1)
	_stride += speed * dt * 3.2
	var lift := maxf(0.0, sin(_stride)) * effort
	var down := Vector3(0, NECK, 0)
	_rig.reach("L", Vector3(-0.3, 0.07 + lift * 0.22, -0.1 - cos(_stride) * 0.3 * effort) - down,
		Vector3(-1, 0.2, 0.4), Vector3(-0.2, 0, -1), Vector3.UP)
	var aim := -_gun.basis.z
	_rig.reach("R", HOLD - aim * 0.07 - down, Vector3(0.6, -1, 0.2), aim, _gun.basis.x)
	_model.position.y = lift * 0.06
