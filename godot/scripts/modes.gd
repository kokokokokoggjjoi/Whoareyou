class_name Modes
extends Node3D
## The ways to play. The lobby offers the ones in OPEN: only war for now.
## BATTLE: first team to so many kills. FLAGS: hold flags to score. STAND: your squad against wave after wave.

enum { BATTLE, FLAGS, STAND }
const NAMES := ["WAR", "CAPTURE THE FLAGS", "LAST STAND"]
const OPEN := [BATTLE]     # add FLAGS or STAND here to put them on the lobby's board
const NEAR := 3.2           # how close to a flag counts
const TAKES := 5.0          # seconds for one monkey to take a flag
const PAYS := 3.0           # seconds between points from a flag
const LIVES := 3
const REST := 12.0
const PLACES := ["BLACK TRENCH", "THE TANK", "WHITE TRENCH"]
const COLORS := [Color(0.07, 0.07, 0.08), Color(0.93, 0.92, 0.88), Color(0.45, 0.43, 0.38)]

const CLOTH := "shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform vec4 color : source_color;
uniform vec4 mark : source_color;
void vertex() {
	float k = UV.x;
	VERTEX.z += sin(UV.x * 7.0 - TIME * 5.0 + UV.y) * 0.09 * k;
	VERTEX.y += sin(UV.x * 5.0 - TIME * 3.7) * 0.03 * k - k * k * 0.07;
}
void fragment() {
	vec2 p = (UV - vec2(0.5)) * vec2(1.6, 1.0);
	// A banana: the part of one circle that another doesn't cover.
	float a = length(p - vec2(0.0, -0.06)) - 0.3;
	float b = length(p - vec2(0.0, -0.2)) - 0.31;
	ALBEDO = mix(color.rgb, mark.rgb, step(a, 0.0) * step(0.0, b));
	ALBEDO *= 0.8 + 0.2 * sin(UV.x * 7.0 - TIME * 5.0 + UV.y + 1.2);
	ROUGHNESS = 1.0;
}"

var war: War
var which := BATTLE
var flags: Array[Dictionary] = []       # {node, cloth, at, owner, hold} hold runs from -1 (black) to 1 (white)
var wave := 0
var lives := LIVES
var left := 0               # attackers still to come
var _next_wave := 0.0
var _pays := 0.0
var _resting := false

func _init(w: War) -> void:
	war = w

func _ready() -> void:
	for t in 2: _pole(war.land.trenches.homes[t], t)
	for i in 3:
		var f := _pole(war.land.trenches.flags[i], 2)
		f.goal = war.land.trenches.goals[i]
		flags.append(f)

func _pole(at: Vector3, owner_: int) -> Dictionary:
	var node := Node3D.new()
	node.position = at
	add_child(node)
	var pole := MeshInstance3D.new()
	var stick := CylinderMesh.new()
	stick.top_radius = 0.025
	stick.bottom_radius = 0.035
	stick.height = 3.4
	stick.radial_segments = 8
	stick.rings = 0
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.2, 0.12)
	stick.material = wood
	pole.mesh = stick
	pole.position.y = 1.6
	node.add_child(pole)
	var cloth := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.orientation = PlaneMesh.FACE_Z
	sheet.size = Vector2(1.25, 0.8)
	sheet.subdivide_width = 10
	sheet.subdivide_depth = 2
	cloth.mesh = sheet
	var look := ShaderMaterial.new()
	look.shader = Shader.new()
	look.shader.code = CLOTH
	cloth.material_override = look
	cloth.position = Vector3(0.64, 2.8, 0)
	node.add_child(cloth)
	var f := {node = node, cloth = cloth, at = at, owner = owner_, hold = 0.0, goal = at}
	_dye(f)
	return f

func _dye(f: Dictionary) -> void:
	var look: ShaderMaterial = f.cloth.material_override
	look.set_shader_parameter("color", COLORS[f.owner])
	look.set_shader_parameter("mark", Color(0.95, 0.75, 0.12) if f.owner < 2 else Color(0.3, 0.28, 0.25))

func start(mode: int) -> void:
	which = mode
	wave = 0
	lives = LIVES
	left = 0
	_resting = true
	_next_wave = war.now + 6.0
	_pays = war.now + PAYS
	for i in 3:
		flags[i].owner = [0, 2, 1][i]
		flags[i].hold = [-1.0, 0.0, 1.0][i]
		flags[i].node.visible = which == FLAGS
		_dye(flags[i])

func goal() -> int: return war.points_to_win * (4 if which == FLAGS else 1)

func score_line() -> String:
	if which == STAND:
		return "WAVE %d   LIVES %d" % [maxi(wave, 1), maxi(lives, 0)]
	return "BLACK %d  -  %d WHITE" % [war.scores[0], war.scores[1]]

## Called when someone dies.
func died(victim: Soldier, by: Soldier) -> void:
	match which:
		BATTLE:
			war.add_point(by.team)
		STAND:
			if victim == war.player:
				lives -= 1
				war.show_score()
				if lives <= 0:
					war.finish(-1, "OVERRUN ON WAVE %d" % wave)

## Whether a dead bot may come back yet.
func may_return(b: Bot) -> bool:
	if which != STAND:
		return true
	if b.team == war.player.team:
		return _resting
	if _resting or left <= 0:
		return false
	left -= 1
	return true

## Somewhere this bot should go, or INF for the usual fight.
func errand(b: Bot) -> Vector3:
	if which != FLAGS:
		return Vector3.INF
	var best := INF
	var out := Vector3.INF
	for i in 3:
		var f := flags[i]
		var ours: bool = f.owner == b.team
		if ours and absf(f.hold) > 0.95:
			continue
		var others := 0
		for s in war.soldiers:
			if s is Bot and s != b and s.team == b.team and s.alive() and s.errand.distance_to(f.goal) < 2.0: others += 1
		var d: float = b.global_position.distance_to(f.goal) + others * 14.0
		if d < best:
			best = d
			out = f.goal
	return out

func tick(dt: float) -> void:
	if which == FLAGS: _hold_flags(dt)
	elif which == STAND: _waves()

func _hold_flags(dt: float) -> void:
	for i in 3:
		var f := flags[i]
		var push := 0
		for s in war.soldiers:
			var away: Vector3 = s.head_at() - f.goal
			if s.alive() and Vector2(away.x, away.z).length() < NEAR and absf(away.y) < 3.0: push += -1 if s.team == 0 else 1
		if push != 0:
			f.hold = clampf(f.hold + clampi(push, -3, 3) * dt / TAKES, -1.0, 1.0)
		elif f.owner < 2:      # left alone, it settles back
			f.hold = move_toward(f.hold, -1.0 if f.owner == 0 else 1.0, dt / TAKES * 0.5)
		var now_: int = 0 if f.hold <= -0.999 else 1 if f.hold >= 0.999 else 2
		if f.owner < 2 and (f.hold > 0.0) != (f.owner == 1):
			if f.owner == war.player.team: war.tell("LOST " + PLACES[i], Color(1, 0.5, 0.4), "lost")
			f.owner = 2
			_dye(f)
		if now_ < 2 and f.owner != now_:
			f.owner = now_
			_dye(f)
			if now_ == war.player.team:
				war.tell("TOOK " + PLACES[i], Color(0.6, 1, 0.6), "capture")
				if war.player.alive() and war.player.head_at().distance_to(f.goal) < NEAR + 1.0:
					war.record.totals.captures += 1
					war.reward(150, "FLAG TAKEN")
		f.cloth.position.y = lerpf(f.cloth.position.y, 0.9 + 1.9 * absf(f.hold), 1.0 - exp(-5.0 * dt))
	if war.now > _pays:
		_pays += PAYS
		for f in flags:
			if f.owner < 2 and war.playing: war.add_point(f.owner)

func _waves() -> void:
	var foes := war.soldiers.filter(func(s: Soldier) -> bool: return s is Bot and s.team != war.player.team)
	if _resting:
		if war.now < _next_wave:
			return
		_resting = false
		wave += 1
		left = 3 + wave * 2
		war.record.totals.best_wave = maxi(war.record.totals.best_wave, wave)
		war.show_score()
		war.tell("WAVE %d" % wave, Color(1, 0.85, 0.4), "whistle")
		for i in foes.size():     # more of them at a time as it goes on
			foes[i].benched = i >= 2 + wave
			foes[i].died_at = war.now - 100.0 + i * 0.7
	elif left <= 0 and foes.all(func(b: Bot) -> bool: return not b.alive()):
		_resting = true
		_next_wave = war.now + REST
		war.reward(50 * wave, "WAVE %d HELD" % wave)
		war.sounds.tell("bugle_start", 0.5)
		war.player.resupply(wave % 2 == 0)
