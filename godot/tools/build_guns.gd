extends SceneTree
## Builds the gun models: godot --headless --path . --script tools/build_guns.gd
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
	pistol(); ar(); rpg()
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
