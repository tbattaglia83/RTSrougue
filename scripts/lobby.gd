class_name Lobby
extends Control
## "Play with friends": host or join, then who is here, until the host starts. Net does the work.
## When the host presses Start, every copy gets Net.started.

## Shown on opening, such as why the last game ended
var message := ""
var _box: VBoxContainer
var _page := ""
var _name: LineEdit
var _typed: LineEdit
var _last_typed := ""
var _error: Label
var _code: Label
var _code_note: Label
var _copy: Button
var _seats: Array = []
var _difficulty: Array = []
var _start: Button
var _saved: Button
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UI.SHADE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(cc)
	var p := UI.board("panel")
	cc.add_child(p)
	_box = VBoxContainer.new()
	_box.custom_minimum_size.x = 640
	_box.add_theme_constant_override("separation", 12)
	p.add_child(_box)
	Net.roster_changed.connect(_refresh)
	Net.code_changed.connect(_refresh)
	Net.waiting_changed.connect(_refresh)
	Net.ended.connect(func(why):
		message = why
		_refresh())
	Net.notice.connect(func(what):
		message = what
		_refresh())
	Net.started.connect(func(_s): _refresh())
	_refresh()


func _process(_delta: float) -> void:
	if _page == "room" and not Net.waiting_for().is_empty():
		_fill_room()   # the seconds count down


func _unhandled_key_input(ev: InputEvent) -> void:
	if ev.pressed and ev.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_back()


func _back() -> void:
	message = ""
	if Net.online():
		Net.leave()
		_refresh()
	else:
		queue_free()


func _refresh() -> void:
	var page: String = ["door", "joining", "room", "room"][Net.state]
	if page != _page:
		_page = page
		for c in _box.get_children():
			_box.remove_child(c)
			c.queue_free()
		call("_make_" + page)
	match page:
		"door": _error.text = message
		"room": _fill_room()


func _row(gap := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	_box.add_child(h)
	return h


func _space(h: float) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = h
	_box.add_child(c)


func _field(text: String, hint: String, size_: int, most: int) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = hint
	e.max_length = most
	e.add_theme_font_size_override("font_size", size_)
	e.add_theme_font_override("font", UI.bold)
	e.add_theme_color_override("font_color", UI.TEXT)
	e.add_theme_color_override("font_placeholder_color", Color(UI.DIM, 0.6))
	e.add_theme_stylebox_override("normal", UI.box("inset"))
	var lit := UI.box("inset")
	lit.tint = Color(1.7, 1.5, 1.1)
	e.add_theme_stylebox_override("focus", lit)
	return e


# --------------------------------------------------------------------- host or join
func _make_door() -> void:
	_box.add_child(UI.label("Play with friends", 46, UI.GOLD, true))
	_box.add_child(UI.label("Up to three players share one base. One of you hosts and reads out a code.", 18, UI.DIM))
	_space(6)
	var who := _row()
	var l := UI.label("Your name", 21)
	l.custom_minimum_size.x = 150
	who.add_child(l)
	_name = _field(Net.my_name if Net.my_name != "Player" else "", "Player", 21, Net.NAME_LENGTH)
	_name.custom_minimum_size.x = 280
	who.add_child(_name)
	_space(6)
	var h := UI.button("Host a game", 24, "blue")
	h.custom_minimum_size = Vector2(250, 58)
	h.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	h.pressed.connect(func():
		_keep_name()
		Net.host())
	_box.add_child(h)
	_space(6)
	var j := _row()
	_typed = _field(_last_typed, "Code", 30, 60)
	_typed.custom_minimum_size = Vector2(250, 58)
	_typed.text_submitted.connect(func(_t): _join())
	j.add_child(_typed)
	var b := UI.button("Join", 24)
	b.custom_minimum_size = Vector2(130, 58)
	b.pressed.connect(_join)
	j.add_child(b)
	(func():
		if is_instance_valid(_typed) and _typed.is_inside_tree():
			_typed.grab_focus()
			_typed.caret_column = _typed.text.length()).call_deferred()
	_error = UI.label("", 20, UI.BAD)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.custom_minimum_size.y = 58
	_box.add_child(_error)
	var back := UI.button("Back", 19)
	back.custom_minimum_size = Vector2(120, 46)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(_back)
	_box.add_child(back)


func _keep_name() -> void:
	message = ""
	if Net.clean_name(_name.text) != Net.my_name:
		Net.rename(_name.text)


func _join() -> void:
	_keep_name()
	_last_typed = _typed.text
	Net.join(_typed.text)


func _make_joining() -> void:
	_box.add_child(UI.label("Joining your friend's game...", 34, UI.TEXT, true))
	_space(10)
	var b := UI.button("Cancel", 19)
	b.custom_minimum_size = Vector2(120, 46)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(_back)
	_box.add_child(b)


# --------------------------------------------------------------------- the room
func _make_room() -> void:
	var hosting: bool = Net.in_charge()
	message = ""
	_code = null
	_start = null
	_difficulty = []
	if hosting:
		_box.add_child(UI.label("Read this code to your friends", 24, UI.DIM))
		var h := _row(20)
		_code = UI.label("", 92, UI.GOLD, true)
		h.add_child(_code)
		_copy = UI.button("Copy", 19)
		_copy.custom_minimum_size = Vector2(110, 46)
		_copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_copy.pressed.connect(func():
			DisplayServer.clipboard_set(Net.code())
			_copy.text = "Copied")
		h.add_child(_copy)
		_code_note = UI.label("", 19, UI.BAD)
		_box.add_child(_code_note)
	else:
		_box.add_child(UI.label("%s's game" % Net.name_of(1), 40, UI.TEXT, true))
	_seats = []
	for i in Net.MAX_PLAYERS:
		var p := UI.board("inset")
		var row := HBoxContainer.new()
		p.add_child(row)
		var who := UI.label("", 24, UI.TEXT, true)
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(who)
		var note := UI.label("", 18, UI.DIM)
		row.add_child(note)
		_box.add_child(p)
		_seats.append([who, note, p])
	_space(4)
	var d := _row(10)
	if hosting:
		for i in 3:
			var b := UI.button(DB.DIFFICULTY[i].name, 20)
			b.toggle_mode = true
			b.custom_minimum_size = Vector2(140, 46)
			b.add_theme_stylebox_override("pressed", UI.box("btn_blue"))
			b.add_theme_stylebox_override("hover_pressed", UIFrame.make("btn_blue", -1.0, "_hover"))
			b.pressed.connect(func(): Net.choose({diff = i}))
			d.add_child(b)
			_difficulty.append(b)
		var saved := SaveGame.read()
		_saved = null
		if not saved.is_empty():
			_saved = UI.button("Go on: " + SaveGame.title(saved), 20)
			_saved.toggle_mode = true
			_saved.custom_minimum_size = Vector2(250, 46)
			_saved.add_theme_stylebox_override("pressed", UI.box("btn_blue"))
			_saved.add_theme_stylebox_override("hover_pressed", UIFrame.make("btn_blue", -1.0, "_hover"))
			_saved.pressed.connect(func(): Net.choose({diff = saved.difficulty, cont = true}))
			d.add_child(_saved)
		if not Net.settings.has("diff"):
			Net.choose.call_deferred({diff = 1})
	_hint = UI.label("", 20, UI.DIM)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.y = 52
	_box.add_child(_hint)
	var foot := _row()
	if hosting:
		_start = UI.button("Start", 24, "blue")
		_start.custom_minimum_size = Vector2(200, 58)
		_start.pressed.connect(Net.start)
		foot.add_child(_start)
	var out := UI.button("Leave", 19, "red")
	out.custom_minimum_size = Vector2(120, 58 if hosting else 46)
	out.pressed.connect(_back)
	foot.add_child(out)


func _fill_room() -> void:
	var diff: int = clampi(int(Net.settings.get("diff", 1)), 0, 2)
	var cont: bool = Net.settings.get("cont", false) == true
	var away: Array = Net.waiting_for()
	if _code != null:
		var code: String = Net.code()
		_code.text = code if code != "" else "....."
		_copy.disabled = code == ""
		_code_note.visible = code == ""
		_code_note.text = "The join code service isn't answering. Trying again..." if Net.code_failed() else "Getting a code..."
		_code_note.add_theme_color_override("font_color", UI.BAD if Net.code_failed() else UI.DIM)
		for i in 3:
			_difficulty[i].set_pressed_no_signal(i == diff and not cont)
		if is_instance_valid(_saved):
			_saved.set_pressed_no_signal(cont)
		_start.disabled = not Net.can_start()
	var ids: Array = Net.players.keys()
	ids.sort()
	for i in _seats.size():
		var here := i < ids.size()
		_seats[i][0].text = Net.players[ids[i]] if here else "Empty seat"
		_seats[i][0].add_theme_color_override("font_color", UI.TEXT if here else Color(UI.DIM, 0.6))
		var notes: Array = []
		if here:
			if ids[i] == Net.my_id():
				notes.append("you")
			if ids[i] == 1:
				notes.append("host")
			if ids[i] in away:
				notes.append("connection lost, %d s" % Net.wait_left())
		_seats[i][1].text = ", ".join(notes)
		_seats[i][1].add_theme_color_override("font_color", UI.GOLD if here and ids[i] in away else UI.DIM)
	var hint: String = message
	if hint == "":
		hint = Net.wait_text()
	if hint == "" and Net.state == Net.State.PLAYING:
		hint = "Starting..."
	if hint == "" and Net.in_charge():
		hint = "Waiting for friends to join." if ids.size() < 2 else "Friends can still join with the code after you start."
	elif hint == "":
		hint = "%s: %s. Waiting for %s to start." % ["Going on with a saved run" if cont else "Difficulty", DB.DIFFICULTY[diff].name, Net.name_of(1)]
	_hint.text = hint
	_hint.add_theme_color_override("font_color", UI.GOLD if message != "" or not away.is_empty() else UI.DIM)
