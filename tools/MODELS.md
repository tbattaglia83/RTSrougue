# Sculpted models: the format the game reads
Every model is a set of files in `assets/look/`, named after its id in `scripts/db.gd`. `Models.make(id)` uses them when `<id>.glb` is there and falls back to the old `assets/models/<id>.glb` while it is not. Nothing has to be registered.

| File | What |
|---|---|
| `<id>.glb` | meshes `near` and `far` (same UVs), and one armature when something moves; one animation per clip, 30 frames a second. No materials. |
| `<id>_col.webp` | painted colour (sRGB); alpha = 1 - glow |
| `<id>_orm.jpg` | half size: red occlusion, green roughness, blue metal |
| `<id>_nrm.jpg` | half size: normal map |
| `<id>.json` | the clip table, optional; see below |

- Forward is -Z in Godot (+Y in the Blender file that is exported), feet or ground at y = 0, centre at x = z = 0.
- At most 31 bones, at most 3 weights a vertex. Bones may be flat (no parents). `Look` turns all clips into one texture, so skeletons never run in the game.
- Triangles: soldiers 6-8k near and 1.7k far, machines up to 14k and 3k, buildings 8-34k and 2-9k. Textures 1024, big buildings 2048.
- The converters leave big PNGs. Then `python tools/look_shrink.py` (makes the small files above, trims the .glb, writes the import settings; files done before stay as they are) and `--headless --import`. Commit no PNG of these: 320 MB became 80.

## Clips (all optional; a missing one is skipped)
`idle` and `walk` loop (flyers: `idle` is the wing beat). `attack`, `hit`, `death` play once and end where `idle` begins, except `death`, which ends on the ground. `work` loops: chopping, digging, or a building that is busy. `siege` plays once: a wagon planting its legs; `fire` is its shot from there.

## Clip table
```json
{
  "scale": 0.75,
  "loops": ["idle", "walk", "work"],
  "hit": {"attack": 0.46},
  "stride": 2.9,
  "turn": {"bones": ["head", "arm"], "at": [0, 0, 0]},
  "hide": {"gold": ["load_gold"], "wood": ["load_wood"]},
  "points": {"smoke": [0, 3.1, 0.4], "muzzle": [0, 1.2, -0.9]}
}
```
- `scale`: size in the game. Without it `scale` from db.gd counts, as for the old models.
- `loops`: default `idle`, `walk`, `work`.
- `hit`: seconds from the start of a clip to the moment the blow lands or the shot leaves. The game starts the clip that much early. Default: 45% of the clip.
- `stride`: metres a second at which the feet of `walk` stand still on the ground, before `scale`. Default 1.3.
- `turn`: bones that turn about the upright axis through `at` when the thing aims (towers, catapults).
- `head` (optional): bones that turn together when a man looks at the camera, for loose ears or a hat: `["head", "earL", "earR", "pan"]`. Default: only `head`.
- `hide`: groups of bones that the game hides and shows. A villager has `gold`, `wood`, `pick`, `axe`; things that throw have `rock`.
- `points`: places for smoke, fire and muzzles, in the model's own metres, Godot axes.

`tools/convert.py` writes all of this. The table is made from `info` in the model's entry, so a new model needs one function in `MODELS`.

## The human buildings (tools/town.py)

`blender -b -P tools/town.py -- keep cottage barracks siege_yard roost smithy beacon watchtower catapult scaffold clod ruin_big ruin_small`
(`GPU=1` and `QUICK=1` as in convert.py; one to three minutes each, because the detailed parts are joined before the bake).
Sculptures: `tools/sculpt/builds.py`, `air.py`, `hall.py`. Look at them with `tests/humanbase.tscn -- shots=C:/folder`.

- Every moving part is one stiff bone; flags have three bones, the beacon's flame four.
- `lean`: walls are pushed away from the camera with height, so that doors and fronts show. It only looks right
  with the door towards the camera (a few degrees either way are fine). Do not lean the node as well.
- `idle` and `work` loop, `attack` plays once. `hide` names the bones of what is thrown (`bolt`, `rock`): the clip
  already takes them away between the shot and the reloading.
- `scale` fits the footprint in db.gd. Flags, eaves and fences stick out a little.
- `scaffold`, `clod`, `ruin_big` and `ruin_small` say in `fits.size` which footprint they are made for: scale them by
  `size / fits.size`. The top of the clod is at y 0.

## The orcs
`tools/convert_orcs.py` makes them from the designs in `tools/orcs`, `tools/orc_anim.py` holds bones and clips, `tools/orc_paint.py` the brightness. Same files, same format. `-- rig goblin` makes only weights and clips again (seconds). More clips than the game plays today: goblin `hop`; tusker `charge`, `stomp`, `shout`, `fire` (its catapult); labourer `carry` (a hand on the sack) and `chop`; buildings `death` (they break and fall). Helper models: `runes_great_hall`, `runes_war_tent`, `runes_spike_tower`, `runes_loot_pile`, `runes_hex_totem` (rings of glowing stones that stay on the ground; same `scale` as their building), `orc_clod`.
Also: vulture `dive`; boss `charge`, `stomp`, `fire` (its crossbows), `roar`; drum `idle` is the drumming; chests `idle` and `open` (the lid; `scripts/chest.gd` plays it). `COMPARE=1` bakes one mesh with and without the short cuts and saves both, to see what they cost.
Pictures: `tests/look.tscn -- orcs=<folder>` and `-- clips=goblin,tusker to=<folder>`.

The Walking Stronghold (`scripts/boss_look.gd` plays it):
- clips `limp` (last third of its health) and `guard` (gates shut) besides the usual ones; `steps` in boss.json lists for each gait when and where a foot lands: [seconds, x, z].
- meshes `worn2_near/far` and `worn3_near/far` in boss.glb: the same model at 66% and 33% health, cut out of the whole one by `worn()`. `Soldier.wear("2")` puts one on.
- `boss_gate` are the hoardings round its platform, `boss_bolt` is one stake from its bows.
Chests: `hide_groups(["loot"])` empties an open one. Pictures of all this in the running game: `tests/orc_show.tscn` (add `--gpu-index 1` when the graphics card is busy).

## Who moves what in the game
- `scripts/look.gd` loads a model once (`Look.kit`) and makes nodes of it (`Look.Soldier`). `Look.clock` is the clock of all clips; it stops with the world.
- `scripts/unit_look.gd` picks the clip of a unit, `scripts/building_look.gd` that of a building. Both only read what guests know too. The host starts a clip early so that the blow lands on the beat; whoever is surprised joins the clip at the blow.
- `scripts/fx.gd` `_fallen`: the `death` clip, lying there, sinking and fading; buildings collapse into `ruin_big` or `ruin_small`.
- `shaders/troop.gdshader` is the normal material, `troop_part.gdshader` the one with holes (walls that grow, corpses that fade). A model without an armature gets one bone that never moves.
- Men turn their `head` bone towards the camera. Orcs (`Models.HIVE`) get a warm rim and a lighter shade.
- Helper models: `scaffold` (`fits`: size and height of the building it was made for), `clod`, `ruin_big`, `ruin_small`. Each is optional.
- Pictures of all this: `res://tests/live.tscn -- <folder> workers|base|build|battle|siege|fly [zoom] [hud]`.

## Baking
`blender --background --python tools/convert.py -- villager` takes one to four minutes on an idle machine. `QUICK=1` is rougher and faster, `GPU=1` uses the card, `REUSE=1` keeps the last bake and only makes clips, weights and the table again.
