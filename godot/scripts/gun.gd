class_name Gun
extends Node3D
## One gun: what's loaded in it, and its moving parts.
## Reloading is by hand: drop the empty magazine, push in a full one, then pull the slide.

var kind: int
var stats: Dictionary
var mag := Guns.NONE        # rounds in the magazine, or NONE when there isn't one
var chambered := false
var locked := false         # the slide stays back after the last shot
var pulled := 0.0           # how far a hand is holding the slide back, 0 to 1
var kick := 0.0             # recoil, shown but not felt by your aim
var _next := 0.0
var _slide: MeshInstance3D
var _mag: MeshInstance3D

func _init(k: int) -> void:
	kind = k
	stats = Guns.STATS[k]
	add_child(Guns.part(k))
	_mag = Guns.part(k, "_Mag")
	_mag.position = stats.seat
	add_child(_mag)
	if stats.pull > 0.0:
		_slide = Guns.part(k, "_Slide")
		add_child(_slide)
	refill()

func has_slide() -> bool: return stats.pull > 0.0
func rounds() -> int: return maxi(mag, 0) + (1 if chambered else 0)
func ready_to_fire() -> bool: return chambered if has_slide() else mag > 0

func refill() -> void:
	mag = stats.mag - (1 if has_slide() else 0)
	chambered = has_slide()
	locked = false
	pulled = 0.0
	_next = 0.0

## True if a shot leaves the gun now.
func try_fire(now: float, held: bool, pressed: bool) -> bool:
	if now < _next or pulled > 0.1 or not ready_to_fire() or not (held if stats.auto else pressed):
		return false
	_next = now + stats.gap
	kick = 1.0
	if not has_slide():
		mag = Guns.NONE
	elif mag > 0:
		mag -= 1
	else:
		chambered = false
		locked = true
	return true

## Takes the magazine out and returns how many rounds were in it, or NONE.
func eject() -> int:
	var had := mag
	mag = Guns.NONE
	return had

func insert(count: int) -> bool:
	if mag != Guns.NONE:
		return false
	mag = count
	return true

## The slide has been pulled back and let go. A round that was already in there is thrown out.
func rack() -> void:
	locked = false
	chambered = mag > 0
	if chambered:
		mag -= 1

func _process(dt: float) -> void:
	kick = move_toward(kick, 0.0, dt * 9.0)
	_mag.visible = mag != Guns.NONE
	if _slide != null:
		_slide.position.z = stats.pull * maxf(pulled, maxf(1.0 if locked else 0.0, kick))
