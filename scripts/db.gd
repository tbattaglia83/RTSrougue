class_name DB
## All game data: units, buildings, items and stages. Tune the game here.

enum { PLAYER, ENEMY }

# rate = seconds between attacks. proj: hit (instant tracer), melee, shell, acid, rocket.
const UNITS := {
	# --- player ---
	"worker": {name = "Rig", role = "worker", desc = "Mines ore and flux, builds and repairs.", hp = 60, armor = 0, dmg = 4, range = 1.0, rate = 1.2,
		speed = 4.2, radius = 0.55, sight = 9, ore = 50, flux = 0, supply = 1, time = 11.0, proj = "melee", worker = true},
	"trooper": {name = "Trooper", role = "light", desc = "Cheap ranged infantry. Hits ground and air.", hp = 60, armor = 0, dmg = 7, range = 6.0, rate = 0.62,
		speed = 3.9, radius = 0.45, sight = 11, ore = 50, flux = 0, supply = 1, time = 13.0, proj = "hit", hits_air = true, ability = "overdrive"},
	"mender": {name = "Mender", role = "support", desc = "Heals nearby units. Unarmed.", hp = 65, armor = 0, dmg = 0, heal = 11, range = 5.0, rate = 1.0,
		speed = 3.9, radius = 0.45, sight = 10, ore = 50, flux = 25, supply = 1, time = 16.0, proj = "", ability = "pulse"},
	"crawler": {name = "Crawler", role = "heavy", desc = "Siege tank. Deploy it for long-range splash.", hp = 210, armor = 2, dmg = 19, range = 7.0, rate = 1.3,
		speed = 3.0, radius = 0.95, sight = 11, ore = 150, flux = 75, supply = 3, time = 26.0, proj = "shell", splash = 1.2, ability = "siege"},
	"gunship": {name = "Gunship", role = "flyer", desc = "Flies over anything. Fires rocket barrages.", hp = 170, armor = 1, dmg = 15, range = 6.0, rate = 0.8,
		speed = 5.2, radius = 0.9, sight = 12, ore = 150, flux = 100, supply = 3, time = 28.0, proj = "hit", hits_air = true, air = true, ability = "barrage"},
	# --- enemy ---
	"skitter": {name = "Skitter", role = "light", desc = "Fast melee swarmer.", hp = 38, armor = 0, dmg = 6, range = 0.6, rate = 0.75,
		speed = 5.0, radius = 0.42, sight = 10, supply = 1, proj = "melee", cost = 1},
	"spitter": {name = "Spitter", role = "support", desc = "Lobs acid from range.", hp = 85, armor = 0, dmg = 12, range = 6.2, rate = 1.5,
		speed = 3.6, radius = 0.6, sight = 11, supply = 2, proj = "acid", hits_air = true, cost = 2},
	"brute": {name = "Brute", role = "heavy", desc = "Armoured charger with cleaving tusks.", hp = 340, armor = 3, dmg = 26, range = 0.9, rate = 1.6,
		speed = 3.1, radius = 1.05, sight = 10, supply = 5, proj = "melee", splash = 1.6, cost = 5},
	"wasp": {name = "Wasp", role = "flyer", desc = "Flying harasser.", hp = 105, armor = 0, dmg = 10, range = 4.5, rate = 1.0,
		speed = 5.4, radius = 0.6, sight = 11, supply = 3, proj = "acid", hits_air = true, air = true, cost = 3},
	"gatherer": {name = "Gatherer", role = "worker", desc = "Mines for the hive. Kill these to starve it of chest money.", hp = 45, armor = 0, dmg = 3, range = 0.8, rate = 1.3,
		speed = 3.6, radius = 0.5, sight = 7, supply = 0, proj = "melee", worker = true, cost = 0},
	"courier": {name = "Courier", desc = "On its way to buy a chest for the hive. Kill it to take its credits.", hp = 170, armor = 1, dmg = 0, range = 0.8, rate = 1.0,
		speed = 3.3, radius = 0.7, sight = 8, supply = 0, proj = "", cost = 0},
	"boss": {name = "The Worldhive", desc = "The hive that walks. Kill it to end the run.", hp = 205000, armor = 1, dmg = 34, range = 5.0, rate = 3.2,
		speed = 1.25, radius = 3.2, sight = 15, supply = 0, proj = "", hits_air = true, cost = 0},
	"pod": {name = "Brood Pod", desc = "Shields the Worldhive while it grows. Kill it before it hatches.", hp = 420, armor = 1, dmg = 1, range = 0.0, rate = 9.0,
		speed = 0.0, radius = 1.0, sight = 4, supply = 0, proj = "", cost = 0, scale = 0.6},
}

const BUILDINGS := {
	"core": {name = "Command Core", role = "producer", desc = "Trains Rigs, stores resources, +10 supply. If you lose every Core, the run ends.", hp = 1500, armor = 2,
		size = 5, sight = 13, ore = 350, flux = 0, time = 60.0, supply = 10, trains = ["worker"], height = 3.4},
	"habitat": {name = "Habitat", desc = "+8 supply.", hp = 350, armor = 1, size = 2, sight = 8, ore = 80, flux = 0, time = 16.0, supply = 8, height = 1.7},
	"barracks": {name = "Barracks", role = "producer", desc = "Trains Troopers and Menders.", hp = 800, armor = 1, size = 4, sight = 9, ore = 140, flux = 0, time = 28.0,
		trains = ["trooper", "mender"], height = 2.6},
	"foundry": {name = "Foundry", role = "producer", desc = "Trains Crawlers. Needs a Barracks.", hp = 950, armor = 1, size = 4, sight = 9, ore = 180, flux = 60, time = 36.0,
		trains = ["crawler"], needs = "barracks", height = 3.0},
	"turret": {name = "Sentry", role = "defence", desc = "Automatic defence gun. Hits ground and air.", hp = 450, armor = 1, size = 2, sight = 11, ore = 90, flux = 0, time = 16.0,
		dmg = 18, range = 8.0, rate = 0.7, proj = "hit", hits_air = true, height = 1.9},
	"airfield": {name = "Airfield", role = "producer", desc = "Trains Gunships and repairs the ones that fly near it. Needs a Barracks.", hp = 850, armor = 1, size = 4, sight = 11, ore = 150, flux = 60,
		time = 34.0, trains = ["gunship"], needs = "barracks", height = 3.0, repair = 8.0, repair_range = 7.0},
	"workshop": {name = "Workshop", desc = "Researches weapons and armour that last the whole run. Needs a Barracks.", hp = 700, armor = 1, size = 3, sight = 8, ore = 110, flux = 25,
		time = 26.0, trains = ["trooper_arms_1", "trooper_arms_2", "trooper_arms_3", "infantry_armour_1", "infantry_armour_2", "infantry_armour_3",
			"crawler_arms_1", "crawler_arms_2", "crawler_arms_3", "gunship_arms_1", "gunship_arms_2", "gunship_arms_3",
			"vehicle_armour_1", "vehicle_armour_2", "vehicle_armour_3", "defence_arms_1", "defence_arms_2", "defence_arms_3"],
		research = true, needs = "barracks", height = 2.6},
	"uplink": {name = "Uplink", desc = "Shows chests and hive buildings within 45, and slows Couriers there by 40%. Sales pay +10% (up to 3 Uplinks).", hp = 380, armor = 0, size = 3,
		sight = 14, ore = 110, flux = 0, time = 22.0, height = 3.6, scan = 45.0},
	"mortar": {name = "Mortar", role = "defence", desc = "Shells ground targets from far away, but can't hit anything closer than 4. Needs a Barracks.", hp = 380, armor = 1, size = 2, sight = 11,
		ore = 130, flux = 25, time = 20.0, dmg = 42, range = 13.0, min_range = 4.0, rate = 3.2, splash = 2.0, proj = "mortar", needs = "barracks", height = 2.0},
	# --- enemy ---
	"heart": {name = "Hive Heart", role = "producer", desc = "The core of an enemy base. Drops a chest when destroyed.", hp = 1500, armor = 2, size = 5, sight = 10, height = 3.4},
	"spawner": {name = "Brood Pit", role = "producer", desc = "Hatches enemy units.", hp = 650, armor = 1, size = 3, sight = 9, height = 1.8},
	"spine": {name = "Spine", role = "defence", desc = "Living defence tower.", hp = 260, armor = 1, size = 2, sight = 10, dmg = 15, range = 7.5, rate = 1.4,
		proj = "acid", hits_air = true, height = 2.2},
	"hoard": {name = "Hoard", desc = "Couriers bring their chests here, and the hive earns 25% more. Destroy it and the hive loses the last item it got. If it has none yet, you find a free chest.",
		hp = 600, armor = 1, size = 3, sight = 8, height = 2.2, income = 0.25},
	"shroud": {name = "Shroud", desc = "Everything of the hive within 10 takes 35% less damage. The Shroud itself has no such cover, so kill it first.",
		hp = 480, armor = 0, size = 2, sight = 8, height = 3.4, veil = 10.0},
}

## What the Workshop researches, three levels each. A level is an entry like "trooper_arms_2" in
## RESEARCH and goes through a building's queue the way a unit does. Order = order on the card.
const RESEARCH_LINES := {
	"trooper_arms": {name = "Trooper Weapons", desc = "Troopers deal +15% damage.", ore = 125, flux = 50},
	"infantry_armour": {name = "Infantry Armour", desc = "Troopers and Menders gain +1 armour and +8% health.", ore = 125, flux = 50},
	"crawler_arms": {name = "Crawler Weapons", desc = "Crawlers deal +15% damage.", ore = 150, flux = 75},
	"gunship_arms": {name = "Gunship Weapons", desc = "Gunships deal +15% damage, rockets too.", ore = 150, flux = 75},
	"vehicle_armour": {name = "Vehicle Armour", desc = "Crawlers and Gunships gain +1 armour and +8% health.", ore = 150, flux = 75},
	"defence_arms": {name = "Defence Weapons", desc = "Sentries and Mortars deal +15% damage and reach 0.5 further.", ore = 125, flux = 50},
}
const RESEARCH_TIME := [45.0, 75.0, 110.0]
static var RESEARCH := _research()


static func _research() -> Dictionary:
	var out := {}
	for line in RESEARCH_LINES:
		var l: Dictionary = RESEARCH_LINES[line]
		for i in 3:
			out["%s_%d" % [line, i + 1]] = {name = "%s %d" % [l.name, i + 1], desc = l.desc, line = line, level = i + 1,
				ore = l.ore * (i + 1), flux = l.flux * (i + 1), time = RESEARCH_TIME[i], supply = 0}
	return out


const ABILITIES := {
	"overdrive": {name = "Overdrive", desc = "Spend 10 health to fire 60% faster and move 35% faster for 6s.", cd = 11.0},
	"pulse": {name = "Shield Pulse", desc = "Give nearby friends a 35-point shield for 7s.", cd = 18.0},
	"siege": {name = "Siege Mode", desc = "Plant the Crawler: much longer range and bigger splash, but it can't move.", cd = 1.5},
	"barrage": {name = "Rocket Barrage", desc = "Fire 6 rockets at enemies within 11.", cd = 14.0},
}

const TIER_NAMES := ["Common", "Uncommon", "Legendary"]
const TIER_COLORS := [Color("cfd8e3"), Color("6be58a"), Color("ff6a5a")]
const ENEMY_COLOR := Color("ff5fb8")

## One pool for both sides: whoever opens the chest has the item. "You" is the side that owns it.
## Items speak of roles, so that each works for the base and for the hive. roles: the ones to explain.
## grows: flat damage, multiplied by GROWTH as the stages get harder.
const ROLES := {
	"light": "Light: Troopers, Skitters", "heavy": "Heavy: Crawlers, Brutes", "support": "Support: Menders, Spitters",
	"flyer": "Flyers: Gunships, Wasps", "worker": "Workers: Rigs, Gatherers", "defence": "Defences: Sentries, Mortars, Spines",
	"producer": "Producers: buildings that make units, such as Barracks and Brood Pits",
}
const LIGHT := ["trooper", "skitter"]    # each side's light unit
const GROWTH := [1.0, 1.4, 1.8, 2.3, 2.8, 2.8]
const ITEMS := {
	# --- common ---
	"hollow_rounds": {name = "Hollow Rounds", tier = 0, roles = ["light"], desc = "Light units deal +15% damage."},
	"plating": {name = "Reactive Plating", tier = 0, roles = ["heavy"], desc = "Heavy units gain +18% health and +1 armour."},
	"servo_boots": {name = "Servo Boots", tier = 0, desc = "Ground units move 8% faster."},
	"scope": {name = "Glass Scope", tier = 0, desc = "All units gain 8% chance to deal double damage."},
	"dressing": {name = "Field Dressing", tier = 0, desc = "All units regenerate 1 health per second."},
	"turbine": {name = "Spare Turbine", tier = 0, roles = ["producer"], desc = "Producers make units 12% faster."},
	"gyro_mount": {name = "Gyro Mount", tier = 0, roles = ["defence"], desc = "Defences fire 20% faster and gain +10% health."},
	"titan_picks": {name = "Titanium Picks", tier = 0, roles = ["worker"], desc = "Workers carry +1 per trip."},
	"lucky_coin": {name = "Lucky Coin", tier = 0, desc = "Kills pay 1 credit."},
	"salvo": {name = "Opening Salvo", tier = 0, desc = "+40% damage to targets above 90% health."},
	"sticky": {name = "Sticky Charges", tier = 0, roles = ["light"], desc = "Attacks by light units have a 5% chance to stick a bomb on the target. It goes off after 1s for 240% of their damage."},
	"flash_fuel": {name = "Flash Fuel", tier = 0, grows = true, desc = "Kills set enemies within 2.5 of the body on fire: 5 damage a second for 3s, whatever their armour."},
	"dig_in": {name = "Dig In", tier = 0, desc = "Units that stand still for 2s heal 1.5% of their health per second."},
	"ablative": {name = "Ablative Shield", tier = 0, desc = "Units get a shield worth 8% of their health. It comes back after 6s without a hit. The Worldhive gets none."},
	"rally_flag": {name = "Rally Flag", tier = 0, desc = "Finishing or destroying a building plants a flag for 20s. Friends within 8 move and attack 20% faster."},
	"two_for_one": {name = "Two for One", tier = 0, roles = ["producer", "light"], desc = "Light units have an 8% chance to come out of a producer as a pair."},
	# --- uncommon ---
	"arc_coil": {name = "Arc Coil", tier = 1, roles = ["light"], desc = "Light units have a 15% chance to chain lightning to 3 enemies."},
	"cluster": {name = "Cluster Shells", tier = 1, roles = ["heavy"], desc = "Attacks by heavy units scatter 2 bomblets for 35% of their damage."},
	"rocket_pods": {name = "Rocket Pods", tier = 1, roles = ["flyer"], desc = "Attacks by flyers have a 10% chance to launch a homing missile for 300% of their damage."},
	"glands": {name = "Acid Glands", tier = 1, roles = ["support"], desc = "Attacks and heals of support units splash to others nearby."},
	"emitter": {name = "Overcharged Emitter", tier = 1, roles = ["support"], desc = "Every 6s, support units give the nearest friend in a fight a 15-point shield."},
	"capacitor": {name = "Field Capacitor", tier = 1, desc = "Abilities recharge 14% faster. Units without one attack 5% faster."},
	"volatile": {name = "Volatile Ichor", tier = 1, grows = true, desc = "Killed enemies burst for 12 damage around them. Those that a burst kills don't burst."},
	"leech": {name = "Leech Weave", tier = 1, desc = "Units heal for 6% of the damage they deal."},
	"barbed": {name = "Barbed Hull", tier = 1, roles = ["heavy"], grows = true, desc = "Heavy units and buildings that are hit throw shards at up to 5 enemies within 6, for 8 damage each. Recharges in 2s."},
	"stasis": {name = "Stasis Rounds", tier = 1, roles = ["defence"], desc = "Hits by defences slow units by 40% for 2s. The Worldhive is too big for it."},
	"marked": {name = "Marked for Death", tier = 1, desc = "A target hit by 3 different kinds of units or defences within 5s takes 40% more damage from your side for 5s."},
	"veteran": {name = "Veteran Ranks", tier = 1, desc = "Every 10 kills by one kind of unit give that kind +1% health for the whole run, up to 30%."},
	"blood_rush": {name = "Blood Rush", tier = 1, desc = "4 kills within 2s make friends within 8 attack twice as fast for 5s."},
	"shutters": {name = "Panic Shutters", tier = 1, desc = "A building that falls below 25% health can't be hurt for 5s, once a minute."},
	"guard_dog": {name = "Guard Dog", tier = 1, roles = ["defence"], desc = "Opening a chest drops a defence gun there that fights for 30s."},
	# --- legendary ---
	"broodcore": {name = "Broodcore", tier = 2, roles = ["heavy", "light"], desc = "Heavy units split into 2 light units when they die."},
	"dead_switch": {name = "Dead Man's Switch", tier = 2, grows = true, desc = "Units that die fire 3 homing daggers at their killers, for 8 damage each."},
	"second_wind": {name = "Second Wind", tier = 2, desc = "Dead units have a 20% chance to come back at your base."},
	"ghosts": {name = "Ghost Platoon", tier = 2, desc = "Enemies you kill have a 7% chance to rise as ghosts on your side for 30s. At most 16 at once."},
	"explodes": {name = "Everything Explodes", tier = 2, desc = "Every attack also explodes for 40% of its damage in a small area."},
	"dice": {name = "Loaded Dice", tier = 2, desc = "Every chance is rolled twice, and the better result counts."},
	"twin_barrels": {name = "Twin Barrels", tier = 2, roles = ["light", "defence"], desc = "Light units and defences also hit a second target with every attack."},
	"gyro_treads": {name = "Gyro Treads", tier = 2, roles = ["heavy"], desc = "Heavy units attack what is in reach while they move, and move 20% faster. Crawlers can move in Siege Mode, at half speed."},
	"orbital": {name = "Orbital Contract", tier = 2, grows = true, desc = "Every 12s a strike from orbit hits an enemy in sight for 55 damage. A circle warns a second ahead."},
	"contagion": {name = "Contagious Courage", tier = 2, roles = ["light"], desc = "When a light unit kills something, friends within 5 attack 60% faster and move 35% faster for 3s."},
}

const CHESTS := {
	"small": {name = "Supply Chest", model = "chest_small", cost = 45, odds = [0.8, 0.19, 0.01], color = Color("6ff2ff")},
	"large": {name = "Armoury Chest", model = "chest_large", cost = 110, odds = [0.0, 0.88, 0.12], color = Color("7dffa0")},
	"legend": {name = "Legendary Chest", model = "chest_legend", cost = 320, odds = [0.0, 0.0, 1.0], color = Color("ff6a5a")},
}

# hearts/pits/spines: enemy buildings. wave: seconds between attacks. first: first attack.
# rate: hive growth per second. cap: size of the standing army, in unit cost. swell: added to cap every minute.
# late: units that only hatch after this many seconds.
# probe: seconds until a few Skitters test the base. opening, commit: share of the army in the first wave, and in the biggest.
# stand: unit cost that hatches around a Heart below 85% health.
# extras: special hive buildings, "?" = one of them at random.
const STAGES := [
	{name = "Rustfall", extras = ["hoard"], hearts = 1, pits = 2, spines = 6, gatherers = 3, first = 120.0, wave = 65.0, rate = 0.42, cap = 16, start = 8, swell = 6.0,
		probe = 72.0, opening = 0.2, commit = 0.52, stand = 36,
		mix = {skitter = 5, spitter = 3, brute = 2}, late = {brute = 200.0},
		ground = [Color("6c4f41"), Color("7e5f4c"), Color("967859")], rock = Color("b8917a"),
		surface = {accent = 0.34, ripples = 1.0, crack = 0.28},
		rocks = ["mesa_a", "mesa_b", "rock_b"], props = ["scrub", "cactus", "stones"],
		sun = Color("ffe8d0"), sky = Color("7d6a66"), chests = [9, 3, 1]},
	{name = "Coldwater Shelf", extras = ["shroud", "?"], hearts = 2, pits = 4, spines = 6, gatherers = 4, first = 110.0, wave = 75.0, rate = 0.34, cap = 144, start = 112,
		mix = {skitter = 5, spitter = 3, brute = 1},
		ground = [Color("525f6b"), Color("5f6f7c"), Color("8496a3")], rock = Color("d4e6f4"),
		surface = {accent = 0.36, accent_soft = 0.1, crack = 0.4, accent_shine = 0.3},
		rocks = ["ice_a", "rock_b", "ice_b"], props = ["snowdrift", "frost_grass", "ice_chip"],
		sun = Color("eaf2ff"), sky = Color("5f7690"), chests = [8, 3, 1]},
	{name = "Mirelight", extras = ["hoard", "shroud", "?"], hearts = 2, pits = 5, spines = 10, gatherers = 5, first = 100.0, wave = 72.0, rate = 0.54, cap = 174, start = 140,
		mix = {skitter = 5, spitter = 3, brute = 2},
		ground = [Color("454f3f"), Color("525d48"), Color("35494a")], rock = Color("c2ccb4"),
		surface = {accent = 0.27, accent_soft = 0.03, accent_shine = 1.0, crack = 0.12, grain = 0.32},
		rocks = ["mossy_a", "mossy_b", "mossy_b"], props = ["fern", "mushrooms", "reeds"],
		sun = Color("f2ffe0"), sky = Color("4c6e66"), chests = [8, 3, 1]},
	{name = "Cinder Reach", extras = ["hoard", "shroud", "?"], hearts = 3, pits = 5, spines = 11, gatherers = 6, first = 90.0, wave = 68.0, rate = 0.72, cap = 184, start = 154,
		mix = {skitter = 4, spitter = 3, brute = 2, wasp = 2},
		ground = [Color("4a4244"), Color("575052"), Color("675d5d")], rock = Color("a3969a"),
		surface = {accent = 0.24, crack = 0.5, crack_glow = Color("ff6a28")},
		rocks = ["basalt_a", "basalt_b", "rock_b"], props = ["ember", "stump", "slag"],
		sun = Color("ffdcc0"), sky = Color("70565a"), chests = [8, 4, 1]},
	{name = "Throat of the Hive", extras = ["hoard", "shroud", "?", "?"], hearts = 3, pits = 6, spines = 14, gatherers = 7, first = 100.0, wave = 64.0, rate = 0.94, cap = 204, start = 170,
		mix = {skitter = 4, spitter = 3, brute = 3, wasp = 2},
		ground = [Color("4d4656"), Color("595164"), Color("675872")], rock = Color("b39bc8"),
		surface = {accent = 0.3, accent_soft = 0.03, crack = 0.35, crack_glow = Color("7a2a78"), grain = 0.16},
		rocks = ["growth", "ribs", "rock_b"], props = ["tendrils", "pods", "polyps"],
		sun = Color("f4e6ff"), sky = Color("66587c"), chests = [8, 4, 2]},
	{name = "The Worldhive", boss = true, hearts = 0, pits = 0, spines = 0, gatherers = 0, first = 75.0, wave = 55.0, rate = 0.0, cap = 40, start = 0,
		mix = {skitter = 6, spitter = 2},
		ground = [Color("55403f"), Color("634b49"), Color("735751")], rock = Color("c48a90"),
		surface = {accent = 0.28, accent_soft = 0.03, crack = 0.4, crack_glow = Color("b83240"), grain = 0.16},
		rocks = ["fangs_a", "fangs_b", "rock_b"], props = ["tooth", "eyestalk", "scab"],
		sun = Color("ffe2dc"), sky = Color("74505a"), chests = [6, 3, 1]},
]

# lull: stretches the time before and between attacks
const DIFFICULTY := [
	{name = "Calm", hp = 0.85, dmg = 0.65, growth = 0.75, lull = 1.25},
	{name = "Standard", hp = 1.0, dmg = 1.0, growth = 1.0, lull = 1.0},
	{name = "Brutal", hp = 1.15, dmg = 1.12, growth = 1.2, lull = 1.0},
]

## Each friend beyond the first adds this much to the hive's health and growth.
const PER_FRIEND := 0.12

static func info(type: String) -> Dictionary:
	if UNITS.has(type):
		return UNITS[type]
	return BUILDINGS[type] if BUILDINGS.has(type) else RESEARCH[type]

static func role(type: String) -> String:
	return info(type).get("role", "")

static func item(id: String) -> Dictionary:
	return ITEMS[id]
