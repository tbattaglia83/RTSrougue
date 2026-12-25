# RTSRougue

A real-time strategy game crossed with a roguelike, for one to three players who share one castle online. Humans against orcs: build a castle, dig gold, chop wood, train an army and burn down the orc camp. Then your whole castle lifts off and lands on the next battlefield. There are five lands, each with a stronger camp, and then the Walking Stronghold.

Made with Godot 4.8. The art and icons are made by scripts in `tools/`. The sounds are too, mixed with free recordings by Kenney.

## How to play

- **Dig and chop.** Villagers walk into the gold mine, five at a time, and cut wood in the forests. Gold pays for units, buildings and chests; buildings and the better units need wood too. A tree that is used up falls and opens the ground.
- **Open chests.** Chests are scattered over the map. Each one gives an item for the rest of the run, and copies of an item add up. The orcs draw from the same items: hover over the icon at the top left to see what they have.
- **Put shields in front.** Footmen stop half of every shot from the front. Crossbowmen, Friars and Siege wagons belong behind them, and on attack-move they stay there.
- **Watch the orcs.** They earn gold too, and send Loot runners to buy the same chests. Kill a Loot runner to take its gold.
- **Look around.** The lands hold a travelling merchant, a hungry shrine, prisoners in cages, a broken catapult, a bandit camp and a lost treasure cart. Named champions lead the orcs.
- **Mind your hero.** It learns from the orcs that die around it and casts a spell with Q. If it falls, it comes back at the Keep.
- **Build walls.** A Villager, D, then drag. Click a piece to make it a gate, which opens for your side only.
- **Clear the stage.** Destroy every Great hall and War tent, take one of three items, choose which of two lands comes next, then press LIFT OFF. The run is saved at every landing. Buildings, units, resources and items come with you.
- **Don't lose your last Keep.** You then have 60 seconds to finish another one, or the run ends.

| Control | What it does |
| --- | --- |
| Left click, drag | Select. Double-click selects all of that type |
| Right click | Move, attack, mine, chop, repair, or open a chest |
| A, then click | Attack-move |
| Q W E R ... | The buttons at the bottom right |
| Arrows, screen edge, wheel | Move the camera, zoom |
| Tab / F2 / H / Space | Idle Villager / whole army / hero / go to base |
| Ctrl+1 to 9, then 1 to 9 | Save and recall a group |
| Shift | Queue orders |
| L | Lift off, when the stage is clear |
| P, - and + | Alone: stop time and still give orders / slower, faster |
| B / N | With friends: "Attack here" / "Help!" at the mouse |
| Esc / M | Pause / sound on or off |

## Open it in Godot

Install Godot 4.8 (the standard version), import `project.godot`, and press F5. The first import can take a minute.

## Build it

You need Python 3, and Godot 4.8 with its export templates (Editor > Manage Export Templates).

```
tools/build.sh                  # everything, into build/
tools/build.sh windows          # only one of: windows linux
GODOT=/path/to/godot tools/build.sh
```

| File | What it is |
| --- | --- |
| `build/RTSRougue-windows.zip` | Windows, 64-bit. Unzip and run `RTSRougue.exe`. It isn't signed, so Windows may warn about it |
| `build/RTSRougue-linux.zip` | Linux, 64-bit. Unzip and run `RTSRougue.x86_64` |

## Rebuild the art and sound

The results are already in `assets/`, so you only need this after changing a script. Run `godot --headless --import` afterwards.

```
python tools/build_models.py    # scenery and old models: needs Blender's bpy module (or: blender -b -P tools/build_models.py)
# units, buildings, chests and finds: see tools/MODELS.md; afterwards tools/look_shrink.py
python tools/make_ground.py     # ground texture: needs numpy and Pillow
python tools/make_font.py       # letters
blender --background --python tools/ui/icons.py   # icons
blender --background --python tools/ui/skin.py    # frames, buttons, bars
python tools/ui/finish.py       # finishes both
python tools/make_sfx.py        # sounds and music: needs numpy
```

`make_sfx.py` writes the music as a `.wav`, but the game plays `music.ogg`. Convert it with ffmpeg, then delete the `.wav`:

```
ffmpeg -y -i assets/sfx/music.wav -c:a libvorbis -q:a 1 assets/sfx/music.ogg && rm assets/sfx/music.wav
```

## Run the tests

```
godot --headless --fixed-fps 30 res://tests/rules.tscn       # the rules do what the item and unit texts say
godot --headless --fixed-fps 30 res://tests/autoplay.tscn    # a bot plays a whole run
godot --headless --fixed-fps 30 res://tests/boss_test.tscn   # a scripted player fights the boss
godot --headless --fixed-fps 30 res://tests/sync_test.tscn   # online co-op: a host and a guest that share only bytes
node tests/net_test.mjs                                      # online play on this PC; the top of the file says what it needs
```

`input_test`, `shot` and `contact` in `tests/` need a display; the top of each script says how to run it. All game numbers are in `scripts/db.gd`.

## Licences

The font Broadpen is made by a script. Letters it lacks come from Chakra Petch, under the SIL Open Font License: see `assets/fonts/ChakraPetch-OFL.txt`. The recordings by Kenney are CC0 (public domain): see `assets/sfx/CREDITS.txt`. Godot Engine is under the MIT licence.
