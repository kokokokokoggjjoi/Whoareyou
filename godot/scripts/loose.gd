class_name Loose
extends Node3D
## Something that isn't fixed down: a gun, ammunition, a grenade, a signal canister or a banana.
## Lying about, it falls, bounces and comes to rest on its side. In a hand, it just goes where it's put.

var war: War
var what := "gun"           # gun, mag, grenade, canister, banana
var gun: Gun
var kind := 0               # of gun, or of the gun the ammunition fits
var rounds := 0
var velocity := Vector3.ZERO
var resting := false
var on_rack := -1           # which spare place it is lying in, if any
var dies := INF
var by: Soldier             # who threw it
var armed := false          # the pin is out
var goes := INF             # when it goes off
var uid := 0                # the host's number for it
var tag := 0                # until then, the number given by whoever dropped it
var from := 0               # and who that was
var _home := Transform3D.IDENTITY       # where the host says it came to rest
var _homing := false
var _spin := Vector3.ZERO
var _pin: MeshInstance3D
var _puff := 0.0

static func of_gun(w: War, g: Gun) -> Loose:
	var l := Loose.new()
	l.war = w
	l.gun = g
	l.kind = g.kind
	l.dies = w.now + 60.0
	g.pulled = 0.0
	g.climb = Vector2.ZERO
	if g.get_parent() != null:
		g.get_parent().remove_child(g)
	g.top_level = false
	g.transform = Transform3D.IDENTITY
	g.visible = true
	g.tick(1.0)
	l.add_child(g)
	return l

static func of_mag(w: War, k: int, count: int) -> Loose:
	var l := Loose.new()
	l.war = w
	l.what = "mag"
	l.kind = k
	l.rounds = count
	l.dies = w.now + 12.0
	l.add_child(Guns.part(k, "_Mag"))
	return l

static func of_thing(w: War, name_: String) -> Loose:
	var l := Loose.new()
	l.war = w
	l.what = name_
	l.dies = w.now + 40.0
	l.add_child(Guns.model(name_.capitalize()))
	if name_ == "grenade":
		l._pin = Guns.model("Pin")
		l.add_child(l._pin)
	return l

func pull_pin() -> void:
	armed = true
	if _pin != null:
		_pin.visible = false
	war.shout("pin", global_position, 0.8)

func throw(v: Vector3) -> void:
	velocity = v.limit_length(20.0)
	resting = false
	_homing = false
	on_rack = -1
	_spin = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (1.0 + velocity.length())
	if armed and goes == INF:
		goes = war.now + (3.0 if what == "grenade" else 2.0)
		dies = INF

func settle(at: Transform3D) -> void:
	_home = at.orthonormalized()
	_homing = true
	resting = true

func tick(dt: float) -> void:
	if armed and war.now > _puff:
		_puff = war.now + (0.09 if what == "grenade" else 0.05)
		if what == "canister": war.effects.smoke(global_position + Vector3.UP * 0.1, Vector3(randf_range(-0.3, 0.3), 1.8, randf_range(-0.3, 0.3)), 0.25, 1.9, 3.0, Color(0.85, 0.12, 0.08, 0.65), 0.7, -0.2)
		else: war.effects.smoke(global_position, Vector3.UP * 0.4, 0.05, 0.25, 0.6, Color(0.8, 0.8, 0.8, 0.35))
	if _homing:
		global_transform = global_transform.interpolate_with(_home, 1.0 - exp(-14.0 * dt)).orthonormalized()
		_homing = global_position.distance_to(_home.origin) > 0.002
	if resting:
		return
	velocity.y -= 9.81 * dt
	var step := velocity * dt
	var hit := war.ray(global_position, global_position + step + step.normalized() * 0.05)
	if hit.is_empty():
		global_position += step
		if _spin.length() > 0.01:
			global_basis = (Basis(_spin.normalized(), _spin.length() * dt) * global_basis).orthonormalized()
		if global_position.y < -20.0:
			dies = 0.0
		return
	var n: Vector3 = hit.normal
	global_position = hit.position + n * 0.04
	if velocity.length() > 1.6 or n.y < 0.5:
		velocity = velocity.bounce(n) * 0.35 + n * 0.1
		_spin *= 0.5
		if velocity.length() > 0.8:
			war.effects.play("thud", global_position, 0.45, 1.0 if what == "gun" else 1.4)
		return
	# Settle on its side, pointing the way it was pointing.
	var ahead := (-global_basis.z).slide(n)
	ahead = ahead.normalized() if ahead.length() > 0.1 else n.cross(Vector3.RIGHT).normalized()
	global_basis = Basis(n * (1.0 if global_basis.x.dot(n) >= 0.0 else -1.0), Vector3.ZERO, -ahead)
	global_basis.y = global_basis.z.cross(global_basis.x)
	velocity = Vector3.ZERO
	resting = true
	war.net.settled(self)
