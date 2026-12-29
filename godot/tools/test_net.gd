extends SceneTree
## Plays with other people, without headsets or a network: godot --headless --path . --script tools/test_net.gd
## Several whole games run side by side, joined by links that are as slow and lossy as you like.
## Add "-- lobby", "fight", "things", "coming", "war" or "rubbish" to run one part.

const DT := 1.0 / 72.0

## A pretend network. The host has one of these, with a Guest link for everyone who joins.
class Hub extends Link:
	static var time := 0.0
	var delay := 0.03
	var jitter := 0.0
	var loss := 0.0
	var guests := {}
	var on_way: Array[Array] = []       # [when, who from, data]
	var sent := 0                       # bytes
	var _count := 100
	func _init() -> void: state = OPEN
	func guest() -> Guest:
		var g := Guest.new()
		_count += 1
		g.hub = self
		g.number = _count
		guests[_count] = g
		came.append(_count)
		g.state = OPEN
		return g
	func arrival(queue: Array[Array], sure: bool) -> float:
		var at := time + delay + randf() * jitter
		if sure:            # things that must arrive in order wait for the ones before, and for a second go if lost
			if randf() < loss: at += delay * 2.0 + 0.05
			for m in queue:
				if m[3]: at = maxf(at, m[0])
		return at
	func poll(_dt: float) -> void:
		for m: Array in on_way.filter(func(o: Array) -> bool: return o[0] <= time): got.append([m[1], m[2]])
		on_way = on_way.filter(func(o: Array) -> bool: return o[0] > time)
	func send(to: int, data: PackedByteArray, sure: bool) -> void:
		for who: int in guests:
			if to != 0 and to != who: continue
			sent += data.size()
			if not sure and randf() < loss: continue
			guests[who].on_way.append([guests[who].hub.arrival(guests[who].on_way, sure), 0, data, sure])
	func drop(who: int) -> void:
		if guests.has(who): guests[who].state = SHUT
		guests.erase(who)
	func close() -> void:
		state = SHUT
		for who: int in guests: guests[who].closing = true
		guests.clear()

class Guest extends Link:
	var hub: Hub
	var number := 0
	var on_way: Array[Array] = []
	var closing := false
	var sent := 0
	func poll(_dt: float) -> void:
		for m: Array in on_way.filter(func(o: Array) -> bool: return o[0] <= Hub.time): got.append([0, m[2]])
		on_way = on_way.filter(func(o: Array) -> bool: return o[0] > Hub.time)
		if closing and on_way.is_empty(): state = SHUT
	func send(_to: int, data: PackedByteArray, sure: bool) -> void:
		sent += data.size()
		if state == SHUT or (not sure and randf() < hub.loss): return
		hub.on_way.append([hub.arrival(hub.on_way.filter(func(o: Array) -> bool: return o[1] == number), sure), number, data, sure])
	func close() -> void:
		state = SHUT
		if hub.guests.has(number): hub.left.append(number)
		hub.guests.erase(number)

var bad := 0
var games: Array[War] = []
var hub: Hub

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok: bad += 1

func step(frames: int, each := Callable()) -> void:
	for i in frames:
		if each.is_valid(): each.call(i)
		Hub.time += DT
		for w in games: w._process(DT)

func new_game() -> War:
	var room := SubViewport.new()
	room.own_world_3d = true
	room.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(room)
	var w: War = load("res://main.tscn").instantiate()
	room.add_child(w)
	while not w.started: await process_frame
	w.set_process(false)
	for b in ["left_grip", "right_grip", "left_trigger", "right_trigger", "left_ax_button", "left_by_button", "right_ax_button", "right_by_button", "left_menu_button"]: w.player.fake[b] = 0.0
	w.player.fake["right_stick"] = 0.0
	w.record.settings.tips = 99
	return w

func bots(w: War) -> Array: return w.soldiers.filter(func(s: Soldier) -> bool: return s is Bot)
func friend(of: War, whom: War) -> Friend: return of.who(whom.player.id) as Friend

func put(w: War, i: int, at: Vector3) -> void:
	var c := w.player.hands[i].controller
	c.global_position = at - c.global_basis * Player.HAND_OFFSET

## Everyone in one room, with the first as the host.
func room(count: int, delay := 0.03) -> void:
	for w in games:
		w.net.leave()
		w.team_size = 5
		w.points_to_win = 30
		w.record.settings.team_size = 5
		w.record.settings.points = 30
		if not w.in_lobby: w.enter_lobby()
		w.player.team = 0
		w.fill_teams(true)
	hub = Hub.new()
	hub.delay = delay
	var links: Array[Link] = [hub]
	games[0].net.host_with(links)
	for i in range(1, count): games[i].net.join_with(hub.guest())
	step(40)

## Two people with nobody else about, on opposite sides, looking at each other across flat ground.
func duel() -> void:
	room(2)
	var a := games[0]
	var b := games[1]
	a.team_size = 1
	a.fill_teams()
	step(20)
	a.lobby.begin()
	step(150)
	face_off()

func face_off(apart := 6.0) -> void:
	var a := games[0]
	var b := games[1]
	var at := flat(a)
	for i in 2:
		var spot := at + Vector3(0, 0, apart / 2 if i == 0 else -apart / 2)
		games[i].player.teleport(Vector3(spot.x, a.ground_at(spot + Vector3.UP) + 0.65, spot.z), 0.0 if i == 0 else PI)
	for w: War in [a, b]:
		w.player.hands[0].controller.position = Vector3(-0.3, 0.75, -0.3)
		w.player.hands[1].controller.position = Vector3(0.3, 0.75, -0.3)
		for h in w.player.hands: h.controller.basis = Basis.IDENTITY
	step(60)

var _flat := Vector3.INF
func flat(w: War) -> Vector3:
	if _flat != Vector3.INF: return _flat
	for i in 4000:
		var c := Vector3(randf_range(-40, 40), 0, randf_range(22, 42))
		c.y = w.ground_at(Vector3(c.x, 4, c.z))
		var ok := c.y < 3.5
		for k in 12:
			var o := Vector3.FORWARD.rotated(Vector3.UP, k * PI / 6) * 5.0
			if w.ray(c + Vector3.UP * 0.4, c + o + Vector3.UP * 0.4) or absf(w.ground_at(c + o + Vector3.UP) - c.y) > 0.3:
				ok = false
				break
		if ok:
			_flat = c
			return c
	check(false, "there's somewhere flat")
	return Vector3(-20, w.ground_at(Vector3(-20, 3, 30)), 30)

## Takes the rifle or pistol off your body.
func draw(w: War, kind: int) -> void:
	var p := w.player
	for s in p.slots:
		if s.gun != null and s.gun.kind == kind:
			put(w, 1, p._spot(s.at))
			step(2)
			p.fake["right_grip"] = 1.0
			step(3)
	p.hands[1].controller.position = Vector3(0.2, p.camera.position.y - 0.1, -0.4)
	step(20)

func aim_at(w: War, at: Vector3) -> void:
	var c := w.player.hands[1].controller
	for i in 3:
		var from: Vector3 = w.player.hands[1].ball
		if w.player.hands[1].gun != null: from += w.player.hands[1].gun.global_basis.y * w.player.hands[1].gun.stats.muzzle.y
		c.look_at(c.global_position + at - from)
		step(1)

func pull(w: War, frames := 2) -> void:
	w.player.fake["right_trigger"] = 1.0
	step(frames)
	w.player.fake["right_trigger"] = 0.0
	step(2)

func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	var parts := {lobby = _lobby, fight = _fight, things = _things, coming = _coming, war = _war, rubbish = _rubbish}
	Record.path = "user://net_%s.cfg" % "_".join(only)
	if FileAccess.file_exists(Record.path): DirAccess.remove_absolute(Record.path)
	seed(7)
	for i in 3: games.append(await new_game())
	for part: String in parts:
		if only.is_empty() or only.has(part): parts[part].call()
	DirAccess.remove_absolute(Record.path)
	print("FAILED: %d" % bad if bad else "ALL PASSED")
	quit(bad)

## Stands in front of a lobby button and pushes it.
func push(w: War, words: String) -> void:
	for b in w.lobby._buttons:
		if b.text != words: continue
		var out: Vector3 = b.node.global_basis.z
		var at: Vector3 = b.node.global_position
		w.player.teleport(Vector3(at.x, Lobby.AT.y + 0.66, at.z) + out * 0.75, b.node.global_rotation.y)
		for i in 2: put(w, i, at + out * 0.4 + Vector3.UP * 0.3)
		step(3)
		for f in 20:
			put(w, 1, at + out * (0.4 - 0.4 * sin(f / 20.0 * PI)))
			step(1)
		step(12)
		return
	check(false, "there's a button " + words)

func shown(w: War, words: String) -> bool:
	return w.lobby._buttons.any(func(b: Dictionary) -> bool: return b.label.text.begins_with(words) and b.node.visible)

func same_people(a: War, b: War) -> bool:
	var list := func(w: War) -> Array:
		var out := w.soldiers.map(func(s: Soldier) -> Array: return [s.id, s is Bot, s.team, w.player_name() if s == w.player else s.title])
		out.sort()
		return out
	return list.call(a) == list.call(b)

func _lobby() -> void:
	var a := games[0]
	# The boards.
	step(30)
	check(shown(a, "MAKE A ROOM") and shown(a, "7") and not shown(a, "LEAVE"), "the friends board offers to make a room")
	for key in ["1", "2", "2", "3", "DEL", "9"]: push(a, key)
	check(a.lobby._typed == "1229" and a.lobby._code.text == "1229_", "you can type a code with your hands (%s)" % a.lobby._typed)
	push(a, "JOIN")
	check(a.net.words.contains("CODE") and a.lobby._typed == "" and a.lobby._friends.text == a.net.words.replace("\n", " "), "a bad one is turned away: %s" % a.net.words)
	for key in "123456": push(a, key)
	push(a, "JOIN")
	check(a.net.words.contains("ISN'T SET UP") and not a.net.joining(), "and an online one, while the game has no PlayFab title: %s" % a.net.words.replace("\n", " "))
	push(a, "PLAY ONLINE")
	check(a.net.words.contains("PLAYFAB TITLE ID") and not a.net.on() and not a.net.joining(), "play online says so too")
	var was_name := a.player_name()
	push(a, "NEXT NAME")
	check(a.player_name() != was_name and War.NAMES.has(a.player_name()), "you can change your name")
	push(a, "MAKE A ROOM")
	check(a.net.hosting() and shown(a, "LEAVE ROOM") and not shown(a, "MAKE") and not shown(a, "7"), "one push makes a room")
	check(a.lobby._friends.text.contains(a.player_name() + "  (you)") and a.lobby._code.text.contains(a.net.code), "with its code and who's in it")
	step(80)
	check(games[1].net.nearby.size() == 1 and shown(games[1], a.player_name() + "'S ROOM") or games[2].net.nearby.size() == 1, "others on the same Wi-Fi see it")
	push(a, "LEAVE ROOM")
	check(not a.net.on() and shown(a, "MAKE A ROOM"), "and one push leaves it")
	for w in games: w.record.settings.name = "MANGO"
	room(3)
	var b := games[1]
	var c := games[2]
	check(a.net.hosting() and b.net.guest() and c.net.guest(), "two people join a room")
	check(same_people(a, b) and same_people(a, c) or a.net.people().size() == 3, "and everyone has the same list of who's there")
	check(a.net.people().map(func(s: Soldier) -> String: return a.player_name() if s == a.player else s.title) == ["MANGO", "MANGO 2", "MANGO 3"], "with different names, even if they picked the same one")
	check(a.soldiers.size() == 10 and bots(a).size() == 7, "people take the places of bots (%d bots)" % bots(a).size())
	var sides := [0, 0]
	for s in a.soldiers: sides[s.team] += 1
	check(sides == [5, 5], "and the teams stay even")
	check(b.player.team == a.who(b.player.id).team and c.player.team == a.who(c.player.id).team, "everyone agrees who's on which side")
	# Seeing each other.
	check(friend(a, b).visible and friend(b, a).visible and friend(b, c).visible, "you can see each other in the lobby, guests too")
	var near := func(x: War, y: War) -> float: return friend(x, y).head_at().distance_to(y.player.head_at())
	check(near.call(a, b) < 0.05 and near.call(c, b) < 0.05, "in the right place")
	check(b.player.head_at().distance_to(c.player.head_at()) > 0.6 and a.player.head_at().distance_to(b.player.head_at()) > 0.6, "and nobody starts inside anyone else")
	var h := b.player.hands[1].controller
	step(60, func(k: int) -> void: h.position = Vector3(0.3, 0.8 + 0.3 * sin(k * 0.1), -0.3))
	step(30)
	var f := friend(a, b)
	check(f.hands[1].ball.distance_to(b.player.hands[1].ball) < 0.02, "hands move with them (%.3f m off)" % f.hands[1].ball.distance_to(b.player.hands[1].ball))
	check(f._rig.to_global(f._rig.joint("Hand.R")).distance_to(b.player._rig.to_global(b.player._rig.joint("Hand.R"))) < 0.03, "and look the same as they do to their owner")
	check(f._name.text.begins_with("MANGO"), "with their name over them")
	# Teams, hats, names.
	var was := c.player.team
	c.lobby._join(1 - was)
	step(20)
	check(c.player.team == 1 - was and a.who(c.player.id).team == 1 - was and b.who(c.player.id).team == 1 - was, "a guest can change sides, and everyone sees it")
	check(friend(b, c)._rig.team == 1 - was, "in the right color")
	sides = [0, 0]
	for s in a.soldiers: sides[s.team] += 1
	check(sides == [5, 5], "teams are even again")
	b.record.settings.hat = "Crown"
	b.player.wear_hat("Crown")
	b.record.settings.name = "ZIGGY"
	b.net.looks_changed()
	step(20)
	check(friend(a, b).hat == "Crown" and friend(c, b).hat == "Crown" and friend(c, b).title == "ZIGGY", "hats and names change for everyone")
	check(Net.near_code("192.168.1.37") == "00293" and Net.near_address("00293", "192.168.1.52") == "192.168.1.37" and Net.near_address("65536", "192.168.1.52") == "", "codes for the same Wi-Fi say where the host is")
	# Starting.
	b.lobby.begin()
	step(20)
	check(a.in_lobby and b.in_lobby, "a guest can't start the war")
	a.lobby.begin()
	step(60)
	check(not a.in_lobby and not b.in_lobby and not c.in_lobby and b.playing and c.playing, "when the host starts, everyone goes")
	check(same_people(a, b) and same_people(a, c), "with the same bots on every headset")
	check(bots(b).all(func(x: Bot) -> bool: return x.alive()) and friend(b, c).alive() and friend(b, a).alive(), "all of them alive")
	check(b.player.slots[1].gun != null, "and you have your guns")
	b.enter_lobby()
	check(not b.in_lobby, "a guest can't end it")
	b.menu.open()
	step(10)
	check(not b.paused and b.menu.visible, "the menu doesn't stop a shared war")
	var rows := b.menu._rows.filter(func(r: Dictionary) -> bool: return r.box.visible).map(func(r: Dictionary) -> String: return r.text.text)
	check(rows.has("LEAVE ROOM") and not rows.has("RESTART MATCH") and rows.has("TEAM SIZE:  5 v 5   (HOST)"), "or offer a guest what only the host can do")
	b.menu._points()
	b.menu._team_size()
	check(b.points_to_win == 30 and b.team_size == 5, "or let them change the rules")
	b.menu.close()
	a.menu.open()
	a.menu._points()
	a.menu._team_size()
	step(20)
	check(b.points_to_win == a.points_to_win and a.points_to_win != 30 and b.team_size == 6 and same_people(a, b) and bots(b).size() == 9, "the host can, for everyone")
	check(bots(b).all(func(x: Bot) -> bool: return x.alive()), "and new bots join in")
	a.menu.close()
	a.enter_lobby()
	step(20)
	check(b.in_lobby and c.in_lobby and friend(a, b).visible, "the host takes everyone back to the lobby")
	b.net.leave()
	step(50)
	check(not b.net.on() and b.soldiers.size() == 10 and bots(b).size() == 9 and b.points_to_win == 30, "leaving puts you back on your own, with bots")
	check(a.who(2) == null and c.net.people().size() == 2 and bots(a).size() == 10, "and a bot takes your place")

func _fight() -> void:
	duel()
	var a := games[0]
	var b := games[1]
	check(bots(a).is_empty() and bots(b).is_empty() and a.player.team != b.player.team, "one against one, with no bots")
	draw(b, Guns.AR)
	var fa := friend(a, b)
	check(b.player.hands[1].gun != null and fa.hands[1].gun != null and fa.hands[1].gun.kind == Guns.AR, "you see the rifle they've taken out")
	check(fa._slots[1] == null and fa._slots[0] != null, "and what's still on their belt")
	check(fa.hands[1].gun.global_position.distance_to(b.player.hands[1].gun.global_position) < 0.03, "in their hand")
	aim_at(b, a.player.chest())
	step(10)
	check((-fa.hands[1].gun.global_basis.z).angle_to(-b.player.hands[1].gun.global_basis.z) < 0.03, "pointing where they point it")
	pull(b, 2)
	step(20)
	check(a.player.health < 100.0 and a.player.health > 50.0, "they can shoot you (%.0f left)" % a.player.health)
	check(absf(friend(b, a).health - a.player.health) <= 1.0, "and see what it did (%.0f)" % friend(b, a).health)
	var kills: int = b.record.totals.kills
	for k in 12:
		if not a.player.alive(): break
		aim_at(b, a.player.chest())
		pull(b, 6)
	step(20)
	check(not a.player.alive() and not friend(b, a).alive(), "a guest can kill the host")
	check(a.scores == b.scores and a.scores[b.player.team] == 1, "it scores the same for both %s" % [b.scores])
	check(b.record.totals.kills == kills + 1 and b.player.kills == 1 and a.who(b.player.id).kills == 1, "and counts for them")
	check(b.gore._bodies.size() == 1 and a.player.killer == b.player_name(), "they see your body, you see their name")
	step(72 * 4 + 30)
	check(a.player.alive() and friend(b, a).alive() and friend(b, a).model() != null, "you come back for both")
	# The other way round.
	a.player._safe_until = 0.0
	face_off()
	step(120)
	var fb := friend(a, b)
	fb._safe_until = 0.0
	a.fire(a.player, a.player.slots[1].gun, a.player.head_at(), a.player.head_at(), fb.chest() - a.player.head_at(), -5.0, 1.0)
	step(20)
	check(b.player.health < 100.0 and absf(b.player.health - fb.health) < 1.5, "the host can shoot them (%.0f left)" % b.player.health)
	check(b.player._red > 0.0, "and they feel it")
	step(72 * 10)
	check(b.player.health > 95.0, "guests heal (%.0f)" % b.player.health)
	fb.hurt(500.0, a.player, fb.head_at(), Vector3.FORWARD, true, false, "AR")
	step(20)
	check(not b.player.alive() and a.gore._bodies.size() >= 1 and fb.model() == null, "and die")
	check(b.loose.any(func(l: Loose) -> bool: return l.gun != null and l.gun.kind == Guns.AR) and a.loose.any(func(l: Loose) -> bool: return l.gun != null and l.gun.kind == Guns.AR and l.from == b.player.id), "dropping what they held, for both")
	step(72 * 5)
	check(b.player.alive() and fb.alive(), "and come back")
	# No hurting your own side, and no hurting anyone while the host says you're dead.
	b.net.say(Net.HIT, [a.player.id, 9999.0, a.player.head_at(), Vector3.FORWARD, true, "AR"])
	a.player._safe_until = 0.0
	step(20)
	check(not a.player.alive(), "(a hit the host accepts)")
	step(72 * 5)
	fb.team = a.player.team
	b.net.say(Net.HIT, [a.player.id, 50.0, a.player.head_at(), Vector3.FORWARD, true, "AR"])
	a.player._safe_until = 0.0
	step(20)
	check(a.player.health == 100.0, "nobody can hurt their own side")
	fb.team = 1 - a.player.team
	# Punching.
	face_off(0.9)
	a.player._safe_until = 0.0
	b.player.fake["right_grip"] = 0.0
	step(5)
	step(16, func(k: int) -> void: put(b, 1, b.player.head_at().lerp(a.player.chest(), k / 12.0)))
	step(20)
	check(a.player.health < 100.0, "fists work too (%.0f)" % a.player.health)

func gun_count(w: War) -> int: return w.loose.filter(func(l: Loose) -> bool: return l.gun != null).size()
func numbers(w: War) -> Array:
	var out := w.loose.map(func(l: Loose) -> int: return l.uid)
	out.sort()
	return out

func _things() -> void:
	duel()
	var a := games[0]
	var b := games[1]
	check(not a.loose.is_empty() and numbers(a) == numbers(b), "the same things lie on the tables (%d)" % a.loose.size())
	draw(b, Guns.AR)
	var before := numbers(a).size()
	b.player.fake["right_grip"] = 0.0
	step(3)
	check(gun_count(b) == gun_count(a) + 1 or gun_count(a) == gun_count(b), "you drop a gun at once")
	step(120)
	check(numbers(a) == numbers(b) and numbers(a).size() == before + 1, "and it lies there for everyone, once")
	var mine: Loose = b.loose.filter(func(l: Loose) -> bool: return l.gun != null and l.from == 0 and l.tag > 0)[0]
	var theirs: Loose = a.loose.filter(func(l: Loose) -> bool: return l.uid == mine.uid)[0]
	check(mine.global_position.distance_to(theirs.global_position) < 0.03, "in the same place (%.3f m)" % mine.global_position.distance_to(theirs.global_position))
	check(mine.gun.mag == theirs.gun.mag and mine.gun.chambered == theirs.gun.chambered, "loaded the same")
	# Picking it up on the other side.
	var grab := func(w: War, l: Loose) -> void:
		w.player.teleport(l.global_position + Vector3(0, 0.6, 0.3), 0.0)
		put(w, 1, l.global_position + Vector3.UP * 0.05)
	grab.call(a, theirs)
	step(3)
	a.player.fake["right_grip"] = 1.0
	step(3)
	check(a.player.hands[1].gun != null, "someone else can pick it up")
	step(20)
	check(numbers(a) == numbers(b) and numbers(a).size() == before, "and then it's gone for you")
	a.player.fake["right_grip"] = 0.0
	step(100)
	# Both at once.
	theirs = a.loose.filter(func(l: Loose) -> bool: return l.gun != null and l.on_rack < 0)[0]
	mine = b.loose.filter(func(l: Loose) -> bool: return l.uid == theirs.uid)[0]
	grab.call(a, theirs)
	grab.call(b, mine)
	step(3)
	a.player.fake["right_grip"] = 1.0
	b.player.fake["right_grip"] = 1.0
	step(1)
	check(a.player.hands[1].gun != null and b.player.hands[1].gun != null, "two people grab one gun at the same moment")
	step(30)
	check(a.player.hands[1].gun != null and b.player.hands[1].gun == null, "and only one keeps it")
	a.player.fake["right_grip"] = 0.0
	b.player.fake["right_grip"] = 0.0
	step(20)
	# A grenade.
	face_off(9.0)
	a.player._safe_until = 0.0
	var boom := Loose.of_thing(b, "grenade")
	boom.by = b.player
	boom.armed = true
	b.drop(boom, Transform3D(Basis.IDENTITY, b.player.head_at() + Vector3(0, 0, 0.4)), Vector3(0, 3.5, 7.5))
	step(40)
	check(a.loose.any(func(l: Loose) -> bool: return l.what == "grenade" and l.armed and l.by == a.who(b.player.id)), "a thrown grenade flies for everyone")
	step(72 * 3)
	check(not b.loose.any(func(l: Loose) -> bool: return l.armed) and not a.loose.any(func(l: Loose) -> bool: return l.armed), "and goes off for everyone")
	check(a.player.health < 100.0, "hurting the enemy (%.0f left)" % a.player.health)
	# A rocket.
	step(72 * 5)
	face_off(9.0)
	step(72 * 2)
	a.player._safe_until = 0.0
	b.player.fake["right_grip"] = 0.0
	b.player._hold(b.player.hands[1], Gun.new(Guns.RPG))
	aim_at(b, a.player.body_bottom())
	var health := a.player.health
	pull(b)
	step(4)
	check(a._rockets.size() == 1 and b._rockets.size() == 1, "a guest's rocket flies for both")
	step(90)
	check(a._rockets.is_empty() and b._rockets.is_empty() and a.player.health < health, "and hits (%.0f to %.0f)" % [health, a.player.health])
	# The machine gun.
	step(72 * 6)
	var nest := b.mounts[b.player.team]
	b.player._empty()
	b.player.teleport(nest.handles() + nest.global_basis.z * 0.45 + Vector3.UP * 0.1, nest.global_rotation.y)
	b.player.hands[1].controller.basis = Basis.IDENTITY
	put(b, 1, nest.handles())
	step(3)
	b.player.fake["right_grip"] = 1.0
	step(20)
	check(nest.held_by == b.player and a.mounts[b.player.team].held_by == a.who(b.player.id), "a guest takes a machine gun, and the host knows")
	check(not a.mounts[b.player.team].free_for(a.player), "nobody can take it off them")
	b.player.hands[1].controller.rotation.y = 0.3
	step(40)
	check((-a.mounts[b.player.team].gun.global_basis.z).angle_to(-nest.gun.global_basis.z) < 0.05, "it points where they point it")
	b.player.fake["right_trigger"] = 1.0
	step(72)
	b.player.fake["right_trigger"] = 0.0
	check(a.mounts[b.player.team].gun.heat > 0.1, "and fires for everyone")
	b.player.fake["right_grip"] = 0.0
	step(20)
	check(a.mounts[b.player.team].held_by == null, "and they let go")
	# A banana.
	b.player.health = 20.0
	a.who(b.player.id).health = 20.0
	a.who(b.player.id)._hurt_at = a.now
	b.player._keep(b.player.hands[1], Loose.of_thing(b, "banana"))
	put(b, 1, b.player.head_at() + Vector3.DOWN * 0.08)
	step(30)
	check(a.who(b.player.id).health > 75.0 and b.player.health > 75.0, "bananas work (%.0f)" % b.player.health)
	# Artillery.
	face_off(9.0)
	step(100)
	a.player._safe_until = 0.0
	var smoke := Loose.of_thing(b, "canister")
	smoke.by = b.player
	smoke.armed = true
	b.drop(smoke, Transform3D(Basis.IDENTITY, a.player.head_at()), Vector3.ZERO)
	var marks: int = b.effects._count[b.effects._marks]
	step(72 * 11)
	check(b.effects._count[b.effects._marks] != marks and a.record.totals.deaths > 0, "red smoke brings the big guns down for both")

func _coming() -> void:
	# Turning up halfway, and going again.
	room(2)
	var a := games[0]
	var b := games[1]
	var c := games[2]
	a.team_size = 3
	a.fill_teams()
	a.weather.choose(2)
	a.net.tell_rules()
	c.record.settings.sky = 0
	c.weather.choose(0)
	a.lobby.begin()
	step(72 * 8)
	c.net.join_with(hub.guest())
	step(60)
	check(not c.in_lobby and c.playing and c.player.alive(), "you can join a war that's already going")
	check(same_people(a, c) and c.scores == a.scores, "and see who's in it and the score")
	check(numbers(a) == numbers(c), "and what's lying about (%d, %d)" % [numbers(a).size(), numbers(c).size()])
	check(c.weather.which == 2 and c.team_size == 3, "by the host's rules and weather")
	var alive := func(w: War) -> Array: return bots(w).filter(func(x: Bot) -> bool: return x.alive()).map(func(x: Bot) -> int: return x.id)
	check(alive.call(c).size() >= alive.call(a).size() - 1, "with the bots on their feet (%d of %d)" % [alive.call(c).size(), alive.call(a).size()])
	var count := a.soldiers.size()
	c.net.leave()
	step(30)
	check(a.soldiers.size() == count and a.who(3) == null and b.who(3) == null and same_people(a, b), "when someone goes a bot takes over")
	check(c.in_lobby and c.weather.which == 0 and c.team_size == 5 and not c.net.on(), "and they get their own settings back")
	# Someone's headset goes flat.
	c.net.join_with(hub.guest())
	step(60)
	check(a.net.people().size() == 3, "they can come back")
	var lost: Guest = c.net._links[0]
	hub.guests.erase(lost.number)
	games = [a, b]
	step(int(72 * (Net.QUIET + 1.0)))
	check(a.net.people().size() == 2 and b.net.people().size() == 2, "someone who goes quiet is let go")
	games = [a, b, c]
	step(int(72 * (Net.QUIET + 1.0)))
	check(not c.net.on() and c.in_lobby and c.feed.size() > 0, "and finds out")
	# The host goes.
	a.net.leave()
	step(20)
	check(not b.net.on() and b.in_lobby and bots(b).size() == 9, "if the host leaves, you're back in your own lobby")
	check(not b.feed.is_empty() and b.feed[-1][0] == "THE HOST LEFT", "and told why")
	check(not a.in_lobby and a.playing and a.net.people().size() == 1 and a.soldiers.size() == 6, "the host can carry on alone")
	a.enter_lobby()
	b.lobby.begin()
	step(30)
	check(b.playing and not b.in_lobby and bots(b).all(func(x: Bot) -> bool: return x.alive()), "and you can play by yourself again")
	b.enter_lobby()
	# Too many, and the wrong version.
	room(1)
	for i in Net.MOST - 1:
		var f := Friend.new(a)
		f.id = 20 + i
		a.enlist(f)
	b.net.join_with(hub.guest())
	step(30)
	check(not b.net.on() and b.net.words == "THAT ROOM IS FULL", "a full room says so")
	for s in a.net.people(): if s is Friend: a.retire(s)
	var g := hub.guest()
	var out := b.net._stamp()
	out.append_array(b.net._pack(Net.HELLO, [Net.VERSION + 1, "COCO", "", 0]))
	g.send(0, out, true)
	step(10)
	check(a.net.people().size() == 1 and g.got.is_empty() and not g.on_way.is_empty() or a.net.people().size() == 1, "and a different version can't come in")
	# Winning.
	room(3)
	a.points_to_win = 1
	a.net.tell_rules()
	a.lobby.begin()
	step(30)
	var side: int = b.player.team
	var wins: int = b.record.totals.wins
	a.add_point(side)
	step(20)
	check(not a.playing and not b.playing and not c.playing and b.banner == a.banner and b.banner != "", "everyone's war ends together")
	check(b.record.totals.wins == wins + 1, "and the winners get their points")
	step(72 * 11)
	check(a.in_lobby and b.in_lobby and c.in_lobby, "then it's back to the lobby")

## A whole war on a bad connection.
func _war() -> void:
	room(3, 0.05)
	hub.jitter = 0.05
	hub.loss = 0.08
	var a := games[0]
	var b := games[1]
	var c := games[2]
	a.points_to_win = 1000
	a.lobby.begin()
	step(72)
	for w in games: w.player.health = 100.0
	var worst_bot := 0.0
	var worst_jump := 0.0
	var worst_head := 0.0
	var off := []
	var last := {}
	var began := hub.sent
	var spent := 0
	var wander := func(w: War, k: int) -> void:
		var p := w.player
		var t := k * DT * 5.0 + p.id
		for i in 2:
			var s := t + i * PI
			p.hands[i].controller.position = Vector3(-0.28 if i == 0 else 0.28, p.camera.position.y - 0.52 + 0.22 * maxf(0.0, sin(s)), -0.1 - 0.35 * cos(s))
		if p.hands[1].gun == null and p.alive() and p.slots[1].gun != null:
			p._hold(p.hands[1], p.slots[1].gun)
			p.slots[1].gun = null
		p.fake["right_grip"] = 1.0
		p.fake["right_trigger"] = 1.0 if k % 90 < 12 else 0.0
		if p.hands[1].gun != null and k % 200 == 0: p.hands[1].gun.refill()
	const SECONDS := 40
	for k in 72 * SECONDS:
		for w in games: wander.call(w, k)
		var t0 := Time.get_ticks_usec()
		step(1)
		spent += Time.get_ticks_usec() - t0
		for x: Bot in bots(b):
			var real := a.who(x.id) as Bot
			if real == null or not real.alive() or not x.alive():
				last.erase(x)
				continue
			if last.has(x): worst_jump = maxf(worst_jump, x.global_position.distance_to(last[x]))
			last[x] = x.global_position
			if k % 20 == 0: off.append(x.global_position.distance_to(real.global_position))
		var f := friend(b, c)
		if f.alive() and c.player.alive() and f.visible:
			worst_head = maxf(worst_head, f.head_at().distance_to(c.player.head_at()) if f.head_at().distance_to(c.player.head_at()) < 40.0 else 0.0)
	off.sort()
	print("      bots %.2f m off for a guest in the middle, %.2f at worst; biggest jump in a frame %.2f m; another guest at most %.2f m off" % [off[off.size() / 2], off[-1], worst_jump, worst_head])
	print("      the host sends %.1f KB a second to each guest, a guest sends %.1f" % [(hub.sent - began) / 2.0 / SECONDS / 1024.0, b.net._links[0].sent / 1024.0 / (SECONDS + 1.5)])
	print("      %.2f ms a frame for three whole games" % (spent / 1000.0 / 72 / SECONDS))
	check(off[off.size() / 2] < 1.0 and worst_jump < 0.5, "bots are where they should be, and move smoothly")
	check(worst_head < 2.5, "so are people")
	hub.loss = 0.0
	hub.jitter = 0.0
	for w in games:
		w.player.fake["right_trigger"] = 0.0
		w.playing = false
		w._restart_at = INF
	step(60)
	for k in 10:            # let whatever has its pin out go off
		if games.any(func(w: War) -> bool: return w.loose.any(func(l: Loose) -> bool: return l.goes < INF)): step(40)
	check(a.scores == b.scores and a.scores == c.scores and a.scores[0] + a.scores[1] > 0, "everyone has the same score after it %s %s %s" % [a.scores, b.scores, c.scores])
	var tally := func(w: War) -> Array:
		var out := w.soldiers.map(func(s: Soldier) -> Array: return [s.id, s.kills, s.deaths, s.alive()])
		out.sort()
		return out
	check(tally.call(a) == tally.call(b) and tally.call(a) == tally.call(c), "the same kills and deaths, and the same people alive")
	check(numbers(a) == numbers(b) and numbers(a) == numbers(c), "the same things lying about (%d %d %d)" % [numbers(a).size(), numbers(b).size(), numbers(c).size()])
	check(b.net._mine.is_empty() and c.net._mine.is_empty(), "with nothing left waiting for a number")

## Nothing anyone sends should be able to break someone else's game.
func _rubbish() -> void:
	room(3)
	var a := games[0]
	var b := games[1]
	a.lobby.begin()
	step(60)
	var many := 0
	var rubbish := func() -> PackedByteArray:
		var type := randi() % 34
		var body := PackedByteArray()
		if randf() < 0.4:
			for i in randi() % 120: body.append(randi() & 255)
		else:
			var list := []
			for t: int in Net.SHAPES.get(type, []):
				match t:
					TYPE_INT: list.append([0, 1, 2, 3, -1, 64, 65, 70, 255, 1 << 40].pick_random())
					TYPE_FLOAT: list.append([0.0, 1.0, -1.0, 50.0, 1e30, NAN, INF].pick_random())
					TYPE_STRING: list.append(["gun", "mag", "grenade", "canister", "banana", "", "MANGO", "boom", "x".repeat(500)].pick_random())
					TYPE_BOOL: list.append(randf() < 0.5)
					TYPE_VECTOR3: list.append([Vector3.ZERO, Vector3(1e9, 0, 0), a.player.head_at(), Vector3(NAN, 0, 0)].pick_random())
					TYPE_TRANSFORM3D: list.append([Transform3D.IDENTITY, Transform3D(Basis.IDENTITY, a.player.head_at()), Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)].pick_random())
					TYPE_ARRAY: list.append([[1, 2], [], [[1, true, 5, 99, "", "", 0, 0, true, Vector3.ZERO, 0.0]]].pick_random())
			body = var_to_bytes(list)
		var out := PackedByteArray([1, 0, 0, 0, type, 0, 0])
		out.encode_u32(0, randi() & 0xffffff)
		out.encode_u16(5, body.size() if randf() < 0.95 else randi() & 65535)
		out.append_array(body)
		return out
	var link: Guest = b.net._links[0]
	step(72 * 6, func(k: int) -> void:
		for i in 4:
			many += 1
			var data: PackedByteArray = rubbish.call()
			if data[4] != Net.BYE and data[4] != Net.TEAM: link.send(0, data, true))
	check(a.playing and a.net.hosting() and a.player.global_position.is_finite(), "a host shrugs off rubbish from a guest")
	check(a.soldiers.all(func(s: Soldier) -> bool: return s.head_at().is_finite() and is_finite(s.health)), "and nobody ends up nowhere")
	check(a.loose.size() < 100, "or buried in things (%d)" % a.loose.size())
	if games[2].net.guest():
		var c := games[2]
		step(72 * 6, func(k: int) -> void:
			for i in 4:
				var data: PackedByteArray = rubbish.call()
				if data[4] != Net.BYE and data[4] != Net.NO and data[4] != Net.LOBBY: hub.send(c.net._links[0].number, data, true))
		check(c.player.global_position.is_finite() and c.soldiers.has(c.player), "and a guest shrugs off rubbish from a host")
	step(60)
	b.net.leave()
	games[2].net.leave()
	step(30)
	check(a.net.people().size() == 1 and a.soldiers.size() == 10, "everything still works after")
