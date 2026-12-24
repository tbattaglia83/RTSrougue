extends Node
## One copy of the real game, played by a script together with two others. tests/net_test.mjs starts three of
## them, disturbs their lines, and compares what each one wrote down.
##   --role=host|guest --dir=C:/some/folder --out=Ana [--shots] [--again: comes back into a running game]
## Host: autoplay's bot plays the base. Guests train, send units about, sell, pause, vote. After 95 seconds the
## host cheats the hive away, so that all three see the lift-off, stage 2, and then the end of the run.

const FINISH := 95.0

var role := ""
var dir := ""
var out := ""
var shots := false
var again := false
var main: Node
var bot: Node
var code := ""
var step := 0
var now := 0.0
var spoke := {}                 # things that happen once
var seen := {}                  # "stage time" -> what this copy looked like then
var last_at := ""
var wrong: Array = []
var got := {refused = [], said = [], waited = [], ended = [], rates = [], wait = [], trips = [], sizes = [0, 0]}
var asked := {}                 # rally place -> when
var moves := {steps = 0, slow = 0, jumps = 0, dry = 0}   # dry: stood still because no news came
var errors := Errors.new()


class Errors extends Logger:
	var list: Array = []
	func _log_error(function: String, file: String, line: int, code_: String, why: String, _n: bool, type: int, _bt: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			list.append("%s:%d %s: %s %s" % [file, line, function, code_, why])


func _ready() -> void:
	OS.add_logger(errors)
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var v := a.substr(a.find("=") + 1)
		if a.begins_with("--role="): role = v
		elif a.begins_with("--dir="): dir = v
		elif a.begins_with("--out="): out = v
		elif a == "--shots": shots = true
		elif a == "--again": again = true
	seed(hash(out))
	Hud.settings_path = "user://coop_test_%s.cfg" % out
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	Net.ended.connect(func(why): got.ended.append(why); say("ENDED " + why.replace("\n", " ")))
	Net.waiting_changed.connect(func():
		if Net.wait_text() != "": got.waited.append(Net.wait_text().get_slice(",", 0)))
	Net.full_state_received.connect(func(d): got.sizes[1] = maxi(got.sizes[1], d.size()))
	Net.snapshot_received.connect(func(d): got.sizes[0] = maxi(got.sizes[0], d.size()))
	main.stage_ready.connect(func(w: World):
		w.message.connect(func(t, _c): got.said.append(t))
		w.refused.connect(func(t): got.refused.append(t))
		w.run_over.connect(func(won): got.said.append("RUN OVER %s" % won)))
	if role == "host":
		bot = load("res://tests/autoplay.gd").new()
		bot.opt.greed = 0.1
		Net.host()
		Net.snapshot_due.connect(func(): if world(): remember(main.world.time))
		Net.roster_changed.connect(func():
			if Net.can_start() and Net.players.size() == 3: Net.start.call_deferred())
		while Net.code() == "":
			await get_tree().process_frame
		var f := FileAccess.open(dir + "/code.tmp", FileAccess.WRITE)
		f.store_string(Net.code())
		f.close()
		DirAccess.rename_absolute(dir + "/code.tmp", dir + "/code.txt")
	else:
		while not FileAccess.file_exists(dir + "/code.txt"):
			await get_tree().process_frame
		code = FileAccess.get_file_as_string(dir + "/code.txt")
		Net.join(code)


func say(what: String) -> void:
	print("[T] ", what)


func world() -> World:
	return main.world if is_instance_valid(main.world) and main.world.is_node_ready() else null


func once(what: String, when: bool) -> bool:
	if not when or spoke.has(what):
		return false
	spoke[what] = true
	say(what)
	return true


## Everything the players could argue about.
func remember(t: float) -> void:
	var w := world()
	var list := []
	var hp := 0.0
	var x := 0.0
	for e in w.ents:
		list.append([e.id, e.type, e.team])
		hp += e.hp / e.max_hp
		x += (e._to if w.puppet and not e.is_building else e.pos).x
	list.sort()
	seen["%d %.3f" % [w.stage_no, t]] = [hash(list), Run.ore, Run.flux, Run.credits, Run.kills, w.phase, w.paused_by, hash(Run.items), hash(Run.enemy_items),
		w.chests.size(), w.ents.size(), snappedf(hp, 0.01), snappedf(x, 0.01)]


## Do units move evenly? Compares every step of a walking unit with the way it should make.
func watch_moves(w: World) -> void:
	for e in w.ents:
		if e.is_building or not e.moving or not e.seen or e.type in ["pod", "boss"]:
			if not e.is_building:
				e.set_meta(&"at", null)
				e.set_meta(&"steps", 0)
			continue
		# setting off is slow by nature: count from the tenth step on
		var walked: int = e.get_meta(&"steps", 0) + 1
		e.set_meta(&"steps", walked)
		var was: Variant = e.get_meta(&"at") if e.has_meta(&"at") else null
		e.set_meta(&"at", e.pos)
		if was is Vector2 and walked > 10:
			var part: float = was.distance_to(e.pos) / maxf(0.01, e.speed() / 30.0)
			moves.steps += 1
			if part < 0.25:
				moves.slow += 1
				if w.puppet and e._glide >= 1.0: moves.dry += 1
			elif part > 2.5: moves.jumps += 1


func _physics_process(_dt: float) -> void:
	step += 1
	var w := world()
	if w == null or w.process_mode == PROCESS_MODE_DISABLED or get_tree().paused:
		return
	if w.phase == World.Phase.PLAY and Engine.time_scale > 0.5:
		watch_moves(w)
	if role == "host" and step % 15 == 0 and w.phase == World.Phase.PLAY:
		bot.w = w
		bot._think()
	elif role == "guest" and step % 30 == 0 and w.phase == World.Phase.PLAY:
		play(w)


## What a guest does, once a second, only through the interface's own way of giving orders.
func play(w: World) -> void:
	var c: Controls = main.controls
	var men := w.mine().filter(func(e): return not e.is_building and not e.is_worker())
	var core := w.main_core()
	if core and randf() < 0.3:
		var p := World.START + Vector2(randf_range(-8, 8), randf_range(-8, 8)).snappedf(0.01)
		asked[p] = Time.get_ticks_msec()
		c.order({k = "rally", u = [core.id], x = p.x, y = p.y, t = 0})
	if out == "Ana" and core and core.queue.size() < 2:
		c.order({k = "train", u = [core.id], b = "worker", n = 1})
	if out == "Ben":
		for b in w.mine("barracks"):
			if b.queue.size() < 2:
				c.order({k = "train", u = [b.id], b = "trooper", n = 1})
	if randf() < 0.2:
		c.order({k = "sell", r = "ore", n = 10})
	if not men.is_empty():
		men.shuffle()
		c.select(men.slice(0, 4))
		c.smart_order(World.START + Vector2(randf_range(4, 18), randf_range(-16, -2)), null)
	elif randf() < 0.3:
		c.select(w.mine("worker").slice(0, 1))
		c.smart_order(World.START + Vector2(randf_range(-9, 9), randf_range(-9, 9)), null)


func _process(_delta: float) -> void:
	now = Time.get_ticks_msec() / 1000.0
	if role == "guest" and not got.ended.is_empty():
		finish(1.0)
	var w := world()
	if w == null:
		return
	var t := w.time
	if w.puppet:
		var at := "%d %.3f" % [w.stage_no, w.host_time]
		if at != last_at:
			last_at = at
			remember(w.host_time)
			var core := w.main_core()
			if core and asked.has(core.rally.snappedf(0.01)):
				got.trips.append(Time.get_ticks_msec() - asked[core.rally.snappedf(0.01)])
				asked.clear()
			if step % 10 == 0:
				got.wait.append(main.find_children("*", "Coop", true, false)[0].wait)
	var one := w.stage_no == 1
	if role == "host":
		for s in [12, 40, 58, 78]:
			once("host at %d" % s, one and t > s)
		if step % 60 == 0 and one and t > 20:
			got.rates.append(Net.messages_per_second())
		if once("the hive falls", one and t > FINISH):
			for e in w.ents.duplicate():
				if e.team == DB.ENEMY and e.is_building:
					w.kill(e, null)
		if once("the core falls", not one and t > 20):
			w.events.open()
			for e in w.mine("core"):
				w.kill(e, null)
			w.events.close()
		if once("the host goes", w.phase == World.Phase.OVER and not one and spoke.has("over %d" % (step / 200 - 1))):
			main.show_menu()
			finish(3.0)
		once("over %d" % (step / 200), w.phase == World.Phase.OVER and not one)
	else:
		if out == "Ana" and once("Ana pauses", one and t > 26 and not get_tree().paused):
			main.hud.toggle_pause()
		if out == "Ben" and w.paused_by >= 0 and once("Ben resumes", true):
			await get_tree().create_timer(2.0, true, false, true).timeout
			main.hud.toggle_pause()
		if out == "Ben" and not again and once("Ben goes", one and t > 60):
			main.show_menu()
			await get_tree().create_timer(5.0, true, false, true).timeout
			Net.join(code)
			say("Ben knocks")
		if w.phase == World.Phase.CLEARED and once("votes", true):
			await get_tree().create_timer(1.0 if out == "Ana" else 2.5, true, false, true).timeout
			main.hud.lift_off()
	if shots:
		for s in [[1, 50.0], [2, 12.0]]:
			if w.stage_no == s[0] and t > s[1] and t < s[1] + 2.0 and once("shot %d" % s[0], true):
				main.controls.focus = World.START + Vector2(4, -4)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/stage%d_%s.png" % [dir, s[0], out])


func finish(secs: float) -> void:
	if not once("finished", true):
		return
	got.merge({seen = seen, wrong = wrong + errors.list.slice(0, 10), moves = moves, players = Run.players.values()})
	var f := FileAccess.open("%s/%s.json" % [dir, out], FileAccess.WRITE)
	f.store_string(JSON.stringify(got))
	f.close()
	await get_tree().create_timer(secs, true, false, true).timeout
	if bot: bot.free()
	get_tree().quit()
