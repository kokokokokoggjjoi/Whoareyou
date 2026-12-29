class_name Link
extends RefCounted
## One way of reaching other headsets. A host can have several open at once.
## Whoever is on the other end has a number. A guest only ever talks to the host, which is 0.

enum { TRYING, OPEN, SHUT }

var state := TRYING
var why := ""                   # it shut
var came: Array[int] = []       # who has turned up, who has gone, and what they sent: [who, bytes]
var left: Array[int] = []
var got: Array[Array] = []

func poll(_dt: float) -> void: pass
## 0 is everyone, or the host. "sure" means it must arrive, and in order.
func send(_to: int, _data: PackedByteArray, _sure: bool) -> void: pass
func drop(_who: int) -> void: pass
func close() -> void: state = SHUT

## Straight to each other, on the same Wi-Fi.
class Near extends Link:
	const PORT := 27960
	const TRIES := 5            # ports, in case one is taken
	var port := PORT
	var _peer := ENetMultiplayerPeer.new()
	var _hosting := false
	var _waited := 0.0

	static func host(most: int) -> Near:
		var l := Near.new()
		l._hosting = true
		for i in TRIES:
			l.port = PORT + i
			if l._peer.create_server(l.port, most) == OK:
				l.state = OPEN
				l._peer.peer_connected.connect(func(who: int) -> void: l.came.append(who))
				l._peer.peer_disconnected.connect(func(who: int) -> void: l.left.append(who))
				return l
		l.shut("COULDN'T OPEN A ROOM ON THIS WI-FI")
		return l

	static func join(address: String, port_: int) -> Near:
		var l := Near.new()
		if l._peer.create_client(address, port_) != OK: l.shut("COULDN'T REACH THAT ROOM")
		return l

	func shut(words: String) -> void:
		state = SHUT
		why = words

	func poll(dt: float) -> void:
		if state == SHUT: return
		_peer.poll()
		if not _hosting:
			var now := _peer.get_connection_status()
			if now == MultiplayerPeer.CONNECTION_CONNECTED: state = OPEN
			elif now == MultiplayerPeer.CONNECTION_DISCONNECTED:
				shut("THE ROOM CLOSED" if state == OPEN else "COULDN'T REACH THAT ROOM")
				return
			elif state == TRYING:
				_waited += dt
				if _waited > 8.0:
					close()
					why = "COULDN'T REACH THAT ROOM"
					return
		while _peer.get_available_packet_count() > 0:
			var who := _peer.get_packet_peer()
			got.append([who if _hosting else 0, _peer.get_packet()])

	func send(to: int, data: PackedByteArray, sure: bool) -> void:
		if state != OPEN: return
		if _hosting and (_peer.host == null or _peer.host.get_peers().is_empty()): return
		_peer.set_target_peer(to if _hosting else 1)
		_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if sure else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
		_peer.put_packet(data)

	func drop(who: int) -> void:
		if state == OPEN and _peer.host != null and _peer.get_peer(who) != null: _peer.get_peer(who).peer_disconnect_later()

	func close() -> void:
		if state != SHUT:
			if _peer.host != null: _peer.host.flush()
			_peer.close()
		state = SHUT

## Through the relay in server/, for people who aren't on the same Wi-Fi.
class Far extends Link:
	const PATIENCE := 75.0      # a free server that has gone to sleep takes a while to wake up
	const FULL := 48000         # bytes waiting to go. Past this, only what must arrive is sent
	var _peer := WebSocketPeer.new()
	var _address := ""
	var _hosting := false
	var _waited := 0.0
	var _again := 0.0

	static func to(server: String, code: String, hosting: bool) -> Far:
		var l := Far.new()
		l._hosting = hosting
		l._address = "%s/%s?code=%s" % [server.trim_suffix("/"), "host" if hosting else "join", code]
		l._dial()
		return l

	func _dial() -> void:
		_peer = WebSocketPeer.new()
		_peer.inbound_buffer_size = 1 << 19
		_peer.outbound_buffer_size = 1 << 19
		_peer.max_queued_packets = 4096
		_peer.handshake_headers = PackedStringArray()
		if _peer.connect_to_url(_address) != OK: _give_up("COULDN'T REACH THE SERVER")

	func _give_up(words: String) -> void:
		if state != SHUT and why == "": why = words
		state = SHUT

	func poll(dt: float) -> void:
		if state == SHUT: return
		_waited += dt
		_peer.poll()
		if _peer.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			if state == OPEN: _give_up("LOST THE CONNECTION")
			elif _waited > PATIENCE: _give_up("COULDN'T REACH THE SERVER")
			else:               # it may still be waking up
				_again += dt
				if _again > 2.0:
					_again = 0.0
					_dial()
			return
		if state == TRYING and _waited > PATIENCE:
			_peer.close()
			_give_up("COULDN'T REACH THE SERVER")
			return
		while _peer.get_available_packet_count() > 0:
			var data := _peer.get_packet()
			if _peer.was_string_packet(): _word(data.get_string_from_utf8())
			elif not _hosting: got.append([0, data])
			elif data.size() > 1: got.append([data[0], data.slice(1)])

	## The relay itself has something to say.
	func _word(words: String) -> void:
		var part := words.split(" ")
		match part[0]:
			"open": state = OPEN
			"came": if part.size() > 1: came.append(int(part[1]))
			"left": if part.size() > 1: left.append(int(part[1]))
			"none": _give_up("NO ROOM HAS THAT CODE")
			"full": _give_up("THAT ROOM IS FULL")
			"taken": _give_up("taken")
			"slow": _give_up("TOO MANY TRIES. WAIT A MINUTE")
			"closed": _give_up("THE ROOM CLOSED")

	func send(to: int, data: PackedByteArray, sure: bool) -> void:
		if state != OPEN or (not sure and _peer.get_current_outbound_buffered_amount() > FULL): return
		if _hosting:
			var out := PackedByteArray([to])
			out.append_array(data)
			_peer.send(out, WebSocketPeer.WRITE_MODE_BINARY)
		else: _peer.send(data, WebSocketPeer.WRITE_MODE_BINARY)

	func drop(who: int) -> void:
		if state == OPEN: _peer.send_text("drop %d" % who)

	func close() -> void:
		if state != SHUT: _peer.close()
		state = SHUT
