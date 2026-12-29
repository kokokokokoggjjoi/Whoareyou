class_name Net
extends Node
## Playing with other people. One headset is the host: it runs the bots, the scores and who gets hurt, and tells the
## others. Everyone moves their own monkey and fires their own guns, so nothing you do yourself waits for anyone.
## Links (link.gd) carry the bytes. This decides what they say.

enum { ALONE, HOST, GUEST }

## Playing over the internet goes through PlayFab (playfab.gd has the title ID to fill in, online.gd does the rest).
## This is another way, for people who'd rather run the relay in server/: its address, like "wss://something.onrender.com".
const SERVER := ""
const VERSION := 1              # has to match between headsets. Change it whenever a message changes
const MOST := 8                 # people in a room
const RATE := 24.0              # packets a second
const QUIET := 15.0             # seconds without a word before someone counts as gone
const BEACON := 27959           # where rooms on the same Wi-Fi announce themselves
const MARK := "MKWR"
const HOST_ID := 1

# What a message is about. Most are a list of plain values. POSE, SHOT, PEOPLE and BOTS come often, so they're packed tight.
enum { HELLO, WELCOME, NO, POSE, SHOT, PEOPLE, BOTS, RULES, ROSTER, START, LOBBY, FINISH, SCORE, SPAWN, HURT, HIT, ITEM, DROP, TAKE, GONE, DENY,
	SETTLED, EXPLODE, BANG, EAT, MAN, CANNON, SOUND, TEAM, ME, SAY, BYE }
const I := TYPE_INT
const F := TYPE_FLOAT
const S := TYPE_STRING
const B := TYPE_BOOL
const V := TYPE_VECTOR3
const T := TYPE_TRANSFORM3D
## What has to be in each list. Anything else is thrown away.
const SHAPES := {
	HELLO: [I, S, S, I],                        # version, name, hat, team
	WELCOME: [I, I],                            # version, your number
	NO: [S],                                    # why not
	RULES: [I, I, I, I, B, B, I, I, S, F],      # mode, team size, points, sky, playing, in the lobby, scores, banner, seconds until the lobby
	ROSTER: [TYPE_ARRAY],                       # see _roster()
	START: [], LOBBY: [],
	FINISH: [I, S],                             # who won, and the words
	SCORE: [I, I],
	SPAWN: [I, V, F],                           # a bot, where, facing
	HURT: [I, I, I, F, F, V, V, B, B, S],       # who, which life, by whom, how much, what's left, where, which way, head, blast, how
	HIT: [I, F, V, V, B, S],                    # who, how much, where, which way, head, how
	ITEM: [I, I, I, S, I, I, B, B, T, V, V, B, F, F, I, I, B],     # see _item()
	DROP: [I, S, I, I, B, B, T, V, V, B],       # tag, then as in ITEM
	TAKE: [I], GONE: [I], DENY: [I],            # which item
	SETTLED: [I, T],
	EXPLODE: [V, F],
	BANG: [S, V],                               # what went off in your hand
	EAT: [],
	MAN: [I, I],                                # which machine gun, and who has it
	CANNON: [I, I],
	SOUND: [I, S, V, F, F],
	TEAM: [I],
	ME: [S, S],                                 # name, hat
	SAY: [S],
	BYE: [],
}
const SHOT_SIZE := 24

class Door:                     # someone connected to the host
	var link: Link
	var who := 0                # their number on that link
	var friend: Friend          # once they've said hello
	var heard := 0.0
	var pose := PackedByteArray()       # the latest, to pass on
	var ate := -10.0

var war: War
var role := ALONE
var time := 0.0
var words := ""                 # what's going on, for the board
var code := ""                  # for others to join with
var called := ""                # what the host calls you, if someone else had your name first
var nearby: Array[Dictionary] = []      # {name, address, port, count, playing, seen}
var clock := Pose.Clock.new()           # the host's
var doors: Array[Door] = []
var _links: Array[Link] = []
var _far: Link                          # the one over the internet
var public := false                     # anyone can come into your room, not only people with the code
var _fab: PlayFab
var _hunting := -1                      # rooms you'll still try before opening your own. -1 when you aren't looking
var _search := 0                        # goes up whenever a search stops mattering
var _searching := false
var _trying := ""                       # the room you're being sent to
var _shunned := {}                      # rooms that didn't work out: when
var _merge_at := 0.0
var _card_at := 0.0
var _ending: Array[Array] = []          # links being closed, and when
var _heard := 0.0
var _due := 0.0
var _said := {}                         # what's waiting to go: [sure, not sure]
var _next_person := HOST_ID
var _next_item := 1
var _next_tag := 1
var _mine := {}                         # tag: things you dropped that the host hasn't numbered yet
var _taken := {}                        # item: [what you're holding, when]
var _ate_at := -10.0
var _ear: PacketPeerUDP                 # listens for rooms
var _mouth: PacketPeerUDP               # announces yours
var _shout_at := 0.0
var _ask_at := 0.0
var _kept := {}                         # your own settings, while you play by someone else's
var _at := 0.0                          # when the message being read was sent

func _init(w: War) -> void:
	war = w
	_said = {true: PackedByteArray(), false: PackedByteArray()}

func on() -> bool: return role != ALONE
func guest() -> bool: return role == GUEST
func hosting() -> bool: return role == HOST
func joining() -> bool: return role == ALONE and (_searching or not _links.is_empty())

func people() -> Array[Soldier]:
	return war.soldiers.filter(func(s: Soldier) -> bool: return not s is Bot)

func my_name() -> String:
	var set_ := war.record.settings
	if not War.NAMES.has(set_.name): set_.name = War.NAMES.pick_random()
	return set_.name

func next_name() -> void:
	var set_ := war.record.settings
	set_.name = War.NAMES[(War.NAMES.find(my_name()) + 1) % War.NAMES.size()]
	looks_changed()

## Your name or hat is different now.
func looks_changed() -> void:
	if role == GUEST: say(ME, [my_name(), war.record.settings.hat])
	elif role == HOST: tell_roster()

# --- Rooms

func open_room(to_all := false) -> void:
	if on(): return
	leave()
	public = to_all
	var near := Link.Near.host(MOST - 1)
	var links: Array[Link] = []
	if near.state == Link.OPEN: links.append(near)
	host_with(links)
	code = near_code() if not links.is_empty() else ""
	if online() or server() != "": _open_far()
	elif links.is_empty(): leave(near.why)

func server() -> String: return OS.get_environment("MONKEY_RELAY") if OS.has_environment("MONKEY_RELAY") else SERVER

func online() -> bool: return PlayFab.ready_to_use()

func fab() -> PlayFab:
	if _fab == null:
		_fab = PlayFab.new()
		_fab.record = war.record
		add_child(_fab)
	return _fab

func _open_far() -> void:
	if online():
		var l := Online.host(fab(), public, _card())
		l.set_meta("code", l.code)
		_far = l
		_links.append(l)
		_merge_at = time + 12.0
		return
	_far = Link.Far.to(server(), "%06d" % (randi() % 1000000), true)
	_far.set_meta("code", _far._address.right(6))
	_links.append(_far)

## What the list of rooms says about yours.
func _card() -> Dictionary: return {name = my_name(), playing = not war.in_lobby, full = people().size() >= MOST}

## Into a room with other people in it, or a new one for them to find.
func play_online() -> void:
	if on(): return
	leave()
	if not online():
		words = "PLAYING ONLINE ISN'T SET UP YET.\nTHE GAME NEEDS A PLAYFAB TITLE ID"
		return
	_hunt(2)

func _hunt(tries: int) -> void:
	words = "LOOKING FOR PEOPLE..."
	_hunting = tries
	_searching = true
	var mine := _search
	var found: Array = await Online.rooms(fab())
	if mine != _search: return
	_searching = false
	if found[0] != "":
		leave(found[0])
		return
	for r: Dictionary in found[1]:
		if tries > 0 and not _shuns(r):
			_try(r, tries - 1)
			return
	open_room(true)

func _shuns(room: Dictionary) -> bool: return time < _shunned.get(room.id, -INF) + 180.0

func _try(room: Dictionary, tries: int) -> void:
	join_with(Online.join(fab(), room))
	_hunting = tries
	_trying = room.id
	words = "JOINING %s'S ROOM..." % room.name

## Getting into a room didn't work. If you only asked for any room, there may be others.
func _no_luck(why: String) -> void:
	if role != ALONE or _hunting < 0:
		leave(why)
		return
	var tries := _hunting
	_shunned[_trying] = time
	leave()
	_hunt(tries)

## If you're waiting by yourself in an open room and so is someone else, one of you should go to the other.
func _merge() -> void:
	var mine := _search
	var room := _far as Online
	var found: Array = await Online.rooms(fab())
	if mine != _search or role != HOST or people().size() > 1 or not war.in_lobby or room == null or room.busy_with_someone(): return
	for r: Dictionary in found[1]:
		if not _shuns(r) and (r.count > 1 or r.id < room.lobby):
			_try(r, 1)
			return

func host_with(links: Array[Link]) -> void:
	role = HOST
	words = ""
	_links = links
	_next_person = HOST_ID
	war.player.id = HOST_ID
	war.paused = false
	if not Modes.OPEN.has(war.modes.which): war.modes.start(Modes.OPEN[0])
	_quiet_ear()

func join_room(room: Dictionary) -> void:
	join_with(Link.Near.join(room.address, room.port))
	words = "JOINING %s..." % room.name

func join_code(digits: String) -> void:
	if digits.length() == 6:
		if online(): join_with(Online.join_code(fab(), digits))
		elif server() != "": join_with(Link.Far.to(server(), digits, false))
		else:
			words = "PLAYING ONLINE ISN'T SET UP YET.\nSAME WI-FI CODES HAVE 5 NUMBERS"
			return
	elif digits.length() == 5 and near_address(digits) != "":
		join_with(Link.Near.join(near_address(digits), Link.Near.PORT))
	else:
		words = "THAT CODE DOESN'T LOOK RIGHT"
		return
	words = "JOINING..."

func join_with(link: Link) -> void:
	leave()
	_links = [link]
	_heard = time
	clock = Pose.Clock.new()

## Back to playing by yourself.
func leave(why := "") -> void:
	var was := role
	if on():
		say(BYE, [])
		_flush()
	for l in _links:
		if l.state == Link.OPEN: _ending.append([l, time + 0.4])        # time for the goodbye to get there
		else: l.close()
	_links.clear()
	_far = null
	public = false
	_search += 1
	_searching = false
	_hunting = -1
	role = ALONE
	called = ""
	doors.clear()
	code = ""
	words = why
	_mine.clear()
	_taken.clear()
	_said = {true: PackedByteArray(), false: PackedByteArray()}
	if _mouth != null: _mouth.close()
	_mouth = null
	if was == ALONE: return
	for s in people():
		if s != war.player: war.retire(s)
	war.player.id = HOST_ID
	if was == GUEST:
		war.team_size = _kept.team_size
		war.points_to_win = _kept.points
		war.weather.choose(_kept.sky)
		war.fill_teams(true)
		war.enter_lobby()
	else: war.fill_teams()
	if why != "": war.tell(why, Color(1, 0.75, 0.4), "lost")

# --- Codes for the same Wi-Fi: the last two numbers of the host's address, run together

## This headset's own address, preferring the kind that home routers give out.
static func my_address() -> String:
	var any := ""
	for a in IP.get_local_addresses():
		if ":" in a or a.begins_with("127.") or a.begins_with("169.254."): continue
		if a.begins_with("192.168.") or a.begins_with("10."): return a
		if a.begins_with("172.") and int(a.get_slice(".", 1)) >= 16 and int(a.get_slice(".", 1)) < 32: return a
		if any == "": any = a
	return any

static func near_code(a := my_address()) -> String:
	return "%05d" % (int(a.get_slice(".", 2)) * 256 + int(a.get_slice(".", 3))) if a != "" else ""

static func near_address(digits: String, a := my_address()) -> String:
	var n := int(digits)
	return "%s.%s.%d.%d" % [a.get_slice(".", 0), a.get_slice(".", 1), n >> 8, n & 255] if a != "" and n < 65536 else ""

# --- Finding rooms on the same Wi-Fi

## Called while you're in the lobby on your own.
func _listen() -> void:
	if _ear == null:
		_ear = PacketPeerUDP.new()
		_ear.set_broadcast_enabled(true)        # on a headset this also asks to be sent what's meant for everyone
		if _ear.bind(BEACON) != OK: _ear.bind(0)        # someone else on this machine is listening. Asking still works
	if time > _ask_at:
		_ask_at = time + 1.5
		_cast(_ear, ("%s?" % MARK).to_utf8_buffer(), BEACON)
		for i in Link.Near.TRIES: _cast(_ear, ("%s?" % MARK).to_utf8_buffer(), BEACON - 1 - i)
	while _ear.get_available_packet_count() > 0:
		var data := _ear.get_packet()
		if data.size() > 200: continue
		var part := data.get_string_from_utf8().split("|")
		if part.size() != 6 or part[0] != MARK or int(part[1]) != VERSION: continue
		var room := {name = clean_name(part[2]), address = _ear.get_packet_ip(), port = clampi(int(part[3]), 1, 65535), count = clampi(int(part[4]), 1, 99), playing = part[5] == "1", seen = time}
		var known := false
		for i in nearby.size():
			if nearby[i].name == room.name and nearby[i].port == room.port and (nearby[i].address == room.address or room.address.begins_with("127.") or nearby[i].address.begins_with("127.")):
				nearby[i] = room
				known = true
		if not known and nearby.size() < 20: nearby.append(room)
	for i in range(nearby.size() - 1, -1, -1):
		if time > nearby[i].seen + 5.0: nearby.remove_at(i)

func _quiet_ear() -> void:
	if _ear != null: _ear.close()
	_ear = null
	nearby.clear()

func _announce() -> void:
	var near: Link.Near
	for l in _links:
		if l is Link.Near: near = l
	if near == null: return
	if _mouth == null:
		_mouth = PacketPeerUDP.new()
		_mouth.set_broadcast_enabled(true)
		for i in Link.Near.TRIES + 1:       # to be asked. Each room on one machine needs its own
			if _mouth.bind(BEACON - i) == OK: break
	var card := "|".join([MARK, VERSION, war.player_name(), near.port, people().size(), int(not war.in_lobby)]).to_utf8_buffer()
	while _mouth.get_available_packet_count() > 0:
		if _mouth.get_packet().get_string_from_utf8() != MARK + "?": continue
		_mouth.set_dest_address(_mouth.get_packet_ip(), _mouth.get_packet_port())
		_mouth.put_packet(card)
	if time > _shout_at:
		_shout_at = time + 1.0
		_cast(_mouth, card, BEACON)

static func _cast(from: PacketPeerUDP, data: PackedByteArray, port: int) -> void:
	var a := my_address()
	for to: String in ["255.255.255.255"] + ([a.substr(0, a.rfind(".")) + ".255"] if a != "" else []):
		from.set_dest_address(to, port)
		from.put_packet(data)

# --- Every frame

func tick(dt: float) -> void:
	time += dt
	for i in range(_ending.size() - 1, -1, -1):
		var l: Link = _ending[i][0]
		l.poll(dt)
		l.got.clear()
		if time > _ending[i][1]:
			l.close()
			_ending.remove_at(i)
	if role == ALONE and _links.is_empty():
		if war.in_lobby: _listen()
		elif _ear != null: _quiet_ear()
	elif role == HOST:
		_announce()
		if _far is Online and time > _card_at:
			_card_at = time + 1.0
			(_far as Online).card = _card()
			if public and time > _merge_at and war.in_lobby and people().size() == 1 and _far.state == Link.OPEN:
				_merge_at = time + randf_range(22.0, 32.0)
				_merge()
	for l in _links.duplicate():
		l.poll(dt)
		if role == HOST: _host_link(l)
		else: _guest_link(l)
		if _links.is_empty(): return
	if role == GUEST: clock.tick(dt, time)
	elif role == HOST:
		for d in doors.duplicate():
			if time > d.heard + QUIET: _lost(d, true)
	_due -= dt
	if on() and _due <= 0.0:
		_due = 1.0 / RATE if _due < -1.0 / RATE else _due + 1.0 / RATE
		_report()
		_flush()

func _host_link(l: Link) -> void:
	if l.state == Link.SHUT:
		_links.erase(l)
		for d in doors.duplicate():
			if d.link == l: _lost(d, false)
		if l == _far:
			_far = null
			if l.why == "taken" and role == HOST: _open_far()       # another room has that code
			else:
				code = near_code()
				words = l.why
				if public or _links.is_empty(): leave(l.why)
		return
	if l == _far and l.state == Link.OPEN: code = l.get_meta("code")
	for who in l.came:
		var d := Door.new()
		d.link = l
		d.who = who
		d.heard = time
		doors.append(d)
	l.came.clear()
	var got := l.got
	l.got = []
	for m: Array in got:
		for d in doors:
			if d.link == l and d.who == m[0]:
				d.heard = time
				_read(m[1], d)
				break
	for who in l.left:
		for d in doors.duplicate():
			if d.link == l and d.who == who: _lost(d, false)
	l.left.clear()

func _guest_link(l: Link) -> void:
	var got := l.got
	l.got = []
	for m: Array in got:
		_heard = time
		_read(m[1], null)
		if _links.is_empty() or _links[0] != l: return
	if l.state == Link.SHUT: _no_luck(l.why if l.why != "" else "THE ROOM CLOSED")
	elif l.state == Link.TRYING: _heard = time
	else:
		if not l.has_meta("hello"):
			l.set_meta("hello", true)
			_say_direct(l, 0, HELLO, [VERSION, my_name(), war.record.settings.hat, war.player.team])
		if time > _heard + QUIET: leave("LOST THE HOST")

## Seconds since the host last said anything.
func silence() -> float: return time - _heard if role == GUEST else 0.0

func _lost(d: Door, tell_them: bool) -> void:
	doors.erase(d)
	if tell_them: d.link.drop(d.who)
	if d.friend == null: return
	var who := d.friend
	war.retire(who)
	war.fill_teams()
	announce("%s LEFT" % who.title)

# --- Sending

func _pack(type: int, what: Variant) -> PackedByteArray:
	var body: PackedByteArray = what if what is PackedByteArray else var_to_bytes(what)
	var out := PackedByteArray([type, 0, 0])
	out.encode_u16(1, body.size())
	out.append_array(body)
	return out

func _stamp() -> PackedByteArray:
	var out := PackedByteArray([0, 0, 0, 0])
	out.encode_u32(0, int(time * 1000.0))
	return out

## Tells everyone, or as a guest, the host. It goes out with the next packet.
func say(type: int, what: Variant, sure := true) -> void:
	if on(): _said[sure].append_array(_pack(type, what))

func _say_direct(l: Link, who: int, type: int, what: Variant) -> void:
	var out := _stamp()
	out.append_array(_pack(type, what))
	l.send(who, out, true)

func _flush() -> void:
	for sure: bool in [true, false]:
		if _said[sure].is_empty(): continue
		var out := _stamp()
		out.append_array(_said[sure])
		for l in _links: l.send(0, out, sure)
		_said[sure] = PackedByteArray()

func announce(what: String) -> void:
	war.tell(what, Color(0.75, 0.9, 1))
	if role == HOST: say(SAY, [what])

## What goes out with every packet: where everyone is.
func _report() -> void:
	var pose := Pose.of(war.player, time).pack()
	if role == GUEST:
		say(POSE, pose, false)
		return
	var all := PackedByteArray([HOST_ID])
	all.append_array(pose)
	for d in doors:
		if d.friend != null and not d.pose.is_empty():
			all.append(d.friend.id)
			all.append_array(d.pose)
			d.pose = PackedByteArray()
	say(PEOPLE, all, false)
	var bots := PackedByteArray()
	var folk := people()
	bots.append(folk.size())
	for s in folk: bots.append_array([s.id, ceili(s.health)])
	if not war.in_lobby:
		for s in war.soldiers:
			if s is Bot and s.alive(): bots.append_array(s.pack())
	say(BOTS, bots, false)

# --- Reading

func _read(data: PackedByteArray, from: Door) -> void:
	if data.size() < 4: return
	_at = data.decode_u32(0) / 1000.0
	if role == GUEST: clock.hear(_at, time)
	var i := 4
	while i + 3 <= data.size():
		var type := data[i]
		var size := data.decode_u16(i + 1)
		i += 3
		if i + size > data.size(): return
		var body := data.slice(i, i + size)
		i += size
		var what: Variant = body
		if SHAPES.has(type):
			what = bytes_to_var(body)
			if not fits(type, what): continue
		if role == HOST:
			if from != null: _asked(from, type, what)
		elif role == GUEST: _told(type, what)
		elif type == WELCOME: _welcome(what)
		elif type == NO:
			_no_luck(str(what[0]).left(60))
			return
		if _links.is_empty(): return

static func fits(type: int, what: Variant) -> bool:
	if not what is Array: return false
	var shape: Array = SHAPES[type]
	if what.size() != shape.size(): return false
	for i in shape.size():
		if typeof(what[i]) != shape[i]: return false
		match shape[i]:
			F: if not is_finite(what[i]): return false
			V, T: if not what[i].is_finite(): return false
			S: if what[i].length() > 80: return false
	return true

static func clean_name(name_: String) -> String:
	return name_ if War.NAMES.has(name_.get_slice(" ", 0)) and name_.length() < 14 else "MONKEY"

static func clean_hat(hat: String) -> String: return hat if Record.HATS.has(hat) else ""

# --- The host hears from a guest

func _asked(d: Door, type: int, m: Variant) -> void:
	var f := d.friend
	if type == HELLO:
		if f == null: _hello(d, m)
		return
	if f == null: return
	match type:
		POSE:
			var p := Pose.unpack(m)
			if p != null:
				f.saw(p, time)
				d.pose = m
		SHOT:
			if m.size() == SHOT_SIZE and f.alive() and not war.in_lobby:
				m[0] = f.id
				m[21] = 100         # nobody gets to hit harder than anyone else
				say(SHOT, m, _is_rocket(m))
				_replay(m)
		HIT:
			var s := war.who(m[0])
			if s != null and (f.alive() or war.now < f.died_at + 0.6) and m[2].distance_to(s.head_at()) < 6.0:
				s.hurt(clampf(m[1], 0.0, 400.0), f, m[2], m[3].normalized() if m[3].length() > 0.1 else Vector3.UP, m[4], false, m[5].left(20))
		DROP:
			var l := _made(m[1], m[2], m[3], m[4], m[5])
			if l == null or war.loose.size() > 90 or war.in_lobby: return
			l.by = f
			l.armed = m[9]
			if l.armed and l._pin != null: l._pin.visible = false
			l.tag = m[0]
			l.from = f.id
			war.drop(l, m[6], m[7], m[8])
			if l.gun != null: war.tidy_guns()
		TAKE:
			for l in war.loose:
				if (l.uid == m[0] if m[0] > 0 else l.from == f.id and l.tag == -m[0]):
					war.take(l)
					l.queue_free()
					return
			if m[0] > 0: _say_direct(d.link, d.who, DENY, [m[0]])
		BANG:
			if (m[0] == "grenade" or m[0] == "canister") and m[1].distance_to(f.head_at()) < 5.0: war.go_off(m[0], m[1], f)
		EAT:
			if time > d.ate + 1.0 and f.alive():
				d.ate = time
				f.health = minf(Soldier.MAX_HEALTH, f.health + 60.0)
		MAN:
			if m[0] < 0 or m[0] > 1: return
			var gun := war.mounts[m[0]]
			if m[1] == 0:
				if gun.held_by == f: war.man(gun, null)
			elif gun.free_for(f) and f.alive(): war.man(gun, f)
			else: say(MAN, [m[0], gun.held_by.id if gun.held_by != null else 0])
		SOUND:
			m[0] = f.id
			say(SOUND, m, false)
			_hear(m)
		TEAM:
			if (m[0] == 0 or m[0] == 1) and m[0] != f.team:
				f.join(m[0])
				war.fill_teams()
				if not war.in_lobby: war.spawn_new()
		ME:
			f.title = _unused(m[0], f)
			f.wear_hat(clean_hat(m[1]))
			tell_roster()
		BYE:
			_lost(d, true)

func _hello(d: Door, m: Array) -> void:
	var why := ""
	if m[0] != VERSION: why = "THE HOST HAS A DIFFERENT VERSION\nOF THE GAME"
	elif people().size() >= MOST: why = "THAT ROOM IS FULL"
	if why != "":
		_say_direct(d.link, d.who, NO, [why])
		return
	_flush()                # so what they hear next follows on from what they're about to be told
	var f := Friend.new(war)
	while true:
		_next_person = _next_person + 1 if _next_person < 60 else HOST_ID + 1
		if war.who(_next_person) == null: break
	f.id = _next_person
	f.title = _unused(m[1], f)
	f.wear_hat(clean_hat(m[2]))
	# The side they last played on, unless that has more people than the other.
	var count := [0, 0]
	for s in people(): count[s.team] += 1
	f.team = m[3] if (m[3] == 0 or m[3] == 1) and count[m[3]] <= count[1 - m[3]] else 0 if count[0] < count[1] else 1
	d.friend = f
	war.enlist(f)
	_say_direct(d.link, d.who, WELCOME, [VERSION, f.id])
	_say_direct(d.link, d.who, RULES, _rules())
	war.fill_teams()        # tells everyone who's here now
	_flush()
	for l in war.loose: _say_direct(d.link, d.who, ITEM, _item(l))
	for g in war.mounts:
		if g.held_by != null: _say_direct(d.link, d.who, MAN, [g.team, g.held_by.id])
	announce("%s JOINED" % f.title)

func _unused(name_: String, f: Friend) -> String:
	name_ = clean_name(name_).get_slice(" ", 0)
	var others := people().filter(func(s: Soldier) -> bool: return s != f).map(func(s: Soldier) -> String: return war.player_name() if s == war.player else s.title)
	var out := name_
	var n := 2
	while others.has(out):
		out = "%s %d" % [name_, n]
		n += 1
	return out

func _rules() -> Array:
	return [war.modes.which, war.team_size, war.points_to_win, war.weather.which, war.playing, war.in_lobby, war.scores[0], war.scores[1], war.banner, maxf(0.0, war._restart_at - war.now)]

func tell_rules() -> void:
	if role == HOST: say(RULES, _rules())

## Everyone there is: [number, bot?, team, job, name, hat, kills, deaths, alive, where, facing]
func tell_roster() -> void:
	if role != HOST: return
	var all := []
	for s in war.soldiers:
		var bot := s as Bot
		all.append([s.id, bot != null, s.team, bot.job if bot != null else 0, war.player_name() if s == war.player else s.title,
			war.record.settings.hat if s == war.player else (s as Friend).hat if s is Friend else "", s.kills, s.deaths, s.alive(), s.global_position, s.rotation.y])
	say(ROSTER, [all])

## An item: [who dropped it, their tag, number, what, kind, rounds, chambered, slide back, where, speed, spin, pin out, fuse, seconds left, by, rack, resting]
func _item(l: Loose) -> Array:
	return [l.from, l.tag, l.uid, l.what, l.kind, l.gun.mag if l.gun != null else l.rounds, l.gun != null and l.gun.chambered, l.gun != null and l.gun.locked,
		l.global_transform, l.velocity, l._spin, l.armed, l.goes - war.now if l.goes < INF else -1.0, l.dies - war.now if l.dies < INF else -1.0, l.by.id if l.by != null else 0, l.on_rack, l.resting]

func _made(what: String, kind: int, rounds: int, chambered: bool, locked: bool) -> Loose:
	if kind < 0 or kind >= Guns.MG: return null
	match what:
		"gun":
			var g := Gun.new(kind)
			g.mag = clampi(rounds, Guns.NONE, g.stats.mag)
			g.chambered = chambered and g.has_slide()
			g.locked = locked and g.has_slide()
			return Loose.of_gun(war, g)
		"mag": return Loose.of_mag(war, kind, clampi(rounds, 0, Guns.STATS[kind].mag)) if Guns.STATS[kind].feed != "" else null
		"grenade", "canister", "banana": return Loose.of_thing(war, what)
	return null

# --- A guest hears from the host

func _welcome(m: Array) -> void:
	if m[0] != VERSION: return
	var set_ := war.record.settings
	_kept = {team_size = set_.team_size, points = set_.points, sky = set_.sky}
	role = GUEST
	words = ""
	war.paused = false
	war.player.id = m[1]
	clock.hear(_at, time)
	_quiet_ear()
	war.enter_lobby(true)
	for s in war.soldiers.duplicate():
		if s is Bot: war.retire(s)

func _told(type: int, m: Variant) -> void:
	var p := war.player
	match type:
		PEOPLE:
			for i in range(0, m.size() - Pose.SIZE, Pose.SIZE + 1):
				var f := war.who(m[i]) as Friend
				var pose := Pose.unpack(m.slice(i + 1, i + 1 + Pose.SIZE)) if f != null else null
				if pose != null: f.saw(pose, time)
		BOTS: _bots(m)
		SHOT: if m.size() == SHOT_SIZE and m[0] != p.id: _replay(m)
		RULES: _obey(m)
		ROSTER: _roster(m[0])
		START: war.begin_match()
		LOBBY: war.enter_lobby(true)
		FINISH: war.finished(m[0], m[1])
		SCORE:
			war.scores = [m[0], m[1]]
			war.show_score()
		SPAWN:
			var b := war.who(m[0]) as Bot
			if b != null: b.appear(m[1], m[2], _at)
		HURT:
			var s := war.who(m[0])
			var by := war.who(m[2])
			if s != null and by != null: _hurt(s, by, m)
		ITEM: _arrived(m)
		GONE:
			for l in war.loose:
				if l.uid == m[0]:
					war.loose.erase(l)
					l.queue_free()
					break
		DENY:
			if _taken.has(m[0]): p.lose(_taken[m[0]][0])
			_taken.erase(m[0])
		SETTLED:
			for l in war.loose:
				if l.uid == m[0]: l.settle(m[1])
		EXPLODE: war.boom(m[0], clampf(m[1], 0.5, 10.0))
		MAN:
			if m[0] == 0 or m[0] == 1: war.mounts[m[0]].held_by = war.who(m[1])
		CANNON: if (m[0] == 0 or m[0] == 1) and (m[1] == 0 or m[1] == 1): war.cannon(m[0], m[1])
		SOUND: if m[0] != p.id: _hear(m)
		SAY: war.tell(m[0].left(40), Color(0.75, 0.9, 1))
		NO: leave(m[0])
		BYE: leave("THE HOST LEFT")

func _obey(m: Array) -> void:
	war.modes.which = Modes.BATTLE
	war.team_size = clampi(m[1], 1, War.MOST)
	war.points_to_win = clampi(m[2], 1, 1000)
	if m[3] != war.weather.which and m[3] >= 0 and m[3] < Weather.TIMES.size(): war.weather.choose(m[3])
	if war.in_lobby and not m[5]: war.begin_match()     # you've come in halfway
	war.scores = [m[6], m[7]]
	war.playing = m[4]
	war.banner = m[8]
	war.show_score()

func _roster(all: Array) -> void:
	var here := {}
	for r: Variant in all:
		if not r is Array or r.size() != 11 or not r[0] is int or not r[1] is bool or not r[2] is int or not r[3] is int or not r[4] is String or not r[5] is String \
			or not r[6] is int or not r[7] is int or not r[8] is bool or not r[9] is Vector3 or not r[10] is float or r[2] < 0 or r[2] > 1 or r[3] < 0 or r[3] >= Guns.STATS.size(): continue
		here[r[0]] = true
		var s := war.who(r[0])
		if s == war.player:
			if s.team != r[2]: war.player.join(r[2])
			called = clean_name(r[4])
		elif s == null or (s is Bot) != r[1]:
			if s != null: war.retire(s)
			s = Bot.new(war, r[2], r[3]) if r[1] else Friend.new(war)
			s.id = r[0]
			s.team = r[2]
			war.enlist(s)
			if r[1] and r[8] and not war.in_lobby: (s as Bot).appear(r[9], r[10], _at)
		if s != war.player:
			s.title = clean_name(r[4])
			if s is Friend:
				if s.team != r[2]: s.join(r[2])
				s.wear_hat(clean_hat(r[5]))
		s.kills = r[6]
		s.deaths = r[7]
	for s in war.soldiers.duplicate():
		if s != war.player and not here.has(s.id): war.retire(s)

func _bots(m: PackedByteArray) -> void:
	if m.is_empty(): return
	var i := 1
	for n in m[0]:
		if i + 2 > m.size(): return
		var s := war.who(m[i])
		if s != null and s.alive() and m[i + 1] > 0 and (s != war.player or time > _ate_at + 0.5): s.health = m[i + 1]
		i += 2
	while i + Bot.SIZE <= m.size():
		var b := war.who(m[i]) as Bot
		if b != null: b.saw(m, i, _at)
		i += Bot.SIZE

func _hurt(s: Soldier, by: Soldier, m: Array) -> void:
	if s is Friend: s.dead_life = m[1] if m[4] <= 0.0 else s.dead_life
	elif s == war.player and m[1] != s.life: return     # you've started again since
	if not s.alive() or by.team == s.team: return
	s.health = clampf(m[4], 0.0, Soldier.MAX_HEALTH)
	s.harmed(m[3], by, m[5], m[6].normalized() if m[6].length() > 0.1 else Vector3.UP, m[7], m[8], m[9])

func _arrived(m: Array) -> void:
	if m[0] == war.player.id and m[1] > 0:      # it's the one you dropped, and now it has a number
		if _mine.has(m[1]) and is_instance_valid(_mine[m[1]]): _mine[m[1]].uid = m[2]
		_mine.erase(m[1])
		return
	var l := _made(m[3], m[4], m[5], m[6], m[7])
	if l == null or war.in_lobby:
		if l != null: l.free()
		return
	l.uid = m[2]
	l.by = war.who(m[14])
	l.armed = m[11]
	if l.armed and l._pin != null: l._pin.visible = false
	war.add_child(l)
	l.global_transform = m[8].orthonormalized()
	l.velocity = m[9]
	l._spin = m[10]
	l.goes = war.now + m[12] if m[12] >= 0.0 else INF
	l.dies = war.now + m[13] if m[13] >= 0.0 else INF
	l.on_rack = m[15]
	l.resting = m[16]
	war.loose.append(l)

# --- What the game tells us as it happens

func spawned(b: Bot) -> void:
	if role == HOST: say(SPAWN, [b.id, b.global_position, b.rotation.y])

func started() -> void:
	if role == HOST:
		say(START, [])
		tell_rules()

func to_lobby() -> void: if role == HOST: say(LOBBY, [])
func ended(winner: int, what: String) -> void: if role == HOST: say(FINISH, [winner, what])
func scored() -> void: if role == HOST: say(SCORE, [war.scores[0], war.scores[1]])

## The host has decided someone is hurt.
func hurt(s: Soldier, by: Soldier, damage: float, at: Vector3, way: Vector3, head: bool, blast: bool, how: String) -> void:
	if role == HOST: say(HURT, [s.id, (s as Friend).life if s is Friend else s.life, by.id, damage, s.health, at, way, head, blast, how])

## You're a guest, and as far as you can see you hit someone. The host has the last word.
func claim(s: Soldier, damage: float, at: Vector3, way: Vector3, head: bool, how: String) -> void:
	say(HIT, [s.id, damage, at, way, head, how])

func shot(shooter: Soldier, kind: int, origin: Vector3, muzzle: Vector3, aim: Vector3, spread: float, scale: float, seed_: int) -> void:
	if not on(): return
	var b := PackedByteArray()
	b.resize(SHOT_SIZE)
	b[0] = shooter.id
	b[1] = kind
	Pose._place(b, 2, origin, Pose.PLACE)
	Pose._place(b, 8, muzzle, Pose.PLACE)
	Pose._place(b, 14, aim, 32767.0)
	b.encode_s8(20, clampi(roundi(spread * 20.0), -127, 127))
	b[21] = clampi(roundi(scale * 100.0), 0, 255)
	b.encode_u16(22, seed_)
	say(SHOT, b, _is_rocket(b))

func _is_rocket(b: PackedByteArray) -> bool: return b[1] == Guns.RPG

func _replay(b: PackedByteArray) -> void:
	var s := war.who(b[0])
	if s == null or b[1] >= Guns.STATS.size() or Guns.STATS[b[1]].melee > 0.0: return
	var aim := Pose._placed(b, 14, 32767.0)
	if aim.length() < 0.5: return
	war.replay(s, b[1], Pose._placed(b, 2, Pose.PLACE), Pose._placed(b, 8, Pose.PLACE), aim.normalized(), b.decode_s8(20) / 20.0, b[21] / 100.0, b.decode_u16(22))

func dropped(l: Loose) -> void:
	if role == HOST:
		l.uid = _next_item
		_next_item += 1
		say(ITEM, _item(l))
	elif role == GUEST:
		l.tag = _next_tag
		_next_tag += 1
		_mine[l.tag] = l
		say(DROP, [l.tag, l.what, l.kind, l.gun.mag if l.gun != null else l.rounds, l.gun != null and l.gun.chambered, l.gun != null and l.gun.locked, l.global_transform, l.velocity, l._spin, l.armed])

## Nobody dropped it: it was put on a table.
func laid(l: Loose) -> void: if role == HOST: dropped(l)

func took(l: Loose) -> void:
	if role == HOST: say(GONE, [l.uid])
	elif role == GUEST:
		say(TAKE, [l.uid if l.uid > 0 else -l.tag])
		for k: int in _taken.keys():
			if time > _taken[k][1] + 5.0: _taken.erase(k)
		if l.uid > 0 and l.what != "mag": _taken[l.uid] = [l.gun if l.gun != null else l, time]

func gone(l: Loose) -> void: if role == HOST: say(GONE, [l.uid])
func settled(l: Loose) -> void: if role == HOST: say(SETTLED, [l.uid, l.global_transform])
func exploded(at: Vector3, radius: float) -> void: if role == HOST: say(EXPLODE, [at, radius])
func cannon(team: int, i: int) -> void: if role == HOST: say(CANNON, [team, i])

func manned(m: Mount, who: Soldier) -> void:
	if role == HOST: say(MAN, [m.team, who.id if who != null else 0])
	elif role == GUEST: say(MAN, [m.team, 1 if who == war.player else 0])

func ate() -> void:
	_ate_at = time
	if role == GUEST: say(EAT, [])

func sound(what: String, at: Vector3, volume: float, pitch: float) -> void:
	if on(): say(SOUND, [war.player.id, what, at, volume, pitch], false)

func _hear(m: Array) -> void:
	if war.sounds.has(m[1]) and not Sounds.LOOPS.has(m[1]): war.effects.play(m[1], m[2], clampf(m[3], 0.01, 1.0), clampf(m[4], 0.3, 3.0))
