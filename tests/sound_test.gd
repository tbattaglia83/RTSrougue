extends Node
## Are all sounds there, does everybody have one, and do the limits hold? PASS/FAIL, exit code 1 on failure.
## godot --headless --path . res://tests/sound_test.tscn
## godot --position 9000,9000 --resolution 320x180 --fixed-fps 30 --write-movie C:/folder/x.avi --path . res://tests/sound_test.tscn -- record [stage]
##   writes what the game's mixer puts out during a battle, to be measured

var failed := 0


func check(what: String, good: bool, detail := "") -> void:
	failed += int(not good)
	print("PASS  " if good else "FAIL  ", what, "  (" + detail + ")" if detail != "" else "")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "record" in args:
		await _record(int(args[1]) if args.size() > 1 else 1)
		get_tree().quit()
		return
	var none: Array = Sfx.KINDS.keys().filter(func(k): return Sfx._streams[k].is_empty())
	check("every kind has a file", none.is_empty(), str(none))
	var lone := ["sword_shield", "sword_armour", "sword_flesh", "stab", "crossbow", "steps_men", "steps_orc", "die_man", "die_orc", "die_goblin", "chop", "mine", "hammer", "yes_villager", "yes_soldier", "click"].filter(func(k): return Sfx._streams[k].size() < 4)
	check("what is heard often has at least 4 variants", lone.is_empty(), str(lone))
	for l in Sfx.LANDS + ["music", "music_fight", "music_boss"]:
		check("%s is there" % l, ResourceLoader.exists("res://assets/sfx/%s.ogg" % l))
	var used := {}
	for id in Sfx.WHO:
		for k in Sfx.WHO[id]:
			if k != "hit":
				used[Sfx.WHO[id][k]] = true
	var unknown := used.keys().filter(func(s): return not Sfx.KINDS.has(s) and s not in Sfx.LOOPS and s != "sword")
	check("the table names only sounds that exist", unknown.is_empty(), str(unknown))
	var mute: Array = DB.UNITS.keys().filter(func(id): return Sfx.who(id).is_empty())
	check("every unit has a row", mute.is_empty(), str(mute))
	check("sounds fit in one byte", Sfx.KINDS.size() < 256, str(Sfx.KINDS.size()))
	# every name written in the code
	var bad := []
	var re := RegEx.create_from_string("Sfx\\.(?:play|at|later)\\(\"(\\w+)\"[,)]")
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			for m in re.search_all(FileAccess.get_file_as_string("res://scripts/" + f)):
				if not Sfx.KINDS.has(m.get_string(1)):
					bad.append(f + ": " + m.get_string(1))
	check("the code asks only for sounds that exist", bad.is_empty(), str(bad))
	# variants, limits, distance
	Sfx.listener = Vector2(60, 60)
	var last := -1
	var same := 0
	for i in 60:
		Sfx._now += 1.0
		Sfx._play("crossbow", 0.0)
		same += int(Sfx._variant.crossbow == last)
		last = Sfx._variant.crossbow
	check("the same variant never comes twice running", same == 0)
	var n := func(kind): return Sfx._voices.filter(func(v): return v.kind == kind and v.p.playing and Sfx._now < v.end).size()
	Sfx._now += 9.0
	for i in 40:
		Sfx._now += 0.015
		Sfx._play("sword_shield", 0.0)
	check("a hundred swords are only a few sounds", n.call("sword_shield") <= Sfx.KINDS.sword_shield[2], str(n.call("sword_shield")))
	Sfx._now += 9.0
	Sfx._play("stab", 0.0, Vector2(5, 5))
	check("a knife at the other end of the map is silent", n.call("stab") == 0)
	Sfx._play("alarm", 0.0)
	Sfx._play("finished", 0.0, Vector2(5, 5))
	check("a finished building is heard from anywhere", n.call("finished") == 1)
	check("the bell makes the rest step back", Sfx._room_until > Sfx._now)
	check("left is left", Sfx._side(Vector2(40, 60)) < -0.3 and Sfx._side(Vector2(80, 60)) > 0.3)
	print("%d failed" % failed)
	get_tree().quit(1 if failed else 0)


## A battle in front of the base, the camera on it, and the usual clicks. Writes when what happened to the console.
func _record(stage: int) -> void:
	seed(5)
	Settings.values.merge({master = 1.0, effects = 1.0, music = 1.0}, true)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	Run.reset(1)
	Run.stage = stage
	await main.load_stage()
	for b in ["Master", "Effects", "Music"]:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(b), 0.0)
	var w: World = main.world
	var c: Controls = main.controls
	while w.phase == World.Phase.LANDING:
		await get_tree().physics_frame
	await get_tree().create_timer(6.0).timeout
	c.select(w.mine(DB.LIGHT[0]) if not w.mine(DB.LIGHT[0]).is_empty() else w.ents.filter(func(e): return e.team == 0 and not e.is_building).slice(0, 2))
	await get_tree().create_timer(4.0).timeout
	var mid := World.START + Vector2(16, -8)
	w.place_building(0, "turret" if DB.BUILDINGS.has("turret") else "watchtower", w.find_spot("turret" if DB.BUILDINGS.has("turret") else "watchtower", mid + Vector2(-6, 3)))
	for side in 2:
		for id in DB.UNITS:
			var d: Dictionary = DB.UNITS[id]
			if d.get("role", "") in ["light", "support", "heavy", "flyer", "front"] and (side == 1) == d.has("cost"):
				for i in 6 if d.role in ["light", "front"] else 2:
					var u := w.spawn_unit(side, id, w.nearest_free(mid + Vector2(-9 if side == 0 else 11, -4 + i * 1.5)))
					u.give({k = "amove", p = mid})
	c.focus = mid
	print("battle at %.1f" % (Engine.get_process_frames() / 30.0))
	await get_tree().create_timer(22.0).timeout
	print("end at %.1f" % (Engine.get_process_frames() / 30.0))
