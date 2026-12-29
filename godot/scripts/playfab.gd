class_name PlayFab
extends Node
## Microsoft PlayFab, through its plain web addresses: signing in, and its list of rooms, which it calls lobbies.
## https://learn.microsoft.com/gaming/playfab/multiplayer/lobby

## Your game's title ID, from PlayFab's Game Manager, for example "A1B2C". Empty means no playing online.
## It isn't a secret. The "secret key" on the same site is, and must never be put in a game.
const TITLE := ""

const PATIENCE := 12.0          # seconds before a question counts as unanswered
const WINDOW := 121.5           # two minutes, and a bit for the journey
const MOST := {"/Lobby/GetLobby": 12, "/Lobby/UpdateLobby": 18, "/Lobby/FindLobbies": 12}      # questions in that many seconds
const WORDS := {
	AccountBanned = "YOU'VE BEEN BANNED FROM PLAYING ONLINE", IpAddressBanned = "YOU'VE BEEN BANNED FROM PLAYING ONLINE",
	APIClientRequestRateLimitExceeded = "TOO MANY TRIES.\nWAIT A MINUTE", LobbyRateLimitExceeded = "TOO MANY TRIES.\nWAIT A MINUTE",
	LobbyDoesNotExist = "THAT ROOM HAS CLOSED", LobbyPlayerNotPresent = "THAT ROOM HAS CLOSED",
	LobbyNotJoinable = "THAT ROOM IS FULL", LobbyMemberCannotRejoin = "YOU CAN'T GO BACK TO THAT ROOM",
	InvalidTitleId = "THIS GAME'S PLAYFAB TITLE ID\nISN'T RIGHT", TitleNotActivated = "THIS GAME'S PLAYFAB TITLE\nISN'T TURNED ON",
	PlayerCreationDisabled = "PLAYFAB ISN'T LETTING THIS GAME\nSIGN UP NEW PLAYERS",
	Offline = "COULDN'T REACH PLAYFAB.\nIS THE HEADSET ONLINE?",
}

class Answer:
	var ok := false
	var data := {}
	var error := ""             # PlayFab's own name for what went wrong
	var words := ""             # the same, for the board

var me := {}                    # who PlayFab says you are: {Id, Type}
var record: Record
var _token := ""
var _signing := false
var _clock := 0.0               # seconds since you first went online
var _ahead := 0.0               # how much later PlayFab's clock is than this one
var _asked := {}                # path: when, for each of the latest questions
var _held := {}                 # path: when PlayFab will listen again

signal _signed(answer: Answer)

static func title() -> String: return OS.get_environment("MONKEY_TITLE") if OS.has_environment("MONKEY_TITLE") else TITLE

## Tests put a pretend PlayFab here.
static func address() -> String:
	return OS.get_environment("MONKEY_PLAYFAB") if OS.has_environment("MONKEY_PLAYFAB") else "https://%s.playfabapi.com" % title().to_lower()

static func ready_to_use() -> bool: return title() != ""

func _process(dt: float) -> void: _clock += dt

## Minutes since the start of 2025 by PlayFab's clock, so headsets with the wrong time still agree.
func minutes() -> int: return int((Time.get_unix_time_from_system() + _ahead - 1735689600.0) / 60.0)

## Seconds until this question can be asked without PlayFab turning it down.
func wait_for(path: String) -> float:
	var now := _clock
	var wait: float = _held.get(path, 0.0) - now
	var asked: Array = _asked.get(path, [])
	while not asked.is_empty() and asked[0] < now - WINDOW: asked.pop_front()
	if MOST.has(path) and asked.size() >= MOST[path]: wait = maxf(wait, asked[0] + WINDOW - now)
	return maxf(0.0, wait)

## Asks PlayFab something, signing in first if need be. Use with await.
func ask(path: String, what: Dictionary) -> Answer:
	for go in 2:
		var hi := await hello()
		if not hi.ok: return hi
		var a := await _patiently(path, what, _token)
		if not a.error in ["EntityTokenExpired", "EntityTokenInvalid", "EntityTokenRevoked", "NotAuthenticated"]: return a
		_token = ""             # it only lasts a day
	return _failed("NotAuthenticated")

## Signs in, unless you already are.
func hello() -> Answer:
	if _token != "": return _fine({})
	if _signing: return await _signed
	_signing = true
	if record.settings.player == "":        # a made-up name for this copy of the game. It says nothing about you
		record.settings.player = Crypto.new().generate_random_bytes(16).hex_encode()
		record.write()
	var a := await _patiently("/Client/LoginWithCustomID", {TitleId = title(), CustomId = record.settings.player, CreateAccount = true}, "")
	if a.ok:
		var got: Variant = a.data.get("EntityToken")
		if got is Dictionary and got.get("EntityToken") is String and got.get("Entity") is Dictionary:
			_token = got.EntityToken
			me = {Id = str(got.Entity.get("Id", "")), Type = str(got.Entity.get("Type", "title_player_account"))}
		else: a = _failed("Unreadable")
	_signing = false
	_signed.emit(a)
	return a

## Asks again when the trouble looks likely to pass.
func _patiently(path: String, what: Dictionary, token: String) -> Answer:
	var a: Answer
	var safe := not path.ends_with("/CreateLobby")      # two of those would make two rooms
	for go in 3:
		var wait := wait_for(path)
		if wait > 15.0: return _failed("APIClientRequestRateLimitExceeded")
		if wait > 0.0: await get_tree().create_timer(wait).timeout
		a = await _once(path, what, token)
		if a.ok or not a.error in ["APIClientRequestRateLimitExceeded", "LobbyRateLimitExceeded", "Offline", "Busy"]: return a
		if a.error in ["Offline", "Busy"]:
			if not safe: return a
			await get_tree().create_timer(1.0 + go * 2.0).timeout
	return a

func _once(path: String, what: Dictionary, token: String) -> Answer:
	var line := HTTPRequest.new()
	line.timeout = PATIENCE
	line.use_threads = true         # so connecting never holds up a frame
	line.body_size_limit = 1 << 20
	line.max_redirects = 0
	add_child(line)
	var headers := PackedStringArray(["Content-Type: application/json"])
	if token != "": headers.append("X-EntityToken: " + token)
	if not _asked.has(path): _asked[path] = []
	_asked[path].append(_clock)
	if line.request(address() + path, headers, HTTPClient.METHOD_POST, JSON.stringify(what)) != OK:
		line.queue_free()
		return _failed("Offline")
	var back: Array = await line.request_completed
	line.queue_free()
	if back[0] != HTTPRequest.RESULT_SUCCESS: return _failed("Offline")
	var wait := 0.0
	for h: String in back[2]:
		if h.to_lower().begins_with("date:"): _ahead = _read_date(h.substr(5).strip_edges(), _ahead)
		elif h.to_lower().begins_with("retry-after:"): wait = float(h.substr(12))
	var said: Variant = JSON.parse_string(back[3].get_string_from_utf8())
	if back[1] == 429:
		if said is Dictionary: wait = maxf(wait, float(said.get("retryAfterSeconds", 0.0)))
		_held[path] = _clock + clampf(wait, 1.0, WINDOW)
	if said is Dictionary and back[1] == 200 and said.get("data") is Dictionary: return _fine(said.data)
	if back[1] == 408 or back[1] >= 500: return _failed("Busy")
	return _failed(str(said.error) if said is Dictionary and said.has("error") else "APIClientRequestRateLimitExceeded" if back[1] == 429 else "Unreadable")

static func _fine(data: Dictionary) -> Answer:
	var a := Answer.new()
	a.ok = true
	a.data = data
	return a

static func _failed(error: String) -> Answer:
	var a := Answer.new()
	a.error = error
	a.words = WORDS.get(error, "PLAYFAB SAYS NO\n(%s)" % error.left(40))
	return a

## "Tue, 29 Dec 2026 12:00:00 GMT". Returns how far ahead of this headset that is.
static func _read_date(text: String, otherwise: float) -> float:
	var part := text.split(" ", false)
	var month := "JanFebMarAprMayJunJulAugSepOctNovDec".find(part[2]) if part.size() > 4 else -1
	if month < 0: return otherwise
	return Time.get_unix_time_from_datetime_string("%s-%02d-%02dT%s" % [part[3], month / 3 + 1, int(part[1]), part[4]]) - Time.get_unix_time_from_system()
