extends Node
## Every sound and the music. tools/make_sfx.py and tools/make_music.py make the files.
## A sound is a "kind": <kind>_1, _2 ... in assets/sfx are its variants, and the same one never comes twice running.
## play() = for the player, at() = somewhere on the map, attack(), landed() and death() pick the kind from who is involved,
## answer() lets selected units speak. WorldSound (world_sound.gd) adds steps, work, wind and birds by watching the world.

## kind -> [level in dB, seconds before it may come again, how many at once, weight].
## Weight: 0 = the first to go when all voices are taken, 2 = heard from anywhere on the map, 3 = the rest makes room for it.
const KINDS := {
	# blows
	sword_shield = [-9, 0.06, 4, 1], sword_armour = [-10, 0.06, 4, 1], sword_flesh = [-10, 0.06, 4, 1], stab = [-11, 0.06, 4, 0], cleave_wood = [-9, 0.09, 3, 1],
	tusk_hit = [-6, 0.1, 3, 1],
	# shots and where they land
	crossbow = [-10, 0.05, 5, 1], bolt_hit = [-12, 0.06, 3, 0], ballista = [-8, 0.07, 4, 1], catapult = [-6, 0.1, 3, 1], wagon_shot = [-7, 0.08, 3, 1],
	rock_hit = [-6, 0.09, 4, 1], jar_throw = [-13, 0.09, 3, 0], jar_break = [-9, 0.08, 4, 1], spear_throw = [-10, 0.08, 3, 1], stones_volley = [-7, 0.3, 2, 1],
	blast = [-8, 0.1, 3, 1], slam = [-4, 0.12, 3, 1],
	# feet, wheels, wings
	steps_men = [-13, 0.12, 2, 0], steps_goblin = [-14, 0.12, 2, 0], steps_orc = [-12, 0.14, 2, 0], step_beast = [-11, 0.2, 2, 0], step_giant = [-3, 0.4, 2, 1],
	wings_owl = [-12, 0.3, 2, 0], wings_vulture = [-13, 0.3, 2, 0], wagon_plant = [-9, 0.3, 2, 1],
	# throats
	die_man = [-10, 0.12, 3, 1], die_orc = [-9, 0.12, 3, 1], die_goblin = [-12, 0.1, 3, 0], die_beast = [-6, 0.2, 2, 1], die_bird = [-10, 0.2, 2, 1],
	growl_orc = [-14, 0.6, 1, 0], chatter_goblin = [-16, 0.6, 1, 0], charge_beast = [-9, 0.8, 1, 1], screech_vulture = [-14, 0.8, 1, 0], hoot = [-14, 0.8, 1, 0],
	roar_boss = [-3, 1.0, 1, 3], war_shout = [-6, 1.0, 1, 2],
	yes_villager = [-7, 0.5, 1, 2], yes_soldier = [-8, 0.5, 1, 2], yes_friar = [-7, 0.5, 1, 2], yes_wagon = [-8, 0.5, 1, 2],
	# a village at work
	chop = [-13, 0.13, 3, 0], mine = [-14, 0.13, 3, 0], hammer = [-13, 0.12, 3, 0], tree_fall = [-8, 0.5, 2, 1], coins = [-12, 0.15, 2, 0],
	place = [-6, 0.1, 2, 1], finished = [-5, 0.3, 1, 2], collapse = [-4, 0.15, 3, 1],
	pick_keep = [-4, 0.25, 1, 2], pick_cottage = [-4, 0.25, 1, 2], pick_barracks = [-4, 0.25, 1, 2], pick_siege_yard = [-4, 0.25, 1, 2], pick_roost = [-4, 0.25, 1, 2],
	pick_smithy = [-4, 0.25, 1, 2], pick_beacon = [-4, 0.25, 1, 2], pick_watchtower = [-4, 0.25, 1, 2], pick_catapult = [-4, 0.25, 1, 2],
	# abilities and items
	heal = [-13, 0.25, 2, 0], bless = [-7, 0.2, 1, 1], rally = [-7, 0.25, 1, 1], spell = [-9, 0.2, 2, 1],
	zap = [-10, 0.07, 4, 1], zap_orc = [-11, 0.07, 4, 1], zap_hit = [-13, 0.07, 3, 0], frost = [-7, 0.2, 2, 1], chant = [-8, 0.5, 2, 1], marshal_shout = [-5, 0.5, 1, 2],
	yes_wizard = [-8, 0.5, 1, 2], yes_marshal = [-7, 0.5, 1, 2], yes_ranger = [-8, 0.5, 1, 2],
	# big moments
	ready = [-7, 0.35, 1, 3], research = [-5, 0.5, 1, 3], chest_small = [-3, 0.3, 1, 3], chest_large = [-3, 0.3, 1, 3], chest_legend = [-2, 0.3, 1, 3],
	item_common = [-4, 0.3, 1, 2], item_uncommon = [-4, 0.3, 1, 2], item_legend = [-3, 0.3, 1, 3], enemy_chest = [-5, 0.5, 1, 3],
	alarm = [-5, 1.0, 1, 3], attack_horn = [-3, 1.0, 1, 3], first_sight = [-4, 1.0, 1, 3], boss_wakes = [-1, 1.0, 1, 3], war_drum = [-8, 0.3, 2, 1],
	uproot = [-2, 1.0, 1, 3], touchdown = [-1, 0.5, 1, 3], title = [-4, 1.0, 1, 2], stage_won = [-3, 1.0, 1, 3], victory = [-2, 1.0, 1, 3], defeat = [-3, 1.0, 1, 3],
	# the interface
	click = [-6, 0.03, 2, 2], order = [-7, 0.05, 2, 2], deny = [-6, 0.1, 1, 2], quill = [-5, 0.2, 1, 2],
}
const LOOPS := {wagon_roll = -11.0, rune_hum = -8.0}
const LANDS := ["land_farmland", "land_ice", "land_marsh", "land_fire", "land_orc", "land_boss"]     # by stage

## Who sounds like what. hit: what a blade meets on them. The names from before the orcs came lead to the same rows, see OLD.
const WHO := {
	villager = {strike = "stab", step = "steps_men", die = "die_man", yes = "yes_villager", hit = "flesh"},
	footman = {strike = "sword", step = "steps_men", die = "die_man", yes = "yes_soldier", hit = "shield"},
	crossbow = {strike = "crossbow", step = "steps_men", die = "die_man", yes = "yes_soldier", hit = "flesh", ability = "rally"},
	friar = {strike = "heal", step = "steps_men", die = "die_man", yes = "yes_friar", hit = "flesh", ability = "bless"},
	wagon = {strike = "wagon_shot", die = "collapse", yes = "yes_wagon", hit = "wood", ability = "wagon_plant"},
	wizard = {strike = "zap", step = "steps_men", die = "die_man", yes = "yes_wizard", hit = "flesh", ability = "frost"},
	marshal = {strike = "sword", step = "steps_men", die = "die_man", yes = "yes_marshal", hit = "armour", ability = "marshal_shout"},
	ranger = {strike = "crossbow", step = "steps_men", die = "die_man", yes = "yes_ranger", hit = "flesh", ability = "stones_volley"},
	archmage = {strike = "zap", step = "steps_men", die = "die_man", yes = "yes_wizard", hit = "flesh", ability = "spell"},
	owl = {strike = "crossbow", step = "wings_owl", die = "die_bird", yes = "hoot", hit = "flesh", ability = "stones_volley"},
	goblin = {strike = "stab", step = "steps_goblin", die = "die_goblin", mutter = "chatter_goblin", hit = "flesh"},
	raider = {strike = "sword", step = "steps_orc", die = "die_orc", mutter = "growl_orc", hit = "shield"},
	potter = {strike = "jar_throw", lands = "jar_break", step = "steps_orc", die = "die_orc", mutter = "growl_orc", hit = "flesh"},
	tusker = {strike = "tusk_hit", step = "step_beast", die = "die_beast", mutter = "charge_beast", hit = "armour"},
	shaman = {strike = "zap_orc", step = "steps_orc", die = "die_orc", mutter = "growl_orc", hit = "flesh", ability = "chant"},
	vulture = {strike = "jar_throw", lands = "jar_break", step = "wings_vulture", die = "die_bird", mutter = "screech_vulture", hit = "flesh"},
	labourer = {strike = "stab", step = "steps_orc", die = "die_orc", hit = "flesh"},
	runner = {step = "steps_goblin", die = "die_goblin", mutter = "chatter_goblin", hit = "flesh"},
	boss = {step = "step_giant", die = "collapse", hit = "wood"},
	drum = {step = "war_drum", die = "collapse", hit = "wood"},
	keep = {pick = "pick_keep"}, cottage = {pick = "pick_cottage"}, barracks = {pick = "pick_barracks"}, siege_yard = {pick = "pick_siege_yard"},
	roost = {pick = "pick_roost"}, smithy = {pick = "pick_smithy"}, beacon = {pick = "pick_beacon"},
	watchtower = {pick = "pick_watchtower", strike = "ballista"}, catapult = {pick = "pick_catapult", strike = "catapult"},
	spike_tower = {strike = "spear_throw", lands = "bolt_hit"},
}
const OLD := {
	worker = "villager", trooper = "crossbow", mender = "friar", crawler = "wagon", gunship = "owl",
	core = "keep", habitat = "cottage", foundry = "siege_yard", airfield = "roost", workshop = "smithy", uplink = "beacon", turret = "watchtower", mortar = "catapult",
	skitter = "goblin", spitter = "potter", brute = "tusker", wasp = "vulture", gatherer = "labourer", courier = "runner", pod = "drum",
	heart = "great_hall", spawner = "war_tent", spine = "spike_tower", hoard = "loot_pile", shroud = "hex_totem",
}
const LANDS_AS := {cluster = "rock_hit", mortar = "rock_hit", rocket = "rock_hit", missile = "blast", dagger = "bolt_hit", magic = "zap_hit"}     # by World's projectile tag
const VOICES := 26
const MUSIC_DB := -7.0         # under the sounds, not over them
const WORLD_DB := 4.0

var listener := Vector2(64, 64)
var zoom := 34.0              # how far away the camera is
var muted := false
var tap := Callable()         # online host: also told about every sound the rules make, see events.gd
var _dice := RandomNumberGenerator.new()     # its own, so that sounds never change what the game's dice do
var _streams := {}            # kind -> its variants
var _voices: Array = []       # {p, ways, kind, weight, end}; a way = {bus, pan, far}
var _last := {}
var _variant := {}
var _later: Array = []        # [when, kind, place or null, dB]
var _now := 0.0
var _world := 0               # number of the bus that makes room
var _room_until := -9.0
var _room := 0.0              # 0..1, how far it has made room
var _loops := {}              # kind -> [player, level it is at, level it goes to, pan effect]
var _land: AudioStreamPlayer
var _music: AudioStreamPlayer
var _two: AudioStreamSynchronized     # the calm music, and over it the same bars for a fight
var _boss: AudioStreamPlayer
var _heat := 0.0
var _want_heat := 0.0
var _giant := 0.0
var _want_giant := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bus("Effects", "Master")
	_bus("Music", "Master")
	_world = _bus("World", "Effects")
	var glue := AudioEffectCompressor.new()      # many blows at once don't pile up
	glue.threshold = -15.0
	glue.ratio = 3.0
	glue.attack_us = 4000.0
	glue.release_ms = 140.0
	AudioServer.add_bus_effect(_world, glue)
	var top := AudioEffectHardLimiter.new()
	top.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, top)
	for i in VOICES:
		_voices.append(_voice("Voice%d" % i, "World"))
	for kind in KINDS:
		_streams[kind] = _find(kind)
	for kind in LOOPS:
		var v := _voice("Loop_" + kind, "World")
		v.p.stream = _find(kind)[0]
		v.p.stream.loop = true
		_loops[kind] = [v.p, 0.0, 0.0, v.pan]
	_land = _player("World")
	_two = AudioStreamSynchronized.new()
	_two.stream_count = 2
	for i in 2:
		var s: AudioStreamOggVorbis = load("res://assets/sfx/%s.ogg" % ["music", "music_fight"][i])
		s.loop = true
		_two.set_sync_stream(i, s)
	_two.set_sync_stream_volume(1, -60.0)
	_music = _player("Music")
	_music.stream = _two
	_boss = _player("Music")
	_boss.stream = load("res://assets/sfx/music_boss.ogg")
	_boss.stream.loop = true
	_boss.volume_db = -60.0


func _bus(title: String, to: String) -> int:
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, title)
	AudioServer.set_bus_send(i, to)
	return i


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


## A player with its own side and its own distance, on two buses: one that makes room and one that doesn't.
## Never call AudioServer.set_bus_send() once sounds play: Godot 4.8 changes the name while the mixer reads it,
## and the game crashes now and then.
func _voice(title: String, to: String) -> Dictionary:
	var v := _way(title, to)
	v.merge({p = _player(title), kind = "", weight = 0, end = 0.0})
	if to == "World":
		v.ways = {World = v.duplicate(), Effects = _way(title + "_news", "Effects")}
	return v


func _way(title: String, to: String) -> Dictionary:
	_bus(title, to)
	var side := AudioEffectPanner.new()
	var far := AudioEffectLowPassFilter.new()
	far.resonance = 0.5
	var i := AudioServer.bus_count - 1
	AudioServer.add_bus_effect(i, far)
	AudioServer.add_bus_effect(i, side)
	return {bus = StringName(title), pan = side, far = far}


func _find(kind: String) -> Array:
	var out := []
	for name_ in [kind] + range(1, 10).map(func(n): return "%s_%d" % [kind, n]):
		for ext in [".wav", ".ogg"]:
			var path: String = "res://assets/sfx/" + name_ + ext
			if ResourceLoader.exists(path):
				out.append(load(path))
		if out.is_empty() == (name_ != kind):       # found the only one, or looked past the last one
			break
	return out


## Sounds still playing when the game quits would be reported as leaks.
func _exit_tree() -> void:
	for p in find_children("*", "AudioStreamPlayer", true, false):
		p.stop()
		p.stream = null
	_streams.clear()
	OS.delay_msec(80)   # the mixer lets go of them on its next turns


# ---------------------------------------------------------------- music and land
## 0 = calm, 1 = a battle. The drums come in quickly and leave slowly.
func heat(k: float) -> void:
	_want_heat = k


## The last fight has music of its own.
func giant(on: bool) -> void:
	_want_giant = float(on)
	if on and _music.playing and not _boss.playing:
		_boss.play()


func music(on: bool) -> void:
	if on and not _music.playing:
		_music.play()
	elif not on:
		_music.stop()
		_boss.stop()


## Wind, birds and far things of a stage; -1 = none.
func land(stage: int) -> void:
	_land.stop()
	if stage >= 0:
		_land.stream = load("res://assets/sfx/%s.ogg" % LANDS[clampi(stage, 0, LANDS.size() - 1)])
		_land.stream.loop = true
		_land.volume_db = -7.0
		_land.play()


## Turns a sound that goes on and on up or down, 0..1.
func loop(kind: String, level: float, at_ := Vector2.INF) -> void:
	var l: Array = _loops[kind]
	l[2] = level * (1.0 if at_ == Vector2.INF else db_to_linear(_near(at_)) if _near(at_) > -40.0 else 0.0)
	if at_ != Vector2.INF:
		l[3].pan = _side(at_)


func toggle_mute() -> void:
	muted = not muted
	AudioServer.set_bus_mute(0, muted)


func _process(delta: float) -> void:
	_now += delta
	if _heat != _want_heat or _giant != _want_giant:
		_heat = move_toward(_heat, _want_heat, delta * (0.8 if _want_heat > _heat else 0.18))
		_giant = move_toward(_giant, _want_giant, delta * 0.5)
		_two.set_sync_stream_volume(1, linear_to_db(maxf(0.001, _heat)))
		_two.set_sync_stream_volume(0, -3.0 * _heat)
		if _giant <= 0.0:
			_boss.stop()
	_room = move_toward(_room, 1.0 if _now < _room_until else 0.0, delta * (9.0 if _now < _room_until else 1.6))
	AudioServer.set_bus_volume_db(_world, WORLD_DB - 7.0 * _room)
	_music.volume_db = MUSIC_DB + linear_to_db(maxf(0.001, 1.0 - _giant)) - 3.0 * _room
	_boss.volume_db = MUSIC_DB + linear_to_db(maxf(0.001, _giant)) - 3.0 * _room
	for kind in _loops:
		var l: Array = _loops[kind]
		l[1] = move_toward(l[1], l[2], delta * 2.5)
		if l[1] > 0.001:
			l[0].volume_db = LOOPS[kind] + linear_to_db(l[1])
			if not l[0].playing:
				l[0].play(_dice.randf() * l[0].stream.get_length())
		elif l[0].playing:
			l[0].stop()
	for i in range(_later.size() - 1, -1, -1):
		if _now >= _later[i][0]:
			var s: Array = _later.pop_at(i)
			_play(s[1], s[3], s[2])


# ---------------------------------------------------------------- playing
## For the player, wherever the camera is.
func play(sound: String, db := 0.0) -> void:
	if tap.is_valid():
		tap.call(sound, null)
	_play(sound, db)


## Quieter and duller with distance from the camera; silent when far away.
func at(sound: String, p: Vector2, db := 0.0) -> void:
	if tap.is_valid():
		tap.call(sound, p)
	_play(sound, db, p)


func later(sound: String, sec: float, p: Variant = null, db := 0.0) -> void:
	_later.append([_now + sec, sound, p, db])


## How loud something at `p` is, in dB. -99 = out of earshot.
func _near(p: Vector2) -> float:
	var d := p.distance_to(listener)
	var reach := 22.0 + zoom * 0.62
	return -99.0 if d > reach else -20.0 * pow(d / reach, 1.6) - (zoom - 34.0) * 0.12


func _side(p: Vector2) -> float:
	return clampf((p.x - listener.x) / (zoom * 0.85), -0.85, 0.85)


func _play(kind: String, db: float, p: Variant = null) -> void:
	if not KINDS.has(kind) or _streams[kind].is_empty():
		return
	var k: Array = KINDS[kind]
	if _now - _last.get(kind, -9.0) < k[1]:
		return
	var near := 0.0
	if p != null:
		near = _near(p)
		if near < -40.0:
			if k[3] < 2:
				return
		if k[3] >= 2:
			near = maxf(near, -10.0)      # news from home is heard everywhere
	var free: Variant = null
	var same := 0
	for v in _voices:
		var busy: bool = _now < v.end and v.p.playing
		if busy and v.kind == kind:
			same += 1
		if not busy:
			free = v
		elif free == null or (free.p.playing and _now < free.end and (v.weight < free.weight or (v.weight == free.weight and v.end < free.end))):
			free = v
	if same >= k[2] or (free.p.playing and _now < free.end and free.weight > k[3]):
		return
	_last[kind] = _now
	var list: Array = _streams[kind]
	var i := _dice.randi() % list.size()
	if i == _variant.get(kind, -1):
		i = (i + 1 + _dice.randi() % maxi(1, list.size() - 1)) % list.size()
	_variant[kind] = i
	var big: bool = list[i].get_length() > 1.4 and k[3] >= 2       # written as music: keep it in tune
	free.kind = kind
	free.weight = k[3]
	var way: Dictionary = free.ways.Effects if k[3] >= 2 else free.ways.World
	way.pan.pan = 0.0 if p == null else _side(p) * (0.5 if k[3] >= 2 else 1.0)
	way.far.cutoff_hz = clampf(20000.0 * db_to_linear(near * 0.9), 2200.0, 20000.0)
	free.p.stop()
	free.p.bus = way.bus
	free.p.stream = list[i]
	free.p.volume_db = k[0] + db + near + (0.0 if big else _dice.randf_range(-1.5, 1.0))
	free.p.pitch_scale = 1.0 if big else _dice.randf_range(0.95, 1.06)
	free.end = _now + list[i].get_length() / free.p.pitch_scale
	free.p.play()
	if k[3] >= 3:
		_room_until = maxf(_room_until, _now + minf(2.2, list[i].get_length() * 0.55))


# ---------------------------------------------------------------- who sounds like what
static func who(type: String) -> Dictionary:
	return WHO.get(OLD.get(type, type), {})


## A unit or tower strikes or shoots; the same in every copy of the game.
func attack(a: Entity, t: Entity) -> void:
	var s: String = who(a.type).get("strike", "stab")
	if s == "sword" or s == "stab":
		var on: String = "wood" if t.is_building else who(t.type).get("hit", "flesh")
		if on == "wood":
			s = "cleave_wood"
		elif s == "sword" or on != "flesh":
			s = "sword_" + on
	at(s, a.pos)
	if a.d.proj == "hit":
		later("bolt_hit", minf(0.25, a.pos.distance_to(t.pos) / 45.0), t.pos)


## A projectile comes down. p is World's: tag, and by = the type that sent it.
func landed(p: Dictionary) -> void:
	var s: String = LANDS_AS.get(p.tag, "") if p.tag != "" else who(p.get("by", "")).get("lands", "jar_break")
	if s != "" and (p.splash > 0 or p.tag != "rocket"):
		at(s, Vector2(p.to.x, p.to.z))


func death(e: Entity) -> void:
	at("collapse" if e.is_building else who(e.type).get("die", "die_man"), e.pos)
	if e.type == "boss":
		play("roar_boss")


func ability(u: Entity) -> void:
	at(who(u.type).get("ability", "spell"), u.pos)


## Selected units say that they heard. The kind there is most of speaks.
func answer(list: Array, gap := 0.7) -> void:
	if _now - _last.get("answer", -9.0) < gap:
		return
	var n := {}
	for u in list:
		var s: String = who(u.type).get("yes", "")
		if s != "":
			n[s] = n.get(s, 0) + 1
	if not n.is_empty():
		_last["answer"] = _now
		_play(n.keys().reduce(func(a, b): return a if n[a] >= n[b] else b), 0.0)


func picked(b: Entity) -> void:
	_play(who(b.type).get("pick", "click"), 0.0)


## What was in a chest. The chest's own music has the first word; the great one says it all by itself.
func reveal(tier: int) -> void:
	if _now - _last.get("chest_legend", -9.0) < 3.0:
		return
	var wait := 1.0 if _now - _last.get("chest_small", -9.0) < 0.9 or _now - _last.get("chest_large", -9.0) < 0.9 else 0.0
	later(["item_common", "item_uncommon", "item_legend"][clampi(tier, 0, 2)], wait)
