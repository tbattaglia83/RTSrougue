class_name StageShow
extends Control
## The frame around a stage: the landing with its title, the moment the hive dies, and the flight away.
## It only watches World.phase, so guests see the same.

const FAR := 1.55              # how much further back the camera starts

var hud: Hud
var w: World
var c: Controls
var film := 0.0                # 1 = black bars and no panels
var _phase := -1
var _bars: Array = []
var _title: VBoxContainer
var _kicker: Label
var _flag: PanelContainer      # the cloth behind the name
var _name: Label
var _line: Label
var _tw: Tween
var _near := 34.0              # the camera's normal distance
var _put := -1.0               # the distance this script set last
var _from := Vector2.ZERO
var _from_zoom := 34.0


func setup(hud_: Hud) -> void:
	hud = hud_
	w = hud.w
	c = hud.c
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 2:
		var b := ColorRect.new()
		b.color = Color(0.045, 0.025, 0.012)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(b)
		_bars.append(b)
	_title = VBoxContainer.new()
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_constant_override("separation", -4)
	_title.modulate.a = 0.0
	add_child(_title)
	_kicker = _text(20, UI.GOLD, _title)
	_flag = UI.board("flag_blue")
	_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title.add_child(_flag)
	_name = _text(42, Color("fff3d6"), _flag)
	_line = _text(20, UI.TEXT, _title)
	_near = c.zoom
	_phase = w.phase
	if w.phase == World.Phase.LANDING:
		film = 1.0
		say("Land %d of 6" % Run.stage, w.stage.name, goal(w.stage) if w.twist == "" else "%s: %s. %s" % [Choices.LANDS[w.twist].name, Choices.LANDS[w.twist].plus.to_lower(), Choices.LANDS[w.twist].minus], UI.GOLD, 2.7)
		Sfx.play("title")
	_layout()


func _text(size_: int, col: Color, on: Control) -> Label:
	var l := UI.loose(UI.label("", size_, col, true), 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	on.add_child(l)
	return l


## What has to be done on a stage, in words.
static func goal(stage: Dictionary) -> String:
	if stage.get("boss", false):
		return "Topple the Walking Stronghold"
	return "Destroy %s and %d War tents" % ["the Great hall" if stage.hearts == 1 else "%d Great halls" % stage.hearts, stage.pits]


## Big words over the game. They hang in the upper third and are gone before the first blow falls.
func say(kicker: String, name_: String, line: String, col: Color, sec: float) -> void:
	_kicker.text = kicker
	_kicker.visible = kicker != ""
	_kicker.add_theme_color_override("font_color", col)
	_name.text = name_
	_line.text = line
	if _tw:
		_tw.kill()
	_title.modulate.a = 0.0
	Hud._pop.call_deferred(_flag, 1.15)
	_tw = create_tween()
	_tw.tween_property(_title, "modulate:a", 1.0, 0.35)
	_tw.tween_interval(sec)
	_tw.tween_property(_title, "modulate:a", 0.0, 0.6)


## Are there big words on the screen? Hints wait for them.
func talking() -> bool:
	return _tw != null and _tw.is_running()


## How much room the big words take under the sign.
func words_h() -> float:
	return _title.size.y + 8.0


func _layout() -> void:
	var h := size.y * 0.095 * smoothstep(0.0, 1.0, film)
	_bars[0].position = Vector2.ZERO
	_bars[1].position = Vector2(0, size.y - h)
	for b in _bars:
		b.size = Vector2(size.x, h)
		b.visible = h > 0.5
	_title.size = Vector2(size.x, 0)
	_title.position = Vector2(0, 86.0)
	if (hud._hot > 0 or Entity.ok(w.boss)) and w.phase == World.Phase.PLAY and talking():       # never over a fight
		_tw.kill()
		_tw = null
		create_tween().tween_property(_title, "modulate:a", 0.0, 0.15)


func _process(delta: float) -> void:
	if not is_instance_valid(w):
		return
	if w.phase != _phase:
		var was := _phase
		_phase = w.phase
		_enter(was)
	var flying := w.phase in [World.Phase.LANDING, World.Phase.LIFTOFF]
	film = move_toward(film, 1.0 if flying else 0.0, delta / 0.5)
	hud.root.modulate.a = 1.0 if get_tree().paused else 1.0 - film
	_layout()
	if w.phase == World.Phase.LANDING:
		# down with the base
		var k := clampf(w.phase_t / 3.2, 0.0, 1.0)
		_put = _near * lerpf(1.0, FAR, k * k)
		c.zoom = _put
	elif w.phase == World.Phase.LIFTOFF:
		var k := smoothstep(0.0, 1.0, clampf((5.0 - w.phase_t) / 1.3, 0.0, 1.0))
		c.focus = _from.lerp(World.START + Vector2(2, 1), k)
		c.zoom = lerpf(_from_zoom, 50.0, k)


func _enter(was: int) -> void:
	match w.phase:
		World.Phase.PLAY, World.Phase.CLEARED:
			if was == World.Phase.LANDING:
				if is_equal_approx(c.zoom, _put):      # the player hasn't touched the wheel
					c.zoom = _near
				c.shake = 1.0
			if w.phase == World.Phase.CLEARED:
				c.shake = 1.4
				say("Land %d of 6" % Run.stage, "Victory", "", UI.GOOD, 2.2)
		World.Phase.LIFTOFF:
			_from = c.focus
			_from_zoom = c.zoom
			c.select([])
			c.shake = 1.2
			var next: Dictionary = DB.STAGES[mini(Run.stage, DB.STAGES.size() - 1)]
			say("Next: land %d of 6" % (Run.stage + 1) if not next.get("boss", false) else "Next: the last land", next.name, goal(next) if w.offers.is_empty() else "%s: %s" % [Choices.LANDS[w.offers[w.offer_pick]].name, goal(next).to_lower()], UI.GOLD, 9.0)
