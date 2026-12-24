class_name DB
## All game data: units, buildings, items and stages. Tune the game here.

enum { PLAYER, ENEMY }

# rate = seconds between attacks. proj: hit (instant tracer), melee, shell, acid, rocket.
const UNITS := {
	# --- player ---
	"worker": {name = "Rig", desc = "Mines ore and flux, builds and repairs.", hp = 60, armor = 0, dmg = 4, range = 1.0, rate = 1.2,
		speed = 4.2, radius = 0.55, sight = 9, ore = 50, flux = 0, supply = 1, time = 11.0, proj = "melee", worker = true},
	"trooper": {name = "Trooper", desc = "Cheap ranged infantry. Hits ground and air.", hp = 60, armor = 0, dmg = 7, range = 6.0, rate = 0.62,
		speed = 3.9, radius = 0.45, sight = 11, ore = 50, flux = 0, supply = 1, time = 13.0, proj = "hit", hits_air = true, ability = "overdrive"},
	"mender": {name = "Mender", desc = "Heals nearby units. Unarmed.", hp = 65, armor = 0, dmg = 0, heal = 11, range = 5.0, rate = 1.0,
		speed = 3.9, radius = 0.45, sight = 10, ore = 50, flux = 25, supply = 1, time = 16.0, proj = "", ability = "pulse"},
	"crawler": {name = "Crawler", desc = "Siege tank. Deploy it for long-range splash.", hp = 210, armor = 2, dmg = 19, range = 7.0, rate = 1.3,
		speed = 3.0, radius = 0.95, sight = 11, ore = 150, flux = 75, supply = 3, time = 26.0, proj = "shell", splash = 1.2, ability = "siege"},
	"gunship": {name = "Gunship", desc = "Flies over anything. Fires rocket barrages.", hp = 170, armor = 1, dmg = 15, range = 6.0, rate = 0.8,
		speed = 5.2, radius = 0.9, sight = 12, ore = 150, flux = 100, supply = 3, time = 28.0, proj = "hit", hits_air = true, air = true, ability = "barrage"},
	# --- enemy ---
	"skitter": {name = "Skitter", desc = "Fast melee swarmer.", hp = 38, armor = 0, dmg = 6, range = 0.6, rate = 0.75,
		speed = 5.0, radius = 0.42, sight = 10, supply = 1, proj = "melee", cost = 1},
	"spitter": {name = "Spitter", desc = "Lobs acid from range.", hp = 85, armor = 0, dmg = 12, range = 6.2, rate = 1.5,
		speed = 3.6, radius = 0.6, sight = 11, supply = 2, proj = "acid", hits_air = true, cost = 2},
	"brute": {name = "Brute", desc = "Armoured charger with cleaving tusks.", hp = 340, armor = 3, dmg = 26, range = 0.9, rate = 1.6,
		speed = 3.1, radius = 1.05, sight = 10, supply = 5, proj = "melee", splash = 1.6, cost = 5},
	"wasp": {name = "Wasp", desc = "Flying harasser.", hp = 105, armor = 0, dmg = 10, range = 4.5, rate = 1.0,
		speed = 5.4, radius = 0.6, sight = 11, supply = 3, proj = "acid", hits_air = true, air = true, cost = 3},
	"gatherer": {name = "Gatherer", desc = "Mines for the hive. Kill these to starve it of chest money.", hp = 45, armor = 0, dmg = 3, range = 0.8, rate = 1.3,
		speed = 3.6, radius = 0.5, sight = 7, supply = 0, proj = "melee", worker = true, cost = 0},
	"courier": {name = "Courier", desc = "On its way to buy a chest for the hive. Kill it to take its credits.", hp = 170, armor = 1, dmg = 0, range = 0.8, rate = 1.0,
		speed = 3.3, radius = 0.7, sight = 8, supply = 0, proj = "", cost = 0},
	"boss": {name = "The Worldhive", desc = "The hive that walks. Kill it to end the run.", hp = 190000, armor = 1, dmg = 34, range = 5.0, rate = 3.2,
		speed = 1.25, radius = 3.2, sight = 15, supply = 0, proj = "", hits_air = true, cost = 0},
	"pod": {name = "Brood Pod", desc = "Shields the Worldhive while it grows. Kill it before it hatches.", hp = 420, armor = 1, dmg = 1, range = 0.0, rate = 9.0,
		speed = 0.0, radius = 1.0, sight = 4, supply = 0, proj = "", cost = 0, scale = 0.6},
}

const BUILDINGS := {
	"core": {name = "Command Core", desc = "Trains Rigs, stores resources, +10 supply. If you lose every Core, the run ends.", hp = 1500, armor = 2,
		size = 5, sight = 13, ore = 350, flux = 0, time = 60.0, supply = 10, trains = ["worker"], height = 3.4},
	"habitat": {name = "Habitat", desc = "+8 supply.", hp = 350, armor = 1, size = 2, sight = 8, ore = 80, flux = 0, time = 16.0, supply = 8, height = 1.7},
	"barracks": {name = "Barracks", desc = "Trains Troopers and Menders.", hp = 800, armor = 1, size = 4, sight = 9, ore = 140, flux = 0, time = 28.0,
		trains = ["trooper", "mender"], height = 2.6},
	"foundry": {name = "Foundry", desc = "Trains Crawlers and Gunships. Needs a Barracks.", hp = 950, armor = 1, size = 4, sight = 9, ore = 180, flux = 60, time = 36.0,
		trains = ["crawler", "gunship"], needs = "barracks", height = 3.0},
	"turret": {name = "Sentry", desc = "Automatic defence gun. Hits ground and air.", hp = 450, armor = 1, size = 2, sight = 11, ore = 90, flux = 0, time = 16.0,
		dmg = 18, range = 8.0, rate = 0.7, proj = "hit", hits_air = true, height = 1.9},
	# --- enemy ---
	"heart": {name = "Hive Heart", desc = "The core of an enemy base. Drops a chest when destroyed.", hp = 1500, armor = 2, size = 5, sight = 10, height = 3.4},
	"spawner": {name = "Brood Pit", desc = "Hatches enemy units.", hp = 650, armor = 1, size = 3, sight = 9, height = 1.8},
	"spine": {name = "Spine", desc = "Living defence tower.", hp = 260, armor = 1, size = 2, sight = 10, dmg = 15, range = 7.5, rate = 1.4,
		proj = "acid", hits_air = true, height = 2.2},
}

const ABILITIES := {
	"overdrive": {name = "Overdrive", desc = "Spend 10 health to fire 60% faster and move 35% faster for 6s.", cd = 11.0},
	"pulse": {name = "Shield Pulse", desc = "Give nearby friends a 35-point shield for 7s.", cd = 18.0},
	"siege": {name = "Siege Mode", desc = "Plant the Crawler: much longer range and bigger splash, but it can't move.", cd = 1.5},
	"barrage": {name = "Rocket Barrage", desc = "Fire 6 rockets at enemies within 11.", cd = 14.0},
}

const TIER_NAMES := ["Common", "Uncommon", "Legendary"]
const TIER_COLORS := [Color("cfd8e3"), Color("6be58a"), Color("ff6a5a")]
const ENEMY_COLOR := Color("ff5fb8")

const ITEMS := {
	# --- common ---
	"hollow_rounds": {name = "Hollow Rounds", tier = 0, desc = "Troopers deal +15% damage."},
	"caffeine": {name = "Caffeine Drip", tier = 0, desc = "Overdrive lasts 2s longer and costs 3 less health."},
	"servo_boots": {name = "Servo Boots", tier = 0, desc = "Ground units move 8% faster."},
	"titan_picks": {name = "Titanium Picks", tier = 0, desc = "Rigs carry +1 per trip."},
	"dressing": {name = "Field Dressing", tier = 0, desc = "All units regenerate 1 health per second."},
	"plating": {name = "Reactive Plating", tier = 0, desc = "Crawlers gain +18% health and +1 armour."},
	"lucky_coin": {name = "Lucky Coin", tier = 0, desc = "Kills pay 1 credit."},
	"turbine": {name = "Spare Turbine", tier = 0, desc = "Buildings train units 12% faster."},
	"gyro_mount": {name = "Gyro Mount", tier = 0, desc = "Sentries fire 20% faster and gain +10% health."},
	"scope": {name = "Glass Scope", tier = 0, desc = "All units gain 8% chance to deal double damage."},
	# --- uncommon ---
	"arc_coil": {name = "Arc Coil", tier = 1, desc = "Troopers have a 15% chance to chain lightning to 3 enemies."},
	"cluster": {name = "Cluster Shells", tier = 1, desc = "Crawler shells scatter 2 bomblets."},
	"afterburner": {name = "Afterburner", tier = 1, desc = "Gunships fly 15% faster. Barrage fires +3 rockets."},
	"emitter": {name = "Overcharged Emitter", tier = 1, desc = "Menders heal 35% more. Shield Pulse gives +15 shield."},
	"capacitor": {name = "Field Capacitor", tier = 1, desc = "All abilities recharge 14% faster."},
	"volatile": {name = "Volatile Ichor", tier = 1, desc = "Killed enemies burst for 18 damage around them."},
	"leech": {name = "Leech Weave", tier = 1, desc = "Units heal for 6% of the damage they deal."},
	# --- legendary ---
	"second_wind": {name = "Second Wind", tier = 2, desc = "Dead units have a 20% chance to come back at your Core."},
	"twin_barrels": {name = "Twin Barrels", tier = 2, desc = "Troopers and Sentries fire an extra shot at a second target."},
	"orbital": {name = "Orbital Contract", tier = 2, desc = "Every 9s a strike from orbit hits an enemy in sight for 90."},
	"gyro_treads": {name = "Gyro Treads", tier = 2, desc = "Crawlers can move at half speed in Siege Mode, and siege damage is +20%."},
	"contagion": {name = "Contagious Courage", tier = 2, desc = "Overdrive also spreads to every friendly unit within 5, free of charge."},
}

const ENEMY_ITEMS := {
	"chitin": {name = "Chitin Graft", tier = 0, desc = "Hive units have +10% health."},
	"adrenal": {name = "Adrenal Sac", tier = 0, desc = "Hive units attack 8% faster."},
	"mandibles": {name = "Razor Mandibles", tier = 0, desc = "Skitters deal +20% damage."},
	"hide": {name = "Thick Hide", tier = 0, desc = "Brutes gain +1 armour."},
	"swarm": {name = "Swarm Instinct", tier = 0, desc = "Attack waves are 12% bigger."},
	"glands": {name = "Acid Glands", tier = 1, desc = "Spitter and Spine acid splashes."},
	"regrowth": {name = "Regrowth", tier = 1, desc = "Hive units and buildings regenerate 1% health per second, the Worldhive 0.01%."},
	"fury": {name = "Hive Fury", tier = 1, desc = "Hive units move 10% faster and deal +8% damage."},
	"broodcore": {name = "Broodcore", tier = 2, desc = "Brutes and Spitters burst into Skitters when they die."},
}

const CHESTS := {
	"small": {name = "Supply Chest", model = "chest_small", cost = 45, odds = [0.8, 0.19, 0.01], color = Color("6ff2ff")},
	"large": {name = "Armoury Chest", model = "chest_large", cost = 110, odds = [0.0, 0.88, 0.12], color = Color("7dffa0")},
	"legend": {name = "Legendary Chest", model = "chest_legend", cost = 320, odds = [0.0, 0.0, 1.0], color = Color("ff6a5a")},
}

# hearts/pits/spines: enemy buildings. wave: seconds between attacks. first: first attack.
# rate: hive growth per second. cap: size of the standing army, in unit cost. swell: added to cap every minute.
# late: units that only hatch after this many seconds.
const STAGES := [
	{name = "Rustfall", hearts = 1, pits = 2, spines = 4, gatherers = 3, first = 115.0, wave = 65.0, rate = 0.25, cap = 11, start = 7, swell = 6.5,
		mix = {skitter = 6, spitter = 2, brute = 1}, late = {brute = 200.0},
		ground = [Color("6c4f41"), Color("7e5f4c"), Color("967859")], rock = Color("b8917a"),
		surface = {accent = 0.34, ripples = 1.0, crack = 0.28},
		rocks = ["mesa_a", "mesa_b", "rock_b"], props = ["scrub", "cactus", "stones"],
		sun = Color("ffe8d0"), sky = Color("7d6a66"), chests = [9, 3, 1]},
	{name = "Coldwater Shelf", hearts = 2, pits = 4, spines = 6, gatherers = 4, first = 110.0, wave = 75.0, rate = 0.32, cap = 138, start = 108,
		mix = {skitter = 5, spitter = 3, brute = 1},
		ground = [Color("525f6b"), Color("5f6f7c"), Color("8496a3")], rock = Color("d4e6f4"),
		surface = {accent = 0.36, accent_soft = 0.1, crack = 0.4, accent_shine = 0.3},
		rocks = ["ice_a", "rock_b", "ice_b"], props = ["snowdrift", "frost_grass", "ice_chip"],
		sun = Color("eaf2ff"), sky = Color("5f7690"), chests = [8, 3, 1]},
	{name = "Mirelight", hearts = 2, pits = 5, spines = 10, gatherers = 5, first = 100.0, wave = 72.0, rate = 0.52, cap = 176, start = 140,
		mix = {skitter = 5, spitter = 3, brute = 2},
		ground = [Color("454f3f"), Color("525d48"), Color("35494a")], rock = Color("c2ccb4"),
		surface = {accent = 0.27, accent_soft = 0.03, accent_shine = 1.0, crack = 0.12, grain = 0.32},
		rocks = ["mossy_a", "mossy_b", "mossy_b"], props = ["fern", "mushrooms", "reeds"],
		sun = Color("f2ffe0"), sky = Color("4c6e66"), chests = [8, 3, 1]},
	{name = "Cinder Reach", hearts = 3, pits = 5, spines = 11, gatherers = 6, first = 90.0, wave = 68.0, rate = 0.58, cap = 160, start = 136,
		mix = {skitter = 4, spitter = 3, brute = 2, wasp = 2},
		ground = [Color("4a4244"), Color("575052"), Color("675d5d")], rock = Color("a3969a"),
		surface = {accent = 0.24, crack = 0.5, crack_glow = Color("ff6a28")},
		rocks = ["basalt_a", "basalt_b", "rock_b"], props = ["ember", "stump", "slag"],
		sun = Color("ffdcc0"), sky = Color("70565a"), chests = [8, 4, 1]},
	{name = "Throat of the Hive", hearts = 3, pits = 6, spines = 14, gatherers = 7, first = 100.0, wave = 64.0, rate = 0.75, cap = 178, start = 150,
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

const DIFFICULTY := [
	{name = "Calm", hp = 0.75, dmg = 0.65, growth = 0.75},
	{name = "Standard", hp = 1.0, dmg = 1.0, growth = 1.0},
	{name = "Brutal", hp = 1.15, dmg = 1.12, growth = 1.2},
]

static func info(type: String) -> Dictionary:
	return UNITS[type] if UNITS.has(type) else BUILDINGS[type]

static func item(id: String) -> Dictionary:
	return ITEMS[id] if ITEMS.has(id) else ENEMY_ITEMS[id]
