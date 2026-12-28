class_name Guns
## The weapons' numbers. Positions are from the hand holding it, with the barrel along -z.

enum { PISTOL, AR, RPG, SMG, SHOTGUN, SNIPER, SHOVEL, MG }

# seat: where ammunition goes in. slide/pull: the part you rack, and how far. fore: where the other hand can steady it.
# feed: "mag" (swap magazines), "shells" (push them in one by one) or "rocket". manual: must be worked after every shot.
# kick: degrees the barrel jumps. steady: how much of that is left when held with two hands.
const BASE := {name = "", model = "", sound = "pistol", damage = 0.0, head = 2.0, gap = 0.2, auto = false, mag = 1, feed = "mag", manual = false, pellets = 1, bot_reload = 2.0,
	spread = 0.5, rocket = 0.0, blast = 0.0, reach = 80.0, bot_range = 20.0, kick = 1.0, steady = 0.4, flash = 1.0, scope = Vector3.INF, melee = 0.0,
	muzzle = Vector3(0, 0, -0.3), seat = Vector3.INF, slide = Vector3.INF, pull = 0.0, fore = Vector3.INF, port = Vector3.INF, slide_sound = "slide"}
static var STATS: Array[Dictionary] = [
	_with({name = "PISTOL", model = "Pistol", damage = 30.0, gap = 0.15, mag = 12, bot_reload = 1.8, spread = 0.4, bot_range = 17.0, kick = 2.6, flash = 0.7,
		muzzle = Vector3(0, 0.045, -0.16), seat = Vector3(0, -0.036, 0.012), slide = Vector3(0, 0.055, 0.03), pull = 0.045, port = Vector3(0.02, 0.055, -0.045)}),
	_with({name = "AR", model = "AR", sound = "ar", damage = 18.0, gap = 0.095, auto = true, mag = 30, bot_reload = 2.4, spread = 1.1, bot_range = 24.0, kick = 1.1,
		muzzle = Vector3(0, 0.066, -0.62), seat = Vector3(0, -0.055, -0.13), slide = Vector3(0, 0.085, 0.1), pull = 0.08, fore = Vector3(0, 0.03, -0.3), port = Vector3(0.025, 0.068, -0.09)}),
	_with({name = "RPG", model = "RPG", sound = "rpg", damage = 140.0, head = 1.0, gap = 0.5, feed = "rocket", bot_reload = 4.5, spread = 0.0, rocket = 24.0, blast = 4.2, bot_range = 26.0, kick = 5.0, flash = 1.8,
		muzzle = Vector3(0, 0.09, -0.78), seat = Vector3(0, 0.09, -0.5), fore = Vector3(0, 0.05, -0.2)}),
	_with({name = "SMG", model = "SMG", sound = "smg", damage = 12.0, gap = 0.065, auto = true, mag = 40, bot_reload = 2.2, spread = 2.0, bot_range = 14.0, kick = 0.75, flash = 0.75,
		muzzle = Vector3(0, 0.045, -0.48), seat = Vector3(0, -0.045, -0.14), slide = Vector3(0.026, 0.045, 0.0), pull = 0.07, fore = Vector3(0, -0.02, -0.235), port = Vector3(0.02, 0.045, -0.09)}),
	_with({name = "SHOTGUN", model = "Shotgun", sound = "shotgun", damage = 14.0, head = 1.5, gap = 0.3, mag = 6, feed = "shells", manual = true, pellets = 9, bot_reload = 3.0, spread = 3.4, reach = 32.0, bot_range = 9.0, kick = 6.0, flash = 1.5,
		muzzle = Vector3(0, 0.06, -0.66), seat = Vector3(0, -0.01, -0.1), slide = Vector3(0, 0.026, -0.34), pull = 0.09, fore = Vector3(0, 0.026, -0.34), port = Vector3(0.02, 0.05, -0.075), slide_sound = "pump"}),
	_with({name = "SNIPER", model = "Sniper", sound = "sniper", damage = 95.0, gap = 0.4, mag = 5, manual = true, bot_reload = 3.0, spread = 0.05, reach = 140.0, bot_range = 45.0, kick = 5.0, flash = 1.4,
		muzzle = Vector3(0, 0.055, -0.81), seat = Vector3(0, -0.02, -0.1), slide = Vector3(0.06, 0.04, 0.012), pull = 0.085, fore = Vector3(0, 0.0, -0.35), port = Vector3(0.02, 0.063, -0.05), scope = Vector3(0, 0.115, 0.134)}),
	_with({name = "SHOVEL", model = "Shovel", melee = 90.0, mag = 0, feed = "", muzzle = Vector3(0, 0, -0.55)}),
	_with({name = "MACHINE GUN", model = "MG", sound = "mg", damage = 20.0, gap = 0.085, auto = true, mag = 0, feed = "", spread = 1.0, reach = 110.0, bot_range = 45.0, kick = 0.5, flash = 1.3,
		muzzle = Vector3(0, 0.02, -0.78), port = Vector3(0, -0.08, 0.05)}),
]
const NONE := -1

static func _with(what: Dictionary) -> Dictionary:
	return what.merged(BASE)

static func part(kind: int, which := "") -> MeshInstance3D:
	return model("%s%s" % [STATS[kind].model, which])

static func model(name_: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = load("res://assets/%s.res" % name_)
	return node
