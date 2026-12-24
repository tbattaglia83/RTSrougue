extends Node
## Online co-op: hosting, joining, who is here, what to do when somebody's connection drops, and the three kinds
## of message the game needs, all plain bytes. It knows nothing about the game: coop.gd joins the two.
##
##   guest to host     send_command(bytes)           arrives as command_received(player id, bytes)
##   host to guests    send_snapshot(bytes)          arrives as snapshot_received(bytes)
##                     send_full_state(bytes, id)    arrives as full_state_received(bytes), any size
##
## Everything arrives, once and in order, also after a cut. The host answers snapshot_due with a snapshot. If its
## line can't keep up, snapshot_due comes less often. The relay's daily limit counts messages, not bytes:
## hours of play a day = 555 / messages per second.
##
## Switches for tests, after "--":  --relay=ws://127.0.0.1:8787  --name=Ana  --port=0 (host by code only)

## The players or the settings in the lobby changed.
signal roster_changed
## The host's code arrived, changed or was lost. See code() and code_failed().
signal code_changed
## The host pressed Start, or this copy was let into a game that is already running. Comes on every copy, with
## what choose() was last given.
signal started(settings: Dictionary)
## Joining failed, or the session is over. Not sent after leave(). The message is for the player to read.
signal ended(message: String)
## Something the host should know that ends nothing.
signal notice(message: String)
## Only on the host, while playing: someone new was let in, or is gone for good.
signal player_joined(id: int)
signal player_left(id: int, who: String)
## Someone was cut off, or is back. See waiting_for().
signal waiting_changed
signal command_received(from: int, data: PackedByteArray)
signal snapshot_due
signal snapshot_received(data: PackedByteArray)
signal full_state_received(data: PackedByteArray)

enum State {OFF, JOINING, LOBBY, PLAYING}

const Link := preload("res://scripts/net/relay_link.gd")
const MAX_PLAYERS := 3          # also in relay/src/relay.js, as MAX_GUESTS
const PORT := 7777              # for joining by address
const NAME_LENGTH := 14
const NAME_FILE := "user://name.txt"
const BUILD_FILE := "res://scripts/net/build_id.gd"
## Raise this when the messages change, so that older copies are told instead of misunderstanding them.
const PROTOCOL := 2
const SNAPSHOT_STEPS := 4       # physics steps between snapshots: 7.5 a second
## Commands given within this many seconds of each other travel together
const COMMAND_EVERY := 0.1
const MOST_COMMANDS := 64
const BIGGEST_COMMAND := 16000
## The host takes this many commands a second from each guest, and this many in one go. The rest is dropped.
const COMMAND_RATE := 20.0
const COMMAND_BURST := 60.0
## Seconds to wait for an answer, and then to be let in
const ANSWER_WAIT := 12.0
const HELLO_WAIT := 6.0
## The clock runs this slowly while everyone waits. Not 0, so that nothing divides by zero.
const STANDSTILL := 0.0001

const OLD_VERSION := "Your versions of the game are different.\nEveryone needs the newest download."
const NO_RELAY := "The join code service didn't answer.\nCheck your internet connection, then try again."
const SHUT := "That game is full."

var state := State.OFF
## Player id -> name, the same on every copy. The host is 1.
var players := {}
## Player id -> seat, 0 to 2, the same on every copy. The host has 0. Someone who comes back under the same name
## gets the same seat, though their id is a new one.
var seats := {}
## What the host picked in the lobby
var settings := {}
var my_name := "Player"
## For tests: a relay other than the usual one, another version, and not touching the clock
var by_way_of := ""
var version_is := ""
## Set by the game: copies where this differs can't play together
var game_version := ""
var keep_clock := false

var _port := PORT
var _host := false
var _peer: CodePeer             # not set for a guest who joined by address
var _attempt := 0               # goes up with every join or leave, so a late timer knows it is out of date
var _others_away: Array = []    # guest: other guests who were cut off, as the host tells it
var _others_until := 0          # and when the wait for them ends
var _was_waiting := false
var _last := 0
var _steps := 0
var _since_command := 0.0
var _commands: Array = []
var _allowance := {}            # host: guest -> [commands left, when that was]
var _seat_of := {}              # host: name -> the seat they had
var _counts: Array = []         # [time, messages so far], for the last ten seconds


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FileAccess.file_exists(NAME_FILE):
		my_name = clean_name(FileAccess.get_file_as_string(NAME_FILE))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--name="):
			my_name = clean_name(a.substr(7))
		elif a.begins_with("--port="):
			_port = int(a.substr(7))
	_last = Time.get_ticks_msec()
	# Guests only ever talk to the host
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_host_gone)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if DisplayServer.get_name() != "headless":
		add_child(WaitCard.new())


func _exit_tree() -> void:
	if _peer != null:
		_peer.close()   # says goodbye, so nobody waits for this player


## Whether there is a relay to play through.
static func available() -> bool:
	return Link.address() != ""


# --------------------------------------------------------------------- getting together
func host() -> bool:
	leave()
	var peer := CodePeer.new()
	peer.by_way_of = by_way_of
	var err := peer.host(_port, MAX_PLAYERS - 1)
	if err != OK:
		ended.emit("Couldn't host a game: %s." % error_string(err))
		return false
	_host = true
	_peer = peer
	peer.code_changed.connect(func(_c): code_changed.emit())
	peer.waiting_changed.connect(_on_waiting)
	multiplayer.multiplayer_peer = peer
	state = State.LOBBY
	players = {1: my_name}
	seats = {1: 0}
	roster_changed.emit()
	return true


## Takes a join code or an address (192.168.1.5 or 192.168.1.5:7777). What went wrong comes with ended.
func join(typed: String) -> void:
	leave()
	typed = typed.strip_edges()
	var code_typed := CodePeer.read_code(typed)
	if typed == "":
		ended.emit("Type the code your friend reads out.")
		return
	if code_typed != "":
		if not CodePeer.could_be_code(code_typed):
			ended.emit(("Codes have %d letters, and that is %d.\nCheck it with your friend." % [CodePeer.CODE_LENGTH, code_typed.length()])
				if code_typed.length() != CodePeer.CODE_LENGTH
				else "%s can't be right: codes only use the letters\n%s. Check it with your friend." % [code_typed, " ".join(CodePeer.LETTERS.split())])
			return
		_peer = CodePeer.new()
		_peer.by_way_of = by_way_of
		_peer.waiting_changed.connect(_on_waiting)
		if _peer.join(code_typed) != OK:
			_peer = null
			ended.emit(NO_RELAY)
			return
		multiplayer.multiplayer_peer = _peer
	else:
		var direct := ENetMultiplayerPeer.new()
		var port := int(typed.get_slice(":", 1)) if typed.count(":") == 1 else PORT
		if direct.create_client(typed.get_slice(":", 0), port) != OK:
			ended.emit("%s isn't a join code or an address." % typed.left(40))
			return
		direct.peer_connected.connect(func(id): CodePeer.be_patient(direct, id))
		multiplayer.multiplayer_peer = direct
	state = State.JOINING
	var attempt := _attempt
	await _patience(ANSWER_WAIT)
	if attempt == _attempt and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING:
		end(NO_RELAY if _peer != null else "No answer from %s.\nCheck the address, and that your friend is hosting." % typed.left(40))


## Host, in the lobby: things everyone should see before the start, such as the difficulty.
func choose(what: Dictionary) -> void:
	if _host and state == State.LOBBY:
		settings = what
		_tell_roster()


func can_start() -> bool:
	return _host and state == State.LOBBY and players.size() > 1 and waiting_for().is_empty()


## Friends can still join later with the same code, if there is a seat.
func start() -> void:
	if can_start():
		_net_start.rpc(settings)


## Leaves on purpose, or clears up afterwards. Safe to call at any time.
func leave() -> void:
	_attempt += 1
	var was := state
	if was != State.OFF and _peer == null:
		multiplayer.multiplayer_peer.close()
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	state = State.OFF
	_host = false
	players = {}
	seats = {}
	settings = {}
	_others_away = []
	_commands = []
	_allowance = {}
	_seat_of = {}
	_counts = []
	_on_waiting()
	if was != State.OFF:
		roster_changed.emit()


func online() -> bool:
	return state != State.OFF


## Whether this copy decides what happens: the host, or anyone playing alone.
func in_charge() -> bool:
	return _host or state == State.OFF


func is_guest() -> bool:
	return not in_charge()


func my_id() -> int:
	return multiplayer.get_unique_id() if online() else 1


func name_of(id: int) -> String:
	return players.get(id, "a friend")


## The code friends can join with, or "" when there isn't one (yet).
func code() -> String:
	return _peer.code if _host else ""


## Hosting, but the join code service doesn't answer. It keeps trying.
func code_failed() -> bool:
	return _host and _peer.relay_down


func rename(to: String) -> void:
	my_name = clean_name(to)
	var f := FileAccess.open(NAME_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(my_name)


static func clean_name(s: String) -> String:
	var out := ""
	for c in s.left(200):
		if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127:
			out += c
	out = out.strip_edges().left(NAME_LENGTH).strip_edges()
	return out if out != "" else "Player"


# --------------------------------------------------------------------- what the game sends
func send_command(data: PackedByteArray) -> void:
	if is_guest() and state == State.PLAYING:
		_commands.append(data)


## Host, in answer to snapshot_due.
func send_snapshot(data: PackedByteArray) -> void:
	if _host and state == State.PLAYING and not multiplayer.get_peers().is_empty():
		_net_snapshot.rpc(data)


## Host. Everything about a stage, for one guest or (0) all of them.
func send_full_state(data: PackedByteArray, to := 0) -> void:
	if _host and state == State.PLAYING and not multiplayer.get_peers().is_empty():
		_net_full.rpc_id(to, data)


## Host: messages through the relay per second, from everyone together, over the last ten seconds.
func messages_per_second() -> float:
	if _counts.size() < 2:
		return 0.0
	return (_counts[-1][1] - _counts[0][1]) * 1000.0 / maxf(_counts[-1][0] - _counts[0][0], 1.0)


func _process(_delta: float) -> void:
	# Its own clock, because the game's stands still while everyone waits
	var now := Time.get_ticks_msec()
	var delta := minf((now - _last) / 1000.0, 0.25)
	_last = now
	if state != State.PLAYING:
		return
	_since_command += delta
	if _peer != null and (_counts.is_empty() or now - _counts[-1][0] >= 1000):
		_counts.append([now, _peer.tally.sent + _peer.tally.heard])
		if _counts.size() > 11:
			_counts.pop_front()
	if not _host and not _commands.is_empty() and _since_command >= COMMAND_EVERY:
		_since_command = 0.0
		_net_commands.rpc_id(1, _commands.slice(0, MOST_COMMANDS))
		_commands = _commands.slice(MOST_COMMANDS)


## In step with the game's own clock, so that snapshots are evenly apart in game time. Runs while paused, too.
func _physics_process(_delta: float) -> void:
	if not _host or state != State.PLAYING or players.size() < 2 or not waiting_for().is_empty():
		return
	_steps += 1
	if _steps >= SNAPSHOT_STEPS and not _peer.behind():
		_steps = 0
		snapshot_due.emit()


func _allowed(from: int) -> bool:
	var now := Time.get_ticks_msec()
	var a: Array = _allowance.get(from, [COMMAND_BURST, now])
	var left := minf(COMMAND_BURST, a[0] + (now - a[1]) / 1000.0 * COMMAND_RATE)
	_allowance[from] = [left - 1.0 if left >= 1.0 else left, now]
	return left >= 1.0


@rpc("any_peer", "reliable")
func _net_commands(list: Array) -> void:
	var from := multiplayer.get_remote_sender_id()
	if not _host or state != State.PLAYING or not players.has(from) or list.size() > MOST_COMMANDS:
		return
	for c in list:
		if c is PackedByteArray and c.size() <= BIGGEST_COMMAND and _allowed(from):
			command_received.emit(from, c)


@rpc("authority", "reliable")
func _net_snapshot(data: PackedByteArray) -> void:
	if state == State.PLAYING:
		snapshot_received.emit(data)


@rpc("authority", "reliable")
func _net_full(data: PackedByteArray) -> void:
	if state == State.PLAYING:
		full_state_received.emit(data)


# --------------------------------------------------------------------- saying hello
## Which download this is. tools/build.sh fills it in. A copy run from the project has none, and may play with any
## download that uses the same messages.
func version() -> String:
	if version_is != "":
		return version_is
	var build := ""
	if ResourceLoader.exists(BUILD_FILE):
		build = load(BUILD_FILE).ID
	return "%d.%s/%s" % [PROTOCOL, game_version, build]


static func versions_fit(a: String, b: String) -> bool:
	if a.get_slice("/", 0) != b.get_slice("/", 0):
		return false
	var x := a.get_slice("/", 1)
	var y := b.get_slice("/", 1)
	return x == y or x == "" or y == ""


func _on_connected() -> void:
	var attempt := _attempt
	_hello.rpc_id(1, my_name, version())
	await _patience(HELLO_WAIT)
	if attempt == _attempt and state == State.JOINING:
		end(OLD_VERSION)


## An old and a new game must both understand this one and _net_refused, so never change their shape.
@rpc("any_peer", "reliable")
func _hello(who: String, their_version: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not _host or players.has(id):
		return
	var why := ""
	if not versions_fit(version(), their_version):
		why = "version"
		notice.emit("%s tried to join, but has a different version of the game. Everyone needs the newest download." % clean_name(who))
	else:
		# Whoever was cut off and has started the game again: their old place is theirs
		var old: Variant = players.find_key(clean_name(who))
		if old != null and _peer.away.has(old):
			multiplayer.multiplayer_peer.disconnect_peer(old)
		if players.size() >= MAX_PLAYERS:
			why = "shut"
	if why != "":
		_net_refused.rpc_id(id, why)
		_show_out(id, 1.0)
		return
	var fresh := clean_name(who)
	var n := 2
	while fresh in players.values():
		fresh = "%s %d" % [clean_name(who).left(NAME_LENGTH - 2), n]
		n += 1
	players[id] = fresh
	var free := range(1, MAX_PLAYERS).filter(func(s): return s not in seats.values())
	var unclaimed := free.filter(func(s): return s not in _seat_of.values())
	var had: int = _seat_of.get(fresh, 0)
	seats[id] = had if had in free else (unclaimed if not unclaimed.is_empty() else free)[0]
	_seat_of[fresh] = seats[id]
	_tell_roster()
	if state == State.PLAYING:
		player_joined.emit(id)


## Frees the place of someone who wasn't let in.
func _show_out(id: int, after: float) -> void:
	var attempt := _attempt
	await _patience(after)
	if attempt == _attempt and id in multiplayer.get_peers() and not players.has(id):
		multiplayer.multiplayer_peer.disconnect_peer(id)


@rpc("authority", "reliable")
func _net_refused(why: String) -> void:
	end_soon(OLD_VERSION if why == "version" else SHUT)


func _tell_roster() -> void:
	_net_roster.rpc(players, seats, settings, state == State.PLAYING)
	roster_changed.emit()


@rpc("authority", "reliable")
func _net_roster(list: Dictionary, places: Dictionary, chosen: Dictionary, playing: bool) -> void:
	if state == State.JOINING:
		state = State.LOBBY
	players = list
	seats = places
	settings = chosen
	if playing and state == State.LOBBY:
		_begin()
	_stand_still()
	roster_changed.emit()


@rpc("authority", "call_local", "reliable")
func _net_start(chosen: Dictionary) -> void:
	if state == State.LOBBY:
		settings = chosen
		_begin()


func _begin() -> void:
	state = State.PLAYING
	_steps = 0
	_on_waiting()
	started.emit(settings)


func _on_peer_connected(id: int) -> void:
	if _host:
		_show_out(id, HELLO_WAIT + 1.0)


func _on_peer_disconnected(id: int) -> void:
	if not _host or not players.has(id):
		return
	var who: String = players[id]
	players.erase(id)
	seats.erase(id)
	_allowance.erase(id)
	_tell_roster()
	player_left.emit(id, who)


func _on_failed() -> void:
	match _peer.why if _peer != null else -1:
		Link.NO_ROOM: end_soon("No game has that code.\nCheck the letters, and that your friend is still hosting.")
		Link.FULL: end_soon("That game is full.")
		Link.KICKED: end_soon(SHUT)
		-1: end_soon("No answer.\nCheck the address, and that your friend is hosting.")
		_: end_soon(NO_RELAY)


func _on_host_gone() -> void:
	if state == State.JOINING:
		end_soon(SHUT)
	elif _peer == null or _peer.why == Link.HOST_LEFT:
		end_soon("The host has left, so the game is over.")
	elif _peer.why == Link.KICKED:
		end_soon("The game went on without you.")
	elif _peer.why == Link.NO_ROOM:
		end_soon("You were cut off too long to get back into the game.")
	else:
		end_soon("The connection was lost and didn't come back.")


## Not straight away: Godot is still busy with the connection that this throws out.
func end_soon(message: String) -> void:
	var attempt := _attempt
	(func():
		if attempt == _attempt:
			end(message)).call_deferred()


## Ends the session on this copy, and tells the player why.
func end(message: String) -> void:
	leave()
	ended.emit(message)


## Waits in real time, not counting time this game spent stuck loading: nothing could be heard then.
func _patience(secs: float) -> void:
	var last := Time.get_ticks_msec()
	while secs > 0.0:
		await get_tree().process_frame
		var now := Time.get_ticks_msec()
		secs -= minf((now - last) / 1000.0, 0.25)
		last = now


# --------------------------------------------------------------------- waiting for someone who was cut off
## Whoever was cut off and may still come back. It holds this PC's own id if that is the one.
func waiting_for() -> Array:
	if _peer != null:
		if _peer.out_of_touch():
			return [my_id()]
		if _peer.host_away:
			return [1]
		if _host:
			return _peer.away.keys().filter(func(id): return players.has(id))
	return _others_away.filter(func(id): return players.has(id))


## Seconds until the wait is given up.
func wait_left() -> int:
	if _others_away.is_empty() or (_peer != null and (_peer.out_of_touch() or _peer.host_away)):
		return ceili(_peer.time_left()) if _peer != null else 0
	return ceili(maxf(_others_until - Time.get_ticks_msec(), 0) / 1000.0)


## One line for the player to read, or "" when nobody is missing.
func wait_text() -> String:
	var ids := waiting_for()
	if ids.is_empty():
		return ""
	var left := "%d second%s" % [wait_left(), "" if wait_left() == 1 else "s"]
	if my_id() in ids:
		return "Your connection dropped. Getting back in, %s" % left
	return "Waiting for %s, %s" % [" and ".join(ids.map(name_of)), left]


func _on_waiting() -> void:
	if _host and _peer != null:
		var gone := waiting_for() if not _peer.out_of_touch() else []
		if not gone.is_empty() or _was_waiting:
			_net_waiting.rpc(gone, wait_left())
		_was_waiting = not gone.is_empty()
	_stand_still()
	waiting_changed.emit()


@rpc("authority", "reliable")
func _net_waiting(ids: Array, secs: int) -> void:
	_others_away = ids.filter(func(id): return id != my_id())
	_others_until = Time.get_ticks_msec() + secs * 1000
	_stand_still()
	waiting_changed.emit()


func _stand_still() -> void:
	if not keep_clock:
		Engine.time_scale = STANDSTILL if state == State.PLAYING and not waiting_for().is_empty() else 1.0
