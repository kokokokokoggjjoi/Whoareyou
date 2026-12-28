extends SceneTree
## Plays the game without a headset: godot --headless --path . --script tools/test_game.gd

const DT := 1.0 / 72.0
var war: War
var bad := 0

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok: bad += 1

func step(frames: int, each := Callable()) -> void:
	for i in frames:
		if each.is_valid(): each.call(i)
		war._process(DT)

func hands(left: Vector3, right: Vector3) -> void:
	war.player.hands[0].controller.position = left
	war.player.hands[1].controller.position = right

func press(button: String) -> void:
	war.player.fake[button] = 1.0
	step(1)
	war.player.fake[button] = 0.0
	step(1)

func click_row(i: int) -> void:
	var p := war.player
	var c := p.hands[1].controller
	c.look_at(war.menu.to_global(Vector3(0.1, war.menu._row_y(i), 0)))
	step(1)
	c.look_at(war.menu.to_global(Vector3(0.1, war.menu._row_y(i), 0)))
	press("right_trigger")

func _initialize() -> void:
	seed(5)
	war = load("res://main.tscn").instantiate()
	root.add_child(war)
	while not war.started: await process_frame
	war.set_process(false)
	war.restart()
	var p := war.player
	for b in ["left_trigger", "right_trigger", "left_ax_button", "left_by_button", "right_ax_button", "right_by_button", "left_menu_button"]:
		p.fake[b] = 0.0
	p.fake["right_stick"] = 0.0
	check(war.soldiers.size() == 10, "5 v 5")
	war.paused = true    # no bots while testing movement
	hands(Vector3(-0.3, 1.0, -0.2), Vector3(0.3, 1.0, -0.2))
	step(200)
	var up := p.head_at().y - war.ground_at(p.head_at())
	check(up > 0.45 and up < 0.8, "body rests on the ground, eyes %.2f m up" % up)
	var from := p.head_at()
	step(100)
	check(p.head_at().distance_to(from) < 0.05, "standing still stays put (%.3f m)" % p.head_at().distance_to(from))

	# Run: reach forward and down, then pull back, with both hands.
	from = p.head_at()
	step(360, func(i: int) -> void:
		var t := fmod(i / 36.0, 1.0)
		var z := lerpf(-0.5, 0.3, t * 2.0) if t < 0.5 else lerpf(0.3, -0.5, t * 2.0 - 1.0)
		var y := 0.4 - 0.06 * sin(t * TAU) if t < 0.5 else 0.45 + 0.3 * sin((t - 0.5) * TAU)
		hands(Vector3(-0.3, y, z), Vector3(0.3, y, z)))
	var went := p.head_at() - from
	check(-went.z > 6.0 and absf(went.x) < 4.0, "arm swings run forward (%.1f m in 5 s)" % -went.z)
	hands(Vector3(-0.3, 1.0, 0), Vector3(0.3, 1.0, 0))
	step(200)
	# Jump: push both hands down fast.
	var ground := p.head_at().y
	var top := [ground]
	step(80, func(i: int) -> void:
		var y := maxf(-0.1, 0.9 - i * 0.11)
		if i > 14: y = 0.9
		hands(Vector3(-0.3, y, 0), Vector3(0.3, y, 0))
		top[0] = maxf(top[0], p.head_at().y))
	check(top[0] - ground > 0.6, "pushing down jumps (%.2f m)" % (top[0] - ground))
	step(200)
	# Climb: hang from a crate by a hand that sticks to its top.
	var crate: Array = load("res://assets/Land.res").get_meta("crates")[0]
	p.teleport(crate[0] + Vector3(0, crate[1] / 2 + 0.1, crate[1] / 2 + 0.35), 0.0)
	hands(Vector3(-0.2, 1.05, -0.6), Vector3(0.2, 1.05, -0.6))
	p.hands[0].ball = p._target(p.hands[0]); p.hands[1].ball = p._target(p.hands[1])
	step(20, func(i: int) -> void: hands(Vector3(-0.2, 1.05 - i * 0.02, -0.6), Vector3(0.2, 1.05 - i * 0.02, -0.6)))
	var low := p.head_at().y
	step(40, func(i: int) -> void: hands(Vector3(-0.2, 0.65 - i * 0.01, -0.6), Vector3(0.2, 0.65 - i * 0.01, -0.6)))
	check(p.head_at().y > low + 0.25, "pulls itself up on a crate (%.2f m)" % (p.head_at().y - low))
	# Endless map.
	p.teleport(Vector3(49.9, war.ground_at(Vector3(49.9, 2, 0)) + 1.5, 0), 0.0)
	p.velocity = Vector3(6, 0, 0)
	hands(Vector3(-0.3, 1.2, 0), Vector3(0.3, 1.2, 0))
	step(20)
	check(p.head_at().x < -40, "crossing the edge comes round the other side")
	p.fake["right_stick"] = 1.0
	var yaw := p.camera.global_rotation.y
	step(1)
	p.fake["right_stick"] = 0.0
	check(absf(angle_difference(yaw, p.camera.global_rotation.y) + PI / 4) < 0.01, "stick turns 45 degrees right")
	war.paused = false

	# The menu.
	p.spawn()
	hands(Vector3(-0.3, 1.0, -0.2), Vector3(0.3, 1.0, -0.2))
	step(100)
	press("left_menu_button")
	check(war.menu.visible and war.paused, "three-lines button opens the menu and pauses")
	var ammo: int = p._held[p._gun].ammo
	click_row(1)
	check(p.team == 1 and war.menu.visible, "menu changes team")
	var counts := [0, 0]
	for s in war.soldiers: counts[s.team] += 1
	check(counts == [5, 5], "teams stay even %s" % [counts])
	check(p._rig._meshes[0].get_surface_override_material(0) == Rig.material("Ape_Fur_White"), "your fur turns white")
	press("left_menu_button"); press("left_menu_button")    # it moved with you to the other base
	click_row(2)
	check(p.animal == 1, "menu changes monkey"); click_row(2); click_row(2)
	check(p.animal == 0, "and back to the ape")
	click_row(3)
	check(war.soldiers.size() == 2, "menu changes team size"); click_row(3); click_row(3); click_row(3); click_row(3)
	check(war.soldiers.size() == 10, "and back to 5 v 5")
	click_row(4); check(war.skill == 2, "menu changes bot difficulty")
	click_row(5); check(war.points_to_win == 50, "menu changes winning score")
	click_row(6); check(p.smooth_turn, "menu changes turning"); click_row(6)
	check(p._held[p._gun].ammo == ammo, "clicking the menu doesn't shoot")
	click_row(0)
	check(not war.menu.visible and not war.paused, "resume closes it")

	# Guns.
	for s in war.soldiers:
		if s is Bot: s.health = 0.0; s.died_at = war.now + 1e6
	var foe: Bot = war.soldiers.filter(func(s: Soldier) -> bool: return s is Bot and s.team != p.team)[0]
	var aim_at := func() -> void: p.hands[1].controller.look_at(foe.chest())
	for kind in 3:
		p._gun = kind
		p._held[kind].refill()
		foe.health = 100.0
		foe._safe_until = 0.0
		var ahead := p.head_at() + Vector3(0, 0, 5)
		foe.global_position = Vector3(ahead.x, war.ground_at(ahead), ahead.z)
		foe._walk = NavigationServer3D.map_get_closest_point(war.nav_map, foe.global_position)
		p.health = 100.0
		war.set("scores", [0, 0])
		foe.held.ammo = 0; foe.held.reloading = false
		for i in 150:
			aim_at.call()
			p.fake["right_trigger"] = 1.0 if kind == Guns.AR or i % 20 < 10 else 0.0
			step(1)
			if not foe.alive(): break
		p.fake["right_trigger"] = 0.0
		step(1)
		check(not foe.alive() and war.scores[p.team] == 1, "%s knocks out a monkey and scores" % Guns.STATS[kind].name)
	var had := p._gun
	press("right_by_button")
	check(p._gun == (had + 1) % 3, "B changes gun")
	p._gun = Guns.PISTOL
	p._held[0].ammo = 3; p._held[0].reloading = false
	press("left_trigger"); step(100)
	check(p._held[0].ammo == 12, "left trigger reloads")

	# A whole battle.
	war.points_to_win = 30
	war.restart()
	var moved := {}
	var lowest := [99.0]
	var t0 := Time.get_ticks_msec()
	var frames := 0
	while war.playing and frames < 72 * 400:
		step(1)
		frames += 1
		for s in war.soldiers:
			if s is Bot:
				moved[s] = maxf(moved.get(s, 0.0), s.global_position.distance_to(Vector3(s.global_position.x, 0, 26 if s.team == 0 else -26)))
				lowest[0] = minf(lowest[0], s.global_position.y - war.ground_at(s.global_position))
	check(not war.playing, "a match finishes: %s after %d s, %s" % [war.score_line(), frames / 72, war.banner])
	check(moved.values().min() > 5.0, "every bot leaves its base")
	check(lowest[0] > -0.3, "no bot sinks into the ground")
	print("      %.2f ms a frame" % (float(Time.get_ticks_msec() - t0) / frames))
	step(72 * 9)
	check(war.playing and war.scores[0] + war.scores[1] < 15, "a new match starts by itself")
	print("FAILED: %d" % bad if bad else "ALL PASSED")
	quit(bad)
