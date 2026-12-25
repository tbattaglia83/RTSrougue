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
}
static var keep := false        # only the real game writes down what was unlocked, not the tests
static var progress_path := "user://progress.cfg"


static func unlocked(start: String) -> bool:
	return start == "farm" or _file().get_value("starts", start, false)


static func last_start() -> String:
	var s: String = str(_file().get_value("menu", "start", "farm"))
	return s if STARTS.has(s) and unlocked(s) else "farm"


static func remember(start: String) -> void:
	_save("menu", "start", start)


## Looks whether the run has reached a goal. Returns the name of what it unlocked, or "".
static func check_goals() -> String:
	for g in [["guard", Run.stage >= 3], ["traders", Run.chests >= 12]]:
		if g[1] and not unlocked(g[0]):
			_save("starts", g[0], true)
			return STARTS[g[0]].name
	return ""


static func _file() -> ConfigFile:
	var f := ConfigFile.new()
	f.load(progress_path)
	return f


static func _save(part: String, key: String, v: Variant) -> void:
	var f := _file()
	f.set_value(part, key, v)
	f.save(progress_path)
