class_name Summary
extends VBoxContainer
## The player and the hive side by side: chests, items, kills, time. Shown when a stage is won and when the run ends.

## What a side has got since `before` (item id -> count).
static func gained(now: Dictionary, before: Dictionary) -> Dictionary:
	var out := {}
	for id in now:
		var n: int = now[id] - before.get(id, 0)
		if n > 0:
			out[id] = n
	return out


## start: what mark() returned when this stretch began; {} = the whole run. narrow: for the side of the screen.
static func make(hud: Hud, start := {}, narrow := false) -> Summary:
	var s := Summary.new()
	s.add_theme_constant_override("separation", 12)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := GridContainer.new()
	top.columns = 2 if narrow else 4
	top.add_theme_constant_override("h_separation", 34)
	top.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	s.add_child(top)
	var t := int(Run.time - start.get("time", 0.0))
	for f in [["Time", "%d:%02d" % [t / 60, t % 60]], ["Kills", str(Run.kills - start.get("kills", 0))]]:
		top.add_child(_fact(f[0], f[1], UI.TEXT))
	var mine: int = Run.chests - start.get("chests", 0)
	var theirs: int = Run.enemy_chests - start.get("enemy_chests", 0)
	top.add_child(_fact("Chests you opened", str(mine), UI.GOLD))
	top.add_child(_fact("Chests the orcs opened", str(theirs), Color("ff8f6a")))
	for side in [["Your items", gained(Run.items, start.get("items", {})), UI.GOLD, "No items", "New for you"],
			["The orcs' items", gained(Run.enemy_items, start.get("enemy_items", {})), Color("ff8f6a"), "Nothing. You kept them poor.", "New for the orcs"]]:
		var row := BoxContainer.new()
		row.vertical = narrow
		row.add_theme_constant_override("separation", 2 if narrow else 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.add_child(row)
		var l := UI.label(side[0] if start.is_empty() else side[4], 18, side[2], true)
		l.custom_minimum_size.x = 190
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		row.add_child(l)
		if side[1].is_empty():
			row.add_child(UI.label(side[3], 16, UI.DIM))
			continue
		var flow := HFlowContainer.new()
		flow.custom_minimum_size.x = 380 if narrow else 440
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(flow)
		var size := 38 if side[1].size() <= 24 else 26
		for id in side[1]:
			flow.add_child(hud._item_chip(id, side[1][id], size))
	return s


## The totals now, to compare with later.
static func mark() -> Dictionary:
	return {time = Run.time, kills = Run.kills, chests = Run.chests, enemy_chests = Run.enemy_chests, items = Run.items.duplicate(), enemy_items = Run.enemy_items.duplicate()}


static func _fact(name_: String, value: String, col: Color) -> Control:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", -4)
	for l in [UI.loose(UI.label(value, 36, col, true), 6), UI.label(name_, 16, UI.DIM)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	return v


## One piece of advice after a lost run, for what went wrong most.
static func advice(w: World) -> String:
	if Run.stage == 1 and Run.time < 240.0 and Run.kills < 25:
		return "The first attack comes about two minutes in. Have 4 soldiers and a watchtower (villager, then R) on the side they come from."
	if Run.enemy_chests > Run.chests:
		return "The orcs opened more chests than you. Buy some early, and catch their loot runners: they carry the money."
	if Run.enemy_items.size() >= 5:
		return "The orcs had %d kinds of items. Destroy their loot pile and they lose the newest one. Catch runners on the way home and they drop the chest." % Run.enemy_items.size()
	if Run.research.size() < Run.stage:
		return "You had %d research levels. A Smithy makes the whole army stronger for the rest of the run." % Run.research.size()
	if Run.gold > 500:
		return "You still had %d gold. Spend it: more barracks, more soldiers, more chests." % Run.gold
	if w.mine("watchtower").size() + w.mine("catapult").size() < 2:
		return "Watchtowers and catapults hold the base while your army is away."
	return "Every minute makes the orcs stronger. Strike as soon as a raid on you has failed."
