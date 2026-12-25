extends Node
## Plays the real game with real input events and checks that every control works. Usage:
## godot --headless res://tests/input_test.tscn
## With a window it also takes pictures (add -- out_dir), but then it moves the real mouse pointer,
## and moving the mouse yourself, or a second copy, makes checks fail.

class Catcher extends Logger:
	var errors: Array = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _bt: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			errors.append("%s:%d %s: %s %s" % [file, line, function, code, rationale])

const LEFT := MOUSE_BUTTON_LEFT
const RIGHT := MOUSE_BUTTON_RIGHT

var main: Node
var w: World
var c: Controls
var hud: Hud
var out := ""
var passed := 0
var failed: Array = []
var catcher := Catcher.new()
var _errors_seen := 0


func check(what: String, ok: bool, note := "") -> void:
	if ok:
		passed += 1
	else:
		failed.append(what)
	print("%s  %s%s" % ["PASS" if ok else "FAIL", what, "" if ok or note == "" else "   (" + note + ")"])
	var shown := {}
	while _errors_seen < catcher.errors.size():
		if not shown.has(catcher.errors[_errors_seen]):
			print("      error before this check: ", catcher.errors[_errors_seen])
		shown[catcher.errors[_errors_seen]] = true
		_errors_seen += 1


# ------------------------------------------------------------------- sending
func frames(n := 2) -> void:
	for i in n:
		await get_tree().process_frame


func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _send(ev: InputEvent) -> void:
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await frames(1)


func move(p: Vector2, mask := 0) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = get_tree().root.get_final_transform() * p
	ev.global_position = ev.position
	ev.button_mask = mask
	Input.warp_mouse(ev.position)   # the edge scroll and the building ghost read the real pointer
	await _send(ev)


func button(p: Vector2, b: int, down: bool, shift := false, ctrl := false, double := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = get_tree().root.get_final_transform() * p
	ev.global_position = ev.position
	ev.button_index = b
	ev.pressed = down
	ev.double_click = double and down
	ev.shift_pressed = shift
	ev.ctrl_pressed = ctrl
	ev.button_mask = (1 << (b - 1)) if down else 0
	await _send(ev)


func click(p: Vector2, b := LEFT, shift := false, ctrl := false) -> void:
	await move(p)
	await button(p, b, true, shift, ctrl)
	await button(p, b, false, shift, ctrl)


func drag(a: Vector2, b: Vector2, shift := false) -> void:
	await move(a)
	await button(a, LEFT, true, shift)
	await move(a.lerp(b, 0.5), MOUSE_BUTTON_MASK_LEFT)
	await move(b, MOUSE_BUTTON_MASK_LEFT)
	await button(b, LEFT, false, shift)


func raw_key(k: int, down: bool, shift := false, ctrl := false, alt := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	ev.shift_pressed = shift
	ev.ctrl_pressed = ctrl
	ev.alt_pressed = alt
	await _send(ev)


func key(k: int, shift := false, ctrl := false, alt := false) -> void:
	if shift: await raw_key(KEY_SHIFT, true, true)
	await raw_key(k, true, shift, ctrl, alt)
	await raw_key(k, false, shift, ctrl, alt)
	if shift: await raw_key(KEY_SHIFT, false)


# ------------------------------------------------------------------- finding
func at(p: Vector2, h := 0.0) -> Vector2:
	return c.cam.unproject_position(Vector3(p.x, h, p.y))


func on(e: Entity) -> Vector2:
	return c.cam.unproject_position(e.center()) if not e.is_building else at(e.pos, e.height * 0.35)


func mid(n: Control) -> Vector2:
	return n.get_global_rect().get_center()


func slot(k: int) -> Control:
	return hud._slots[Hud.CARD_KEYS.find(k)]


func find_button(from: Node, text: String) -> Button:
	for b: Button in from.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.begins_with(text):
			return b
	return null


func skip(seconds: float) -> void:
	for i in int(seconds * 30):
		w._physics_process(1.0 / 30)


func look(p: Vector2, zoom := 34.0) -> void:
	c.focus = p
	c.zoom = zoom
	await frames(2)


func grab() -> void:
	w = main.world
	c = main.controls
	hud = main.hud


func snap(name_: String) -> void:
	if out == "":
		return
	get_viewport().scaling_3d_scale = 1.0
	await frames(2)
	await RenderingServer.frame_post_draw
	get_viewport().scaling_3d_scale = 0.25
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])


func clear_units() -> void:
	for e in w.ents.duplicate():
		if not e.is_building and (e.team == DB.ENEMY or not e.is_worker()):
			w.kill(e, null)
	await frames(2)


func start_stage(n: int) -> void:
	Run.reset(1)
	Run.stage = n
	await main.load_stage()
	grab()
	skip(5)
	await frames(3)


# --------------------------------------------------------------------- tests
func _ready() -> void:
	if DisplayServer.get_name() == "headless":     # its window starts as a small square
		get_window().size = Vector2i(1600, 900)
	OS.add_logger(catcher)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	seed(5)
	Hud.settings_path = "user://input_test.cfg"
	DirAccess.remove_absolute(Hud.settings_path)
	Hud.set_tips_off(false)
	get_viewport().scaling_3d_scale = 0.25   # software rendering is slow; the interface stays sharp
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await wait(1.0)
	await t_menu()
	hud.board.later["learn"] = true    # t_choices asks it again
	await t_hero()
	await t_select()
	await t_orders()
	await t_card()
	await t_build()
	await t_train()
	await t_groups_keys()
	await t_bar()
	await t_minimap_camera()
	await t_panels()
	await t_pause()
	await t_still()
	await t_walls()
	await t_deaths()
	await t_choices()
	await t_lift_off()
	await t_end_screens()
	check("no errors in the log", catcher.errors.is_empty(), "%d errors" % catcher.errors.size())
	print("\n%d passed, %d failed" % [passed, failed.size()])
	for f in failed:
		print("  failed: ", f)
	get_tree().quit(0 if failed.is_empty() else 1)


func t_menu() -> void:
	var b := find_button(main.menu, "Controls")
	if b:
		await click(mid(b))
		await frames(3)
		await snap("menu_controls")
		check("menu: Controls opens the list", not main.menu.find_children("*", "RichTextLabel", true, false).filter(func(n): return n.is_visible_in_tree()).is_empty())
		await key(KEY_ESCAPE)
		check("menu: Esc closes the list", main.menu.find_children("*", "RichTextLabel", true, false).filter(func(n): return n.is_visible_in_tree()).is_empty())
	await click(mid(find_button(main.menu, "Settings")))
	await frames(3)
	check("menu: Settings opens the panel", is_instance_valid(main.settings))
	await click(mid(find_button(main.settings, "Low")))
	await click(mid(main.settings.find_children("*", "HSlider", true, false)[2]) - Vector2(80, 0))
	var kept := ConfigFile.new()
	kept.load(Hud.settings_path)
	check("settings are kept in the file", kept.get_value("settings", "quality") == 0 and kept.get_value("settings", "music") < 0.4, str(kept.get_value("settings", "music")))
	check("the music slider turns the music down", absf(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index("Music")) - Settings.value("music")) < 0.01)
	await key(KEY_ESCAPE)
	await frames(2)
	check("menu: Esc closes the settings", not is_instance_valid(main.settings))
	for b2: Button in main.menu.find_children("*", "Button", true, false):
		if "Standard" in b2.text:
			b = b2
	check("menu has a Standard button", b != null)
	await click(mid(b))
	await click(mid(b))   # an impatient second click must not start a second run
	await wait(2.6)
	grab()
	check("menu button starts a run", w != null and Run.difficulty == 1 and Run.stage == 1)
	check("a double click starts only one run", main.get_children().filter(func(n): return n is World and not n.is_queued_for_deletion()).size() == 1)
	skip(6)
	await frames(3)
	check("the mining step waits for the player", not hud._steps_done.has("mine"))
	check("landed and mining", w.phase == World.Phase.PLAY and w.mine("villager").all(func(e): return e.order_kind() == "gather"))


func t_select() -> void:
	await look(World.START + Vector2(0, 2))
	for u in w.mine("villager"):
		u.give({k = "hold"})
	var ws := w.mine("villager")
	for i in ws.size():
		ws[i].pos = World.START + Vector2(5 + i * 2.0, 5)
		ws[i].prev = ws[i].pos
	await frames(2)
	await click(on(ws[0]))
	check("click selects a unit", c.sel == [ws[0]], str(c.sel))
	await click(on(ws[2]), LEFT, true)
	check("Shift+click adds a unit", c.sel.size() == 2 and c.sel.has(ws[2]))
	var since := Time.get_ticks_msec()     # real time, as the game measures a double-click
	while Time.get_ticks_msec() - since < 400:
		await get_tree().process_frame
	await click(on(ws[2]), LEFT, true)
	check("Shift+click again removes it", c.sel == [ws[0]])
	await click(at(World.START + Vector2(10, -4)))
	check("click on empty ground clears the selection", c.sel.is_empty())
	await drag(on(ws[1]) - Vector2(25, 40), on(ws[3]) + Vector2(25, 40))
	check("drag selects the units inside", c.sel.size() == 3 and c.sel.has(ws[1]) and c.sel.has(ws[3]), str(c.sel.size()))
	await wait(0.4)
	await click(on(ws[4]))
	await button(on(ws[4]), LEFT, true, false, false, true)
	await button(on(ws[4]), LEFT, false)
	check("double-click selects all of that type", c.sel.size() == 6, str(c.sel.size()))
	await wait(0.4)
	await click(on(ws[0]))
	await click(on(ws[0]), LEFT, false, true)
	check("Ctrl+click selects all of that type", c.sel.size() == 6)
	await click(on(w.main_core()))
	check("click selects a building", c.sel == [w.main_core()])
	# let go of a drag on top of a panel, with all of them left of where it ends
	await wait(0.3)
	await look(World.START + Vector2(8, -4))
	c.select([w.main_core()])
	await frames(12)
	var corner := on(ws[0])
	for u in ws:
		corner = corner.min(on(u))
	await drag((corner - Vector2(30, 60)).max(Vector2(300, 130)), mid(hud._card))
	check("a drag that ends over a panel still selects", c.sel.size() >= 5 and not c.dragging and c.drag_from == Vector2.INF, "%d, dragging %s" % [c.sel.size(), c.dragging])
	c.dragging = false
	c.drag_from = Vector2.INF


func t_orders() -> void:
	await look(World.START + Vector2(0, 2))
	var ws := w.mine("villager")
	var u: Unit = ws[0]
	c.select([u])
	var goal := World.START + Vector2(9, 0)
	await click(at(goal), RIGHT)
	check("right-click moves", u.order_kind() == "move" and u.orders[0].p.distance_to(goal) < 1.0)
	await click(at(goal + Vector2(0, 3)), RIGHT, true)
	check("Shift+right-click queues", u.orders.size() == 2)
	var n: ResourceNode = w.nearest_node(World.START, "gold", 20)
	await click(at(n.pos, 1.2), RIGHT)
	check("right-click on gold mines", u.order_kind() == "gather" and u.orders[0].n == n)
	check("and ticks the mining step", hud._steps_done.has("mine"))
	var tree: ResourceNode = w.nearest_node(World.START, "wood", 24)
	await look(tree.pos)
	await click(at(tree.pos, 0.9), RIGHT)
	check("right-click on a tree chops", u.order_kind() == "gather" and u.orders[0].kind == "wood")
	check("and ticks the wood step", hud._steps_done.has("wood"))
	await look(World.START + Vector2(0, 2))
	var keep := w.main_core()
	keep.hp = keep.max_hp * 0.8
	await click(on(keep), RIGHT)
	check("right-click on a damaged building repairs", u.order_kind() == "build" and u.orders[0].b == keep)
	var hp := keep.hp
	skip(6)
	check("repair restores health", keep.hp > hp)
	keep.hp = keep.max_hp
	# chest
	var ch := w.add_chest("small", w.nearest_free(World.START + Vector2(9, -3)))
	ch.known = true
	Run.gold = 0
	await click(at(ch.pos, 0.6))
	check("click on a chest shows it", c.sel_chest == ch)
	await frames(12)
	await snap("chest_panel")
	c.select([u])
	await click(at(ch.pos, 0.6), RIGHT)
	check("right-click on a chest sends the unit", u.order_kind() == "buy")
	skip(8)
	check("a chest you can't afford stays shut", not ch.opened)
	Run.gold = 100
	await click(at(ch.pos, 0.6), RIGHT)
	skip(8)
	check("buying a chest works", ch.opened and Run.gold >= 100 - ch.cost and Run.gold <= 140 - ch.cost and Run.items.size() == 1)     # others may bring gold meanwhile
	await frames(4)
	# fighting
	var t := w.spawn_unit(0, "crossbow", World.START + Vector2(8, 3))
	var foe := w.spawn_unit(1, "tusker", World.START + Vector2(10, -6))
	skip(0.2)
	await frames(2)
	c.select([t])
	await click(on(foe), RIGHT)
	check("right-click on an enemy attacks", t.order_kind() == "attack" and t.orders[0].t == foe)
	await key(KEY_S)
	check("S stops", t.orders.is_empty())
	await key(KEY_D)
	check("D holds", t.order_kind() == "hold")
	await key(KEY_A)
	check("A enters attack mode", c.mode == "attack")
	await click(at(World.START + Vector2(9, 0)))
	check("A then click attack-moves", t.order_kind() == "amove" and c.mode == "")
	await key(KEY_A)
	await click(at(World.START + Vector2(9, 0)), RIGHT)
	check("right-click cancels attack mode", c.mode == "")
	await key(KEY_A)
	await key(KEY_ESCAPE)
	check("Esc cancels attack mode without pausing", c.mode == "" and not get_tree().paused)
	if get_tree().paused:
		hud.toggle_pause()
	w.kill(foe, null)
	await clear_units()


func t_card() -> void:
	var t := w.spawn_unit(0, "crossbow", World.START + Vector2(8, 3))
	c.select([t])
	await frames(1)
	await key(KEY_Q)
	check("a hotkey works right after selecting", t.drive_t > 0)
	await frames(12)
	await click(mid(slot(KEY_D)))
	check("card click: hold", t.order_kind() == "hold")
	await click(mid(slot(KEY_S)))
	check("card click: stop", t.orders.is_empty())
	await click(mid(slot(KEY_A)))
	check("card click: attack-move", c.mode == "attack")
	await frames(12)
	await click(mid(slot(KEY_V)))
	check("card click: cancel", c.mode == "")
	for a in [["friar", "pulse"], ["wagon", "siege"], ["owl", "barrage"]]:
		var u := w.spawn_unit(0, a[0], World.START + Vector2(8, 0))
		var foe := w.spawn_unit(1, "tusker", World.START + Vector2(10, -5))
		skip(0.2)
		c.select([u])
		await frames(12)
		await click(mid(slot(KEY_Q)))
		check("card click: " + a[1], u.ability_cd > 0)
		w.kill(foe, null)
	c.select(c.army())
	await frames(12)
	check("a mixed army shows every ability", hud._actions.has(KEY_Q) and hud._actions.has(KEY_W) and hud._actions.has(KEY_E) and hud._actions.has(KEY_R))
	await clear_units()


func t_build() -> void:
	await look(World.START + Vector2(4, 0))
	Run.gold = 1000
	Run.wood = 500
	for ch in w.chests.duplicate():     # on some maps one stands where this test builds
		if ch.pos.distance_to(World.START) < 26:
			w.chests.erase(ch)
			ch.queue_free()
	var ws := w.mine("villager")
	c.select([ws[0]])
	await frames(12)
	await key(KEY_Q)
	check("Q starts placing a Cottage", c.mode == "place" and c.place_type == "cottage" and c.ghost != null)
	await move(on(w.main_core()))
	await frames(2)
	check("the ghost turns red on a building", c.mode == "place" and not c.ghost_ok)
	await click(on(w.main_core()))
	check("a blocked spot is refused", w.mine("cottage").is_empty() and c.mode == "place")
	var spot := w.find_spot("cottage", World.START + Vector2(9, -4), 8.0)     # a rock may stand there on some maps
	await move(at(spot))
	await frames(2)
	await snap("placing")
	check("the ghost turns green on free ground", c.ghost_ok)
	await key(KEY_ESCAPE)
	check("Esc cancels placing without pausing", c.mode == "" and not get_tree().paused)
	if get_tree().paused:
		hud.toggle_pause()
	await key(KEY_Q)
	await key(KEY_W)
	check("another build key switches the building", c.place_type == "barracks")
	await click(at(spot), RIGHT)
	check("right-click cancels placing", c.mode == "")
	c.select([ws[0]])
	await frames(12)
	await click(mid(slot(KEY_Q)))
	await click(mid(slot(KEY_A)))
	check("a click on the card doesn't place a building", w.mine("cottage").is_empty())
	if c.mode != "place":
		await key(KEY_Q)
	await click(at(spot))
	check("click places the building and charges for it", w.mine("cottage").size() == 1 and absi(Run.gold - (1000 - DB.BUILDINGS.cottage.gold)) <= 20, str(Run.gold))
	check("the Villager goes to build", ws[0].order_kind() == "build")
	skip(26)
	check("the building gets finished", w.has_ready("cottage"))
	c.select([ws[0]])
	await key(KEY_Q)
	await move(at(spot + Vector2(0, 6)))
	await raw_key(KEY_SHIFT, true, true)
	await click(at(spot + Vector2(0, 6)), LEFT, true)
	check("Shift+click keeps placing", c.mode == "place")
	await click(at(spot + Vector2(4, 6)), LEFT, true)
	await raw_key(KEY_SHIFT, false)
	check("Shift+click places more", w.mine("cottage").size() == 3, str(w.mine("cottage").size()))
	c.cancel_mode()
	var half: Building = w.mine("cottage").filter(func(b): return b.progress < 1.0)[-1]
	c.select([half])
	await frames(2)
	var gold := Run.gold
	await key(KEY_V)
	check("V cancels a building and refunds it", not Entity.ok(half) and absi(Run.gold - gold - int(DB.BUILDINGS.cottage.gold * 0.75)) <= 20, "%d, was %d" % [Run.gold, gold])      # a Villager may bring gold in the same moment
	# the newer buildings have their own keys, and one of them ticks a first step
	w.place_building(0, "barracks", w.find_spot("barracks", World.START + Vector2(-4, -12))).name = "Temp"
	Run.wood = 500
	for k in {KEY_Z: "roost", KEY_X: "smithy", KEY_C: "beacon", KEY_V: "catapult"}:
		Run.gold = 1000
		c.select([ws[0]])
		await key(k)
		check("%s places a new building" % OS.get_keycode_string(k), c.mode == "place" and c.place_type == {KEY_Z: "roost", KEY_X: "smithy", KEY_C: "beacon", KEY_V: "catapult"}[k], c.place_type)
		c.cancel_mode()
	var shop := w.place_building(0, "smithy", w.find_spot("smithy", World.START + Vector2(-4, 14)))
	c.select([shop])
	await key(KEY_Q)
	check("Q starts research in the Smithy", shop.queue == ["crossbow_arms_1"], str(shop.queue))
	await frames(14)
	await key(KEY_Q)
	check("the next level comes up at once", shop.queue == ["crossbow_arms_1", "crossbow_arms_2"], str(shop.queue))
	await snap("research")
	await key(KEY_V)
	await key(KEY_V)
	check("V takes research back", shop.queue.is_empty())
	await frames(14)
	for b in w.mine("barracks"):
		w.kill(b, null)
	# needs a Barracks first
	c.select([ws[0]])
	await key(KEY_E)
	check("a Siege yard needs a Barracks", c.mode == "")
	Run.gold = 0
	await key(KEY_Q)
	check("no gold, no placing", c.mode == "")
	skip(30)


func t_train() -> void:
	Run.gold = 3000
	Run.wood = 1000
	var b := w.place_building(0, "barracks", w.find_spot("barracks", World.START + Vector2(10, -4)))
	var f := w.place_building(0, "siege_yard", w.find_spot("siege_yard", World.START + Vector2(4, -10)))
	for i in 6:
		w.place_building(0, "cottage", w.find_spot("cottage", World.START + Vector2(16, 6)))
	c.select([b])
	await key(KEY_Q)
	check("Q trains a Crossbowman", b.queue == ["crossbow"])
	await frames(12)
	await click(mid(slot(KEY_E)))
	check("card click trains a Friar", b.queue == ["crossbow", "friar"])
	await frames(12)
	await snap("training")
	await key(KEY_V)
	check("V cancels the last unit", b.queue == ["crossbow"])
	await key(KEY_Q, true)
	check("Shift+Q fills the queue", b.queue.size() == 5, str(b.queue.size()))
	var goal := World.START + Vector2(12, 5)
	await look(World.START + Vector2(6, 0))
	await click(at(goal), RIGHT)
	check("right-click sets the rally point", b.rally.distance_to(goal) < 1.0)
	skip(14)
	var t := w.mine("crossbow")
	check("the Crossbowman arrives and walks to the rally point", t.size() >= 1 and t[0].order_kind() in ["move", "idle"])
	c.select([b, f])
	await key(KEY_A)       # after the four of the Barracks
	check("two building types: both can train", f.queue == ["wagon"], str(f.queue))
	Run.gold = 0
	b.queue = []
	c.select([b])
	await key(KEY_Q)
	check("no gold, no unit", b.queue.is_empty())
	await clear_units()


func t_groups_keys() -> void:
	var ts := []
	for i in 4:
		ts.append(w.spawn_unit(0, "crossbow", World.START + Vector2(6 + i * 1.5, 5)))
	await look(World.START + Vector2(4, 2))
	c.select(ts)
	await key(KEY_1, false, true)
	c.select([w.main_core()])
	await key(KEY_1)
	check("Ctrl+1 then 1 recalls the group", c.sel.size() == 4 and c.sel.has(ts[0]))
	await look(Vector2(70, 60))
	await wait(0.4)
	for down in [true, false, true, false]:
		raw_key(KEY_1, down)   # not awaited: a double tap has to be quick
	await frames(3)
	check("1 twice jumps to the group", c.focus.distance_to(ts[0].pos) < 6.0)
	# Alt+number saves a group too
	c.select(ts.slice(0, 2))
	await key(KEY_2, false, false, true)
	c.select([w.main_core()])
	await key(KEY_2)
	check("Alt+2 then 2 recalls the group", c.sel.size() == 2 and c.sel.has(ts[0]))
	var help := Hud.help_text()
	check("the hint names the key that works", "Ctrl+1..9" in help.text)
	help.free()
	c.select([w.main_core()])
	await key(KEY_1, true)
	await key(KEY_1)
	check("Shift+1 adds to the group", c.sel.size() == 5)
	await key(KEY_F2)
	check("F2 selects the army", c.sel.size() == 4)
	await frames(3)
	await click(mid(hud._sel_box.get_child(0).get_child(1)))
	check("click on a picture in the selection panel picks that unit", c.sel.size() == 1 and c.sel[0].type == "crossbow")
	while w.mine("villager").size() < 4:       # some may have died in the fights before
		w.spawn_unit(0, "villager", World.START + Vector2(5, 5))
	var ws := w.mine("villager")
	for u in ws:
		u.give({k = "hold"})
	ws[3].orders = []
	await look(Vector2(70, 60))
	await key(KEY_TAB)
	check("Tab finds the idle Villager", c.sel == [ws[3]] and c.focus.distance_to(ws[3].pos) < 8.0)
	await frames(12)
	c.select([])
	await click(mid(hud._idle))
	check("the idle Villager button works", c.sel == [ws[3]])
	await look(Vector2(70, 60))
	w.under_attack_t = -99.0
	await key(KEY_SPACE)
	check("Space goes to the base", c.focus.distance_to(w.main_core().pos) < 8.0)
	w.under_attack_t = w.time
	w.under_attack_pos = Vector2(80, 80)
	await key(KEY_SPACE)
	check("Space goes to an attack first", c.focus.distance_to(Vector2(80, 80)) < 2.0)
	w.under_attack_t = -99.0


## The bar at the bottom and the sign at the top.
func t_bar() -> void:
	Run.gold = 480
	Run.wood = 90
	await frames(3)
	var early: String = hud._res.gold.text
	await wait(1.5)          # the sign counts in seconds, and a quick computer makes 90 frames in half of one
	check("the sign counts up to what there is", early != "480" and hud._res.gold.text == "480" and hud._res.wood.text == "90", "%s, then %s and %s" % [early, hud._res.gold.text, hud._res.wood.text])
	Run.gold = 100
	await wait(1.5)
	check("and down again", hud._res.gold.text == "100", hud._res.gold.text)
	c.select([])
	await frames(12)
	check("with nothing to command there are no empty buttons", not hud._card.visible and hud._quick.visible)
	await click(mid(hud._sel_box.get_child(0)))
	check("with nothing selected the bar shows everyone, and a click picks a kind", not c.sel.is_empty() and c.sel.all(func(e): return e.type == c.sel[0].type and e.team == 0))
	c.select([])
	await frames(12)
	await click(mid(hud._quick.get_child(0)))
	check("the army button selects the army", c.sel.size() == c.army().size() and not c.sel.is_empty())
	await frames(12)
	check("and the commands are back", hud._card.visible and not hud._quick.visible)
	# beside the bar lies the battlefield
	c.select([])
	var f := c.focus
	var u: Unit = c.army()[0]
	var at := Vector2(hud.minimap.get_parent().get_global_rect().position.x - 60, 800)
	c.focus += u.pos - c.ground_at(at)
	await frames(3)
	await click(on(u))
	check("a click beside the bar reaches the ground", on(u).y > 760 and c.sel == [u], str(on(u)))
	c.focus = f


func t_minimap_camera() -> void:
	c.select([])
	var r := hud.minimap.get_global_rect()
	var spot := Vector2(64, 50)
	await click(r.position + spot / World.SIZE * r.size)
	await frames(2)
	check("minimap click moves the camera", c.focus.distance_to(spot) < 2.0)
	var t: Unit = w.mine("crossbow")[0]
	c.select([t])
	await click(r.position + spot / World.SIZE * r.size, RIGHT)
	check("minimap right-click moves units", t.order_kind() == "move" and t.orders[0].p.distance_to(spot) < 4.0)
	await key(KEY_A)
	await click(r.position + spot / World.SIZE * r.size)
	check("A then minimap click attack-moves", t.order_kind() == "amove" and c.mode == "")
	await look(World.START)
	var z := c.zoom
	await click(Vector2(800, 400), MOUSE_BUTTON_WHEEL_UP)
	check("wheel zooms in", c.zoom < z)
	z = c.zoom
	await click(Vector2(800, 400), MOUSE_BUTTON_WHEEL_DOWN)
	check("wheel zooms out", c.zoom > z)
	c.zoom = 34.0
	await look(Vector2(64, 64))
	await move(Vector2(800, 450))
	await button(Vector2(800, 450), MOUSE_BUTTON_MIDDLE, true)
	await move(Vector2(700, 450), MOUSE_BUTTON_MASK_MIDDLE)
	await button(Vector2(700, 450), MOUSE_BUTTON_MIDDLE, false)
	check("middle-drag pans the camera", c.focus.x > 65.0 and c.pan_from == Vector2.INF)
	Controls.focus_for_tests = true
	var f := c.focus
	await raw_key(KEY_RIGHT, true)
	await wait(0.3)
	await raw_key(KEY_RIGHT, false)
	check("arrow keys move the camera", c.focus.x > f.x)
	var full := get_viewport().get_visible_rect().size
	for e in [["left", Vector2(0, 450), Vector2(-1, 0)], ["right", Vector2(full.x - 1, 450), Vector2(1, 0)],
			["top", Vector2(800, 0), Vector2(0, -1)], ["bottom", Vector2(800, full.y - 1), Vector2(0, 1)],
			["bottom right corner", full - Vector2.ONE, Vector2(1, 1)]]:
		c.focus = Vector2(64, 64)
		await move(Vector2(800, 450))
		await frames(2)
		f = c.focus
		await move(e[1])
		await wait(0.4)
		var went := (c.focus - f).normalized()
		check("the %s of the screen moves the camera that way" % e[0], c.focus.distance_to(f) > 5.0 and went.dot(e[2].normalized()) > 0.99, str(c.focus - f))
	await move(Vector2(800, 450))
	f = c.focus
	await wait(0.3)
	check("away from the edge it stands still", c.focus == f)
	# a box begun in the middle and dragged past the edge keeps its corner on the ground
	c.focus = Vector2(64, 64)
	await button(Vector2(800, 450), MOUSE_BUTTON_LEFT, true)
	var ground := c.ground_at(c.drag_from)
	await move(Vector2(0, 450), MOUSE_BUTTON_MASK_LEFT)
	await wait(0.4)
	check("a selection box can be pulled past the edge", c.focus.x < 60.0 and c.ground_at(c.drag_from).distance_to(ground) < 0.5, str([c.focus, ground, c.ground_at(c.drag_from)]))
	await button(Vector2(0, 450), MOUSE_BUTTON_LEFT, false)
	await wait(0.1)
	get_window().propagate_notification(NOTIFICATION_WM_MOUSE_EXIT)
	f = c.focus
	await wait(0.3)
	check("the camera stops when the pointer leaves the window", c.focus == f, str(c.focus - f))
	await move(Vector2(2, 450))
	await wait(0.2)
	check("and goes on when it comes back", c.focus.x < f.x)
	await move(Vector2(800, 450))
	Settings.change("edge", false)
	await move(Vector2(0, 450))
	f = c.focus
	await wait(0.3)
	check("switched off, the edge does nothing", c.focus == f)
	Settings.change("edge", true)
	await move(Vector2(800, 450))
	Controls.focus_for_tests = false


func t_panels() -> void:
	var t: Unit = w.mine("crossbow")[0]
	await look(World.START)
	c.select([t])
	t.give({k = "hold"})
	await frames(12)
	for n in [["selection panel", hud._sel_panel], ["command card", hud._card.get_parent()], ["goal panel", hud._obj.get_parent()], ["resource bar", hud._res.gold.get_parent().get_parent()]]:
		var r: Rect2 = n[1].get_global_rect()
		var p := r.position + Vector2(r.size.x * 0.5, 5)
		await click(p, RIGHT)
		await click(p)
		check("clicks don't leak through the " + n[0], t.order_kind() == "hold" and c.sel == [t])
	await t_steps()
	Run.items = {}
	for id in DB.ITEMS:
		Run.items[id] = 2
	for id in DB.ITEMS:
		Run.enemy_items[id] = 2
	Run.items_changed.emit()
	await frames(12)
	# the empty space between and beside the items must let clicks through
	c.select([])
	var f := c.focus
	await look(t.pos + Vector2(0, 10))
	await click(on(t))
	check("the gaps in the middle column let clicks through", c.sel == [t])
	c.focus = f
	# tooltips
	for n in [["command card", slot(KEY_Q), "Down in One"], ["gold", hud._res.gold.get_parent(), "Gold"], ["item", hud._items_row.get_child(0), DB.item(Run.items.keys()[0]).name]]:
		await move(mid(n[1]))
		await frames(3)
		var tip := hud._tip.get_global_rect()
		check("tooltip: " + n[0], hud._tip.visible and n[2] in hud._tip_text.get_parsed_text() and get_viewport().get_visible_rect().encloses(tip), hud._tip_text.get_parsed_text())
		check("tooltip doesn't cover its owner: " + n[0], not tip.intersects(n[1].get_global_rect()))
	await t_hive_list()
	await move(mid(slot(KEY_Q)))
	c.select([w.main_core()])
	await frames(14)
	check("a tooltip follows the card when it changes", hud._tip.visible and "Villager" in hud._tip_text.get_parsed_text(), hud._tip_text.get_parsed_text())
	await move(Vector2(800, 420))
	await frames(2)
	check("the tooltip goes away", not hud._tip.visible)
	# nothing in the middle column may overlap, with every item and a toast up
	hud._on_item("orbital", false)
	hud._on_item("contagion", false)
	hud.set_process(false)   # it would hide the boss bar and LIFT OFF again
	hud._boss_box.visible = true
	hud._lift.visible = true
	hud._idle.visible = true
	hud.alert("A warning")
	await wait(0.4)
	var parts := {items = hud._items_row, boss = hud._boss_box, lift = hud._lift, toast = hud._toast_box, goals = hud._obj.get_parent(), hive = hud._enemy_box,
		resources = hud._res.gold.get_parent().get_parent(), selection = hud._sel_panel, card = hud._card.get_parent(), map = hud.minimap.get_parent(), idle = hud._idle, log = hud._log, alert = hud._alert}
	if hud._hints != null and hud._steps_done.size() < Hud.STEPS.size():     # with every step done it is on its way out
		parts.hints = hud._hints
	for i in 6:
		hud.log_message("A fairly long line of news number %d for the log" % i, UI.TEXT)
	await frames(4)
	var ks := parts.keys()
	var bad := []
	for i in ks.size():
		for j in range(i + 1, ks.size()):
			var a: Rect2 = parts[ks[i]].get_global_rect()
			var b: Rect2 = parts[ks[j]].get_global_rect()
			if a.intersects(b) and parts[ks[i]].is_visible_in_tree() and parts[ks[j]].is_visible_in_tree():
				bad.append("%s/%s" % [ks[i], ks[j]])
	check("nothing overlaps with every item on both sides", bad.is_empty(), ", ".join(bad))
	check("the bars, LIFT OFF and a toast were really showing", hud._boss_box.is_visible_in_tree() and hud._lift.is_visible_in_tree() and hud._toast_box.size.y > 50)
	await snap("full")
	hud.set_process(true)
	hud._boss_box.visible = false
	hud._lift.visible = false
	Run.items = {}
	Run.enemy_items = {}
	Run.items_changed.emit()


## The hive icon: a count, a list on hover, a click to pin it, a flash for something new.
func t_hive_list() -> void:
	await move(Vector2(800, 420))
	await frames(2)
	check("the hive's list is closed", not hud._enemy_list.visible and hud._enemy_count.text == str(DB.ITEMS.size() * 2))
	Run.enemy_items = {dressing = 1, volatile = 2, broodcore = 1}
	Run.items_changed.emit()
	await frames(2)
	await move(mid(hud._enemy_box))
	await frames(3)
	var text := " ".join(hud._enemy_list.find_children("*", "Label", true, false).map(func(l): return l.text))
	check("hovering the icon opens it, with names and descriptions", hud._enemy_list.visible and DB.ITEMS.volatile.name in text and DB.ITEMS.broodcore.desc in text and "x2" in text, text)
	check("it stays on the screen and beside the icon", get_viewport().get_visible_rect().encloses(hud._enemy_list.get_global_rect()) and not hud._enemy_list.get_global_rect().intersects(hud._enemy_box.get_global_rect()))
	await snap("hive_list")
	await move(mid(hud._enemy_list))
	await frames(3)
	check("it stays open under the mouse", hud._enemy_list.visible)
	await move(Vector2(800, 600))
	await frames(3)
	check("and closes when the mouse leaves", not hud._enemy_list.visible)
	await click(mid(hud._enemy_box))
	await move(Vector2(800, 600))
	await frames(3)
	check("a click pins it", hud._enemy_list.visible)
	await click(mid(hud._enemy_box))
	await move(Vector2(800, 600))
	await frames(3)
	check("another one lets go", not hud._enemy_list.visible)
	hud._on_item("stasis", true)
	await frames(2)
	check("a new hive item flashes with its name", hud._enemy_new.visible and DB.ITEMS.stasis.name in hud._enemy_new.text)
	check("and a card says what it does", hud._hive_card.visible and hud._hive_card.find_children("*", "Label", true, false).any(func(l): return l.text == DB.ITEMS.stasis.desc))
	w.message.emit("The orcs are attacking", Color("ff6a5a"))
	check("an attack shows the banner and a direction", hud._banner.visible and hud._banner_text.text == "The orcs are attacking" and hud.incoming() != Vector2.INF)
	check("compass words fit the map", Hud.compass(Vector2(0, -1)) == "north" and Hud.compass(Vector2(1, 1)) == "south-east" and Hud.compass(Vector2(-1, 0.1)) == "west")
	hud.advise("test", "A hint", 5.0)
	hud._advised.other = w.time + 9.0
	check("a hint shows above the selection", hud._advice.visible and hud._advice.text == "A hint")
	for id in DB.ITEMS:
		Run.enemy_items[id] = 2
	Run.items_changed.emit()
	await frames(4)


func t_pause() -> void:
	await key(KEY_ESCAPE)
	check("Esc pauses", get_tree().paused and hud._pause.visible)
	check("no stage title lies over the pause panel", not hud.show.visible)
	await frames(3)
	await snap("pause")
	var t := w.time
	var gold := Run.gold
	await key(KEY_G)
	await click(Vector2(600, 60))
	await wait(0.2)
	check("the game stands still while paused", w.time == t and Run.gold == gold)
	await key(KEY_ESCAPE)
	check("Esc resumes", not get_tree().paused and not hud._pause.visible)
	check("and the titles are back after it", hud.show.visible)
	await key(KEY_ESCAPE)
	await click(mid(find_button(hud._pause, "Resume")))
	check("the Resume button works", not get_tree().paused)
	await key(KEY_ESCAPE)
	var m := Sfx.muted
	await click(mid(find_button(hud._pause, "Sound")))
	check("the sound button works", Sfx.muted != m)
	await key(KEY_M)
	check("M turns sound on and off", Sfx.muted == m)
	await key(KEY_ESCAPE)


func t_deaths() -> void:
	# things that die while selected, hovered or listed must not cause errors
	var before := catcher.errors.size()
	await look(World.START + Vector2(4, 2))
	var foe := w.spawn_unit(1, "tusker", World.START + Vector2(10, -4))
	skip(0.2)
	await frames(2)
	await move(on(foe) + Vector2(1, 1))
	check("the pointer finds an enemy", c.hover == foe)
	await click(on(foe))
	check("click selects an enemy", c.sel == [foe])
	await frames(12)
	w.kill(foe, null)
	await frames(15)
	var b: Building = w.mine("barracks")[0]
	c.select([b])
	await frames(12)
	w.kill(b, null)
	await frames(15)
	c.select(w.mine("crossbow"))
	await frames(12)
	for t in w.mine("crossbow"):
		w.kill(t, null)
	await frames(15)
	check("deaths cause no errors", catcher.errors.size() == before)
	check("dead units leave the selection", c.sel.is_empty())


func t_choices() -> void:
	Run.horns = []
	w.learn = Choices.FIRST_HORNS.duplicate()
	hud.board.ask_again("learn")
	look(World.START)
	await wait(0.7)
	var cards: Array = hud.board._row.get_children()
	check("the horn asks", hud.board.is_visible_in_tree() and cards.size() == 3 and hud.horn[0].visible)
	await snap("horn")
	await click(mid(hud.board._aside))
	await wait(0.3)
	check("later is fine too", not hud.board.visible and w.learn.size() == 3)
	await click(mid(hud.horn[0]))
	await wait(0.3)
	check("the slot asks again", hud.board.visible)
	await click(mid(hud.board._row.get_child(0)))
	await wait(0.4)
	check("a click on a card learns it", Run.horns == ["rocks"] and not hud.board.visible)
	await key(KEY_T)
	check("T takes aim", c.mode == "horn" and c.ghost != null)
	await click(Vector2(800, 300), RIGHT)
	check("right-click puts it away", c.mode == "")
	await click(mid(hud.horn[0]))
	await click(at(World.START + Vector2(5, -5)))
	check("a click on the ground blows it", c.mode == "" and w.horn_left("rocks") > 100)
	var f := w.add_find("merchant", World.START + Vector2(0, -8))
	f.goods = ["scope", "leech", "dice"]
	f.known = true
	f.met = true
	Run.gold = 2000
	await wait(0.4)
	check("the merchant shows three things", hud.board._row.get_child_count() == 3 and hud.board.visible)
	await click(mid(hud.board._row.get_child(1)))
	check("and sells one", Run.items.get("leech", 0) == 1 and w.finds.all(func(x): return x != f))
	await wait(0.4)
	f = w.add_find("cart", World.START + Vector2(7, -7))
	f.known = true
	await click(at(f.pos, 0.9))
	check("a click on a find shows it", c.sel_chest == f)
	var u := w.spawn_unit(0, "crossbow", World.START + Vector2(4, -4))
	c.select([u])
	await click(at(f.pos, 0.9), RIGHT)
	check("right-click sends the unit there", u.order_kind() == "buy")
	w._gone(f)
	await clear_units()


func t_lift_off() -> void:
	for e in w.ents.duplicate():
		if Entity.ok(e) and e.team == DB.ENEMY and e.type in ["great_hall", "war_tent"]:
			w.kill(e, null)
	await frames(12)
	check("killing the hive clears the stage", w.phase == World.Phase.CLEARED and hud._lift.visible)
	await snap("cleared")
	await wait(2.8)
	check("the first steps rest once a stage is won", hud._hints == null or not hud._hints.visible)
	check("then the summary shows what this stage brought", hud._summary.visible and hud._summary.find_children("*", "Label", true, false).any(func(l): return l.text == w.stage.name + " is yours"))
	check("LIFT OFF stays clear of it", not hud._summary.get_global_rect().intersects(hud._lift.get_global_rect()))
	var cards: Array = hud.board._row.get_children()
	check("three things to choose from, clear of the summary", hud.board.is_visible_in_tree() and cards.size() == 3 and not hud.board.get_global_rect().intersects(hud._summary.get_global_rect()), "%s %s" % [hud.board.get_global_rect(), hud._summary.get_global_rect()])
	var second: String = w.gifts[1]
	var had: int = Run.items.get(second, 0)
	await click(mid(cards[1]))
	check("a click takes the second", Run.items.get(second, 0) == had + 1 and w.gifts.is_empty())
	await wait(0.6)
	cards = hud.board._row.get_children()
	check("two flights to choose from, clear of the button and the summary", hud.board.is_visible_in_tree() and cards.size() == 2 and not hud.board.get_global_rect().intersects(hud._lift.get_global_rect())
		and not hud.board.get_global_rect().intersects(hud._summary.get_global_rect()), "%s %s" % [cards.size(), hud._summary.get_global_rect()])
	check("the summary stays off the command bar", hud._summary.get_global_rect().end.y <= hud._sel_panel.get_global_rect().position.y - 40, str(hud._summary.get_global_rect()))
	await click(mid(cards[1]))
	check("a click picks the second", w.offer_pick == 1)
	w.offers[1] = "village"           # one without extra buildings
	var worlds := w
	var bs := w.mine().filter(func(e): return e.is_building).size()
	await click(mid(hud._lift))
	check("LIFT OFF starts the engines", w.phase == World.Phase.LIFTOFF)
	await wait(0.8)
	check("the panels make room for the flight", hud.root.modulate.a < 0.05 and c.sel.is_empty())
	c.select([w.main_core()])
	Run.gold = 500
	await key(KEY_Q)
	check("no training while flying", w.main_core().queue.is_empty() and Run.gold == 500)
	skip(4.5)
	var n := 0
	while (not is_instance_valid(main.world) or main.world == worlds) and n < 100:
		await wait(0.1)
		n += 1
	await wait(1.8)
	grab()
	skip(5)
	await frames(3)
	check("no first steps on stage 2", hud._hints == null)
	check("the base lands on stage 2 with its buildings", Run.stage == 2 and w.mine().filter(func(e): return e.is_building).size() == bs, "%d of %d" % [w.mine().filter(func(e): return e.is_building).size(), bs])


func t_end_screens() -> void:
	for v in w.mine("villager"):
		w.kill(v, null)
	w.kill(w.main_core(), null)
	for b in w.mine("keep"):
		w.kill(b, null)
	await wait(3.2)
	await snap("game_over")
	var b := find_button(hud, "New run")
	check("losing the last Keep shows the end screen", b != null)
	check("with advice for the next run", hud.find_children("*", "Label", true, false).any(func(l): return l.text.begins_with("Next time: ")))
	await key(KEY_ESCAPE)
	check("Esc doesn't pause the end screen", not get_tree().paused)
	if get_tree().paused:
		hud.toggle_pause()
	if b:
		await click(mid(b))
		await click(mid(b))
	await wait(2.8)
	check("New run starts again", is_instance_valid(main.world) and main.world != w and Run.stage == 1)
	grab()
	skip(5)
	# quit right after losing: the old end screen must not follow into the next run
	for v in w.mine("villager"):
		w.kill(v, null)
	w.kill(w.main_core(), null)
	await frames(2)
	main.start_run(1)
	await wait(4.0)
	grab()
	check("a new run right after losing gets no stale end screen", find_button(hud, "New run") == null)
	Hud.set_tips_off(false)
	await start_stage(1)
	await click(mid(find_button(hud, "Hide")))
	await frames(3)
	check("Hide removes the first steps for good", hud._hints == null and Hud.tips_off())
	await start_stage(6)
	w.ai.wake_boss()
	await frames(12)
	var by := World.START + Vector2(1, -1).normalized() * 11.0   # where it attacks the Keep
	check("the boss at the Keep fits under the boss bar", at(by, 8.0).y > hud._boss_box.get_global_rect().end.y, "%d under %d" % [at(by, 8.0).y, hud._boss_box.get_global_rect().end.y])
	check("the boss bar shows", hud._boss_box.visible)
	w.boss.hp = w.boss.max_hp * 0.6
	await frames(3)
	await snap("boss")
	w.kill(w.boss, null)
	await wait(3.2)
	check("first the Stronghold comes down", find_button(hud, "Menu") == null)
	var t := 0.0
	while find_button(hud, "Menu") == null and t < 12.0:      # the card waits for the fall, 7.5 s of the game
		await wait(0.25)
		t += 0.25
	await wait(0.5)
	await snap("victory")
	b = find_button(hud, "Menu")
	check("killing the boss shows the victory screen", b != null)
	if b:
		await click(mid(b))
	await wait(0.8)
	check("Menu goes back to the menu", is_instance_valid(main.menu) and not is_instance_valid(main.world))
	# quit from the pause menu while a stage is still loading
	main.start_run(0)
	await wait(0.7)
	main.show_menu()
	await wait(2.2)
	check("leaving during loading ends in the menu", is_instance_valid(main.menu) and not is_instance_valid(main.world) and main.fade.modulate.a < 0.1)


func t_steps() -> void:
	hud._steps_done.erase("runner")      # a tower may have shot one while the clicks went on
	check("the first steps ticked off so far: mine, wood, build, train, chest, tech", hud._steps_done.size() == 7, str(hud._steps_done.keys()))
	var u := w.spawn_unit(1, "runner", World.START + Vector2(12, -6))
	u.carried_credits = 40
	var cr := Run.gold
	Run.items.lucky_coin = 1   # pays for every kill, on top of what the Loot runner carries
	w.kill(u, null)
	check("killing a Loot runner pays and ticks its step", Run.gold == cr + 40 + Run.reward(2 * Run.count(DB.PLAYER, "lucky_coin")) and (hud._hints == null or hud._steps_done.has("runner")), "%d gold more, %s" % [Run.gold - cr, hud._steps_done.keys()])
	await frames(2)
	await snap("steps_done")
	check("the list won't come back once it is done", Hud.tips_off())


## The hero's portrait and key. Afterwards there is none, because the other tests count units.
func t_hero() -> void:
	var h := w.hero()
	check("a run begins with a hero", h != null and hud.hero_slot.visible)
	await key(KEY_H)
	check("H selects it", c.sel == [h])
	await key(KEY_H)
	await wait(0.6)
	check("twice goes there", c.focus.distance_to(h.pos) < 3.0, "%s %s" % [c.focus, h.pos])
	c.select([])
	await click(mid(hud.hero_slot))
	check("a click on the portrait selects it", c.sel == [h])
	c.select([])
	w.drop(h, false)
	Run.hero = ""
	await frames(3)
	check("no hero, no portrait", not hud.hero_slot.visible)


func t_still() -> void:
	c.cancel_mode()
	await key(KEY_P)
	var t := w.time
	await wait(0.4)
	check("P stops time", w.time == t and hud.frozen and hud._still.is_visible_in_tree() and not get_tree().paused)
	var v: Unit = w.mine("villager")[0]
	c.select([v])
	await frames(3)
	await key(KEY_S)
	await click(at(v.pos + Vector2(3, 2)), RIGHT)
	check("orders still count", v.order_kind() == "move", v.order_kind())
	var f := c.focus
	c.focus += Vector2(5, 0)
	await wait(0.3)
	check("and the camera moves", c.focus != f)
	await key(KEY_P)
	await wait(0.3)
	check("P lets it go on", w.time > t and not hud.frozen)
	await key(KEY_EQUAL)
	await frames(3)
	check("+ is double speed", Engine.time_scale == 2.0, str(Engine.time_scale))
	await key(KEY_MINUS)
	await key(KEY_MINUS)
	await frames(3)
	check("- twice is half speed", Engine.time_scale == 0.5, str(Engine.time_scale))
	await click(mid(hud._pace_buttons[1.0]))
	await frames(3)
	check("the button brings it back to normal", Engine.time_scale == 1.0, str(Engine.time_scale))
	await key(KEY_P)
	await key(KEY_ESCAPE)
	check("the pause menu opens over it", get_tree().paused)
	await key(KEY_ESCAPE)
	check("and leaves time as it was", not get_tree().paused and hud.frozen)
	await key(KEY_P)


func t_walls() -> void:
	await clear_units()
	Run.gold = 2000
	Run.wood = 2000
	var v := w.spawn_unit(0, "villager", w.nearest_free(World.START + Vector2(8, 6)))
	var a := w.find_spot("keep", World.START + Vector2(10, 2), 24.0, DB.PLAYER, true)
	await look(a)
	c.select([v])
	await frames(3)
	await key(KEY_D)
	check("D starts a wall", c.mode == "place" and c.place_type == "wall")
	await drag(at(a - Vector2(1, 0)), at(a + Vector2(2.6, 0)))
	var n := w.mine("wall").size()
	check("dragging draws a line of it", n >= 2 and c.mode == "", str(n))
	for b in w.mine("wall"):
		b.progress = 1.0
		b.hp = b.max_hp
	v.orders.clear()
	c.select([w.mine("wall")[0]])
	await wait(0.4)
	await key(KEY_Q)
	check("Q makes a gate of a piece", w.mine("gate").size() == 1 and w.mine("wall").size() == n - 1)
	c.select(w.mine("wall") + w.mine("gate"))
	await wait(0.4)
	await key(KEY_V)
	check("V tears them down", w.walls == 0, str(w.walls))
	await clear_units()
