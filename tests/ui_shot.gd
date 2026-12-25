extends Node
## Pictures of the interface in the states that matter: godot --audio-driver Dummy --resolution 1920x1080
##   res://tests/ui_shot.tscn -- <out_dir> [name ...]
## Names: queues, keep, chest, item, many, one, train, attack, advice, tips, news, south, settings, cleared, lift, lost, won; menu, lobby and new (what 0.4.0 brought) only by themselves

var out := ""
var main: Node


func snap(name_: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/ui_%s.png" % [out, name_])
	print("saved ", name_)


func wait(t: float) -> void:
	await get_tree().create_timer(t, true).timeout


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var names := Array(args.slice(1))
	var want := func(n: String) -> bool: return names.is_empty() or n in names
	DirAccess.make_dir_recursive_absolute(out)
	seed(5)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await wait(1.0)
	Choices.progress_path = "user://progress_shot.cfg"       # never the player's own
	SaveGame.path = "user://run_shot.sav"
	if "menu" in names:
		Run.reset(1)
		Run.stage = 3
		Run.saved_buildings = [{type = "keep", off = Vector2.ZERO}]
		SaveGame.write()
		Choices._save("heroes", "ranger", true)
		main.show_menu()
		await wait(1.0)
		await snap("menu")
		main.earned.visible = true
		await wait(0.3)
		await snap("unlocks")
		main.open_lobby()
		await wait(0.5)
		SaveGame.forget()
		get_tree().quit()
		return
	if "lobby" in names:
		main.open_lobby()
		await wait(0.5)
		await snap("lobby")
		get_tree().quit()
		return
	Run.reset(1)
	await main.load_stage()
	var w: World = main.world
	var c: Controls = main.controls
	var hud: Hud = main.hud
	hud.set_process(true)
	await wait(6.5)
	Run.gold = 640
	Run.wood = 220
	for t in ["barracks", "cottage", "cottage", "cottage", "cottage", "smithy", "watchtower"]:
		w.building_finished(w.place_building(0, t, w.find_spot(t, World.START + Vector2(9, -4))))
	for t in {crossbow = 9, friar = 2, wagon = 2, owl = 1}:
		for i in {crossbow = 9, friar = 2, wagon = 2, owl = 1}[t]:
			w.spawn_unit(0, t, w.nearest_free(World.START + Vector2(14, 4)))
	c.focus = World.START + Vector2(8, 0)
	if "new" in names:
		await _new(w, c, hud)
		get_tree().quit()
		return
	if want.call("chest"):
		w.reveal_all()
		c.focus = w.chests[0].pos
		c.sel_chest = w.chests[0]
		hud._sel_dirty = true
		await wait(0.5)
		await snap("chest")
		c.sel_chest = null
		c.focus = World.START + Vector2(8, 0)
	if want.call("item"):
		Run.add_item("arc_coil")
		w.item_found.emit("arc_coil", false)
		hud._refresh_items()
		await wait(0.25)
		await snap("item_0")
		await wait(1.2)
		await snap("item")
		await wait(5.5)
	if want.call("many"):
		c.select(c.army())
		await wait(0.6)
		await snap("many")
	if want.call("one"):
		c.select(w.mine("crossbow").slice(0, 1))
		await wait(0.4)
		await snap("one")
	if want.call("train"):
		var b: Building = w.mine("barracks")[0]
		for i in 4:
			b.train("crossbow")
		c.select([b])
		await wait(1.5)
		await snap("train")
	if want.call("queues"):     # several buildings at once, with each size of the map
		for i in 2:
			w.building_finished(w.place_building(0, "barracks", w.find_spot("barracks", World.START + Vector2(-9, 9))))
		var makers: Array = w.mine("barracks") + w.mine("keep") + w.mine("smithy")
		Run.gold = 3000
		Run.wood = 900
		for b in w.mine("barracks"):
			for t in ["crossbow", "footman", "friar"]:
				b.train(t)
		w.main_core().train("villager")
		c.select(makers)
		for i in 3:
			Settings.change("map", i)
			await wait(0.6)
			await snap("queues_%d" % i)
		c.select(w.mine("barracks"))
		await wait(0.4)
		Settings.change("map", 1)
		await wait(0.4)
		await snap("queues_few")
	if want.call("attack"):
		hud.banner("The horde is attacking", "They come from the north. Follow the red arrow.")
		hud.alert("Not enough gold")
		await wait(0.5)
		await snap("attack")
		await wait(5.0)
	if want.call("advice"):
		hud.advise("shot", "Every bed is taken, so nobody can be trained. Build a cottage (villager, then Q).", 1.0)
		await wait(0.6)
		await snap("advice")
	if want.call("news"):
		for t in ["Loot runner down: +90 gold", "A Loot runner is off to buy a chest for the orcs", "Great hall destroyed! The warlord's best chest is yours.", "Long Walk Home: Crossbowman is back"]:
			w.message.emit(t, Color("ffc04d"))
		hud._idle.visible = true
		await wait(0.6)
		await snap("news")
	if want.call("tips"):       # tooltips at the edges of the screen
		c.select(w.mine("villager").slice(0, 2))
		await wait(0.4)
		for t in [["gold", hud._res.gold.get_parent()], ["card", hud._slots[11]], ["item", hud._items_row.get_child(0)], ["idle", hud._idle]] if hud._items_row.get_child_count() > 0 else [["gold", hud._res.gold.get_parent()], ["card", hud._slots[11]], ["idle", hud._idle]]:
			hud._idle.visible = true
			t[1].mouse_entered.emit()
			await wait(0.15)
			await snap("tip_" + t[0])
			t[1].mouse_exited.emit()
	if want.call("south"):      # the lower edge of the map has to clear the bar
		c.focus = Vector2(World.SIZE / 2, World.SIZE)
		w.reveal_all()
		await wait(0.5)
		await snap("south")
		c.focus = World.START
	if want.call("settings"):
		hud.toggle_pause()
		await wait(0.3)
		await snap("pause")
		hud.ask_to_quit(true)
		await wait(0.2)
		await snap("quit")
		hud.open_settings()
		await wait(0.3)
		await snap("settings")
		hud._settings.close()
		hud.toggle_pause()
	if want.call("cleared"):
		Run.kills = 143
		Run.add_item("leech")
		for e in w.ents.duplicate():
			if e.type in ["great_hall", "war_tent"]:
				w.kill(e, null)
		await wait(1.0)
		await snap("victory")
		await wait(3.2)
		await snap("cleared")
		if want.call("lift"):
			hud.lift_off()
			await wait(2.0)
			await snap("lift")
			await wait(9.0)
			await snap("landing")
			w = main.world
	if want.call("keep"):
		w.building_finished(w.main_core())
		w.kill(w.main_core(), null)
		await wait(1.5)
		await snap("keep")
	if "won" in names:
		main._run_over(true)
		await wait(3.2)
		await snap("won")
	elif want.call("lost"):
		w = main.world
		w.kill(w.main_core(), null)
		await wait(4.5)
		await snap("lost")
	get_tree().quit()


func _new(w: World, c: Controls, hud: Hud) -> void:
	Run.hero = "marshal"
	Run.hero_xp = 150.0
	var h := w.spawn_unit(0, "marshal", w.nearest_free(World.START + Vector2(13, 6)))
	for i in 4:
		w.spawn_unit(0, "wizard", w.nearest_free(World.START + Vector2(16, 7)))
	w.reveal_all()
	Run.gold = 2000
	Run.wood = 1000
	w._first_walls()
	var at := World.START + Vector2(14, -14)
	c.focus = at
	c.select([h])
	await wait(1.5)
	await snap("new_hero")
	w.kill(h, null)
	c.select(w.mine("wall").slice(0, 1))
	await wait(1.0)
	await snap("new_wall")
	c.select(w.mine("villager"))
	c.start_place("wall")
	c.wall_from = at + Vector2(6, -4)
	await wait(0.3)
	c._show_line(World.wall_line(at + Vector2(3, -8), at + Vector2(16, 3)))
	c.set_process(false)
	await wait(0.3)
	await snap("new_line")
	c.set_process(true)
	c.cancel_mode()
	hud.set_pace(0.0)
	await wait(0.5)
	await snap("new_still")
	hud.set_pace(0.0)
	w.ping(0, at + Vector2(5, 5), 0)
	w.ping(1, Vector2(100, 30), 1)
	await wait(0.6)
	await snap("new_ping")
	for e in w.ents.duplicate():
		if e.type in ["great_hall", "war_tent"]:
			w.kill(e, null)
	await wait(5.0)
	await snap("new_gift")
	# everyone new in one fight, close by, in front of a wall that runs north to south
	c.focus = World.START + Vector2(16, -8)
	c.zoom = 20.0
	Run.hero_xp = 900.0
	for t in [["marshal", 0, 13, -8], ["ranger", 0, 12, -5], ["archmage", 0, 12, -10], ["wizard", 0, 13, -4], ["shaman", 1, 20, -8], ["shaman", 1, 20, -5], ["tusker", 1, 18, -7], ["raider", 1, 18, -9], ["goblin", 1, 18, -5]]:
		var u := w.spawn_unit(t[1], t[0], World.START + Vector2(t[2], t[3]))
		if u.ability != "":
			u.ability_cd = 0.0
	w.reveal_all()
	hud.visible = false
	for i in 6:
		await wait(0.45)
		if i == 1:
			for u in w.mine().filter(func(e): return not e.is_building and e.ability in ["cold", "storm", "volley", "rousing"]):
				u.use_ability()
		await snap("new_fight_%d" % i)
