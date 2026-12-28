class_name Gun
extends Node3D
## One gun: what's loaded in it, and its moving parts. Reloading is by hand:
## drop the empty magazine, push in a full one, then pull the slide. Shotguns take shells and are pumped.

var kind: int
var stats: Dictionary
var mag := Guns.NONE        # rounds in the magazine, or NONE when there isn't one
var chambered := false
var locked := false         # the slide stays back after the last shot
var pulled := 0.0           # how far a hand is holding the slide back, 0 to 1
var kick := 0.0             # the slide jumping back and the gun jolting
var climb := Vector2.ZERO   # degrees the barrel has been thrown up and sideways
var heat := 0.0             # machine guns only
var steam := false          # too hot to fire
var _back := false          # the slide has come all the way back
var _next := 0.0
var _slide: MeshInstance3D
var _mag: MeshInstance3D

func _init(k: int) -> void:
	kind = k
	stats = Guns.STATS[k]
	add_child(Guns.part(k))
	if stats.feed == "mag" or stats.feed == "rocket":
		_mag = Guns.part(k, "_Mag")
		_mag.position = stats.seat
		add_child(_mag)
	if stats.pull > 0.0:
		_slide = Guns.part(k, "_Slide")
		add_child(_slide)
	refill()

func has_slide() -> bool: return stats.pull > 0.0
func rounds() -> int: return maxi(mag, 0) + (1 if chambered else 0)
func ready_to_fire() -> bool: return not steam if kind == Guns.MG else chambered if has_slide() else mag > 0

func refill() -> void:
	mag = stats.mag - (1 if has_slide() else 0)
	chambered = has_slide()
	locked = false
	pulled = 0.0
	_back = false
	_next = 0.0

## True if a shot leaves the gun now.
func try_fire(now: float, held: bool, pressed: bool) -> bool:
	if stats.melee > 0.0 or now < _next or pulled > 0.1 or not ready_to_fire() or not (held if stats.auto else pressed):
		return false
	_next = now + stats.gap
	kick = 1.0
	if kind == Guns.MG:
		heat += 0.029
		steam = heat >= 1.0
	elif not has_slide():
		mag = Guns.NONE
	elif stats.manual:
		chambered = false
	elif mag > 0:
		mag -= 1
	else:
		chambered = false
		locked = true
	return true

func recoil(steady: bool) -> void:
	var k: float = stats.kick * (stats.steady if steady else 1.0)
	climb = (climb + Vector2(randf_range(-0.35, 0.35), randf_range(0.8, 1.2)) * k).limit_length(14.0)

## Takes the magazine out and returns how many rounds were in it, or NONE.
func eject() -> int:
	var had := mag
	mag = Guns.NONE
	return had

func wants(count: int) -> bool:
	return mag < stats.mag if stats.feed == "shells" else mag == Guns.NONE and count > 0

## Returns how many didn't fit.
func insert(count: int) -> int:
	if stats.feed != "shells":
		mag = count
		return 0
	var fits := mini(count, stats.mag - mag)
	mag += fits
	return count - fits

## The hand on the slide has moved it. Returns "back" or "home" when it gets there.
func work(to: float) -> String:
	pulled = clampf(to, 0.0, 1.0)
	if pulled > 0.8 and not _back:
		_back = true
		return "back"
	if pulled < 0.25 and _back:
		rack()
		return "home"
	return ""

## The slide has been back and gone home again. A round that was already in there is thrown out.
func rack() -> void:
	_back = false
	locked = false
	chambered = mag > 0
	if chambered:
		mag -= 1

## Called every frame by whoever has it. One lying about needs no time.
func tick(dt: float) -> void:
	kick = move_toward(kick, 0.0, dt * 9.0)
	climb *= exp(-7.0 * dt)
	if kind == Guns.MG:
		heat = maxf(0.0, heat - dt * 0.16)
		if heat < 0.4: steam = false
	if _mag != null:
		_mag.visible = mag != Guns.NONE
	if _slide != null:
		_slide.position.z = stats.pull * maxf(pulled, maxf(1.0 if locked else 0.0, 0.0 if stats.manual else kick))
