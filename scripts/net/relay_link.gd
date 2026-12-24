extends RefCounted
## One connection out to the join-code relay (relay/src/relay.js), for a host or a guest.
## It only goes outward, over the same port as web pages, so no router needs setting up.

## Where the relay is, starting with wss://  It is no secret. relay/README.md says how to get one.
## While this is empty, "Play with friends" is hidden.
const ADDRESS := "wss://rtsrougue-relay.gitgudgolf.workers.dev"
## The relay hung up for one of these reasons, or 0 if the connection was simply lost.
const HOST_LEFT := 4001
const KICKED := 4002
const FULL := 4003
const NO_ROOM := 4004
## After this many seconds of silence, ask the relay for a sign of life, and how long to wait for one. A cut
## can leave a connection looking open for minutes.
const PING := 4.0
const DEAF := 11.0
## Seconds to wait for the relay to pick up. Left alone, a dead address takes 30.
const PICK_UP := 6.0
const ALL := 0
## A guest that was busy loading finds everything it missed waiting here, so there must be room for it
const BUFFER := 8 << 20

## A message for the relay's own business, such as {"t": "room", "code": "BCDFG"}
signal told(what: Dictionary)
## from: which guest sent it (0 when it comes from the host)
signal received(from: int, data: PackedByteArray)
signal closed(why: int)

## A relay other than address(), for tests
var by_way_of := ""
## Messages that passed through here, which is what the relay's daily limit counts. Shared with whoever made this.
var tally := {sent = 0, heard = 0}
var _ws := WebSocketPeer.new()
var _hosting := false
var _over := false
var _since_ping := 0.0
var _unheard := 0.0
var _ringing := 0.0


## Set --relay=ws://127.0.0.1:8787 to test against a relay on this PC.
static func address() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--relay="):
			return a.substr(8)
	return ADDRESS


## An empty code opens a new room as its host.
func open(code: String = "") -> Error:
	return _connect(code == "", "" if code == "" else "/" + code)


## Back into the same place after being cut off, with the key the relay gave out for it.
func reopen(hosting: bool, code: String, id: int, key: String) -> Error:
	return _connect(hosting, "/%s?%skey=%s" % [code, "" if hosting else "id=%d&" % id, key.uri_encode()])


func _connect(hosting: bool, rest: String) -> Error:
	_hosting = hosting
	_ws.inbound_buffer_size = BUFFER
	_ws.outbound_buffer_size = BUFFER
	_ws.max_queued_packets = 16384
	return _ws.connect_to_url((by_way_of if by_way_of != "" else address()) + ("/v1/host" if hosting else "/v1/join") + rest)


func is_open() -> bool:
	return not _over and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN


func poll(delta: float) -> void:
	if _over:
		return
	var was_open := is_open()
	_ws.poll()
	if is_open():
		if not was_open:
			_ws.set_no_delay(true)
		_since_ping += delta
		# A long pause in this game (loading a stage) must not look like silence from the relay
		_unheard += minf(delta, 0.25)
		if _since_ping > PING and _unheard > PING:
			_since_ping = 0.0
			tally.sent += 1
			_ws.send_text("ping")
	while not _over and _ws.get_available_packet_count() > 0:
		var data := _ws.get_packet()
		_unheard = 0.0
		if _ws.was_string_packet():
			var text := data.get_string_from_utf8()
			var what = JSON.parse_string(text) if text != "pong" else null
			if what is Dictionary:
				told.emit(what)
			continue
		tally.heard += 1
		if _hosting:
			received.emit(data[0], data.slice(1))
		else:
			received.emit(0, data)
	if not _over and _ws.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
		_ringing += minf(delta, 0.25)
	if not _over and (_unheard > DEAF or _ringing > PICK_UP):
		cut()
		closed.emit(0)
	if not _over and _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_over = true
		closed.emit(maxi(_ws.get_close_code(), 0))


## to: one guest, or ALL. A guest's messages always go to the host.
func send(to: int, data: PackedByteArray) -> Error:
	if not is_open():
		return ERR_CONNECTION_ERROR
	tally.sent += 1
	if _hosting:
		var out := PackedByteArray([to])
		out.append_array(data)
		return _ws.send(out)
	return _ws.send(data)


## Bytes that are still on their way out of this PC.
func unsent() -> int:
	return _ws.get_current_outbound_buffered_amount()


func kick(id: int) -> void:
	if is_open():
		_ws.send_text(JSON.stringify({"t": "kick", "id": id}))


## Leaves for good, so nobody waits for this player.
func close() -> void:
	if is_open():
		_ws.send_text(JSON.stringify({"t": "bye"}))
	_over = true
	_ws.close()
	# The goodbye only goes out while the connection is being polled
	_ws.poll()


## Drops the connection without a word, as a bad line would.
func cut() -> void:
	_over = true
	_ws.close(-1)
