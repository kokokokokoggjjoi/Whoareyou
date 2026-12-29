extends SceneTree
## Tortures hand collision: godot --headless --path . --script tools/test_hands.gd
## Add "-- rest", "run", "trench", "fast", "turn", "wall", "climb" or "lobby" and a number to run one part with that seed.
## It moves your hands about the way people do, shaking a little like real tracking, and counts what you'd notice.

## The most of each that's allowed, out of a hundred frames, or in all for the ones with a unit.
## Your body follows a hand on a wall exactly, so punching one at 7 m/s jerks it about, and should.
const LIMITS := {"ball in a wall": 0.6, "ball behind a wall": 1.0, "stuck while free": 1.5, "fingers through a wall": 2.0, "wrist through a wall": 1.2,
	"hand jumps": 0.3, "hand flicks round": 0.7, "contact flickers": 0.7, "body jerks": 5.0, "biggest jump cm": 13.0, "drift mm": 15.0}

var war: War
var p: Player
var noise := RandomNumberGenerator.new()
var score := {}
var steps := 0
var bad := 0
var ball := SphereShape3D.new()
var q := PhysicsShapeQueryParameters3D.new()
var want := [Vector3.ZERO, Vector3.ZERO]        # where the real hands are, from the real head's floor
var tilt := [Vector3.ZERO, Vector3.ZERO]
var was := {}
var stuck := [0, 0]
var young := 0
var let_go := [-100, -100]

func bone(side: String, name_: String) -> Transform3D:
	var r := p._rig
	return r._skeleton.global_transform * r._skeleton.get_bone_global_pose(r._skeleton.find_bone(name_ + "." + side))

func add(what: String, n := 1.0) -> void: score[what] = score.get(what, 0.0) + n
func most(what: String, n: float) -> void: score[what] = maxf(score.get(what, 0.0), n)

func space() -> PhysicsDirectSpaceState3D: return war.get_world_3d().direct_space_state

## Is this spot inside something solid? Two different ways out both hitting the backs of faces, or no way back to the head.
func blocked(from: Vector3, to: Vector3) -> bool:
	var r := PhysicsRayQueryParameters3D.create(from, to, War.WORLD)
	r.hit_back_faces = false
	return not space().intersect_ray(r).is_empty()

func inside(at: Vector3, radius: float) -> bool:
	ball.radius = radius
	q.shape = ball
	q.collision_mask = War.WORLD
	q.transform = Transform3D(Basis.IDENTITY, at)
	return not space().intersect_shape(q, 1).is_empty()

func frame(moving_body := true) -> void:
	for i in 2:
		var c := p.hands[i].controller
		c.position = want[i] + Vector3(noise.randfn(0, 0.0006), noise.randfn(0, 0.0006), noise.randfn(0, 0.0006))
		c.rotation = tilt[i] + Vector3(noise.randfn(0, 0.003), noise.randfn(0, 0.003), noise.randfn(0, 0.003))
	p.camera.position = Vector3(noise.randfn(0, 0.0004), 1.0 + noise.randfn(0, 0.0004), noise.randfn(0, 0.0004))
	var dt := 1.0 / 72.0 * (2.0 if noise.randf() < 0.03 else 1.0)      # Quests drop a frame now and then
	var turning: bool = p.fake["right_stick"] != 0.0
	war._process(dt)
	young += 1
	if young < 25: was.clear(); return      # just been put here
	if turning: was.clear(); return
	steps += 1
	for i in 2:
		var h := p.hands[i]
		var to := p._target(h)
		var head := p.head_at()
		# The invisible ball that touches things.
		if blocked(head, h.ball) and blocked(h.ball, head): add("ball behind a wall")
		if inside(h.ball, 0.035): add("ball in a wall")
		# Stuck: your real hand is out in the open, away from the ball, and nothing is in the way.
		var free := not inside(to, 0.06) and not blocked(head, to) and not blocked(h.ball, to)
		stuck[i] = stuck[i] + 1 if free and h.ball.distance_to(to) > 0.06 else 0
		if stuck[i] > 2: add("stuck while free")
		# The hand you see.
		var hand := bone(h.side, "Hand")
		for f in (["012_end", "016_end"] if h.side == "L" else ["028_end", "032_end"]):
			var r := p._rig
			var tip: Vector3 = (r._skeleton.global_transform * r._skeleton.get_bone_global_pose(r._skeleton.find_bone("Bone." + f))).origin
			var hit := war.ray(h.ball, tip)
			if hit and hit.position.distance_to(tip) > 0.012: add("fingers through a wall", 0.5); most("fingers deepest cm", hit.position.distance_to(tip) * 100.0)
		if war.ray(h.ball, hand.origin): add("wrist through a wall")
		var key := h.side
		if was.has(key):
			var o: Dictionary = was[key]
			var real: float = (to - head).distance_to(o.to)
			var seen: float = (hand.origin - head).distance_to(o.hand)
			if seen > real * 2.0 + 0.05: add("hand jumps")
			most("biggest jump cm", (seen - real) * 100.0)
			var turned := rad_to_deg(hand.basis.get_rotation_quaternion().normalized().angle_to(o.turn))
			if turned - rad_to_deg(o.aim.angle_to(h.aim.get_rotation_quaternion())) > 25.0: add("hand flicks round"); most("biggest flick deg", turned)
			if o.touching and not h.touching: let_go[i] = steps
			if h.touching and not o.touching and steps - let_go[i] < 5: add("contact flickers")
		was[key] = {to = to - head, hand = hand.origin - head, turn = hand.basis.get_rotation_quaternion().normalized(), touching = h.touching, aim = h.aim.get_rotation_quaternion()}
	if was.has("head"):
		var v: Vector3 = (p.head_at() - was.head) / dt
		if was.has("v") and (v - was.v).length() > 6.0: add("body jerks")
		was.v = v
	was.head = p.head_at()

func start(at: Vector3, facing := 0.0) -> void:
	was.clear()
	young = 0
	stuck = [0, 0]
	want = [Vector3(-0.3, 0.8, -0.2), Vector3(0.3, 0.8, -0.2)]
	tilt = [Vector3.ZERO, Vector3.ZERO]
	for i in 2: p.hands[i].controller.position = want[i]
	p.teleport(at, facing)

func report(name_: String) -> void:
	var out := []
	for k: String in ["ball in a wall", "ball behind a wall", "stuck while free", "fingers through a wall", "wrist through a wall", "hand jumps", "hand flicks round", "contact flickers", "body jerks", "biggest jump cm", "biggest flick deg", "fingers deepest cm", "drift mm"]:
		if score.has(k): out.append("%s %.*f" % [k, 0, score[k]] if k.ends_with("m") or k.ends_with("deg") else "%s %.1f%%" % [k, 100.0 * score[k] / steps])
	var over := []
	for k: String in LIMITS:
		var n: float = score.get(k, 0.0) * (1.0 if k.ends_with("m") else 100.0 / steps)
		if n > LIMITS[k]: over.append(k)
	bad += over.size()
	print("%s %-22s %s%s" % ["FAIL " if over else "ok   ", name_, "too much: %s.  " % ", ".join(over) if over else "", ", ".join(out)])
	score.clear()
	steps = 0

func open_ground() -> Vector3:
	for i in 4000:
		var c := Vector3(noise.randf_range(-40, 40), 0, noise.randf_range(-42, 42))
		c.y = war.ground_at(Vector3(c.x, 4, c.z))
		var ok := c.y < 3.5
		for k in 8:
			var o := Vector3.FORWARD.rotated(Vector3.UP, k * PI / 4) * 3.0
			if war.ray(c + Vector3.UP * 0.35, c + o + Vector3.UP * 0.35) or absf(war.ground_at(c + o + Vector3.UP) - c.y) > 0.25: ok = false
		if ok: return c
	return Vector3.ZERO

## Somewhere at the bottom of a trench, near a wall.
func trench() -> Array:
	for i in 6000:
		var post: Vector3 = war.land.trenches.posts[noise.randi() % 2].pick_random()
		var at := post + Vector3(noise.randf_range(-3, 3), 0.5, noise.randf_range(-3, 3))
		if inside(at, 0.3): continue
		var a := noise.randf() * TAU
		var hit := war.ray(at, at + Vector3.FORWARD.rotated(Vector3.UP, a) * 1.0)
		if hit and absf(hit.normal.y) < 0.3 and hit.position.distance_to(at) > 0.3:
			var g := war.ground_at(at)
			return [Vector3(at.x, g + 0.62, at.z), a]
	return [Vector3.ZERO, 0.0]

## Hands wander wherever arms can go, at the speeds people move them.
func thrash(frames: int, speed: float, turns := false) -> void:
	var to := want.duplicate()
	for f in frames:
		for i in 2:
			if want[i].distance_to(to[i]) < 0.03 or noise.randf() < 0.01:
				var side := -1.0 if i == 0 else 1.0
				to[i] = Vector3(side * noise.randf_range(-0.15, 0.65), noise.randf_range(0.2, 1.35), noise.randf_range(-0.75, 0.3))
			want[i] = want[i].move_toward(to[i], speed / 72.0)
			tilt[i] = tilt[i].move_toward(Vector3(noise.randf_range(-1.2, 0.6), noise.randf_range(-0.8, 0.8), noise.randf_range(-1, 1)), 0.05)
		if turns and f % 45 == 20: p.fake["right_stick"] = 1.0 if noise.randf() < 0.5 else -1.0
		elif turns: p.fake["right_stick"] = 0.0
		frame()

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	Record.path = "user://hands_%s.cfg" % "_".join(args)
	war = load("res://main.tscn").instantiate()
	root.add_child(war)
	while not war.started: await process_frame
	war.set_process(false)
	for b in ["left_grip", "right_grip", "left_trigger", "right_trigger", "left_ax_button", "left_by_button", "right_ax_button", "right_by_button", "left_menu_button", "right_stick"]: war.player.fake[b] = 0.0
	war.record.settings.tips = 99
	p = war.player
	for part: String in [args[0]] if args else ["rest", "run", "trench", "fast", "turn", "wall", "climb", "lobby"]: _part(part, int(args[1]) if args.size() > 1 else 1)
	if FileAccess.file_exists(Record.path): DirAccess.remove_absolute(Record.path)
	print("FAILED: %d" % bad if bad else "ALL PASSED")
	quit(bad)

func _part(part: String, n: int) -> void:
	noise.seed = n
	seed(n)
	war.restart()
	for s in war.soldiers:
		if s is Bot: s.benched = true; s.health = 0.0
	p._safe_until = 1e9
	match part:
		"rest":         # lying still with both hands on the ground
			for k in 6:
				start(open_ground() + Vector3.UP * 0.65, noise.randf() * TAU)
				for f in 40: frame()
				var low := 0.32
				for f in 40:
					for i in 2: want[i] = want[i].lerp(Vector3(-0.3 if i == 0 else 0.3, low, -0.3), 0.1)
					frame()
				if k == 0: score.clear(); steps = 0
				var at := p.head_at()
				for f in 300: frame()
				most("drift mm", p.head_at().distance_to(at) * 1000.0)
			report("resting on hands")
		"run":
			for k in 4:
				start(open_ground() + Vector3.UP * 0.65, noise.randf() * TAU)
				for f in 400:
					for i in 2:
						var t := fmod(f / 38.0 + i * 0.5, 1.0)
						var z := lerpf(-0.55, 0.25, t * 2.0) if t < 0.5 else lerpf(0.25, -0.55, t * 2.0 - 1.0)
						want[i] = Vector3(-0.28 if i == 0 else 0.28, 0.38 - 0.08 * sin(t * TAU) if t < 0.5 else 0.45 + 0.3 * sin((t - 0.5) * TAU), z)
					frame()
			report("running")
		"trench":       # feeling about in a trench, against walls, corners, steps and sandbags
			for k in 12:
				var at := trench()
				start(at[0], at[1])
				thrash(180, 2.5)
			report("thrashing in a trench")
		"fast":
			for k in 12:
				var at := trench()
				start(at[0], at[1])
				thrash(180, 7.0)
			report("punching trench walls")
		"turn":
			for k in 12:
				var at := trench()
				start(at[0], at[1])
				thrash(180, 1.5, true)
			report("turning by a wall")
		"wall":         # both palms on a wall in front, pushing and sliding about
			for k in 12:
				var at := trench()
				start(at[0], at[1])
				for f in 180:
					var t := f / 72.0
					for i in 2: want[i] = Vector3((-0.2 if i == 0 else 0.2) + 0.12 * sin(t * 3.0 + i), 1.0 + 0.2 * sin(t * 2.0), lerpf(-0.2, -0.75, minf(1.0, t * 2.0)) + 0.04 * sin(t * 9.0))
					frame()
			report("palms on a wall")
		"climb":        # hand over hand up the wall and over the edge
			for k in 10:
				var at := trench()
				start(at[0], at[1])
				for f in 260:
					for i in 2:
						var t := fmod(f / 50.0 + i * 0.5, 1.0)
						var pull := t < 0.55
						var u := t / 0.55 if pull else (t - 0.55) / 0.45
						want[i] = Vector3(-0.2 if i == 0 else 0.2, lerpf(1.45, 0.75, u) if pull else lerpf(0.75, 1.45, u), -0.6 if pull else -0.6 + 0.35 * sin(u * PI))
					frame()
			report("climbing")
		"lobby":        # walls close by, thin frames and buttons
			war.enter_lobby()
			for b in war.lobby._buttons: b.action = func() -> void: pass       # not off to the war
			for k in 10:
				start(Lobby.AT + Vector3(noise.randf_range(-2, 2), 0.65, noise.randf_range(-2, 2)), noise.randf() * TAU)
				thrash(220, 3.0, true)
			report("lobby")
