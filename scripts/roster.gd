class_name Roster
extends PanelContainer
## Who is playing, in their colours, and the host's code for anyone who wants to join. Hidden when playing alone.

var _rows: VBoxContainer
var _shown := ""


func _init() -> void:
	add_theme_stylebox_override("panel", UI.box("tab"))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 2)
	add_child(_rows)


func _process(_delta: float) -> void:
	visible = Net.online()
	if not visible:
		return
	var code: String = Net.code() if Run.players.size() < Net.MAX_PLAYERS else ""
	var now := "%s %d %s" % [Run.players, Run.me, code]
	if now == _shown:
		return
	_shown = now
	for c in _rows.get_children():
		c.queue_free()
	var seats: Array = Run.players.keys()
	seats.sort()
	for s in seats:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var dot := ColorRect.new()
		dot.color = UI.PLAYERS[s]
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		row.add_child(UI.label(Run.players[s], 17, UI.PLAYERS[s], true))
		if s == Run.me:
			row.add_child(UI.label("you", 15, UI.DIM))
		_rows.add_child(row)
	if code != "":
		_rows.add_child(UI.label("Code to join: %s" % code, 17, UI.DIM))
