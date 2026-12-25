class_name Choices
extends RefCounted
## What makes one run differ from the next: where to fly, champions, things to find, the horn and ways to start.
## All numbers are here; the rules that use them are in world.gd, enemy_ai.gd and map_gen.gd.

# ------------------------------------------------------------------ where to fly next
## Each is a twist on the next land. `boss` = also offered for the last land. `like`: how the bot values it.
const LANDS := {
	"rich": {name = "Fat gold", icon = "gold", plus = "Every load of gold is 40% bigger", minus = "Raids begin 40% sooner. The orcs dig too", boss = true, like = 1.2},
	"attic": {name = "Grandma's attic", icon = "purse", plus = "6 more chests lie about", minus = "One more War tent, and room for 10% more orcs", like = 1.1},
	"soup": {name = "Pea soup", icon = "hourglass", plus = "Sleepy orcs: first raid 60 s later, raids 30% rarer", minus = "Thick fog: everyone sees 35% less far", like = 1.2},
	"village": {name = "Nobody home", icon = "supply", plus = "An empty village with 3 free chests", minus = "They took the firewood: half the trees", boss = true, like = 1.2},
	"fair": {name = "Brawlers' fair", icon = "skull", plus = "Every champion drops a chest", minus = "3 champions wait, and more join them", like = 0.8},
	"market": {name = "Market day", icon = "lucky_coin", plus = "Chests cost 30% less", minus = "Loot runners shop twice as often", like = 1.1},
	"fort": {name = "Old border fort", icon = "defence_arms", plus = "2 Watchtowers and a Catapult post are yours", minus = "The orcs have 50% more Spike towers", like = 0.9},
	"feast": {name = "Big breakfast", icon = "glands", plus = "Half of the orc army is still at the table", minus = "Well fed, it grows 35% faster", like = 1.0},
	"swords": {name = "Swords for hire", icon = "crossbow_arms", plus = "4 Footmen and 3 Crossbowmen join you", minus = "The gold mines are half empty", boss = true, like = 1.0},
}
const GOLD_LOAD := 1.4
const SOUP := 0.65
const MARKET := 0.7
const ORCS := 1.22              # more orcs in every land after the first: horn, finds and pluses make the player stronger. The cards say so
const HIRED := {footman = 4, crossbow = 3}


## What every card has to admit.
static func more_orcs() -> String:
	return "%d%% more orcs, as in every land but the first" % roundi((ORCS - 1.0) * 100.0)


## Two different lands to choose from. The same for the same map.
static func offers(stage: int, seed_: int) -> Array:
	if stage < 2 or stage > DB.STAGES.size():
		return []
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([seed_, stage, "fly"])
	var pool := LANDS.keys().filter(func(k): return k != Run.land and (not DB.STAGES[stage - 1].get("boss", false) or LANDS[k].has("boss")))
	var a: String = pool[dice.randi() % pool.size()]
	pool.erase(a)
	return [a, pool[dice.randi() % pool.size()]]


## The stage's table with its twist worked in.
static func twist(stage: Dictionary, land: String) -> Dictionary:
	var s := stage.duplicate(true)
	if land != "":
		for k in ["start", "cap", "rate"]:
			if s.has(k):
				s[k] = s[k] * ORCS if k == "rate" else roundi(s[k] * ORCS)
	match land:
		"rich":
			s.first *= 0.6
			if s.has("probe"):
				s.probe *= 0.6
		"attic":
			s.chests[0] += 4
			s.chests[1] += 2
			s.pits += 1
			s.cap *= 1.1
			s.start = roundi(s.start * 1.1)
		"soup":
			s.first += 60.0
			s.wave *= 1.3
		"fort":
			s.spines = ceili(s.spines * 1.5)
		"feast":
			s.start = roundi(s.start * 0.5)
			s.rate *= 1.35
	return s


# ------------------------------------------------------------------------- champions
const TRAITS := {
	"burning": {name = "burning", color = Color("ff7a2c"), desc = "Sets fire to whatever it hits"},
	"frosty": {name = "frosty", color = Color("7fdcff"), desc = "Its blows slow you by 40% for 2 s"},
	"shielded": {name = "shielded", color = Color("b8c8ff"), desc = "A shield that comes back after 6 s of peace"},
	"summoning": {name = "loud", color = Color("7dff6a"), desc = "Calls Goblins into every fight, if the orcs can feed them"},
	"thieving": {name = "thieving", color = Color("ffd23c"), desc = "Every blow steals gold. Kill it to get it back"},
}
const CHAMP_HP := 3.4
const CHAMP_DMG := 1.5
const CHAMP_COST := 3           # counts as this many of its kind in the orcs' budget
const CHAMP_SIZE := 1.45
const CHAMP_TYPES := ["raider", "potter"]
const CHAMP_FIRST := 170.0      # seconds until the first joins the army
const CHAMP_GAP := 150.0
const CHAMP_SHIELD := 0.6
const CHAMP_BURN := 5.0
const CHAMP_THEFT := 4
const CHAMP_CALL := 9.0
const CHAMP_GOLD := 35.0        # in chest money, times the price level of the land
const NAMES := ["Gorbo Soupspiller", "Murg the Punctual", "Ugga Two-Dinners", "Big Nettle", "Snork the Tall-ish", "Brakka Doorstealer", "Old Mumbles",
	"Grizzelda Kneebiter", "Thud, Son of Thump", "Lumpo the Unwashed", "Hroka Nose-First", "Wart the Elegant", "Yagga Spoonbender", "Dreadful Kevin", "Oof",
	"Nobb the Almost King", "Skrag Leftboot", "Mother Gristle", "Bulgo the Quiet One", "Zug Who Asked"]
const FRIENDS := ["Sir Percival Pudding", "Dame Clonk", "Buttercup", "Sir Osric the Overdressed", "Tiny"]     # those set free


# --------------------------------------------------------------------- things to find
const FINDS := {
	"merchant": {name = "Travelling merchant", desc = "Three items, one customer, no refunds. Send anyone over to look.", color = Color("ffc04d"), icon = "purse"},
	"shrine": {name = "Hungry shrine", desc = "It wants gold or lives, and gives something decent for either. No curses, it has a reputation.", color = Color("c9a0ff"), icon = "ghosts"},
	"cage": {name = "Cage with somebody in it", desc = "Chase off the guards and send anyone to open it. Whoever is in there joins you.", color = Color("8fd8ff"), icon = "shutters"},
	"catapult": {name = "Broken catapult", desc = "Send anyone with 60 wood to mend it. Then it is a Catapult post of yours. The orcs would make a Spike tower of it.", color = Color("ffb05a"), icon = "defence_arms"},
	"camp": {name = "Bandit camp", desc = "A champion and its friends, who left the horde over a sausage. They sit on a free Knight's Chest.", color = Color("ff7a5a"), icon = "skull"},
	"cart": {name = "Lost treasure cart", desc = "The first to get here keeps the gold. The orcs want it too, once they have seen it.", color = Color("ffe04d"), icon = "gold"},
}
const MEND := {gold = 0, wood = 60}
const LIVES := 3                # soldiers the shrine asks for
const SHRINE_ODDS := [0.0, 0.8, 0.2]
const CART_GOLD := 60.0         # in chest money, times the price level of the land
const SHOP_PRICE := [1.0, 1.0, 0.95]     # by rarity, of the chest that usually holds such an item
const ERRAND_GAP := 45.0        # the orcs send someone to a find they have seen this often


# ------------------------------------------------------------------------------- horn
const HORNS := {
	"rocks": {name = "Rain of rocks", icon = "cluster", cd = 110.0, r = 5.0, desc = "12 rocks fall on a place, 34 damage each around them. Somebody up there owes you."},
	"arms": {name = "Everybody out!", icon = "blood_rush", cd = 130.0, r = 3.0, desc = "For 20 s every Villager drops the bucket, takes a pitchfork and fights at that place: 4 times the damage, half the harm."},
	"barricade": {name = "Nobody gets past", icon = "shutters", cd = 90.0, r = 4.5, desc = "A wall of 6 barricades across the way for 40 s. The orcs have to chew through it."},
	"feast": {name = "Second breakfast", icon = "dressing", cd = 100.0, r = 8.0, desc = "Everyone of yours in the circle heals 60% of their health."},
	"fright": {name = "One wrong note", icon = "turbine", cd = 100.0, r = 7.0, desc = "It is so wrong that orcs in the circle run for 5 s, hands over their ears. Champions only wince."},
}
const FIRST_HORNS := ["rocks", "arms", "barricade"]
const HORN_AGAIN := 4           # the land where a second one may be chosen
const ROCKS := 12
const ROCK_DMG := 34.0
const ARMS_TIME := 20.0
const WALLS := 6
const WALL_TIME := 40.0
const FRIGHT_TIME := 5.0


## What can be learnt now, or [] when there is nothing to choose.
static func horns_offered(seed_: int) -> Array:
	if Run.horns.is_empty():
		return FIRST_HORNS.duplicate()
	if Run.horns.size() > 1 or Run.stage < HORN_AGAIN:
		return []
	var pool := HORNS.keys().filter(func(h): return not h in Run.horns)
	pool.remove_at(posmod(seed_, pool.size()))
	return pool


# ---------------------------------------------------------------------- ways to start
const STARTS := {
	"farm": {name = "Farmers", icon = "titan_picks", desc = "6 Villagers and a full purse.", units = {villager = 6}, gold = 150, wood = 100, how = ""},
	"guard": {name = "Garrison", icon = "infantry_armour", desc = "4 Villagers, 3 Footmen, 2 Crossbowmen and a Watchtower. Little gold.", units = {villager = 4, footman = 3, crossbow = 2}, buildings = ["watchtower"], gold = 60, wood = 40,
		how = "Reach land 3 to unlock"},
	"traders": {name = "Traders", icon = "purse", desc = "4 Villagers, 1 random common item and 220 gold, but no wood.", units = {villager = 4}, item = true, gold = 220, wood = 0,
		how = "Open 12 chests in one run to unlock"},
	"masons": {name = "Masons", icon = "tear_down", desc = "4 Villagers and 2 Crossbowmen behind a wall with two gates. Little gold.", units = {villager = 4, crossbow = 2}, walls = true, gold = 80, wood = 70,
		how = "Build 25 pieces of wall in one run to unlock"},
	"circle": {name = "Book club", icon = "cold", desc = "4 Villagers and 2 Wizards who came for the snacks. Hardly any wood.", units = {villager = 4, wizard = 2}, gold = 110, wood = 20,
		how = "Reach land 5 to unlock"},
}

# ------------------------------------------------------------------------------ heroes
## Who leads the run. The numbers of each are in db.gd.
const HEROES := {
	"marshal": {how = ""},
	"ranger": {how = "Reach land 4 to unlock"},
	"archmage": {how = "Train 10 Wizards in one run to unlock"},
}
const HERO_XP := [40, 130, 300, 560, 920, 1400, 2000, 2700, 3500]     # for level 2, 3 ... 10. An orc is worth its cost
const HERO_GROWS := 0.15        # health and damage, a level
const HERO_FAR := 15.0          # nearer than this it learns all there is, further away half
const HERO_BUILDING := 10       # what a building of the orcs teaches
const HERO_BACK := 35.0         # seconds until it is back after a death
const HERO_BACK_LEVEL := 5.0    # and more for every level


static func hero_level(xp: float) -> int:
	return 1 + HERO_XP.filter(func(x): return xp >= x).size()



# ------------------------------------------------------------------------- after a land
const GIFTS := 3                      # items to choose one of when the horde is broken
const GIFT_ODDS := [0.4, 0.52, 0.08]


# ---------------------------------------------------------------------------- unlocks
## Items that are in no chest until they have been earned.
const LOCKED_ITEMS := {
	"good_mortar": "Land with 12 buildings, walls not counted",
	"old_medal": "Bring a hero to level 6",
	"cold_coffee": "Beat 4 champions in one run",
}
const WALLS_FOR_MASONS := 25


## Everything a run can unlock: [part of the file, id, name, how, reached?]
static func goals() -> Array:
	var out := []
	for s in STARTS:
		if STARTS[s].how != "":
			out.append(["starts", s, STARTS[s].name, STARTS[s].how.trim_suffix(" to unlock")])
	for h in HEROES:
		if HEROES[h].how != "":
			out.append(["heroes", h, DB.UNITS[h].name, HEROES[h].how.trim_suffix(" to unlock")])
	for i in LOCKED_ITEMS:
		out.append(["items", i, DB.ITEMS[i].name, LOCKED_ITEMS[i]])
	return out


static func reached(id: String) -> bool:
	match id:
		"guard": return Run.stage >= 3
		"traders": return Run.chests >= 12
		"masons": return Run.made.get("wall", 0) >= WALLS_FOR_MASONS
		"circle": return Run.stage >= 5
		"ranger": return Run.stage >= 4
		"archmage": return Run.made.get("wizard", 0) >= 10
		"good_mortar": return Run.saved_buildings.filter(func(b): return not DB.BUILDINGS[b.type].has("wall")).size() >= 12
		"old_medal": return Run.hero_level() >= 6
		"cold_coffee": return Run.made.get("champion", 0) >= 4
	return false


static func open(part: String, id: String) -> bool:
	return _file().get_value(part, id, false)


## May this item turn up? The tests know them all.
static func item_open(id: String) -> bool:
	return not keep or not LOCKED_ITEMS.has(id) or open("items", id)


static func hero_open(id: String) -> bool:
	return HEROES.has(id) and (HEROES[id].how == "" or open("heroes", id))


static func last_hero() -> String:
	var h: String = str(_file().get_value("menu", "hero", "marshal"))
	return h if hero_open(h) else "marshal"


static var keep := false        # only the real game writes down what was unlocked, not the tests
static var progress_path := "user://progress.cfg"


static func unlocked(start: String) -> bool:
	return start == "farm" or _file().get_value("starts", start, false)


static func last_start() -> String:
	var s: String = str(_file().get_value("menu", "start", "farm"))
	return s if STARTS.has(s) and unlocked(s) else "farm"


static func remember(start: String) -> void:
	_save("menu", "start", start)


static func remember_hero(id: String) -> void:
	_save("menu", "hero", id)


## Looks whether the run has reached goals. Returns a line of text for each thing it unlocked.
static func check_goals() -> Array:
	var out := []
	for g in goals():
		if reached(g[1]) and not open(g[0], g[1]):
			_save(g[0], g[1], true)
			out.append({"starts": "Unlocked for your next run: start as %s", "heroes": "Unlocked for your next run: %s", "items": "Unlocked: %s can turn up in chests from now on"}[g[0]] % g[2])
	return out


static func _file() -> ConfigFile:
	var f := ConfigFile.new()
	f.load(progress_path)
	return f


static func _save(part: String, key: String, v: Variant) -> void:
	var f := _file()
	f.set_value(part, key, v)
	f.save(progress_path)
