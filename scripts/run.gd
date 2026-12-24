extends Node
## State of the current run. Everything here survives lift-off to the next stage.

signal items_changed

const ORE_PRICE := 0.5
const FLUX_PRICE := 0.7
# Enemy strength per stage. Stage 6 is lower because the boss has its own numbers.
const HP_BY_STAGE := [1.0, 2.1, 3.8, 6.0, 8.6, 1.8]
const DMG_BY_STAGE := [1.0, 1.5, 2.0, 2.8, 3.5, 1.6]

var stage := 1
var difficulty := 1
var ore := 0
var flux := 0
var credits := 0
var items := {}          # item id -> stacks
var enemy_items := {}
var enemy_log: Array = []    # what the hive got, in order
var research := {}       # finished research ids, such as "trooper_arms_1"
var veterans := [{}, {}]  # per side: unit type -> kills
var uplinks := 0         # working Uplinks on this stage
var market := {ore = 1.0, flux = 1.0}  # price multiplier: selling floods the market, time recovers it
var saved_buildings: Array = []
var saved_units: Array = []
var time := 0.0
var kills := 0
var chests := 0
var enemy_chests := 0
# Co-op. These belong to the group, not to the run, so reset() leaves them alone.
var players := {0: "Host"}   # player number -> name; the host is always 0
var me := 0                  # which of them sits at this computer
var hosting := false         # someone else is watching: worlds record what happens for them


func reset(diff := 1) -> void:
	stage = 1
	difficulty = diff
	ore = 150
	flux = 0
	credits = 0
	items = {}
	enemy_items = {}
	enemy_log = []
	research = {}
	veterans = [{}, {}]
	uplinks = 0
	market = {ore = 1.0, flux = 1.0}
	saved_buildings = []
	saved_units = []
	time = 0.0
	kills = 0
	chests = 0
	enemy_chests = 0


## How many of an item a side has. Every item effect asks this.
func count(team: int, id: String) -> int:
	return (items if team == DB.PLAYER else enemy_items).get(id, 0)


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
	return int(round(DB.CHESTS[tier].cost * scale))


func price(kind: String) -> float:
	return (ORE_PRICE if kind == "ore" else FLUX_PRICE) * market[kind] * (1.0 + 0.1 * mini(uplinks, 3))


func sell(kind: String, amount: int) -> int:
	var have: int = get(kind)
	amount = mini(amount, have)
	if amount <= 0:
		return 0
	set(kind, have - amount)
	# in lots of 50, so that one big sale pays the same as many small ones
	var sum := 0.0
	while amount > 0:
		var lot := mini(amount, 50)
		sum += lot * price(kind)
		market[kind] = maxf(0.4, market[kind] * (1.0 - 0.05 * lot / 50.0))
		amount -= lot
	var got := maxi(1, int(round(sum)))
	credits += got
	return got


## Credits back into ore, one for one: always dearer than selling pays, so there is nothing to gain by
## going round in circles. Without it a mined-out stage could freeze with money lying around.
func buy_ore(amount: int) -> int:
	amount = mini(amount, credits)
	if amount <= 0:
		return 0
	credits -= amount
	ore += amount
	return amount


func tick(dt: float) -> void:
	time += dt
	for k in market:
		market[k] = minf(1.0, market[k] + 0.004 * dt)


func can_afford(d: Dictionary) -> bool:
	return ore >= int(d.get("ore", 0)) and flux >= int(d.get("flux", 0))


func pay(d: Dictionary, mult := 1.0) -> void:
	ore -= int(d.get("ore", 0) * mult)
	flux -= int(d.get("flux", 0) * mult)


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
		if DB.ITEMS[id].tier == tier:
			pool.append(id)
	return pool.pick_random()
