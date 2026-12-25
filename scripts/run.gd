extends Node
## State of the current run. Everything here survives lift-off to the next stage.

signal items_changed

# Gold pays for units, buildings and chests alike. The prices of chests (db.gd) and everything that pays a
# reward are written in the old chest money; this is how much gold one of those is worth.
const CHEST_GOLD := 1.5
const START_GOLD := 150
const START_WOOD := 100
# Enemy strength per stage. Stage 6 is lower because the boss has its own numbers.
const HP_BY_STAGE := [1.0, 2.21, 4.03, 6.24, 8.62, 2.07]
const DMG_BY_STAGE := [1.0, 1.5, 2.07, 2.75, 3.3, 1.89]

var stage := 1
var difficulty := 1
var gold := 0
var wood := 0
var items := {}          # item id -> stacks
var enemy_items := {}
var enemy_log: Array = []    # what the hive got, in order
var research := {}       # finished research ids, such as "crossbow_arms_1"
var veterans := [{}, {}]  # per side: unit type -> kills
var land := ""           # the twist of this land, see Choices.LANDS
var horns: Array = []    # powers of the horn, in the order they were learnt
var start := "farm"      # what the village began with
var hero := ""           # who leads this run, see Choices.HEROES; "" = nobody
var hero_xp := 0.0
var id := 0              # tells the save of this run from that of another
var map_seed := -1       # of the land that comes next; -1 = any
var made := {}           # what was trained, built or beaten in this run, for what can be unlocked
var last_finds: Array = []   # what lay about on the land before
var beacons := 0         # working Beacon towers on this stage
var saved_buildings: Array = []
var saved_units: Array = []
var groups := {}         # this player's control groups in flight: key -> numbers the members had on the land before
var time := 0.0
var kills := 0
var chests := 0
var enemy_chests := 0
# Co-op. These belong to the group, not to the run, so reset() leaves them alone.
var players := {0: "Host"}   # player number -> name; the host is always 0
var me := 0                  # which of them sits at this computer
var pace := 1.0              # speed of the game, chosen by someone who plays alone
var hosting := false         # someone else is watching: worlds record what happens for them


func reset(diff := 1) -> void:
	stage = 1
	difficulty = diff
	gold = START_GOLD
	wood = START_WOOD
	items = {}
	enemy_items = {}
	enemy_log = []
	research = {}
	veterans = [{}, {}]
	land = ""
	horns = []
	start = "farm"
	hero = ""
	hero_xp = 0.0
	id = randi()
	map_seed = -1
	made = {}
	last_finds = []
	beacons = 0
	saved_buildings = []
	saved_units = []
	groups = {}
	time = 0.0
	kills = 0
	chests = 0
	enemy_chests = 0


## Begins with another village than the usual one. Right after reset().
func begin_with(s: String) -> void:
	start = s if Choices.STARTS.has(s) else "farm"
	gold = Choices.STARTS[start].gold
	wood = Choices.STARTS[start].wood
	if Choices.STARTS[start].has("item"):
		add_item(roll_item([1.0, 0.0, 0.0]))


## How many of an item a side has. Every item effect asks this.
func count(team: int, id: String) -> int:
	return (items if team == DB.PLAYER else enemy_items).get(id, 0)


## One more of something that Choices.GOALS counts.
func note(what: String) -> void:
	made[what] = made.get(what, 0) + 1


func hero_level() -> int:
	return Choices.hero_level(hero_xp)


func player_name(p: int) -> String:
	return players.get(p, "Player %d" % (p + 1))


## Finished levels of a research line.
func level(line: String) -> int:
	var n_ := 0
	for i in 3:
		n_ += int(research.has("%s_%d" % [line, i + 1]))
	return n_


func stage_data() -> Dictionary:
	return DB.STAGES[stage - 1]


func is_boss_stage() -> bool:
	return stage_data().get("boss", false)


func diff() -> Dictionary:
	return DB.DIFFICULTY[difficulty]


## The hive answers to how many people play: one base, but more hands on it.
func crowd() -> float:
	return 1.0 + DB.PER_FRIEND * (players.size() - 1)


## Enemies get tougher every stage and, slowly, every minute.
func enemy_hp_mult() -> float:
	return (HP_BY_STAGE[stage - 1] + time / 60.0 * 0.008) * diff().hp * crowd()


func enemy_dmg_mult() -> float:
	return (DMG_BY_STAGE[stage - 1] + time / 60.0 * 0.005) * diff().dmg


func chest_cost(tier: String) -> int:
	var scale: float = [1.0, 1.6, 2.5, 3.6, 5.0, 5.0][stage - 1]
	return int(round(DB.CHESTS[tier].cost * scale * CHEST_GOLD * (Choices.MARKET if land == "market" else 1.0)))


## The same, growing with the prices of the land.
func bounty(n: float) -> int:
	return reward(n * [1.0, 1.6, 2.5, 3.6, 5.0, 5.0][stage - 1])


## Gold for something that used to pay `n` in chest money.
func reward(n: float) -> int:
	return int(round(n * CHEST_GOLD))


func tick(dt: float) -> void:
	time += dt


func can_afford(d: Dictionary) -> bool:
	return gold >= int(d.get("gold", 0)) and wood >= int(d.get("wood", 0))


func pay(d: Dictionary, mult := 1.0) -> void:
	gold -= int(d.get("gold", 0) * mult)
	wood -= int(d.get("wood", 0) * mult)


func add_item(id: String, enemy := false) -> void:
	var bag := enemy_items if enemy else items
	bag[id] = bag.get(id, 0) + 1
	if enemy:
		enemy_log.append(id)
	items_changed.emit()


## Takes the item the hive got last. Returns its id, or "" if the hive has none.
func take_enemy_item() -> String:
	var id := ""
	while id == "" and not enemy_log.is_empty():
		var last: String = enemy_log.pop_back()
		if count(DB.ENEMY, last) > 0:
			id = last
	if id == "":
		if enemy_items.is_empty():
			return ""
		id = enemy_items.keys()[-1]
	enemy_items[id] -= 1
	if enemy_items[id] <= 0:
		enemy_items.erase(id)
	items_changed.emit()
	return id


## Different ones to choose from.
func roll_items(n: int, odds: Array) -> Array:
	var out := []
	while out.size() < n:
		var id_ := roll_item(odds)
		if not id_ in out:
			out.append(id_)
	return out


func roll_item(odds: Array) -> String:
	var r := randf()
	var tier := 0
	for i in 3:
		if r < odds[i]:
			tier = i
			break
		r -= odds[i]
	var pool := []
	for id in DB.ITEMS:
		if DB.ITEMS[id].tier == tier and Choices.item_open(id):
			pool.append(id)
	return pool.pick_random()
