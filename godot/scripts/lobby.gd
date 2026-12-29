class_name Lobby
extends Node3D
## Where you start and where you come back to after a match: a hollow stump with the gamemodes on the wall.
## Push the buttons with your hands. The stump is built by tools/build_lobby.gd.
## With other people you share it, and the host starts the war for everyone.

const AT := Vector3(0, 60, 0)               # high above the map, which is hidden while you're here
const MIRROR := AT + Vector3(3.2, 1.0, 0)
const START := Vector3(0, 0.64, 0.35)
const EDGE := 34.0                          # how far you can wander off
const PLAIN := Color(0.3, 0.25, 0.2)
const LIT := Color(0.85, 0.6, 0.15)
const GO := Color(0.2, 0.62, 0.22)

var war: War
var _buttons: Array[Dictionary] = []        # {node, cap, look, size, action, lit, color, inside, down}
var _apes: Array[Rig] = []
var _cheer := [0.0, 0.0]
var _about: Label3D
var _rank: Label3D
var _hat: Label3D
var _friends: Label3D        # who's here, or how it's going
var _code: Label3D
var _name: Label3D
var _typed := ""
var _clock := 0.0
var _next_press := 0.0
var _data: Dictionary = load("res://assets/Lobby.res").get_meta("lobby")

func _init(w: War) -> void:
	war = w
	position = AT

func _ready() -> void:
	var land := war.land
	_show(_data.timber, land.wood)
	_show(_data.props, null)
	_show(_data.ground, land.grass)
	_show(_data.pictures, land.pictures).custom_aabb = AABB(Vector3(-50, -5, -50), Vector3(100, 40, 100))
	for what: String in _data.solid: _solid(what).add_child(_shape(_data.solid[what], Vector3.ZERO))
	var trunks := _solid("wood")
	for at: Vector3 in _data.trunks:
		var c := CapsuleShape3D.new()
		c.radius = 0.4
		c.height = 6.0
		trunks.add_child(_shape(c, at))
	var glows := MultiMesh.new()
	glows.transform_format = MultiMesh.TRANSFORM_3D
	glows.mesh = QuadMesh.new()
	glows.instance_count = _data.lamps.size()
	for i in glows.instance_count: glows.set_instance_transform(i, Transform3D(Basis.IDENTITY, _data.lamps[i]))
	var shine := MultiMeshInstance3D.new()
	shine.multimesh = glows
	shine.material_override = land.lantern
	add_child(shine)

	# The gamemodes.
	var board := side(0) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -2.955))
	_words("GAMEMODES", board * Vector3(0, 1.58, 0), 0, 0.0025, Color(1, 0.82, 0.35))
	for i in Modes.OPEN.size():
		var mode: int = Modes.OPEN[i]
		_button(board * Transform3D(Basis.IDENTITY, Vector3(-0.52, 1.2 - i * 0.34, 0)), Vector2(0.86, 0.3), Modes.NAMES[mode], PLAIN,
			func() -> void: war.record.settings.mode = mode,
			func() -> bool: return war.record.settings.mode == mode, 0.0022)
	_about = _words("", board * Vector3(0.48, 1.13, 0), 0, 0.00125)
	_button(board * Transform3D(Basis.IDENTITY, Vector3(0, 0.66, 0)), Vector2(1.7, 0.32), "PUSH TO START", GO, begin, func() -> bool: return true, 0.0021,
		func() -> String: return "THE HOST STARTS" if war.net.guest() else "PUSH TO START")
	_words("MOVE: push off the ground\nwith your hands", side(0) * Vector3(0, 0.17, -2.9), 0, 0.0011, Color(0.12, 0.08, 0.05), true)
	for x: float in [-0.45, 0.45]:      # and something to get you in the mood
		var gun := Guns.model("RPG" if x < 0 else "AR")
		gun.transform = side(0) * Transform3D(Basis(Vector3.UP, PI / 2 * signf(x)) * Basis(Vector3.RIGHT, 0.12), Vector3(x * 1.2, 1.9, -3.04)).scaled_local(Vector3.ONE * 1.25)
		add_child(gun)

	# The way out.
	_words("TO THE WAR", side(2) * Vector3(0, 1.88, -3.1), 2, 0.0021, Color(0.12, 0.08, 0.05), true)

	# The teams.
	_words("PICK YOUR TEAM", side(14) * Vector3(0, 1.72, -3.115), 14, 0.0016, Color(1, 0.82, 0.35))
	for t in 2:
		var x := -0.38 if t == 0 else 0.38
		var ape := Rig.new()
		ape.transform = side(14) * Transform3D(Basis(Vector3.UP, PI), Vector3(x, 0.24 + Bot.NECK - 0.1, -2.82))
		ape.wear(t)
		ape.hat(War.HELMETS[t])
		add_child(ape)
		_apes.append(ape)
		_button(side(14) * Transform3D(Basis.IDENTITY, Vector3(x, 0.32, -2.2)), Vector2(0.62, 0.22), War.TEAMS[t], PLAIN, _join.bind(t), func() -> bool: return war.player.team == t, 0.0015)

	# The mirror.
	_words("MIRROR", side(4) * Vector3(0, 1.74, -3.12), 4, 0.0013, Color(1, 0.82, 0.35))
	_button(side(5) * Transform3D(Basis.IDENTITY, Vector3(0, 0.72, -3.19)), Vector2(0.62, 0.24), "NEXT HAT", PLAIN, _next_hat, Callable(), 0.0014)
	_hat = _words("", side(5) * Vector3(0, 0.98, -3.16), 5, 0.0012)

	# Your rank.
	_words("YOU", side(12) * Vector3(0, 1.5, -3.095), 12, 0.002, Color(1, 0.82, 0.35))
	_rank = _words("", side(12) * Vector3(0, 0.92, -3.095), 12, 0.00115)

	_friends_board()
	_code_board()

	var lamp := OmniLight3D.new()       # what the lanterns give the monkeys and the boards
	lamp.position = Vector3(0, 2.3, 0.4)
	lamp.omni_range = 6.5
	lamp.light_color = Color(1, 0.8, 0.55)
	lamp.light_energy = 0.8
	lamp.light_specular = 0.1
	add_child(lamp)

	# A faint sheen, so the mirror looks like glass.
	var pane := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.2, 1.44)
	var sheen := StandardMaterial3D.new()
	sheen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sheen.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sheen.albedo_color = Color(0.8, 0.9, 1.0, 0.07)
	pane.mesh = quad
	pane.material_override = sheen
	pane.transform = side(4) * Transform3D(Basis.IDENTITY, Vector3(0, 0.76, -3.19))
	add_child(pane)

## Making a room, and the ones on your Wi-Fi. Once you're in one: who's there, and the way out.
func _friends_board() -> void:
	const X := 11
	var net := war.net
	var board := side(X) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -3.095))
	_words("PLAY TOGETHER", board * Vector3(0, 1.62, 0), X, 0.0016, Color(1, 0.82, 0.35))
	for i in 2:
		var text: String = ["PLAY ONLINE", "MAKE A ROOM"][i]
		_button(board * Transform3D(Basis.IDENTITY, Vector3(0, 1.43 - i * 0.21, 0)), Vector2(0.94, 0.16), text, GO if i == 0 else PLAIN, net.play_online if i == 0 else net.open_room, func() -> bool: return i == 0, 0.0013,
			func() -> String: return "" if net.on() or net.joining() else text)
	for i in 3:
		_button(board * Transform3D(Basis.IDENTITY, Vector3(0, 1.02 - i * 0.18, 0)), Vector2(0.94, 0.135), "ROOM %d" % (i + 1), PLAIN,
			func() -> void: if i < net.nearby.size(): net.join_room(net.nearby[i]), Callable(), 0.0009,
			func() -> String:
				if net.on() or net.joining() or i >= net.nearby.size(): return ""
				var r: Dictionary = net.nearby[i]
				return "%s'S ROOM   %d/%d%s" % [r.name, r.count, Net.MOST, "   AT WAR" if r.playing else ""])
	_friends = _words("", board * Vector3(0, 0.95, 0), X, 0.0009)
	_friends.autowrap_mode = TextServer.AUTOWRAP_WORD
	_friends.width = 0.96 / _friends.pixel_size
	_button(board * Transform3D(Basis.IDENTITY, Vector3(0, 0.43, 0)), Vector2(0.94, 0.16), "LEAVE ROOM", PLAIN, func() -> void: net.leave(), Callable(), 0.0012,
		func() -> String: return "LEAVE ROOM" if net.on() else "STOP" if net.joining() else "")

## Typing in the code of someone's room, and what you're called.
func _code_board() -> void:
	const X := 10
	var net := war.net
	var board := side(X) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -3.095))
	_code = _words("", board * Vector3(0, 1.57, 0), X, 0.0015, Color(1, 0.82, 0.35))
	for i in 12:
		var key: String = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "DEL", "0", "JOIN"][i]
		_button(board * Transform3D(Basis.IDENTITY, Vector3((i % 3 - 1) * 0.32, 1.35 - i / 3 * 0.19, 0)), Vector2(0.25, 0.13), key, GO if key == "JOIN" else PLAIN, _key.bind(key), Callable(), 0.0012,
			func() -> String: return "" if net.on() or net.joining() else key)
	_name = _words("", board * Vector3(0, 0.6, 0), X, 0.0012)
	_button(board * Transform3D(Basis.IDENTITY, Vector3(0, 0.44, 0)), Vector2(0.7, 0.15), "NEXT NAME", PLAIN, net.next_name, Callable(), 0.0011)

func _key(key: String) -> void:
	if key == "DEL": _typed = _typed.left(-1)
	elif key == "JOIN":
		war.net.join_code(_typed)
		_typed = ""
	elif _typed.length() < 6: _typed += key

## A wall's own space: its -z points out through the wall. There are sixteen, clockwise from straight ahead.
static func side(i: float) -> Transform3D: return Transform3D(Basis(Vector3.UP, -TAU * i / 16.0), Vector3.ZERO)

func _show(mesh: Mesh, m: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = m
	add_child(node)
	return node

func _solid(what: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.set_meta("what", what)
	add_child(body)
	return body

func _shape(shape: Shape3D, at: Vector3) -> CollisionShape3D:
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = at
	return node

func _words(text: String, at: Vector3, wall: float, size: float, color := Color(0.93, 0.9, 0.82), shaded := false) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 72
	label.pixel_size = size
	label.outline_size = 0
	label.modulate = color
	label.shaded = shaded
	label.transform = Transform3D(side(wall).basis, at)
	add_child(label)
	return label

## "words" can say something else as things change, or nothing to hide it.
func _button(spot: Transform3D, size: Vector2, text: String, color: Color, action: Callable, lit := Callable(), letters := 0.0011, words := Callable()) -> void:
	var node := Node3D.new()
	node.transform = spot
	add_child(node)
	var cap := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y, 0.05)
	var look := StandardMaterial3D.new()
	look.roughness = 0.6
	look.emission_enabled = true
	box.material = look
	cap.mesh = box
	node.add_child(cap)
	var rim := MeshInstance3D.new()
	var plate := BoxMesh.new()
	plate.size = Vector3(size.x + 0.05, size.y + 0.05, 0.02)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.045, 0.04)
	plate.material = dark
	rim.mesh = plate
	node.add_child(rim)
	var label := Label3D.new()
	label.text = text
	label.font_size = 72
	label.pixel_size = letters
	label.outline_size = 14
	label.outline_modulate = Color(0.06, 0.05, 0.04)
	label.position.z = 0.027
	cap.add_child(label)
	_buttons.append({node = node, cap = cap, look = look, size = size, action = action, lit = lit, color = color, inside = [true, true], down = 0.0, text = text, label = label, words = words})

# --- What the buttons do

## Off to the trenches.
func begin() -> void:
	if war.net.guest():
		war.tell("ONLY THE HOST CAN START", Color(1, 0.75, 0.4))
		return
	if not Modes.OPEN.has(war.record.settings.mode): war.record.settings.mode = Modes.OPEN[0]
	war.record.write()
	war.set_mode(war.record.settings.mode)

func _join(t: int) -> void:
	_cheer[t] = 1.4
	war.effects.play("hoot", _apes[t].global_position, 0.7)
	if war.player.team != t: war.change_team()

func _next_hat() -> void:
	war.player.next_hat()

# --- Every frame you're here

func open() -> void:
	visible = true
	for b in _buttons: b.inside = [true, true]      # a hand that's already there doesn't count as a push
	_write()

func tick(dt: float) -> void:
	_clock += dt
	var p := war.player
	for b in _buttons:
		if b.words.is_valid():
			var now_: String = b.words.call()
			b.node.visible = now_ != ""
			if b.label.text != now_: b.label.text = now_
			if now_ == "":
				b.inside = [true, true]
				continue
		var into: Transform3D = b.node.global_transform.affine_inverse()
		var deep := 0.0
		for i in 2:
			var at: Vector3 = into * p.hands[i].ball
			var over: bool = absf(at.x) < b.size.x / 2.0 + 0.03 and absf(at.y) < b.size.y / 2.0 + 0.03 and at.z > -0.15
			if over: deep = maxf(deep, clampf((0.12 - at.z) / 0.05, 0.0, 1.0))
			if over and at.z < 0.09:
				if not b.inside[i] and _clock > _next_press:
					b.inside[i] = true
					_next_press = _clock + 0.35
					b.down = 1.0
					war.effects.play("ui_click", b.node.global_position, 0.9)
					p._buzz(i, 0.7, 0.05)
					b.action.call()
					if not war.in_lobby: return
				b.inside[i] = true
			elif not over or at.z > 0.13:
				b.inside[i] = false
		b.down = maxf(deep, move_toward(b.down, 0.0, dt * 5.0))
		b.cap.position.z = 0.03 - 0.02 * b.down
		var on: bool = b.lit.is_valid() and b.lit.call()
		var color: Color = b.color if b.color == GO else LIT if on else b.color
		b.look.albedo_color = color
		b.look.emission = color * (0.25 + 0.15 * sin(_clock * 3.5) if b.color == GO else 0.3 if on else 0.05)

	for t in 2:
		var ape := _apes[t]
		_cheer[t] = move_toward(_cheer[t], 0.0, dt)
		var way := (ape.global_basis.inverse() * (p.head_at() - ape.global_position - Vector3.UP * 0.1)).normalized()
		way.z = minf(way.z, -0.45)
		ape.turn_head(Basis.looking_at(way))
		var up := smoothstep(0.0, 0.3, _cheer[t])
		var breath := sin(_clock * 2.0 + t * 2.0) * 0.01
		for hand: String in ["L", "R"]:
			var x := -1.0 if hand == "L" else 1.0
			var down := Vector3(x * 0.26, -Bot.NECK + 0.16 + breath, -0.2)
			var high := Vector3(x * 0.3, 0.42 + 0.08 * sin(_clock * 16.0 + x), -0.12)
			ape.reach(hand, down.lerp(high, up), Vector3(0, -0.15, -1).lerp(Vector3.UP, up), Vector3.UP.lerp(Vector3(0, 0, 1), up))
	_write()

	# Out through the door, or lost in the woods.
	var at := p.head_at() - AT
	var door := side(2).affine_inverse() * at
	if absf(door.x) < 0.75 and door.y < 1.6 and door.z < -4.3 and door.z > -7.0:
		if war.net.guest(): p.rest()
		begin()
	elif Vector2(at.x, at.z).length() > EDGE or at.y < -8.0:
		p.rest()

func _write() -> void:
	var r := war.record
	var net := war.net
	if net.on():
		var lines := PackedStringArray()
		for s in net.people(): lines.append("%s  %s%s" % [War.TEAMS[s.team], war.player_name() if s == war.player else s.title, "  (you)" if s == war.player else ""])
		_friends.text = "\n".join(lines) + ("\n" + net.words if net.words != "" else "")
		_friends.position.y = 1.0
		_code.position.y = 1.2
		_code.text = ("ROOM CODE\n" + net.code + ("\n\nor they press\nPLAY ONLINE" if net.public else "\n\nfriends type\nthis to join") if net.code != "" else "ROOM OPEN") if net.hosting() else "YOU'RE IN\n\nthe host starts\nthe war"
	else:
		_friends.text = net.words.replace("\n", " ") if net.words != "" else "looking for rooms\non your Wi-Fi..." if net.nearby.is_empty() else ""
		_friends.position.y = 1.1 if net.joining() else 0.85 if net.nearby.is_empty() else 0.5       # out of the way of the rooms
		_code.position.y = 1.57
		_code.text = "" if net.joining() else _typed + "_" if _typed != "" else "TYPE A CODE"
	_name.text = "you are " + war.player_name()
	_about.text = "black monkeys\nvs white monkeys\n%d v %d, first to %d" % [war.team_size, war.team_size, war.points_to_win]
	_hat.text = Record.HATS.get(r.settings.hat, "NO HAT")
	_rank.text = "%s\n\nkills   %d\nheadshots   %d\nbest streak   %d\nwins   %d of %d" % [r.rank_line().replace("   ", "\n"), r.totals.kills, r.totals.heads, r.totals.best_streak, r.totals.wins, r.totals.matches]
