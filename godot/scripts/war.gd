class_name War
extends Node3D
## Runs the match: black monkeys against white monkeys.

const WORLD := 1    # physics layer of everything solid
const RESTART_DELAY := 8.0
const SPAWN_X := [0.0, -6.0, 6.0, -12.0, 12.0]
const TEAMS := ["BLACK", "WHITE"]

var now := 0.0                      # stops while the menu is open
var soldiers: Array[Soldier] = []
var player: Player
var effects := Effects.new()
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
var _next_spawn := 0
var _rockets: Array[Dictionary] = []
var _board := Label3D.new()

func _ready() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr != null and xr.is_initialized():
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		xr.session_focussed.connect(_headset_on, CONNECT_ONE_SHOT)
	_light()
	add_child(Land.new())
	add_child(effects)
	nav_map = get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(nav_map, 0.2)
	NavigationServer3D.map_set_cell_height(nav_map, 0.2)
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

	player = Player.new(self)
	add_child(player)
	soldiers.append(player)
	menu = Menu.new(self)
	add_child(menu)
	fill_teams()
	show_score()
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
			# Each team gets one RPG; the rest carry ARs and pistols.
			var kind := Guns.RPG if i == 2 else (Guns.AR if i % 2 == 0 else Guns.PISTOL)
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
	player.tick(dt)
	if fighting():
		for s in soldiers:
			if s is Bot:
				s.tick(dt)
		_fly(dt)
	elif not playing and not paused and now > _restart_at:
		restart()

func restart() -> void:
	scores = [0, 0]
	banner = ""
	playing = true
	for r in _rockets:
		r.node.queue_free()
	_rockets.clear()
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
	var x: float = SPAWN_X[_next_spawn % SPAWN_X.size()] + randf_range(-0.5, 0.5)
	_next_spawn += 1
	var at := NavigationServer3D.map_get_closest_point(nav_map, Vector3(x, 0, 26.0 if team == 0 else -26.0))
	at.y = ground_at(at)
	return at

func ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD))

func ground_at(at: Vector3) -> float:
	var hit := ray(at + Vector3.UP * 0.8, at + Vector3.DOWN * 4)
	return hit.position.y if hit else at.y

func can_see(from: Vector3, to: Vector3) -> bool:
	return ray(from, to).is_empty()

## origin is the hand, which can't be inside a wall. muzzle is only where the flash and tracer
## appear, so poking a barrel through a wall doesn't let you shoot through it.
func fire(shooter: Soldier, stats: Dictionary, kind: int, origin: Vector3, muzzle: Vector3, way: Vector3,
		extra_spread := 0.0, damage_scale := 1.0) -> void:
	way = way.normalized()
	var spread := deg_to_rad(stats.spread + extra_spread) * sqrt(randf())
	if spread > 0.0:
		var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		way = way.rotated(side.rotated(way, randf() * TAU), spread)
	effects.shot(stats.name, muzzle)
	if stats.rocket > 0.0:
		var node := Guns.model(Guns.ROCKET)
		add_child(node)
		node.look_at_from_position(muzzle if can_see(origin, muzzle) else origin,
			origin + way * 100.0, Vector3.UP if absf(way.y) < 0.98 else Vector3.BACK)
		_rockets.append({node = node, by = shooter, stats = stats, way = way, scale = damage_scale, dies = now + 5.0, puff = 0.0})
		return
	var hit := trace(shooter, origin, way, Guns.RANGE)
	var end: Vector3 = origin + way * hit.distance
	effects.tracer(muzzle, end)
	if hit.victim != null:
		hit.victim.hurt(stats.damage * damage_scale * (stats.head if hit.head else 1.0), shooter)
	if hit.distance < Guns.RANGE:
		effects.ball(Effects.FLASH, end, 0.1, 0.01, 0.12)

## The first enemy on the line, if any. Distance stops at walls either way.
func trace(shooter: Soldier, origin: Vector3, way: Vector3, reach: float) -> Dictionary:
	var wall := ray(origin, origin + way * reach)
	var out := {distance = origin.distance_to(wall.position) if wall else reach, victim = null, head = false}
	for s in soldiers:
		if not s.alive() or s.team == shooter.team:
			continue
		for i in 6:     # five overlapping balls make a body, then the head
			var head := i == 5
			var middle := s.head_at() if head else s.body_bottom().lerp(s.body_top(), i / 4.0)
			var d := ray_ball(origin, way, middle, s.head_radius if head else s.body_radius)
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
		var hit := trace(r.by, r.node.position, r.way, step)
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
	for s in soldiers:
		var d := maxf(0.0, at.distance_to(s.chest()) - s.body_radius)
		if d < r.stats.blast and (can_see(at, s.chest()) or can_see(at, s.head_at())):
			s.hurt(r.stats.damage * r.scale * (1.0 - 0.75 * d / r.stats.blast), r.by)
