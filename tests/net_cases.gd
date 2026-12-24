extends Node
## Joining, refusing, leaving and giving up, with several copies of Net inside one program.
## "node tests/net_test.mjs cases" starts this with a relay and relay/test/cutter.mjs.

const LINE := "ws://127.0.0.1:%d"
var fails := 0
var passes := 0
var copies: Array = []


## A copy of Net with a connection of its own.
class Copy:
	extends Node
	var net: Node
	var said := ""
	var noted := ""
	var gone: Array = []
	var starts: Array = []
	var commands: Array = []
	var full := PackedByteArray()
	var snaps := 0
	var joined: Array = []


func copy(who: String, line := 0) -> Copy:
	var c := Copy.new()
	c.name = "C%d" % get_child_count()
	add_child(c)
	copies.append(c)
	var mp := SceneMultiplayer.new()
	get_tree().set_multiplayer(mp, c.get_path())
	c.net = load("res://scripts/net/net.gd").new()
	c.net.name = "Net"
	c.net.keep_clock = true
	c.net.by_way_of = LINE % (8801 + line)
	c.add_child(c.net)
	c.net.my_name = who
	c.net._port = 0
	c.net.ended.connect(func(m): c.said = m)
	c.net.notice.connect(func(m): c.noted = m)
	c.net.player_left.connect(func(_id, w): c.gone.append(w))
	c.net.player_joined.connect(func(id): c.joined.append(id))
	c.net.started.connect(func(s): c.starts.append(s))
	c.net.command_received.connect(func(from, cmd): c.commands.append([from, cmd]))
	c.net.full_state_received.connect(func(d): c.full = d)
	c.net.snapshot_received.connect(func(_d): c.snaps += 1)
	c.net.snapshot_due.connect(func(): c.net.send_snapshot(PackedByteArray([1, 2, 3])))
	return c


func until(what: Callable, secs := 8.0) -> bool:
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while not what.call():
		if Time.get_ticks_msec() > end:
			return false
		await get_tree().process_frame
	return true


func wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout


func check(what: String, ok: bool, more: Variant = "") -> void:
	if ok: passes += 1
	else: fails += 1
	print("[Cases] %s  %s%s" % ["ok  " if ok else "FAIL", what, "" if ok else "   " + str(more)])


func clear() -> void:
	for c in copies:
		c.net.leave()
	await wait(0.4)
	for c in copies:
		c.queue_free()
	copies = []


func room(names: Array) -> Array:
	var h := copy(names[0])
	h.net.host()
	check("a code arrives", await until(func(): return h.net.code() != ""))
	var all := [h]
	for i in range(1, names.size()):
		var g := copy(names[i], i)
		g.net.join(h.net.code())
		check("%s gets in" % names[i], await until(func(): return g.net.state == g.net.State.LOBBY), g.said)
		all.append(g)
	return all


func _ready() -> void:
	var g := copy("Ana")
	for typed in ["", "ABCDE", "BCDF", "BBBBB"]:
		g.said = ""
		g.net.join(typed)
		check("'%s' is refused with a reason" % typed, await until(func(): return g.said != ""))
		print("        ", g.said.replace("\n", " / "))
	g.net.by_way_of = "ws://127.0.0.1:8799"
	g.said = ""
	g.net.join("BBBBB")
	check("no relay is said plainly", await until(func(): return g.said == g.net.NO_RELAY, 15.0), g.said)
	g.net.by_way_of = LINE % 8801
	var lone := copy("Zed")
	lone.net.by_way_of = "ws://127.0.0.1:8799"
	lone.net.host()
	check("a host without a relay is told", await until(func(): return lone.net.code_failed()))
	lone.net.by_way_of = LINE % 8801
	lone.net._peer.by_way_of = LINE % 8801
	check("and gets a code once it answers", await until(func(): return lone.net.code() != "", 12.0))
	await clear()

	# a full room
	var r := await room(["Tim", "Ana", "Ana"])
	check("everyone sees the same names", await until(func(): return r.all(func(c): return c.net.players.values() == ["Tim", "Ana", "Ana 2"])), r[1].net.players)
	r[0].net.choose({diff = 2})
	check("the difficulty reaches the guests", await until(func(): return r[2].net.settings.get("diff") == 2))
	var fourth := copy("Dan")
	fourth.net.join(r[0].net.code())
	check("a fourth player hears it's full", await until(func(): return fourth.said == "That game is full."), fourth.said)
	r[2].net.leave()
	check("a guest who leaves is gone at once", await until(func(): return r[0].net.players.size() == 2 and r[1].net.players.size() == 2, 2.0))
	fourth.net.version_is = "1/other"
	r[0].net.version_is = "1/mine"
	fourth.said = ""
	fourth.net.join(r[0].net.code())
	check("a different version is refused", await until(func(): return fourth.said == fourth.net.OLD_VERSION), fourth.said)
	check("and the host is told", r[0].noted.begins_with("Dan tried to join"), r[0].noted)
	await wait(1.5)
	check("a guest can't start", not r[1].net.can_start())
	r[0].net.start()
	check("start reaches everyone", await until(func(): return r[1].starts.size() == 1 and r[0].starts.size() == 1))
	check("with the settings", r[1].starts == [{diff = 2}], r[1].starts)
	fourth.net.version_is = "1/mine"
	fourth.said = ""
	fourth.net.join(r[0].net.code())
	check("someone can join a running game", await until(func(): return fourth.starts == [{diff = 2}]), fourth.said)
	check("and gets the free seat", r[0].net.seats.values() == [0, 1, 2] and fourth.net.seats == r[0].net.seats, r[0].net.seats)
	check("which the host hears", r[0].joined.size() == 1)

	# what the game sends
	r[1].net.send_command(var_to_bytes({k = "stop"}))
	check("a command arrives with who sent it", await until(func(): return r[0].commands == [[2, var_to_bytes({k = "stop"})]]), r[0].commands)
	var huge := PackedByteArray()
	huge.resize(17000)
	r[1].net._net_commands.rpc_id(1, [7, "x", null, huge, PackedByteArray([1])])
	check("nonsense is left out", await until(func(): return r[0].commands.size() == 2), r[0].commands.size())
	for i in 200:
		r[1].net.send_command(PackedByteArray([i]))
	await wait(1.5)
	check("a flood of orders is cut short", r[0].commands.size() in range(55, 100), r[0].commands.size())
	fourth.net.send_command(PackedByteArray([5]))
	check("without harm to the others", await until(func(): return r[0].commands[-1][0] == fourth.net.my_id()))
	var big := PackedByteArray()
	for i in 200000:
		big.append(i * 7 % 256)
	r[0].net.send_full_state(big)
	check("200 KB arrives whole", await until(func(): return r[1].full == big and fourth.full == big), r[1].full.size())
	check("snapshots flow", await until(func(): return r[1].snaps > 10))
	fourth.full = PackedByteArray()
	r[0].net.send_full_state(PackedByteArray([1]), 2)
	check("a stage for one goes to that one", await until(func(): return r[1].full.size() == 1) and fourth.full.is_empty())
	fourth.net.leave()
	await until(func(): return r[0].net.players.size() == 2)
	r[1].net.leave()
	check("the host hears who left", await until(func(): return r[0].gone == ["Ana 2", "Dan", "Ana"], 2.0), r[0].gone)
	await clear()

	r = await room(["Tim", "Ana", "Ben"])
	r[0].net.start()
	await until(func(): return r[2].starts.size() == 1)
	r[0].net.leave()
	check("the host leaving ends it", await until(func(): return r[1].said != "" and r[2].said != "", 2.0))
	check("in plain words", r[1].said == "The host has left, so the game is over.", r[1].said)
	await clear()

	# by address
	var h := copy("Tim")
	h.net._port = 8803
	h.net.host()
	g = copy("Ana", 1)
	g.net.join("127.0.0.1:8803")
	check("joining by address", await until(func(): return g.net.state == g.net.State.LOBBY), g.said)
	await until(func(): return h.net.code() != "")
	var b := copy("Ben", 2)
	b.net.join(h.net.code())
	check("and by code at the same time", await until(func(): return h.net.players.size() == 3), b.said)
	h.net.start()
	await until(func(): return g.starts.size() == 1 and b.starts.size() == 1)
	h.net.send_full_state(big)
	check("both get 200 KB", await until(func(): return g.full == big and b.full == big))
	g.net.send_command(PackedByteArray([1]))
	b.net.send_command(PackedByteArray([2]))
	check("both can command", await until(func(): return h.commands.size() == 2))
	await clear()

	# a crash, and the game started again: the old place is still there
	r = await room(["Tim", "Ana", "Ben"])
	r[0].net.start()
	await until(func(): return r[2].starts.size() == 1)
	r[1].net._peer._link.cut()
	r[1].net._peer._link = null
	r[1].net._peer._retry_in = 999.0
	r[1].net._peer.lost = true
	check("the others wait for a crashed game", await until(func(): return r[0].net.waiting_for() == [2]))
	var back := copy("Ana", 1)
	back.net.join(r[0].net.code())
	check("started again, it gets back in", await until(func(): return back.starts.size() == 1), back.said)
	check("to the same seat and name", back.net.seats[back.net.my_id()] == 1 and back.net.players[back.net.my_id()] == "Ana", back.net.seats)
	check("and nobody waits any more", await until(func(): return r[0].net.waiting_for().is_empty() and r[2].net.waiting_for().is_empty()))
	await clear()

	# gone for more than a minute
	r = await room(["Tim", "Ana", "Ben"])
	r[0].net.start()
	await until(func(): return r[2].starts.size() == 1)
	var ask := HTTPRequest.new()
	add_child(ask)
	ask.request("http://127.0.0.1:8800/cut?line=1&down=75")
	check("the others wait", await until(func(): return r[0].net.waiting_for() == [2] and r[2].net.waiting_for() == [2] and r[1].net.waiting_for() == [2], 4.0))
	for c in r:
		print("        ", c.net.wait_text())
	await wait(20.0)
	check("counting down the same", absi(r[0].net.wait_left() - r[2].net.wait_left()) <= 1 and r[0].net.wait_left() in range(38, 42), [r[0].net.wait_left(), r[2].net.wait_left()])
	check("until a minute is over", await until(func(): return r[0].gone == ["Ana"] and r[1].said != "", 45.0), [r[0].gone, r[1].said])
	print("        ", r[1].said)
	check("then the rest play on", await until(func(): return r[2].net.waiting_for().is_empty()) and r[2].said == "")
	r[2].net.send_command(PackedByteArray([3]))
	check("and commands work", await until(func(): return r[0].commands.size() == 1))
	await clear()
	print("[Cases] %d passed, %d failed" % [passes, fails])
	get_tree().quit(1 if fails else 0)
