extends Node
## Pictures of the sculpted models in the real game:
## godot --path . --position 9000,9000 --resolution 3440x1440 res://tests/live.tscn -- <folder> <workers|base|battle|ranks|build|fly|siege|finds> [zoom] [hud]
## Each picture is saved twice: whole, and the middle at full size (_mid).

var main: Node
var w: World
var out := ""


func snap(name_: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	im.save_png("%s/%s.png" % [out, name_])
	var s := Vector2i(1700, 1100)
	im.get_region(Rect2i((im.get_size() - s) / 2, s)).save_png("%s/%s_mid.png" % [out, name_])
	print("saved ", name_)


func skip(seconds: float) -> void:
	for i in int(seconds * 30):
		w._physics_process(1.0 / 30)


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## The widest open field around the start.
func field() -> Vector2:
	var best := World.START
	var most := -1
	for x in range(-36, 37, 3):
		for y in range(-36, 37, 3):
			var p := World.START + Vector2(x, y)
			if Vector2(x, y).length() < 13.0:
				continue
			var n := 0
			for i in range(-12, 13, 2):
				for j in range(-8, 9, 2):
					var q := p + Vector2(i, j)
					n += 1 if q.x > 4 and q.y > 4 and q.x < World.SIZE - 4 and q.y < World.SIZE - 4 and not w.solid(q) else 0
			if n > most:
				most = n
				best = p
	return best


func army(team: int, at: Vector2, what: Dictionary, goal: Vector2) -> void:
	for t in what:
		for i in what[t]:
			w.spawn_unit(team, t, w.nearest_free(at + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * 7.5)).give({k = "amove", p = goal})


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var what: String = args[1]
	seed(5)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await wait(1.0)
	Run.reset(1)
	for a in args:
		Run.stage = int(a.trim_prefix("stage=")) if a.begins_with("stage=") else Run.stage
	await main.load_stage()
	w = main.world
	var c: Controls = main.controls
	if not "hud" in args:
		main.hud.visible = false
		c.ghost_ok = false
	c.zoom = float(args[2]) if args.size() > 2 else 34.0
	Run.gold = 5000
	Run.wood = 5000
	if what == "fly":
		c.focus = World.START
		await wait(0.9)
		await snap("live_fly")
		get_tree().quit()
		return
	if what == "cost":
		w.reveal_all()
		for i in 300:
			w.spawn_unit(i % 2, "footman" if i % 2 == 0 else "raider", w.nearest_free(World.START + Vector2.from_angle(i) * (3 + i * 0.05))).give({k = "amove", p = World.START + Vector2(15, -10)})
		skip(8)
		var t := Time.get_ticks_usec()
		for i in 20:
			for e in w.ents:
				e.update_visual(0.011)
		print("update_visual of %d: %.2f ms a frame" % [w.ents.size(), (Time.get_ticks_usec() - t) / 20000.0])
		get_tree().quit()
		return
	skip(6)
	if what == "workers":
		for i in 14:
			w._send_mining(w.spawn_unit(0, "villager", w.nearest_free(World.START + Vector2(-5, 5))), "wood" if i % 2 == 0 else "gold")
		skip(9)
		for u in w.mine("villager"):
			if u.order_kind() == "gather" and u.orders[0].kind == "wood":
				c.focus = u.pos
		await wait(3.5)
		await snap("live_workers")
		await wait(0.4)
		await snap("live_workers2")
	elif what == "base" or what == "build":
		var spots := {barracks = Vector2(10, -4), cottage = Vector2(-9, -5), siege_yard = Vector2(15, 2), roost = Vector2(9, 8), smithy = Vector2(1, -10), beacon = Vector2(-7, 8), watchtower = Vector2(6, -9), catapult = Vector2(12, -9)}
		for t in spots:
			var b: Building = w.place_building(0, t, w.find_spot(t, World.START + spots[t]))
			if what == "build":
				b.progress = [0.08, 0.3, 0.55, 0.8, 0.95][spots.keys().find(t) % 5]
				b.hp = b.max_hp * b.progress
			else:
				b.progress = 1.0
				b.hp = b.max_hp
				w.building_finished(b)
				for q in Building.offers(t).slice(0, 1):
					b.queue.append(q)
		w.place_building(0, "cottage", w.find_spot("cottage", World.START + Vector2(-12, 0))).progress = 1.0
		for x in [["footman", 5, Vector2(4, 5)], ["crossbow", 5, Vector2(1, 7)], ["friar", 2, Vector2(-2, 6)], ["wagon", 1, Vector2(5, 10)], ["owl", 2, Vector2(12, -2)]]:
			for i in x[1]:
				var u := w.spawn_unit(0, x[0], w.nearest_free(World.START + x[2] + Vector2(i % 3, i / 3) * 1.4))
				u.facing = PI + 0.4
				u.aim = u.facing
		for i in 8:
			w._send_mining(w.spawn_unit(0, "villager", w.nearest_free(World.START + Vector2(-5, 5))), "wood" if i % 2 == 0 else "gold")
		c.focus = World.START + Vector2(2, 0)
		await wait(3.5)
		await snap("live_" + what)
		if what == "base":        # and what is left of it: some burn, some fall
			for b in w.ents.filter(func(e): return e.is_building and e.type != "keep"):
				if b.type in ["cottage", "barracks", "beacon", "roost"]:
					w.kill(b, null)
				else:
					b.hp = b.max_hp * 0.25
			await wait(3.0)
			await snap("live_ruins")
	elif what == "ranks":         # sent one by one to a rally point, as if trained
		w.reveal_all()
		var at := field()
		for x in [["crossbow", 9], ["footman", 9], ["friar", 3], ["wagon", 2], ["owl", 3]]:
			for i in x[1]:
				var u := w.spawn_unit(0, x[0], w.nearest_free(at + Vector2(randf_range(-9, 9), 8)))
				u.give({k = "move", p = w.muster(u, at)})
				skip(0.5)
		skip(8)
		c.focus = at
		await wait(1.0)
		await snap("live_ranks")
	elif what == "finds":            # what lies about on the map; stage=N for another land, only=x for one of them
		w.reveal_all()
		var at := field()
		var all := ["find_merchant", "find_shrine", "find_cage_ogre", "find_cage_knight", "find_catapult", "find_camp", "find_cart"]
		var one := ""
		for a in args:
			one = a.trim_prefix("only=") if a.begins_with("only=") else one
		if one != "":
			all = [one]
		for i in all.size():
			var p := at + (Vector2((i % 4 - 1.5) * 7.2 + (3.6 if i > 3 else 0.0), -4.0 + 8.0 * (i / 4)) if one == "" else Vector2.ZERO)
			if not Look.has(all[i]):
				continue
			var m: Look.Soldier = Models.make(all[i])
			m.position = Vector3(p.x, 0, p.y)
			w.add_child(m)
			if all[i].begins_with("find_cage"):
				var man := Models.make("tusker" if all[i].ends_with("ogre") else "footman")
				man.position = m.position + m.kit.point("inside")
				man.rotation.y = PI + 0.15
				man.scale = Vector3.ONE * (0.52 if all[i].ends_with("ogre") else 0.66)
				w.add_child(man)
			w.spawn_unit(0, "footman" if i % 2 else "villager", w.nearest_free(p + Vector2(2.6, 3.4))).give({k = "hold"})      # so that no fog lies on it
		c.focus = at
		await wait(3.5)
		await snap("live_finds" + one)
		if one != "" and Look.kit(one).has("work"):
			for n in w.get_children():
				if n is Look.Soldier and n.kit == Look.kit(one):
					n.play("work", Look.clock)
			await wait(0.6)
			await snap("live_finds%s_work" % one)
	elif what == "mines":            # the nearest gold mine in every land
		w.reveal_all()
		var best: ResourceNode = null
		for n in w.nodes:
			if n.kind == "gold" and (best == null or n.pos.distance_to(World.START) < best.pos.distance_to(World.START)):
				best = n
		for i in 5:
			w._send_mining(w.spawn_unit(1, "labourer", w.nearest_free(best.pos + best.way * 5.0)), "gold")
		c.focus = best.pos
		await wait(3.5)
		await snap("live_mine%d" % Run.stage)
	elif what == "siege":
		w.reveal_all()
		var at := field()
		for i in 3:
			var u := w.spawn_unit(0, ["wagon", "wagon", "owl"][i], at + Vector2(-5 + i * 4, 3))
			u.give({k = "hold"})
			if i == 1:
				u.toggle_siege()
		army(1, at + Vector2(3, -9), {raider = 6}, at)
		c.focus = at
		for i in 4:
			await wait(0.7)
			await snap("live_siege%d" % i)
	else:
		w.reveal_all()
		var at := field()
		army(0, at + Vector2(-9, 5), {footman = 12, crossbow = 10, friar = 4, wagon = 2, owl = 3}, at + Vector2(7, -4))
		army(1, at + Vector2(9, -5), {raider = 12, goblin = 10, potter = 5, tusker = 3, labourer = 2}, at + Vector2(-7, 4))
		c.focus = at
		for i in 4:
			await wait(1.3)
			await snap("live_battle%d" % i)
	get_tree().quit()
