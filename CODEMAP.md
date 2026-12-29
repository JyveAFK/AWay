# Code map: The Way (the Way addon)

Where things are. How to run it and what the settings do: [README.md](README.md). The idea, Jyve's
decisions and working rules, and what comes next: [HANDOVER.md](HANDOVER.md).

## How it fits together

- The centre line runs along Z. The Way runs from its start towards +Z; angle 0 is the bottom. Where the line is in the
  scene changes (`WayWorld.get_centre()`, `way_centre` in the shaders): never take x = 0, y = 0 for granted.
- `WayWorld` (node) follows a target or the camera, picks ground cells by distance, has them built on
  worker threads, then shows, hides and caches them. It moves the world, along Z and in wide tubes
  sideways, to keep you near the scene's origin (`_shift_origin()`, `origin_shifted`).
- What is drawn is planned square by square (`_resolve()`, `_plan()`): `_cover` says which cell is drawn in each square. A big, bare cell
  is drawn only in the pieces where smaller ones are still missing (`_draw_pieces()`), so near land and its trees show early in a
  long countdown. Cells with trees are never cut. To see whether land is drawn somewhere, a cell's `visible` is not enough: see `tools/cover_check.gd`.
- `end_cap` on `WayWorld` off = endless both ways: numbers along the Way go below 0. The settings know it as `endless`. Use
  `first_along()` there and `get_first_along()` on the world, not 0, and `way_begins` in shaders for where light and water begin.
- `WayLight` and `WayEndCap` are children of `WayWorld`. They ask it for sizes in `_ready()`.
- `WayWater`, `WayTrees` and `WayTowns` are children too, and each can be left out. What the land needs to
  know about them (lakes, fields, town sites) is in `WaySettings`, because it shapes the ground.
- `WayCity` is the root of its own scene, `city/city.tscn`, placed under `WayWorld`. It sits on the centre line
  and asks the world to dim the line there (`set_line_gap()`).
- `WayClouds` is a child of `WayWorld` too. It rolls one flat, repeating block of cloud into a shell round the
  centre line. Its image holds the clouds on this side of the line and those beyond it apart, so the line and
  the city can stand between them. It has to be drawn after the water and before the line (render priorities).
- Trees belong to ground cells: the builders place them, `WayTrees` draws them. Buildings belong to town
  sites, which `WayTowns` loads by itself.
- Light and haze are worked out in the shaders. `WayWorld.push_look()` sends the values to every
  material given to `WayWorld.add_material()`.
- `WayPhysics`, also a child, pulls every RigidBody3D in the scene outwards and makes the ground solid near
  them and near characters, with the trees and buildings on it. It switches off Godot's own gravity. Ask
  `way.physics.gravity_at()` for the pull and `up_at()` for which way is up: both know about the city.
- The city has its own gravity (`WayCity.gravity_share()`, `down_at()`): along the Way towards its plinths from both ends, or towards a hub for
  a city model that has no ends (`has_ends()`). `WayPhysics` makes it solid, keeps that
  where the city is, and carries along what is in it. Each physics frame: city, `WayPhysics`, then the bodies.
- `WaySound`, also a child, works out each frame how loud the wind, the hum and the water are where the camera is.
  Flying things tell it their airspeed through the group `way_flyer`.
- Your own models come through the ModelOverride addon, by id. `WayTowns`, `WayTrees`, `WayEndCap`, `demo/glider.gd` and the
  ModelSlot in `city/city.tscn` each ask for theirs at the start, before their own slots and placeholders. `WayModels`
  joins them into single meshes for the MultiMeshes and puts their textures in the Way's shader. The ids are in `way_models.gd` and
  `model_placeholders.cfg` (for the Models dock); keep the two in step.
- `WayLoadingScreen` sits beside the world, not under it. It asks the world, trees, towns and end cap how far they
  are (`get_load_progress()`, `is_loading()`), and until they are done it pauses the game and switches 3D off. Then it
  shows one kind of thing at a time behind its cover, so that shaders compile a few at a time. In Compatibility it first draws a tiny one of
  everything (`_add_stand_ins()`), so that no shader is left to compile in play, and waits for steady frames.
- The project opens on `demo/title.tscn`, which is small. Start puts up the loading screen (`standby`), loads
  `demo/demo.tscn`, sets the choices on it and calls `begin()`.
- `WayOptions` (static) keeps the options and saves them. `WayOptionsPage` changes them, on the title page and in the Escape
  menu. `demo/game_menu.gd` puts them to use on the Way, `title.gd` the detail, before the Way is in the scene.
- Wide tubes: `WayWorld.get_look_scale()` is how much further you see than at 10 km (`haze_scaling`), and
  `WaySettings.get_extra_levels()` how much bigger the biggest cells are, so that this takes few more cells. Use
  `get_view_distance()` and `get_levels()`, not the settings `view_distance` and `max_lod`.
- The Ringworld (`demo/ring.tscn`) is `WayRing`, a `WayWorld` that is very wide and cut very short: you go round it, and along
  (Z) is from edge to edge, 0 in the middle. It overrides which big cells there are (`_find_roots()`), the edges (`keep_off_start()`),
  the limit to how high you get (`get_ceiling()`, `ease_move()`) and the haze, and adds the far arch: the big cells once more with few points,
  hidden where the real land is, and painted from one picture of the whole ring (`_paint_arch()`). In the shaders,
  `ring_half` above 0 means a ring. So far round, metres are too coarse for the ground's textures and fields, so each cell counts from
  near itself (`WaySettings.around_start()`, `around_from` in the shaders). For the same reason clouds count from the camera's angle
  (`cloud_from`), and places of trees, buildings and solid ground are kept in 64-bit floats, not in a Vector2.
- The Ringworld uses the same `WayTrees`, `WayTowns`, `WayPhysics`, `WayClouds`, `WaySound`, walker and glider as the Way. Only
  the far arch has no towns, and its clouds are painted on (`paint_far` on `WayClouds`).
- Halcyon, the wheel station (`demo/wheel.tscn`), is `WayWheel`, a `WayWorld` whose cells are pieces round the wheel, from wall to wall, that split in two: keys are
  (level, number round, 0). All of the wheel is always there. It overrides how pieces are chosen, built and shown, and keeps the queue, workers and cache. Heights are above
  the river banks; along (Z) is across the land, 0 in the river. It uses the Ringworld's air (`ring_half` above 0), which is right from outside too.
- A worker thread must never read a mesh back (`surface_get_arrays()`): that waits for the main thread, which may be waiting for the
  worker. The cell builder hands over its `arrays` for this.
- Gates between the worlds (off by default): `WayWorld` looks for a `WayGates` child before it makes the land, and gives `WaySettings` its `WayGatePlan`. A gate takes
  a town's site and is a `WayTown` with `is_gate`, so everything that keeps off towns keeps off gates. Only one world runs at a time: the view in a gate
  is a picture (`WayGateViews`), taken as you left that world, or a swirl if you have not come out of it. `WayGates` sends `entered`, `demo/gate_travel.gd` notes how you went through (`Trip`), puts up the tunnel (a `WayLoadingScreen` with a `tunnel` material) and `WayOpener` opens the other world.
  In Halcyon the first terrace makes room for a gate instead (`WayWheelProfile`, `get_gate_reach()`), beside the river, or on both sides for a large one astride it (`get_gate_across()`). The rings are solid bodies; the fly camera, which has no body, asks `WayGates.stop_move()`.
- The WorldEnvironment and the DirectionalLight3D belong to the scene. `WayLight` only turns the light.

## `addons/way/` (the addon)

| File | What it does | Connects to |
| --- | --- | --- |
| `way_world.gd` | The main node, and the biggest file. In order: settings, public queries, per frame and moving the world back, cell choice, cache, build order, `_resolve()` (what is shown), building (`_build_here()` in small steps, `CellJob`, where there are no threads, as on the web), materials and far haze. | Everything below |
| `way_frame.gd` | Which way is up, angles and points in the tube, round a centre line at 0, 0 or anywhere else. For scene positions use the functions of the same names on `WayWorld`. | Used by all |
| `way_settings.gd` | Width, cell size and the land recipe (`land_at()`), lakes, biomes (`moisture_at()`, `temperature_at()`, `settled_at()`, `forest_cover()`, `farm_cover()`), how much is forest (`forest_amount`), how large the regions are (`get_land_scale()`), snow or not, and town sites (`town_on()`). | Read by all |
| `way_cell_builder.gd` | Builds one curved cell as a mesh, with skirts, edge stitching and the shade under trees. Runs on worker threads, or in steps (`Job`) where there are none. `build()` runs the same steps in one go. | Settings, tree placer; vertex data read by `way_ground.gdshader` |
| `way_water.gd` | The lakes' one curved sheet. | World, `way_water.gdshader` |
| `way_trees.gd` | Tree settings and mesh slots, baking impostors or loading them from disk, fade distances, and giving cells their trees. | World, tree placer, `impostor/` |
| `way_tree_placer.gd` | Where trees grow, which kind, and how far each darkens the ground: all of a cell (`place()`) or some rows (`place_rows()`). Runs on worker threads. | Settings, fields |
| `way_tree_models.gd` | The built-in conifer, broadleaf and palm, and simple solid shapes for any tree. | Used by trees |
| `way_fields.gd` | The field pattern, for placing hedgerow trees. | Mirrors `way_fields.gdshaderinc`; keep in step |
| `way_towns.gd` | Loads, shows and drops the buildings near the camera. `_build_here()` where there are no threads. | World, town plan, prop set |
| `way_town_plan.gd` | Lays out one site's streets of buildings and farmsteads. Runs on worker threads, or in steps (`begin()`, `step()`) where there are none. | Settings, `way_town.gd` |
| `way_village_plan.gd` | Lays out a ringed village: plinths, streets, bridges, ramps, and which building goes where. The plinths and bridges are one mesh. Runs on worker threads, or in steps where there are none. | Called by the town plan; `addons/floating_city/`; solid through `way_solids.gd` |
| `way_town.gd` | Where one town is, its size, the way its streets run, and how many rings (0 = ordinary streets). | Made by settings |
| `way_prop_set.gd` | Slots for your own buildings. | Used by towns |
| `way_models.gd` | Your own models: finding them by id, joining each into one mesh, carrying its materials over. | ModelOverride, `way_model.gdshader`; used by towns, trees, city, end cap |
| `way_placeholders.gd` | The built-in buildings. | Used by the prop set |
| `way_city.gd` | The floating city's size, place, movement, gravity, gap in the line, and which triangles are solid. Gives what is under its `Buildings` node its size, light and haze. Also runs in the editor. | World, `city/city.tscn` |
| `way_city_towers.gd` | The giant city: long plinths round the centre line with towers on both ends, fine in front and coarse at the rear. One MultiMesh for each end, one mesh for plinths and bridges. Also runs in the editor. | Called by the city; `addons/floating_city/`, `way_city.gdshader` |
| `way_physics.gd` | Gravity, solid ground near moving things, the solid city and what it carries, and moving those back with the world. | World, city, ground tile, solids |
| `way_solids.gd` | The trees and buildings on a tile, as solid triangles. Runs on a worker thread. | Tree placer, town plan, `WayTreeModels.solid()`; used by the ground tile. A world of another shape has its own: `make_solids()` and `make_ground_tile()` |
| `way_ground_tile.gd` | One square of solid ground and what stands on it, matching the drawn cells. Built on a worker thread. | Settings; same points and triangles as `way_cell_builder.gd`, keep in step |
| `way_clouds.gd` | Clouds: settings, fitting the block round the tube, the two images that take turns, and the sheet that shows them. | World, light, `way_cloud_march.gdshader`, `way_clouds.gdshader` |
| `way_cloud_data.gd` | One baked block of cloud, and the settings for baking it. The built-in one is `clouds/way_clouds.res` (generated: don't edit). | Filled by the baker, read by the clouds |
| `way_cloud_baker.gd` | Makes a block: puffs, distances to cloud, noise. | Run by `tools/bake_clouds.gd` |
| `way_gates.gd` | The gates near the camera, their materials, which world each leads to, where they are in the scene, giving whatever has `way_gate.gdshader` the world's light and the rim colour (`_light_rims()`), making them solid, noticing that the camera or the glider goes through one, and telling a gate of your own what happens (`tell()`). | World, gate plan, gate model, `way_gate.gdshader`, `way_gate_view.gdshader`; heard by `demo/gate_travel.gd` |
| `way_gate_plan.gd` | Where each gate stands: level, dry ground near its home (`gate_home()` in the settings). Shared by all threads. | Settings |
| `way_gate_model.gd` | Makes the meshes of the built-in gate, and the disc in the opening. | Used by the gates, the built-in gate's scene and `tools/build_gate.gd` |
| `gate/way_gate_scene.gd` | On the built-in gate, `gate/way_gate.tscn`: scales it to the opening, bends the plinth of a large one with the land, and has the functions a gate can have, for Jyve to fill in. | Made by the gates; gate model |
| `way_gate_views.gd` | The pictures seen through the gates: taking one of the world you leave (`take()`), keeping it on disk with the gate it leads back to, and loading it. | World, clouds (`drawn_for`); used by the gates and `demo/gate_travel.gd` |
| `way_gate_settings.gd` | What `demo/gates.tres` holds: on or off, size, spacing, trip time, your own gate, solid or not, colours. | One file for all the worlds |
| `way_sound.gd` | Wind, centre line hum, lake water, the gates and the way through them: how loud, and from which side. | World (how near the light is, a wheel's river), settings (where the lakes are) |
| `way_sound_maker.gd` | Makes the built-in loops at the start, those for gates only if there are any. Runs on worker threads. | Used by the sound |
| `way_loading_screen.gd` | The picture, progress bar and what is being made, until the start is finished. Then it fades and removes itself. | World, trees, towns, end cap, clouds |
| `way_timings.gd` | The `[Timing]` lines in the browser console: each loading step from Start or a gate, then long frames and a summary. | Told by the loading screen, `demo/title.gd`, `demo/world_opener.gd`, `demo/gate_travel.gd` |
| `way_hash.gd` | Repeatable random numbers from a place. | Trees, towns, settings |
| `way_pacer.gd` | Holds `target_fps` by slowing the builders. Copied from NoisyTerrain. | Used by the world |
| `way_light.gd` | The glowing line, the glow's settings, and turning the scene's light. | World, `way_line.gdshader` |
| `way_end_cap.gd` | The end cap: its settings, showing it, telling the world where the opening is (`set_start()`), and the slots for your own cap or chamber. | World, cap builder, `way_rock.gdshader`, `way_cap_works.gdshader`, `way_chamber_light.gdshader` |
| `way_cap_builder.gd` | Makes the cap's rock, terraces, passage and buttresses. Runs on a worker thread. | Used by the end cap |

**`ring/`** (the Ringworld)

| File | What it does | Connects to |
| --- | --- | --- |
| `way_ring.gd` | The main node, in place of `way_world.gd`, which it extends: the land near you, the far arch, the edges and the air. | World, ring settings, cell builder |
| `way_ring_settings.gd` | `WaySettings` for a ring: the width of the land, cells that fit between its edges, and the ridge and walkway along the walls (`land_at()`, `settled_at()`, `plant_share()`). | Extends `way_settings.gd`; the walkway is painted by `way_ground.gdshader` |
| `way_ring_light.gd` | The one light in the middle, and turning the scene's light. | Ring, `way_ring_light.gdshader` |
| `way_ring_sky.gd` | The stars, on a ball round the camera. | Ring, `way_ring_sky.gdshader` |
| `way_ring_walls.gd` | The side walls, the clear roof and its ribs: one piece of eight ribs, shown many times round the ring. Tells the ring where they are (`set_shell()`). | Ring, `way_ring_wall.gdshader`, `way_ring_roof.gdshader`, `way_ring_roof_outside.gdshader` |
| `way_ring_water.gd` | The lakes near you: a piece of curved sheet that follows the camera. | Extends `way_water.gd` |

**`wheel/`** (Halcyon, the wheel station)

| File | What it does | Connects to |
| --- | --- | --- |
| `way_wheel.gd` | The main node, in place of `way_world.gd`, which it extends: choosing and showing pieces, sliding along what is solid (`ease_move()`), what stops the glider, the walker and thrown things (`stop_move()`, `stop_walk()`), where there is an up and air (`get_pull_share()`) and land (`has_ground()`), materials. | World, wheel settings, wheel builder, wheel shape |
| `way_wheel_settings.gd` | `WaySettings` for a wheel: how its size sets the land's width, the river, terraces, regions round the wheel, side walls, and noise that meets where the wheel closes. | Extends `way_settings.gd` |
| `way_wheel_profile.gd` | One cut across the land: river, terraces, steps, ramps. From TerrainTunnel's `tunnel_profile.gd`. | Wheel settings; used by the builder and for heights |
| `way_wheel_builder.gd` | Joins cuts into a piece's mesh: land, walls and water. Runs on worker threads, or in steps (`Job`) where there are none. | Profile; point data read by `way_wheel_ground`, `way_wheel_shell` |
| `way_wheel_shape.gd` | What is solid: outlines of hull, walls, roof, hatches, spokes and hub, for drawing them, and how far a point is from the nearest. | Filled in by the roof, hull and hub; used by the wheel |
| `way_wheel_mesh.gd` | Bars, beams and lines swept round the wheel, for the meshes of the roof, hull and hub. | Shape |
| `way_wheel_hull.gd` | The metal hull and its frames, shown many times round the wheel. | Wheel, shape, `way_wheel_hull` |
| `way_wheel_hub.gd` | The hub (rings, drums, struts) and the pairs of spokes. | Wheel, shape, `way_wheel_hull` |
| `way_wheel_roof.gd` | The ribs, the glass roof and its hatches, shown many times round the wheel. | Wheel, shape, `way_wheel_shell`, `way_ring_roof`, `way_ring_roof_outside` |
| `way_wheel_plan.gd` | What stands in one area of the land: houses, farms, bridges, and what is taken, for trees to stay off. Runs on worker threads; `find_plan()` in `way_wheel.gd` keeps them. | Profile, wheel settings; streets and rows shared with `way_wheel_ground` |
| `way_wheel_shapes.gd` | The built-in buildings and bridges, made from boxes, their ids for your own models, and the boxes that stand in for them far away. | Extends `way_placeholders.gd` |
| `way_wheel_homes.gd` | Draws the plans near the camera: for each area one MultiMesh for each shape, or one of boxes further away. | Wheel, plan, shapes, `way_models.gd`, `way_wheel_building` |
| `way_wheel_tree_placer.gd` | Where trees go in a piece. | Extends `way_tree_placer.gd`; used by `way_trees.gd` and the wheel; plan |
| `way_wheel_ground_tile.gd` | One square of solid ground: the strips that the builder draws, with the feet of the walls. | Extends `way_ground_tile.gd`; builder, profile |
| `way_wheel_solids.gd` | The trees, houses and bridges on such a square, as solid triangles. Runs on a worker thread. | Extends `way_solids.gd`; plan, homes, tree placer |
| `way_wheel_sky.gd` | Stars, nebula, sun and planet; or `low_orbit`: the planet right below, turning. `rebuild()` after changing it. | Extends `way_ring_sky.gd`, `way_wheel_sky.gdshader`, `way_planet_maps.gd` |
| `way_planet_maps.gd` | Draws the maps of land, clouds and detail of the planet in low orbit, once, then sends `finished`. | `way_planet_bake.gdshader` |

Its light at the hub is `ring/way_ring_light.gd`.

**`impostor/`** (distant trees, from NoisyTerrain): `way_impostor_baker.gd` renders a tree from many views,
`way_impostor.gd` is the result, `way_impostor_cache.gd` keeps it in `user://way_cache` for the next start (raise its
`VERSION` after changing how impostors are baked), `way_impostor.gdshaderinc` draws it, `way_impostor_normals*` and
`way_impostor_mips` (the smaller copies seen far away, averaged as light) are for the bake.

**`shaders/`**

- `way_colour.gdshaderinc`: colours turned into light and back, for the Compatibility renderer with `match_desktop_light` on. Put `source_light()` round every
  `source_color` uniform or texture, and `scene_colour()` round what goes into ALBEDO and EMISSION. Included by `way_light.gdshaderinc`.
- `way_light.gdshaderinc`: light from the centre line, haze, glow, straight out from the line (`way_out()`), the gap for the city, where the ground paints far lakes in Compatibility (`water_painted()`), and the round shadow below the glider (`WayWorld.set_blob_shadow()`). Included by all the others.
- `way_fields.gdshaderinc` (fields) and `way_tree_fade.gdshaderinc` (which trees show at a distance) are
  included by the ground too, so it paints what is too far away to be drawn.
- `way_tree` (models), `way_tree_far` (impostors), `way_tree_look.gdshaderinc` (what those two share).
- `way_model`, `way_model_two_sided` (your own models, with albedo, normal, roughness and emissive slots) and `way_model.gdshaderinc`
  (what those two share). `materials/way_building.tres` is a material with it, ready to fill in.
- `way_gate` (a gate's stone, metal and rim light), `way_gate_view` (the swirl or the other world in its opening), `way_tunnel` (the tunnel of light, drawn on the screen) and
  `way_gate_views.gdshaderinc` (reading the picture of that world, shared by the last two), `way_gate_swirl.gdshaderinc` (the swirl, also shared).
- `way_water`, `way_building`, `way_city` (the floating city, with lit windows).
- `way_cloud_march` (looks through the clouds, into a small image), `way_clouds` (puts that image in the scene,
  with the shadows), `way_cloud_layer.gdshaderinc` (where the clouds are and the image's layout, shared by both),
  `way_cloud_far.gdshaderinc` (clouds painted on far land and lakes, included by the ground and the water).
  `way_line` also reads the image, to hide the line behind cloud; keep its share of the width in step.
- `way_ground` (ground colours, edge stitching), `way_rock`, `way_cap_works` and
  `way_chamber_light` (end cap: rock, stonework, and the light at the end of its passage), `way_line` (the line),
  `way_far_end` (plain haze closing the view).
- `way_ring_sky` (stars and air) and `way_ring_light` (the light) of the Ringworld. Its air is `ring_air()` in `way_light.gdshaderinc`.
- `way_stars.gdshaderinc` (the stars), shared by the skies of the Ringworld and the wheel station.
- `way_planet.gdshaderinc` (the planet from a low orbit: horizon, land, sea, clouds, air), used by `way_wheel_sky`; `way_planet_bake` draws its maps.
- `way_wheel_ground` (the wheel station's river bed, terraces and steps), `way_wheel_shell` (its walls and ribs), `way_wheel_hull` (metal hull, spokes, hub), `way_wheel_building` (houses and bridges), `way_wheel_sky` (nebula, sun, planet), and
  `way_wheel_light.gdshaderinc` (light from the hub, and even lines). Its water is `way_water`, its glass the Ringworld's.
- `way_ring_wall` (the Ringworld's walls and ribs), `way_ring_roof` and `way_ring_roof_outside` (its roof from below, and from outside on the far side)
  with `way_ring_roof.gdshaderinc` (what those two share), `way_ring_shell.gdshaderinc` (what all of them share).

## `addons/floating_city/`

The planning part of [FloatingCity](https://github.com/JyveAFK/FloatingCity), copied unchanged: rings, maze, one block's shape, its street grid, and
texture coordinates. Its own code map explains them. Change them there and copy them again. Not copied: its spawner, buildings, hangars and streaming.

## `addons/model_override/`

Copied unchanged from [ModelOverride](https://github.com/JyveAFK/ModelOverride), which has its own code map. Change it there and copy it
again. It adds the Models dock to the editor.

## `city/`

- `city.tscn`: the city, to be worked on by itself. No tool replaces it. Everything seen is under `Buildings`,
  where `CityModel` is a ModelSlot holding `Towers`, the built-in city, with its settings.

## `demo/`

- The web build's settings (sound off, lighter, the desktop's light) are on `title.gd`, group "Web build". They go into `WayOptions.starting`, which a player's own choices win from.
- `auto_quality.gd` (`WayAutoQuality`): changes cloud quality, render scale and smooth edges in the web build, by the frame rate. `title.gd` sets up its steps, `game_menu.gd` puts one in each world.
- `title.tscn`, `title.gd`: the title page, which the project opens on. Name, the Way, the Ringworld or Halcyon, seed, size, what each has to turn on or off, Start, Options, About.
- `world_opener.gd` (`WayOpener`): opens a world behind a loading screen with the title page's choices. Used by the title page and the gates.
- `gate_travel.gd` (`WayGateTravel`): what happens when you go through a gate, and which gate leads back.
- `gate_compass.gd` (`WayGateCompass`): the strip with the nearest gates (M), in the HUD.
- `gates.tres`: the gates' settings.
- `game_menu.gd`: the Escape menu: pausing, options, about, back to the title page. A browser takes Escape to let go of the mouse, so that opens it too.
- `options_page.gd` (`WayOptionsPage`), `way_options.gd` (`WayOptions`): the options page, and what is kept (also which world, and the sizes of the tube and the wheel), with its defaults and the three levels of detail.
- `about_page.gd` (`WayAboutPage`): the About page, with the licenses of the Way, Godot and the parts inside Godot (those come from the engine). Opened by `title.gd` and `game_menu.gd`. Credit for anything made by others goes in its `CREDITS`; its `LICENSE` repeats the file of that name.
- `loading.tscn`: the loading screen and its settings, used by the title page and by `demo.tscn`.
- `demo.tscn` (the Way itself) and `way_settings.tres` were made by `tools/build_demo.gd`, which
  replaces both, losing any changes made in the editor.
- `ring.tscn` (the Ringworld) and `ring_settings.tres` were made by `tools/build_ring.gd`, which replaces both in the same way.
- `wheel.tscn` (Halcyon) and `wheel_settings.tres` were made by `tools/build_wheel.gd`, likewise.
- `fly_camera.gd`: flying, looking about, keeping the feet to the wall, and changing to walking and gliding.
- `walker.gd`: walking, jumping and swimming, on the land and in the city. It carries the fly camera, so there is only one camera.
- `glider.gd`: the hang glider: launching (from the city, your feet, or the air where there is no city), flying, landing and its chase view. Like the walker it carries the fly camera,
  which starts and stops it. Its feel comes from SolarPunkGlider. `glider_model.gd`: the built-in glider and pilot.
- `way_controls.gd` (`WayControls`, static): what moves you, from the keys, gamepads and the onscreen controls together. Flying, walking,
  gliding and autoplay all ask it. `touch_controls.gd`: the onscreen stick and buttons, and which kind of controls was used last.
- `autoplay.gd`: the flight that starts by itself when nobody touches anything, and stops when you move, walk or glide. Meanwhile it is
  `fly_camera.gd`'s `autopilot`. The path is `path_height()`.
- `ball_thrower.gd`: balls to try gravity with, and the gravity key. `hud.gd`: the debug read-out (F3), and K for the clouds.

## `tools/` (run with `godot --path . -s`; options are at the top of each file)

| File | Use |
| --- | --- |
| `build_demo.gd` | Remakes the demo scene and settings |
| `build_ring.gd` | Remakes the Ringworld's scene and settings |
| `build_wheel.gd` | Remakes Halcyon's scene and settings |
| `build_gate.gd` | Remakes the built-in gate's scene and meshes from `WayGateModel`, losing changes made to them in the editor |
| `wheel_test.gd` | Halcyon in all four sizes: land once all the way round, the end meeting the start, heights, up towards the hub, flying level round it, hull, walls, roof, spokes and hub being solid, the ways out, no up outside, houses on their terraces and clear of each other, bridges from bank to bank, one MultiMesh for each shape in an area, trees off the paths, clouds under the glass, and the title page. `--width=16` for one size |
| `speed_test.gd` | Not a test to pass: prints Halcyon's frame rate at every size on this machine, with the screen's limit off (needs a display). `--orbit`, `--roof`, `--width=32` |
| `wheel_life_test.gd` | On Halcyon: land, houses, bridges and trees solid where they are drawn, walking on terraces, up ramps, over bridges, in the river and against the walls, the glider's launch, flight, landing, glass, hatches and spokes, going outside, thrown balls, the touch buttons, sound. `--width=16` for another size, `--only=walk` for one part |
| `village_test.gd` | Ringed villages: on level ground, buildings clear of each other, the same every time, solid where drawn, and walking up ramps and over bridges |
| `stream_test.gd` | Holes, double draws, moving the world back, build time per cell |
| `small_steps_test.gd` | Land, towns and villages made in small steps, for where there are no threads, in the Way and on the Ringworld: the same as in one go, short steps, and flying over new land that way with none missing |
| `ring_test.gd` | The Ringworld: land everywhere once all the way round, cells meet, flying level round it, its walls, roof and slowing down near them, the ridge and walkway, moving the world, the lakes, and opening it from the title page |
| `ring_life_test.gd` | On the Ringworld: towns and trees off the ridge and solid where they are drawn, walking on the land and the walkway, the glider's launch, walls and roof, the touch buttons, clouds. `--only=walk` for one part |
| `tree_wait_test.gd` | Trees near you show early in the countdown over new land, in the Way and on the Ringworld, with no land missing or drawn twice meanwhile. `--width=90` for another size (takes over 2 minutes) |
| `tree_settings_test.gd` | Changing the tree settings while running, in all three worlds: no land missing or drawn twice, models as far as asked for, nothing kept from before. Also that trees thin out evenly |
| `cover_check.gd` | Not a test: finds land drawn twice or not at all, for the tests that need it |
| `seam_test.gd` | Cracks between cells, also while they are being built, and at the join where the tube meets itself |
| `land_test.gd` | Fields meet round the tube, trees and buildings stand on dry ground, shade under trees, the forest amount, snow, the size of regions, towns are level, lakes |
| `camera_test.gd` | Level flight round the tube, crossing the centre line |
| `autoplay_test.gd` | The flight by itself: when it starts, a smooth path that clears the land, water, trees and buildings, looking about, and only moving yourself ending it. `--width=90` for another size |
| `controls_test.gd` | The onscreen controls and gamepads, with made-up touches and sticks |
| `city_test.gd` | The city's size, its two ends on the same plinths, parking, moving, following the world as it moves back, and the gap in the line |
| `physics_test.gd` | Gravity, landing, weightlessness, walking, swimming, moving back with the world, walking evenly in 50 and 90 km tubes, and falling, swimming and moving with the world in the 90 km one |
| `open_start_test.gd` | Without the end cap: land, towns, trees, solid things, line and light go on behind the start |
| `cap_test.gd` | The end cap stops you, the opening lets you in, the passage ends, balls stay inside, your own cap and chamber |
| `solid_test.gd` | Buildings, trees and the city are solid where they are drawn; the city's gravity, walking there, being carried, leaving |
| `glider_test.gd` | Launching, gliding, diving, looping, crossing the centre line, landing, moving with the world along and sideways, the end cap's opening, the shadow. `--width=90` for another size |
| `cloud_test.gd` | Blocks fit tubes of any width at the height asked for, jumps through clear air stay clear, amount, spin, moving the world back |
| `cloud_image_test.gd` | Flies through cloud looking for broken pixels, which show as black patches with a glow (needs a display) |
| `sound_test.gd` | The loops, wind only while gliding, wind against speed, hum by the line, water by a lake, moving the world back |
| `impostor_cache_test.gd` | Baked impostors kept on disk: the same ones come back, changes bake again, damaged files are not used. Needs a display |
| `loading_test.gd` | The loading screen waits for everything, its progress never goes back, and it puts back what it changed; the title page's choices |
| `gate_test.gd` | Gates: nothing changes while they are off; level, dry, clear ground, also in Halcyon; rings that stop the camera, the glider and the walker, and plinths to walk on; going through and back between all three worlds, coming out as you went in, flying, walking or gliding. pictures that are kept, and gates that stay unknown. `--only=land`, `solid`, `own`, `views` or `trip` |
| `web_build_test.gd` | The web build's settings: off on the desktop by themselves, what On starts with, a player's choices winning, sounds only made once wanted, nothing left from preparing the shaders (that last with a display and `--rendering-method gl_compatibility`) |
| `auto_quality_test.gd` | The web build's automatic quality on made-up slow and fast machines, a player's choices winning, and its switch |
| `menu_test.gd` | The Escape menu pauses and goes on, every option reaches what it is for, saving, and going back to the title page and starting again |
| `about_test.gd` | The About page: every license is on it, opening and closing it from both menus, scrolling with keys and a gamepad, fitting the window |
| `models_test.gd` | Your own models take the place of each placeholder, at the right size, with their textures |
| `warning_check.gd` | Lists every warning Godot has about the scripts, integer division included, also in `addons/way`, where Godot hides them. Needs `-d`: the full command is at its top. Run it before every pull request |
| `bake_clouds.gd` | Bakes the built-in block of cloud, or one of your own |
| `screenshot.gd` | Demo shots (needs a display). `--width=90` for another size, `--open` without the end cap, `--clouds=2000` for their height, `--ring` for the Ringworld (`--roof` adds its roof), `--wheel` for Halcyon (also with `--width=4` to 32, `--roof`, and `--orbit` or `--orbit=400` for a low orbit, kilometres up, and `--over=120,18` for where over the planet) |

The twenty-eight tests fail with an exit code. Untick "Use my models" in the Models dock before running them: all but
`models_test.gd` expect the placeholders.

## Where to start for common jobs

- **Shape of the land:** `land_at()` in `way_settings.gd` (or a subclass).
- **Ground colours:** `way_ground.gdshader`. **Haze, glow, light:** `way_light.gdshaderinc`.
- **Holes, pop-in, build order:** `_select()`, `_resolve()`, `_plan()`, `_sort_queue()` in `way_world.gd`, then `stream_test.gd`
  and `tree_wait_test.gd`.
- **Cracks:** `way_cell_builder.gd`, `_update_edge_drops()` and `way_ground.gdshader`, then `seam_test.gd`.
- **What grows where:** `forest_cover()`, `farm_cover()` and `_find_town()` in `way_settings.gd`, then
  `way_tree_placer.gd` and `land_test.gd`.
- **Darker ground under trees:** settings in `way_trees.gd`, `_shade_ground()` in `way_cell_builder.gd` (stored in the
  ground's points, so no extra triangles), `tree_shade` in `way_ground.gdshader`.
- **Trees popping or thinning wrongly:** `_push_fades()` in `way_trees.gd` and `way_tree_fade.gdshaderinc`. **Changing trees while running:** `_apply_changes()` there and `replant()` in `way_world.gd`. Then `tree_settings_test.gd`.
- **Your own models look or fit wrong:** `way_models.gd` and `way_model.gdshaderinc`, then `models_test.gd`.
- **Town layout:** `way_town_plan.gd`; its streets are painted by `way_ground.gdshader`.
- **The city:** `city/city.tscn`, its looks and layout in `way_city_towers.gd`, then `way_city.gd` and `city_test.gd`. Its gravity: `gravity_share()` there, `_move_city()` in `way_physics.gd`, `solid_test.gd`.
- **Gravity, things falling through the land:** `way_physics.gd`, then `physics_test.gd`. **Walking:** `demo/walker.gd`.
- **The Ringworld:** its size in `way_ring_settings.gd`, its air in `ring_air()` in `way_light.gdshaderinc`, the far arch in `way_ring.gd`, walls and roof in `way_ring_walls.gd`, the ridge and walkway in `way_ring_settings.gd`, how near the walls you get in `_most_along()` and `ease_move()` in `way_ring.gd`, then `ring_test.gd`. What lives there is added by `tools/build_ring.gd`; then `ring_life_test.gd`.
- **Halcyon, the wheel station:** its sizes and terraces in `way_wheel_settings.gd` and `way_wheel_profile.gd`, its colours in `way_wheel_ground.gdshader` and `way_wheel_hull.gdshader`, the hull's outline in `set_hull()` and what is solid in `find_nearest()` in `way_wheel_shape.gd`, moving about in `ease_move()` in `way_wheel.gd`, what stands where in `way_wheel_plan.gd`, what the houses look like in `way_wheel_shapes.gd`, where trees go in `way_wheel_tree_placer.gd`, then `wheel_test.gd`. What is solid underfoot in `way_wheel_ground_tile.gd` and `way_wheel_solids.gd`, what stops you in `stop_move()` in `way_wheel.gd`, then `wheel_life_test.gd`.
- **The end cap:** its shape in `way_cap_builder.gd`; where it stops you in `keep_off_start()` in `way_world.gd`. Then
  `cap_test.gd`.
- **Walking through or bumping into the wrong things:** `way_solids.gd`, then `solid_test.gd`.
- **How the glider flies:** `_fly()` and `_drag()` in `demo/glider.gd`, then `glider_test.gd`.
- **A new option:** `DEFAULTS` in `demo/way_options.gd`, a row in `_ready()` in `options_page.gd`, and `_apply()` in `game_menu.gd`. Then `menu_test.gd`.
- **Keys, gamepads and touch:** moving in `demo/way_controls.gd`, other buttons where their keys are, the onscreen ones in `demo/touch_controls.gd`.
  Then `controls_test.gd`.
- **The flight at the start:** `demo/autoplay.gd`, then `autoplay_test.gd`.
- **Clouds:** the settings in `way_clouds.gd`; their shapes in `way_cloud_data.gd` and `way_cloud_baker.gd`, then
  bake; their light in `way_cloud_march.gdshader`. Turn on `show_steps` to see where the time goes. Then `cloud_test.gd`
  and `cloud_image_test.gd`.
- **Sound:** `way_sound.gd` for when and how loud, `way_sound_maker.gd` for what it sounds like, then `sound_test.gd`.
- **The loading screen:** `way_loading_screen.gd`; something new to wait for goes in `_measure()`. The title page: `demo/title.gd`. Then `loading_test.gd`.
  Its picture is also Godot's boot splash, in `project.godot`. Tools that use the demo scene take the `Loading` and `Autoplay` nodes out first.
- **Something new that should be lit and hazed like the land:** include `way_light.gdshaderinc` in its
  shader and pass its material to `WayWorld.add_material()`.
