# Handoff, 25 December 2026

The game runs from this commit, start to finish. Open the folder in Godot 4.8 and press play. `CLAUDE.md` explains the code, `README.md` the tools and builds.

## Done
- Full loop: dig gold, chop wood, build, train, fight, buy chests with gold, one pool of 41 items for both sides, research, 9 player buildings, Loot runners that buy chests for the orcs, 5 stages with lift-off and landing, then the Walking Stronghold.
- Theme, chosen by Tim on 24 December 2026: humans (the player) against orcs, with humour, everything our own design. Units, buildings, chests, finds and the boss are sculpted by scripts in Blender and baked into light models (`tools/MODELS.md`); scenery comes from `tools/build_models.py` and `tools/make_world.py`. There are no .blend files. Icons, ground and sounds have their own scripts in `tools/`.
- A choice between two lands after each stage, champions, things to find, the horn of command, ways to start (`scripts/choices.gd`).
- Interface, first-steps list, menu, pause, settings and end screens, landing and lift-off sequences, attack warnings, stage summary.
- Tests in `tests/`: `rules`, `input_test`, `boss_test`, `autoplay` (a bot that plays whole runs), `smoke`, `shot`, `tour` and `contact` (pictures).
- `tools/build.sh` makes Windows and Linux builds. There is no browser version: Tim decided against one on 24 December 2026.

## Releases
Push a version tag (`git tag -a v0.1.1 -m "..." && git push origin v0.1.1`) and GitHub builds the Windows zip and publishes it (`.github/workflows/release.yml`, about 2 minutes). Run all tests first. Co-op needs the same version on every PC, so copy the released file to the host's own folder too. Friends' link: https://github.com/tbattaglia83/RTSrougue/releases/latest

## Balance
Goal on Standard: the bot wins half to two thirds of runs, 5-9 minutes a stage.
- 25 December 2026, version 0.3.0: Standard 5 of 6 won (seeds 301-306). Lands 3 to 5 now fight back: they start with more orcs and gold, and orc patience ends after 10 minutes. They last 3 to 14 minutes for the bot, before that often 1 to 2. Fewer chests (about 45 to 60 items at the end), every item about half as strong again.
- 24 December 2026, evening, with calls for help and the smoother curve: Standard 10 of 16 won (seeds 151-166), stage 1 about 6:54, lost on stage 4 (3), stage 5 (1) and at the boss (2), no stall. Calm 7 of 8, Brutal 1 of 8. On Calm stages 3 to 5 are over in about 3 minutes. The joined version 0.2.0 the same night: 9 of 12 (seeds 201-212), no crash, a won run takes 24 to 31 minutes. `boss_test`'s scripted armies lose nearly always, because they have few items; whole runs usually beat the boss. Batches of 16 swing a lot (4 to 10 wins with similar numbers), so don't tune on one.
- What decides a run is the race for chests, not the size of the orc army: a fifth fewer orcs changed nothing while chests cost 2 gold for each old credit. `Run.CHEST_GOLD` (now 1.5) and `EnemyAI.MONEY_PER_GOLD` are the strong levers.
- Idle units within `World.HELP_R` (12) of a friend that is hit join in and go back afterwards, on both sides; hold position, workers and dug-in wagons stay. Orcs only go for an attacker one of them can see.
- Orcs out of patience also hit 8% harder every minute (`World.hit`), because helping each other let a base hold out for ever.
- Crash found: `AudioServer.set_bus_send()` while sounds play crashes Godot 4.8 (proven alone, 3 of 3). `sfx.gd` called it for every sound. Probably the cause of 3 crashes in 48 bot runs; none in the 56 runs after the fix.
- The hive plays under its own fog of war (`scripts/hive_memory.gd`): it scouts, leans its unit mix against the army it has seen and attacks the weakest place it knows. Tim wants it on the same footing as the player, so it is not told where the ship landed or where chests are: scouts search the map, and attacks wait until it has found something (at most 90 s, then the wave goes looking). It finds the base after 20 to 140 s (`tests/find_time.tscn -- <stage>`). The exception is the boss, which walks to your Keep.
- Decided by Tim: the enemy's timer starts over every stage. One that climbs over the whole run may come later.
- A mined-out stage used to freeze for ever. Two things stop that: a gold mine that has run dry still gives a trickle, and after 10 minutes on a stage the hive boils over (`EnemyAI.PATIENCE`, `rage()`). No freeze in 21 runs since.
- Still a guess: difficulty for three players (`DB.PER_FRIEND`), and anything a person would feel.
- Run: `godot --headless --fixed-fps 30 --path . res://tests/autoplay.tscn -- seed=11 diff=1 runs=8`

## Known problems
- Dense melees still overlap. `room` in `db.gd` is the distance to one's own side, `radius` to everyone.
- Gold pays for chests directly. That was not Tim's own pick; `Run.CHEST_GOLD` is the only number behind it.
- `assets/look` is about 95 MB. After making new models run `python tools/look_shrink.py`, and don't commit the big PNG files.
- The Windows .exe builds and starts on Tim's PC. Never checked: a person playing it, how it sounds, weaker graphics cards.

## Online co-op
3 players, one team, sharing one base, by join code through a Cloudflare relay. The relay is online since 24 December 2026 (`relay/README.md`), and three copies on one PC have played through it.
- `scripts/net/` is the connection, `scripts/coop.gd` joins it to the game. `node tests/net_test.mjs play` lets three copies play together over bad lines and compares them.
- A cut stops the game for everyone for up to a minute. Whoever left or crashed can join again with the same code and name and gets their seat back. If the host leaves, the game is over.
- Not tried: two homes, three people, a guest on a much slower PC, big fights over the network.
- Host decides everything: only the host runs the rules. A guest's `World` (`puppet = true`) glides, draws and plays events, nothing else.
- Every player order is plain data and goes through `World.command(player, cmd)`; the formats are at the top of `commands.gd`. The host checks each one as if a stranger had sent it. In a guest's world the same call only emits `ordered(cmd)`.
- `snapshot.gd` turns the game into bytes: `full()` when a stage starts or someone joins, `update()` several times a second. Measured with 270 entities: full about 4-7 KB, update 4 KB at most. `events.gd` holds the one-off effects.
- Maps come from stage + `World.map_seed`. Entities, resource nodes and chests have an `id` that is the same in every copy.
- Rules for three: everything is shared and anyone commands anything; the host lifts off at once, guests need more than half of all players; anyone may pause or resume for everyone.
- The relay takes 64 KB a message, and the free plan gives about 555 / (messages per second) hours of play a day, counting messages from everyone.

## The land
- `scripts/land.gd` (class Land, `world.land`) carves the map with the map's own dice: landmarks, river, roads, ridges, woods. Walkable ground is always at height 0; only shut cells rise or sink. SHAPES says what each stage gets.
- `scripts/land_look.gd` draws it (colours, trees and flowers per stage in LOOKS), `scripts/land_life.gd` adds weather, smoke, lamps and birds. These two never touch the rules.
- Models: `tools/make_world.py` in Blender (names as arguments, or all). Ground paint: `tools/make_land_tex.py`.
- For trees to chop: `LandLook.tree(stage, i)` names the model, `tree_stump` is left behind, the shader's `shake` shakes a tree.
- Shut land is raised: `_heights()` in land_look.gd gives the levels, `_cliffs()` the rock wall. Trees on level ground can be chopped, trees on high ground cannot. Heights and trees are limited by the ground behind them, so that they hide nobody.
- Trees in front of a seen unit or chest drop most leaves: `veil` (one byte per cell), filled by `_thin_out()` in land_life.gd, read by land_leaf.gdshader.
- Stillwater's lake is ice one can walk on (`land.ice`); its river is open water and shut.
- Speed of a fight on one stage: set PERF_STAGE=1 to 6 for `tests/perf.tscn -- fight`.
- Rock face: `tools/make_rock_wall.py` bakes sculpted blocks into rock_wall.png; `_wall()` in land_look.gd lays it along the edges, land_cliff.gdshader paints it. Leaves: `tools/make_leaf_tex.py`, drawn on cards by the trees.
- To draw less: stones and ruins of a square are melted into one mesh (`_melt`), what lies under unknown cloud is hidden (`_uncover` in land_life.gd), far grass is thinner (NEAR).
- Banners, lanterns and spikes beside the roads: `posts` in SHAPES. They keep off bridges and mines.
- Pictures of every place: `res://tests/land_shot.tscn -- <folder> <stage> <seed>`.
