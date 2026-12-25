ORC SIDE - moss green, clan red, bone. Forward = -Y, up = Z, feet (or ground) at z=0, 1 unit = same scale as humans/.

USE (Blender 5.2, script in this folder, after studio.reset()):
    from horde import *
    obs, info = raider((x,y,z), rot, 'rest', 1.0)      # rot in degrees about z, or a 3x3 matrix
Environment Q sets mesh fineness: 1 = full, 1.35 = what the pictures use, 2 = draft. Models are cached in cache/.
one.py renders one asset by itself: bash one.sh <function> <pose, or - for buildings> <pixels> <samples> <out> [yaw]

NAMES: every object is <asset>.<part>.<thing>. Join everything with the same <asset>.<part> to get one moving part.
Skin parts are closed bodies that overlap 3-9 cm inside their neighbour, so a joint can turn without a hole.
info gives the turning points in world space: neck, head, shoulder_l/r, elbow_l/r, grip_l/r, hip_l/r, knee_l/r, foot_l/r (l = the orc's own left = +X).
arm_* = upper arm, hand_* = forearm with hand, leg_* = whole leg. Turning point names are listed per asset. info keys fire* = where a warm light belongs, smoke = smoke source.
Hair is CURVES objects, everything else MESH (some with SOLIDIFY/SUBSURF modifiers). Fire and rune marks are emission materials.

UNITS, poses 'rest' (neutral, for rigging) and anything else, e.g. 'act' (one action pose)
raider      torso head arm_* hand_* leg_* weapon shield              act: charge, cleaver high
goblin      torso head arm_* hand_* leg_* weapon                     act: stabbing run with the giant fork
potter      torso head arm_* hand_* leg_* jar (in hand) rack         act: throwing. info jar
labourer    torso head arm_* hand_* leg_* sack pick                  act: pick overhead. info pick, sack
runner      torso head arm_* hand_* leg_* bag                        act: sprint. info bag
tusker      torso head jaw tail leg_fl fr bl br flank howdah catapult reins banner rider    act: stamping, driver roars
            info neck jaw tail leg_* catapult (axle) rider

BUILDINGS (pos, rot, '-', scale, on_clod=True, runes=True); z=0 is the ground
great_hall  body banner flag fire clod runes
war_tent    body banner fire clod runes
spike_tower body head (turns about info head) bolt (the loaded stake) banner clod runes
clod = the earth that tears loose, hangs below z=0. runes = ring of glowing runestones, stays on the ground. Set either to False to leave it out.

SECOND HALF: from horde2 import *  (also brings everything in horde). The boss: from boss import *  (brings everything).

UNITS
vulture     rest (gliding) | act (diving, wings high). Hangs to z=0.1, wings span about 5.5: lift it to flying height yourself.
            torso neck head jaw tail wing_l/r wingtip_l/r (child of wing) leg_l/r jar (burning load, can be dropped alone) reins
            rider rider_head rider_arm_* rider_hand_* weapon.  info: the turning point of each, jar, ember (warm light)
            wings flap about Y at info wing_l/r. rest is 9 degrees up, act is 40; tips 8 and 26
drum        rest (mallets on the skin) | act (mallets high). body (drum and sledge) gob (drummer's body and legs) head arm_* hand_* stick_l stick_r. info skin
tusker      extra pose 'fire': catapult arm thrown (58 degrees about X at info catapult), burning load in the air (object catapult.potfire)

BUILDINGS (same arguments as above)
loot_pile   body fire banner guard guard_head (goblin lounging on the gold) clod runes
hex_totem   body fire (green) ring (turns about Z at info ring) clod runes. info hexlight = where a green light belongs

CHESTS, poses 'closed' | 'open'. lid turns about X at info hinge (small 105, large 108, legend 104 degrees back). front = -Y
chest_small   body lid loot            1.1 wide
chest_large   body lid lock loot       2.0 wide. open: the padlock lies in front
chest_legend  body lid                 2.4 wide. open adds: loot glow (orb and light rays, no shadow), info glow = warm light

BOSS (boss.py)
boss        The Walking Stronghold, rest | act (front left leg up, roaring, turrets swung out, warlord pointing). About 9 wide, 17 long, 16 high with flag.
            torso head jaw tail; six legs: leg_fl fr ml mr bl br (thigh) and shin_* (child of leg_*); fort fire banner;
            turret_l/r (turn about Z) with stake_l/r (loaded stake, child of turret);
            warlord warlord_head warlord_arm_* warlord_hand_* warlord_weapon warlord_cape
            info: turning point of every part under its own name, mouth, door, smoke, flag, fire*.
            act only turns named parts about those points, so any other pose can be made the same way: rigid(objects, info[part], rotation)

PICTURES: pics/<asset>.png (rest), pics/<asset>_<pose>.png (other poses), ../orcs_all.png (lineup.py). DEV=CPU before one.sh or lineup.py renders without the graphics card.
