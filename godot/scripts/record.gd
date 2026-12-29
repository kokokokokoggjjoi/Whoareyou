class_name Record
## Your settings, lifetime scores and rank. Kept on the headset between games.

# Rank name, points needed, and the hat it unlocks.
const RANKS := [["PRIVATE", 0, "Tin"], ["CORPORAL", 1500, "Spike"], ["SERGEANT", 4000, ""], ["LIEUTENANT", 8000, "Cap"], ["CAPTAIN", 14000, ""],
	["MAJOR", 22000, "Party"], ["COLONEL", 32000, ""], ["GENERAL", 45000, "Top"], ["FIELD MARSHAL", 65000, ""], ["KING KONG", 90000, "Crown"]]
const HATS := {Tin = "TIN HAT", Spike = "SPIKED HELMET", Cap = "OFFICER'S CAP", Party = "PARTY HAT", Top = "TOP HAT", Crown = "CROWN"}

static var path := "user://monkeywar.cfg"

var xp := 0
var totals := {kills = 0, deaths = 0, heads = 0, wins = 0, matches = 0, captures = 0, best_streak = 0, best_wave = 0}
var settings := {mode = 0, sky = 0, team_size = 5, skill = 1, points = 30, smooth = false, sticky = false, lefty = false, gore = true, tunnel = true, volume = 3, hat = "Tin", tips = 0, name = "", player = ""}

func read() -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	xp = maxi(0, int(file.get_value("score", "xp", 0)))
	for key: String in totals: totals[key] = int(file.get_value("score", key, 0))
	for key: String in settings:
		var value: Variant = file.get_value("settings", key, settings[key])
		if typeof(value) == typeof(settings[key]): settings[key] = value
	if not Modes.OPEN.has(settings.mode): settings.mode = Modes.OPEN[0]

func write() -> void:
	var file := ConfigFile.new()
	file.set_value("score", "xp", xp)
	for key: String in totals: file.set_value("score", key, totals[key])
	for key: String in settings: file.set_value("settings", key, settings[key])
	file.save(path)

func rank() -> int:
	var r := 0
	while r + 1 < RANKS.size() and xp >= RANKS[r + 1][1]: r += 1
	return r

func rank_line() -> String:
	var r := rank()
	return "%s   %d / %d" % [RANKS[r][0], xp, RANKS[r + 1][1]] if r + 1 < RANKS.size() else "%s   %d" % [RANKS[r][0], xp]

## The hats you've earned, and none.
func hats() -> Array[String]:
	var out: Array[String] = [""]
	for i in rank() + 1:
		if RANKS[i][2] != "": out.append(RANKS[i][2])
	return out

## Returns the new rank's name if this moved you up.
func earn(points: int) -> String:
	var before := rank()
	xp += points
	return RANKS[rank()][0] if rank() > before else ""
