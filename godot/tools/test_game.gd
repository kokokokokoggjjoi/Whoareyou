extends SceneTree
## Plays the game without a headset: godot --headless --path . --script tools/test_game.gd
## Add "-- hands" or "-- battle" to run half of it.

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

## Puts a hand at a place in the world.
func put(i: int, at: Vector3) -> void:
	war.player.hands[i].controller.global_position = at - war.player.hands[i].controller.global_basis * Player.HAND_OFFSET

func grip(i: int, on: bool) -> void:
	war.player.fake["left_grip" if i == 0 else "right_grip"] = 1.0 if on else 0.0
	step(1)

## Moves a hand somewhere over a few frames. "at" is asked every frame, since things move.
func glide(i: int, at: Callable, frames := 12) -> void:
	for f in frames:
		put(i, war.player.hands[i].ball.lerp(at.call(), float(f + 1) / frames))
		step(1)

func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	seed(5)
	war = load("res://main.tscn").instantiate()
	root.add_child(war)
	while not war.started: await process_frame
	war.set_process(false)
	war.restart()
	var p := war.player
	for b in ["left_grip", "right_grip", "left_trigger", "right_trigger", "left_ax_button", "left_by_button", "right_ax_button", "right_by_button", "left_menu_button"]:
		p.fake[b] = 0.0
	p.fake["right_stick"] = 0.0
	check(war.soldiers.size() == 10, "5 v 5")
	if not only.has("battle"): _moving(); _menu(); _guns()
	if not only.has("hands"): _battle()
	print("FAILED: %d" % bad if bad else "ALL PASSED")
	quit(bad)

func _moving() -> void:
	var p := war.player
	war.paused = true    # no bots while testing movement
	p.teleport(Vector3(-20, war.ground_at(Vector3(-20, 3, 33)) + 1.0, 33), 0.0)      # open ground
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
	# Climb: out of the front trench, up its back wall, by hands that stick to the edge.
	var wall := Vector3(-22.0, 0, 9.0)      # the middle of a straight piece
	var out := Vector3(1.0, 0, 3.0).normalized()
	var deep := war.ground_at(wall + Vector3(0, 0.3, 0))
	var edge := wall + out * 1.35
	edge.y = war.ground_at(edge + Vector3.UP * 2)
	check(edge.y - deep > 1.0 and edge.y - deep < 1.6, "trench is %.2f m deep" % (edge.y - deep))
	p.teleport(wall + out * 0.7 + Vector3.UP * (deep + 0.75), atan2(-out.x, -out.z))
	hands(Vector3(-0.2, 1.8, 0), Vector3(0.2, 1.8, 0))
	step(4)
	for pull in 3:
		step(12, func(i: int) -> void:
			var y := lerpf(0.9, 1.5, i / 11.0)
			hands(Vector3(-0.2, y, -0.2 - i * 0.045), Vector3(0.2, y, -0.2 - i * 0.045)))
		step(30, func(i: int) -> void:
			var y := lerpf(1.5, 0.2, minf(i / 20.0, 1.0))
			var z := -0.7 + maxf(0, i - 20) * 0.08
			hands(Vector3(-0.2, y, z), Vector3(0.2, y, z)))
	hands(Vector3(-0.3, 1.2, 0), Vector3(0.3, 1.2, 0))
	step(120)
	check(p.head_at().y > edge.y + 0.3, "climbs out of a trench by hand")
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

func _menu() -> void:
	var p := war.player
	p.spawn()
	hands(Vector3(-0.3, 1.0, -0.2), Vector3(0.3, 1.0, -0.2))
	step(100)
	press("left_menu_button")
	check(war.menu.visible and war.paused, "three-lines button opens the menu and pauses")
	click_row(1)
	check(p.team == 1 and war.menu.visible, "menu changes team")
	var counts := [0, 0]
	for s in war.soldiers: counts[s.team] += 1
	check(counts == [5, 5], "teams stay even %s" % [counts])
	check(p._rig._meshes[0].get_surface_override_material(0) == Rig.material("Ape_Fur_White"), "your fur turns white")
	press("left_menu_button"); press("left_menu_button")    # it moved with you to the other base
	click_row(2)
	check(war.soldiers.size() == 2, "menu changes team size")
	for i in 4: click_row(2)
	check(war.soldiers.size() == 10, "and back to 5 v 5")
	click_row(3); check(war.skill == 2, "menu changes bot difficulty")
	click_row(4); check(war.points_to_win == 50, "menu changes winning score")
	click_row(5); check(p.smooth_turn, "menu changes turning"); click_row(5)
	click_row(6); check(p.sticky, "menu changes how grip works"); click_row(6)
	click_row(7); check(not war.gore.on, "menu turns gore off"); click_row(7)
	check(war.gore.on, "and on again")
	p.teleport(p.head_at() + Vector3(0, 6, 0), 0.0)
	press("left_menu_button"); press("left_menu_button")
	var high := p.head_at()
	click_row(8)
	check(p.head_at().distance_to(high) > 3.0 and not war.menu.visible, "menu takes you back to base")
	press("left_menu_button")
	click_row(0)
	check(not war.menu.visible and not war.paused, "resume closes it")

func _guns() -> void:
	var p := war.player
	p.spawn()
	for s in war.soldiers:
		if s is Bot: s.health = 0.0; s.died_at = war.now + 1e6
	hands(Vector3(-0.3, 0.9, -0.3), Vector3(0.3, 0.9, -0.3))
	step(120)
	var l := p.hands[0]
	var r := p.hands[1]
	check(p.slots[0].gun.kind == Guns.PISTOL and p.slots[1].gun.kind == Guns.AR, "you start with a pistol on your hip and a rifle on your back")
	var foe: Bot = war.soldiers.filter(func(s: Soldier) -> bool: return s is Bot and s.team != p.team)[0]
	# Somewhere open, with room to aim.
	p.teleport(Vector3(-20, war.ground_at(Vector3(-20, 3, 33)) + 0.9, 33), 0.0)
	step(60)
	var easy := Vector3(0.25, -0.1, -0.35)
	var front := func(at: Vector3) -> Callable: return func() -> Vector3: return p.head_at() + p.camera.global_basis * at
	var ready := func() -> void:
		foe.health = 100.0
		foe._safe_until = 0.0
		if foe._model == null: foe._build()
		var ahead := p.head_at() + Vector3(0, 0, -6)
		foe.global_position = Vector3(ahead.x, war.ground_at(ahead), ahead.z)
		foe._walk = NavigationServer3D.map_get_closest_point(war.nav_map, foe.global_position)
		foe._post = foe._walk; foe._path.clear(); foe.velocity = Vector3.ZERO
		foe.gun.eject(); foe.gun.chambered = false; foe._loaded_at = war.now + 1e6
		p.health = 100.0
		war.set("scores", [0, 0])
	var shoot := func(g: Gun) -> void:
		for i in 200:
			r.controller.look_at(foe.chest() - Vector3.UP * g.stats.muzzle.y)
			put(1, front.call(easy).call())
			p.fake["right_trigger"] = 1.0 if g.stats.auto or i % 20 < 10 else 0.0
			step(1)
			if not foe.alive(): break
		p.fake["right_trigger"] = 0.0
		step(1)

	for which in [1, 0, 2]:
		var kind: int = [Guns.PISTOL, Guns.AR, Guns.RPG][which]
		var title: String = Guns.STATS[kind].name
		if kind == Guns.RPG:
			war.drop_gun(Gun.new(Guns.RPG), Transform3D(Basis.IDENTITY, p.head_at() + Vector3(0.2, 0.1, -0.5)), Vector3.ZERO)
			step(80)
			var lying: Loose = war.loose[-1]
			check(lying.resting and absf(lying.global_position.y - war.ground_at(lying.global_position)) < 0.1, "a dropped gun falls and lies on the ground")
			glide(1, func() -> Vector3: return lying.global_position + Vector3.UP * 0.06)
		else:
			glide(1, func() -> Vector3: return p._spot(p.slots[which].at))
		grip(1, true)
		check(r.gun != null and r.gun.kind == kind, "%s: grip takes it" % title)
		if r.gun == null: continue
		glide(1, front.call(easy))
		var g := r.gun
		ready.call()
		shoot.call(g)
		check(not foe.alive() and war.scores[p.team] == 1, "%s: knocks out a monkey and scores" % title)
		check(war.gore._bodies.size() > 0 and war.gore._flying.size() > 5 and war.gore._bodies[-1].node.global_position.distance_to(foe.global_position) < 1.0, "%s: leaves a body and blood where it fell" % title)
		if kind == Guns.RPG: check(war.gore._gibs.size() >= 8, "RPG: tears them apart (%d pieces)" % war.gore._gibs.size())
		# Empty it.
		r.controller.rotation = Vector3.ZERO
		for i in 800:
			p.fake["right_trigger"] = 1.0 if g.stats.auto or i % 20 < 10 else 0.0
			step(1)
			if g.rounds() == 0: break
		p.fake["right_trigger"] = 0.0
		step(150)
		check(g.rounds() == 0 and not g.ready_to_fire(), "%s: runs dry and does not reload itself" % title)
		if g.has_slide():
			check(g.locked, "%s: slide locks back" % title)
			var before := war.loose.size()
			press("right_ax_button")
			check(g.mag == Guns.NONE and war.loose.size() == before + 1, "%s: A drops the magazine" % title)
		glide(0, func() -> Vector3: return p._spot(Player.POUCH))
		grip(0, true)
		check(l.mag != null and l.mag_kind == kind, "%s: fresh one from the left hip" % title)
		glide(0, func() -> Vector3: return g.to_global(g.stats.seat))
		check(g.mag == g.stats.mag and l.mag == null, "%s: pushes in" % title)
		grip(0, false)
		if g.has_slide():
			check(not g.ready_to_fire(), "%s: won't fire until you pull the slide" % title)
			glide(0, func() -> Vector3: return g.to_global(g.stats.slide + Vector3(0, 0, g.stats.pull)))
			grip(0, true)
			check(l.helping == g and l.on_slide, "%s: left hand takes the slide" % title)
			glide(0, func() -> Vector3: return g.to_global(g.stats.slide + Vector3(0, 0, g.stats.pull * 2.6 + 0.02)))
			grip(0, false)
			check(g.chambered and g.mag == g.stats.mag - 1, "%s: pulling it back and letting go loads a round" % title)
			ready.call()
			shoot.call(g)
			check(not foe.alive(), "%s: shoots again" % title)
		else:
			check(g.ready_to_fire(), "RPG: ready to fire")
		if kind == Guns.AR:
			glide(0, func() -> Vector3: return g.to_global(g.stats.fore))
			grip(0, true)
			check(l.helping == g and not l.on_slide, "AR: left hand steadies the front")
			grip(0, false)
			glide(1, func() -> Vector3: return p._spot(p.slots[1].at))
			grip(1, false)
			check(p.slots[1].gun == g, "AR: goes back over your shoulder")
			glide(1, func() -> Vector3: return p._spot(p.slots[1].at))
			grip(1, true)
			check(r.gun == g, "AR: and comes out again")
			glide(1, front.call(easy))
			grip(1, false)
			check(r.gun == null and war.loose.any(func(o: Loose) -> bool: return o.gun == g), "AR: letting go anywhere else drops it")
		else:
			glide(1, front.call(easy))
			grip(1, false)
		step(60)
	# Guns the dead leave behind, and the spares.
	for o in war.loose: if o.gun != null and o.on_rack < 0: o.dies = 0.0
	step(2)
	ready.call()
	foe.hurt(500, p, foe.head_at(), Vector3.FORWARD, true)
	step(100)
	var left := war.loose.filter(func(o: Loose) -> bool: return o.gun != null and o.on_rack < 0)
	check(left.size() == 1 and left[0].kind == foe.kind, "a dead monkey drops its gun")
	var spares := war.loose.filter(func(o: Loose) -> bool: return o.on_rack >= 0)
	check(spares.size() == 6, "spare guns lie on the tables")
	war.take(spares[0])
	step(72 * 16)
	check(war.loose.filter(func(o: Loose) -> bool: return o.on_rack >= 0).size() == 6, "a taken spare is replaced")
	p.fake["right_grip"] = 0.0

func _battle() -> void:
	var p := war.player
	war.skill = 1
	war.points_to_win = 30
	war.restart()
	var moved := {}
	var home := {}
	var steps := 0
	var worst := 0.0
	for s in war.soldiers: home[s] = s.global_position
	var lowest := [99.0]
	var t0 := Time.get_ticks_msec()
	var frames := 0
	while war.playing and frames < 72 * 400:
		var f0 := Time.get_ticks_usec()
		step(1)
		worst = maxf(worst, (Time.get_ticks_usec() - f0) / 1000.0)
		frames += 1
		if war.soldiers.any(func(s: Soldier) -> bool: return s is Bot and s.alive() and not s.charging and s.at_post() and s._sees): steps += 1
		for s in war.soldiers:
			if s is Bot:
				moved[s] = maxf(moved.get(s, 0.0), absf(s.global_position.z - home[s].z))
				lowest[0] = minf(lowest[0], s.global_position.y - war.ground_at(s.global_position))
	check(not war.playing, "a match finishes: %s after %d s, %s" % [war.score_line(), frames / 72, war.banner])
	check(moved.values().min() > 7.0, "every bot leaves its base")
	check(steps > frames / 10, "bots shoot from the fire steps (%d%% of the time)" % (100 * steps / frames))
	check(lowest[0] > -1.0, "no bot sinks into the ground")
	print("      %.2f ms a frame, worst %.1f" % [float(Time.get_ticks_msec() - t0) / frames, worst])
	step(72 * 9)
	check(war.playing and war.scores[0] + war.scores[1] < 15, "a new match starts by itself")
