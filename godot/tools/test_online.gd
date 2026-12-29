extends SceneTree
## Playing over the internet, against a pretend PlayFab. tools/test_online.sh starts both.
## Several whole copies of the game run here at four times the usual speed, connected to each other for real.

const HURRY := 4.0
var games: Array[War] = []
var bad := 0

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok: bad += 1

## Waits for something to come true, or this many of the game's seconds.
func until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0 / HURRY
	while not done.call():
		if Time.get_ticks_msec() > end: return false
		await process_frame
	return true

func wait(seconds: float) -> void: await until(func() -> bool: return false, seconds)

func new_game(name_: String) -> War:
	var room := SubViewport.new()
	room.own_world_3d = true
	room.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(room)
	var w: War = load("res://main.tscn").instantiate()
	room.add_child(w)
	while not w.started: await process_frame
	w.record.settings.tips = 99
	w.record.settings.player = ""       # everyone's their own person, though they share a settings file here
	w.record.settings.name = name_
	return w

func _initialize() -> void:
	var part := OS.get_cmdline_user_args()[0]
	Engine.max_fps = 72
	Record.path = "user://online_%s.cfg" % part
	if FileAccess.file_exists(Record.path): DirAccess.remove_absolute(Record.path)
	for n: String in {rooms = ["MANGO", "KIKI", "ZIGGY"], open = ["MANGO", "KIKI", "ZIGGY"], trouble = ["MANGO", "KIKI"]}.get(part, ["MANGO"]): games.append(await new_game(n))
	Engine.time_scale = HURRY
	match part:
		"rooms": await _rooms()
		"open": await _open()
		"trouble": await _trouble()
		"rubbish": _rubbish()
		_: await _refused(part)
	for w in games: w.net.leave()
	await wait(4.0)
	if part in ["rooms", "open", "trouble"]:
		var said := await ask_server("/say")
		check(said.lobbies.is_empty(), "no rooms are left behind on PlayFab %s" % [said.lobbies])
	if FileAccess.file_exists(Record.path): DirAccess.remove_absolute(Record.path)
	print("FAILED: %d" % bad if bad else "ALL PASSED")
	quit(bad)

func ask_server(path: String) -> Dictionary:
	var line := HTTPRequest.new()
	root.add_child(line)
	line.request(PlayFab.address() + path)
	var back: Array = await line.request_completed
	line.queue_free()
	return JSON.parse_string(back[3].get_string_from_utf8())

func room_of(w: War) -> Online: return w.net._far as Online
func made(w: War) -> Callable: return func() -> bool: return room_of(w) != null and room_of(w).state == Link.OPEN and w.net.code.length() == 6
func together(count: int) -> Callable: return func() -> bool: return games.slice(0, count).all(func(w: War) -> bool: return w.net.on() and w.net.people().size() == count)

## A room for friends, with a code.
func _rooms() -> void:
	var a := games[0].net
	var b := games[1].net
	var c := games[2].net
	a.open_room()
	check(await until(made(games[0]), 20.0), "a room gets a code of 6 numbers (%s) %s" % [a.code, a.words])
	b.join_code("%06d" % ((int(a.code) + 1) % 1000000))
	check(b.joining() and await until(func() -> bool: return not b.joining(), 20.0) and b.words == "NO ROOM HAS THAT CODE", "a wrong code says so: %s" % b.words)
	var began := Time.get_ticks_msec()
	b.join_code(a.code)
	check(await until(together(2), 60.0), "the right one gets you in, %.0f s later %s" % [(Time.get_ticks_msec() - began) / 1000.0 * HURRY, b.words])
	var at_b := games[1].who(Net.HOST_ID) as Friend
	check(at_b != null and at_b.title == "MANGO" and a.people().any(func(s: Soldier) -> bool: return s.title == "KIKI"), "and you see each other's names")
	c.play_online()
	check(await until(func() -> bool: return c.hosting(), 30.0) and c.public, "someone who presses play online isn't sent to a room that needs a code, and opens their own")
	await wait(2.0)
	c.leave()
	a.open_room()
	check(a.on() and a.people().size() == 2, "you can't open a second room")

	# A war, to see that everything a game says gets across.
	games[0].lobby.begin()
	check(await until(func() -> bool: return not games[1].in_lobby, 5.0), "the host's war starts for the guest too")
	await wait(3.0)
	var bots := games[1].soldiers.filter(func(s: Soldier) -> bool: return s is Bot)
	check(bots.size() > 5 and bots.all(func(s: Bot) -> bool: return not s._track.list.is_empty()), "with the bots moving")
	c.join_code(a.code)
	check(await until(together(3), 60.0), "a friend can come in halfway through a war %s" % c.words)
	var gun_c := friend_of(games[1], games[2])
	check(gun_c != null and gun_c.title == "ZIGGY", "and guests see each other")
	b.leave()
	check(await until(func() -> bool: return a.people().size() == 2 and c.people().size() == 2, 10.0), "when one leaves, the others carry on")
	await wait(3.0)
	var said := await ask_server("/say")
	check(said.lobbies.size() == 1 and said.lobbies[0].Members.size() == 2, "and PlayFab knows there's space again")
	b.join_code(a.code)
	check(await until(together(3), 60.0), "they can come back %s" % b.words)
	a.leave()
	check(await until(func() -> bool: return not b.on() and not c.on(), 10.0) and b.words == "THE HOST LEFT", "when the host leaves everyone's told: %s" % b.words)
	check(await quiet_line(), "PlayFab was never asked too often")

func friend_of(of: War, whom: War) -> Friend: return of.who(whom.player.id) as Friend

func quiet_line() -> bool:
	var said := await ask_server("/say")
	print("      asked PlayFab for: ", said.log)
	return not said.log.has("slow down")

## Just playing with whoever's there.
func _open() -> void:
	var a := games[0].net
	var b := games[1].net
	var c := games[2].net
	a.play_online()
	check(a.joining() and a.words == "LOOKING FOR PEOPLE...", "it says it's looking")
	check(await until(made(games[0]), 20.0) and a.public, "with nobody about you get a room for others to find")
	b.play_online()
	check(await until(together(2), 60.0), "the next person is sent to it %s" % b.words)
	b.leave()
	await until(func() -> bool: return a.people().size() == 1, 10.0)
	a.leave()
	await wait(3.0)
	a.play_online()             # at the same moment, so neither can see the other's room yet
	b.play_online()
	check(await until(func() -> bool: return a.hosting() and b.hosting(), 20.0), "two people who press it at the same moment both get a room")
	check(await until(together(2), 150.0), "but then one goes to the other %s %s" % [a.words, b.words])
	c.play_online()
	check(await until(together(3), 90.0), "and a third finds them both %s" % c.words)
	var host := a if a.hosting() else b
	for d in host.doors: d.link.drop(d.who)
	check(await until(func() -> bool: return host.people().size() == 1, 10.0), "a dropped connection takes them out of the room")
	c.leave()
	var other := b if host == a else a
	other.leave()

	# A room that's listed but where nobody ever answers.
	for w in games: w.net.leave()
	await wait(3.0)
	a.play_online()
	await until(made(games[0]), 20.0)
	games[0].set_process(false)
	b.play_online()
	check(await until(func() -> bool: return b.hosting(), 130.0), "if nobody answers in a room you end up in another")
	games[0].set_process(true)
	check(await quiet_line(), "PlayFab was never asked too often")

func _trouble() -> void:
	var a := games[0].net
	var b := games[1].net
	a.open_room()
	await until(made(games[0]), 20.0)
	var code := a.code
	await ask_server("/forget")
	check(await until(func() -> bool: return room_of(games[0])._busy, 20.0) and await until(made(games[0]), 10.0), "if PlayFab forgets the room it's put back")
	await wait(2.0)
	b.join_code(code)
	check(a.code == code and await until(together(2), 60.0), "and the same code still works %s" % b.words)
	await ask_server("/expire")
	b.leave()
	await wait(2.0)
	b.join_code(code)
	check(await until(together(2), 60.0), "signing in again when a day is up goes unnoticed %s" % b.words)

	games[1].set_process(false)         # the headset died
	check(await until(func() -> bool: return a.people().size() == 1, 30.0), "someone who vanishes is taken out")
	for l in b._links: l.close()
	b._links.clear()
	b.leave()
	games[1].set_process(true)
	b.join_code(code)
	check(await until(together(2), 60.0), "and can come back %s" % b.words)

	# The game was shut in the middle of joining, so PlayFab thinks you're already in there.
	b.leave()
	await until(func() -> bool: return a.people().size() == 1, 10.0)
	await wait(3.0)
	var lobby := room_of(games[0]).lobby
	var found: Array = await Online.rooms(b.fab(), code)
	await b.fab().ask("/Lobby/JoinLobby", {ConnectionString = found[1][0].way_in, MemberEntity = b.fab().me, MemberData = {tag = "old", n0 = "rubbish"}})
	b.join_code(code)
	check(await until(together(2), 60.0) and room_of(games[0]).lobby == lobby, "being in the room already is no problem %s" % b.words)

	# Lots of traffic, and big pieces.
	var l: Link = b._links[0]
	var big := PackedByteArray()
	big.resize(150000)
	check((l as Online)._peers[0].sure.put_packet(big) == OK, "big messages go through")
	await wait(2.0)
	check(b.on() and a.people().size() == 2, "without upsetting anyone")

	# Changing your mind at every point on the way in.
	b.leave()
	for k in 14:
		b.join_code(code)
		await wait(k * 0.45)
		b.leave()
		await wait(0.4)
	for k in 6:
		b.play_online()
		await wait(k * 0.3)
		b.leave()
		await wait(0.3)
	await wait(12.0)
	check(a.on() and a.people().size() == 1 and room_of(games[0])._peers.size() <= 1, "changing your mind leaves nobody behind (%d)" % room_of(games[0])._peers.size())
	var said := await ask_server("/say")
	check(said.lobbies.size() == 1 and said.lobbies[0].Members.size() == 1, "on PlayFab either %s" % [said.lobbies.map(func(x: Dictionary) -> int: return x.Members.size())])

## Notes can be written by anyone who knows how to talk to PlayFab.
func _rubbish() -> void:
	seed(3)
	var good := {d = {type = "offer", sdp = "v=0\r\n"}, w = [["0", 0, "candidate:1 1 UDP 1 192.0.2.1 5 typ host"]]}
	var fine := Online.Peer.write_note(good)
	check(Online.Peer.read_note(fine).get("d") == good.d, "a note reads back the same")
	var through := 0
	for k in 300:
		var note := fine
		match k % 6:
			0: note = fine.left(randi() % fine.length())
			1: note = Marshalls.raw_to_base64(Crypto.new().generate_random_bytes(randi() % 900))
			2: note = "x".repeat(randi() % 9000)
			3: note = Online.Peer.write_note({d = ["offer", 5, null, {type = "offer"}, {type = 3, sdp = "v"}].pick_random(), w = [[], 3, [1, 2, 3], [["0", 0, 5]]].pick_random()})
			4: note = Online.Peer.write_note({d = {type = ["offer", "answer"].pick_random(), sdp = ["", "v=0", "m=\r\n".repeat(200), Marshalls.raw_to_base64(Crypto.new().generate_random_bytes(300))].pick_random()}, w = [["0", 0, "candidate:x"], ["", -9, ""], ["9", 99999999999, "candidate:1 1 UDP 99999999999999 300.1.1.1 99999 typ host"]]})
			5: note = Online.Peer.write_note({d = good.d, w = good.w.duplicate(), more = "y".repeat(40000)})
		if k % 30 < 24: Online.Peer.read_note(note)
		else:
			var p := Online.Peer.new()
			p.start(false)
			if p.take(note): through += 1
			for i in 3: p.poll(0.01)
			p.close()
	check(true, "rubbish in a note does no harm (%d taken)" % through)

## PlayFab, or the headset's internet, won't play along.
func _refused(why: String) -> void:
	var a := games[0].net
	var says: String = {offline = "COULDN'T REACH PLAYFAB", title = "TITLE ID\nISN'T RIGHT", signups = "SIGN UP NEW PLAYERS", unset = "ISN'T SET UP YET"}[why]
	a.play_online()
	check(await until(func() -> bool: return not a.joining(), 90.0) and not a.on() and a.words.contains(says), "play online says what's wrong: %s" % a.words.replace("\n", " "))
	a.join_code("123456")
	check(await until(func() -> bool: return not a.joining(), 90.0) and not a.on() and a.words.contains(says), "so does typing a code: %s" % a.words.replace("\n", " "))
	a.open_room()
	check(a.hosting(), "a room still opens for people on the same Wi-Fi")
	if why != "unset": check(await until(func() -> bool: return a.words.contains(says), 90.0) and a.hosting() and a.code.length() == 5, "with a code of 5 numbers, and says it's only that: %s" % a.words.replace("\n", " "))
