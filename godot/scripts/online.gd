class_name Online
extends Link
## Straight to each other over the internet. The two headsets have to swap addresses before they can talk, and they do
## that through notes on a PlayFab lobby: whoever is joining leaves an offer there, and the host leaves an answer.
## After that PlayFab only keeps the room on its list.

## Who to ask what your address looks like from outside. If some people can't connect to each other, a TURN server
## added here will pass things on for them: {urls = ["turn:..."], username = "...", credential = "..."}
const ICE := [{urls = ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302"]}]
const KIND := "war-%d"          # so different versions, or other games on the same title, don't meet
const LOOK := 10.0              # seconds between the host's looks at who wants to come in. PlayFab allows no more
const LOOKS := [2.5, 3.0, 3.5, 4.0, 5.0, 6.0, 7.0]      # and between a guest's looks for the answer
const PULSE := 40.0             # how often the host says the room is still there
const STALE := 1                # nobody's shown a room that last said so more than this many minutes ago
const FULL := 64000             # bytes waiting to go. Past this, only what must arrive is sent
const PIECE := 900              # letters in a note. PlayFab takes up to 1000

## One headset to another.
class Peer:
	var rtc := WebRTCPeerConnection.new()
	var sure: WebRTCDataChannel
	var quick: WebRTCDataChannel
	var who := 0
	var member := {}
	var tag := ""               # which offer this is about
	var age := 0.0
	var open := false
	var note := ""              # our half, ready to post
	var _sdp := {}
	var _ways := []

	func start(offering: bool) -> bool:
		if rtc.initialize({iceServers = _servers()}) != OK: return false
		rtc.session_description_created.connect(_described)     # not lambdas: those would keep this alive for good
		rtc.ice_candidate_created.connect(_found_way)
		sure = rtc.create_data_channel("sure", {negotiated = true, id = 1, ordered = true})
		quick = rtc.create_data_channel("quick", {negotiated = true, id = 2, ordered = false, maxRetransmits = 0})
		if sure == null or quick == null: return false
		for c: WebRTCDataChannel in [sure, quick]: c.write_mode = WebRTCDataChannel.WRITE_MODE_BINARY
		return not offering or rtc.create_offer() == OK

	static func _servers() -> Array:        # tests have their own, or none
		if not OS.has_environment("MONKEY_ICE"): return ICE
		return JSON.parse_string(OS.get_environment("MONKEY_ICE"))

	func _described(type: String, sdp: String) -> void:
		_sdp = {type = type, sdp = sdp}
		rtc.set_local_description(type, sdp)

	func _found_way(media: String, index: int, way: String) -> void: _ways.append([media, index, way])

	## The other headset's half. Anyone can write one of these, so it's checked.
	func take(text: String) -> bool:
		var it := read_note(text)
		if it.is_empty() or rtc.set_remote_description(it.d.type, it.d.sdp) != OK: return false
		for w: Array in it.w: rtc.add_ice_candidate(w[0], int(w[1]), w[2])
		return true

	func poll(dt: float) -> void:
		age += dt
		rtc.poll()
		if note == "" and not _sdp.is_empty() and (rtc.get_gathering_state() == WebRTCPeerConnection.GATHERING_STATE_COMPLETE or age > 4.0) and not _ways.is_empty():
			note = write_note({d = _sdp, w = _ways})
		if not open: open = sure.get_ready_state() == WebRTCDataChannel.STATE_OPEN and quick.get_ready_state() == WebRTCDataChannel.STATE_OPEN

	func gone() -> bool:
		return rtc.get_connection_state() in [WebRTCPeerConnection.STATE_FAILED, WebRTCPeerConnection.STATE_CLOSED] \
			or (open and sure.get_ready_state() >= WebRTCDataChannel.STATE_CLOSING)

	func hear() -> Array[PackedByteArray]:
		var out: Array[PackedByteArray] = []
		for c: WebRTCDataChannel in [sure, quick]:
			while c.get_available_packet_count() > 0: out.append(c.get_packet())
		return out

	func say(data: PackedByteArray, certain: bool) -> void:
		if not open: return
		if certain: sure.put_packet(data)
		elif quick.get_buffered_amount() + sure.get_buffered_amount() < FULL: quick.put_packet(data)

	func close() -> void: rtc.close()

	static func write_note(what: Dictionary) -> String:
		return Marshalls.raw_to_base64(JSON.stringify(what).to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE))

	static func read_note(text: String) -> Dictionary:
		if text.length() > 6000: return {}
		var raw := Marshalls.base64_to_raw(text)
		if raw.is_empty(): return {}
		var json := JSON.new()
		if json.parse(raw.decompress_dynamic(1 << 15, FileAccess.COMPRESSION_DEFLATE).get_string_from_utf8()) != OK or not json.data is Dictionary: return {}
		var it: Dictionary = json.data
		if not (it.get("d") is Dictionary and it.d.get("type") in ["offer", "answer"] and it.d.get("sdp") is String and it.get("w") is Array): return {}
		it.w = it.w.filter(func(w: Variant) -> bool: return w is Array and w.size() == 3 and w[0] is String and w[1] is float and w[2] is String).slice(0, 30)
		return it

var code := ""
var lobby := ""                 # PlayFab's name for the room
var public := false             # anyone can be sent here, not only people with the code
var card := {}                  # what the list says about it: {name, playing, full}
var _fab: PlayFab
var _hosting := false
var _peers: Array[Peer] = []
var _next := 1
var _look_in := 0.0
var _pulse_in := 0.0
var _looks := 0
var _busy := false              # a question is out
var _inside := false            # PlayFab has us down as a guest
var _post := {}                 # notes waiting to go up, and which can come down
var _tidy: Array[String] = []
var _shown := {}

# --- Making a room

static func host(fab: PlayFab, open_to_all: bool, card_: Dictionary) -> Online:
	var l := Online.new()
	l._fab = fab
	l._hosting = true
	l.public = open_to_all
	l.card = card_
	l.code = "%06d" % (randi() % 1000000)
	l._make()
	return l

func _search_data() -> Dictionary:
	_shown = card.duplicate()
	return {string_key1 = KIND % Net.VERSION, string_key2 = code, string_key3 = "open" if public else "code", string_key4 = card.name,
		number_key1 = str(_fab.minutes()), number_key2 = "1" if card.playing else "0"}

func _make() -> void:
	var _keep := self           # nothing else may be holding this once the room's been left, and PlayFab still has to be told
	_busy = true
	var first := _fab.me.is_empty()
	var a := await _fab.hello()
	if a.ok and first:          # rooms this headset never got to leave, because the game was shut
		var old := await _fab.ask("/Lobby/FindLobbies", {Filter = "lobby/amMember eq 'true'", Pagination = {PageSizeRequested = 10}})
		var list: Variant = old.data.get("Lobbies")
		for l: Variant in list if list is Array else []:
			if l is Dictionary: _fab.ask("/Lobby/LeaveLobby", {LobbyId = str(l.get("LobbyId", "")), MemberEntity = _fab.me})
	if a.ok: a = await _fab.ask("/Lobby/CreateLobby", {MaxPlayers = Net.MOST, Owner = _fab.me, Members = [{MemberEntity = _fab.me, MemberData = {}}], AccessPolicy = "Public",
			UseConnections = false, OwnerMigrationPolicy = "None", RestrictInvitesToLobbyOwner = true, SearchData = _search_data(), LobbyData = {}})
	_busy = false
	if a.ok: lobby = str(a.data.get("LobbyId", ""))
	if state == SHUT: _leave()          # changed your mind meanwhile
	elif a.ok:
		state = OPEN
		_look_in = 3.0
		_pulse_in = PULSE
	elif state == TRYING: _shut(a.words)
	else: _look_in = 20.0

## Who's left an offer?
func _look() -> void:
	var _keep := self
	_busy = true
	var a := await _fab.ask("/Lobby/GetLobby", {LobbyId = lobby})
	_busy = false
	_look_in = maxf(LOOK, _fab.wait_for("/Lobby/GetLobby"))
	if state == SHUT: return
	if a.error == "LobbyDoesNotExist":      # PlayFab dropped it. Put it back, with the same code
		_make()
		return
	var it: Variant = a.data.get("Lobby")
	if not a.ok or not it is Dictionary or not it.get("Members") is Array: return
	var here := {}
	for m: Variant in it.Members:
		if not m is Dictionary or not m.get("MemberEntity") is Dictionary: continue
		var id := str(m.MemberEntity.get("Id", ""))
		here[id] = true
		var data: Variant = m.get("MemberData")
		if id == _fab.me.Id or not data is Dictionary or not data.get("tag") is String: continue
		var known := _peers.filter(func(p: Peer) -> bool: return p.member.get("Id") == id)
		if known.any(func(p: Peer) -> bool: return p.tag == data.tag): continue
		for old: Peer in known: _end(old)
		if _peers.size() >= Net.MOST - 1: continue
		var p := Peer.new()
		p.member = {Id = id, Type = str(m.MemberEntity.get("Type", "title_player_account"))}
		p.tag = data.tag
		p.who = _next
		_next += 1
		if p.start(false) and p.take(_joined(data)): _peers.append(p)
		else: p.close()
	for p: Peer in _peers.duplicate():
		if not p.open and not here.has(p.member.Id): _end(p)

func busy_with_someone() -> bool: return not _peers.is_empty()

## Puts up answers, and says the room is still there.
func _write() -> void:
	var _keep := self
	_busy = true
	var what := {LobbyId = lobby, SearchData = _search_data(), MembershipLock = "Locked" if card.full else "Unlocked"}
	_pulse_in = PULSE
	var room := 3800            # letters that fit
	var sent := {}
	for id: String in _post:
		if _post[id].length() > room: continue
		room -= _post[id].length()
		sent[id] = _post[id]
	if not sent.is_empty(): what.LobbyData = sent
	var gone := _tidy.filter(func(id: String) -> bool: return not _post.has(id))
	if not gone.is_empty(): what.LobbyDataToDelete = gone
	var a := await _fab.ask("/Lobby/UpdateLobby", what)
	_busy = false
	if a.ok:
		for id: String in sent:
			if _post.get(id) == sent[id]: _post.erase(id)
		for id: String in gone: _tidy.erase(id)
	else: _pulse_in = 5.0

func _end(p: Peer) -> void:
	_peers.erase(p)
	if p.open: left.append(p.who)
	p.close()
	_post.erase(p.member.Id)
	_tidy.append(p.member.Id)

# --- Joining one

## {id, way in, name, count, playing}, from rooms().
static func join(fab: PlayFab, room: Dictionary) -> Online:
	var l := Online.new()
	l._fab = fab
	l.lobby = room.get("id", "")
	l._go_in(room)
	return l

static func join_code(fab: PlayFab, digits: String) -> Online: return join(fab, {code = digits})

## Rooms that are open now, the busiest first. Give a code to look for just that one.
static func rooms(fab: PlayFab, digits := "") -> Array:       # [what went wrong or "", rooms]
	var hi := await fab.hello()         # which also tells us PlayFab's time
	if not hi.ok: return [hi.words, []]
	var filter := "string_key1 eq '%s' and number_key1 ge %d" % [KIND % Net.VERSION, fab.minutes() - STALE]
	if digits != "": filter += " and string_key2 eq '%s'" % digits
	else: filter += " and string_key3 eq 'open' and lobby/memberCountRemaining gt 0 and lobby/membershipLock eq 'Unlocked'"
	var a := await fab.ask("/Lobby/FindLobbies", {Filter = filter, OrderBy = "lobby/memberCount desc", Pagination = {PageSizeRequested = 20}})
	if not a.ok: return [a.words, []]
	var out := []
	var list: Variant = a.data.get("Lobbies")
	for r: Variant in list if list is Array else []:
		if not r is Dictionary or not r.get("SearchData") is Dictionary or not r.get("Owner") is Dictionary: continue
		if r.Owner.get("Id") == fab.me.Id: continue         # your own, from before
		out.append({id = str(r.get("LobbyId", "")), way_in = str(r.get("ConnectionString", "")), name = Net.clean_name(str(r.SearchData.get("string_key4", ""))),
			count = int(r.get("CurrentPlayers", 1)), locked = r.get("MembershipLock") == "Locked", playing = str(r.SearchData.get("number_key2", "0")).to_float() > 0.0})
	return ["", out]

func _go_in(room: Dictionary) -> void:
	var _keep := self
	_busy = true
	var p := Peer.new()
	p.tag = Crypto.new().generate_random_bytes(6).hex_encode()
	if not p.start(true):
		_shut("THIS HEADSET CAN'T CONNECT ONLINE")
		return
	_peers = [p]
	if room.has("code"):
		var found: Array = await Online.rooms(_fab, room.code)
		if state == SHUT: return
		if found[0] != "" or found[1].is_empty():
			_shut(found[0] if found[0] != "" else "NO ROOM HAS THAT CODE")
			return
		room = found[1][0]
		if room.locked:
			_shut("THAT ROOM IS FULL")
			return
		lobby = room.id
	while p.note == "" and state != SHUT:
		if p.age > 10.0: _shut("THIS HEADSET CAN'T CONNECT ONLINE")
		await _fab.get_tree().process_frame
	if state == SHUT: return
	var mine := {tag = p.tag}
	for i in ceili(p.note.length() / float(PIECE)): mine["n%d" % i] = p.note.substr(i * PIECE, PIECE)
	var a := await _fab.ask("/Lobby/JoinLobby", {ConnectionString = room.way_in, MemberEntity = _fab.me, MemberData = mine})
	if a.error == "LobbyPlayerAlreadyJoined":       # from before the game was shut. A new offer will do
		a = await _fab.ask("/Lobby/UpdateLobby", {LobbyId = lobby, MemberEntity = _fab.me, MemberData = mine})
	if a.ok and a.data.get("LobbyId") is String: lobby = a.data.LobbyId
	_inside = a.ok
	_busy = false
	if state == SHUT:
		if _inside: _leave()
	elif not a.ok: _shut(a.words)
	else: _look_in = LOOKS[0]

func _look_for_answer() -> void:
	var _keep := self
	_busy = true
	var a := await _fab.ask("/Lobby/GetLobby", {LobbyId = lobby})
	_busy = false
	if state != TRYING: return
	_looks += 1
	var p := _peers[0]
	var it: Variant = a.data.get("Lobby")
	if a.ok and it is Dictionary and it.get("LobbyData") is Dictionary:
		var answer := str(it.LobbyData.get(_fab.me.Id, ""))
		if answer.begins_with(p.tag + ":"):
			p.age = 0.0
			_looks = -1         # that's all we needed
			if not p.take(answer.substr(p.tag.length() + 1)): _shut("COULDN'T REACH THAT ROOM")
			return
		if not it.get("Owner") is Dictionary: _shut("THAT ROOM HAS CLOSED")
	elif a.error in ["LobbyDoesNotExist", "LobbyPlayerNotPresent"]: _shut(a.words)
	if _looks >= LOOKS.size(): _shut("NOBODY ANSWERED IN THAT ROOM")
	else: _look_in = maxf(LOOKS[_looks], _fab.wait_for("/Lobby/GetLobby"))

# --- Either way

static func _joined(data: Dictionary) -> String:
	var out := ""
	for i in 5: out += str(data.get("n%d" % i, ""))
	return out

func poll(dt: float) -> void:
	if state == SHUT: return
	_look_in -= dt
	_pulse_in -= dt
	for p: Peer in _peers.duplicate():
		var was := p.open
		p.poll(dt)
		if _hosting:
			if p.note != "" and p.tag != "" and not p.has_meta("posted"):
				p.set_meta("posted", true)
				_post[p.member.Id] = p.tag + ":" + p.note
				_tidy.erase(p.member.Id)
			if p.open and not was:
				came.append(p.who)
				_tidy.append(p.member.Id)
			if p.gone() or (not p.open and p.age > 60.0):
				_kick(p)
				continue
		for data in p.hear(): got.append([p.who if _hosting else 0, data])
	if _hosting:
		if _busy or lobby == "":
			if state == OPEN and not _busy and _look_in < 0.0: _make()
		elif not _post.is_empty() and _fab.wait_for("/Lobby/UpdateLobby") <= 0.0: _write()
		elif _look_in < 0.0: _look()
		elif _pulse_in < 0.0 or (card != _shown and _pulse_in < PULSE - 8.0): _write()
		return
	var p := _peers[0]
	if state == OPEN:
		if p.gone(): _shut("LOST THE CONNECTION")
	elif p.open: state = OPEN
	elif _looks < 0:
		if p.gone() or p.age > 25.0: _shut("COULDN'T GET THROUGH TO THAT ROOM.\nYOUR INTERNET OR THEIRS WON'T ALLOW IT")
	elif not _busy and lobby != "" and _look_in < 0.0: _look_for_answer()

func _kick(p: Peer) -> void:
	_end(p)
	_fab.ask("/Lobby/RemoveMember", {LobbyId = lobby, MemberEntity = p.member, PreventRejoin = false})

func send(to: int, data: PackedByteArray, sure: bool) -> void:
	for p in _peers:
		if not _hosting or to == 0 or p.who == to: p.say(data, sure)

func drop(who: int) -> void:
	for p: Peer in _peers.duplicate():
		if p.who == who: _kick(p)

func _shut(words: String) -> void:
	why = words
	close()

func _leave() -> void:
	if lobby != "": _fab.ask("/Lobby/LeaveLobby", {LobbyId = lobby, MemberEntity = _fab.me})

func close() -> void:
	if state == SHUT: return
	state = SHUT
	for p in _peers: p.close()
	if _inside or (_hosting and lobby != ""): _leave()
