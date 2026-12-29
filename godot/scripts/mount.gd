class_name Mount
extends Node3D
## A machine gun fixed to the front of a trench. Grab a handle, point it, and hold the trigger.

const TURN := deg_to_rad(52)
const UP := deg_to_rad(16)
const DOWN := deg_to_rad(24)
const HANDLES := Vector3(0, 0.005, 0.375)

var war: War
var team := 0
var gun := Gun.new(Guns.MG)
var held_by: Soldier
var _yaw := 0.0
var _pitch := 0.0
var _steam := 0.0

func _init(w: War, t: int, at: Transform3D) -> void:
	war = w
	team = t
	transform = at
	add_child(gun)

func handles() -> Vector3: return gun.to_global(HANDLES)

## People can take it from a bot, but not from each other.
func free_for(who: Soldier) -> bool: return held_by == null or held_by is Bot or held_by == who

## Where someone stands to use it.
func behind() -> Vector3: return global_transform * Vector3(0, -0.3, 1.0)

## Whether it can be pointed that way.
func covers(way: Vector3) -> bool:
	var a := _angles(way)
	return absf(a.x) < TURN and a.y < UP and a.y > -DOWN

func _angles(way: Vector3) -> Vector2:
	var w := (global_basis.inverse() * way).normalized()
	return Vector2(atan2(-w.x, -w.z), asin(clampf(w.y, -1, 1)))

func aim(way: Vector3, dt: float) -> void:
	var a := _angles(way)
	var k := 1.0 - exp(-14.0 * dt)      # it's heavy
	_yaw = lerpf(_yaw, clampf(a.x, -TURN, TURN), k)
	_pitch = lerpf(_pitch, clampf(a.y, -DOWN, UP), k)

func shoot(by: Soldier, extra_spread := 0.0, damage := 1.0) -> bool:
	if not gun.try_fire(war.now, true, true):
		return false
	war.fire(by, gun, gun.to_global(Vector3(0, 0.02, -0.1)), gun.to_global(gun.stats.muzzle), -gun.global_basis.z, extra_spread, damage)
	if gun.steam: war.effects.play("dry", global_position, 0.8)
	return true

func tick(dt: float) -> void:
	gun.tick(dt)
	var shake := gun.kick * 0.004
	gun.rotation = Vector3(_pitch + randf_range(-shake, shake), _yaw + randf_range(-shake, shake), 0)
	if gun.heat > 0.55 and war.now > _steam:
		_steam = war.now + (0.05 if gun.steam else 0.16)
		war.effects.smoke(gun.to_global(Vector3(0, 0.08, randf_range(-0.6, -0.1))), Vector3.UP * 0.8, 0.06, 0.4, 0.9, Color(0.9, 0.9, 0.9, 0.35), 1.0, -0.4)
