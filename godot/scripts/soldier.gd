class_name Soldier
extends Node3D
## Health and hit shapes shared by you and the bots.

const MAX_HEALTH := 100.0
const SPAWN_PROTECTION := 1.5
const HEAL_DELAY := 6.0
const HEAL_PER_SECOND := 15.0

var war: War
var team := 0
var health := 0.0
var died_at := 0.0
var head_radius := 0.18
var body_radius := 0.25
var _hurt_at := -100.0
var _safe_until := 0.0

func alive() -> bool: return health > 0.0
func head_at() -> Vector3: return global_position
func body_bottom() -> Vector3: return global_position
func body_top() -> Vector3: return head_at() + Vector3.DOWN * 0.25
func chest() -> Vector3: return body_bottom().lerp(body_top(), 0.6)

func revive() -> void:
	health = MAX_HEALTH
	_safe_until = war.now + SPAWN_PROTECTION

func heal(dt: float) -> void:
	if alive() and war.now > _hurt_at + HEAL_DELAY:
		health = minf(MAX_HEALTH, health + HEAL_PER_SECOND * dt)

## "way" is the direction the bullet or blast was going.
func hurt(damage: float, by: Soldier, at := chest(), way := Vector3.UP, head := false, blast := false) -> void:
	if not alive() or by.team == team or war.now < _safe_until or not war.fighting():
		return
	health = maxf(0.0, health - damage)
	_hurt_at = war.now
	war.effects.play("hurt", head_at(), 0.8)
	war.gore.wound(at, way, damage)
	if alive():
		on_hurt()
		return
	died_at = war.now
	on_died(way, head, blast)
	war.add_point(by.team)

func on_hurt() -> void: pass
func on_died(_way: Vector3, _head: bool, _blast: bool) -> void: pass
func spawn() -> void: pass
