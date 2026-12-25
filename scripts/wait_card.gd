class_name WaitCard
extends CanvasLayer
## "Waiting for NAME, 42 seconds", over the game while someone is cut off. Net keeps one of these.

var _text: Label
var _why: Label
var _since := 0


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	var bg := ColorRect.new()
	bg.color = UI.SHADE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(cc)
	var p := UI.board("panel")
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	_text = UI.label("", 32, UI.GOLD, true)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.custom_minimum_size.x = 620
	v.add_child(_text)
	_why = UI.label("", 19, UI.DIM)
	_why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_why)
	var b := UI.button("Leave the game", 19, "red")
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func():
		Net.leave()
		Net.ended.emit("You left the game."))
	v.add_child(b)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var text: String = Net.wait_text() if Net.state == Net.State.PLAYING else ""
	if text == "":
		_since = now
	# Most cuts are over in a moment, so don't flash up for those
	visible = now - _since > 600
	if visible:
		_text.text = text
		_why.text = "The game stands still for everyone. If you leave now, you can't come back." if Net.my_id() in Net.waiting_for() \
			else "The game stands still until then, and goes on without them if they don't come back." if not 1 in Net.waiting_for() \
			else "The host runs the game, so it ends if they don't come back."
