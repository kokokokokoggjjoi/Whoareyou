class_name Soldier
extends Node3D
## Health, score and hit shapes shared by you and the bots.

const MAX_HEALTH := 100.0
const SPAWN_PROTECTION := 1.5
const HEAL_DELAY := 6.0
const HEAL_PER_SECOND := 15.0

var war: War
var team := 0
var title := ""             # the name others see
var health := 0.0
var died_at := 0.0
var kills := 0
var deaths := 0
var head_radius := 0.18
var body_radius := 0.25
var hit_from := Vector3.ZERO    # where the last thing that hurt us came from
var killer := ""
var hit_at := Vector3.ZERO       # the last hit: where, how hard and what did it
var hit_hard := 0.0
var hit_how := ""
var shadow := 0             # which soft shadow on the ground is ours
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

## "way" is the direction the bullet or blast was going. "how" is what did it. True if it did any harm.
func hurt(damage: float, by: Soldier, at := chest(), way := Vector3.UP, head := false, blast := false, how := "") -> bool:
	if not alive() or by.team == team or war.now < _safe_until or not war.fighting():
		return false
	health = maxf(0.0, health - damage)
	_hurt_at = war.now
	hit_from = at - way * 3.0
	hit_at = at
	hit_hard = damage
	hit_how = how
	war.gore.wound(self, at, way, damage, head, blast)
	war.effects.play("flesh", at, 0.8)
	if alive():
		if randf() < 0.6: war.effects.play("hurt", head_at(), 0.7)
		on_hurt(way)
	else:
		died_at = war.now
		deaths += 1
		by.kills += 1
		killer = by.title
		on_died(way, head, blast)
	war.struck(by, self, at, damage, head, how)
	return true

## The ape model, while it's in use.
func model() -> Rig: return null
func on_hurt(_way: Vector3) -> void: pass
func on_died(_way: Vector3, _head: bool, _blast: bool) -> void: pass
func spawn() -> void: pass
