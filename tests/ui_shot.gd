extends Node
## Pictures of the interface in the states that matter: godot --audio-driver Dummy --resolution 1920x1080
##   res://tests/ui_shot.tscn -- <out_dir> [name ...]
## Names: queues, keep, chest, item, many, one, train, attack, advice, tips, news, south, settings, cleared, lift, lost, won; lobby only by itself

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
	if "menu" in names:
		await snap("menu")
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
