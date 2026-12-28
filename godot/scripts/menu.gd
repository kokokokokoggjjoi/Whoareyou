class_name Menu
extends Node3D
## The menu opened with the three-lines button. Point with your right hand and pull the trigger.

const WIDTH := 1.1
const ROW := 0.12
const DISTANCE := 1.5
const SKILLS := ["EASY", "NORMAL", "HARD"]
const POINTS := [10, 20, 30, 50]

var war: War
var _rows: Array[Dictionary] = []
var _laser: MeshInstance3D
var _dot: MeshInstance3D
var _over := -1

func _init(w: War) -> void:
	war = w
	visible = false
	_add(func() -> String: return "RESUME", close)
	_add(func() -> String: return "TEAM:  " + War.TEAMS[war.player.team], war.change_team)
	_add(func() -> String: return "TEAM SIZE:  %d v %d" % [war.team_size, war.team_size], _team_size)
	_add(func() -> String: return "BOTS:  " + SKILLS[war.skill], func() -> void: war.skill = (war.skill + 1) % SKILLS.size())
	_add(func() -> String: return "FIRST TO:  %d" % war.points_to_win, _points)
	_add(func() -> String: return "TURNING:  " + ("SMOOTH" if war.player.smooth_turn else "SNAP"),
		func() -> void: war.player.smooth_turn = not war.player.smooth_turn)
	_add(func() -> String: return "GRIP:  " + ("TAP TO GRAB AND DROP" if war.player.sticky else "HOLD"),
		func() -> void: war.player.sticky = not war.player.sticky)
	_add(func() -> String: return "GORE:  " + ("ON" if war.gore.on else "OFF"), _gore)
	_add(func() -> String: return "BACK TO BASE", func() -> void:
		war.player.go_to_base()
		close())
	_add(func() -> String: return "RESTART MATCH", func() -> void:
		war.restart()
		close())
	_add(func() -> String: return "QUIT GAME", func() -> void: war.get_tree().quit())

	var back := _box(Vector3(WIDTH + 0.1, ROW * _rows.size() + 0.32, 0.01), Color(0.1, 0.12, 0.14))
	back.position = Vector3(0, 0.07, -0.02)
	add_child(back)
	var title := _text("MONKEY WAR", 0.0011)
	title.position = Vector3(0, ROW * _rows.size() / 2.0 + 0.1, 0.01)
	add_child(title)
	for i in _rows.size():
		_rows[i].box.position = Vector3(0, _row_y(i), 0)
		_rows[i].text.position = Vector3(0, _row_y(i), 0.012)
	_laser = _box(Vector3(0.004, 0.004, 1), Color(1, 0.95, 0.6))
	_dot = _box(Vector3.ONE * 0.02, Color(1, 0.95, 0.6))
	for n: MeshInstance3D in [_laser, _dot]:
		n.top_level = true
		add_child(n)

func _add(label: Callable, action: Callable) -> void:
	var row := {label = label, action = action, box = _box(Vector3(WIDTH, ROW - 0.015, 0.01), Color.WHITE), text = _text("", 0.0008)}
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

func _row_y(i: int) -> float:
	return ROW * ((_rows.size() - 1) / 2.0 - i)

func toggle() -> void:
	if visible:
		close()
	else:
		open()

func open() -> void:
	var head := war.player.camera.global_transform
	var ahead := -head.basis.z
	ahead.y = 0
	ahead = ahead.normalized() if ahead.length() > 0.01 else Vector3.FORWARD
	var distance := DISTANCE
	var hit := war.ray(head.origin, head.origin + ahead * (DISTANCE + 0.2))
	if hit:     # don't put it inside a wall
		distance = maxf(0.6, head.origin.distance_to(hit.position) - 0.2)
	var at := head.origin + ahead * distance
	# You may be sitting on the ground. Keep the bottom row above it.
	at.y = maxf(at.y, war.ground_at(at) + ROW * _rows.size() / 2.0 + 0.15)
	look_at_from_position(at, at + ahead)
	war.paused = true
	visible = true
	_refresh()

func close() -> void:
	visible = false
	war.paused = false

func _team_size() -> void:
	war.team_size = war.team_size % 5 + 1
	war.fill_teams()

func _gore() -> void:
	war.gore.on = not war.gore.on
	if not war.gore.on:
		war.gore.clear()

func _points() -> void:
	war.points_to_win = POINTS[(POINTS.find(war.points_to_win) + 1) % POINTS.size()]
	war.show_score()

func _refresh() -> void:
	for i in _rows.size():
		_rows[i].text.text = _rows[i].label.call()
		var m: StandardMaterial3D = _rows[i].box.mesh.material
		m.albedo_color = Color(0.3, 0.55, 0.35) if i == _over else Color(0.2, 0.24, 0.28)

## Called every frame while open, with where the right hand points.
func point(from: Vector3, way: Vector3, clicked: bool) -> void:
	var a := to_local(from)
	var b := global_basis.inverse() * way
	var end := from + way * 3.0
	_over = -1
	if b.z < -0.01 and a.z > 0.0:
		var spot := a - b * (a.z / b.z)
		if absf(spot.x) < WIDTH / 2.0:
			var i := roundi((_rows.size() - 1) / 2.0 - spot.y / ROW)
			if i >= 0 and i < _rows.size():
				_over = i
				end = to_global(spot)
	_dot.visible = _over >= 0
	_dot.global_position = end
	var up := Vector3.UP if absf(way.y) < 0.98 else Vector3.BACK
	_laser.global_transform = Transform3D(Basis.looking_at(way, up), (from + end) / 2.0).scaled_local(Vector3(1, 1, from.distance_to(end)))
	if clicked and _over >= 0:
		war.effects.play("click", end, 0.6)
		_rows[_over].action.call()
	_refresh()
