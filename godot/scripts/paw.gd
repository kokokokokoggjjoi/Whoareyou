class_name Paw
## What hands can touch. Each hand is a ball that the world stops, and you move by pushing off with it.
##
## A ball that starts inside something goes straight through it: the physics engine ignores whatever a sweep starts in.
## So a hand always stops a little short of things, and whenever it's been put somewhere rather than moved there, it's
## made sure that it's out in the open first.

const RADIUS := 0.05
const SKIN := 0.004             # how far short of things it stops
const STICK := 0.004            # and how far off you can lift before it lets go, so a shaky hand doesn't flicker
const LAUNCH := 0.8             # but moving away this fast, it lets go at once, or jumps would lose their push
const SLIP := 0.03              # 0 = hands stick completely, 1 = ice. Only matters when your body can't follow your hand
const LEAP := 0.35              # no hand moves this far in a frame. It was lost sight of, or you turned
const TOO_FAR := 1.0            # a hand held up this far from your real one gives up
const FAR := 0.3                # or this far, if nothing is in your real hand's way
const FINGERS := 0.105          # from the middle of the palm to the fingertips
const PALM := 0.012             # half as thick as a hand

var war: War
var _ball := SphereShape3D.new()
var _fat := SphereShape3D.new()
var _ask := PhysicsShapeQueryParameters3D.new()

func _init(w: War) -> void:
	war = w
	_ball.radius = RADIUS
	_fat.radius = RADIUS + SKIN
	_ask.collision_mask = War.WORLD

func _space() -> PhysicsDirectSpaceState3D: return war.get_world_3d().direct_space_state

func is_free(at: Vector3) -> bool:
	_ask.shape = _ball
	_ask.transform.origin = at
	_ask.motion = Vector3.ZERO
	return _space().intersect_shape(_ask, 1).is_empty()

## Moves a spot away from whatever is too close to it.
func clear_of(at: Vector3) -> Vector3:
	_ask.shape = _fat
	_ask.motion = Vector3.ZERO
	for i in 5:
		_ask.transform.origin = at
		var near := _space().get_rest_info(_ask)
		if near.is_empty(): break
		var out: Vector3 = at - near.point
		var deep := _fat.radius - out.length()
		if deep < 0.0003: break
		at += (out.normalized() if out.length() > 0.001 else near.normal) * deep
	return at

## Moves a ball until something stops it: [where it got to, whether anything did, which way that faces].
func sweep(from: Vector3, to: Vector3) -> Array:
	_ask.shape = _ball
	_ask.transform.origin = from
	_ask.motion = to - from
	var part := _space().cast_motion(_ask)
	if part.is_empty() or part[0] >= 1.0: return [to, false, Vector3.UP]
	var safe := from + (to - from) * part[0]
	_ask.transform.origin = from + (to - from) * part[1]
	_ask.motion = Vector3.ZERO
	var on := _space().get_rest_info(_ask)
	var normal: Vector3 = (_ask.transform.origin - on.point).normalized() if on and _ask.transform.origin.distance_to(on.point) > 0.001 else (from - to).normalized()
	var spot := clear_of(safe)
	if not is_free(spot): spot = safe if is_free(safe) else from
	return [spot, true, normal]

## Puts a hand as near to your real one as an arm from your head could get it.
func place(h: Player.Hand, head: Vector3, to: Vector3) -> void:
	h.touching = false
	h.lost = false
	if not is_free(head) or (is_free(to) and war.can_see(head, to)):
		h.ball = to
		return
	var got := sweep(head, to)
	h.ball = got[0]
	h.lost = got[1]

## After turning, which carries your hands round with you.
func turned(h: Player.Hand, head: Vector3, to: Vector3) -> void:
	if h.lost or not war.can_see(head, h.ball):
		place(h, head, to)
		return
	if is_free(h.ball): return
	var out := clear_of(h.ball)     # the ground isn't quite as high here
	if out.distance_to(h.ball) < 0.08 and is_free(out) and war.can_see(head, out):
		h.normal = (out - h.ball).normalized()
		h.ball = out
		h.touching = true
	else: place(h, head, to)

## Moves a hand towards your real one. Gives back how far your body has to move to put the two together again.
func reach(h: Player.Hand, head: Vector3, to: Vector3, speed: Vector3) -> Vector3:
	if h.lost:
		place(h, head, to)
		return Vector3.ZERO
	if h.touching:
		var off := to - h.ball
		var gone := speed.dot(h.normal) > LAUNCH and off.dot(h.normal) > -0.001 and off.slide(h.normal).length() < 0.004     # you've pushed off
		if not gone and _holds(h, to): return _push(h, to)
	var got := sweep(h.ball, to)
	h.ball = got[0]
	h.touching = got[1]
	if h.touching: h.normal = got[2]
	return _push(h, to) if h.touching else Vector3.ZERO

func _push(h: Player.Hand, to: Vector3) -> Vector3:
	var push := h.ball - to
	return push - h.normal * minf(0.0, push.dot(h.normal))      # you can push off things, not pull yourself to them

## Is a hand that was touching something still on it?
func _holds(h: Player.Hand, to: Vector3) -> bool:
	var got := sweep(h.ball, to - h.normal * (SKIN + STICK))
	if not got[1]: return false
	if (to - h.ball).dot(h.normal) > STICK and got[0].distance_to(h.ball) > 0.01: return false      # off this and on to something else
	if got[2].dot(h.normal) < 0.9 and (to - h.ball).length() > 0.004:
		# In a corner. It's on whichever side you're pushing against.
		var way := (to - h.ball).normalized()
		if way.dot(got[2]) < way.dot(h.normal) - 0.25: h.normal = got[2]
	return true

## Once your body has moved.
func settle(h: Player.Hand, head: Vector3, to: Vector3) -> void:
	if h.lost:
		place(h, head, to)
		return
	if h.touching and _holds(h, to):
		var along := (to - h.ball).slide(h.normal)
		if along.length() > 0.002: h.ball = sweep(h.ball, h.ball + along * SLIP)[0]
	else:
		var got := sweep(h.ball, to)
		h.ball = got[0]
		h.touching = got[1]
		if h.touching: h.normal = got[2]
	var off := h.ball.distance_to(to)
	if off > TOO_FAR or (off > FAR and is_free(to) and not sweep(head, to)[1]): place(h, head, to)

## Turns a hand so its fingers don't go into anything. "at" is the middle of the palm, "from" is somewhere near it that's
## sure to be out in the open. Gives back which way the fingers point.
func bend(from: Vector3, at: Vector3, fingers: Vector3) -> Vector3:
	var last := Vector3.ZERO
	for i in 4:
		var tip := at + fingers * FINGERS
		var hit := war.ray(from, tip + (tip - from).normalized() * PALM)
		if hit.is_empty(): break
		var n: Vector3 = hit.normal if hit.normal.dot(tip - from) < 0.0 else -hit.normal
		var high: float = (at - hit.position).dot(n)
		var least := clampf((PALM - high) / FINGERS, -1.0, 1.0)
		if fingers.dot(n) >= least: break
		if last != Vector3.ZERO and absf(n.dot(last)) < 0.8:        # a corner. They can only go along it
			var along := n.cross(last).normalized()
			fingers = (along * (1.0 if along.dot(fingers) >= 0.0 else -1.0) + (n + last) * 0.12).normalized()
			last = Vector3.ZERO
			continue
		last = n
		var flat := fingers.slide(n)
		if flat.length() < 0.05: flat = Vector3.UP.slide(n) if absf(n.y) < 0.9 else Vector3.FORWARD.slide(n)
		fingers = flat.normalized() * sqrt(1.0 - least * least) + n * least
	return fingers

## How far to move a hand that still has its fingers or wrist in something.
func nudge(from: Vector3, at: Vector3, fingers: Vector3) -> Vector3:
	var out := Vector3.ZERO
	for end: float in [FINGERS, -0.06]:
		var to := at + out + fingers * end
		var hit := war.ray(from, to + (to - from).normalized() * PALM)
		if hit.is_empty(): continue
		var n: Vector3 = hit.normal if hit.normal.dot(to - from) < 0.0 else -hit.normal
		out += n * clampf(PALM - (to - hit.position).dot(n), 0.0, 0.08)
	return out
