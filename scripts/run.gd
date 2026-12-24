extends Node
## State of the current run. Everything here survives lift-off to the next stage.

signal items_changed

const ORE_PRICE := 0.5
const FLUX_PRICE := 1.0

var stage := 1
var difficulty := 1
var ore := 0
var flux := 0
var credits := 0
var items := {}          # item id -> stacks
var enemy_items := {}
var market := {ore = 1.0, flux = 1.0}  # price multiplier: selling floods the market, time recovers it
var saved_buildings: Array = []
var saved_units: Array = []
var time := 0.0
var kills := 0
var chests := 0
var enemy_chests := 0


func reset(diff := 1) -> void:
	stage = 1
	difficulty = diff
	ore = 150
	flux = 0
	credits = 0
	items = {}
	enemy_items = {}
	market = {ore = 1.0, flux = 1.0}
	saved_buildings = []
	saved_units = []
	time = 0.0
	kills = 0
	chests = 0
	enemy_chests = 0


func n(id: String) -> int:
	return items.get(id, 0)


func en(id: String) -> int:
	return enemy_items.get(id, 0)


func stage_data() -> Dictionary:
	return DB.STAGES[stage - 1]


func is_boss_stage() -> bool:
	return stage_data().get("boss", false)


func diff() -> Dictionary:
	return DB.DIFFICULTY[difficulty]


## Enemies get tougher every stage and, slowly, every minute.
func enemy_hp_mult() -> float:
	return (1.0 + 0.16 * (stage - 1) + time / 60.0 * 0.008) * diff().hp


func enemy_dmg_mult() -> float:
	return (1.0 + 0.10 * (stage - 1) + time / 60.0 * 0.005) * diff().dmg


func chest_cost(tier: String) -> int:
	var scale: float = [1.0, 1.3, 1.7, 2.1, 2.6, 2.6][stage - 1]
	return int(round(DB.CHESTS[tier].cost * scale))


func price(kind: String) -> float:
	return (ORE_PRICE if kind == "ore" else FLUX_PRICE) * market[kind]


func sell(kind: String, amount: int) -> int:
	var have: int = get(kind)
	amount = mini(amount, have)
	if amount <= 0:
		return 0
	var got := maxi(1, int(round(amount * price(kind))))
	set(kind, have - amount)
	credits += got
	market[kind] = maxf(0.4, market[kind] * (1.0 - 0.05 * amount / 50.0))
	return got


func tick(dt: float) -> void:
	time += dt
	for k in market:
		market[k] = minf(1.0, market[k] + 0.006 * dt)


func can_afford(d: Dictionary) -> bool:
	return ore >= int(d.get("ore", 0)) and flux >= int(d.get("flux", 0))


func pay(d: Dictionary, mult := 1.0) -> void:
	ore -= int(d.get("ore", 0) * mult)
	flux -= int(d.get("flux", 0) * mult)


func add_item(id: String, enemy := false) -> void:
	var bag := enemy_items if enemy else items
	bag[id] = bag.get(id, 0) + 1
	items_changed.emit()


func roll_item(odds: Array, enemy := false) -> String:
	var r := randf()
	var tier := 0
	for i in 3:
		if r < odds[i]:
			tier = i
			break
		r -= odds[i]
	var pool := []
	var src: Dictionary = DB.ENEMY_ITEMS if enemy else DB.ITEMS
	for id in src:
		if src[id].tier == tier:
			pool.append(id)
	return pool.pick_random()
