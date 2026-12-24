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


## start: what mark() returned when this stretch began; {} = the whole run.
static func make(hud: Hud, start := {}) -> Summary:
	var s := Summary.new()
	s.add_theme_constant_override("separation", 12)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 34)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	s.add_child(top)
	var t := int(Run.time - start.get("time", 0.0))
	for f in [["Time", "%d:%02d" % [t / 60, t % 60]], ["Kills", str(Run.kills - start.get("kills", 0))]]:
		top.add_child(_fact(f[0], f[1], UI.TEXT))
	var mine: int = Run.chests - start.get("chests", 0)
	var theirs: int = Run.enemy_chests - start.get("enemy_chests", 0)
	top.add_child(_fact("Chests you opened", str(mine), UI.GOLD))
	top.add_child(_fact("Chests the hive opened", str(theirs), DB.ENEMY_COLOR))
	for side in [["Your items", gained(Run.items, start.get("items", {})), UI.GOLD, "No items", "New for you"],
			["The hive's items", gained(Run.enemy_items, start.get("enemy_items", {})), DB.ENEMY_COLOR, "Nothing. You kept it poor.", "New for the hive"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		s.add_child(row)
		var l := UI.label(side[0] if start.is_empty() else side[4], 16, side[2], true)
		l.custom_minimum_size.x = 176
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		if side[1].is_empty():
			row.add_child(UI.label(side[3], 16, UI.DIM))
			continue
		var flow := HFlowContainer.new()
		flow.custom_minimum_size.x = 440
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(flow)
		var size := 26 if side[1].size() <= 24 else 18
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
	for l in [UI.label(value, 30, col, true), UI.label(name_, 14, UI.DIM)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	return v


## One piece of advice after a lost run, for what went wrong most.
static func advice(w: World) -> String:
	if Run.stage == 1 and Run.time < 240.0 and Run.kills < 25:
		return "The first attack comes about two minutes in. Have 4 Troopers and a Sentry (Rig, then R) on the side the hive comes from."
	if Run.enemy_chests > Run.chests:
		return "The hive opened more chests than you. Sell ore early and often (G), and kill its Couriers: they carry the money."
	if Run.enemy_items.size() >= 5:
		return "The hive had %d kinds of items. Destroy its Hoard and it loses the newest one. Kill Couriers on the way home and they drop the chest." % Run.enemy_items.size()
	if Run.research.size() < Run.stage:
		return "You had %d research levels. A Workshop makes the whole army stronger for the rest of the run." % Run.research.size()
	if Run.ore > 500:
		return "You still had %d ore. Spend it: more Barracks and Foundries, or sell it for chests." % Run.ore
	if w.mine("turret").size() + w.mine("mortar").size() < 2:
		return "Sentries and Mortars hold the base while your army is away."
	return "Every minute makes the hive stronger. Attack as soon as an attack on you has failed."
