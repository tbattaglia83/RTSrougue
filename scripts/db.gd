class_name DB
## All game data: units, buildings, items and stages. Tune the game here.

enum { PLAYER, ENEMY }

# radius: for hits and reach. room: what it keeps free from its own side, if that is more (wings).
# rate = seconds between attacks. proj: hit (instant tracer), melee, shell, acid, rocket.
const UNITS := {
	# --- player ---
	"villager": {name = "Villager", role = "worker", desc = "Mines gold, chops wood, builds and repairs. Complains, but does it.", hp = 60, armor = 0, dmg = 4, range = 1.0, rate = 1.2,
		speed = 4.2, radius = 0.55, sight = 9, gold = 50, wood = 0, supply = 1, time = 11.0, proj = "melee", worker = true},
	"footman": {name = "Footman", role = "light", desc = "Sword, tall shield, short temper. The shield stops 50% of every shot, throw and blast from the front. Can't reach flyers.", hp = 115, armor = 1, dmg = 10, range = 0.7, rate = 0.9,
		speed = 4.0, radius = 0.58, sight = 10, gold = 60, wood = 10, supply = 1, time = 14.0, proj = "melee", guard = 0.5},
	"crossbow": {name = "Crossbowman", role = "light", desc = "Cheap, cheerful and best kept behind someone else. Hits ground and air.", hp = 60, armor = 0, dmg = 7, range = 6.0, rate = 0.62,
		speed = 3.9, radius = 0.5, sight = 11, gold = 50, wood = 0, supply = 1, time = 13.0, proj = "hit", hits_air = true, ability = "overdrive"},
	"friar": {name = "Friar", role = "support", desc = "Heals nearby units. Has sworn never to hold a weapon, only grudges.", hp = 65, armor = 0, dmg = 0, heal = 11, range = 5.0, rate = 1.0,
		speed = 3.9, radius = 0.55, sight = 10, gold = 50, wood = 25, supply = 1, time = 16.0, proj = "", ability = "pulse"},
	"wagon": {name = "Siege wagon", role = "heavy", desc = "A cannon on wheels. Dig in the wheels for long range and big splash.", hp = 210, armor = 2, dmg = 19, range = 7.0, rate = 1.3,
		speed = 3.0, radius = 1.15, room = 1.35, sight = 11, gold = 150, wood = 75, supply = 3, time = 26.0, proj = "shell", splash = 1.2, ability = "siege"},
	"owl": {name = "Owl knight", role = "flyer", desc = "A knight on a very large owl. Flies over anything and fires firework barrages.", hp = 170, armor = 1, dmg = 15, range = 6.0, rate = 0.8,
		speed = 5.2, radius = 0.9, room = 1.5, sight = 12, gold = 150, wood = 100, supply = 3, time = 28.0, proj = "hit", hits_air = true, air = true, ability = "barrage"},
	"wizard": {name = "Wizard", role = "support", desc = "Throws sparks and opinions. Cold Snap stops a crowd in its tracks. Hits ground and air, breaks easily.", hp = 70, armor = 0, dmg = 15, range = 6.5, rate = 1.5,
		speed = 3.8, radius = 0.55, sight = 11, gold = 100, wood = 75, supply = 2, time = 22.0, proj = "magic", hits_air = true, ability = "cold", needs = "smithy"},
	# heroes: one a run, never trained. Their levels are in choices.gd
	"marshal": {name = "Marshal Brannoc", role = "heavy", desc = "A big hammer, a bigger mug and the biggest voice in the shire. Stands in front and likes it there.", hp = 420, armor = 2, dmg = 26, range = 0.8, rate = 1.1,
		speed = 4.2, radius = 0.72, sight = 11, supply = 0, proj = "melee", splash = 1.0, ability = "rousing", hero = true},
	"ranger": {name = "Wren Quickbolt", role = "light", desc = "Never missed in her life, and mentions it. Shoots further than anyone, ground and air.", hp = 230, armor = 0, dmg = 17, range = 7.5, rate = 0.65,
		speed = 4.5, radius = 0.52, sight = 13, supply = 0, proj = "hit", hits_air = true, ability = "volley", hero = true},
	"archmage": {name = "Quill the Elder", role = "support", desc = "Has read every book and burnt half of them by accident. Big blasts, thin skin.", hp = 230, armor = 0, dmg = 27, range = 7.0, rate = 1.5,
		speed = 3.9, radius = 0.55, sight = 12, supply = 0, proj = "magic", splash = 1.2, hits_air = true, ability = "storm", hero = true},
	# --- enemy ---
	"goblin": {name = "Goblin", role = "light", desc = "Small, fast and never alone.", hp = 38, armor = 0, dmg = 6, range = 0.6, rate = 0.75,
		speed = 5.0, radius = 0.5, sight = 10, supply = 1, proj = "melee", cost = 1},
	"raider": {name = "Orc raider", role = "light", desc = "A cleaver and somebody's front door. The door stops 50% of every shot, throw and blast from the front.", hp = 100, armor = 1, dmg = 10, range = 0.7, rate = 1.1,
		speed = 4.0, radius = 0.7, sight = 10, supply = 2, proj = "melee", guard = 0.5, cost = 2, scale = 0.62},
	"potter": {name = "Pot thrower", role = "support", desc = "Throws pots from range. Nobody asks what was cooking.", hp = 85, armor = 0, dmg = 12, range = 6.2, rate = 1.5,
		speed = 3.6, radius = 0.64, sight = 11, supply = 2, proj = "acid", hits_air = true, cost = 2},
	"tusker": {name = "Tusker", role = "heavy", desc = "An armoured beast that clears a path with its tusks, wanted or not.", hp = 340, armor = 3, dmg = 26, range = 0.9, rate = 1.6,
		speed = 3.1, radius = 1.25, room = 1.6, sight = 10, supply = 5, proj = "melee", splash = 1.6, cost = 5},
	"shaman": {name = "Orc shaman", role = "support", desc = "Green fire and loud poetry. Orcs around it fight 60% faster while it sings, so shoot the singer first.", hp = 80, armor = 0, dmg = 10, range = 6.0, rate = 1.7,
		speed = 3.6, radius = 0.6, sight = 11, supply = 3, proj = "magic", hits_air = true, cost = 3, chant = 5},
	"vulture": {name = "Vulture rider", role = "flyer", desc = "An orc on a hungry bird. Flies over your walls and lands on your nerves.", hp = 105, armor = 0, dmg = 10, range = 4.5, rate = 1.0,
		speed = 5.4, radius = 0.75, room = 1.6, sight = 11, supply = 3, proj = "acid", hits_air = true, air = true, cost = 3},
	"labourer": {name = "Orc labourer", role = "worker", desc = "Digs gold and chops wood for the horde. Kill these to starve it of chest money.", hp = 45, armor = 0, dmg = 3, range = 0.8, rate = 1.3,
		speed = 3.6, radius = 0.55, sight = 7, supply = 0, proj = "melee", worker = true, cost = 0},
	"runner": {name = "Loot runner", desc = "On its way to buy a chest for the orcs. Kill it and the gold it carries is yours.", hp = 170, armor = 1, dmg = 0, range = 0.8, rate = 1.0,
		speed = 3.3, radius = 0.7, sight = 8, supply = 0, proj = "", cost = 0},
	"boss": {name = "The Walking Stronghold", desc = "A warlord's fortress on the back of a giant beast. Kill it to end the run.", hp = 262000, armor = 1, dmg = 38, range = 5.0, rate = 3.2,
		speed = 1.25, radius = 3.2, sight = 15, supply = 0, proj = "", hits_air = true, cost = 0},
	"drum": {name = "War drum", desc = "Keeps the Walking Stronghold safe while it beats. Smash it before help arrives.", hp = 420, armor = 1, dmg = 1, range = 0.0, rate = 9.0,
		speed = 0.0, radius = 1.1, sight = 4, supply = 0, proj = "", cost = 0, scale = 0.6},
}

const BUILDINGS := {
	"keep": {name = "Keep", role = "producer", desc = "Trains Villagers, stores gold and wood, +10 supply. If you lose every Keep, the run ends.", hp = 1500, armor = 2,
		size = 5, sight = 13, gold = 300, wood = 80, time = 60.0, supply = 10, trains = ["villager"], height = 3.4},
	"cottage": {name = "Cottage", desc = "+8 supply. Sleeps eight, if nobody turns over.", hp = 350, armor = 1, size = 2, sight = 8, gold = 70, wood = 20, time = 16.0, supply = 8, height = 1.7},
	"barracks": {name = "Barracks", role = "producer", desc = "Trains Crossbowmen, Footmen, Friars and, with a Smithy, Wizards.", hp = 800, armor = 1, size = 4, sight = 9, gold = 110, wood = 40, time = 28.0,
		trains = ["crossbow", "footman", "friar", "wizard"], height = 2.6},
	"siege_yard": {name = "Siege yard", role = "producer", desc = "Builds Siege wagons. Needs a Barracks.", hp = 950, armor = 1, size = 4, sight = 9, gold = 150, wood = 90, time = 36.0,
		trains = ["wagon"], needs = "barracks", height = 3.0},
	"watchtower": {name = "Watchtower", role = "defence", desc = "Shoots at anything green, on the ground and in the air.", hp = 450, armor = 1, size = 2, sight = 11, gold = 75, wood = 20, time = 16.0,
		dmg = 18, range = 8.0, rate = 0.7, proj = "hit", hits_air = true, height = 1.9},
	"roost": {name = "Owl roost", role = "producer", desc = "Trains Owl knights and patches up the ones that fly near it. Needs a Barracks. Mind the floor.", hp = 850, armor = 1, size = 4, sight = 11, gold = 120, wood = 90,
		time = 34.0, trains = ["owl"], needs = "barracks", height = 3.0, repair = 8.0, repair_range = 7.0},
	"smithy": {name = "Smithy", desc = "Forges better weapons and armour that last the whole run. Needs a Barracks.", hp = 700, armor = 1, size = 3, sight = 8, gold = 90, wood = 50,
		time = 26.0, trains = ["crossbow_arms_1", "crossbow_arms_2", "crossbow_arms_3", "infantry_armour_1", "infantry_armour_2", "infantry_armour_3",
			"wagon_arms_1", "wagon_arms_2", "wagon_arms_3", "owl_arms_1", "owl_arms_2", "owl_arms_3",
			"vehicle_armour_1", "vehicle_armour_2", "vehicle_armour_3", "defence_arms_1", "defence_arms_2", "defence_arms_3"],
		research = true, needs = "barracks", height = 2.6},
	"beacon": {name = "Beacon tower", desc = "Shows chests and orc buildings within 45, and slows Loot runners there by 40%. Villagers bring home +10% gold (up to 3 Beacon towers).", hp = 380, armor = 0, size = 3,
		sight = 14, gold = 90, wood = 30, time = 22.0, height = 3.6, scan = 45.0},
	"catapult": {name = "Catapult post", role = "defence", desc = "Lobs rocks at ground targets far away, but can't hit anything closer than 4. Needs a Barracks.", hp = 380, armor = 1, size = 2, sight = 11,
		gold = 110, wood = 45, time = 20.0, dmg = 42, range = 13.0, min_range = 4.0, rate = 3.2, splash = 2.0, proj = "mortar", needs = "barracks", height = 2.0},
	"wall": {name = "Wall", desc = "Keeps orcs out and opinions in. Drag to place a line. A piece can be made into a gate.", hp = 520, armor = 3, size = 2, sight = 4,
		gold = 15, wood = 10, time = 5.0, height = 1.9, wall = true},
	"gate": {name = "Gate", desc = "Opens for your side only. The orcs have to knock, and they knock with axes.", hp = 460, armor = 3, size = 2, sight = 5, height = 2.2, wall = true},
	"barricade": {name = "Barricade", wall = true, desc = "Planks, spite and a horn call. Falls over by itself after a while.", hp = 420, armor = 2, size = 2, sight = 5, height = 1.8},
	# --- enemy ---
	"great_hall": {name = "Great hall", role = "producer", desc = "Where the warlord eats, shouts and keeps his best chest. It is yours when the hall falls.", hp = 1500, armor = 2, size = 5, sight = 10, height = 3.4},
	"war_tent": {name = "War tent", role = "producer", desc = "Orcs walk out of it. Nobody has seen that many walk in.", hp = 650, armor = 1, size = 3, sight = 9, height = 1.8},
	"spike_tower": {name = "Spike tower", role = "defence", desc = "A tower of sharpened logs that throws more sharpened logs. Hits ground and air.", hp = 260, armor = 1, size = 2, sight = 10, dmg = 15, range = 7.5, rate = 1.4,
		proj = "acid", hits_air = true, height = 2.2},
	"loot_pile": {name = "Loot pile", desc = "Loot runners bring their chests here, and the orcs earn 25% more. Destroy it and they lose the last item they got. If they have none yet, you find a free chest.",
		hp = 600, armor = 1, size = 3, sight = 8, height = 2.2, income = 0.25},
	"hex_totem": {name = "Hex totem", desc = "Everything of the orcs within 10 takes 35% less damage. The Hex totem itself has no such luck, so kill it first.",
		hp = 480, armor = 0, size = 2, sight = 8, height = 3.4, veil = 10.0},
}

## What the Smithy researches, three levels each. A level is an entry like "crossbow_arms_2" in
## RESEARCH and goes through a building's queue the way a unit does. Order = order on the card.
const RESEARCH_LINES := {
	"crossbow_arms": {name = "Sharper Points", desc = "Crossbowmen and Footmen deal +15% damage.", gold = 125, wood = 50},
	"infantry_armour": {name = "Thicker Gambesons", desc = "Crossbowmen, Footmen, Friars and Wizards gain +1 armour and +8% health.", gold = 125, wood = 50},
	"wagon_arms": {name = "Bigger Cannonballs", desc = "Siege wagons deal +15% damage.", gold = 150, wood = 75},
	"owl_arms": {name = "Longer Lances", desc = "Owl knights deal +15% damage, fireworks too.", gold = 150, wood = 75},
	"vehicle_armour": {name = "Iron Shoeing", desc = "Siege wagons and Owl knights gain +1 armour and +8% health.", gold = 150, wood = 75},
	"defence_arms": {name = "Heavier Ammunition", desc = "Watchtowers and Catapult posts deal +15% damage and reach 0.5 further.", gold = 125, wood = 50},
}
const RESEARCH_TIME := [45.0, 75.0, 110.0]
static var RESEARCH := _research()


static func _research() -> Dictionary:
	var out := {}
	for line in RESEARCH_LINES:
		var l: Dictionary = RESEARCH_LINES[line]
		for i in 3:
			out["%s_%d" % [line, i + 1]] = {name = "%s %d" % [l.name, i + 1], desc = l.desc, line = line, level = i + 1,
				gold = l.gold * (i + 1), wood = l.wood * (i + 1), time = RESEARCH_TIME[i], supply = 0}
	return out


const ABILITIES := {
	"overdrive": {name = "Down in One", desc = "Spend 10 health on a strong drink: shoot 60% faster and move 35% faster for 6s.", cd = 11.0},
	"pulse": {name = "Blessing", desc = "Give nearby friends a 35-point shield for 7s. Heretics too, if they stand close. One Friar speaks it at a time.", cd = 18.0},
	"siege": {name = "Dig In the Wheels", desc = "Lock the Siege wagon in place: much longer range and bigger splash, but it can't move.", cd = 1.5},
	"barrage": {name = "Firework Barrage", desc = "Fire 6 rockets at enemies within 11. Not only for holidays.", cd = 14.0},
	"cold": {name = "Cold Snap", desc = "Winter comes early for the thickest crowd within 10: 3 times a Wizard's damage and 40% slower for 4s. One Wizard casts it at a time.", cd = 15.0},
	"rousing": {name = "One for the Road", desc = "Brannoc empties his mug and says something rude about orcs. Friends within 8 shoot and strike 60% faster and move 35% faster for 6s, and half a second longer with each level.", cd = 24.0},
	"volley": {name = "Everybody Duck", desc = "Wren looses a bolt that never misses at each of 6 enemies within 11, for 3 times her damage. One more with each level.", cd = 15.0},
	"storm": {name = "Chapter Nine", desc = "Quill reads aloud, and lightning strikes 5 crowds within 11 for 3 times his damage. He has never dared chapter ten.", cd = 20.0},
}

const TIER_NAMES := ["Common", "Uncommon", "Legendary"]
const TIER_COLORS := [Color("cfd8e3"), Color("6be58a"), Color("ff6a5a")]
const ENEMY_COLOR := Color("ff5fb8")

## One pool for both sides: whoever opens the chest has the item. "You" is the side that owns it.
## Items speak of roles, so that each works for the base and for the hive. roles: the ones to explain.
## grows: flat damage, multiplied by GROWTH as the stages get harder.
const ROLES := {
	"light": "Light: Crossbowmen, Footmen, Wren, Goblins, Orc raiders", "heavy": "Heavy: Siege wagons, Brannoc, Tuskers", "support": "Support: Friars, Wizards, Quill, Pot throwers, Shamans",
	"flyer": "Flyers: Owl knights, Vulture riders", "worker": "Workers: Villagers, Orc labourers", "defence": "Defences: Watchtowers, Catapult posts, Spike towers",
	"producer": "Producers: buildings that make units, such as Barracks and War tents",
}
const LIGHT := ["crossbow", "goblin"]    # each side's light unit
const GROWTH := [1.0, 1.4, 1.8, 2.3, 2.8, 2.8]
const ITEMS := {
	# --- common ---
	"hollow_rounds": {name = "Barbed Bolts", tier = 0, roles = ["light"], desc = "Light units deal +25% damage."},
	"plating": {name = "Cauldron Lids", tier = 0, roles = ["heavy"], desc = "Heavy units wear kitchenware: +28% health and +1 armour."},
	"servo_boots": {name = "Stolen Boots", tier = 0, desc = "Ground units move 12% faster. The last owner was slower."},
	"scope": {name = "Glass Eye", tier = 0, desc = "All units have a 12% chance to deal double damage. It sees weak spots, or claims to."},
	"dressing": {name = "Herbal Paste", tier = 0, desc = "All units regenerate 1.5 health per second. Don't lick it."},
	"turbine": {name = "Louder Bell", tier = 0, roles = ["producer"], desc = "Producers make units 18% faster. Nobody sleeps through it."},
	"gyro_mount": {name = "Greased Winch", tier = 0, roles = ["defence"], desc = "Defences fire 30% faster and gain +20% health."},
	"titan_picks": {name = "Bigger Buckets", tier = 0, roles = ["worker"], desc = "Workers carry +1 per trip."},
	"lucky_coin": {name = "Loose Purses", tier = 0, desc = "Kills pay 3 gold. The orcs never sewed their pockets shut."},
	"salvo": {name = "Rude Greeting", tier = 0, desc = "+60% damage to targets above 90% health."},
	"sticky": {name = "Tar and Powder", tier = 0, roles = ["light"], desc = "Attacks by light units have an 8% chance to leave a tarred powder keg on the target. It goes off after 1s for 240% of their damage."},
	"flash_fuel": {name = "Lamp Oil", tier = 0, grows = true, desc = "Kills set enemies within 2.5 of the body on fire: 8 damage a second for 3s, whatever their armour."},
	"dig_in": {name = "Packed Lunch", tier = 0, desc = "Units that stand still for 2s have a bite and heal 2.5% of their health per second."},
	"ablative": {name = "Straw Padding", tier = 0, desc = "Units get a shield worth 12% of their health. It comes back after 6s without a hit. The Walking Stronghold gets none: there isn't that much straw."},
	"rally_flag": {name = "Victory Banner", tier = 0, desc = "Finishing or destroying a building plants a banner for 20s. Friends within 8 move and attack 30% faster, and 15% more for every further one of these you have."},
	"two_for_one": {name = "Twins", tier = 0, roles = ["producer", "light"], desc = "Light units have a 12% chance to come out of a producer with their twin, free of charge."},
	"good_mortar": {name = "Good Mortar", tier = 0, desc = "Buildings and walls have +25% health and mend 2 of it a second. Somebody read the instructions."},
	# --- uncommon ---
	"arc_coil": {name = "Bottled Storm", tier = 1, roles = ["light"], desc = "Light units have a 22% chance to let out lightning that jumps to 3 more enemies."},
	"cluster": {name = "Splitting Stones", tier = 1, roles = ["heavy"], desc = "Attacks by heavy units scatter 2 smaller stones for 50% of their damage."},
	"rocket_pods": {name = "Spare Fireworks", tier = 1, roles = ["flyer"], desc = "Attacks by flyers have a 15% chance to launch a homing rocket for 300% of their damage."},
	"glands": {name = "Wide Ladles", tier = 1, roles = ["support"], desc = "Whatever support units dish out, heals or hot pots, splashes to others nearby."},
	"emitter": {name = "Lucky Charms", tier = 1, roles = ["support"], desc = "Every 6s, support units give the nearest friend in a fight a 25-point shield."},
	"capacitor": {name = "Quick Hands", tier = 1, desc = "Abilities recharge 20% faster. Units without one attack 8% faster."},
	"volatile": {name = "Explosive Porridge", tier = 1, grows = true, desc = "Killed enemies burst for 18 damage around them. Those that a burst kills don't burst. It was the porridge."},
	"leech": {name = "Thirsty Blades", tier = 1, desc = "Units heal for 9% of the damage they deal."},
	"barbed": {name = "Hedgehog Armour", tier = 1, roles = ["heavy"], grows = true, desc = "Heavy units and buildings that are hit throw spikes at up to 5 enemies within 6, for 12 damage each. Recharges in 2s."},
	"stasis": {name = "Sticky Mud", tier = 1, roles = ["defence"], desc = "Hits by defences slow units by 40% for 3s. The Walking Stronghold doesn't notice mud."},
	"marked": {name = "Wanted Poster", tier = 1, desc = "A target hit by 3 different kinds of units or defences within 5s takes 60% more damage from your side for 5s."},
	"veteran": {name = "War Stories", tier = 1, desc = "Every 10 kills by one kind of unit give that kind +2% health for the whole run, up to 40%. The stories grow faster."},
	"blood_rush": {name = "Red Mist", tier = 1, desc = "4 kills within 2s make friends within 8 attack twice as fast for 7s."},
	"shutters": {name = "Bolted Doors", tier = 1, desc = "A building that falls below 25% health can't be hurt for 8s, once a minute."},
	"guard_dog": {name = "Flat-Packed Tower", tier = 1, roles = ["defence"], desc = "Opening a chest unfolds a defence tower there that fights for 45s. Some pegs left over."},
	"old_medal": {name = "Old Medal", tier = 1, desc = "Heroes and champions have +30% health and damage. They polish it when they think nobody looks."},
	"cold_coffee": {name = "Cold Coffee", tier = 1, roles = ["support"], desc = "Attacks by support units slow what they hit by 40% for 2s. It was hot when they made it."},
	# --- legendary ---
	"broodcore": {name = "Two in a Coat", tier = 2, roles = ["heavy", "light"], desc = "Heavy units turn out to be 3 light units in a coat when they die."},
	"dead_switch": {name = "Parting Gifts", tier = 2, grows = true, desc = "Units that die throw 3 homing daggers at their killers, for 12 damage each."},
	"second_wind": {name = "Long Walk Home", tier = 2, desc = "Dead units have a 28% chance to turn up at your base, very annoyed."},
	"ghosts": {name = "Restless Ancestors", tier = 2, desc = "Enemies you kill have a 10% chance to rise as ghosts on your side for 30s. At most 16 at once: the afterlife has rules."},
	"explodes": {name = "Too Much Gunpowder", tier = 2, desc = "Every attack also explodes for 55% of its damage in a small area. Safety was discussed."},
	"dice": {name = "Loaded Dice", tier = 2, desc = "Every chance is rolled twice, and the better result counts."},
	"twin_barrels": {name = "Two Strings", tier = 2, roles = ["light", "defence"], desc = "Light units and defences also hit a second target with every attack."},
	"gyro_treads": {name = "Runaway Wheels", tier = 2, roles = ["heavy"], desc = "Heavy units attack what is in reach while they move, and move 30% faster. Siege wagons can roll with their wheels dug in, at half speed."},
	"orbital": {name = "Angry Weather", tier = 2, grows = true, desc = "Every 12s lightning hits an enemy in sight for 85 damage. A circle warns a second ahead, which is only polite."},
	"contagion": {name = "Showing Off", tier = 2, roles = ["light"], desc = "When a light unit kills something, friends within 5 attack 60% faster and move 35% faster for 4s."},
}

## What it costs to turn a piece of wall into a gate, on top of the wall. `gold` is not in the entry above,
## because a Villager can't build one directly.
const GATE := {gold = 40, wood = 20}

const CHESTS := {
	"small": {name = "Village Chest", model = "chest_small", cost = 60, odds = [0.8, 0.19, 0.01], color = Color("e8b878")},
	"large": {name = "Knight's Chest", model = "chest_large", cost = 150, odds = [0.0, 0.88, 0.12], color = Color("ffd070")},
	"legend": {name = "Royal Chest", model = "chest_legend", cost = 420, odds = [0.0, 0.0, 1.0], color = Color("ffb03a")},
}

# hearts, pits, spines, gatherers: how many Great halls, War tents, Spike towers and Orc labourers. wave: seconds between attacks. first: first attack.
# rate: hive growth per second. cap: size of the standing army, in unit cost. swell: added to cap every minute.
# late: units that only hatch after this many seconds.
# probe: seconds until a few Goblins test the base. opening, commit: share of the army in the first wave, and in the biggest.
# stand: unit cost that hatches around a Great hall below 85% health.
# extras: special hive buildings, "?" = one of them at random.
const STAGES := [
	{name = "Harrowfield", extras = ["loot_pile"], hearts = 1, pits = 2, spines = 6, gatherers = 3, first = 120.0, wave = 65.0, rate = 0.42, cap = 16, start = 8, swell = 6.0,
		probe = 72.0, opening = 0.2, commit = 0.52, stand = 36,
		mix = {goblin = 5, raider = 2, potter = 3, tusker = 2}, late = {raider = 90.0, tusker = 200.0},
		ground = [Color("6c4f41"), Color("7e5f4c"), Color("967859")], rock = Color("b8917a"),
		surface = {accent = 0.34, ripples = 1.0, crack = 0.28},
		rocks = ["mesa_a", "mesa_b", "rock_b"], props = ["scrub", "cactus", "stones"],
		sun = Color("ffe8d0"), sky = Color("7d6a66"), chests = [6, 2, 1]},
	{name = "Stillwater", extras = ["hex_totem", "?"], hearts = 2, pits = 4, spines = 6, gatherers = 4, first = 110.0, wave = 75.0, rate = 0.34, cap = 144, start = 112,
		mix = {goblin = 4, raider = 2, potter = 3, tusker = 1, shaman = 1},
		ground = [Color("525f6b"), Color("5f6f7c"), Color("8496a3")], rock = Color("d4e6f4"),
		surface = {accent = 0.36, accent_soft = 0.1, crack = 0.4, accent_shine = 0.3},
		rocks = ["ice_a", "rock_b", "ice_b"], props = ["snowdrift", "frost_grass", "ice_chip"],
		sun = Color("eaf2ff"), sky = Color("5f7690"), chests = [5, 2, 1]},
	{name = "Mirkmoor", extras = ["loot_pile", "hex_totem", "?"], hearts = 2, pits = 5, spines = 12, gatherers = 5, first = 80.0, wave = 66.0, rate = 0.5, cap = 162, start = 134, stand = 50,
		mix = {goblin = 4, raider = 2, potter = 3, tusker = 2, shaman = 1},
		ground = [Color("454f3f"), Color("525d48"), Color("35494a")], rock = Color("c2ccb4"),
		surface = {accent = 0.27, accent_soft = 0.03, accent_shine = 1.0, crack = 0.12, grain = 0.32},
		rocks = ["mossy_a", "mossy_b", "mossy_b"], props = ["fern", "mushrooms", "reeds"],
		sun = Color("f2ffe0"), sky = Color("4c6e66"), chests = [5, 2, 1]},
	{name = "Cinder Pass", extras = ["loot_pile", "hex_totem", "?"], hearts = 3, pits = 6, spines = 13, gatherers = 6, first = 65.0, wave = 60.0, rate = 0.6, cap = 158, start = 134, stand = 50,
		mix = {goblin = 3, raider = 2, potter = 3, tusker = 2, vulture = 2, shaman = 1},
		ground = [Color("4a4244"), Color("575052"), Color("675d5d")], rock = Color("a3969a"),
		surface = {accent = 0.24, crack = 0.5, crack_glow = Color("ff6a28")},
		rocks = ["basalt_a", "basalt_b", "rock_b"], props = ["ember", "stump", "slag"],
		sun = Color("ffdcc0"), sky = Color("70565a"), chests = [5, 3, 1]},
	{name = "Tuskhold", extras = ["loot_pile", "hex_totem", "?", "?"], hearts = 3, pits = 7, spines = 17, gatherers = 7, first = 65.0, wave = 56.0, rate = 0.64, cap = 160, start = 136, stand = 80,
		mix = {goblin = 3, raider = 3, potter = 3, tusker = 3, vulture = 2, shaman = 1.5},
		ground = [Color("4d4656"), Color("595164"), Color("675872")], rock = Color("b39bc8"),
		surface = {accent = 0.3, accent_soft = 0.03, crack = 0.35, crack_glow = Color("7a2a78"), grain = 0.16},
		rocks = ["growth", "ribs", "rock_b"], props = ["tendrils", "pods", "polyps"],
		sun = Color("f4e6ff"), sky = Color("66587c"), chests = [5, 3, 2]},
	{name = "The Walking Stronghold", boss = true, hearts = 0, pits = 0, spines = 0, gatherers = 0, first = 75.0, wave = 55.0, rate = 0.0, cap = 40, start = 0,
		mix = {goblin = 5, raider = 1, potter = 2, shaman = 1},
		ground = [Color("55403f"), Color("634b49"), Color("735751")], rock = Color("c48a90"),
		surface = {accent = 0.28, accent_soft = 0.03, crack = 0.4, crack_glow = Color("b83240"), grain = 0.16},
		rocks = ["fangs_a", "fangs_b", "rock_b"], props = ["tooth", "eyestalk", "scab"],
		sun = Color("ffe2dc"), sky = Color("74505a"), chests = [4, 2, 1]},
]

# lull: stretches the time before and between attacks
const DIFFICULTY := [
	{name = "Calm", hp = 0.8, dmg = 0.55, growth = 0.65, lull = 1.25},
	{name = "Standard", hp = 1.0, dmg = 1.0, growth = 1.0, lull = 1.0},
	{name = "Brutal", hp = 1.15, dmg = 1.12, growth = 1.2, lull = 1.0},
]

## So many seconds to finish another Keep after the last one has fallen.
const KEEP_GRACE := 60.0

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
