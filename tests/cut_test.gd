extends Node
## Checks that nothing is lost, doubled or out of order when connections by join code are cut.
## A host and two guests swap numbered messages while their lines are cut at random. One in a hundred is too
## long for the relay and has to go in parts. "node tests/net_test.mjs cut" starts everything it needs. By hand:
## start a relay on this PC (see relay/README.md) and node relay/test/cutter.mjs, then:
## godot --headless --path . res://tests/cut_test.tscn -- [--seconds=40] [--seed=7] [--lines=8801]

## The first line of the cutter
var _lines := 8801
var _peers: Array = []
## [from, to] -> numbers sent and numbers that arrived
var _out := {}
var _in := {}
var _t := 0.0
var _secs := 40.0
var _seed := 7
var _next_cut := 3.0
var _next_send := 0.0
var _cuts := 0
var _n := 0
var _done := false
var _ids: Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			_secs = float(a.get_slice("=", 1))
		elif a.begins_with("--seed="):
			_seed = int(a.get_slice("=", 1))
		elif a.begins_with("--lines="):
			_lines = int(a.get_slice("=", 1))
	seed(_seed)
	get_tree().create_timer(15.0).timeout.connect(func():
		if _ids.is_empty(): _fail("nobody got together"))
	var h := _peer(0)
	h.host(0, 2)
	while h.code == "":
		await get_tree().process_frame
	for i in [1, 2]:
		var g := _peer(i)
		g.join(h.code)
		while g.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			await get_tree().process_frame
	_ids = _peers.map(func(p): return p.get_unique_id())


func _peer(line: int) -> CodePeer:
	var p := CodePeer.new()
	p.by_way_of = "ws://127.0.0.1:%d" % (_lines + line)
	p.peer_disconnected.connect(func(id): _fail("player %d was dropped" % id))
	_peers.append(p)
	return p


func _fail(why: String) -> void:
	if not _done:
		print("[Cut] FAIL: ", why)
		_done = true
		get_tree().quit(1)


func _note(book: Dictionary, from: int, to: int, n: int) -> void:
	if not book.has([from, to]):
		book[[from, to]] = []
	book[[from, to]].append(n)


func _process(delta: float) -> void:
	for p in _peers:
		p.poll()
		while p.get_available_packet_count() > 0:
			var from: int = p.get_packet_peer()
			var data: PackedByteArray = p.get_packet()
			var n := data.decode_u32(0)
			if data.size() > 4 and (data[4] != n % 251 or data.count(n % 251) < data.size() - 4):
				_fail("message %d was damaged" % n)
			_note(_in, from, p.get_unique_id(), n)
	if _ids.size() < 3 or _done:
		return
	_t += delta
	if _t < _secs:
		_send(delta)
		_cut()
	elif _t > _secs + 25.0:
		_judge()


func _send(delta: float) -> void:
	_next_send -= delta
	if _next_send > 0.0:
		return
	_next_send = 0.02
	_n += 1
	var data := PackedByteArray()
	data.resize(randi_range(4, 300) if randi() % 100 > 0 else randi_range(70000, 200000))
	data.fill(_n % 251)
	data.encode_u32(0, _n)
	var from := randi() % 3
	var to: int = [0, _ids[1], _ids[2], -_ids[1], -_ids[2]].pick_random() if from == 0 else 1
	var p: CodePeer = _peers[from]
	p.set_target_peer(to)
	p.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	p.put_packet(data)
	for id in _ids:
		if id != _ids[from] and CodePeer._is_for(to, id):
			_note(_out, _ids[from], id, _n)


func _cut() -> void:
	if _t < _next_cut or _t > _secs - 2.0:
		return
	_next_cut = _t + randf_range(0.3, 6.0)
	_cuts += 1
	var ask := HTTPRequest.new()
	add_child(ask)
	ask.request("http://127.0.0.1:%d/%s?line=%s&down=%.1f" % [_lines - 1, "stall" if randf() < 0.2 else "cut", ["0", "1", "2", "all"].pick_random(), randf_range(0.0, 3.0)])


func _judge() -> void:
	var total := 0
	for way in _out:
		var got: Array = _in.get(way, [])
		if got != _out[way]:
			_fail("%s: %d sent, %d arrived, or not in order" % [way, _out[way].size(), got.size()])
			return
		total += got.size()
	print("[Cut] PASS: %d messages, each once and in order, through %d cuts" % [total, _cuts])
	print("[Cut] still kept: %s, through the relay: %s" % [_peers.map(func(p): return p._kept.size()), _peers.map(func(p): return p.tally)])
	_done = true
	for p in _peers:
		p.close()
	get_tree().quit()
