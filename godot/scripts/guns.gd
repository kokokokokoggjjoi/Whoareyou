class_name Guns
## The three guns' numbers. Positions are from the hand holding the gun, with the barrel along -z.

enum { PISTOL, AR, RPG }

# seat: where the magazine goes in. slide/pull: the part you rack, and how far. fore: where the other hand can steady it.
const STATS := [
	{name = "PISTOL", model = "Pistol", damage = 28.0, head = 2.0, gap = 0.16, auto = false, mag = 12, bot_reload = 1.8, spread = 0.5, rocket = 0.0, blast = 0.0, bot_range = 17.0,
		muzzle = Vector3(0, 0.045, -0.16), seat = Vector3(0, -0.036, 0.012), slide = Vector3(0, 0.055, 0.03), pull = 0.045, fore = Vector3.INF, port = Vector3(0.02, 0.055, -0.045)},
	{name = "AR", model = "AR", damage = 15.0, head = 2.0, gap = 0.095, auto = true, mag = 30, bot_reload = 2.4, spread = 1.4, rocket = 0.0, blast = 0.0, bot_range = 24.0,
		muzzle = Vector3(0, 0.066, -0.62), seat = Vector3(0, -0.055, -0.13), slide = Vector3(0, 0.085, 0.1), pull = 0.08, fore = Vector3(0, 0.03, -0.3), port = Vector3(0.025, 0.068, -0.09)},
	{name = "RPG", model = "RPG", damage = 130.0, head = 1.0, gap = 0.5, auto = false, mag = 1, bot_reload = 4.0, spread = 0.0, rocket = 22.0, blast = 4.0, bot_range = 26.0,
		muzzle = Vector3(0, 0.09, -0.78), seat = Vector3(0, 0.09, -0.5), slide = Vector3.INF, pull = 0.0, fore = Vector3(0, 0.05, -0.2), port = Vector3.INF},
]
const RANGE := 80.0
const NONE := -1

static func part(kind: int, which := "") -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = load("res://assets/%s%s.res" % [STATS[kind].model, which])
	return node
