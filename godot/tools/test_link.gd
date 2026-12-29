extends SceneTree
## One of several real copies of the game, talking over a real network. tools/test_link.sh starts them.
##   host             makes a room, prints its codes, starts the war once two people have come, then ends it
##   find             looks for the room on this Wi-Fi and joins it
##   code 12345       joins with a code

var war: War
var bad := 0
var who := ""

func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", who, ": ", what)
	if not ok: bad += 1

func until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while not done.call():
		if Time.get_ticks_msec() > end: return false
		await process_frame
	return true

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	who = args[0]
	Engine.max_fps = 72
	Record.path = "user://link_%d.cfg" % OS.get_process_id()
	war = load("res://main.tscn").instantiate()
	root.add_child(war)
	while not war.started: await process_frame
	war.record.settings.tips = 99
	war.record.settings.name = {host = "MANGO", find = "KIKI", code = "ZIGGY"}[who]
	if who == "host": await _host(int(args[1]) if args.size() > 1 else 2)
	else: await _guest(args[1] if args.size() > 1 else "")
	if FileAccess.file_exists(Record.path): DirAccess.remove_absolute(Record.path)
	print("DONE %s %d" % [who, bad])
	quit(bad)

func _host(guests: int) -> void:
	var net := war.net
	net.open_room()
	check(net.hosting(), "makes a room")
	print("NEAR %s" % Net.near_code())
	if net.server() != "" or net.online():
		check(await until(func() -> bool: return net.code.length() == 6, 10.0), "gets a code to use over the internet %s" % net.words)
		print("FAR %s" % net.code)
	check(await until(func() -> bool: return net.people().size() == guests + 1, 45.0), "%d people come" % guests)
	await create_timer(1.0).timeout
	war.lobby.begin()
	await create_timer(1.5).timeout
	check(net.people().all(func(s: Soldier) -> bool: return s.alive() and (s == war.player or not s.in_lobby)), "everyone comes along to the war")
	await create_timer(5.0).timeout
	war.shout("whistle", war.player.head_at())
	war.enter_lobby()
	await create_timer(1.0).timeout
	print("ENDING")
	net.leave()
	await create_timer(1.0).timeout

func _guest(code: String) -> void:
	var net := war.net
	if code == "":
		check(await until(func() -> bool: return not net.nearby.is_empty(), 12.0), "finds the room")
		if net.nearby.is_empty(): return
		check(net.nearby.size() == 1 and net.nearby[0].name == "MANGO", "once, with its name %s" % [net.nearby])
		net.join_room(net.nearby[0])
	else: net.join_code(code)
	var began := Time.get_ticks_msec()
	check(await until(func() -> bool: return net.on() or not net.joining(), 70.0) and net.on(), "gets in after %.1f s %s" % [(Time.get_ticks_msec() - began) / 1000.0, net.words])
	if not net.on(): return
	var host := func() -> Friend: return war.who(Net.HOST_ID) as Friend
	check(await until(func() -> bool: return host.call() != null and host.call().alive(), 5.0), "sees the host")
	check(await until(func() -> bool: return not war.in_lobby, 30.0), "goes to the war when the host starts it")
	var bots := func() -> Array: return war.soldiers.filter(func(s: Soldier) -> bool: return s is Bot)
	await create_timer(1.0).timeout
	check(bots.call().size() > 5 and bots.call().all(func(b: Bot) -> bool: return b.alive() and not b._track.list.is_empty()), "with the bots there")
	var was := {}
	var most := 0.0
	var gaps := 0.0
	var heard := net._heard
	var end := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < end:
		await process_frame
		for b: Bot in bots.call():
			if b.alive() and was.has(b): most = maxf(most, b.global_position.distance_to(was[b]))
			was[b] = b.global_position
		gaps = maxf(gaps, net.time - net._heard)
	check(most > 0.01 and most < 0.6, "and moving smoothly (%.2f m at most in a frame, longest silence %.0f ms, showing %.0f ms ago)" % [most, gaps * 1000.0, net.clock.behind * 1000.0])
	check(await until(func() -> bool: return war.in_lobby, 15.0), "comes back when the host says")
	check(await until(func() -> bool: return not net.on(), 8.0), "and finds out when the host goes: %s" % net.words)
	check(net.words == "THE HOST LEFT", "politely")
