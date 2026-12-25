extends Node
## Takes screenshots of the real game. Usage:
## xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --audio-driver Dummy \
##   res://tests/shot.tscn -- <out_dir> <scenario> [stage]
## Scenarios: menu, start, battle, boss, hive (a scouted enemy base), pause, end
## (the end screen, with many items), card (one unit selected, with a tooltip),
## base (a whole base at work), tech (the newer buildings),
## loot_pile (Loot pile and Hex totem), hive_list (the hive's items, opened),
## items (item effects of both sides), wreck (things of the player's being destroyed).
## For another size, put --resolution 3440x1440 before the scene.

var out := "/tmp/shots"
var main: Node


func snap(name_: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])
	print("saved ", name_)


## Runs the simulation without drawing, so slow software rendering doesn't matter.
func skip(seconds: float) -> void:
	var w: World = main.world
	for i in int(seconds * 30):
		w._physics_process(1.0 / 30)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var what: String = args[1]
	var stage := int(args[2]) if args.size() > 2 else 1
	DirAccess.make_dir_recursive_absolute(out)
	seed(5)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	if what == "menu":
		await snap("menu")
		get_tree().quit()
		return
	Run.reset(1)
	Run.stage = stage
	await main.load_stage()
	var w: World = main.world
	var c: Controls = main.controls
	skip(6)
	if what == "start":
		c.select(w.mine("villager").slice(0, 3))
		await get_tree().create_timer(0.5).timeout
		await snap("start")
	elif what == "economy":
		# a working base: the mine with its queue, and a forest that is being cut
		var mine: ResourceNode = w.nearest_node(World.START, "gold", 30.0)
		for t in ["barracks", "cottage", "cottage"]:
			w.place_building(0, t, w.find_spot(t, World.START + Vector2(9, -4)))
		for i in 18:
			var u := w.spawn_unit(0, "villager", w.nearest_free(World.START + Vector2(-5, 5)))
			w._send_mining(u, "wood" if i % 3 == 0 else "gold")
		for i in 14:
			w.nearest_node(World.START, "wood", 30.0).take(99)
		skip(20)
		c.focus = World.START + Vector2(-5, 1)
		c.select([w.mine("villager")[0]])
		await get_tree().create_timer(1.0).timeout
		await snap("economy")
		c.focus = mine.door()
		c.zoom = 0.55 * c.zoom
		await get_tree().create_timer(1.0).timeout
		await snap("mine")
	elif what == "choices":
		# the horn, a champion, a merchant, and where to fly
		Run.gold = 900
		for i in 6:
			w.spawn_unit(0, "crossbow", w.nearest_free(World.START + Vector2(10, -6)))
		await get_tree().create_timer(3.5).timeout
		await snap("horn")
		for i in 3:
			w.building_finished(w.place_building(0, "cottage", w.find_spot("cottage", World.START + Vector2(-8, 6))))
		w.command(0, {k = "learn", p = "rocks"})
		Run.horns.append("barricade")
		w.reveal_all()
		var kinds := {}
		for k in Choices.FINDS:
			# the nearest open place, as MapGen._clearing would take
			var spot := World.START
			for i in 4000:
				spot = World.START + Vector2(14, -13) + Vector2.from_angle(i * 2.4) * 0.5 * sqrt(i)
				if spot.distance_to(World.START) > 13 and not w._disc(spot, 3.6).any(func(cl): return w.grid.is_point_solid(cl)) and w.finds.all(func(o): return o.pos.distance_to(spot) > 10.0):
					break
			var f := w.add_find(k, spot)
			f.known = true
			kinds[k] = f
			if k == "merchant":
				f.goods = ["scope", "leech", "dice"]
		var n := 0
		for t in Choices.TRAITS:
			var u := w.spawn_unit(1, Choices.CHAMP_TYPES[n % 2], w.nearest_free(World.START + Vector2(8 + n * 4, -11)))
			u.crown(t, n * 3)
			u.hp = u.max_hp * 0.8
			n += 1
		for i in 8:
			w.spawn_unit(0, "footman", w.nearest_free(World.START + Vector2(8 + i * 2, -7)))
		c.focus = World.START + Vector2(19, -13)
		c.zoom = 40.0
		await get_tree().create_timer(1.2).timeout
		w.command(0, {k = "horn", i = 0, x = World.START.x + 20, y = World.START.y - 12})
		c.focus = World.START + Vector2(17, -12)
		c.zoom = 34.0
		await get_tree().create_timer(1.6).timeout
		await snap("finds")
		for k in ["cage", "camp", "shrine", "cart"]:
			c.focus = kinds[k].pos
			c.zoom = 17.0
			await get_tree().create_timer(0.8).timeout
			await snap("near_" + k)
		var other := w.add_find("cage", kinds.cage.pos + Vector2(6, 0))       # the other sort of cage
		if other.prisoner() == kinds.cage.prisoner():
			w._gone(other)
			w.enlist(Find.new())
			other = w.add_find("cage", kinds.cage.pos + Vector2(6, 0))
		other.known = true
		kinds.shrine.met = true
		c.focus = kinds.cage.pos + Vector2(3, 0)
		c.zoom = 20.0
		await get_tree().create_timer(0.8).timeout
		await snap("cages")
		for k in ["cage", "cart", "shrine"]:
			c.focus = kinds[k].pos
			c.zoom = 17.0
			await get_tree().create_timer(0.8).timeout
			await snap("awake_" + k)
			w._gone(kinds[k])
			await get_tree().create_timer(1.2).timeout
			await snap("used_" + k)
		kinds.merchant.met = true
		c.focus = kinds.merchant.pos + Vector2(4, 4)
		c.zoom = 30.0
		await get_tree().create_timer(1.0).timeout
		await snap("merchant")
		for e in w.ents.duplicate():
			if e.team == 1 and e.type in ["great_hall", "war_tent"]:
				w.kill(e, null)
		await get_tree().create_timer(4.6).timeout
		await snap("fly")
	elif what == "melee":
		# shields first: both sides meet in the open
		w.reveal_all()
		var at := World.START + Vector2(18, -14)
		for x in [[0, {footman = 9, crossbow = 9, friar = 3, wagon = 2}, Vector2(-9, 6)], [1, {raider = 9, goblin = 8, potter = 5, tusker = 2}, Vector2(9, -6)]]:
			for t in x[1]:
				for i in x[1][t]:
					w.spawn_unit(x[0], t, w.nearest_free(at + x[2] + Vector2.from_angle(randf() * TAU) * randf_range(0, 4))).give({k = "amove", p = at - x[2]})
		skip(3.4)
		c.focus = at
		for i in 3:
			await get_tree().create_timer(1.0).timeout
			await snap("melee_%d" % i)
	elif what == "carried":
		# the second landing, with a grown base and army
		for t in ["barracks", "siege_yard", "barracks", "roost", "smithy", "beacon", "cottage", "cottage", "cottage", "cottage", "cottage", "watchtower", "watchtower", "catapult"]:
			w.place_building(0, t, w.find_spot(t, World.START + Vector2(9, -4)))
		var crew := {villager = 18, crossbow = 18, friar = 6, wagon = 5, owl = 2}
		for t in crew:
			for i in crew[t]:
				w.spawn_unit(0, t, w.nearest_free(World.START + Vector2(14, 6)))
		w.phase = World.Phase.CLEARED
		w.lift_off()
		Run.stage = 2
		await main.load_stage()
		await get_tree().create_timer(2.9).timeout
		await snap("landing")
		await get_tree().create_timer(6.0).timeout
		await snap("carried")
	elif what == "tech":
		w.reveal_all()
		var spots := {barracks = Vector2(-9, -3), smithy = Vector2(-6.5, 4.5), roost = Vector2(-1, -6), beacon = Vector2(5.5, -3), catapult = Vector2(6, 2.5), watchtower = Vector2(8.5, 4.5)}
		var mid := World.START + Vector2(14, -6)
		for t in spots:
			w.place_building(0, t, w.find_spot(t, mid + spots[t]))
		Run.gold = 900
		Run.wood = 400
		w.mine("smithy")[0].train("crossbow_arms_1")
		for i in 3:
			w.spawn_unit(0, "owl", mid + Vector2(-9 + i * 2.4, 0.5 - i * 0.3))
		skip(1.0)
		c.focus = mid
		c.select(w.mine("smithy"))
		await get_tree().create_timer(0.6).timeout
		await snap("tech")
	elif what == "loot_pile":
		w.reveal_all()
		var h: Building = w.ai.buildings("loot_pile")[0]
		var v := w.place_building(1, "hex_totem", w.find_spot("hex_totem", h.pos + Vector2(6, 2), 12, DB.ENEMY))
		skip(1.0)
		w.reveal_all()
		w._update_vision(1.0)
		for e in w.ents:
			e.seen = true
		c.focus = (h.pos + v.pos) / 2
		w.set_physics_process(false)
		await get_tree().create_timer(0.6).timeout
		await snap("loot_pile")
	elif what == "hive_list":
		for id in ["hollow_rounds", "hollow_rounds", "servo_boots", "plating", "plating", "plating", "arc_coil", "leech", "broodcore"]:
			Run.add_item(id, true)
		main.hud.pin_hive_list()
		w.item_found.emit("broodcore", true)
		await get_tree().create_timer(0.9).timeout
		await snap("hive_list")
	elif what == "items":
		for id in ["dead_switch", "ghosts", "volatile", "broodcore", "arc_coil", "rocket_pods", "rally_flag", "marked"]:
			for i in 2:
				Run.add_item(id)
				Run.add_item(id, true)
		var at := World.START + Vector2(16, -12)
		for i in 26:
			w.spawn_unit(0, ["crossbow", "crossbow", "wagon", "crossbow", "owl"][i % 5], w.nearest_free(at + Vector2(-4, 3) + Vector2.from_angle(randf() * TAU) * randf_range(0, 5)))
		for i in 34:
			w.spawn_unit(1, ["goblin", "potter", "goblin", "tusker", "vulture"][i % 5], w.nearest_free(at + Vector2(9, -5) + Vector2.from_angle(randf() * TAU) * 5)).give({k = "amove", p = at})
		w.building_finished(w.place_building(0, "watchtower", w.find_spot("watchtower", at + Vector2(-3, 1))))
		skip(1.2)
		c.focus = at + Vector2(3, -1)
		for i in 5:
			await get_tree().create_timer(0.7).timeout
			await snap("items_%d" % i)
	elif what == "pause":
		main.hud.toggle_pause()
		await get_tree().create_timer(0.3, true).timeout
		await snap("pause")
	elif what == "end":
		for id in DB.ITEMS:
			for i in 1 + randi() % 3:
				Run.add_item(id)
		for id in DB.ITEMS:
			Run.add_item(id, true)
		main._run_over(true)
		await get_tree().create_timer(3.2).timeout
		await snap("end")
	elif what == "card":
		for id in DB.ITEMS:
			Run.add_item(id)
		for id in DB.ITEMS:
			Run.add_item(id, true)
		c.select(w.mine("keep"))
		await get_tree().create_timer(0.3).timeout
		var b: Control = main.hud._slots[0]
		b.mouse_entered.emit()
		await get_tree().create_timer(0.8).timeout
		await snap("card")
	elif what == "base":
		var spots := {barracks = Vector2(9, -2), siege_yard = Vector2(8, 5), cottage = Vector2(-1, -6), watchtower = Vector2(4, -7)}
		for t in spots:
			w.place_building(0, t, w.find_spot(t, World.START + spots[t]))
		w.place_building(0, "cottage", w.find_spot("cottage", World.START + Vector2(-4, -6)))
		w.place_building(0, "watchtower", w.find_spot("watchtower", World.START + Vector2(14, -5)))
		w.place_building(0, "barracks", w.find_spot("barracks", World.START + Vector2(1, 8)), 0.55)
		for b in w.mine():
			if b.is_building and b.progress >= 1.0 and b.d.has("trains"):
				b.queue = [b.d.trains[0], b.d.trains[0]]
		var tank := w.spawn_unit(0, "wagon", World.START + Vector2(13, 0))
		tank.toggle_siege()
		for i in 6:
			w.spawn_unit(0, "crossbow", World.START + Vector2(13.0 + i % 3 * 1.3, 3.5 + i / 3 * 1.4))
		c.focus = World.START + Vector2(4, 1)
		c.zoom = 27.0
		await get_tree().create_timer(2.5).timeout
		await snap("base")
	elif what == "wreck":
		for i in 5:
			w.spawn_unit(0, ["crossbow", "friar", "wagon", "owl", "villager"][i], World.START + Vector2(6 + i * 3.4, 0))
		w.place_building(0, "barracks", w.find_spot("barracks", World.START + Vector2(12, -7)))
		w.place_building(0, "watchtower", w.find_spot("watchtower", World.START + Vector2(18, -6)))
		c.focus = World.START + Vector2(12, -2)
		c.zoom = 20.0
		await get_tree().create_timer(0.6).timeout
		for e in w.mine():
			if e.pos.x > World.START.x + 5.0:
				w.kill(e, null)
		await get_tree().create_timer(0.5).timeout
		await snap("wreck_a")
		await get_tree().create_timer(1.0).timeout
		await snap("wreck")
	elif what == "hive":
		for e in w.ents.duplicate():
			if e.type == "great_hall":
				for i in 5:
					w.spawn_unit(0, "owl", e.pos + Vector2(-8 + 4 * i, 11)).give({k = "hold"})
				w.spawn_unit(1, "tusker", w.nearest_free(e.pos + Vector2(-5, 6)))
				w.spawn_unit(1, "tusker", w.nearest_free(e.pos + Vector2(5, 6)))
				c.focus = e.pos + Vector2(0, 3)
				break
		skip(0.8)
		await get_tree().create_timer(0.5).timeout
		await snap("hive")
	else:
		for t in ["barracks", "siege_yard", "cottage", "watchtower", "watchtower"]:
			w.place_building(0, t, w.find_spot(t, World.START + Vector2(9, -6)))
		var at := World.START + Vector2(16, -12)
		for t in {crossbow = 14, friar = 3, wagon = 3, owl = 2}:
			for i in {crossbow = 14, friar = 3, wagon = 3, owl = 2}[t]:
				w.spawn_unit(0, t, w.nearest_free(at + Vector2.from_angle(randf() * TAU) * randf_range(0, 6)))
		for id in ["hollow_rounds", "scope", "arc_coil", "orbital", "hollow_rounds", "capacitor", "servo_boots"]:
			Run.add_item(id)
		Run.add_item("plating", true)
		Run.add_item("dressing", true)
		if what == "boss":
			w.ai.wake_boss()
			w.boss.pos = at + Vector2(12, -9)
		else:
			for i in 16:
				w.spawn_unit(1, ["goblin", "potter", "goblin", "tusker", "vulture"][i % 5], w.nearest_free(at + Vector2(13, -9) + Vector2.from_angle(randf() * TAU) * 4)).give({k = "amove", p = at})
		skip(1.6)
		c.focus = at + Vector2(3, 0)
		c.select(c.army())
		await get_tree().create_timer(0.6).timeout
		await snap(what)
	get_tree().quit()
