# Code map: The Way (the Way addon)

Where things are. How to run it and what the settings do: [README.md](README.md). The idea, Jyve's
decisions and working rules, and what comes next: [HANDOVER.md](HANDOVER.md).

## How it fits together

- The centre line is the scene's Z axis. The Way runs from its start towards +Z; angle 0 is the bottom.
- `WayWorld` (node) follows a target or the camera, picks ground cells by distance, has them built on
  worker threads, then shows, hides and caches them. It moves the world back along Z as you fly
  (`origin_shifted`).
- `WayLight` and `WayEndCap` are children of `WayWorld`. They ask it for sizes in `_ready()`.
- Light and haze are worked out in the shaders. `WayWorld.push_look()` sends the values to every
  material given to `WayWorld.add_material()`.
- The WorldEnvironment and the DirectionalLight3D belong to the scene. `WayLight` only turns the light.

## `addons/way/` (the addon)

| File | What it does | Connects to |
| --- | --- | --- |
| `way_world.gd` | The main node, and the biggest file. In order: settings, public queries, per frame and moving the world back, cell choice, cache, build order, `_resolve()` (what is shown), building, materials and far haze. | Everything below |
| `way_frame.gd` | Which way is up, angles and points in the tube. Anything that needs an "up" asks here. | Used by all |
| `way_settings.gd` | Width, cell size and the land recipe (`height_at()`, `moisture_at()`, `forest_cover()`). | Read by all |
| `way_cell_builder.gd` | Builds one curved cell as a mesh, with skirts and edge stitching. Runs on worker threads. | Settings; vertex data read by `way_ground.gdshader` |
| `way_pacer.gd` | Holds `target_fps` by slowing the builders. Copied from NoisyTerrain. | Used by the world |
| `way_light.gd` | The glowing line, the glow's settings, and turning the scene's light. | World, `way_line.gdshader` |
| `way_end_cap.gd` | The rock wall at the start, or your own scene instead. | World, `way_rock.gdshader` |

**`shaders/`**

- `way_light.gdshaderinc`: light from the centre line, haze and glow. Included by all the others.
- `way_ground` (ground colours, edge stitching), `way_rock` (end cap), `way_line` (the line),
  `way_far_end` (plain haze closing the view).

## `demo/`

- `demo.tscn` (the main scene) and `way_settings.tres` were made by `tools/build_demo.gd`, which
  replaces both, losing any changes made in the editor.
- `fly_camera.gd`: flying, and keeping the feet to the wall. `hud.gd`: the read-out.

## `tools/` (run with `godot --path . -s`; options are at the top of each file)

| File | Use |
| --- | --- |
| `build_demo.gd` | Remakes the demo scene and settings |
| `stream_test.gd` | Holes, double draws, moving the world back, build time per cell |
| `seam_test.gd` | Cracks between cells, and at the join where the tube meets itself |
| `camera_test.gd` | Level flight round the tube, crossing the centre line |
| `screenshot.gd` | Demo shots (needs a display) |

The three tests fail with an exit code.

## Where to start for common jobs

- **Shape of the land:** `height_at()` in `way_settings.gd` (or a subclass).
- **Ground colours:** `way_ground.gdshader`. **Haze, glow, light:** `way_light.gdshaderinc`.
- **Holes, pop-in, build order:** `_select()`, `_resolve()`, `_sort_queue()` in `way_world.gd`, then `stream_test.gd`.
- **Cracks:** `way_cell_builder.gd`, `_update_edge_drops()` and `way_ground.gdshader`, then `seam_test.gd`.
- **Something new that should be lit and hazed like the land:** include `way_light.gdshaderinc` in its
  shader and pass its material to `WayWorld.add_material()`.
