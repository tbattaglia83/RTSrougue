class_name CodePeer
extends MultiplayerPeerExtension
## Online play by join code. Godot's multiplayer uses it just like ENetMultiplayerPeer.
## The host takes players from both sides at once: by code through the relay, and by address
## (same house, Tailscale or a forwarded port) as before.

const Link := preload("res://scripts/net/relay_link.gd")
## The same letters as LETTERS in relay/src/relay.js
const LETTERS := "BCFGHJKLMNPQRTWX"
const CODE_LENGTH := 5
## Give up on someone after hearing nothing for this long, in seconds. A PC loading a stage is
## silent, and a slow one can take a while. Anyone who quits or loses the relay is known at once anyway.
const SILENCE := 45.0
const RETRY := [2.0, 4.0, 8.0, 15.0, 30.0]
## Someone who was cut off has this long to get back to their place, in seconds
const GRACE := 60.0
const BACK_IN := [0.2, 1.0, 2.0, 3.0]
## Seconds between signs of life, which also say how much has arrived
const BEAT := 3.0
## More than this waiting for one player (in messages) and they can't catch up any more
const MOST_KEPT := 6000
## The relay takes no message over 64 KB, so anything longer than this goes in parts
const PART := 60 * 1024
## With this many bytes still on their way out, wait before adding more, and skip what may be skipped
const PLENTY := 512 * 1024
const BEHIND := 64 * 1024

## What passes between the host and a guest. The first byte says which kind:
##   BEAT_ONLY    from the host: a guest's id and the last number heard from them, for each guest
##                from a guest: the last number heard from the host
##   1 to 3       the game's own message: how it was sent plus one, its number, and the message
##   MORE         the same, but only a part: the rest follows
##   BUNDLE       several of these at once, each with its length in front. Everything sent within one frame
##                travels together, because the relay's daily limit counts messages, not bytes.
##   CATCH_UP     from a guest who is back: the last number they heard, and which try this is
##   CAUGHT       the host's answer: the last number heard from that guest, and the same try
## Numbers only go up. Messages that must arrive are kept until the other side has said it has them, and
## after a cut the missing ones are sent again, in order. So no copy can drift apart.
const BEAT_ONLY := 0
const MORE := 4
const CATCH_UP := 10
const CAUGHT := 11
const BUNDLE := 12

## The host's code, or "" when there isn't one (still asking, or the relay can't be reached)
signal code_changed(code: String)
## Someone was cut off, or is back. See lost, host_away and away.
signal waiting_changed

var code := ""
## Host: no answer from the relay so far. It keeps trying until want_code is turned off.
var relay_down := false
var want_code := true
## Guest: why the relay hung up, see relay_link.gd
var why := 0
## This PC was cut off from the relay and is trying to get back
var lost := false
## Guest: the host was cut off
var host_away := false
## Host: guests who were cut off, id -> seconds ago
var away := {}

## A relay other than the usual one, for tests
var by_way_of := ""
## Messages this PC sent through the relay, and heard from others through it
var tally := {sent = 0, heard = 0}

var _host := false
var _link: Link
var _direct: ENetMultiplayerPeer
var _status := CONNECTION_CONNECTING
var _id := 0
## Guests here by code: id -> seconds since they were last heard
var _quiet := {}
var _packets: Array = []
var _target := 0
var _channel := 0
var _mode := TRANSFER_MODE_RELIABLE
var _refusing := false
var _last := 0
var _tries := 0
var _retry_in := 0.0
## What the relay wants to see before it lets this PC back into its place
var _key := ""
var _room := ""
## Seconds since everything last worked, while waiting
var _waited := 0.0
var _since_beat := 0.0
## The number of the last message sent, those kept, and those that go out next frame: [number, for whom, data]
var _sent := 0
var _kept: Array = []
var _outbox: Array = []
## What was sent last, if it hasn't gone out yet: {data, mode, to, parts}
var _latest := {}
## Who the other side is -> the last number heard from them, and the last of ours they say they have
var _heard := {}
var _have := {}
## Who -> the parts of a long message so far
var _parts := {}
## Host: guests whose messages count. After a cut, nothing does until they have asked to catch up.
var _in_step := {}
## Guest: which try at catching up this is, and whether the answer is still to come
var _try := 0
var _catching := false


static func available() -> bool:
	return Link.address() != ""


## What was typed as a code, or "" if it looks like an address instead.
static func read_code(typed: String) -> String:
	var s := typed.to_upper().replace(" ", "").replace("-", "")
	if s.length() < 3 or s.length() > CODE_LENGTH + 2:
		return ""
	for c in s:
		if c < "A" or c > "Z":
			return ""
	return s


static func could_be_code(s: String) -> bool:
	if s.length() != CODE_LENGTH:
		return false
	for c in s:
		if c not in LETTERS:
			return false
	return true


## Port 0 means by code only. Fails only if players could join neither way.
func host(port: int, guests: int) -> Error:
	_host = true
	_id = 1
	var err := ERR_UNAVAILABLE
	if port > 0:
		_direct = ENetMultiplayerPeer.new()
		err = _direct.create_server(port, guests)
	if err != OK:
		_direct = null
		if not _has_relay():
			return err
		if port > 0:
			print("[Net] Port %d can't be used (%s), so joining is by code only" % [port, error_string(err)])
	else:
		_direct.peer_connected.connect(func(id):
			be_patient(_direct, id)
			peer_connected.emit(id))
		_direct.peer_disconnected.connect(func(id): peer_disconnected.emit(id))
	_status = CONNECTION_CONNECTED
	_last = Time.get_ticks_msec()
	if _has_relay():
		_ask_for_code()
	return OK


## The line can't keep up with what is sent. Better wait than add more.
func behind() -> bool:
	return _link != null and _link.unsent() > BEHIND


func _has_relay() -> bool:
	return by_way_of != "" or available()


func join(with_code: String) -> Error:
	_last = Time.get_ticks_msec()
	return _open(with_code)


## Left alone, a direct connection is given up after 5 seconds of silence, and a slow PC can take longer
## than that to build a stage. Both ends have to wait as long as players here by code do.
static func be_patient(peer: ENetMultiplayerPeer, id: int) -> void:
	var line := peer.get_peer(id)
	if line != null:
		line.set_timeout(32, int(SILENCE * 1000.0), int(SILENCE * 1500.0))


## Whether players can also join by address.
func has_direct() -> bool:
	return _direct != null


func _new_link() -> Link:
	_link = Link.new()
	_link.by_way_of = by_way_of
	_link.tally = tally
	_link.told.connect(_on_told)
	_link.received.connect(_on_received)
	_link.closed.connect(_on_closed)
	return _link


func _open(with_code: String) -> Error:
	_room = with_code
	return _new_link().open(with_code)


func _ask_for_code() -> void:
	if _open("") != OK:
		_on_closed(0)


## This PC can't hear the game: it was cut off, or hasn't caught up yet. A host nobody has joined by code
## misses nothing.
func out_of_touch() -> bool:
	return (lost or _catching) and not _quiet.is_empty()


## Seconds left for whoever everyone is waiting for.
func time_left() -> float:
	var longest := _waited
	for id in away:
		longest = maxf(longest, away[id])
	return maxf(GRACE - longest, 0.0)


func _on_told(what: Dictionary) -> void:
	var id := int(what.get("id", 0))
	match what.get("t", ""):
		"room":
			relay_down = false
			_tries = 0
			if what.get("back", false):
				print("[Net] Back on the relay")
				lost = false
				_waited = 0.0
				# What they sent meanwhile is gone, so each of them has to catch up first
				_in_step.clear()
				for g in _quiet:
					away[g] = 0.0
				waiting_changed.emit()
				return
			code = str(what.get("code", ""))
			_room = code
			_key = str(what.get("key", ""))
			code_changed.emit(code)
		"in":
			if what.get("back", false):
				print("[Net] Back on the relay")
				lost = false
				host_away = not what.get("host", false)
				if not host_away:
					_catch_up()
				waiting_changed.emit()
				return
			_id = id
			_key = str(what.get("key", ""))
			_quiet[1] = 0.0
			_heard[1] = 0
			_status = CONNECTION_CONNECTED
			peer_connected.emit(1)
		"join":
			if _refusing:
				_link.kick(id)
				return
			_quiet[id] = 0.0
			_heard[id] = 0
			_have[id] = _sent
			_in_step[id] = true
			peer_connected.emit(id)
		"left":
			_gone(id)
		"away":
			if _host:
				if _quiet.has(id) and not away.has(id):
					print("[Net] Player %d was cut off, waiting for them" % id)
					away[id] = 0.0
			else:
				print("[Net] The host was cut off, waiting for them")
				host_away = true
			waiting_changed.emit()
		"back":
			# A guest who is back asks the host to catch up, so the host has nothing to do yet
			if not _host:
				host_away = false
				_catch_up()
				waiting_changed.emit()


func _catch_up() -> void:
	_try = (_try + 1) % 256
	_catching = true
	var ask := _number(CATCH_UP, _heard[1])
	ask.append(_try)
	_queue(0, ask)


static func _number(kind: int, n: int) -> PackedByteArray:
	var out := PackedByteArray([kind, 0, 0, 0, 0])
	out.encode_u32(1, n)
	return out


func _on_received(from: int, data: PackedByteArray) -> void:
	var id := from if _host else 1
	if not _quiet.has(id) or data.is_empty():
		return
	_quiet[id] = 0.0
	if data[0] != BUNDLE:
		_take(id, data)
		return
	var at := 1
	while at + 4 < data.size() and _quiet.has(id):
		var size := data.decode_u32(at)
		if size == 0 or at + 4 + size > data.size():
			return
		_take(id, data.slice(at + 4, at + 4 + size))
		at += 4 + size


func _take(id: int, data: PackedByteArray) -> void:
	match data[0]:
		BEAT_ONLY:
			if _host:
				if data.size() >= 5 and _in_step.has(id):
					_has_heard(id, data.decode_u32(1))
				return
			for i in range(1, data.size() - 4, 5):
				if data[i] == _id and not _catching:
					_has_heard(1, data.decode_u32(i + 1))
		CATCH_UP:
			if _host and data.size() >= 6:
				_has_heard(id, data.decode_u32(1))
				var answer := _number(CAUGHT, _heard[id])
				answer.append(data[5])
				_queue(id, answer)
				_in_step[id] = true
				_send_kept(id)
				if away.erase(id):
					print("[Net] Player %d is back" % id)
					waiting_changed.emit()
		CAUGHT:
			if not _host and data.size() >= 6 and _catching and data[5] == _try:
				print("[Net] Caught up with the game")
				_catching = false
				_waited = 0.0
				_has_heard(1, data.decode_u32(1))
				_send_kept(1)
				waiting_changed.emit()
		_:
			# Until everyone has caught up these are out of order. The ones that matter come again.
			if data.size() < 6 or (_catching if not _host else not _in_step.has(id)):
				return
			var n := data.decode_u32(1)
			if n > _heard[id]:
				_heard[id] = n
				if data[0] == MORE:
					if not _parts.has(id) or _parts[id].size() > 1 << 24:
						_parts[id] = PackedByteArray()
					_parts[id].append_array(data.slice(5))
				elif data[0] == TRANSFER_MODE_RELIABLE + 1 and _parts.has(id):
					_parts[id].append_array(data.slice(5))
					_packets.append([id, TRANSFER_MODE_RELIABLE, 0, _parts[id]])
					_parts.erase(id)
				elif data[0] <= 3:
					_packets.append([id, data[0] - 1, 0, data.slice(5)])


## They have everything up to this number, so it needn't be kept for them.
func _has_heard(id: int, n: int) -> void:
	_have[id] = maxi(_have.get(id, 0), n)
	var all: int = _have[id]
	for g in _quiet:
		all = mini(all, _have.get(g, 0))
	while not _kept.is_empty() and _kept[0][0] <= all:
		_kept.pop_front()


func _send_kept(id: int) -> void:
	for k in _kept:
		if k[0] > _have[id] and (not _host or _is_for(k[1], id)):
			_queue(id, k[2])


## Goes out with the rest of this frame's messages. The number is only there for what is kept as well.
func _queue(to: int, data: PackedByteArray) -> void:
	_outbox.append([0, to, data])


## Sends what was queued, as few messages as possible.
func _flush() -> void:
	_latest = {}
	if _link == null or not _link.is_open():
		_outbox.clear()
		return
	while not _outbox.is_empty() and _link.unsent() < PLENTY:
		var to: int = _outbox[0][1]
		var size := 0
		var count := 0
		for m in _outbox:
			if m[1] != to or (count > 0 and size + m[2].size() + 4 > PART):
				break
			size += m[2].size() + 4
			count += 1
		if count == 1:
			_link.send(to, _outbox[0][2])
		else:
			var out := PackedByteArray([BUNDLE])
			for i in count:
				var data: PackedByteArray = _outbox[i][2]
				var at := out.size()
				out.resize(at + 4)
				out.encode_u32(at, data.size())
				out.append_array(data)
			_link.send(to, out)
		_outbox = _outbox.slice(count)


## to: one player, 0 for everyone, or minus one player for everyone else.
static func _is_for(to: int, id: int) -> bool:
	return to == 0 or to == id or (to < 0 and to != -id)


func _on_closed(reason: int) -> void:
	_link = null
	var over := reason in [Link.HOST_LEFT, Link.KICKED, Link.FULL, Link.NO_ROOM]
	if _key != "" and not over and _waited < GRACE and (not _host or want_code or not _quiet.is_empty()):
		if not lost:
			print("[Net] Cut off from the relay, trying to get back")
			lost = true
			_tries = 0
			waiting_changed.emit()
		_retry_in = BACK_IN[mini(_tries, BACK_IN.size() - 1)]
		_tries += 1
		return
	_give_up(reason)


func _give_up(reason: int) -> void:
	if _link != null:
		_link.close()
		_link = null
	var was := lost
	lost = false
	_key = ""
	_waited = 0.0
	if not _host:
		why = reason
		_shut()
		return
	var had := _quiet.keys()
	_quiet.clear()
	for id in had:
		_forget(id)
		peer_disconnected.emit(id)
	if was:
		_tries = 0
	code = ""
	relay_down = true
	_retry_in = RETRY[mini(_tries, RETRY.size() - 1)]
	_tries += 1
	waiting_changed.emit()
	code_changed.emit("")


func _forget(id: int) -> void:
	_heard.erase(id)
	_have.erase(id)
	_in_step.erase(id)
	_parts.erase(id)
	away.erase(id)
	if _quiet.is_empty():
		_kept.clear()


func _gone(id: int) -> void:
	if _quiet.erase(id):
		_packets = _packets.filter(func(p): return p[0] != id)
		_forget(id)
		waiting_changed.emit()
		peer_disconnected.emit(id)


## A guest is out of the game. The game hears about it from the changed status.
func _shut() -> void:
	_status = CONNECTION_DISCONNECTED
	_quiet.clear()
	_packets.clear()
	_kept.clear()
	_outbox.clear()
	_latest = {}
	_parts.clear()


## Another try at getting back, once it is time.
func _get_back(delta: float) -> void:
	_retry_in -= delta
	if _retry_in <= 0.0 and _new_link().reopen(_host, _room, _id, _key) != OK:
		_on_closed(0)


## Tells the other side that this PC is here, and what has arrived. Travels with another message if one goes soon.
func _beat(delta: float) -> void:
	_since_beat += delta
	if _since_beat < BEAT or (_outbox.is_empty() and _since_beat < BEAT + 1.0) or not _link.is_open() or _quiet.is_empty() or _catching:
		return
	_since_beat = 0.0
	if not _host:
		_queue(0, _number(BEAT_ONLY, _heard[1]))
		return
	var out := PackedByteArray([BEAT_ONLY])
	for id in _quiet:
		var one := _number(id, _heard[id] if _in_step.has(id) else 0)
		out.append_array(one)
	_queue(0, out)


func _poll() -> void:
	var now := Time.get_ticks_msec()
	var real := (now - _last) / 1000.0
	_last = now
	# A long pause in this game (loading a stage) must not look like silence from the others
	var delta := minf(real, 0.25)
	if _link != null:
		_beat(real)
		_flush()
		_link.poll(real)
	elif lost:
		_get_back(real)
	elif _host and want_code and _has_relay():
		_retry_in -= real
		if _retry_in <= 0.0:
			_ask_for_code()
	if lost or host_away or _catching:
		_waited += delta
		if _waited > GRACE:
			print("[Net] Waited %d seconds, giving up" % GRACE)
			_give_up(0)
			if not _host:
				return
	for id in _quiet.keys():
		if not _quiet.has(id):
			continue
		if away.has(id):
			away[id] += 0.0 if lost else delta
			if away[id] > GRACE:
				print("[Net] Player %d didn't come back" % id)
				_disconnect_peer(id, true)
			continue
		if lost or host_away:
			continue
		_quiet[id] += delta
		if _quiet[id] > SILENCE:
			print("[Net] Nothing heard from %d for %d seconds" % [id, SILENCE])
			if _host:
				_disconnect_peer(id, true)
			else:
				_give_up(0)
				return
	if _direct != null:
		_direct.poll()
		while _direct.get_available_packet_count() > 0:
			var from := _direct.get_packet_peer()
			var mode := _direct.get_packet_mode()
			var channel := _direct.get_packet_channel()
			_packets.append([from, mode, channel, _direct.get_packet()])


func _put_packet_script(data: PackedByteArray) -> Error:
	if _status != CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	if not _quiet.is_empty() and (not _host or _target <= 0 or _quiet.has(_target)):
		_send_by_code(data)
	if not _host:
		return OK
	if _direct != null and not _quiet.has(_target) and _direct.host.get_peers().size() > 0:
		# Leaving out someone who isn't here by address means everyone who is
		_direct.set_target_peer(0 if _target < 0 and _quiet.has(-_target) else _target)
		_direct.transfer_channel = _channel
		_direct.transfer_mode = _mode
		return _direct.put_packet(data)
	return OK


func _send_by_code(data: PackedByteArray) -> void:
	var to := _target if _host else 1
	var cut := _link == null or not _link.is_open() or lost or _catching or host_away
	# Godot sends what is meant for everyone to one player after the other. With two guests that is the
	# same message twice, so it becomes one for all, and counts as one.
	if to > 0 and _quiet.size() == 2 and _latest.get("to", 0) not in [0, to] and _latest.mode == _mode and _latest.data == data:
		for part in _latest.parts:
			part[1] = 0
		_latest = {}
		return
	var kind := _mode + 1
	if data.size() > PART:
		kind = TRANSFER_MODE_RELIABLE + 1
	var must := kind == TRANSFER_MODE_RELIABLE + 1
	if not must and (cut or _link.unsent() > BEHIND):
		return
	var parts: Array = []
	var at := 0
	while at == 0 or at < data.size():
		_sent += 1
		var out := _number(kind if at + PART >= data.size() else MORE, _sent)
		out.append_array(data.slice(at, at + PART))
		parts.append([_sent, to, out])
		at += PART
	_latest = {data = data, mode = _mode, to = maxi(to, 0), parts = parts}
	if must:
		_kept.append_array(parts)
		if _kept.size() > MOST_KEPT:
			_too_far_behind()
	if cut:
		return
	if to >= 0:
		_outbox.append_array(parts)
		return
	for id in _quiet:
		if _is_for(to, id):
			for part in parts:
				_outbox.append([part[0], id, part[2]])


## Someone has been away while too much happened. Let them go rather than fill the memory.
func _too_far_behind() -> void:
	if not _host:
		_give_up(0)
	else:
		for id in away.keys():
			_disconnect_peer(id, true)


func _get_packet_script() -> PackedByteArray:
	return _packets.pop_front()[3] if not _packets.is_empty() else PackedByteArray()


func _get_available_packet_count() -> int:
	return _packets.size()


func _get_packet_peer() -> int:
	return _packets[0][0] if not _packets.is_empty() else 0


func _get_packet_mode() -> TransferMode:
	return _packets[0][1] if not _packets.is_empty() else TRANSFER_MODE_RELIABLE


func _get_packet_channel() -> int:
	return _packets[0][2] if not _packets.is_empty() else 0


func _disconnect_peer(id: int, force: bool) -> void:
	if _quiet.has(id):
		if _link != null:
			_link.kick(id)
		_gone(id)
	elif _direct != null:
		_direct.disconnect_peer(id, force)


func _close() -> void:
	if _link != null:
		_flush()
		_link.close()
		_link = null
	if _direct != null:
		_direct.close()
		_direct = null
	want_code = false
	lost = false
	host_away = false
	_shut()


func _get_max_packet_size() -> int:
	return 1 << 24


func _get_connection_status() -> ConnectionStatus:
	return _status


func _get_unique_id() -> int:
	return _id


func _is_server() -> bool:
	return _host


func _is_server_relay_supported() -> bool:
	return true


func _set_target_peer(id: int) -> void:
	_target = id


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> TransferMode:
	return _mode


func _set_refuse_new_connections(on: bool) -> void:
	_refusing = on
	if _direct != null:
		_direct.refuse_new_connections = on


func _is_refusing_new_connections() -> bool:
	return _refusing
