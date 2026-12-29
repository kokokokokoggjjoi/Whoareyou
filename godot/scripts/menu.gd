class_name Menu
extends Node3D
## The menu opened with the three-lines button. Point with your gun hand and pull the trigger.

const WIDTH := 1.56
const ROW := 0.115
const DEEP := 5               # rows in each of the two columns
const DISTANCE := 1.45
const PAGES := ["PLAY", "SETTINGS", "SCORES"]
const SKILLS := ["EASY", "NORMAL", "HARD"]
const POINTS := [10, 20, 30, 50]
const PLAIN := Color(0.16, 0.19, 0.22)
const LIT := Color(0.33, 0.5, 0.3)
const CHOSEN := Color(0.45, 0.33, 0.12)

var war: War
var page := 0
var _rows: Array[Dictionary] = []       # {page, label, action, box, text}
var _tabs: Array[Dictionary] = []
var _title: Label3D
var _rank: Label3D
var _scores: Array[Label3D] = []     # this match, and all time
var _laser: MeshInstance3D
var _dot: MeshInstance3D
var _over := {}

func _init(w: War) -> void:
	war = w
	visible = false
	var set_ := war.record.settings
	var p := war.player
	var host := func() -> String: return "   (HOST)" if war.net.guest() else ""       # not yours to change
	_add(0, func() -> String: return "RESUME", close)
	_add(0, func() -> String: return "TEAM:  " + War.TEAMS[p.team], war.change_team)
	_add(0, func() -> String: return "TEAM SIZE:  %d v %d" % [war.team_size, war.team_size] + host.call() if set_.mode != Modes.STAND else "YOUR SQUAD:  4", _team_size)
	_add(0, func() -> String: return "" if war.net.guest() else "BOTS:  " + SKILLS[war.skill], func() -> void:
		war.skill = (war.skill + 1) % SKILLS.size()
		set_.skill = war.skill)
	_add(0, func() -> String: return "FIRST TO:  %d" % war.modes.goal() + host.call() if set_.mode != Modes.STAND else "HOLD AS LONG AS YOU CAN", _points)
	_add(0, func() -> String: return "TIME:  " + Weather.NAMES[war.weather.which] + host.call(), func() -> void:
		if war.net.guest(): return
		war.weather.choose((war.weather.which + 1) % Weather.NAMES.size())
		set_.sky = war.weather.which
		war.net.tell_rules())
	_add(0, func() -> String: return "" if war.net.guest() else "START" if war.in_lobby else "RESTART MATCH", func() -> void:
		if war.in_lobby: war.lobby.begin()
		else: war.restart()
		close())
	_add(0, func() -> String: return "" if war.in_lobby else "BACK TO BASE", func() -> void:
		p.go_to_base()
		close())
	_add(0, func() -> String: return "LEAVE ROOM" if war.net.guest() or (war.in_lobby and war.net.on()) else "" if war.in_lobby else "ALL BACK TO LOBBY" if war.net.on() else "BACK TO LOBBY", func() -> void:
		if war.net.guest() or war.in_lobby: war.net.leave()
		else: war.enter_lobby()
		close())
	_add(0, func() -> String: return "QUIT GAME", func() -> void:
		war.record.write()
		war.net.leave()
		war.get_tree().quit())

	_add(1, func() -> String: return "HAT:  " + Record.HATS.get(set_.hat, "NONE"), p.next_hat)
	_add(1, func() -> String: return "TURNING:  " + ("SMOOTH" if p.smooth_turn else "SNAP"), func() -> void:
		p.smooth_turn = not p.smooth_turn
		set_.smooth = p.smooth_turn)
	_add(1, func() -> String: return "DARK EDGES WHEN MOVING:  " + ("ON" if p.tunnel else "OFF"), func() -> void:
		p.tunnel = not p.tunnel
		set_.tunnel = p.tunnel)
	_add(1, func() -> String: return "GUN HAND:  " + ("LEFT" if p.lefty else "RIGHT"), func() -> void:
		p.lefty = not p.lefty
		set_.lefty = p.lefty)
	_add(1, func() -> String: return "GRIP:  " + ("TAP TO GRAB AND DROP" if p.sticky else "HOLD"), func() -> void:
		p.sticky = not p.sticky
		set_.sticky = p.sticky)
	_add(1, func() -> String: return "VOLUME:  " + ["OFF", "QUIET", "MEDIUM", "LOUD", "FULL"][set_.volume], func() -> void:
		set_.volume = (set_.volume + 1) % 5
		war.sounds.set_volume(set_.volume / 4.0))
	_add(1, func() -> String: return "GORE:  " + ("ON" if war.gore.on else "OFF"), _gore)
	_add(1, func() -> String: return "SHOW THE TIPS AGAIN", func() -> void:
		set_.tips = 0
		p._done.clear()
		p._went = 0.0
		close())

	var tall := ROW * DEEP + 0.4
	var back := _box(Vector3(WIDTH + 0.12, tall, 0.01), Color(0.07, 0.08, 0.09))
	back.position = Vector3(0, 0, -0.02)
	add_child(back)
	var trim := _box(Vector3(WIDTH + 0.16, tall + 0.04, 0.01), Color(0.55, 0.42, 0.18))
	trim.position = Vector3(0, 0, -0.03)
	add_child(trim)
	_title = _text("MONKEY WAR", 0.0011)
	_title.modulate = Color(1, 0.85, 0.4)
	_title.position = Vector3(0, tall / 2.0 - 0.075, 0.01)
	_rank = _text("", 0.0006)
	_rank.position = _title.position - Vector3(0, 0.075, 0)
	add_child(_title)
	add_child(_rank)
	for i in PAGES.size():
		var w_ := WIDTH / PAGES.size()
		var tab := {box = _box(Vector3(w_ - 0.015, ROW - 0.015, 0.01), PLAIN), text = _text(PAGES[i], 0.0008), page_to = i, size = Vector2(w_, ROW),
			at = Vector3((i - 1) * w_, _rank.position.y - 0.095, 0)}
		tab.box.position = tab.at
		tab.text.position = tab.at + Vector3(0, 0, 0.012)
		add_child(tab.box)
		add_child(tab.text)
		_tabs.append(tab)
	var count := [0, 0, 0]
	for row in _rows:
		var i: int = count[row.page]
		row.at = Vector3(WIDTH / 4.0 * (-1 if i < DEEP else 1), _tabs[0].at.y - ROW * (1.15 + i % DEEP), 0)
		row.size = Vector2(WIDTH / 2.0, ROW)
		count[row.page] += 1
		row.box.position = row.at
		row.text.position = row.at + Vector3(0, 0, 0.012)
	for side in [-1, 1]:
		var words := _text("", 0.0006)
		words.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		words.position = Vector3(side * WIDTH / 4.0, _tabs[0].at.y - ROW * 0.65, 0.012)
		add_child(words)
		_scores.append(words)
	_laser = _box(Vector3(0.004, 0.004, 1), Color(1, 0.95, 0.6))
	_dot = _box(Vector3.ONE * 0.02, Color(1, 0.95, 0.6))
	for n: MeshInstance3D in [_laser, _dot]:
		n.top_level = true
		add_child(n)

func _add(on_page: int, label: Callable, action: Callable) -> void:
	var row := {page = on_page, label = label, action = action, box = _box(Vector3(WIDTH / 2.0 - 0.015, ROW - 0.015, 0.01), PLAIN), text = _text("", 0.00062)}
	add_child(row.box)
	add_child(row.text)
	_rows.append(row)

func _box(size: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	m.albedo_color = color
	mesh.material = m
	node.mesh = mesh
	return node

func _text(words: String, size: float) -> Label3D:
	var label := Label3D.new()
	label.text = words
	label.font_size = 72
	label.pixel_size = size
	label.outline_size = 0
	label.shaded = false
	return label

func toggle() -> void:
	if visible: close()
	else: open()

func open() -> void:
	var head := war.player.camera.global_transform
	var ahead := -head.basis.z
	ahead.y = 0
	ahead = ahead.normalized() if ahead.length() > 0.01 else Vector3.FORWARD
	# If there's a wall in the way, bring it closer and make it smaller, so it looks the same.
	var side := ahead.cross(Vector3.UP)
	var room := 1.0
	for x in [-1.0, 0.0, 1.0]:
		for y in [-1.0, 0.0, 1.0]:
			var way: Vector3 = ahead * DISTANCE + side * x * (WIDTH / 2.0 + 0.1) + Vector3.UP * y * (ROW * DEEP / 2.0 + 0.24)
			var hit := war.ray(head.origin, head.origin + way)
			if hit: room = minf(room, head.origin.distance_to(hit.position) / way.length() - 0.06)
	room = maxf(room, 0.3)
	var at := head.origin + ahead * DISTANCE * room
	scale = Vector3.ONE
	look_at_from_position(at, at + ahead)
	scale = Vector3.ONE * room
	war.paused = not war.net.on()       # other people won't wait for you
	visible = true
	_refresh()

func close() -> void:
	visible = false
	war.paused = false
	war.record.write()

func _team_size() -> void:
	if war.modes.which == Modes.STAND or war.net.guest(): return
	war.team_size = war.team_size % War.MOST + 1
	war.record.settings.team_size = war.team_size
	war.fill_teams()
	war.net.tell_rules()
	if not war.in_lobby: war.spawn_new()

func _gore() -> void:
	war.gore.on = not war.gore.on
	war.record.settings.gore = war.gore.on
	if not war.gore.on:
		war.gore.clear()

func _points() -> void:
	if war.net.guest(): return
	war.points_to_win = POINTS[(POINTS.find(war.points_to_win) + 1) % POINTS.size()]
	war.record.settings.points = war.points_to_win
	war.show_score()
	war.net.tell_rules()

func _refresh() -> void:
	_rank.text = war.record.rank_line() + ("" if not war.net.on() else "      ROOM %s" % war.net.code if war.net.code != "" else "      IN A ROOM")
	for row in _rows:
		var here: bool = row.page == page and row.label.call() != ""     # a row with nothing to say is hidden
		row.box.visible = here
		row.text.visible = here
		if here:
			row.text.text = row.label.call()
			row.box.mesh.material.albedo_color = LIT if is_same(row, _over) else PLAIN
	for i in _tabs.size():
		_tabs[i].box.mesh.material.albedo_color = CHOSEN if i == page else LIT if is_same(_tabs[i], _over) else PLAIN
	for words in _scores: words.visible = page == 2
	if page == 2:
		var t: Dictionary = war.record.totals
		_scores[0].text = "THIS MATCH\nkills / deaths\n\n" + war.table()
		_scores[1].text = "ALL TIME\n\nkills  %d\ndeaths  %d\nheadshots  %d\nbest streak  %d\n\nwins  %d of %d\nflags taken  %d\nbest wave  %d" % [
			t.kills, t.deaths, t.heads, t.best_streak, t.wins, t.matches, t.captures, t.best_wave]

## Called every frame while open, with where the gun hand points.
func point(from: Vector3, way: Vector3, clicked: bool, hand: int) -> void:
	if absf(war.player.head_at().y - global_position.y) > 0.15: open()       # you were in mid-air when you opened it
	var a := to_local(from)
	var b := global_basis.inverse() * way
	var end := from + way * 3.0
	var before := _over
	_over = {}
	if b.z < -0.01 and a.z > 0.0:
		var spot := a - b * (a.z / b.z)
		for row: Dictionary in _tabs + _rows.filter(func(r: Dictionary) -> bool: return r.page == page and r.box.visible):
			if absf(spot.x - row.at.x) < row.size.x / 2.0 and absf(spot.y - row.at.y) < row.size.y / 2.0:
				_over = row
				end = to_global(spot)
	if _over and not is_same(_over, before):
		war.sounds.tell("ui_over", 0.3)
		war.player._buzz(hand, 0.15, 0.02)
	_dot.visible = not _over.is_empty()
	_dot.global_position = end
	var up := Vector3.UP if absf(way.y) < 0.98 else Vector3.BACK
	_laser.global_transform = Transform3D(Basis.looking_at(way, up), (from + end) / 2.0).scaled_local(Vector3(1, 1, from.distance_to(end)))
	if clicked and _over:
		war.sounds.tell("ui_click", 0.5)
		war.player._buzz(hand, 0.4, 0.03)
		if _over.has("page_to"): page = _over.page_to
		else: _over.action.call()
		# Changing teams or modes can move you. Bring the menu along.
		if visible and war.player.head_at().distance_to(global_position) > DISTANCE + 1.0: open()
	_refresh()
