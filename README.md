# The Way

An endless straight tube with land all round the inside, lit from its centre line, after the Way in
Greg Bear's *Eon*. Godot 4.8, Forward+.

Open the project and press Play.

| Key | Does |
| --- | --- |
| Right mouse button, or Tab | Look around |
| W A S D, Q E | Fly, down and up |
| Shift, mouse wheel | Go 8 times faster, change speed |
| G | Feet to the wall on or off |
| Z C | Roll (it levels itself again while feet to the wall is on) |

## Settings worth trying

| Where | Setting | What it does |
| --- | --- | --- |
| `Way` > settings | `width` | Metres across the tube |
| | `max_height`, `detail_height`, `height_limit` | How tall the hills are |
| `Way` | `view_distance` | How far you see. The main speed setting, with `lod_distance` |
| | `haze_distance`, `haze_curve`, `haze_color` | How soon the haze takes over, and its colour |
| | `lod_distance`, `cell_resolution` | How detailed the ground is |
| | `ground_material` | Your own ground material |
| `Way/Light` | `line_radius`, `line_brightness`, `glow_strength` | The line and the glow round it |
| `Way/EndCap` | `cap_scene` | Your own scene instead of the rock wall |
| `Sun` | colour, energy | How brightly the land is lit, all the way round |
| `WorldEnvironment` | ambient light, tonemap, glow | Yours: no script touches it |

The rock wall's `cap_scene` is placed on the centre line at the very start with +Z pointing down the Way.
If its root has `fit_way(radius: float)`, that is called with the distance to the ground.

## Good to know

- The haze comes from the Way's own shaders, so ordinary materials do not get it. The Environment's
  fog also works, on top.
- The land is lit by the `Sun`'s colour and energy, but from the centre line. Ordinary materials get the
  light as it is, which is only right near the camera.
- Noise is read with 32-bit numbers, so the finest detail gets coarser after thousands of kilometres.
