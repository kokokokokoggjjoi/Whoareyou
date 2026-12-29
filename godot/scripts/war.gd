class_name War
extends Node3D
## Runs the match: black monkeys against white monkeys.
## With other people in it, the host's copy decides everything that's shared and net.gd passes it on.

const WORLD := 1    # physics layer of everything solid
const DIRT := Color(0.16, 0.1, 0.06)
const RESTART_DELAY := 10.0
const MOST_LOOSE := 14             # guns lying about, not counting the tables
const REFILL := 15.0                # seconds before something taken from a table is replaced
const TEAMS := ["BLACK", "WHITE"]
const HELMETS := ["Tin", "Spike"]
const MOST := 7                     # biggest team
const NAMES := ["BONGO", "COCO", "MOJO", "KIKI", "CHIMPY", "BUBBLES", "PEANUT", "RAFIKI", "ZIGGY", "MANGO", "DODGER", "TAFFY", "RUSTY", "BISCUIT", "NOODLE", "SMUDGE", "WINSTON"]
# What each side's bots carry, in the order they join. MG means the machine-gun nest.
const JOBS := [Guns.AR, Guns.MG, Guns.RPG, Guns.SMG, Guns.SNIPER, Guns.SHOTGUN, Guns.AR]
const CANNON_REACH := 7.0

var now := 0.0                      # stops while the menu is open
var frame := 0
var soldiers: Array[Soldier] = []
var player: Player
var sounds := Sounds.new()
var effects := Effects.new(self)
var paw := Paw.new(self)
var gore: Gore
var land := Land.new()
var modes: Modes
var weather: Weather
var record := Record.new()
var loose: Array[Loose] = []
var mounts: Array[Mount] = []
var net: Net
var menu: Menu
var lobby: Lobby
var in_lobby := false
var nav_map: RID
var scores := [0, 0]
var playing := true
var paused := false
var started := false
var banner := ""
var feed: Array[Array] = []         # [words, color, until] lines about who got whom
# Changed from the menu.
var team_size := 5
var points_to_win := 30
var skill := 1

var _restart_at := 0.0
var _next_spawn := [0, 0]
var _next_charge := [0.0, 0.0]
## Places for spare things: {at, what, kind, empty_since}.
var _racks: Array[Dictionary] = []
var _rockets: Array[Dictionary] = []
var _later: Array[Array] = []       # [time, what to do]
var _board := Label3D.new()
var _next_bot := 64                 # people have the numbers below
var _gone: Array[Soldier] = []      # left, but something may still be flying that they sent

func _ready() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr != null and xr.is_initialized():
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		xr.session_focussed.connect(_headset_on, CONNECT_ONE_SHOT)
	record.read()
	team_size = clampi(record.settings.team_size, 1, MOST)
	points_to_win = clampi(record.settings.points, 1, 100)
	skill = clampi(record.settings.skill, 0, 2)
	add_child(land)
	add_child(sounds)
	add_child(effects)
	gore = Gore.new(self)
	gore.on = record.settings.gore
	add_child(gore)
	modes = Modes.new(self)
	add_child(modes)
	nav_map = get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(nav_map, 0.15)
	NavigationServer3D.map_set_cell_height(nav_map, 0.1)
	NavigationServer3D.map_set_use_async_iterations(nav_map, false)
	var region := NavigationRegion3D.new()
	region.navigation_mesh = load("res://assets/Walkable.res")
	add_child(region)
	# Nobody can be placed until the walkable area and the solid ground are both in effect.
	while NavigationServer3D.map_get_iteration_id(nav_map) == 0:
		await get_tree().physics_frame
	await get_tree().physics_frame

	_board.font_size = 96
	_board.pixel_size = 0.012
	_board.outline_size = 24
	_board.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_board.position = Vector3(0, 9, 0)
	add_child(_board)
	_lay_tables()
	for t in 2:
		mounts.append(Mount.new(self, t, land.trenches.mounts[t]))
		add_child(mounts[t])

	net = Net.new(self)
	add_child(net)
	player = Player.new(self)
	player.id = Net.HOST_ID
	add_child(player)
	soldiers.append(player)
	sounds.ears = player.camera
	lobby = Lobby.new(self)
	add_child(lobby)
	menu = Menu.new(self)
	add_child(menu)
	weather = Weather.new(self)
	add_child(weather)
	weather.choose(clampi(record.settings.sky, 0, Weather.TIMES.size() - 1))
	sounds.set_volume(record.settings.volume / 4.0)
	modes.start(record.settings.mode)
	fill_teams()
	enter_lobby()
	started = true

# Until the headset is tracking we don't know which way you face, so line you up once it is.
func _headset_on() -> void:
	await get_tree().create_timer(0.3).timeout
	while not started:
		await get_tree().process_frame
	if in_lobby: player.rest()
	else: player.spawn()

# The headset can stop the game at any time, so save as soon as it's put to one side.
func _notification(what: int) -> void:
	if started and (what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT):
		record.write()
		if what == NOTIFICATION_WM_CLOSE_REQUEST: net.leave()

func _lay_tables() -> void:
	var side := Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT)      # lying on its side, along the table
	var stood := Basis.IDENTITY
	var tables := [
		[["gun", Guns.RPG, Vector3(-0.35, 0.08, -0.12), side], ["gun", Guns.SNIPER, Vector3(-0.15, 0.03, 0.13), side], ["grenade", 0, Vector3(0.85, 0.05, 0.1), stood], ["banana", 0, Vector3(0.8, 0.025, -0.14), stood]],
		[["gun", Guns.AR, Vector3(0.1, 0.03, -0.12), side], ["gun", Guns.PISTOL, Vector3(-0.72, 0.03, -0.1), side], ["gun", Guns.SHOTGUN, Vector3(0.0, 0.03, 0.14), side], ["grenade", 0, Vector3(0.85, 0.05, 0.1), stood]],
		[["gun", Guns.SMG, Vector3(0.05, 0.07, -0.12), side], ["gun", Guns.SHOVEL, Vector3(0.0, 0.03, 0.17), side], ["grenade", 0, Vector3(0.7, 0.05, -0.1), stood], ["banana", 0, Vector3(-0.8, 0.025, -0.1), stood]],
	]
	for t in 2:
		for i in land.trenches.racks[t].size():
			for spare: Array in tables[i % tables.size()]:
				_racks.append({at = land.trenches.racks[t][i] * Transform3D(spare[3], spare[2]), what = spare[0], kind = spare[1], empty_since = -INF})

func fighting() -> bool:
	return playing and not paused

func after(seconds: float, action: Callable) -> void:
	_later.append([now + seconds, action])

## The name other people see over your head.
func player_name() -> String: return net.called if net.called != "" else net.my_name()

func who(id: int) -> Soldier:
	for s in soldiers:
		if s.id == id: return s
	return null

func enlist(s: Soldier) -> void:
	add_child(s)
	soldiers.append(s)
	_number_shadows()

## Takes someone out of the match. They aren't freed until it's over.
func retire(s: Soldier) -> void:
	soldiers.erase(s)
	for m in mounts:
		if m.held_by == s: man(m, null)
	if s is Bot: s.bench()
	elif s is Friend: s.spawn()
	s.visible = false
	_gone.append(s)
	for b in soldiers:
		if b is Bot and b._target == s:
			b._target = null
			b._sees = false
	_number_shadows()

func _number_shadows() -> void:
	for i in soldiers.size(): soldiers[i].shadow = i
	for i in range(soldiers.size(), Effects.SHADOWS): effects.no_shadow(i)

## Bots take the places people leave. "fresh" swaps the ones there are for new ones.
func fill_teams(fresh := false) -> void:
	if net.guest(): return
	var people := [0, 0]
	for s in net.people(): people[s.team] += 1
	var size := maxi(team_size, maxi(people[0], people[1]))
	for t in 2:
		var many: int = size - people[t]
		if modes.which == Modes.STAND:      # a small squad against a crowd
			many = 3 if t == player.team else MOST
		var jobs := JOBS.slice(0, many)
		for s in soldiers.duplicate():
			if not s is Bot or s.team != t: continue
			if jobs.has(s.job) and not fresh: jobs.erase(s.job)
			else: retire(s)
		for job: int in jobs:
			var bot := Bot.new(self, t, job)
			bot.title = _spare_name()
			while who(_next_bot) != null: _next_bot = _next_bot + 1 if _next_bot < 250 else 64
			bot.id = _next_bot
			_next_bot = _next_bot + 1 if _next_bot < 250 else 64
			enlist(bot)
	net.tell_roster()

func _spare_name() -> String:
	var spare := NAMES.filter(func(n: String) -> bool: return n != player_name() and soldiers.all(func(s: Soldier) -> bool: return s.title != n))
	return spare.pick_random() if not spare.is_empty() else NAMES.pick_random()

## Bots that have only just joined.
func spawn_new() -> void:
	for s in soldiers:
		if s is Bot and s.life == 0:
			if modes.which == Modes.STAND and s.team != player.team: s.bench()
			else: s.spawn()

func set_mode(mode: int) -> void:
	record.settings.mode = mode
	modes.start(mode)
	fill_teams(true)
	restart()

func _process(dt: float) -> void:
	if not started:
		return
	net.tick(minf(dt, 1.0))
	dt = minf(dt, 0.05)
	frame += 1
	if not paused:
		now += dt
		for i in range(_later.size() - 1, -1, -1):
			if now >= _later[i][0]:
				var action: Callable = _later[i][1]
				_later.remove_at(i)
				action.call()
		if not in_lobby: _tidy(dt)
		gore.tick(dt)
		effects.tick(dt)
		for m in mounts: m.tick(dt)
	player.tick(dt)
	for s in soldiers:
		if s is Friend: s.tick(dt)
	if in_lobby and not paused: lobby.tick(dt)
	weather.tick(0.0 if paused else dt)
	sounds.tick(dt, player.health if not paused else 0.0, now)
	if fighting():
		for s in soldiers:
			if s is Bot:
				if net.guest(): s.follow(dt)
				else: s.tick(dt)
		_fly(dt)
		if not net.guest():
			_orders()
			modes.tick(dt)
	elif not playing and not paused and not in_lobby and now > _restart_at and not net.guest():
		enter_lobby()

## Away from the fighting, with no guns. In a room everyone comes along, so a guest can't do it alone.
func enter_lobby(told := false) -> void:
	if net.guest() and not told: return
	in_lobby = true
	playing = false
	_clear()
	for s in soldiers:
		if s is Bot: s.bench()
	_change_place()
	player.rest()
	lobby.open()
	net.to_lobby()

func _change_place() -> void:
	lobby.visible = in_lobby
	for n: Node3D in [land, modes, _board] + mounts: n.visible = not in_lobby
	weather.noise()

func restart() -> void:
	if net.guest(): return
	net.started()
	_start()
	for s in soldiers:
		if s is Bot and modes.which == Modes.STAND and s.team != player.team: s.bench()
		elif s is Bot: s.spawn()
	net.tell_rules()

## A guest has been told that it's starting. The bots come later, as the host sends them.
func begin_match() -> void:
	for s in soldiers:
		if s is Bot: s.bench()
	_start()

func _start() -> void:
	if in_lobby:
		in_lobby = false
		_change_place()
	_clear()
	playing = true
	for r in _racks:
		r.empty_since = -INF
	_next_charge = [now + randf_range(9, 14), now + randf_range(16, 22)]
	modes.start(record.settings.mode)
	for s in soldiers:
		s.kills = 0
		s.deaths = 0
		if s == player or (s is Friend and not net.guest()): s.spawn()
	show_score()
	sounds.tell("bugle_start", 0.45)

func _clear() -> void:
	scores = [0, 0]
	banner = ""
	feed.clear()
	for r in _rockets:
		r.node.queue_free()
	_rockets.clear()
	_later.clear()
	for s in _gone: s.queue_free()
	_gone.clear()
	for m in mounts: m.held_by = null
	for l in loose:
		l.queue_free()
	loose.clear()
	gore.clear()
	effects.clear()

func add_point(team: int) -> void:
	scores[team] += 1
	show_score()
	net.scored()
	if playing and scores[team] >= modes.goal():
		finish(team, "%s MONKEYS WIN!" % TEAMS[team])

func finish(winner: int, words: String) -> void:
	net.ended(winner, words)
	finished(winner, words)

func finished(winner: int, words: String) -> void:
	playing = false
	var won := winner == player.team
	banner = words
	_restart_at = now + RESTART_DELAY
	sounds.tell("bugle_win" if won else "bugle_lose", 0.6)
	record.totals.matches += 1
	if won:
		record.totals.wins += 1
		reward(500, "VICTORY")
	record.write()

func score_line() -> String: return modes.score_line()

func show_score() -> void:
	_board.text = score_line() + ("" if modes.which == Modes.STAND else "\nFIRST TO %d" % modes.goal())

## Everyone in order of kills, for the end of the match and the menu.
func table() -> String:
	var order := soldiers.duplicate()
	order.sort_custom(func(a: Soldier, b: Soldier) -> bool: return a.kills > b.kills if a.kills != b.kills else a.deaths < b.deaths)
	var lines := PackedStringArray()
	for s: Soldier in order.slice(0, 8):
		lines.append("%s%s  %s   %d / %d" % ["> " if s == player else "", TEAMS[s.team], s.title, s.kills, s.deaths])
	return "\n".join(lines)

## A bot moves over, so the teams stay even.
func change_team() -> void:
	if net.guest():
		net.say(Net.TEAM, [1 - player.team])
		return
	player.team = 1 - player.team
	fill_teams(modes.which == Modes.STAND)
	player.join(player.team)
	if not in_lobby: spawn_new()

func spawn_point(team: int) -> Vector3:
	var spots: Array = land.trenches.spawns[team]
	var at := Vector3.ZERO
	for i in spots.size():       # there are 15, and steps of 7 reach them all
		at = spots[(_next_spawn[team] * 7) % spots.size()]
		_next_spawn[team] += 1
		# Not on top of someone.
		if soldiers.all(func(s: Soldier) -> bool: return not s.alive() or Vector2(s.head_at().x - at.x, s.head_at().z - at.z).length() > 1.3): break
	return Vector3(at.x, ground_at(at), at.z)

## Somewhere on the fire step that no teammate has taken.
func free_post(bot: Bot) -> Vector3:
	var free: Array = land.trenches.posts[bot.team].filter(func(p: Vector3) -> bool:
		return soldiers.all(func(s: Soldier) -> bool: return s == bot or not s is Bot or s.team != bot.team or s._post.distance_to(p) > 1.0))
	return free.pick_random()

## Every so often a whistle blows and one team goes over the top.
func _orders() -> void:
	for t in 2:
		if now < _next_charge[t]:
			continue
		_next_charge[t] = now + randf_range(16, 26)
		var team := soldiers.filter(func(s: Soldier) -> bool: return s is Bot and s.team == t and s.alive() and not s.charging)
		if team.is_empty():
			continue
		shout("whistle", team[0].head_at(), 1.0)
		for b: Bot in team:
			if randf() < b.nerve():
				b.charge()

## A sound everyone nearby should hear, whichever headset they're on.
func shout(sound: String, at: Vector3, volume := 0.7, pitch := 1.0) -> void:
	effects.play(sound, at, volume, pitch)
	net.sound(sound, at, volume, pitch)

# --- What you're told

func tell(words: String, color := Color.WHITE, sound := "") -> void:
	feed.append([words, color, now + 5.0])
	if feed.size() > 4: feed.pop_front()
	if sound != "": sounds.tell(sound, 0.5)

func reward(points: int, words: String) -> void:
	tell("%s  +%d" % [words, points], Color(1, 0.85, 0.35))
	var up := record.earn(points)
	if up != "":
		tell("PROMOTED TO %s!" % up, Color(0.6, 0.95, 1), "streak")

## Someone was hit. Called for every hit that did harm.
func struck(by: Soldier, victim: Soldier, at: Vector3, damage: float, head: bool, how: String) -> void:
	if by == player:
		player.hit(victim, at, head)
	if victim.alive():
		return
	var mine := by == player or victim == player
	if mine or by.team == player.team:
		tell("%s  %s  %s" % ["YOU" if by == player else by.title, "[%s]" % (how + " - HEADSHOT" if head else how), "YOU" if victim == player else victim.title],
			Color(1, 0.55, 0.5) if victim == player else Color.WHITE if by == player else Color(0.75, 0.75, 0.75))
	if by is Bot: by.gloat(victim)
	if by == player: player.killed(victim, at, head)
	if not net.guest(): modes.died(victim, by)

# --- Things lying about

func drop_gun(gun: Gun, at: Transform3D, v: Vector3) -> void:
	drop(Loose.of_gun(self, gun), at, v)
	tidy_guns()

func tidy_guns() -> void:
	if net.guest(): return
	var guns := loose.filter(func(o: Loose) -> bool: return o.gun != null and o.on_rack < 0)
	if guns.size() > MOST_LOOSE:
		guns[0].dies = 0.0

func drop_mag(kind: int, rounds: int, at: Vector3, v: Vector3) -> void:
	drop(Loose.of_mag(self, kind, rounds), Transform3D(Basis.IDENTITY, at), v)

func drop(l: Loose, at: Transform3D, v: Vector3, spin := Vector3.INF) -> void:
	if l.get_parent() != null: l.get_parent().remove_child(l)
	l.top_level = false
	add_child(l)
	l.global_transform = at.orthonormalized()
	l.throw(v)
	if spin != Vector3.INF: l._spin = spin.limit_length(30.0)
	loose.append(l)
	net.dropped(l)

## Picks something up. It's no longer lying about, and yours to put somewhere.
func take(l: Loose) -> void:
	if l.on_rack >= 0 and l.on_rack < _racks.size():
		_racks[l.on_rack].empty_since = now
	l.on_rack = -1
	net.took(l)
	loose.erase(l)
	remove_child(l)

## Someone takes hold of a machine gun, or lets go.
func man(m: Mount, who_: Soldier) -> void:
	m.held_by = who_
	net.manned(m, who_)

func _tidy(dt: float) -> void:
	for i in range(loose.size() - 1, -1, -1):
		var l := loose[i]
		if now > l.goes:
			loose.remove_at(i)
			net.gone(l)
			if not net.guest(): go_off(l.what, l.global_position, l.by)
			l.queue_free()
		elif now > l.dies:
			net.gone(l)
			l.queue_free()
			loose.remove_at(i)
		else:
			l.tick(dt)
	if net.guest(): return
	for i in _racks.size():
		var r := _racks[i]
		if now > r.empty_since + REFILL:
			r.empty_since = INF
			var l := Loose.of_gun(self, Gun.new(r.kind)) if r.what == "gun" else Loose.of_thing(self, r.what)
			add_child(l)
			l.global_transform = r.at
			l.resting = true
			l.on_rack = i
			l.dies = INF
			loose.append(l)
			net.laid(l)

func go_off(what: String, at: Vector3, by: Soldier) -> void:
	if what == "canister" and by == player: tell("ARTILLERY ON THE WAY", Color(1, 0.6, 0.4))
	if net.guest(): net.say(Net.BANG, [what, at])
	elif by == null: return
	elif what == "grenade": explode(at + Vector3.UP * 0.1, 4.6, 130.0, by, "GRENADE")
	elif what == "canister": barrage(at, by)

# --- The big guns

## Your side's cannons fire, and a few seconds later their shells land around the red smoke.
func barrage(at: Vector3, by: Soldier) -> void:
	for i in 10:
		after(0.2 + i * 0.42, func() -> void:
			cannon(by.team, i % 2)
			net.cannon(by.team, i % 2))
		after(2.0 + i * 0.42 + randf() * 0.2, func() -> void:
			var aside := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * CANNON_REACH
			var to := at + Vector3(aside.x, 0, aside.y)
			var sky := ray(to + Vector3.UP * 25.0, to + Vector3.DOWN * 8.0)
			var land_at: Vector3 = sky.position if sky else to
			shout("incoming", land_at + Vector3.UP * 3.0, 0.7, randf_range(0.9, 1.15))
			after(1.45, func() -> void: explode(land_at + Vector3.UP * 0.15, 5.0, 150.0, by, "ARTILLERY")))

func cannon(team: int, i: int) -> void:
	var c: Transform3D = land.trenches.cannons[team][i]
	effects.muzzle(c.origin, -c.basis.z, 3.5)
	effects.play("boom", c.origin, 0.55, 1.35)

func explode(at: Vector3, radius: float, damage: float, by: Soldier, how: String) -> void:
	net.exploded(at, radius)
	effects.explosion(at, radius)
	player.shake(at, radius)
	for s in soldiers:
		var d := maxf(0.0, at.distance_to(s.chest()) - s.body_radius)
		if d < radius and (can_see(at, s.chest()) or can_see(at, s.head_at())):
			s.hurt(damage * (1.0 - 0.75 * d / radius), by, s.chest(), (s.chest() - at + Vector3.UP * 0.3).normalized(), false, true, how)
	_scatter(at, radius)

## An explosion the host has told us about. Who it hurt comes separately.
func boom(at: Vector3, radius: float) -> void:
	effects.explosion(at, radius)
	player.shake(at, radius)
	_scatter(at, radius)

func _scatter(at: Vector3, radius: float) -> void:
	gore.blast(at, radius)
	for l in loose:     # everything nearby is thrown about
		var d := l.global_position.distance_to(at)
		if d < radius and l.on_rack < 0:
			l.throw((l.global_position - at).normalized() * 5.0 * (1.0 - d / radius) + Vector3.UP * 3.0)

# --- Shooting

func ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD))

func ground_at(at: Vector3) -> float:
	var hit := ray(at + Vector3.UP * 0.8, at + Vector3.DOWN * 4)
	return hit.position.y if hit else at.y

func can_see(from: Vector3, to: Vector3) -> bool:
	return ray(from, to).is_empty()

## origin is the hand, which can't be inside a wall. muzzle is only where the flash and tracer
## appear, so poking a barrel through a wall doesn't let you shoot through it.
func fire(shooter: Soldier, gun: Gun, origin: Vector3, muzzle: Vector3, aim: Vector3, extra_spread := 0.0, damage_scale := 1.0) -> void:
	var chance := randi() & 65535
	net.shot(shooter, gun.kind, origin, muzzle, aim.normalized(), extra_spread, damage_scale, chance)
	_loose_off(shooter, gun.kind, gun.global_transform, origin, muzzle, aim.normalized(), extra_spread, damage_scale, chance, true)

## Someone on another headset fired. It goes where theirs went, but what it hits has been decided elsewhere.
func replay(shooter: Soldier, kind: int, origin: Vector3, muzzle: Vector3, aim: Vector3, extra_spread: float, damage_scale: float, chance: int) -> void:
	var gun := shooter.gun_out(kind)
	var at := Transform3D(Basis.looking_at(aim, Vector3.UP if absf(aim.y) < 0.98 else Vector3.BACK), muzzle)
	if gun != null and gun.kind == kind:
		at = gun.global_transform
		muzzle = gun.to_global(gun.stats.muzzle)
		gun.kick = 1.0
		if kind == Guns.MG: gun.heat = minf(gun.heat + 0.029, 0.95)
	_loose_off(shooter, kind, at, origin, muzzle, aim, extra_spread, damage_scale, chance, false)

func _loose_off(shooter: Soldier, kind: int, gun: Transform3D, origin: Vector3, muzzle: Vector3, aim: Vector3, extra_spread: float, damage_scale: float, chance: int, ours: bool) -> void:
	var stats: Dictionary = Guns.STATS[kind]
	var side := aim.cross(Vector3.UP if absf(aim.y) < 0.9 else Vector3.RIGHT).normalized()
	effects.play(stats.sound, muzzle, 0.9)
	effects.muzzle(muzzle, aim, stats.flash)
	if stats.rocket > 0.0:
		var node := Guns.part(kind, "_Mag")
		add_child(node)
		node.look_at_from_position(muzzle if can_see(origin, muzzle) else origin,
			origin + aim * 100.0, Vector3.UP if absf(aim.y) < 0.98 else Vector3.BACK)
		_rockets.append({node = node, by = shooter, stats = stats, way = aim, scale = damage_scale, dies = now + 5.0, puff = 0.0})
		for i in 7:     # back-blast
			effects.smoke(gun * Vector3(0, 0.09, 0.5), gun.basis * Vector3(randf_range(-0.6, 0.6), randf_range(-0.2, 0.6), randf_range(1.5, 5)), 0.2, 0.9, 1.3, Color(0.75, 0.74, 0.7, 0.5), 3.0)
		return
	if stats.port != Vector3.INF and not stats.manual:
		gore.fling(gun * stats.port, gun.basis * Vector3(1.8, 1.4, 0.3), 0.014, Gore.BRASS, false)
	var luck := RandomNumberGenerator.new()     # the same on every headset, so every pellet goes the same way
	luck.seed = chance
	var hurts := {}         # everything one shot does to someone counts as one hit
	for p in stats.pellets:
		var turn := luck.randf() * TAU
		var way := aim.rotated(side.rotated(aim, turn), deg_to_rad(maxf(0.0, stats.spread + extra_spread)) * sqrt(luck.randf()))
		var hit := trace(shooter, origin, way, stats.reach)
		var end: Vector3 = origin + way * hit.distance
		if p % 3 == 0:
			effects.tracer(muzzle, end)
			gore.shot(origin, way, hit.distance, stats.damage)
		_near_miss(shooter, origin, way, hit)
		if hit.victim != null:
			var h: Dictionary = hurts.get_or_add(hit.victim, {damage = 0.0, at = end, way = way, head = false})
			h.damage += stats.damage * damage_scale * (stats.head if hit.head else 1.0)
			h.head = h.head or hit.head
		elif hit.wall and p % 2 == 0:
			effects.impact(end, hit.wall.normal, hit.wall.collider.get_meta("what", "dirt"))
	if not ours: return
	for victim: Soldier in hurts:
		var h: Dictionary = hurts[victim]
		victim.hurt(h.damage, shooter, h.at, h.way, h.head, false, stats.name)

## You hear a bullet that only just misses, and bots keep their heads down.
func _near_miss(shooter: Soldier, origin: Vector3, way: Vector3, hit: Dictionary) -> void:
	for s in soldiers:
		if s == hit.victim or s.team == shooter.team or not s.alive():
			continue
		var along := clampf((s.head_at() - origin).dot(way), 0.0, hit.distance)
		var near := origin + way * along
		if along > 2.0 and near.distance_to(s.head_at()) < 1.3:
			if s == player: effects.play("whiz", near, 0.8)
			elif s is Bot and not net.guest(): s.flinch(0.3)

## The first enemy on the line, if any. Distance stops at walls either way.
func trace(shooter: Soldier, origin: Vector3, way: Vector3, reach: float, fat := 0.0) -> Dictionary:
	var wall := ray(origin, origin + way * reach)
	var out := {distance = origin.distance_to(wall.position) if wall else reach, victim = null, head = false, wall = wall}
	for s in soldiers:
		if not s.alive() or s.team == shooter.team:
			continue
		for i in 6:     # five overlapping balls make a body, then the head
			var head := i == 5
			var middle := s.head_at() if head else s.body_bottom().lerp(s.body_top(), i / 4.0)
			var d := ray_ball(origin, way, middle, (s.head_radius if head else s.body_radius) + fat)
			if d >= 0.0 and d < out.distance:
				out = {distance = d, victim = s, head = head, wall = {}}
	return out

static func ray_ball(origin: Vector3, way: Vector3, middle: Vector3, radius: float) -> float:
	var to := middle - origin
	var outside := to.length_squared() - radius * radius
	if outside <= 0.0:
		return 0.0
	var along := to.dot(way)
	var inside := along * along - outside
	return along - sqrt(inside) if along > 0.0 and inside >= 0.0 else -1.0

func _fly(dt: float) -> void:
	for i in range(_rockets.size() - 1, -1, -1):
		var r := _rockets[i]
		var step: float = r.stats.rocket * dt
		var hit := trace(r.by, r.node.position, r.way, step, 0.12)
		var hit_something: bool = hit.distance < step
		# Stop just short of a wall, so the blast isn't hidden behind it.
		r.node.position += r.way * (maxf(0.0, hit.distance - 0.05) if hit_something else step)
		if hit_something or now > r.dies:
			_rockets.remove_at(i)
			if not net.guest(): explode(r.node.position, r.stats.blast, r.stats.damage * r.scale, r.by, r.stats.name)
			r.node.queue_free()
			if not playing:
				return
		elif now > r.puff:
			r.puff = now + 0.035
			effects.smoke(r.node.position - r.way * 0.25, -r.way, 0.1, 0.55, 1.3, Color(0.8, 0.79, 0.76, 0.5), 2.0)
			effects.fire(Effects.GLOW, Color(1, 0.6, 0.25), r.node.position - r.way * 0.2, Vector3.ZERO, 0.4, 0.15, 0.06)
