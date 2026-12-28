class_name War
extends Node3D
## Runs the match: black monkeys against white monkeys.

const WORLD := 1    # physics layer of everything solid
const DIRT := Color(0.16, 0.1, 0.06)
const RESTART_DELAY := 8.0
const MOST_LOOSE := 16             # guns lying about, not counting the tables
const REFILL := 15.0                # seconds before a taken spare gun is replaced
const TEAMS := ["BLACK", "WHITE"]

var now := 0.0                      # stops while the menu is open
var soldiers: Array[Soldier] = []
var player: Player
var effects := Effects.new()
var gore: Gore
var land := Land.new()
var loose: Array[Loose] = []
var menu: Menu
var nav_map: RID
var scores := [0, 0]
var playing := true
var paused := false
var started := false
var banner := ""
# Changed from the menu.
var team_size := 5
var points_to_win := 30
var skill := 1

var _restart_at := 0.0
var _next_spawn := [0, 0]
var _next_charge := [0.0, 0.0]
## Places for spare guns: {at, kind, empty_since}.
var _racks: Array[Dictionary] = []
var _rockets: Array[Dictionary] = []
var _board := Label3D.new()

func _ready() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr != null and xr.is_initialized():
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		xr.session_focussed.connect(_headset_on, CONNECT_ONE_SHOT)
	_light()
	add_child(land)
	add_child(effects)
	gore = Gore.new(self)
	add_child(gore)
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

	for t in 2:
		for i in land.trenches.racks[t].size():
			for spare: Array in ([[Guns.RPG, -0.25]] if i == 0 else [[Guns.AR, 0.0], [Guns.PISTOL, -0.78]]):
				# Lying on its side, along the table.
				var lie := Transform3D(Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT), Vector3(spare[1], 0.08 if spare[0] == Guns.RPG else 0.02, 0))
				_racks.append({at = land.trenches.racks[t][i] * lie, kind = spare[0], empty_since = -INF})

	player = Player.new(self)
	add_child(player)
	soldiers.append(player)
	menu = Menu.new(self)
	add_child(menu)
	fill_teams()
	restart()
	started = true

# Until the headset is tracking we don't know which way you face, so line you up once it is.
func _headset_on() -> void:
	await get_tree().create_timer(0.3).timeout
	while not started:
		await get_tree().process_frame
	player.spawn()

func _light() -> void:
	var haze := Color(0.79, 0.83, 0.81)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = haze
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.66, 0.69, 0.67)
	e.ambient_light_energy = 0.75
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_light_color = haze
	e.fog_density = 1.0
	e.fog_depth_begin = 18
	e.fog_depth_end = 92
	e.fog_depth_curve = 1.0
	e.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = e
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1, 0.99, 0.95)
	sun.light_energy = 0.75
	sun.rotation_degrees = Vector3(-55, -25, 0)
	add_child(sun)

func fighting() -> bool:
	return playing and not paused

## You count as one of your team.
func fill_teams() -> void:
	for i in range(soldiers.size() - 1, 0, -1):
		soldiers[i].queue_free()
		soldiers.remove_at(i)
	for t in 2:
		for i in team_size - (1 if t == player.team else 0):
			# Each team gets one RPG and one pistol; the rest carry ARs.
			var kind: int = [Guns.AR, Guns.AR, Guns.RPG, Guns.PISTOL, Guns.AR][i]
			var bot := Bot.new(self, t, kind)
			add_child(bot)
			soldiers.append(bot)
			bot.spawn()

func _process(dt: float) -> void:
	if not started:
		return
	dt = minf(dt, 0.05)
	if not paused:
		now += dt
		_tidy(dt)
		gore.tick(dt)
		effects.tick(dt)
	player.tick(dt)
	if fighting():
		for s in soldiers:
			if s is Bot:
				s.tick(dt)
		_fly(dt)
		_orders()
	elif not playing and not paused and now > _restart_at:
		restart()

func restart() -> void:
	scores = [0, 0]
	banner = ""
	playing = true
	for r in _rockets:
		r.node.queue_free()
	_rockets.clear()
	for l in loose:
		l.queue_free()
	loose.clear()
	for r in _racks:
		r.empty_since = -INF
	gore.clear()
	_next_charge = [now + randf_range(9, 14), now + randf_range(16, 22)]
	for s in soldiers:
		s.spawn()
	show_score()

func add_point(team: int) -> void:
	scores[team] += 1
	show_score()
	if scores[team] >= points_to_win:
		playing = false
		banner = "%s MONKEYS WIN!" % TEAMS[team]
		_restart_at = now + RESTART_DELAY

func score_line() -> String:
	return "BLACK %d  -  %d WHITE" % [scores[0], scores[1]]

func show_score() -> void:
	_board.text = "%s\nFIRST TO %d" % [score_line(), points_to_win]

## You trade places with one bot, so the teams stay even.
func change_team() -> void:
	var from := player.team
	for s in soldiers:
		if s is Bot and s.team != from:
			s.join(from)
			break
	player.join(1 - from)

func spawn_point(team: int) -> Vector3:
	var spots: Array = land.trenches.spawns[team]
	var at: Vector3 = spots[(_next_spawn[team] * 5) % spots.size()]
	_next_spawn[team] += 1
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
		effects.play("whistle", team[0].head_at(), 1.0)
		for b: Bot in team:
			if randf() < 0.8:
				b.charge()

# --- Things lying about

func drop_gun(gun: Gun, at: Transform3D, v: Vector3) -> void:
	var l := Loose.of_gun(self, gun)
	_drop(l, at, v)
	var guns := loose.filter(func(o: Loose) -> bool: return o.gun != null and o.on_rack < 0)
	if guns.size() > MOST_LOOSE:
		guns[0].dies = 0.0

func drop_mag(kind: int, rounds: int, at: Vector3, v: Vector3) -> void:
	_drop(Loose.of_mag(self, kind, rounds), Transform3D(Basis.IDENTITY, at), v)

func _drop(l: Loose, at: Transform3D, v: Vector3) -> void:
	add_child(l)
	l.global_transform = at.orthonormalized()
	l.throw(v)
	loose.append(l)

## Picks something up. What's left of it is the gun, or for a magazine its rounds.
func take(l: Loose) -> void:
	if l.on_rack >= 0:
		_racks[l.on_rack].empty_since = now
	loose.erase(l)
	if l.gun != null:
		l.remove_child(l.gun)
	l.queue_free()

func _tidy(dt: float) -> void:
	for i in range(loose.size() - 1, -1, -1):
		if now > loose[i].dies:
			loose[i].queue_free()
			loose.remove_at(i)
		else:
			loose[i].tick(dt)
	for i in _racks.size():
		var r := _racks[i]
		if now > r.empty_since + REFILL:
			r.empty_since = INF
			var l := Loose.of_gun(self, Gun.new(r.kind))
			add_child(l)
			l.global_transform = r.at
			l.resting = true
			l.on_rack = i
			l.dies = INF
			loose.append(l)

func ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD))

func ground_at(at: Vector3) -> float:
	var hit := ray(at + Vector3.UP * 0.8, at + Vector3.DOWN * 4)
	return hit.position.y if hit else at.y

func can_see(from: Vector3, to: Vector3) -> bool:
	return ray(from, to).is_empty()

## origin is the hand, which can't be inside a wall. muzzle is only where the flash and tracer
## appear, so poking a barrel through a wall doesn't let you shoot through it.
func fire(shooter: Soldier, gun: Gun, origin: Vector3, muzzle: Vector3, way: Vector3, extra_spread := 0.0, damage_scale := 1.0) -> void:
	var stats := gun.stats
	way = way.normalized()
	var spread := deg_to_rad(stats.spread + extra_spread) * sqrt(randf())
	if spread > 0.0:
		var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		way = way.rotated(side.rotated(way, randf() * TAU), spread)
	effects.shot(stats.name, muzzle)
	if stats.rocket > 0.0:
		var node := Guns.part(gun.kind, "_Mag")
		add_child(node)
		node.look_at_from_position(muzzle if can_see(origin, muzzle) else origin,
			origin + way * 100.0, Vector3.UP if absf(way.y) < 0.98 else Vector3.BACK)
		_rockets.append({node = node, by = shooter, stats = stats, way = way, scale = damage_scale, dies = now + 5.0, puff = 0.0})
		for i in 5:     # back-blast
			effects.ball(Effects.SMOKE, gun.to_global(Vector3(randf_range(-0.1, 0.1), 0.09, 0.6 + i * 0.16)), 0.18 + i * 0.05, 0.01, 0.5)
		return
	gore.fling(gun.to_global(stats.port), gun.global_basis * Vector3(1.8, 1.4, 0.3), 0.014, Gore.BRASS, false)
	var hit := trace(shooter, origin, way, Guns.RANGE)
	var end: Vector3 = origin + way * hit.distance
	effects.tracer(muzzle, end)
	if hit.victim != null:
		hit.victim.hurt(stats.damage * damage_scale * (stats.head if hit.head else 1.0), shooter, end, way, hit.head)
	elif hit.distance < Guns.RANGE:
		effects.ball(Effects.SMOKE, end, 0.09, 0.01, 0.25)

## The first enemy on the line, if any. Distance stops at walls either way.
func trace(shooter: Soldier, origin: Vector3, way: Vector3, reach: float, fat := 0.0) -> Dictionary:
	var wall := ray(origin, origin + way * reach)
	var out := {distance = origin.distance_to(wall.position) if wall else reach, victim = null, head = false}
	for s in soldiers:
		if not s.alive() or s.team == shooter.team:
			continue
		for i in 6:     # five overlapping balls make a body, then the head
			var head := i == 5
			var middle := s.head_at() if head else s.body_bottom().lerp(s.body_top(), i / 4.0)
			var d := ray_ball(origin, way, middle, (s.head_radius if head else s.body_radius) + fat)
			if d >= 0.0 and d < out.distance:
				out = {distance = d, victim = s, head = head}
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
		var struck: bool = hit.distance < step
		# Stop just short of a wall, so the blast isn't hidden behind it.
		r.node.position += r.way * (maxf(0.0, hit.distance - 0.05) if struck else step)
		if struck or now > r.dies:
			_rockets.remove_at(i)
			_explode(r)
			r.node.queue_free()
			if not playing:
				return
		elif now > r.puff:
			r.puff = now + 0.04
			effects.ball(Effects.SMOKE, r.node.position - r.way * 0.25, 0.16, 0.01, 0.5)

func _explode(r: Dictionary) -> void:
	var at: Vector3 = r.node.position
	effects.explosion(at, r.stats.blast)
	for i in 24:
		gore.fling(at, Vector3(randf_range(-1, 1), randf_range(0.8, 2.2), randf_range(-1, 1)) * 4.0, randf_range(0.04, 0.12), DIRT, false)
	for s in soldiers:
		var d := maxf(0.0, at.distance_to(s.chest()) - s.body_radius)
		if d < r.stats.blast and (can_see(at, s.chest()) or can_see(at, s.head_at())):
			s.hurt(r.stats.damage * r.scale * (1.0 - 0.75 * d / r.stats.blast), r.by, s.chest(), (s.chest() - at + Vector3.UP * 0.3).normalized(), false, true)
