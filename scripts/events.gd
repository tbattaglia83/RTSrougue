class_name Events
extends RefCounted
## One-off effects for guests: shots, deaths, explosions, sounds, messages, items found.
## The host's world writes them down as they happen, Snapshot.update() takes them along, and
## the guest's world plays them. The state never depends on them: losing one costs a flash or a line of text.
##
## Each event is one byte for its kind, then (id = u16 entity number, at = 2 x i16 position / 200):
##   SHOT id id          a attacks b: tracer or projectile, sound and recoil all follow from that
##   ROCKET id id u8     one barrage rocket and its delay in 1/50 s
##   HEAL id id          DIED id
##   TRACER at u8 at u8 rgba u8 u8     heights in tenths, thickness in hundredths, kind of streak
##   BURST at u8 rgba u8 u8            height, size in tenths, sparks
##   RING at u8 rgba u8                radius in tenths, life in 1/50 s
##   CIRCLE at u8 u8 rgba              a warning on the ground: radius in tenths, life in 1/50 s
##   BEAM at rgba        TEXT at u8 rgba string
##   SOUND u8 at         SOUND_ALL u8  number in SOUNDS
##   MESSAGE rgba string ITEM string u8        u8 = 1 when the hive found it
##   REFUSED u8 string   the host turned down an order of this player
##   OVER u8             the run has ended, 1 = won
##   LEFT                the base has left the planet
##   HOMING at u8 id u8 u8             a missile or dagger from an item: target, 1 = missile + 2 x team, delay in 1/50 s
##   BUBBLE id u8        Bolted Doors, closed for so many tenths of a second
##   FLAG at u8          a Victory Banner of this team
##   ROCKFALL at u8      a rock from the horn of command, delay in 1/50 s
##   CUE at u8 string u8   a legendary item or an ability does its work here: which one, and for which side
##   CAST id             it raises its arms for a spell
##   PING u8 at u8       a player points at a place: attack here, or help
##   ORDER u8 at         where a player sent something; everyone else sees their name there

enum { NONE, SHOT, ROCKET, HEAL, DIED, TRACER, BURST, RING, CIRCLE, BEAM, TEXT, SOUND, SOUND_ALL, MESSAGE, ITEM, REFUSED, OVER, LEFT, HOMING, BUBBLE, FLAG, ORDER, CUE, ROCKFALL, CAST, PING }

static var SOUNDS: Array = Sfx.KINDS.keys()     # a sound travels as its number in here: every copy has the same table
const PLENTY := 9000           # bytes waiting: from here on, no more things that are only pretty
const FULL := 24000            # nobody is collecting

var w: World
var buf := StreamPeerBuffer.new()
var count := 0
var quiet := 0                 # above 0: the guest already draws this by itself
var _open := 0
var _marked := {}              # player -> when their last order was shown


## An Fx that also writes down what the rules ask of it.
class Tap extends Fx:
	var ev: Events

	func tracer(a: Vector3, b: Vector3, col: Color, thick := 0.07, kind := RAY) -> void:
		if ev.start(TRACER):
			ev.spot(a)
			ev.spot(b)
			ev.buf.put_u32(col.to_rgba32())
			ev.byte(thick * 100.0)
			ev.byte(kind)
		super(a, b, col, thick, kind)

	func cue(item: String, at: Vector3, team: int) -> void:
		if ev.start(CUE):
			ev.spot(at)
			ev.buf.put_utf8_string(item)
			ev.byte(team)
		super(item, at, team)

	func burst(at: Vector3, col: Color, size := 1.0, sparks := 8) -> void:
		if ev.start(BURST):
			ev.spot(at)
			ev.buf.put_u32(col.to_rgba32())
			ev.byte(size * 10.0)
			ev.byte(sparks)
		super(at, col, size, sparks)

	func ring_burst(p: Vector2, r: float, col: Color, life := 0.45) -> void:
		if ev.start(RING):
			ev.at(p)
			ev.byte(r * 10.0)
			ev.buf.put_u32(col.to_rgba32())
			ev.byte(life * 50.0)
		super(p, r, col, life)

	func telegraph(p: Vector2, r: float, life: float, col := Color("ff3b4e")) -> void:
		if ev.start(CIRCLE, true):
			ev.at(p)
			ev.byte(r * 10.0)
			ev.byte(life * 50.0)
			ev.buf.put_u32(col.to_rgba32())
		super(p, r, life, col)

	func beam(p: Vector2, col: Color) -> void:
		if ev.start(BEAM):
			ev.at(p)
			ev.buf.put_u32(col.to_rgba32())
		ev.quiet += 1
		super(p, col)
		ev.quiet -= 1

	func text(at: Vector3, s: String, col: Color) -> void:
		if ev.start(TEXT):
			ev.spot(at)
			ev.buf.put_u32(col.to_rgba32())
			ev.buf.put_utf8_string(s)
		super(at, s, col)


func setup(world: World) -> void:
	w = world
	w.message.connect(func(t, col): if start(MESSAGE, true): buf.put_u32(col.to_rgba32()); buf.put_utf8_string(t))
	w.item_found.connect(func(item, enemy): if start(ITEM, true): buf.put_utf8_string(item); buf.put_u8(int(enemy)))
	w.run_over.connect(func(won): if start(OVER, true): buf.put_u8(int(won)))
	w.stage_done.connect(func(): start(LEFT, true))


# ---------------------------------------------------------------- writing (host)
## Only what happens between open() and close() counts: the host's own clicks are not for the others.
func open() -> void:
	_open += 1
	Sfx.tap = _sound


func close() -> void:
	_open -= 1
	if _open == 0:
		Sfx.tap = Callable()


## Begins an event. False: don't write it.
func start(kind: int, important := false) -> bool:
	if _open == 0 or buf.get_size() > (FULL if important else PLENTY) or (quiet > 0 and not important):
		return false
	buf.put_u8(kind)
	count += 1
	return true


func _sound(sound: String, p: Variant) -> void:
	var i := SOUNDS.find(sound)
	if i >= 0 and start(SOUND_ALL if p == null else SOUND):
		buf.put_u8(i)
		if p != null:
			at(p)


func pair(kind: int, a: int, b: int) -> void:
	if start(kind):
		buf.put_u16(a)
		buf.put_u16(b)


func rocket(a: int, b: int, delay: float) -> void:
	if start(ROCKET):
		buf.put_u16(a)
		buf.put_u16(b)
		byte(delay * 50.0)


func homing(kind: String, from: Vector3, team: int, target: int, delay: float) -> void:
	if start(HOMING):
		spot(from)
		buf.put_u16(target)
		buf.put_u8(int(kind == "missile") + 2 * team)
		byte(delay * 50.0)


func bubble(id: int, sec: float) -> void:
	if start(BUBBLE, true):
		buf.put_u16(id)
		byte(sec * 10.0)


func flag(p: Vector2, team: int) -> void:
	if start(FLAG, true):
		at(p)
		buf.put_u8(team)


func rockfall(p: Vector2, delay: float) -> void:
	if start(ROCKFALL):
		at(p)
		byte(delay * 50.0)


func cast(id: int) -> void:
	if start(CAST):
		buf.put_u16(id)


func ping(player: int, p: Vector2, i: int) -> void:
	if start(PING, true):
		buf.put_u8(player)
		at(p)
		buf.put_u8(i)


func died(id: int) -> void:
	if start(DIED, true):
		buf.put_u16(id)


func refuse(player: int, text: String) -> void:
	if start(REFUSED, true):
		buf.put_u8(player)
		buf.put_utf8_string(text)


## Shows the others where a player is sending things, but not every click.
func ordered(player: int, cmd: Dictionary) -> void:
	var p: Variant = Commands.point(cmd) if cmd.k in ["smart", "attack", "build"] else null
	if p == null or Run.players.size() < 2 or absf(w.time - _marked.get(player, -9.0)) < 0.7:
		return
	_marked[player] = w.time
	if start(ORDER):
		buf.put_u8(player)
		at(p)
	if player != Run.me:
		quiet += 1
		w.show_order(player, p)
		quiet -= 1


func byte(v: float) -> void:
	buf.put_u8(clampi(roundi(v), 0, 255))


func at(p: Vector2) -> void:
	buf.put_16(clampi(roundi(p.x * 200.0), -32768, 32767))
	buf.put_16(clampi(roundi(p.y * 200.0), -32768, 32767))


func spot(p: Vector3) -> void:
	at(Vector2(p.x, p.z))
	byte(p.y * 10.0)


## Everything since the last call.
func take() -> PackedByteArray:
	var out := buf.data_array
	buf = StreamPeerBuffer.new()
	count = 0
	return out


# --------------------------------------------------------------- playing (guest)
static func _at(b: StreamPeerBuffer) -> Vector2:
	var x := b.get_16() / 200.0
	return Vector2(x, b.get_16() / 200.0)


static func _spot(b: StreamPeerBuffer) -> Vector3:
	var p := _at(b)
	return Vector3(p.x, b.get_u8() / 10.0, p.y)


static func _col(b: StreamPeerBuffer) -> Color:
	return Color.hex(b.get_u32())


## Plays `n` events. False when the bytes make no sense.
static func play(w: World, b: StreamPeerBuffer, n: int) -> bool:
	for i in n:
		if b.get_available_bytes() < 1:
			return false
		match b.get_u8():
			SHOT:
				var a: Variant = w.find(b.get_u16())
				var t: Variant = w.find(b.get_u16())
				if a is Entity and t is Entity:
					w.show_attack(a, t)
			ROCKET:
				var a: Variant = w.find(b.get_u16())
				var t: Variant = w.find(b.get_u16())
				var delay := b.get_u8() / 50.0
				if a is Unit and t is Entity:
					w.rocket(a, t, delay)
			HEAL:
				var a: Variant = w.find(b.get_u16())
				var t: Variant = w.find(b.get_u16())
				if a is Unit and t is Entity:
					w.show_heal(a, t)
			CAST:
				var e: Variant = w.find(b.get_u16())
				if e is Unit:
					e.cast()
			PING:
				var who := b.get_u8()
				var p := _at(b)
				w.show_ping(who, p, b.get_u8() & 1)
			DIED:
				var e: Variant = w.find(b.get_u16())
				if e is Entity:
					w.drop(e, true)
			TRACER:
				var p := _spot(b)
				var q := _spot(b)
				var col := _col(b)
				var thick := b.get_u8() / 100.0
				w.fx.tracer(p, q, col, thick, mini(b.get_u8(), Fx.TAIL))
			CUE:
				var p := _spot(b)
				var item := b.get_utf8_string()
				w.fx.cue(item if DB.ITEMS.has(item) or DB.ABILITIES.has(item) else "", p, b.get_u8() & 1)
			BURST:
				var p := _spot(b)
				var col := _col(b)
				var size := b.get_u8() / 10.0
				w.fx.burst(p, col, size, b.get_u8())
			RING:
				var p := _at(b)
				var r := b.get_u8() / 10.0
				var col := _col(b)
				w.fx.ring_burst(p, r, col, b.get_u8() / 50.0)
			CIRCLE:
				var p := _at(b)
				var r := b.get_u8() / 10.0
				var life := b.get_u8() / 50.0
				w.fx.telegraph(p, r, life, _col(b))
				if Entity.ok(w.boss) and w.boss.look:
					w.boss.look.warned(p, r, life)
			BEAM:
				var p := _at(b)
				w.fx.beam(p, _col(b))
			TEXT:
				var p := _spot(b)
				var col := _col(b)
				w.fx.text(p, b.get_utf8_string(), col)
			SOUND:
				var s := b.get_u8()
				var p := _at(b)
				if s < SOUNDS.size():
					Sfx.at(SOUNDS[s], p)
			SOUND_ALL:
				var s := b.get_u8()
				if s < SOUNDS.size():
					Sfx.play(SOUNDS[s])
			MESSAGE:
				var col := _col(b)
				w.message.emit(b.get_utf8_string(), col)
			ITEM:
				var item := b.get_utf8_string()
				var enemy := b.get_u8() == 1
				if Snapshot.item_ids().has(item):
					w.item_found.emit(item, enemy)
			REFUSED:
				var who := b.get_u8()
				var text := b.get_utf8_string()
				if who == Run.me:
					w.refused.emit(text)
			OVER:
				w.run_over.emit(b.get_u8() == 1)
			LEFT:
				w.stage_done.emit()
			HOMING:
				var from := _spot(b)
				var t: Variant = w.find(b.get_u16())
				var f := b.get_u8()
				var delay := b.get_u8() / 50.0
				if t is Entity:
					w.homing("missile" if f & 1 else "dagger", from, (f >> 1) & 1, t, 0.0, null, delay)
			BUBBLE:
				var e: Variant = w.find(b.get_u16())
				var sec := b.get_u8() / 10.0
				if e is Entity:
					w.show_bubble(e, sec)
			FLAG:
				var p := _at(b)
				w._plant_flag(b.get_u8() & 1, p)
			ORDER:
				var who := b.get_u8()
				var p := _at(b)
				if who != Run.me:
					w.show_order(who, p)
			ROCKFALL:
				var p := _at(b)
				w.drop_rock(p, b.get_u8() / 50.0, 0.0)
			_:
				return false
	return true
