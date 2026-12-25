extends Node
## How long the hive takes to find the player, over some maps. Nobody plays; the Villagers just stand there.
## godot --headless --fixed-fps 30 --path . res://tests/find_time.tscn -- <stage>
func _ready() -> void:
	Engine.max_fps = 0
	var stage := int(OS.get_cmdline_user_args()[0])
	var out := []
	for s in 12:
		Run.reset(1)
		Run.stage = stage
		seed(s + 1)
		var w := World.new()
		w.map_seed = s + 1
		add_child(w)
		var t0 := -1.0
		while w.time < 240.0 and t0 < 0.0:
			await get_tree().physics_frame
			if w.phase == World.Phase.PLAY and w.ai.memory.found():
				t0 = w.time
		out.append(int(t0))
		w.queue_free()
		await get_tree().process_frame
	out.sort()
	print("stage %d found after %s" % [stage, out])
	get_tree().quit()
