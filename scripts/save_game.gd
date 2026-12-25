class_name SaveGame
extends RefCounted
## The run in progress, written down at every landing after the first, so that it can go on another day from there.
## There is one of these. A new run leaves it alone until it lands on its second land and takes its place.
## A run that ends takes its own save with it.

const VERSION := 1
## What is kept of Run, by name.
const FIELDS := ["id", "stage", "difficulty", "gold", "wood", "items", "enemy_items", "enemy_log", "research", "veterans", "land", "horns", "start", "hero",
	"hero_xp", "last_finds", "saved_buildings", "saved_units", "groups", "time", "kills", "chests", "enemy_chests", "map_seed", "made"]

static var path := "user://run.sav"


static func write() -> void:
	var d := {version = VERSION}
	for k in FIELDS:
		d[k] = Run.get(k)
	# first beside the old one, so that a crash halfway costs nothing
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null:
		return
	f.store_var(d)
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".new"), ProjectSettings.globalize_path(path))


## The saved run, or {} when there is none that this version of the game can use.
static func read() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 8:
		return {}
	var d: Variant = f.get_var()
	return d if d is Dictionary and _fits(d) else {}


static func _fits(d: Dictionary) -> bool:
	if d.get("version") != VERSION:
		return false
	for k in FIELDS:
		if typeof(d.get(k)) != typeof(Run.get(k)):
			return false
	if d.stage < 2 or d.stage > DB.STAGES.size() or d.difficulty < 0 or d.difficulty >= DB.DIFFICULTY.size() or not Choices.STARTS.has(d.start):
		return false
	if (d.hero != "" and not Choices.HEROES.has(d.hero)) or (d.land != "" and not Choices.LANDS.has(d.land)) or d.veterans.size() != 2:
		return false
	if not d.horns.all(func(h): return Choices.HORNS.has(h)) or not d.research.keys().all(func(r): return DB.RESEARCH.has(r)):
		return false
	if not (d.items.keys() + d.enemy_items.keys() + d.enemy_log).all(func(i): return DB.ITEMS.has(i)):
		return false
	return not d.saved_buildings.is_empty() and d.saved_buildings.all(func(b): return b is Dictionary and DB.BUILDINGS.has(b.get("type")) and b.get("off") is Vector2) \
		and d.saved_units.all(func(u): return u is Dictionary and DB.UNITS.has(u.get("type")))


## Puts the saved run into Run. False when there is none.
static func resume() -> bool:
	var d := read()
	if d.is_empty():
		return false
	for k in FIELDS:
		Run.set(k, d[k])
	return true


## The run that is being played has ended: its save goes too, that of another run stays.
static func forget() -> void:
	if read().get("id", -1) == Run.id:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Is this very run saved?
static func has_this() -> bool:
	return read().get("id", -1) == Run.id


## What there is to go on with, for a button: "land 3 of 6, Standard".
static func title(d: Dictionary) -> String:
	return "land %d of %d, %s" % [d.stage, DB.STAGES.size(), DB.DIFFICULTY[d.difficulty].name]
