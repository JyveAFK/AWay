# Handover: The Way

For a new Claude project starting this from nothing. Written 22 December 2026, before any code
exists. It holds what Jyve has decided, how Jyve likes to work, what we suggest, and which existing
code is worth reusing.

**Status, 23 December 2026: all four steps of the suggested order are built, with lakes added to step 2.
Rivers are saved for later. The city in `city/city.tscn` is made by the FloatingCity generator, 1 km across and parked by default: long plinths round the centre line, with a detailed city facing into the Way and a coarser one at the rear. See [CODEMAP.md](CODEMAP.md) for the code. Clouds round the tube, adapted from WebSDFCloud, were added on 23 December, then their `spin`, the rest of the tree impostor settings, the F3 read-out and a fix for
rainbow trees in Compatibility. Wind, a centre line hum and lake water sounds came next. Buildings, trees and
the city are solid, and the city has its own gravity towards its plinths. The end cap has an opening onto a passage
towards the earlier chambers, which are not built. The project opens on a title page, and a loading screen covers the start until it is all made. Your own models can replace the placeholders through the ModelOverride addon. Escape opens a menu, with the options page and the way back to the title page. The end cap can be left out for a Way that is endless both ways, regions grow with the width, and snow is off unless turned on. The title page also offers a Ringworld, in its own scene: land, far arch, light, stars, side walls with a ridge and walkway at their foot, a clear ribbed roof you can't fly out of, clouds, towns and trees, and you can walk and glide there. It has no city. The third world is Halcyon, a wheel station 4 to 32 km across of our own design, prompted by Jyve's wish for Elysium: so far its land, river, walls, glass roof, sky, metal hull, spokes, hub, houses, farms, bridges, trees, clouds, flying inside and outside, walking, gliding, sound, and a planet seen from low orbit as a choice (all 5 milestones; the web version builds land in small steps, and `tools/speed_test.gd` prints the frame rate of every size). Do not build anything more until Jyve says "build".**

## The idea

A Godot 4.8 project that recreates the Way from Greg Bear's novel *Eon* (1985): a dead straight,
hollow corridor with land all the way round the inside, lit from its centre line, and with a
floating city riding that line. You fly down it and see farmland, forest and towns curve up both
sides and meet overhead.

It grew out of [TerrainTunnel](https://github.com/JyveAFK/TerrainTunnel), a winding rock tunnel with a
river on its floor. The shape, gravity and lighting are different enough that Jyve gave it its own
repo, so the tunnel stays as it is.

Words used here:

- **Centre line**: the line down the middle that the city attaches to. Jyve calls this "the way";
  in the book it is the flaw.
- **Around** and **along**: the two directions on the ground, round the tube and down its length.
- **Up**: from the ground towards the centre line, so it differs everywhere around the tube.

## What Jyve has decided

| Subject | Decision |
| --- | --- |
| Width | 10 km across to start. It may need to be smaller or wider later, for the chambers that come before the Way, so keep it a setting. |
| Moving about | Flying first. Walking comes later, once the look is right. |
| Length | Endless, with an end cap where you start, which can be switched off for a Way endless both ways. |
| Land | A mix, using the existing biomes, farmland and cheap forests. |
| City | A placeholder for now. It is its own sub-scene, worked on separately and added to the main scene. It attaches to the centre line, with an option to move down the Way. |
| City buildings | Will come later from a building generator in another repo. **Jyve will find it and add it when ready**, so don't write one. |
| Gravity | There must be an option for gravity to push out towards the walls. |
| Light | Constant. No day and night. |
| Gates to other worlds | Off by default. They join all three worlds, flying, gliding or on foot, and are solid. A gate shows a swirl until you come out of it, then a picture of the world you left. They hum, and the trip has a sound. M shows a compass to the nearest ones. |
| Repo | This one, separate from TerrainTunnel. |

## How Jyve works

These are standing rules from the earlier project.

- **No building until Jyve says "build".** Add each idea to a pending list, then act on the whole
  list when told. An approved piece of work holds only what was approved; propose extras for the list.
- **Statically typed GDScript everywhere**: `var x: int`, typed parameters, returns and loop variables.
- **Godot 4.8.**
- **No GitHub Actions or other CI.** Jyve downloads the project and runs it. When you need to know
  something about their machine, supply a script that prints the values, and Jyve sends them back.
- **Work goes through pull requests**, and Jyve likes them merged to `main` so they can manage it.
  This is prototyping, so breaking things is fine.
- **Expose quality-versus-speed choices as settings**, rather than choosing for Jyve.
- **Provide slots for Jyve's own work**: materials, meshes and scenes, each with a built-in default.
- **The WorldEnvironment belongs to the scene.** Scripts must not create or change it. Jyve tunes the
  lighting themselves. No SDFGI.
- **Each repo has a `CODEMAP.md`** saying what each script does. `CLAUDE.md` says to read it first and
  to update it in any pull request that adds, moves, renames or repurposes a script. Add both here
  with the first build.

## Suggested design

Everything in this section is a suggestion. It comes from reading the code, and none of it has been tried.

### Ground

Take NoisyTerrain's streaming ground and roll it into a tube.

- **Each cell gets a turned node.** Place it at its middle angle, and bake the small curve inside the
  cell into the mesh on the worker thread. Plain materials and imported buildings then work without a
  special shader.
- **Read 3D noise on the tube's surface** instead of 2D noise on a plane:
  `(radius * cos(angle), radius * sin(angle), along)`. It meets itself with no seam, because it is one
  continuous surface.
- **Fit whole cells around the tube.** At 10 km the circumference is about 31.4 km, so 8 big cells of
  about 3,927 m fit (NoisyTerrain's default is 4,096 m). Work the cell size out from the width.
- **Keep hills low.** NoisyTerrain's defaults can reach about 2.7 km, over half the 5 km radius.
  Ground also gets narrower as it rises towards the centre.
- **Pass the radius in** rather than fixing it, so chambers of other widths stay possible.
- **Move the world back only along the length** as you fly. Nothing is ever more than 5 km from the
  centre line in the other two directions.

### Seeing a long way

There is no horizon and nothing to hide behind, so the far ground is the main speed risk. NoisyTerrain
draws about 20 km by default. From the centre line that leaves an empty disc about 28 degrees
across at the far end; 60 km would shrink it to about 10. Expect to need very cheap far rings
(coarse ground, colour only) and haze that blends into the light. Make both distances settings.

### Light

A Godot DirectionalLight3D shines one way everywhere, but here light comes from the centre line. A first try:

- A glowing tube mesh along the centre line.
- Ground and tree shaders that light each point from the direction of the centre line.
- One DirectionalLight3D pointing at the ground nearest the camera, for shadows and for ordinary
  materials close by. It turns as you move around the tube. It must not also light the ground that
  the shader already lights.

Shadows are the least certain part. The tube is also where the city sits, so leave a gap in
the glow or dim it around the city.

### Gravity and flying

Put "which way is up here" in one shared function, used by the camera, trees, buildings and later
walking. Godot's Area3D can pull towards a point but not away from a line, so physics bodies will need
their own outward force. The first fly camera needs the option to keep its feet towards the
nearest wall, with a calm hand-over near the centre line, where up flips.

### City

`city.tscn` with a placeholder built from simple shapes, plus a small script holding its position along
the Way, a speed (0 means parked) and an on/off setting for moving. The main scene only places it. It
must follow the world when the world moves back. Keep the buildings under one node, so the generator's
output can replace them.

### Suggested order

1. Curved ground, light tube, haze, end cap and fly camera. **Stop here for Jyve to judge the look.**
2. Farmland, forests, towns and biomes.
3. The city sub-scene, parked and then moving.
4. Gravity for physics objects, and walking.

## Code to reuse

Paths are from each repo's `main` on 22 December 2026. Read each repo's `CODEMAP.md` first. SolarPunkGlider
is private; the farm code needed from it is already copied into TerrainTunnel.

### [NoisyTerrain](https://github.com/JyveAFK/NoisyTerrain): the base for the ground

All in `addons/noise_terrain/`.

| Take | From | What has to change |
| --- | --- | --- |
| Streaming, detail levels, cache | `noise_terrain.gd`: `_select()`, `_visit()`, `_resolve()`, `_retire()`, `_trim_cache()` | Cell numbers around the tube must wrap, in neighbour lookups too (`_update_edge_drops()`). `_cell_distance()` must measure in 3D. No cells behind the end cap. |
| Cell building, hidden cracks | `_build()` in the same file | Bake the curve. Skirts drop away from the centre line. Bounding boxes must fit the curved cell. |
| Moving the world back | `_shift_origin()`, `origin_shifted` | Along the length, and sideways in wide tubes. |
| Holding a steady frame rate | `noise_terrain_pacer.gd` | Nothing. |
| The land recipe | `noise_terrain_settings.gd` | 3D noise, lower hills. Keep `thread_copy()`: sharing one settings object between threads is much slower. |
| Cheap forests | Tree part of `_build()`, `impostor/`, `shaders/tree*` | Tree positions, their hashes and "up" must follow the tube. `tree_metric()` in `tree_fade.gdshaderinc` measures flat distance. |
| Ground and water look | `shaders/terrain.gdshader`, `shaders/water.gdshader` | Both use world x, z and y for texture, height and slope. Water becomes a curved sheet at one distance from the centre line. |

The assumption that y is up runs through the shaders, not only the scripts. Search for `.y`, `.xz` and
`vec3(0.0, 1.0, 0.0)`. The clouds are a flat layer, so leave them out at first.

Useful tests to adapt: `tools/stream_test.gd` (holes, double drawing), `seam_test.gd` (cracks) and
`cache_test.gd`. Add one for the join where the tube meets itself.

### [TerrainTunnel](https://github.com/JyveAFK/TerrainTunnel): biomes, farms and buildings

All in `addons/mega_tunnel/`.

- **Farmland:** `tunnel_fields.gd` and `shaders/tunnel_fields.gdshaderinc`. Better here than the
  SolarPunkGlider original, because it already works in metres across and along, with no fixed map.
  Make a whole number of field columns fit around the tube and wrap their numbers. The two files must
  stay in step. Fields are sized for a tunnel (58 m wide), so they will probably need to be bigger.
- **Biomes:** `_set_zones()` in `tunnel_network.gd` and `biome_weights()` in `tunnel_edge.gd`:
  residential, industrial, park, bare rock, farmland and pools. They change along the length only and
  need a known length, so an endless version must work out any stretch by itself. Vary them around the
  tube as well.
- **Buildings and props:** `placeholders/` has the town, farm and industry models. `tunnel_prop_set.gd`
  is the pattern for slots that take Jyve's own meshes. `tunnel_props.gd` shows how to place props in
  MultiMesh tiles on worker threads; its layouts follow the river terraces, so those need rewriting.
- **End cap:** `end_wall_scene` in `tunnel_world.gd` shows a slot where Jyve's own scene replaces the
  wall. That would suit a cap that later opens onto the earlier chambers.

Don't take its distance-field code (`tunnel_field.gd`, `tunnel_mesher.gd`). It was too slow for the
main tunnel, and a straight tube has no need of it.

### [SolarPunkGlider](https://github.com/JyveAFK/SolarPunkGlider): optional

- `game/farm/farm_buildings.gd`: farmstead and hamlet layouts.
- `game/glider/glider.gd`: a full flight model, if Jyve wants more than a fly camera. It assumes one fixed "up".

### [downhillsurf](https://github.com/JyveAFK/downhillsurf): optional

- `game/placeholders.gd`: the original town models. TerrainTunnel already has a copy.
- `addons/model_override/`: swaps placeholders for finished models by id. It may suit the city.

### Lessons already paid for

- Prop shadows were most of the triangles drawn in the tunnel. Make them a setting, off by default.
- A MultiMesh's draw distance is measured from its middle, so wide tiles make nearby props vanish.
  Keep tiles small for things only drawn close up.
- Build merged far ground directly, not as small pieces joined afterwards.
- Never use a hard `if` on height in the land recipe. It makes a cliff along that line, so fade instead.
- Give each addon's global classes one prefix (`Way`, say), so addons can share a project.
- Measure speed with `--disable-vsync`, or the screen's refresh rate hides the real figure. The first
  run is slower while shaders compile.

## Still open

Ask Jyve when each one matters. The suggestion is what to assume until then.

1. **How big is the city, and how fast does it move?** Answered: both are settings, 1 km and parked to start.
2. **With the gravity option off, what happens?** Answered: weightless.
3. **Does gravity fade near the centre line?** Answered: yes, over 1500 m, as a setting.
4. **What does the end cap look like?** Answered: rock, with a terraced opening round the centre line and slots
   for Jyve's own cap and chamber.
5. **Rivers and lakes?** Suggest lakes first; the tunnel's river code does not fit here.
6. **How far should you see?** Decide by eye and by frame rate in the first build.

Waiting on Jyve: the building generator repo.

## Starting the new project

1. Create the Claude project and add these repos: AWay, NoisyTerrain and TerrainTunnel. Add
   SolarPunkGlider and downhillsurf only if the optional parts are wanted.
2. Paste this as the first message:

> Read HANDOVER.md in the AWay repo and follow its working rules. Save the rules and decisions to
> project memory. Then give me a short build list for step 1 of the suggested order. Don't build until
> I say "build".
