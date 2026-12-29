extends SceneTree
## Plays the game without a headset: godot --headless --path . --script tools/test_game.gd
## Add "-- lobby", "moving", "menu", "guns", "things", "arms", "gore", "battle", "flags" or "stand" to run one part.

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

## Points at the menu row or tab that starts with some words, and pulls the trigger.
func click(words: String) -> void:
	var p := war.player
	var c := p.hands[p.main()].controller
	var found := false
	step(50)        # you may still be dropping in
	for i in 2:
		for r: Dictionary in war.menu._tabs + war.menu._rows:
			if r.text.text.begins_with(words) and (r.has("page_to") or r.page == war.menu.page):
				c.look_at(c.global_position + war.menu.to_global(r.at + Vector3(0.1, 0, 0)) - p.hands[p.main()].ball)
				found = true
		step(1)
	if not found: check(false, "menu has " + words)
	press("right_trigger" if p.main() == 1 else "left_trigger")

func bots(team := -1) -> Array:
	return war.soldiers.filter(func(s: Soldier) -> bool: return s is Bot and (team < 0 or s.team == team))

func nobody() -> void:
	for b: Bot in bots():
		if b.alive(): b.bench()
		b.benched = true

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
	var parts := {lobby = _lobby, moving = _moving, menu = _menu, guns = _guns, things = _things, arms = _arms, gore = _gore, battle = _battle, flags = _flags, stand = _stand}
	Record.path = "user://test_%s.cfg" % "_".join(only)
	if FileAccess.file_exists(Record.path): DirAccess.remove_absolute(Record.path)
	seed(5)
	war = load("res://main.tscn").instantiate()
	root.add_child(war)
	while not war.started: await process_frame
	war.set_process(false)
	var p := war.player
	check(war.in_lobby and not war.playing and bots().all(func(b: Bot) -> bool: return not b.alive()), "the game starts in the lobby, with no fighting")
	check(war.lobby.visible and not war.land.visible, "and the map is out of sight")
	war.restart()
	check(not war.in_lobby and war.land.visible and not war.lobby.visible, "a match takes you to the map")
	for b in ["left_grip", "right_grip", "left_trigger", "right_trigger", "left_ax_button", "left_by_button", "right_ax_button", "right_by_button", "left_menu_button"]:
		p.fake[b] = 0.0
	p.fake["right_stick"] = 0.0
	check(war.soldiers.size() == 10, "5 v 5")
	check(war.soldiers.all(func(a: Soldier) -> bool: return war.soldiers.all(func(b: Soldier) -> bool: return a == b or a.head_at().distance_to(b.head_at()) > 0.9)), "nobody starts on top of anybody")
	for part: String in parts:
		if only.is_empty() or only.has(part): parts[part].call()
	DirAccess.remove_absolute(Record.path)
	print("FAILED: %d" % bad if bad else "ALL PASSED")
	quit(bad)

## Stands in front of a lobby button and pushes it with one hand.
func push(words: String, hand := 1, hold := 20) -> void:
	for b in war.lobby._buttons:
		if b.text != words: continue
		var out: Vector3 = b.node.global_basis.z
		var at: Vector3 = b.node.global_position
		war.player.teleport(Vector3(at.x, Lobby.AT.y + 0.66, at.z) + out * 0.75, b.node.global_rotation.y)
		for i in 2: put(i, at + out * 0.4 + Vector3.UP * 0.35)
		step(3)
		for f in 12:
			put(hand, at + out * (0.4 - f * 0.035))
			step(1)
			if not war.in_lobby: return
		step(hold)
		if not war.in_lobby: return
		for f in 10:
			put(hand, at + out * (0.05 + f * 0.035))
			step(1)
		return
	check(false, "the lobby has a button " + words)

func _lobby() -> void:
	var p := war.player
	war.enter_lobby()
	step(60)
	check(p.head_at().distance_to(Lobby.AT + Lobby.START) < 0.3, "you stand in the middle of the stump")
	check(p.slots.all(func(s: Player.Slot) -> bool: return s.gun == null) and not p._pouch.any(func(m: MeshInstance3D) -> bool: return m.visible), "with no guns or ammo")
	hands(Vector3(-0.25, 0.4, -0.04), Vector3(0.25, 0.4, -0.04))
	p.fake["left_grip"] = 1.0; p.fake["right_grip"] = 1.0; step(3)
	check(not p.hands[0].full() and not p.hands[1].full(), "and grabbing at your belt gives you nothing")
	p.fake["left_grip"] = 0.0; p.fake["right_grip"] = 0.0
	var offered := war.lobby._buttons.filter(func(b: Dictionary) -> bool: return Modes.NAMES.has(b.text)).map(func(b: Dictionary) -> String: return b.text)
	check(offered == ["WAR"], "the only gamemode on the board is war %s" % [offered])

	# Teams.
	push("WHITE")
	check(p.team == 1 and war.in_lobby and p._rig._skins[0].get_shader_parameter("skin") == load("res://assets/Ape_Fur_White.png"), "pushing WHITE puts you on the white team")
	check(bots(0).size() == 5 and bots(1).size() == 4 and bots().all(func(b: Bot) -> bool: return not b.alive()), "teams stay even, and nobody turns up early")
	push("BLACK", 0)
	check(p.team == 0, "either hand can push BLACK")

	# Hats and the mirror.
	war.record.xp = 1600
	war.record.settings.hat = "Tin"
	push("NEXT HAT", 1, 150)
	check(war.record.settings.hat == "Spike", "one push is one hat, however long you hold it")
	p.teleport(Lobby.AT + Vector3(1.4, 0.7, 0), -PI / 2)
	step(10)
	check(p._reflection.visible and p._reflection.global_position.x > Lobby.MIRROR.x, "you can see yourself in the mirror")
	war.lobby._write()
	check(war.lobby._rank.text.contains("CORPORAL"), "your rank is on the wall")

	# Throw yourself at every wall: the only ways out are the door and over the top.
	var leaks := []
	hands(Vector3(-0.2, 1.1, 0.35), Vector3(0.2, 1.1, 0.35))        # behind you, so they don't push any buttons
	for k in 48:
		if absf(k / 3.0 - 2.0) < 0.6: continue
		var way := Lobby.side(k / 3.0).basis * Vector3.FORWARD
		p.teleport(Lobby.AT + Vector3(0, 0.75, 0), Lobby.side(k / 3.0).basis.get_euler().y)
		for f in 45:
			p.velocity = way * 6.0
			step(1)
		var at := p.head_at() - Lobby.AT
		if not war.in_lobby or Vector2(at.x, at.z).length() > 3.3 or at.y < 0.3: leaks.append([k / 3.0, at])
		if not war.in_lobby: war.enter_lobby()
	check(leaks.is_empty(), "no gaps in the walls or floor %s" % [leaks])

	# Outside.
	p.teleport(Lobby.AT + Vector3(-12, 3, 9), 0.0)
	step(200)
	check(war.in_lobby and p.head_at().y > Lobby.AT.y - 1.0, "you can wander about outside")
	p.teleport(Lobby.AT + Vector3(-30, 12, 20), 0.0)
	step(5)
	check(p.head_at().distance_to(Lobby.AT + Lobby.START) < 0.5, "and you're brought back if you go too far")

	# The menu in here.
	press("left_menu_button")
	var says := func() -> Array: return war.menu._rows.filter(func(r: Dictionary) -> bool: return r.box.visible).map(func(r: Dictionary) -> String: return r.text.text)
	check(says.call().has("START") and not says.call().has("BACK TO LOBBY") and not says.call().has("BACK TO BASE"), "the menu has START instead of the match's buttons")
	click("TEAM SIZE")
	check(war.soldiers.size() == 12 and war.in_lobby and bots().all(func(b: Bot) -> bool: return not b.alive()), "team size can be set first")
	click("START")
	check(war.playing and not war.in_lobby and not war.menu.visible and bots().all(func(b: Bot) -> bool: return b.alive()), "and START begins the war")
	press("left_menu_button")
	click("BACK TO LOBBY")
	check(war.in_lobby and not war.playing and not war.menu.visible, "the menu takes you back to the lobby")
	check(war.loose.is_empty() and war.gore._bodies.is_empty(), "and the battlefield is cleared")

	# The two ways to start.
	push("WAR")
	check(war.in_lobby and war.record.settings.mode == Modes.BATTLE, "pushing WAR picks it")
	push("PUSH TO START")
	step(2)
	check(war.playing and not war.in_lobby and war.modes.which == Modes.BATTLE, "pushing START begins the war")
	check(p.slots[0].gun != null and p.slots[1].gun != null and absf(p.head_at().y) < 8.0, "with your guns, in the trench")
	step(72 * 5)
	check(bots().any(func(b: Bot) -> bool: return b.global_position.distance_to(war.land.trenches.spawns[b.team][0]) > 3.0), "and the bots are on their way")
	war.enter_lobby()
	step(5)
	p.teleport(Lobby.AT + Lobby.side(2) * Vector3(0, 0.66, -2.4), -PI / 4)
	hands(Vector3(-0.2, 1.0, -0.1), Vector3(0.2, 1.0, -0.1))
	for f in 60:
		if not war.in_lobby: break
		p.velocity = Lobby.side(2).basis * Vector3(0, 0, -4)
		step(1)
	check(war.playing and not war.in_lobby, "so does going through the door")

	# Settings from the last version, which had more gamemodes.
	war.record.settings.mode = Modes.STAND
	war.record.write()
	var old := Record.new()
	old.read()
	check(old.settings.mode == Modes.BATTLE, "an old save with another gamemode turns into war")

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
	# As someone would: hands up, over the edge, pull down until you can see over it, then pull back to go forward.
	var highest := -INF
	var at := Vector2(0.9, -0.15)       # how high the hands are, and how far in front
	var stage := 0
	for k in 300:
		highest = maxf(highest, p.head_at().y)
		var over := p.head_at().y > edge.y + 0.3
		var goal: Vector2 = [Vector2(1.85, -0.15), Vector2(1.85, -0.85), Vector2(0.6, -0.85), Vector2(at.x, 0.3)][stage]
		at = at.move_toward(goal, 0.05)
		if stage == 2 and over: stage = 3
		elif at.distance_to(goal) < 0.01: stage = (stage + 1) % 4
		hands(Vector3(-0.2, at.x, at.y), Vector3(0.2, at.x, at.y))
		step(1)
		if over and (p.head_at() - edge).dot(out) > 0.4: break
	hands(Vector3(-0.3, 1.2, 0), Vector3(0.3, 1.2, 0))
	step(120)
	check(highest < edge.y + 1.6, "without being thrown in the air (%.1f m over the edge)" % (highest - edge.y))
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
	click("TEAM:")
	check(p.team == 1 and war.menu.visible, "menu changes team")
	check(war.menu.global_position.distance_to(p.head_at()) < 2.0, "and the menu comes with you")
	check(bots(0).size() == 5 and bots(1).size() == 4, "teams stay even")
	check(p._rig._skins[0].get_shader_parameter("skin") == load("res://assets/Ape_Fur_White.png"), "your fur turns white")
	click("TEAM SIZE")
	check(war.soldiers.size() == 12, "menu changes team size")
	for i in 6: click("TEAM SIZE")
	check(war.soldiers.size() == 10, "and back to 5 v 5")
	click("BOTS"); check(war.skill == 2, "menu changes bot difficulty")
	click("FIRST TO"); check(war.points_to_win == 50, "menu changes winning score")
	for i in 4:
		click("TIME")
		check(war.weather.which == (i + 1) % 4, "time of day: " + Weather.NAMES[war.weather.which])
	click("SETTINGS")
	click("TURNING"); check(p.smooth_turn, "menu changes turning"); click("TURNING")
	click("GRIP"); check(p.sticky, "menu changes how grip works"); click("GRIP")
	click("GORE"); check(not war.gore.on, "menu turns gore off"); click("GORE")
	check(war.gore.on, "and on again")
	click("DARK"); check(not p.tunnel, "menu turns the dark edges off"); click("DARK")
	click("VOLUME"); check(war.record.settings.volume == 4, "menu changes the volume")
	click("HAT"); check(war.record.settings.hat == "", "menu changes your hat"); click("HAT")
	var hip := p._spot(Player.POUCH)
	click("GUN HAND")
	check(p.lefty and p._spot(Player.POUCH).distance_to(hip) > 0.4, "left-handed swaps your belt round")
	click("GUN HAND")
	check(not p.lefty, "and the other hand can point to change it back")
	click("SCORES")
	check(war.menu._scores[0].visible and war.menu._scores[0].text.contains("YOU"), "scores page lists you")
	click("PLAY")
	p.teleport(Vector3(-20, 4, 33), 0.0)
	step(100)
	press("left_menu_button"); press("left_menu_button")
	var high := p.head_at()
	click("BACK TO BASE")
	check(p.head_at().distance_to(high) > 3.0 and not war.menu.visible, "menu takes you back to base")
	press("left_menu_button")
	click("RESUME")
	check(not war.menu.visible and not war.paused, "resume closes it")
	var again := Record.new()
	again.read()
	check(again.settings.skill == 2 and again.settings.volume == 4 and again.settings.points == 50, "settings are saved")

var easy := Vector3(0.25, -0.1, -0.35)
func front(at: Vector3) -> Callable: return func() -> Vector3: return war.player.head_at() + war.player.camera.global_basis * at

## An open place with one enemy standing still in front of you, and nobody else.
func _range() -> Bot:
	var p := war.player
	p.spawn()
	nobody()
	hands(Vector3(-0.3, 0.9, -0.3), Vector3(0.3, 0.9, -0.3))
	step(120)
	p.teleport(Vector3(-20, war.ground_at(Vector3(-20, 3, 33)) + 0.9, 33), 0.0)
	step(60)
	return bots(1 - p.team)[0]

func _ready_foe(foe: Bot, away := 6.0) -> void:
	var p := war.player
	foe.benched = false
	foe.health = 100.0
	foe._safe_until = 0.0
	if foe._model == null: foe._build()
	var ahead := p.head_at() + Vector3(0, 0, -away)
	foe.global_position = Vector3(ahead.x, war.ground_at(ahead), ahead.z)
	foe._walk = NavigationServer3D.map_get_closest_point(war.nav_map, foe.global_position)
	foe._think_at = INF     # it doesn't move or duck
	foe._post = foe._walk + Vector3(100, 0, 0); foe._path.clear(); foe.velocity = Vector3.ZERO; foe._floor = {}; foe.charging = false; foe._grenades = 0
	foe.gun.eject(); foe.gun.chambered = false; foe._loaded_at = war.now + 1e6
	p.health = 100.0
	war.set("scores", [0, 0])

func _shoot(g: Gun, foe: Bot) -> void:
	var r := war.player.hands[1]
	for i in 260:
		if foe.alive(): r.controller.look_at(foe.chest() - Vector3.UP * g.stats.muzzle.y)
		put(1, front(easy).call())
		war.player.fake["right_trigger"] = 1.0 if g.stats.auto or i % 20 < 10 else 0.0
		step(1)
		if not foe.alive(): foe.benched = true      # stay dead until wanted
		if not foe.alive() or (g.stats.manual and not g.chambered): break
	war.player.fake["right_trigger"] = 0.0
	step(1)

## The left hand works the slide, bolt or pump there and back.
func _rack(g: Gun) -> void:
	glide(0, func() -> Vector3: return g.to_global(g.stats.slide + Vector3(0, 0, g.stats.pull if g.locked else 0.0)))
	grip(0, true)
	check(war.player.hands[0].on_slide and war.player.hands[0].helping == g, "%s: left hand takes the slide" % g.stats.name)
	glide(0, func() -> Vector3: return g.global_transform * (g.stats.slide + Vector3(0, 0, g.stats.pull * 2.6 + 0.02)))

func _guns() -> void:
	var p := war.player
	var foe := _range()
	var l := p.hands[0]
	var r := p.hands[1]
	check(p.slots[0].gun.kind == Guns.PISTOL and p.slots[1].gun.kind == Guns.AR and p.slots[3].gun.kind == Guns.SHOVEL, "you start with a pistol, a rifle and a shovel")
	for kind: int in [Guns.AR, Guns.PISTOL, Guns.RPG, Guns.SMG, Guns.SHOTGUN, Guns.SNIPER]:
		var title: String = Guns.STATS[kind].name
		var slot: int = {Guns.AR: 1, Guns.PISTOL: 0}.get(kind, -1)
		if slot < 0:
			war.drop_gun(Gun.new(kind), Transform3D(Basis.IDENTITY, p.head_at() + Vector3(0.2, 0.1, -0.5)), Vector3.ZERO)
			step(80)
			var lying: Loose = war.loose[-1]
			check(lying.resting and absf(lying.global_position.y - war.ground_at(lying.global_position)) < 0.1, "%s: falls and lies on the ground" % title)
			glide(1, func() -> Vector3: return lying.global_position + Vector3.UP * 0.06)
		else:
			glide(1, func() -> Vector3: return p._spot(p.slots[slot].at))
		grip(1, true)
		check(r.gun != null and r.gun.kind == kind, "%s: grip takes it" % title)
		if r.gun == null: continue
		glide(1, front(easy))
		var g := r.gun
		_ready_foe(foe, 4.0 if kind == Guns.SHOTGUN else 6.0)
		_shoot(g, foe)
		if g.stats.manual and foe.alive():
			_rack(g); grip(0, false); _shoot(g, foe)
		check(not foe.alive() and war.scores[p.team] == 1, "%s: knocks out a monkey and scores" % title)
		check(war.gore._bodies.size() > 0 and war.gore._flying.size() > 5 and war.gore._bodies[-1].node.global_position.distance_to(foe.global_position) < 1.0, "%s: leaves a body and blood where it fell" % title)
		if kind == Guns.RPG: check(war.gore._gibs.size() >= 8, "RPG: tears them apart (%d pieces)" % war.gore._gibs.size())
		if g.stats.manual:
			check(not g.ready_to_fire(), "%s: must be worked by hand after a shot" % title)
			_rack(g)
			glide(0, func() -> Vector3: return g.global_transform * g.stats.slide)
			check(g.chambered, "%s: there and back loads the next one" % title)
			grip(0, false)
		# Empty it.
		r.controller.rotation = Vector3.ZERO
		if g.stats.manual: g.mag = 0
		for i in 900:
			p.fake["right_trigger"] = 1.0 if g.stats.auto or i % 20 < 10 else 0.0
			step(1)
			if g.rounds() == 0: break
		p.fake["right_trigger"] = 0.0
		step(150)
		check(g.rounds() == 0 and not g.ready_to_fire(), "%s: runs dry and does not reload itself" % title)
		if g.stats.feed == "mag":
			if not g.stats.manual: check(g.locked, "%s: slide locks back" % title)
			var before := war.loose.size()
			press("right_ax_button")
			check(g.mag == Guns.NONE and war.loose.size() == before + 1, "%s: A drops the magazine" % title)
		for again in 3 if g.stats.feed == "shells" else 1:
			glide(0, func() -> Vector3: return p._spot(Player.POUCH))
			grip(0, true)
			check(l.mag != null and l.mag_kind == kind, "%s: fresh one from the left hip" % title)
			glide(0, func() -> Vector3: return g.to_global(g.stats.seat))
			step(1)
			check(g.mag == (again * 2 + 2 if g.stats.feed == "shells" else g.stats.mag) and l.mag == null, "%s: pushes in (%d)" % [title, g.mag])
			grip(0, false)
		if g.has_slide():
			check(not g.ready_to_fire(), "%s: won't fire until you pull the slide" % title)
			_rack(g)
			grip(0, false)
			check(g.chambered and g.mag == g.stats.mag - 1, "%s: pulling it back and letting go loads a round" % title)
			_ready_foe(foe, 4.0 if kind == Guns.SHOTGUN else 6.0)
			_shoot(g, foe)
			check(foe.health < 100.0, "%s: shoots again (%s left, %d rounds)" % [title, foe.health, g.rounds()])
			if foe.alive(): foe.bench()
		else:
			check(g.ready_to_fire(), "RPG: ready to fire")
		if kind == Guns.AR:
			glide(0, func() -> Vector3: return g.to_global(g.stats.fore))
			grip(0, true)
			check(l.helping == g and not l.on_slide, "AR: left hand steadies the front")
			g.climb = Vector2.ZERO
			g.recoil(true)
			var held := g.climb.y
			g.climb = Vector2.ZERO
			g.recoil(false)
			check(held < g.climb.y * 0.75, "AR: and it kicks less")
			grip(0, false)
			glide(1, func() -> Vector3: return p._spot(p.slots[1].at))
			grip(1, false)
			check(p.slots[1].gun == g, "AR: goes back over your shoulder")
			glide(1, func() -> Vector3: return p._spot(p.slots[1].at))
			grip(1, true)
			check(r.gun == g, "AR: and comes out again")
		if kind == Guns.SNIPER:
			glide(1, front(Vector3(0, -0.118, -0.27)))
			check(p._scope.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "SNIPER: the scope works at your eye")
			glide(1, front(easy))
			check(p._scope.render_target_update_mode == SubViewport.UPDATE_DISABLED, "SNIPER: and costs nothing away from it")
		glide(1, front(easy))
		grip(1, false)
		check(r.gun == null and war.loose.any(func(o: Loose) -> bool: return o.gun == g), "%s: letting go drops it" % title)
		step(60)
		for o in war.loose: if o.gun != null and o.on_rack < 0: o.dies = 0.0
		step(2)
	# Guns the dead leave behind, and the spares.
	_ready_foe(foe)
	foe.hurt(500, p, foe.head_at(), Vector3.FORWARD, true)
	step(100)
	var left := war.loose.filter(func(o: Loose) -> bool: return o.gun != null and o.on_rack < 0)
	check(left.size() == 1 and left[0].kind == foe.kind, "a dead monkey drops its gun")
	var spares := war.loose.filter(func(o: Loose) -> bool: return o.on_rack >= 0)
	check(spares.size() == 24, "spare guns, grenades and bananas lie on the tables (%d)" % spares.size())
	war.take(spares[0])
	spares[0].free()
	step(72 * 16)
	check(war.loose.filter(func(o: Loose) -> bool: return o.on_rack >= 0).size() == 24, "a taken spare is replaced")

func _things() -> void:
	var p := war.player
	var foe := _range()
	var r := p.hands[1]
	# Grenades.
	var took := func(at: Vector3) -> void:
		glide(1, func() -> Vector3: return p._spot(at))
		grip(1, true)
	took.call(Player.GRENADES)
	check(r.thing != null and r.thing.what == "grenade" and p.grenades == 2, "a grenade comes off your chest")
	grip(1, false)
	check(p.grenades == 3, "and goes back if the pin is still in")
	took.call(Player.GRENADES)
	press("right_trigger")
	check(r.thing.armed, "the trigger pulls the pin")
	_ready_foe(foe, 7.0)
	glide(1, front(Vector3(0.25, 0.1, 0.1)))
	for f in 9:     # a throw
		put(1, front(Vector3(0.25, 0.1 + sin(f / 8.0 * PI) * 0.12, 0.1 - f * 0.085)).call())
		step(1)
	p.fake["right_grip"] = 0.0
	step(1)
	var flying := war.loose.filter(func(o: Loose) -> bool: return o.armed)
	check(flying.size() == 1 and flying[0].velocity.length() > 5.0, "it flies (%.1f m/s)" % (flying[0].velocity.length() if flying else 0.0))
	step(230)
	check(war.loose.all(func(o: Loose) -> bool: return not o.armed), "and goes off")
	_ready_foe(foe, 4.0)
	war.explode(foe.global_position + Vector3(1, 0.2, 0), 4.6, 130.0, p, "GRENADE")
	check(not foe.alive() and p.health == 100.0, "a grenade beside a monkey kills it, but not you")
	# Bots run from them.
	_ready_foe(foe, 6.0)
	var bomb := Loose.of_thing(war, "grenade")
	bomb.by = p
	war.drop(bomb, Transform3D(Basis.IDENTITY, foe.global_position + Vector3(0.8, 0.3, 0)), Vector3.ZERO)
	bomb.pull_pin(); bomb.throw(Vector3.ZERO)
	var from := foe.global_position
	foe._think_at = 0.0
	step(150)
	check(foe.global_position.distance_to(from) > 2.0, "bots run from a grenade (%.1f m)" % foe.global_position.distance_to(from))
	step(100)
	# Bots throw them too.
	_ready_foe(foe, 12.0)
	foe._throw_at = war.now; foe._throw_to = p.head_at() + Vector3.DOWN * 0.5
	var landed := [INF]
	step(260, func(_i: int) -> void:
		for o in war.loose:
			if o.armed: landed[0] = o.global_position.distance_to(p.head_at()))
	check(landed[0] < 5.0, "a bot's grenade lands near you (%.1f m)" % landed[0])
	p.health = 100.0
	# Bananas.
	p.health = 30.0; p._hurt_at = war.now
	var snack := Loose.of_thing(war, "banana")
	war.drop(snack, Transform3D(Basis.IDENTITY, p.head_at() + Vector3(0.2, 0, -0.4)), Vector3.ZERO)
	step(80)
	glide(1, func() -> Vector3: return snack.global_position)
	grip(1, true)
	check(r.thing == snack, "bananas can be picked up")
	glide(1, front(Vector3(0, -0.1, -0.1)))
	step(2)
	check(r.thing == null and p.health >= 90.0, "and eaten to heal")
	grip(1, false)
	# Hand to hand.
	for with_shovel in [false, true]:
		glide(1, front(easy))
		if with_shovel:
			took.call(p.slots[3].at)
			check(r.gun != null and r.gun.kind == Guns.SHOVEL, "the shovel comes off your back")
			r.controller.rotation = Vector3.ZERO
		_ready_foe(foe, 1.15)
		glide(1, front(Vector3(0.1, -0.1, -0.1)))
		for f in 14:
			put(1, front(Vector3(0.1 - f * 0.008, -0.15, -0.1 - f * 0.07)).call())
			step(1)
		check(foe.health < (30.0 if with_shovel else 90.0), "%s hurts (%d left)" % ["a shovel" if with_shovel else "a punch", foe.health])
	grip(1, false)
	if foe.alive(): foe.bench()
	# The machine gun.
	var m := war.mounts[p.team]
	p.teleport(m.behind() + Vector3.UP * 0.6, 0.0)
	r.controller.rotation = Vector3.ZERO
	glide(1, func() -> Vector3: return m.handles())
	grip(1, true)
	check(r.mount == m and m.held_by == p, "you can take hold of the machine gun")
	var eyes := p.head_at()
	step(60)
	check(p.head_at().distance_to(eyes) < 0.1, "and it holds you up")
	foe.benched = false; _ready_foe(foe, 14.0)
	p.fake["right_trigger"] = 1.0
	var hot := 0.0
	for i in 72 * 9:
		var c := r.controller.global_position
		if foe.alive(): r.controller.look_at(c + foe.chest() - m.gun.to_global(Vector3(0, 0.02, 0)))
		step(1)
		hot = maxf(hot, m.gun.heat)
		if i == 200: check(not foe.alive(), "it cuts down a monkey across the field")
	p.fake["right_trigger"] = 0.0
	check(hot >= 1.0, "it overheats if you never let up")
	grip(1, false)
	check(m.held_by == null, "and lets go")
	# Streaks and the big guns.
	p.go_to_base()
	step(60)
	p.canisters = 0; p.streak = 4
	var before := war.record.xp
	_ready_foe(foe, 5.0)
	foe.hurt(500, p, foe.head_at(), Vector3.FORWARD, true, false, "TEST")
	check(p.canisters == 1 and war.record.xp > before + 200, "five in a row earns the artillery")
	took.call(Player.SIGNAL)
	check(r.thing != null and r.thing.what == "canister", "the canister comes off your chest")
	press("right_trigger")
	grip(1, false)
	var craters := [0]
	step(72 * 10, func(_i: int) -> void:
		if war.effects._now < 0: craters[0] += 1)
	check(war._later.is_empty() and war.loose.all(func(o: Loose) -> bool: return o.what != "canister"), "and calls down shells")
	# Ranks.
	war.record.xp = 1400
	war.reward(200, "TEST")
	check(war.record.rank() == 1 and war.record.hats().has("Spike"), "points raise your rank and unlock hats")
	war.record.write()
	var again := Record.new(); again.read()
	check(again.xp == 1600 and again.totals.kills > 0, "and are saved")

## The biggest change in a frame of a hand's place, a hand's turn and an elbow, all seen from the body.
class Smooth:
	var place := 0.0
	var turn := 0.0
	var elbow := 0.0
	var gap := 0.0          # between where the hand should be and where it's drawn
	var _last := {}
	func see(r: Rig) -> void:
		for side: String in ["L", "R"]:
			var a: Rig.Arm = r.arms[side]
			var now := [r.joint("Hand." + side), r._skeleton.get_bone_pose_rotation(a.bones[2]), r.joint("Forearm." + side)]
			if _last.has(side):
				place = maxf(place, now[0].distance_to(_last[side][0]))
				turn = maxf(turn, rad_to_deg(now[1].angle_to(_last[side][1])))
				elbow = maxf(elbow, now[2].distance_to(_last[side][2]) - now[0].distance_to(_last[side][0]))
			_last[side] = now

func _arms() -> void:
	var p := war.player
	_range()
	var r := p.model()
	var hand := func(i: int) -> Vector3: return r.to_global(r.joint("Hand." + p.hands[i].side))
	# Lying on the ground, pushing gently with both hands.
	for i in 2: p.hands[i].controller.basis = Basis(Vector3.RIGHT, -0.6)
	step(140, func(k: int) -> void: hands(Vector3(-0.28, 0.7 - minf(k, 90) * 0.0035, -0.3), Vector3(0.28, 0.7 - minf(k, 90) * 0.0035, -0.3)))
	var back: Vector3 = (r._skeleton.global_basis * Basis(r._skeleton.get_bone_pose_rotation(r.arms.L.bones[2])) * r.arms.L.palm.inverse()).y
	var down := func(i: int) -> float: return p.hands[i].ball.y - war.ground_at(p.hands[i].ball + Vector3.UP * 0.3) - Paw.RADIUS
	check(p.hands[0].touched_at > war.now - 0.1 and down.call(0) < 0.02 and down.call(1) < 0.03, "both hands rest on the ground")
	check(back.dot(p.hands[0].normal) > 0.95, "palm down (%.2f)" % back.dot(p.hands[0].normal))
	check(hand.call(0).distance_to(p.hands[0].ball) < 0.1 and hand.call(1).distance_to(p.hands[1].ball) < 0.1, "the hands you see are where your hands are")
	# Running on them.
	var s := Smooth.new()
	var pop := 0.0
	var was := p.head_at()
	var from := was
	for k in 72 * 4:
		var a := [k / 72.0 * TAU * 1.1, k / 72.0 * TAU * 1.1 + PI]
		hands(Vector3(-0.28, 0.42 + 0.22 * sin(a[0]), -0.1 - 0.42 * cos(a[0])), Vector3(0.28, 0.42 + 0.22 * sin(a[1]), -0.1 - 0.42 * cos(a[1])))
		step(1)
		if k > 20: s.see(r); pop = maxf(pop, p.head_at().distance_to(was))
		was = p.head_at()
	check(was.distance_to(from) > 2.0, "arms carry you along (%.1f m)" % was.distance_to(from))
	check(pop < Player.MOST_PUSH * DT + 0.03, "without throwing you about (%.2f m a frame at most)" % pop)
	check(s.turn < 40.0 and s.elbow < 0.1, "hands and elbows don't flick while you run (%d degrees, %.2f m)" % [s.turn, s.elbow])
	# Everywhere an arm can go, and further.
	_range()
	s = Smooth.new()
	for k in 72 * 6:
		var t := k / 72.0
		for i in 2:
			var x := -1.0 if i == 0 else 1.0
			p.hands[i].controller.basis = Basis.from_euler(Vector3(sin(t * 2.3) * 1.2, sin(t * 1.9 + i) * 0.9, sin(t * 1.1) * 1.3))
			p.hands[i].controller.position = p.camera.position + Vector3(x * (0.35 + 0.4 * sin(t * 2.1 + i)), 0.2 + 0.7 * sin(t * 1.7), -0.45 + 0.6 * sin(t * 1.3 + i * 2.0))
		step(1)
		s.see(r)
		for i in 2: if not p.hands[i].touching and k > 20: s.gap = maxf(s.gap, hand.call(i).distance_to(p.hands[i].ball))
	check(s.turn < 40.0 and s.elbow < 0.1, "nor when you wave them everywhere (%d degrees, %.2f m)" % [s.turn, s.elbow])
	check(s.gap < 0.1, "and they never come off your real hands (%.2f m)" % s.gap)
	# A snap turn takes the whole body along.
	hands(Vector3(-0.3, 0.9, -0.3), Vector3(0.3, 0.9, -0.3))
	step(90)
	var wrist := r.joint("Hand.R")
	p.fake["right_stick"] = 1.0; step(1); p.fake["right_stick"] = 0.0
	check(r.joint("Hand.R").distance_to(wrist) < 0.02, "a snap turn leaves your arms where they were on your body")
	step(30)
	# Holding a rifle in both hands.
	var g := Gun.new(Guns.AR)
	p._hold(p.hands[1], g)
	p.fake["right_grip"] = 1.0
	glide(1, front(Vector3(0.12, -0.18, -0.35)))
	glide(0, func() -> Vector3: return g.to_global(g.stats.fore))
	grip(0, true)
	step(40)
	check(p.hands[0].helping == g and hand.call(1).distance_to(g.global_position) < 0.1 and hand.call(0).distance_to(g.to_global(g.stats.fore)) < 0.12, "your drawn hands are on the rifle, not beside it")
	check(r.arms.R.curl[1] > 0.7 and r.arms.L.curl[0] > 0.4, "with the fingers closed")
	p.fake["left_grip"] = 0.0; p.fake["right_grip"] = 0.0
	step(2)
	# The bots.
	war.restart()
	p._safe_until = INF
	var seen := {}
	var jumps := 0
	var looks := 0
	var worst := 0.0
	var slid := []
	for k in 72 * 14:
		if k % 240 == 0: p.teleport(bots()[0].head_at() + Vector3(0, 5, 0), 0.0)
		step(1)
		for b: Bot in bots():
			if not b.alive() or b.global_position.distance_to(p.head_at()) > 13.0 or b.model() == null:
				seen.erase(b)
				continue
			var at := b.model().to_global(b.model().joint("Hand.L"))
			if seen.has(b) and b.global_position.distance_to(seen[b][1]) < 0.3:
				looks += 1
				var far: float = at.distance_to(seen[b][0])
				worst = maxf(worst, far)
				jumps += int(far > 0.2)
				if b.velocity.length() > 3.0 and b._down and seen[b][2] and b._running: slid.append(far * 72.0 / b.velocity.length())
			seen[b] = [at, b.global_position, b._down]
	check(looks > 500 and jumps <= looks / 300, "a bot's hands don't jump about (%d times in %d, %.2f m at most)" % [jumps, looks, worst])
	slid.sort()
	check(slid.size() > 30 and slid[slid.size() / 2] < 0.4, "when they run, the hand on the ground stays put (%.2f of their speed)" % (slid[slid.size() / 2] if slid else 9.0))

func _gore() -> void:
	var p := war.player
	var foe := _range()
	var gore := war.gore
	var shot := func(damage: float, up: float, head := false, blast := false, how := "RIFLE") -> void:
		_ready_foe(foe, 3.0)
		foe.hurt(damage, p, foe.head_at() if head else foe.global_position + Vector3.UP * up, Vector3(0.1, 0, -1).normalized(), head, blast, how)
	var stains := func(cells: Array) -> int:
		return gore._puddles.filter(func(s: Array) -> bool: return s[2] in cells).size()
	gore.clear()
	shot.call(20.0, 0.45)
	check(foe.alive() and foe.model()._hits[0].size() == 1, "a bullet leaves a hole in the fur")
	step(72)
	check(foe.model()._hits[0][0][2] > 0.05, "that bleeds down it")
	check(gore._bodies.is_empty(), "but it's still up")
	shot.call(200.0, 0.0, true)
	foe.benched = true
	check(gore._bodies.size() == 1 and gore._bodies[0].rig._torn.has("Head") and not gore._bodies[0].rig.head_mesh.visible, "a big headshot takes the head off")
	var doll: Ragdoll = gore._bodies[0].doll
	var high := doll.at[Ragdoll.CHEST].y
	step(72 * 8)
	var under := 9.0
	var over := 0.0
	for i in [Ragdoll.CHEST, Ragdoll.HIP, Ragdoll.EL, Ragdoll.ER]:
		var h: float = doll.at[i].y - war.ground_at(doll.at[i] + Vector3.UP * 0.5)
		under = minf(under, h)
		over = maxf(over, h)
	check(doll.asleep and doll.at[Ragdoll.CHEST].y < high - 0.15, "the body goes limp and comes to rest")
	check(under > -0.02 and over < 0.4, "on the ground, not in it or over it (%.2f to %.2f m)" % [under, over])
	var bones := 0.0
	for l: Array in doll._links: bones = maxf(bones, absf(doll.at[l[0]].distance_to(doll.at[l[1]]) - l[2]))
	check(bones < 0.03, "and in one piece (%.3f m stretch)" % bones)
	check(stains.call(Gore.POOLS) >= 1 and stains.call(Gore.SPLATS + Gore.THROWN) >= 4, "in a pool, with blood thrown behind it (%d stains)" % stains.call(Gore.SPLATS + Gore.THROWN))
	# Shooting someone who's already dead.
	var holes: int = gore._bodies[0].rig._hits[0].size()
	var chest := doll.at[Ragdoll.CHEST]
	gore.shot(chest + Vector3(0, 1.5, 0.5), (Vector3(0, -1.5, -0.5)).normalized(), 5.0, 30.0)
	check(gore._bodies[0].rig._hits[0].size() == holes + 1 and not doll.asleep, "shooting a body marks it and moves it")
	# Taking arms off.
	var off := 0
	for i in 12:
		gore.clear()
		shot.call(130.0, 0.4, false, false, "SHOTGUN")
		if gore._bodies and not gore._bodies[0].rig._torn.is_empty():
			off += 1
			check(gore._gibs.any(func(x: Dictionary) -> bool: return x.big), "and the arm lands somewhere") if off == 1 else null
			step(30)
	check(off >= 4, "a shotgun up close often takes an arm off (%d of 12)" % off)
	# A direct hit from a rocket.
	gore.clear()
	shot.call(130.0, 0.4, false, true, "RPG")
	check(gore._bodies.is_empty() and gore._gibs.filter(func(x: Dictionary) -> bool: return x.big).size() >= 2 and gore._moving.size() > 20, "a rocket leaves only pieces (%d)" % (gore._gibs.size() + gore._moving.size()))
	step(72 * 5)
	check(gore._moving.size() < 4 and gore._gibs.all(func(x: Dictionary) -> bool: return x.rest or x.node.global_position.y < -5.0), "which all come to rest")
	# Hands in blood.
	gore.clear()
	hands(Vector3(-0.28, 0.8, -0.3), Vector3(0.28, 0.8, -0.3))
	step(90)
	var ahead := p.head_at() + Vector3(-0.28, 0, -0.3)
	var hit := war.ray(ahead, ahead + Vector3.DOWN * 2.0)
	gore.stain(hit.position, hit.normal, 1.2, Gore.POOLS[0], 0.1)
	for i in 4:
		var to: Vector3 = hit.position + Vector3(-i * 0.25, 0, 0)
		to.y = war.ground_at(to + Vector3.UP)
		glide(0, func() -> Vector3: return to + Vector3.UP * 0.3, 14)
		glide(0, func() -> Vector3: return to + Vector3.DOWN * 0.03, 14)
		step(6)
	check(p.hands[0].blood > 0.1 and p.hands[1].blood == 0.0, "putting a hand in blood gets it bloody")
	check(stains.call([Gore.PRINT]) >= 1, "and it leaves prints where you put it next (%d)" % stains.call([Gore.PRINT]))
	gore.clear()
	check(stains.call(range(16)) == 0 and p.hands[0].blood == 0.0 and gore._gibs.is_empty(), "a new match starts clean")
	# With gore off.
	gore.on = false
	shot.call(130.0, 0.4, false, true, "RPG")
	shot.call(200.0, 0.0, true)
	step(72 * 4)
	check(gore._bodies.size() == 2 and gore._bodies.all(func(b: Gore.Body) -> bool: return b.rig._torn.is_empty() and not b.rig.hurt()), "with GORE off, bodies stay whole and clean")
	check(stains.call(range(16)) == 0 and gore._moving.is_empty(), "and there's no blood at all")
	gore.on = true

## Runs a whole match and watches it.
func _watch(longest: int) -> Dictionary:
	var out := {frames = 0, steps = 0, lowest = 99.0, moved = {}, home = {}, thrown = 0, nest = 0, how = {}}
	var times := PackedFloat32Array()
	for s in war.soldiers: out.home[s] = s.global_position
	var seen := {}
	while war.playing and out.frames < 72 * longest:
		var f0 := Time.get_ticks_usec()
		step(1)
		times.append((Time.get_ticks_usec() - f0) / 1000.0)
		out.frames += 1
		if bots().any(func(s: Bot) -> bool: return s.alive() and not s.charging and s.at_post() and s._sees): out.steps += 1
		if war.mounts.any(func(m: Mount) -> bool: return m.gun.kick > 0.9): out.nest += 1
		for l in war.loose:
			if l.armed and not seen.has(l): seen[l] = true
		for s: Bot in bots():
			if s.alive():
				out.moved[s] = maxf(out.moved.get(s, 0.0), absf(s.global_position.z - out.home[s].z))
				out.lowest = minf(out.lowest, s.global_position.y - war.ground_at(s.global_position))
	out.thrown = seen.size()
	times.sort()
	print("      %.2f ms a frame, 99%% under %.1f, worst %.1f" % [times[times.size() / 2], times[times.size() * 99 / 100], times[-1]])
	return out

func _battle() -> void:
	war.skill = 1
	war.points_to_win = 30
	war.restart()
	var o := _watch(400)
	check(not war.playing, "a match finishes: %s after %d s, %s" % [war.score_line(), o.frames / 72, war.banner])
	check(o.moved.values().min() > 7.0, "every bot leaves its base")
	check(o.steps > o.frames / 10, "bots shoot from the fire steps (%d%% of the time)" % (100 * o.steps / o.frames))
	check(o.lowest > -1.0, "no bot sinks into the ground")
	check(o.thrown > 3, "grenades are thrown (%d)" % o.thrown)
	check(o.nest > 50, "the machine guns fire (%d frames)" % o.nest)
	print("      ", war.table().replace("\n", ",  "))
	step(72 * 11)
	check(war.in_lobby and war.player.alive(), "then you're back in the lobby")

func _flags() -> void:
	war.points_to_win = 10
	war.set_mode(Modes.FLAGS)
	var changed := {}
	var before := war.modes.flags.map(func(f: Dictionary) -> int: return f.owner)
	var near := 0
	while war.playing and war.now < 400.0:
		step(1)
		for i in 3:
			if war.modes.flags[i].owner != before[i]:
				changed[i] = changed.get(i, 0) + 1
				before[i] = war.modes.flags[i].owner
	check(changed.has(1), "bots fight over the flags %s" % changed)
	check(not war.playing and war.scores.max() >= 40, "holding flags wins: %s after %d s" % [war.score_line(), war.now])
	# You can take one.
	war.restart()
	nobody()
	war.player._safe_until = 1e9
	war.player.teleport(war.modes.flags[1].goal + Vector3.UP * 0.7, 0.0)
	var had := war.record.xp
	step(72 * 7)
	check(war.modes.flags[1].owner == war.player.team and war.record.xp >= had + 150, "standing by a flag takes it")

func _stand() -> void:
	var p := war.player
	war.set_mode(Modes.STAND)
	check(bots(p.team).size() == 3 and bots(1 - p.team).all(func(b: Bot) -> bool: return not b.alive()), "a squad of 4, and nobody attacking yet")
	step(72 * 8)
	check(war.modes.wave == 1 and bots(1 - p.team).any(func(b: Bot) -> bool: return b.alive()), "the first wave comes")
	var most := 0
	var waves := 0
	for i in 72 * 240:
		p.health = 100.0
		step(1)
		if i % 72 == 0:     # you're a good shot
			var foes := bots(1 - p.team).filter(func(b: Bot) -> bool: return b.alive())
			most = maxi(most, foes.size())
			if foes: foes.pick_random().hurt(500, p, foes[0].head_at(), Vector3.FORWARD, false, false, "TEST")
		waves = war.modes.wave
		if waves >= 5: break
	check(waves >= 5, "waves keep coming (%d)" % waves)
	check(most >= 3 and most <= War.MOST, "at most %d at once" % most)
	for i in 3:
		p._safe_until = 0.0
		p.health = 1.0
		p.hurt(50.0, bots(1 - p.team)[0])
		step(72 * 5)
	check(not war.playing and war.banner.contains("OVERRUN"), "three lives, then it's over: " + war.banner)
	check(war.record.totals.best_wave >= 5, "and the best wave is remembered")
	step(72 * 11)
	check(war.in_lobby, "then you're back in the lobby")
