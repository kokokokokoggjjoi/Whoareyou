extends SceneTree
## Builds the models of guns, grenades and hats: godot --headless --path . --script tools/build_guns.gd
## The hand is at the origin, inside the grip, and the barrel points along -z.
## Parts that move while reloading (slides, magazines, the rocket) are separate models.

const Shaper := preload("res://tools/shaper.gd")
const STEEL := Color(0.24, 0.25, 0.27)
const DARK := Color(0.13, 0.13, 0.14)
const BLACK := Color(0.05, 0.05, 0.055)
const POLYMER := Color(0.17, 0.17, 0.16)
const TAN := Color(0.45, 0.38, 0.28)
const WOOD := Color(0.42, 0.24, 0.12)
const OLIVE := Color(0.27, 0.31, 0.18)
const BRASS := Color(0.8, 0.6, 0.25)
const WHITE := Color(0.95, 0.95, 0.9)
const RED := Color(0.9, 0.12, 0.08)

func P(a: Array) -> Array:
	var out := []
	for i in range(0, a.size(), 2): out.append(Vector2(a[i], a[i + 1]))
	return out

func guard(s: Shaper, f0: float, f1: float, top: float, bottom: float, color: Color) -> void:
	s.plate(P([f0, bottom, f1 - 0.008, bottom, f1, bottom + 0.008, f1, top, f1 - 0.005, top, f1 - 0.005, bottom + 0.01, f1 - 0.011, bottom + 0.005, f0, bottom + 0.005]), 0.012, color, 0.001)

func _init() -> void:
	pistol(); ar(); rpg(); smg(); shotgun(); sniper(); machine_gun(); things(); hats()
	quit()

func pistol() -> void:
	var s := Shaper.new()
	# Frame and raked grip.
	s.plate(P([-0.036, 0.028, -0.044, 0.02, -0.034, 0.008, -0.030, -0.004, -0.046, -0.076, 0.004, -0.082, 0.018, -0.012, 0.024, 0.004, 0.062, 0.008, 0.132, 0.01, 0.136, 0.028]), 0.026, POLYMER, 0.004)
	for x: float in [-0.0145, 0.0145]:      # grip panels with ridges
		s.plate(P([-0.03, -0.008, -0.043, -0.07, -0.004, -0.074, 0.01, -0.012]), 0.003, DARK, 0.001, x)
		for i in 7:
			var y := -0.017 - i * 0.008
			s.plate(P([-0.031 + y * 0.18, y, 0.007 + y * 0.2, y - 0.001, 0.007 + y * 0.2, y - 0.004, -0.031 + y * 0.18, y - 0.003]), 0.0035, POLYMER.lightened(0.08), 0.0005, x * 1.08)
	guard(s, 0.018, 0.066, 0.01, -0.024, POLYMER)
	s.plate(P([0.032, 0.008, 0.04, 0.008, 0.043, -0.006, 0.039, -0.016, 0.035, -0.015, 0.037, -0.005]), 0.007, STEEL, 0.001)
	s.box(Vector3(0, 0.006, -0.108), Vector3(0.02, 0.006, 0.04), DARK)      # light rail
	for i in 3: s.box(Vector3(0, 0.002, -0.096 - i * 0.012), Vector3(0.02, 0.004, 0.005), POLYMER)
	s.box(Vector3(-0.0145, 0.022, -0.02), Vector3(0.004, 0.006, 0.026), STEEL)      # slide stop
	s.spin([Vector2(0.03, 0.0), Vector2(0.03, 0.0085), Vector2(0.148, 0.0085), Vector2(0.148, 0.0055), Vector2(0.11, 0.005)], 0.045, STEEL.lightened(0.15))
	s.spin([Vector2(0.05, 0.004), Vector2(0.139, 0.004), Vector2(0.139, 0.0)], 0.031, STEEL)     # guide rod
	s.done("res://assets/Pistol.res", 0.42)

	s = Shaper.new()
	s.plate(P([-0.046, 0.029, -0.046, 0.052, -0.04, 0.063, 0.138, 0.063, 0.144, 0.056, 0.144, 0.029]), 0.027, STEEL, 0.004)
	for x: float in [-0.0137, 0.0137]:
		for i in 6: s.box(Vector3(x, 0.046, 0.038 - i * 0.0062), Vector3(0.0015, 0.026, 0.003), DARK, 0.0003)
		for i in 4: s.box(Vector3(x, 0.046, -0.112 - i * 0.0062), Vector3(0.0015, 0.024, 0.003), DARK, 0.0003)
	s.box(Vector3(0.0085, 0.057, -0.045), Vector3(0.012, 0.0135, 0.036), BLACK, 0.001)     # ejection port
	s.box(Vector3(0.0095, 0.056, -0.045), Vector3(0.0105, 0.009, 0.03), BRASS.darkened(0.3), 0.001)
	s.box(Vector3(0, 0.046, -0.1443), Vector3(0.018, 0.02, 0.0012), BLACK, 0.0003)
	for x: float in [-0.007, 0.007]:       # sights with white dots
		s.box(Vector3(x, 0.0665, 0.036), Vector3(0.007, 0.008, 0.009), DARK, 0.001)
		s.box(Vector3(x, 0.0672, 0.0409), Vector3(0.0026, 0.0026, 0.001), WHITE, 0.0002)
	s.box(Vector3(0, 0.0665, -0.132), Vector3(0.0035, 0.008, 0.009), DARK, 0.0005)
	s.box(Vector3(0, 0.0685, -0.1272), Vector3(0.0026, 0.0026, 0.001), WHITE, 0.0002)
	s.plate(P([-0.046, 0.034, -0.053, 0.042, -0.055, 0.05, -0.05, 0.051, -0.046, 0.045]), 0.007, DARK, 0.001)     # hammer
	s.done("res://assets/Pistol_Slide.res", 0.35)

	s = Shaper.new()       # its middle is where a hand holds it
	s.plate(P([-0.018, 0.045, -0.024, -0.04, 0.01, -0.043, 0.017, 0.04]), 0.018, STEEL, 0.002)
	s.box(Vector3(0, -0.046, 0.007), Vector3(0.026, 0.009, 0.05), DARK)
	s.spin([Vector2(-0.012, 0.0), Vector2(-0.012, 0.005), Vector2(0.008, 0.005), Vector2(0.016, 0.0)], 0.046, BRASS, 8)
	for i in 4: s.box(Vector3(0.0092, 0.022 - i * 0.014, 0.004), Vector3(0.001, 0.004, 0.004), BRASS, 0.0002)
	s.done("res://assets/Pistol_Mag.res", 0.4)

func ar() -> void:
	var s := Shaper.new()
	s.plate(P([-0.028, 0.012, -0.018, -0.02, -0.036, -0.088, 0.004, -0.096, 0.02, -0.03, 0.026, 0.006]), 0.028, POLYMER, 0.005)     # pistol grip
	for i in 5: s.box(Vector3(0, -0.028 - i * 0.012, 0.0265 + i * 0.0025 - 0.004), Vector3(0.022, 0.004, 0.006), DARK, 0.001)
	s.plate(P([-0.075, 0.018, -0.075, 0.05, 0.176, 0.05, 0.176, 0.008, 0.166, -0.028, 0.094, -0.022, 0.09, 0.006, -0.03, 0.008]), 0.032, DARK, 0.003)     # lower, with magazine well
	s.plate(P([-0.08, 0.05, -0.08, 0.082, -0.06, 0.088, 0.18, 0.088, 0.18, 0.05]), 0.036, STEEL.darkened(0.15), 0.004)      # upper
	s.box(Vector3(0.0165, 0.068, -0.09), Vector3(0.005, 0.017, 0.056), BLACK, 0.001)        # ejection port and its cover
	s.box(Vector3(0.0165, 0.068, -0.09), Vector3(0.0056, 0.011, 0.05), STEEL.lightened(0.2), 0.001)
	s.box(Vector3(0.02, 0.056, -0.09), Vector3(0.003, 0.004, 0.058), DARK)
	s.plate(P([0.052, 0.088, 0.03, 0.074, 0.032, 0.066, 0.056, 0.072]), 0.044, DARK, 0.002)     # brass deflector and forward assist
	guard(s, 0.018, 0.09, 0.008, -0.03, DARK)
	s.plate(P([0.046, 0.008, 0.054, 0.008, 0.058, -0.008, 0.053, -0.02, 0.049, -0.019, 0.052, -0.007]), 0.008, STEEL, 0.001)
	for x: float in [-0.0175, 0.0175]:
		s.box(Vector3(x, 0.03, -0.12), Vector3(0.003, 0.008, 0.008), STEEL)       # pins and release
		s.box(Vector3(x, 0.03, 0.05), Vector3(0.003, 0.007, 0.007), STEEL)
		s.box(Vector3(x, 0.034, -0.012), Vector3(0.004, 0.005, 0.016), STEEL)
	# Collapsible stock on a buffer tube.
	s.spin([Vector2(-0.24, 0.0), Vector2(-0.24, 0.0145), Vector2(-0.075, 0.0145), Vector2(-0.07, 0.019), Vector2(-0.062, 0.019)], 0.062, DARK)
	s.plate(P([-0.29, 0.082, -0.285, -0.036, -0.27, -0.038, -0.235, 0.018, -0.15, 0.036, -0.15, 0.078, -0.17, 0.084]), 0.034, POLYMER, 0.005)
	s.plate(P([-0.297, 0.084, -0.297, -0.038, -0.288, -0.038, -0.288, 0.084]), 0.036, BLACK, 0.002)
	s.plate(P([-0.265, 0.02, -0.26, -0.012, -0.236, 0.02, -0.18, 0.038, -0.2, 0.042]), 0.0345, DARK, 0.001)
	# Handguard: eight sides, vents and a full-length top rail.
	s.spin([Vector2(0.18, 0.02), Vector2(0.18, 0.027), Vector2(0.44, 0.027), Vector2(0.445, 0.024), Vector2(0.445, 0.012)], 0.066, TAN, 8)
	for i in 6:
		for x: float in [-0.0252, 0.0252]: s.box(Vector3(x, 0.066, -0.215 - i * 0.038), Vector3(0.003, 0.01, 0.024), BLACK, 0.001)
		s.box(Vector3(0, 0.0412, -0.215 - i * 0.038), Vector3(0.01, 0.003, 0.024), BLACK, 0.001)
	s.box(Vector3(0, 0.0905, -0.18), Vector3(0.018, 0.005, 0.52), DARK)
	for i in 34: s.box(Vector3(0, 0.0945, 0.072 - i * 0.015), Vector3(0.021, 0.0045, 0.008), DARK, 0.0007)
	# Barrel, gas block, front sight and flash hider.
	s.spin([Vector2(0.44, 0.0095), Vector2(0.53, 0.0095), Vector2(0.53, 0.0075), Vector2(0.556, 0.0075), Vector2(0.556, 0.0125), Vector2(0.6, 0.0125), Vector2(0.6, 0.006), Vector2(0.56, 0.005)], 0.066, STEEL)
	for a in 5:
		var d := Vector2.from_angle(PI * a / 4.0)
		s.box(Vector3(d.x * 0.0115, 0.066 + d.y * 0.0115, -0.578), Vector3(0.0035, 0.0035, 0.028), BLACK, 0.0005)
	s.plate(P([0.45, 0.074, 0.462, 0.118, 0.47, 0.118, 0.484, 0.074]), 0.012, DARK, 0.002)
	s.box(Vector3(0, 0.122, -0.466), Vector3(0.003, 0.01, 0.003), WHITE, 0.0003)
	# Red-dot sight.
	s.box(Vector3(0, 0.1, -0.05), Vector3(0.026, 0.012, 0.06), DARK)
	for x: float in [-0.0165, 0.0165]: s.box(Vector3(x, 0.124, -0.055), Vector3(0.004, 0.038, 0.03), DARK)
	s.box(Vector3(0, 0.1445, -0.055), Vector3(0.037, 0.004, 0.03), DARK)
	s.box(Vector3(0, 0.125, -0.0705), Vector3(0.0026, 0.0026, 0.0008), RED, 0.0002)
	s.spin([Vector2(0.03, 0.0), Vector2(0.03, 0.007), Vector2(0.05, 0.007), Vector2(0.05, 0.0)], 0.104, STEEL, 10, 0.019)
	s.done("res://assets/AR.res", 0.45)

	s = Shaper.new()       # charging handle
	s.box(Vector3(0, 0.0835, 0.05), Vector3(0.012, 0.007, 0.07), STEEL)
	s.plate(P([-0.094, 0.079, -0.094, 0.088, -0.08, 0.088, -0.08, 0.079]), 0.052, STEEL.lightened(0.08), 0.002)
	for x: float in [-0.022, 0.022]: s.box(Vector3(x, 0.0835, 0.0945), Vector3(0.009, 0.007, 0.004), DARK, 0.001)
	s.done("res://assets/AR_Slide.res", 0.4)

	s = Shaper.new()       # curved magazine
	s.plate(P([-0.033, 0.075, -0.034, 0.02, -0.024, -0.034, -0.008, -0.076, 0.056, -0.058, 0.04, -0.018, 0.032, 0.026, 0.032, 0.075]), 0.022, TAN, 0.004)
	s.plate(P([-0.012, -0.076, -0.009, -0.087, 0.061, -0.067, 0.058, -0.056]), 0.027, DARK, 0.002)
	for i in 4:
		var y := 0.012 - i * 0.019
		var f := pow(i / 4.0, 2) * 0.03
		s.plate(P([-0.028 + f, y, 0.03 + f, y + 0.004, 0.03 + f, y - 0.002, -0.028 + f, y - 0.006]), 0.0245, TAN.darkened(0.25), 0.0008)
	for x: float in [-0.005, 0.005]: s.spin([Vector2(-0.026, 0.0), Vector2(-0.026, 0.0045), Vector2(0.012, 0.0045), Vector2(0.018, 0.0025), Vector2(0.03, 0.0)], 0.078, BRASS, 8, x)
	s.done("res://assets/AR_Mag.res", 0.6)

func rpg() -> void:
	var s := Shaper.new()
	var y := 0.09
	s.spin([Vector2(-0.52, 0.036), Vector2(-0.53, 0.07), Vector2(-0.515, 0.072), Vector2(-0.44, 0.036), Vector2(-0.4, 0.034), Vector2(-0.4, 0.03), Vector2(-0.29, 0.03), Vector2(-0.24, 0.027), Vector2(0.44, 0.027), Vector2(0.44, 0.032), Vector2(0.47, 0.032), Vector2(0.47, 0.022), Vector2(0.3, 0.021)], y, OLIVE, 18)
	s.spin([Vector2(-0.3, 0.02), Vector2(-0.52, 0.036)].map(func(p: Vector2) -> Vector2: return p), y, BLACK, 18)
	# Wooden heat shield, in three bands with steel clamps.
	for i in 3:
		var f := -0.235 + i * 0.098
		s.spin([Vector2(f, 0.028), Vector2(f + 0.004, 0.041), Vector2(f + 0.088, 0.041), Vector2(f + 0.092, 0.028)], y, WOOD.lightened(0.05 * (i % 2)), 18)
	for f: float in [-0.245, 0.062, 0.25]:
		s.spin([Vector2(f, 0.028), Vector2(f, 0.036), Vector2(f + 0.014, 0.036), Vector2(f + 0.014, 0.028)], y, STEEL, 18)
	# Trigger group with grip, and a second grip further back.
	s.plate(P([-0.034, 0.064, -0.034, 0.03, -0.02, 0.012, 0.075, 0.012, 0.095, 0.064]), 0.03, STEEL, 0.004)
	s.plate(P([-0.026, 0.02, -0.02, -0.02, -0.036, -0.084, 0.002, -0.092, 0.018, -0.026, 0.024, 0.014]), 0.03, WOOD, 0.006)
	guard(s, 0.018, 0.076, 0.014, -0.022, STEEL)
	s.plate(P([0.04, 0.014, 0.048, 0.014, 0.052, -0.004, 0.047, -0.014, 0.043, -0.013, 0.046, -0.004]), 0.008, DARK, 0.001)
	s.plate(P([-0.053, 0.05, -0.06, 0.02, -0.052, 0.018, -0.034, 0.045]), 0.01, DARK, 0.001)       # hammer
	s.plate(P([-0.19, 0.056, -0.196, -0.03, -0.164, -0.034, -0.152, 0.056]), 0.026, WOOD, 0.005)
	# Sights: iron ones and a boxy scope on the left.
	s.plate(P([0.2, 0.115, 0.206, 0.165, 0.212, 0.165, 0.222, 0.115]), 0.008, STEEL, 0.001)
	s.box(Vector3(0, 0.168, -0.209), Vector3(0.014, 0.004, 0.008), STEEL)
	s.plate(P([-0.004, 0.13, 0.0, 0.17, 0.008, 0.17, 0.014, 0.13]), 0.02, STEEL, 0.001)
	s.box(Vector3(-0.045, 0.1, -0.03), Vector3(0.02, 0.026, 0.05), STEEL)
	s.box(Vector3(-0.066, 0.142, -0.02), Vector3(0.036, 0.055, 0.075), DARK, 0.004)
	s.spin([Vector2(0.05, 0.0), Vector2(0.05, 0.013), Vector2(0.11, 0.017), Vector2(0.11, 0.013), Vector2(0.1, 0.0)], 0.152, DARK, 12, -0.066)
	s.spin([Vector2(-0.075, 0.0), Vector2(-0.075, 0.016), Vector2(-0.02, 0.012), Vector2(-0.02, 0.0)], 0.146, BLACK, 12, -0.066)
	for f: float in [-0.33, 0.29]: s.box(Vector3(0.034, y, -f), Vector3(0.012, 0.016, 0.01), STEEL)     # sling loops
	s.done("res://assets/RPG.res", 0.5)

	s = Shaper.new()       # the rocket, held around its middle
	s.spin([Vector2(-0.2, 0.0), Vector2(-0.2, 0.017), Vector2(-0.06, 0.017), Vector2(-0.05, 0.021), Vector2(-0.01, 0.021), Vector2(0.03, 0.026)], 0, STEEL, 14)
	s.spin([Vector2(0.03, 0.026), Vector2(0.075, 0.046), Vector2(0.095, 0.048), Vector2(0.13, 0.046), Vector2(0.215, 0.02), Vector2(0.235, 0.017)], 0, OLIVE, 16)
	s.spin([Vector2(0.094, 0.0475), Vector2(0.095, 0.049), Vector2(0.105, 0.0487), Vector2(0.106, 0.047)], 0, Color(0.8, 0.65, 0.2), 16)
	s.spin([Vector2(0.235, 0.012), Vector2(0.262, 0.01), Vector2(0.268, 0.0)], 0, STEEL.lightened(0.3), 12)
	for i in 4:
		s.at = Transform3D(Basis(Vector3.BACK, PI / 2 * i + PI / 4), Vector3.ZERO)
		s.plate(P([-0.2, 0.004, -0.2, 0.019, -0.13, 0.019, -0.1, 0.004]), 0.0025, DARK, 0.0005)
	s.done("res://assets/RPG_Mag.res", 0.5)

func smg() -> void:
	var s := Shaper.new()
	s.plate(P([-0.03, 0.02, -0.02, -0.02, -0.036, -0.082, 0.002, -0.09, 0.018, -0.03, 0.026, 0.01]), 0.03, WOOD, 0.006)
	s.plate(P([-0.09, 0.02, -0.09, 0.062, 0.2, 0.062, 0.2, 0.026, 0.17, 0.008, -0.03, 0.008]), 0.036, STEEL.darkened(0.15), 0.004)
	s.plate(P([-0.36, 0.05, -0.375, -0.062, -0.345, -0.07, -0.2, -0.012, -0.09, 0.004, -0.09, 0.05, -0.2, 0.05]), 0.036, WOOD, 0.008)      # stock
	s.plate(P([-0.382, 0.052, -0.392, -0.064, -0.374, -0.066, -0.36, 0.052]), 0.038, STEEL, 0.002)
	guard(s, 0.018, 0.08, 0.01, -0.026, STEEL)
	s.plate(P([0.042, 0.008, 0.05, 0.008, 0.054, -0.006, 0.049, -0.017, 0.045, -0.016, 0.048, -0.005]), 0.008, DARK, 0.001)
	# Cooling jacket with holes, and the slanted muzzle.
	s.spin([Vector2(0.19, 0.012), Vector2(0.2, 0.024), Vector2(0.46, 0.024), Vector2(0.47, 0.018), Vector2(0.47, 0.007)], 0.045, STEEL, 12)
	for i in 7:
		for a in 4:
			var d := Vector2.from_angle(PI / 2 * a + PI / 4)
			s.box(Vector3(d.x * 0.0225, 0.045 + d.y * 0.0225, -0.225 - i * 0.034), Vector3(0.009, 0.009, 0.018), BLACK, 0.001)
	s.plate(P([0.2, 0.012, 0.21, -0.012, 0.225, -0.07, 0.255, -0.07, 0.262, -0.012, 0.29, 0.018]), 0.03, WOOD, 0.006)       # front grip
	s.box(Vector3(0, 0.076, -0.455), Vector3(0.005, 0.018, 0.008), DARK, 0.001)
	s.plate(P([-0.01, 0.062, -0.006, 0.084, 0.004, 0.084, 0.014, 0.062]), 0.022, DARK, 0.002)
	s.box(Vector3(0.0185, 0.045, -0.09), Vector3(0.002, 0.018, 0.06), BLACK, 0.0005)
	s.done("res://assets/SMG.res", 0.45)
	s = Shaper.new()
	s.box(Vector3(0.026, 0.045, 0.0), Vector3(0.022, 0.011, 0.014), STEEL.lightened(0.15))
	s.box(Vector3(0.0185, 0.045, -0.02), Vector3(0.003, 0.012, 0.05), STEEL.lightened(0.1), 0.0005)
	s.done("res://assets/SMG_Slide.res", 0.35)
	s = Shaper.new()       # drum
	s.at = Transform3D(Basis.IDENTITY, Vector3(0, -0.02, 0))
	s.spin([Vector2(-0.03, 0.0), Vector2(-0.03, 0.058), Vector2(-0.024, 0.064), Vector2(0.024, 0.064), Vector2(0.03, 0.058), Vector2(0.03, 0.0)], 0, STEEL.darkened(0.1), 20)
	for a in 8:
		s.at = Transform3D(Basis(Vector3.BACK, TAU * a / 8), Vector3(0, -0.02, 0))
		for z: float in [-0.0305, 0.0305]: s.box(Vector3(0, 0.035, z), Vector3(0.006, 0.036, 0.002), DARK, 0.0005)
	s.at = Transform3D.IDENTITY
	s.box(Vector3(0, 0.052, 0), Vector3(0.024, 0.03, 0.05), STEEL, 0.002)
	s.spin([Vector2(-0.034, 0), Vector2(-0.034, 0.012), Vector2(0.034, 0.012), Vector2(0.034, 0)], -0.02, BRASS, 10)
	s.done("res://assets/SMG_Mag.res", 0.4)

func shotgun() -> void:
	var s := Shaper.new()
	s.plate(P([-0.04, 0.03, -0.03, -0.01, -0.06, -0.075, -0.02, -0.088, 0.012, -0.032, 0.03, 0.0, 0.03, 0.03]), 0.032, WOOD, 0.008)
	s.plate(P([-0.36, 0.028, -0.37, -0.09, -0.34, -0.098, -0.19, -0.04, -0.05, -0.008, -0.03, 0.04, -0.12, 0.034]), 0.036, WOOD, 0.009)
	s.plate(P([-0.378, 0.03, -0.388, -0.092, -0.368, -0.094, -0.358, 0.03]), 0.038, BLACK, 0.003)
	s.plate(P([-0.055, 0.02, -0.055, 0.062, -0.035, 0.078, 0.16, 0.078, 0.16, 0.006, 0.0, 0.002]), 0.038, STEEL.darkened(0.1), 0.006)
	s.box(Vector3(0.0185, 0.05, -0.075), Vector3(0.003, 0.024, 0.066), BLACK, 0.001)
	s.box(Vector3(0, 0.006, -0.1), Vector3(0.022, 0.004, 0.075), BLACK, 0.001)       # where shells go in
	guard(s, 0.014, 0.075, 0.006, -0.028, STEEL)
	s.plate(P([0.036, 0.006, 0.044, 0.006, 0.048, -0.008, 0.043, -0.019, 0.039, -0.018, 0.042, -0.007]), 0.008, DARK, 0.001)
	s.spin([Vector2(0.155, 0.0), Vector2(0.155, 0.0135), Vector2(0.66, 0.012), Vector2(0.66, 0.0095), Vector2(0.6, 0.009)], 0.06, STEEL.darkened(0.2), 14)
	s.spin([Vector2(0.155, 0.0), Vector2(0.155, 0.0135), Vector2(0.56, 0.0135), Vector2(0.565, 0.016), Vector2(0.585, 0.016), Vector2(0.59, 0.0)], 0.028, STEEL, 12)
	# Vented guard over the barrel, trench style, with a bayonet lug.
	for i in 9: s.box(Vector3(0, 0.0755, -0.2 - i * 0.042), Vector3(0.022, 0.004, 0.026), DARK, 0.0008)
	for x: float in [-0.0115, 0.0115]: s.box(Vector3(x, 0.0735, -0.37), Vector3(0.003, 0.004, 0.38), DARK, 0.0008)
	s.box(Vector3(0, 0.045, -0.6), Vector3(0.018, 0.04, 0.012), STEEL, 0.002)
	s.spin([Vector2(0.642, 0), Vector2(0.642, 0.004), Vector2(0.65, 0.004), Vector2(0.65, 0)], 0.076, BRASS, 8)
	s.done("res://assets/Shotgun.res", 0.45)
	s = Shaper.new()       # the pump
	s.spin([Vector2(0.27, 0.014), Vector2(0.272, 0.024), Vector2(0.41, 0.024), Vector2(0.415, 0.014)], 0.026, WOOD.lightened(0.04), 12)
	for i in 8: s.spin([Vector2(0.283 + i * 0.016, 0.024), Vector2(0.286 + i * 0.016, 0.0262), Vector2(0.291 + i * 0.016, 0.0262), Vector2(0.294 + i * 0.016, 0.024)], 0.026, WOOD.darkened(0.25), 12)
	for x: float in [-0.012, 0.012]: s.box(Vector3(x, 0.028, -0.21), Vector3(0.003, 0.006, 0.13), STEEL, 0.0008)
	s.done("res://assets/Shotgun_Slide.res", 0.6)
	s = Shaper.new()       # two shells
	for x: float in [-0.0125, 0.0125]:
		s.spin([Vector2(-0.034, 0), Vector2(-0.034, 0.0125), Vector2(-0.031, 0.0125), Vector2(-0.031, 0.0108), Vector2(-0.012, 0.0108)], 0, BRASS, 12, x)
		s.spin([Vector2(-0.012, 0.0108), Vector2(0.03, 0.0108), Vector2(0.034, 0.009), Vector2(0.034, 0)], 0, Color(0.62, 0.08, 0.06), 12, x)
	s.done("res://assets/Shotgun_Mag.res", 0.5)

func sniper() -> void:
	var s := Shaper.new()
	# One long piece of wood from butt to fore-end.
	s.plate(P([-0.4, 0.036, -0.41, -0.082, -0.37, -0.09, -0.2, -0.045, -0.09, -0.032, -0.05, -0.07, -0.014, -0.074, 0.016, -0.02, 0.05, -0.004, 0.2, -0.004, 0.47, 0.012, 0.475, 0.04, 0.2, 0.046, -0.03, 0.044, -0.08, 0.026, -0.2, 0.034]), 0.036, WOOD.darkened(0.12), 0.008)
	s.plate(P([-0.418, 0.038, -0.43, -0.084, -0.408, -0.086, -0.398, 0.038]), 0.038, STEEL, 0.003)
	s.spin([Vector2(-0.05, 0.0), Vector2(-0.05, 0.013), Vector2(-0.04, 0.0165), Vector2(0.17, 0.0165), Vector2(0.2, 0.013), Vector2(0.78, 0.0085), Vector2(0.78, 0.0105), Vector2(0.81, 0.0105), Vector2(0.81, 0.0045), Vector2(0.77, 0.004)], 0.055, STEEL.darkened(0.2), 14)
	for f: float in [0.27, 0.42]: s.spin([Vector2(f, 0.02), Vector2(f, 0.0285), Vector2(f + 0.014, 0.0285), Vector2(f + 0.014, 0.02)], 0.03, STEEL, 12)
	s.box(Vector3(0.0125, 0.063, -0.075), Vector3(0.012, 0.014, 0.075), BLACK, 0.001)
	guard(s, 0.014, 0.075, -0.004, -0.036, STEEL)
	s.plate(P([0.036, -0.004, 0.043, -0.004, 0.047, -0.016, 0.042, -0.027, 0.038, -0.026, 0.041, -0.016]), 0.007, DARK, 0.001)
	s.plate(P([0.77, 0.064, 0.775, 0.082, 0.781, 0.082, 0.79, 0.064]), 0.005, DARK, 0.001)
	# Scope on two rings. The glass at the back end shows the picture.
	s.spin([Vector2(-0.135, 0.0175), Vector2(-0.135, 0.0215), Vector2(-0.09, 0.0215), Vector2(-0.07, 0.0135), Vector2(0.09, 0.0135), Vector2(0.12, 0.021), Vector2(0.17, 0.021), Vector2(0.17, 0.017)], 0.115, DARK, 18)
	s.spin([Vector2(0.168, 0.0172), Vector2(0.168, 0.0)], 0.115, Color(0.12, 0.2, 0.3), 18)
	for f: float in [-0.045, 0.06]:
		s.spin([Vector2(f, 0.012), Vector2(f, 0.0175), Vector2(f + 0.02, 0.0175), Vector2(f + 0.02, 0.012)], 0.115, STEEL, 14)
		s.box(Vector3(0, 0.086, -f - 0.01), Vector3(0.012, 0.032, 0.018), STEEL, 0.002)
	s.box(Vector3(0, 0.134, -0.01), Vector3(0.013, 0.014, 0.013), STEEL, 0.002)
	s.box(Vector3(0.019, 0.115, -0.01), Vector3(0.014, 0.013, 0.013), STEEL, 0.002)
	s.done("res://assets/Sniper.res", 0.42)
	s = Shaper.new()       # bolt
	s.spin([Vector2(-0.085, 0), Vector2(-0.085, 0.009), Vector2(-0.07, 0.0115), Vector2(0.05, 0.0085), Vector2(0.05, 0)], 0.055, STEEL.lightened(0.3), 12)
	s.at = Transform3D(Basis(Vector3.BACK, -0.35), Vector3(0.012, 0.052, 0.012))
	s.box(Vector3(0.022, 0, 0), Vector3(0.048, 0.007, 0.008), STEEL.lightened(0.3), 0.002)
	s.lump(Vector3(0.052, 0, 0), Vector3(0.022, 0.022, 0.022), 0, STEEL.lightened(0.35))
	s.done("res://assets/Sniper_Slide.res", 0.25)
	s = Shaper.new()
	s.plate(P([-0.03, 0.03, -0.032, -0.026, 0.036, -0.02, 0.036, 0.03]), 0.02, STEEL, 0.002)
	s.spin([Vector2(-0.028, 0), Vector2(-0.028, 0.0052), Vector2(0.01, 0.0052), Vector2(0.018, 0.0032), Vector2(0.034, 0)], 0.034, BRASS, 8)
	s.done("res://assets/Sniper_Mag.res", 0.4)

func machine_gun() -> void:
	# The pivot is at the origin; two handles stick out behind.
	var s := Shaper.new()
	s.box(Vector3(0, 0.0, 0.12), Vector3(0.1, 0.15, 0.36), STEEL.darkened(0.2), 0.008)
	s.spin([Vector2(0.06, 0.0), Vector2(0.06, 0.062), Vector2(0.075, 0.066), Vector2(0.6, 0.066), Vector2(0.62, 0.05), Vector2(0.62, 0.0)], 0.02, OLIVE.darkened(0.1), 20)     # water jacket
	for i in 4: s.spin([Vector2(0.15 + i * 0.13, 0.066), Vector2(0.155 + i * 0.13, 0.07), Vector2(0.17 + i * 0.13, 0.07), Vector2(0.175 + i * 0.13, 0.066)], 0.02, OLIVE.darkened(0.25), 20)
	s.spin([Vector2(0.62, 0.0), Vector2(0.62, 0.016), Vector2(0.7, 0.016), Vector2(0.71, 0.034), Vector2(0.76, 0.034), Vector2(0.76, 0.014), Vector2(0.7, 0.01)], 0.02, STEEL, 14)
	for x: float in [-0.055, 0.055]:
		s.box(Vector3(x, 0.055, 0.335), Vector3(0.016, 0.016, 0.09), STEEL, 0.003)
		s.box(Vector3(x, -0.045, 0.335), Vector3(0.016, 0.016, 0.09), STEEL, 0.003)
		s.at = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 0.005, 0.375))
		s.spin([Vector2(-0.062, 0), Vector2(-0.062, 0.016), Vector2(0, 0.019), Vector2(0.062, 0.016), Vector2(0.062, 0)], 0, WOOD, 12)
		s.at = Transform3D.IDENTITY
	s.box(Vector3(0, 0.0, 0.31), Vector3(0.03, 0.03, 0.02), Color(0.5, 0.1, 0.08), 0.003)
	s.plate(P([-0.2, 0.075, -0.195, 0.135, -0.185, 0.135, -0.17, 0.075]), 0.03, DARK, 0.002)
	s.box(Vector3(0, 0.1, -0.58), Vector3(0.006, 0.035, 0.008), DARK, 0.001)
	s.box(Vector3(0, -0.09, 0.0), Vector3(0.05, 0.05, 0.09), STEEL, 0.006)
	# Belt of rounds hanging off the side into its box.
	for i in 13:
		var a := i / 12.0
		var p := Vector3(0.05 + 0.11 * sin(a * 1.7), 0.03 - 0.2 * a * a, 0.08)
		s.spin([Vector2(-0.12, 0), Vector2(-0.12, 0.0075), Vector2(-0.07, 0.0075), Vector2(-0.06, 0.004), Vector2(-0.045, 0)], p.y, BRASS, 7, p.x)
		s.box(p + Vector3(0, 0, 0.0), Vector3(0.012, 0.012, 0.02), TAN, 0.002)
	s.box(Vector3(0.17, -0.25, 0.08), Vector3(0.12, 0.14, 0.2), OLIVE, 0.008)
	# Shield.
	s.plate(P([0.0, -0.13, 0.012, -0.13, 0.03, 0.17, 0.018, 0.17]), 0.17, HULL_, 0.004, -0.17)
	s.plate(P([0.0, -0.13, 0.012, -0.13, 0.03, 0.17, 0.018, 0.17]), 0.17, HULL_, 0.004, 0.17)
	s.done("res://assets/MG.res", 0.45)

const HULL_ := Color(0.29, 0.3, 0.22)

func things() -> void:
	var s := Shaper.new()       # shovel, held near the end of the handle with the blade along -z
	s.spin([Vector2(-0.1, 0), Vector2(-0.1, 0.014), Vector2(0.4, 0.0165), Vector2(0.4, 0)], 0, WOOD.lightened(0.06), 12)
	s.box(Vector3(0, 0, 0.115), Vector3(0.11, 0.026, 0.028), WOOD, 0.008)
	s.spin([Vector2(0.34, 0.0), Vector2(0.34, 0.02), Vector2(0.45, 0.02), Vector2(0.47, 0.0)], 0, STEEL, 12)
	for f in 2:
		var blade := [Vector3(-0.075, 0, -0.44), Vector3(0.075, 0, -0.44), Vector3(0.082, 0, -0.58), Vector3(0.05, 0, -0.65), Vector3(0, 0.0, -0.69), Vector3(-0.05, 0, -0.65), Vector3(-0.082, 0, -0.58)]
		for i in range(1, blade.size() - 1):
			var lift := func(v: Vector3) -> Vector3: return v + Vector3(0, absf(v.x) * 0.22 + (0.003 if f == 0 else -0.003), 0)
			s.tri(lift.call(blade[0]), lift.call(blade[i]), lift.call(blade[i + 1]), Vector3.UP if f == 0 else Vector3.DOWN, STEEL.lightened(0.12 if f == 0 else 0.0))
	s.done("res://assets/Shovel.res", 0.4)

	s = Shaper.new()       # pineapple grenade
	s.at = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)
	s.spin([Vector2(-0.044, 0), Vector2(-0.042, 0.017), Vector2(-0.026, 0.029), Vector2(0.0, 0.032), Vector2(0.024, 0.027), Vector2(0.036, 0.014), Vector2(0.036, 0)], 0, OLIVE.darkened(0.15), 14)
	for i in 4:
		for a in 8:
			s.at = Transform3D(Basis(Vector3.UP, TAU * a / 8), Vector3(0, -0.026 + i * 0.0165, 0))
			s.box(Vector3(0, 0, -[0.0265, 0.0305, 0.0305, 0.0265][i]), Vector3(0.0165, 0.0125, 0.007), OLIVE, 0.002)
	s.at = Transform3D.IDENTITY
	s.box(Vector3(0, 0.046, 0), Vector3(0.02, 0.024, 0.02), STEEL, 0.003)
	s.plate(P([-0.008, 0.055, -0.03, 0.05, -0.043, -0.012, -0.039, -0.014, -0.027, 0.044, -0.006, 0.048]), 0.014, STEEL.lightened(0.15), 0.001)
	s.done("res://assets/Grenade.res", 0.5)
	s = Shaper.new()
	for i in 10:
		s.at = Transform3D(Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, TAU * i / 10), Vector3(0.026, 0.05, 0))
		s.box(Vector3(0, 0.014, 0), Vector3(0.003, 0.003, 0.0095), STEEL.lightened(0.35), 0.0006)
	s.done("res://assets/Pin.res", 0.3)

	s = Shaper.new()       # the canister that calls the guns
	s.at = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)
	s.spin([Vector2(-0.055, 0), Vector2(-0.055, 0.026), Vector2(-0.02, 0.026)], 0, Color(0.5, 0.52, 0.5), 14)
	s.spin([Vector2(-0.02, 0.0262), Vector2(0.015, 0.0262)], 0, Color(0.75, 0.1, 0.07), 14)
	s.spin([Vector2(0.015, 0.026), Vector2(0.045, 0.026), Vector2(0.05, 0.02), Vector2(0.05, 0)], 0, Color(0.5, 0.52, 0.5), 14)
	s.at = Transform3D.IDENTITY
	s.box(Vector3(0, 0.058, 0), Vector3(0.018, 0.022, 0.018), STEEL, 0.003)
	s.plate(P([-0.008, 0.066, -0.028, 0.062, -0.036, 0.0, -0.032, -0.002, -0.025, 0.055, -0.006, 0.058]), 0.013, STEEL.lightened(0.15), 0.001)
	s.done("res://assets/Canister.res", 0.5)

	s = Shaper.new()       # banana
	var before := []
	for i in 13:
		var t := i / 12.0
		var a := lerpf(-1.05, 1.05, t)
		var r := 0.019 * pow(sin(PI * clampf(t * 0.9 + 0.07, 0, 1)), 0.45)
		var c := Vector3(0, 0.1 - cos(a) * 0.1, -sin(a) * 0.1)
		var out := Vector3(0, -cos(a), -sin(a))
		var ring := []
		for k in 6:
			var u := Vector2.from_angle(TAU * k / 6)
			ring.append([c + (out * u.x + Vector3.RIGHT * u.y) * maxf(r, 0.005), out * u.x + Vector3.RIGHT * u.y])
		if before:
			var color := Color(0.98, 0.8, 0.16) if i > 1 and i < 12 else Color(0.35, 0.25, 0.08)
			for k in 6:
				var j := (k + 1) % 6
				s.quad(before[k][0], before[j][0], ring[j][0], ring[k][0], before[k][1] + before[j][1], color)
		before = ring
	s.done("res://assets/Banana.res", 0.6)

## Hats sit on a head about 0.13 across, with the middle of the head at the origin and the face along -z.
func hats() -> void:
	var up := func(at: Vector3, tilt := 0.0) -> Transform3D: return Transform3D(Basis(Vector3.RIGHT, PI / 2 + tilt), at)
	var s := Shaper.new()       # steel helmet with a wide brim
	s.at = up.call(Vector3.ZERO, 0.08)
	s.spin([Vector2(0.03, 0.232), Vector2(0.036, 0.236), Vector2(0.055, 0.17), Vector2(0.1, 0.152), Vector2(0.14, 0.115), Vector2(0.16, 0.06), Vector2(0.166, 0)], 0, Color(0.27, 0.29, 0.2), 22)
	s.spin([Vector2(0.03, 0.23), Vector2(0.045, 0.165), Vector2(0.09, 0.145), Vector2(0.15, 0.0)], 0, Color(0.12, 0.12, 0.09), 22)
	s.done("res://assets/Hat_Tin.res", 0.7)
	s = Shaper.new()       # spiked helmet
	s.at = up.call(Vector3.ZERO)
	s.spin([Vector2(0.015, 0.166), Vector2(0.03, 0.17), Vector2(0.09, 0.155), Vector2(0.14, 0.11), Vector2(0.162, 0.05), Vector2(0.166, 0.028), Vector2(0.18, 0.022), Vector2(0.2, 0.012), Vector2(0.27, 0.0)], 0, Color(0.1, 0.1, 0.11), 22)
	s.spin([Vector2(0.165, 0.034), Vector2(0.172, 0.034), Vector2(0.18, 0.016), Vector2(0.27, 0.0)], 0, BRASS, 14)
	s.spin([Vector2(0.012, 0.169), Vector2(0.012, 0.175), Vector2(0.026, 0.175), Vector2(0.03, 0.171)], 0, BRASS, 22)
	s.at = Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0, 0.022, -0.17))
	s.box(Vector3.ZERO, Vector3(0.2, 0.012, 0.075), Color(0.08, 0.08, 0.09), 0.004)
	s.at = Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3(0, 0.085, -0.158))
	s.box(Vector3.ZERO, Vector3(0.08, 0.06, 0.012), BRASS, 0.004)
	s.box(Vector3(0, 0, -0.005), Vector3(0.12, 0.024, 0.01), BRASS, 0.004)
	s.done("res://assets/Hat_Spike.res", 0.35)
	s = Shaper.new()       # officer's cap
	s.at = up.call(Vector3.ZERO)
	s.spin([Vector2(0.06, 0.142), Vector2(0.1, 0.15)], 0, Color(0.35, 0.08, 0.07), 22)
	s.at = up.call(Vector3(0, 0, 0.004), -0.12)
	s.spin([Vector2(0.095, 0.15), Vector2(0.118, 0.172), Vector2(0.128, 0.165), Vector2(0.135, 0)], 0, Color(0.23, 0.25, 0.17), 22)
	s.at = Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(0, 0.058, -0.17))
	s.box(Vector3.ZERO, Vector3(0.19, 0.01, 0.09), BLACK, 0.004)
	s.box(Vector3(0, 0.035, 0.024), Vector3(0.034, 0.036, 0.012), BRASS, 0.004)
	s.done("res://assets/Hat_Cap.res", 0.5)
	s = Shaper.new()       # crown
	s.at = up.call(Vector3.ZERO)
	s.spin([Vector2(0.07, 0.138), Vector2(0.07, 0.148), Vector2(0.105, 0.15), Vector2(0.105, 0.138), Vector2(0.07, 0.138)], 0, Color(1, 0.76, 0.2), 20)
	for i in 8:
		s.at = Transform3D(Basis(Vector3.UP, TAU * i / 8), Vector3(0, 0.1, 0)) * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 0, -0.144))
		s.plate(P([-0.05, 0.0, 0.05, 0.0, 0.0, 0.085]), 0.01, Color(1, 0.78, 0.22), 0.002)
		s.lump(Vector3(0, 0.09, 0), Vector3(0.022, 0.022, 0.022), 0, Color(0.85, 0.1, 0.12) if i % 2 else Color(0.15, 0.35, 0.9))
	s.done("res://assets/Hat_Crown.res", 0.25)
	s = Shaper.new()       # top hat
	s.at = up.call(Vector3.ZERO, 0.1)
	s.spin([Vector2(0.075, 0.215), Vector2(0.082, 0.22), Vector2(0.088, 0.215), Vector2(0.09, 0.135), Vector2(0.28, 0.148), Vector2(0.285, 0.0)], 0, Color(0.07, 0.07, 0.08), 24)
	s.spin([Vector2(0.074, 0.215), Vector2(0.074, 0.0)], 0, Color(0.05, 0.05, 0.05), 24)
	s.spin([Vector2(0.092, 0.137), Vector2(0.094, 0.1395), Vector2(0.125, 0.1415), Vector2(0.127, 0.139)], 0, Color(0.6, 0.07, 0.1), 24)
	s.done("res://assets/Hat_Top.res", 0.5)
	s = Shaper.new()       # party hat
	var colors := [Color(0.95, 0.25, 0.45), Color(0.25, 0.7, 0.95), Color(1, 0.85, 0.2)]
	s.at = up.call(Vector3.ZERO, 0.1)
	for i in 7: s.spin([Vector2(0.09 + i * 0.035, 0.108 * (1 - i / 7.0)), Vector2(0.125 + i * 0.035, 0.108 * (1 - (i + 1) / 7.0))], 0, colors[i % 3], 18)
	s.lump(Vector3(0, 0, -0.335), Vector3(0.05, 0.05, 0.05), 0, Color.WHITE)
	s.done("res://assets/Hat_Party.res", 0.7)
