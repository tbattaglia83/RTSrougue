extends Node
## Headless smoke test: starts a stage and lets it run for a while.
## godot --headless --fixed-fps 30 res://tests/smoke.tscn

func _ready() -> void:
	seed(1)
	Run.reset(1)
	var w := World.new()
	add_child(w)
	w.message.connect(func(s, _c): print("[%.0f] %s" % [w.time, s]))
	while w.time < 200.0:
		await get_tree().physics_frame
	print("gold %d, units %d, chests %d, hive money %.0f" % [Run.gold, w.ents.size(), w.chests.size(), w.ai.money])
	get_tree().quit()
