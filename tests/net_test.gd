extends Node
## One of three copies that play a pretend game through Net while tests/net_test.mjs cuts their lines. The host
## sends 6 KB snapshots, events and 150 KB stages, the guests send commands, and each copy writes down what it
## got. The .mjs file starts this, and compares.
##   --role=host|guest --dir=C:/some/folder --out=name [--seconds=70]

const SNAP := 6 * 1024
const STAGE := 150 * 1024
const STAGES_AT := [1.0, 19.0, 45.0]

var role := ""
var dir := ""
var out := ""
var secs := 70.0
var t := 0.0
var last := 0
var playing := false
var next := 0.0
var n := 0
var snaps := 0
var stages := 0
var stood_still := false
var waited: Array = []
var asked := {}
var trips: Array = []
var rates: Array = []
var got := {commands = {}, events = [], stages = [], snapshots = 0, wrong = [], sent = []}
var newest := 0
var saved := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.substr(a.find("=") + 1)
		if a.begins_with("--role="): role = v
		elif a.begins_with("--dir="): dir = v
		elif a.begins_with("--out="): out = v
		elif a.begins_with("--seconds="): secs = float(v)
	seed(hash(out))
	last = Time.get_ticks_msec()
	Net.started.connect(func(_s): playing = true)
	Net.ended.connect(func(why): wrong("ended: " + why); save())
	Net.player_left.connect(func(_id, who): wrong(who + " was dropped"))
	Net.waiting_changed.connect(func():
		if Net.wait_text() != "": waited.append(Net.wait_text()))
	Net.command_received.connect(_on_command)
	Net.snapshot_due.connect(func():
		snaps += 1
		Net.send_snapshot(pattern(snaps, SNAP)))
	Net.snapshot_received.connect(_on_snapshot)
	Net.events_received.connect(_on_events)
	Net.full_state_received.connect(func(d):
		check(d, STAGE, "stage")
		got.stages.append(d.decode_u32(0))
		got.events.append("stage"))
	if role == "host":
		Net.roster_changed.connect(func():
			if Net.players.size() == 3: Net.start.call_deferred())
		Net.host()
		while Net.code() == "":
			await get_tree().process_frame
		var f := FileAccess.open(dir + "/code.tmp", FileAccess.WRITE)
		f.store_string(Net.code())
		f.close()
		DirAccess.rename_absolute(dir + "/code.tmp", dir + "/code.txt")
	else:
		while not FileAccess.file_exists(dir + "/code.txt"):
			await get_tree().process_frame
		Net.join(FileAccess.get_file_as_string(dir + "/code.txt"))


func wrong(what: String) -> void:
	if not saved and got.wrong.size() < 20:
		got.wrong.append(what)


func pattern(number: int, size: int) -> PackedByteArray:
	var d := PackedByteArray()
	d.resize(size)
	d.fill(number % 251)
	d.encode_u32(0, number)
	return d


func check(d: PackedByteArray, size: int, what: String) -> void:
	if d.size() != size or d != pattern(d.decode_u32(0), size):
		wrong("%s damaged" % what)


func _on_command(from: int, c: Dictionary) -> void:
	var who: String = Net.name_of(from)
	if not got.commands.has(who):
		got.commands[who] = []
	got.commands[who].append(c.n)
	Net.send_event({k = "echo", who = who, n = c.n, after = snaps})


func _on_snapshot(d: PackedByteArray) -> void:
	check(d, SNAP, "snapshot")
	var number := d.decode_u32(0)
	if number <= newest:
		wrong("snapshot %d after %d" % [number, newest])
	newest = number
	got.snapshots += 1


func _on_events(list: Array) -> void:
	for e in list:
		if e.after < newest:
			wrong("an event from before snapshot %d came after it" % newest)
		got.events.append("%s %s %d" % [e.k, e.get("who", ""), e.n])
		if e.k == "echo" and e.who == out and asked.has(e.n):
			trips.append(Time.get_ticks_msec() - asked[e.n])


func _process(_d: float) -> void:
	var now := Time.get_ticks_msec()
	var delta := (now - last) / 1000.0
	last = now
	if not playing or saved:
		return
	t += delta
	if Engine.time_scale < 0.5:
		stood_still = true
	if t > secs + 15.0:
		save()
	if t > secs:
		return
	next -= delta
	if next <= 0.0:
		next = randf_range(0.05, 0.8)
		if role == "host":
			for i in randi_range(1, 4):
				n += 1
				Net.send_event({k = "hit", n = n, after = snaps, p = Vector2(n, 2)})
				got.sent.append("hit  %d" % n)
		else:
			for i in randi_range(1, 2):
				n += 1
				asked[n] = now
				Net.send_command({k = "move", n = n, ids = range(20), p = Vector2(3, 4)})
				got.sent.append(n)
	if role == "host":
		if stages < STAGES_AT.size() and t > STAGES_AT[stages]:
			stages += 1
			got.stages.append(stages)
			Net.send_full_state(pattern(stages, STAGE))
		if Engine.get_process_frames() % 60 == 0 and t > 12.0:
			rates.append(Net.messages_per_second())


func save() -> void:
	if saved:
		return
	saved = true
	trips.sort()
	got.merge({name = out, players = Net.players.values(), still = stood_still, waited = waited, trips = trips, rates = rates,
		snapped = snaps, relay = Net._peer.tally if Net._peer != null else {}, kept = Net._peer._kept.size() if Net._peer != null else -1})
	var f := FileAccess.open("%s/%s.json" % [dir, out], FileAccess.WRITE)
	f.store_string(JSON.stringify(got))
	f.close()
	# The host leaves last, so that nobody sees the others go before writing down their own
	await get_tree().create_timer(4.0 if role == "host" else 1.5, true, false, true).timeout
	get_tree().quit()
