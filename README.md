# The Way

An endless straight tube with land all round the inside, lit from its centre line, after the Way in
Greg Bear's *Eon*. Godot 4.8, Forward+.

Open the project and press Play. On the title page, set the seed (another seed is another land) and the size (10,
30, 50 or 90 km across), and turn clouds, trees and the end cap on or off. The world and the size are remembered for next time. With the end cap off the Way goes on
for ever behind the start as well, with land, towns and all, so expect fewer frames per second there. Start brings up a loading screen, until everything around the start is made. What is off is never made,
so it loads faster. K can still turn the clouds on later. The Ringworld has the choices of clouds and trees too, but not of size or end cap.

Touch nothing for 5 seconds and the camera swoops down and flies along the Way by itself, 150 feet up, over the hills. Moving
yourself stops it there and you have the controls: a movement key (W A S D Q E), a gamepad's left stick, D-pad or triggers, the onscreen stick,
or starting to walk or glide. Looking about does not stop it, and the menu only pauses it. To see it again, start again.

Pick **Ringworld** under World on the title page for a ring about 1,000 km across instead: see [The Ringworld](#the-ringworld). Pick **Halcyon** for a
wheel-shaped space station 4 to 32 km across: see [Halcyon](#halcyon-the-wheel-station).

Escape pauses, with a menu to go on, change the options, see the licenses (About), or go back to the title page for another seed or size. It
still has the ones you used last, until you close the game.

To skip the title page, open `demo/demo.tscn` and run that scene (F6), `demo/ring.tscn` for the Ringworld, or `demo/wheel.tscn` for Halcyon.

| Key | Does |
| --- | --- |
| Escape | The menu: pause, options, about, back to the title page |
| Right mouse button, or Tab | Look around |
| W A S D, Q E | Fly, down and up |
| Shift, mouse wheel | Go 8 times faster, change speed |
| G | Feet to the wall on or off |
| K | Clouds: off, low, medium, high quality |
| M | The compass to the nearest gates, where [gates](#gates-between-the-worlds) are on |
| Z C | Roll (it levels itself again while feet to the wall is on) |
| F | Change between flying and walking, on the land or in the city |
| W A S D, Shift, Space | While walking: walk, run, jump |
| L | Glide: launch off the city (in the Ringworld: from where you are), or from your feet while walking |
| W S, A D, Q E | While gliding: nose down and up, bank, turn flat. F lets go and flies freely, L starts again |
| B | Throw a ball, to see gravity at work |
| H | Gravity on or off (off is weightless) |
| F3 | Show or hide the debug read-out: frame rate, position, streaming and the keys |

### Phones, tablets and gamepads

On a phone or tablet, also in its browser, there are onscreen controls. On a touch screen of any other kind they come up
when you touch it. Playing with a gamepad or the keys puts them away, and touching the screen brings them back.

| Onscreen | Does |
| --- | --- |
| Left side | A stick under your thumb: fly, walk, or steer the glider. Further is faster |
| Drag on the right side | Look around |
| Up, Down | Fly up and down |
| Fast, Run | On until you tap it again |
| Jump | Jump, while walking |
| Walk or Fly, Glide, Gates, Menu | As F, L, M and Escape |

| Gamepad, or a handheld's own sticks | Does |
| --- | --- |
| Left stick, D-pad | Fly, walk, or steer the glider |
| Right stick | Look around |
| Right and left trigger | Up and down. Gliding: turn flat to the right and left |
| Right shoulder button, or press the left stick | Fast, while held |
| A | Jump |
| Y, X | Walk or fly, glide |
| Back | The compass to the nearest gates |
| Start | The menu. In menus the D-pad moves, A presses and B goes back |

Lakes, farmland, forests, desert, small towns and ringed villages change both along the Way and around it. The first
run is slower while shaders compile, and spends a moment baking the distant trees, which are then kept for the next start.

## Gates between the worlds

Off to begin with. To turn them on, open `demo/demo.tscn`, `demo/ring.tscn` or `demo/wheel.tscn`, pick `Way/Gates`, open its `settings` and tick `enabled`. All the worlds share those
settings (`demo/gates.tres`), so once is enough.

Then stone rings, 30 m across, stand in clearings on level ground, with a swirl of light in the opening. Its colour tells where the gate leads: blue for the
Ringworld, gold for Halcyon, green for the Way. Fly, glide or walk in, and a tunnel of light takes you there. You come out of the gate there as you went into this one, just as fast, in the glider or on foot if that is how you went in. Going back brings you to the gate you
left from, and through it you see the world you came from as it was when you left. The rings are solid, and you can walk up onto their plinths.

| World | Where they are |
| --- | --- |
| The Way | About every 25 km, a little to one side, by turns to the Ringworld (the first, about 5.5 km from the start) and to Halcyon (the second, at about 30 km) |
| The Ringworld | In pairs 9 km apart, one to the Way and one to Halcyon. The first pair is near the start, then about every 100 km |
| Halcyon | Two, beside the river (astride it if you make them large): to the Way a little way on from the start, and to the Ringworld on the far side of the wheel |

Each world keeps the size it had when you left it. If you have not been there yet, it has the size last picked on the title page.

| Setting | What it does |
| --- | --- |
| `enabled` | Gates on or off |
| `opening` | Metres across the opening, 30 to begin with. The smallest Halcyon has room for 242 at most |
| `spacing` | About how far apart they are along the Way. On the Ringworld the pairs are four times this apart |
| `view_through` | Off: the swirl in every gate, and no pictures are taken |
| `picture_size` | How sharp the view through a gate is: 512, 1024 or 2048. Each gate near you that you have come out of takes 33 MB of graphics memory at 1024, and four times that at 2048 |
| `solid` | Off: you go through the rings and plinths |
| `trip_time` | The fewest seconds the tunnel lasts. It lasts longer if the world is not ready |
| `gate_scene` | Your own gate instead of the built-in one. Its meshes are made solid, unless it has bodies of its own |
| `way_color`, `ring_color`, `wheel_color` | The rim's colour, by where the gate leads |

### The compass

M shows a strip along the top with a marker for the nearest gate to each of the other worlds, in the colour of its rim, with the distance. It slides as you turn. An arrow at the
end of the strip says that the gate is behind or to the side, and one up or down that it is high above or far below you. A filled marker is a gate you have come out of, so it shows where it
leads; a hollow one is still unknown. In the Way it points straight at the gate, on the Ringworld and Halcyon along the land.

Untick `compass` on `Way/Gates` in a world's scene, and that world has none. This one is not shared.

### Your own gate

The built-in gate is a scene: `addons/way/gate/way_gate.tscn`, with a `Ring`, a `Plinth` and `Lights`. Open it and add your own animations, particles or lights, or change its parts,
and every gate has them. Its script has the functions below, empty, for you to fill in.

To replace it, put a scene of your own in `gate_scene` (a changed copy of the built-in one is a good start), or give the id `gate` in the Models dock a model. `gate_scene` goes first. In
your own scene the origin is the middle of the opening, Y is up, you go through along Z, and 1 unit is 1 metre. The ground is 14 m below the origin with an opening of 30 m. Leave the
opening empty: the view of the other world is drawn there. Your scene also takes the place of the plinth, so give it a floor.

| In a gate's scene | What it does |
| --- | --- |
| The material `addons/way/gate/way_gate.tres` | Gives a mesh the world's light and haze. Where its vertex alpha is 0 it glows in the colour of where the gate leads. A model from the dock gets the light and haze by itself; other materials in a scene stay as they are |
| The group `not_solid` | You go through the meshes in it, as through the built-in `Lights` |
| Physics bodies | If there are any, the meshes are not made solid. Otherwise they are, as they stand at the start: for parts that move, add bodies yourself |

Its animations and particles play. Turn on `local_coords` for particles, as the world is moved back now and then.

The script on its root can have any of these functions:

```gdscript
extends Node3D

## Metres across the opening. Called once, first.
func fit_gate(opening: float) -> void:
	scale = Vector3.ONE * opening / 30.0

## Where it leads (&"way", &"ring" or &"wheel"), and that world's rim colour. Called once.
func set_destination(world: StringName, color: Color) -> void:
	$Light.light_color = color

## Someone goes into this gate. The light closes round them in 0.7 seconds, and then this world is gone.
func going_in(ahead: bool) -> void:
	$Burst.restart()

## Someone comes out of this gate, as the light opens. ahead = towards its -Z.
func coming_out(ahead: bool) -> void:
	$AnimationPlayer.play("arrive")
```

### What you see through a gate

A gate is unknown, with only the swirl in it, until you come out of it. As you leave a world, the game takes a picture all round from the gate you go into, hidden by the tunnel of
light. The gate you come out of shows that picture from then on, and going back updates the one at the other end.

The pictures belong to the seed, sizes and other choices on the title page: with others, gates are unknown again. They are kept for next time in `way_gate_views` in the project's user data folder,
up to 100 MB, and you can delete them at any time. If you arrive so fast that the land around the gate is still being made, the picture waits for it, for 4 seconds at most.

## Options

The same page opens from the title page and from the Escape menu. Changes count at once and are kept for next time,
in `options.cfg` in the project's user data folder (in the browser, for a web build).

| Option | What it does |
| --- | --- |
| Sound | All of it on or off |
| Master, glider wind, hum and gates, water | How loud. 100% is what is set on `Way/Sound` |
| Look sensitivity | How far the view turns with the mouse, a finger or the right stick |
| Glider: W up, S down | The other way round from usual |
| Cloud quality | The same as K, without off |
| Cloud height | Metres from the ground to the bottom of the clouds, the same at every size. Low down, hilltops reach into them |
| Detail | How far you see, how fine the ground is far away, and how many trees there are. Medium is what is set in the scene. It counts from the next Start |
| Automatic quality | Only in the web build. Changes cloud quality, render scale and smooth edges to keep the frame rate up, except those you pick yourself. Switch it off and on again to hand them all back |
| Render scale | Draws the 3D view and the clouds with fewer pixels, and the menus as sharp as ever. Try it first if it runs slowly |
| Glider camera | How far behind the glider the camera is. Medium is what is set on `Glider` |
| Fullscreen | Not in a browser, which has its own |
| Autoplay flight | Whether it flies by itself when you touch nothing at the start |

An option you never touched leaves the scene as you set it up. Once you have, it wins over the inspector: delete
`options.cfg` to go back. The size you last picked on the title page is kept there too, and wins over `width`.

## Your own models

The placeholders can be swapped for your own models without touching the project, with the
[ModelOverride](https://github.com/JyveAFK/ModelOverride) addon. Your files go in `user_models/`, which Git ignores, and
nothing has to be set up in a scene. Name a file after its id and it is used: `user_models/scenes/town/cottage.glb`.
Or pick any file for an id in the **Models** dock, next to the Inspector, where you can also turn, scale and move it.

| Id | How to make it, in metres |
| --- | --- |
| `town/cottage`, `town/house`, `town/block`, `town/landmark` | Origin on the ground in the middle, front facing +Z. A plot is about 14 wide and 13 deep. Blocks are drawn 0.8 to 1.5 times as tall as you make them. Plots in ringed villages are tighter: cottage 10 x 10, house 15 x 10, block 15 x 15 |
| `farm/house`, `farm/barn`, `farm/silo`, `farm/shed` | The same, without the plot |
| `tree/conifer`, `tree/broadleaf`, `tree/palm` | Any size, as it is made to fit `tree_height`. One of each. Distant ones are baked from it |
| `wheel/villa`, `wheel/terrace`, `wheel/flats`, `wheel/tower`, `wheel/farmhouse`, `wheel/barn`, `wheel/greenhouse`, `wheel/pavilion` | Halcyon's. Like the towns', front facing the river. At most, along the front and back from it: villa 20 x 14, terrace 44 x 14, flats 44 x 16, tower 18 x 16, farmhouse 16 x 12, barn 24 x 12, greenhouse 26 x 9, pavilion 10 x 10. The ground can be up to 5 lower at a corner, so give them foundations |
| `wheel/bridge` | Halcyon's. Over the river along Z, its middle at the origin, the banks at 0. It is stretched to reach both banks, 45 to 360 apart, and the one that needs the least of it is used |
| `glider` | Faces -Z, origin under the pilot's feet |
| `city` | Origin in its middle on the centre line, Z down the Way. It is scaled to the city's `size` across, so to have it as you made it, set `size` to its width. Set `hub_radius` to match its hub |
| `end_cap` | Origin on the centre line at the very start, +Z down the Way. Make it for the 10 km Way, so the ground is 5000 from the middle; it is scaled for other widths. It replaces the opening and passage too |
| `gate` | A gate between the worlds, made for an opening 300 across: see [Your own gate](#your-own-gate). It is scaled for other openings unless it has `fit_gate()` |

- **Several of one building:** add `town/cottage_2`, `town/cottage_3` and so on, up to 9, and each plot picks one.
- **In Blender:** the front view is the front of a building. The glider has to face away from you, or be turned 180
  degrees in the dock.
- **Textures:** a model's own albedo, normal, roughness and emissive textures are carried into the Way's shader, so it gets
  the haze, the centre line's light and the glider's shadow. Metal and see-through materials are not: glass is
  drawn solid, and a texture's transparent parts are cut out. Trees take only the albedo. The glider keeps its materials.
- **One texture for all the buildings:** copy `addons/way/materials/way_building.tres` to
  `user_models/materials/building.tres`, open it and drop your textures into `albedo_texture`, `normal_texture`,
  `roughness_texture` and `emission_texture`. Only albedo is needed. `emission_strength` sets how brightly windows glow.
  Every town and farm surface without a texture of its own then uses it. This is also the fastest way to draw them.
- **A material for one model:** make a ShaderMaterial with `addons/way/shaders/way_model.gdshader`, and pick it for that id in the dock.
- **Speed:** each different building is one draw for each material in a town, however many there are, but each is drawn in
  full near you. Simpler versions for towns further away are made at the start (`model_lods` on `Way/Towns`). If detailed
  buildings make walking slow, set `solid_buildings` on `Way/Physics` to boxes.
- Buildings and trees are drawn as many copies of one mesh, so animations, particles and scripts in them are left out.
  They work in the city, end cap and glider.
- When you export a game with the placeholders, add `user_models/*` to the export's exclude filter. To have your models in it, leave that out.

## Settings worth trying

| Where | Setting | What it does |
| --- | --- | --- |
| `Way` > settings | `width` | Metres across the tube. The title page sets it too: its `sizes` are yours to change |
| | `max_height`, `detail_height`, `height_limit` | How tall the hills are |
| | `lakes`, `water_level`, `lake_scale`, `lake_curve` | Lakes on or off, how high the water is, how big and how common lakes are |
| | `land_scale` | Makes everything large bigger at once: plains and ranges of hills (`biome_scale`), lakes (`lake_scale`), wet and dry (`moisture_scale`), cold and hot (`temperature_scale`), farmed and wild (`settled_scale`). Hills stay as they are. 2 is twice as big |
| | `land_scaling` | How much bigger they get by themselves in wide tubes. 0.5 makes them 1.7, 2.2 and 3 times bigger at 30, 50 and 90 km, 0 not at all |
| | `moisture_scale`, `temperature_scale` | How big the wet, dry, cold and hot regions are, each by itself |
| | `snow` | Snow in the cold and on high ground. Off: cool grass and conifers in the cold, bare rock on high ground |
| | `forest_amount` | About how much of the land is forest, from 0 to 1. How close together the trees stand is `tree_grid` on `Way/Trees` |
| | `farmland`, `settled_share`, `settled_smoothing` | Farms on or off, how much land is farmed, how flat it is |
| | `field_width`, `field_length` | Size of the fields |
| | `towns`, `town_spacing`, `town_chance`, `town_radius` | Towns on or off, how many, how big |
| | `village_share`, `village_rings` | How many of the towns are ringed villages, from 0 to 1 (0.5 is half), and the fewest and most rings they have |
| | `village_gap`, `plinth_height` | Metres of ground between a village's plinths, and how high the plinths are |
| `Way` | `end_cap` | Off: no cap or passage, and the Way goes on for ever both ways. The title page sets it too |
| | `view_distance` | How far you see. The main speed setting, with `lod_distance` |
| | `haze_distance`, `haze_curve`, `haze_color` | How soon the haze takes over, and its colour |
| | `haze_scaling` | How much further you see in tubes wider than 10 km. 1 keeps the far side as clear as it is at 10 km, 0 keeps the haze the same in metres, and in between is hazier. It moves the haze, the end of the view, the softness of the glow and how far clouds are drawn |
| | `lod_distance`, `cell_resolution` | How detailed the ground is |
| | `ground_material` | Your own ground material |
| `Way/Light` | `line_radius`, `line_brightness`, `glow_strength` | The line and the glow round it |
| `Way/Water` | `clear_depth`, `ripples`, colours, `water_material` | Look of the water, or your own material |
| `Way/Trees` | `forests`, `hedgerows` | Trees on or off |
| | `tree_grid`, `tree_max_cell_size`, `tree_detail_boost`, `model_distance` | Quality against speed: how many trees, how far out they go, how far they stay dense, and how far they are full models |
| | `tree_draw` | Models close up and impostors further out, or only one of them |
| | `tree_variety`, `tree_grow_rate` | How much trees differ in colour (0 = hardly), and how much distant ones grow to make up for being fewer |
| | `ground_shade_strength`, `ground_shade_size`, `ground_shade_distance` | Darker ground under each tree: how dark (0 = off), how wide compared with its crown, and how far away it shows |
| | `impostors`, `impostor_views`, `impostor_tile_size` | Distant trees as flat cards baked from the models, from how many sides, and how sharp |
| | `impostor_layout`, `impostor_slices`, `impostor_triangles` | The shape of the cards: whole, cut to the outline, in bands or in triangles, and how many of those |
| | `impostor_collapse_empty`, `impostor_blend`, `impostor_normal_map` | Skip empty bands, blend between views, and light the cards leaf by leaf |
| | `cache_impostors` | Keep the baked cards on disk, in `user://way_cache`, so the next start is quicker. They are baked again by themselves when a tree or its settings change, and the folder is safe to delete. A tree with your own shader is baked at every start |
| | `conifer_mesh`, `broadleaf_mesh`, `palm_mesh` | Your own trees, 1 unit tall, if they should be in the project |
| `Way/Towns` | `prop_set` | Your own buildings, if they should be in the project: a `WayPropSet` with a list for each kind |
| | `plinth_material` | Your own stone for the villages' plinths and bridges, such as a copy of `addons/way/materials/way_building.tres` with your textures. Set its `vertex_colors` to 0 to lose the built-in colours |
| | `model_material`, `model_lods` | The material for your own models that have no texture, and simpler versions of them far away |
| | `draw_distance`, `farmsteads` | How far away buildings are drawn, and farms among the fields |
| `Way/Trees`, `Way/Towns` | `tree_shadows`, `building_shadows` | Off by default, as they are costly. The `Sun` needs shadows on too |
| `Way/Clouds` | `enabled`, `amount` | Clouds on or off, and how cloudy it is |
| | `quality`, `resolution_scale`, `draw_distance` | Quality against speed. `resolution_scale` matters most |
| | `cloud_height`, `cloud_scale`, `drift`, `spin` | How many metres up the clouds are, how big, how fast they drift along the Way, and how fast they turn round it. Use both and they corkscrew |
| | `thickness`, `erosion`, `brightness`, `fill_light`, `shadows` | The look, and how dark the land is under them |
| | `data` | Your own block of cloud, from `tools/bake_clouds.gd` |
| `Way/Sound` | `enabled`, `bus` | Sound on or off, and the audio bus it plays on |
| | `wind_db`, `hum_db`, `water_db`, `gate_db`, `trip_db` | How loud each one is |
| | `wind_only_gliding` | Off: wind when flying freely, walking and standing still as well |
| | `full_speed`, `fastest_speed` | Speed at which the wind is rushing, and at which it stops getting louder |
| | `breeze`, `breeze_height` | The wind you hear while still, on the ground and high up |
| | `hum_reach`, `water_reach`, `gate_reach` | How far from the centre line, the lakes and the gates you can hear them |
| | `wind_stream`, `hum_stream`, `water_stream`, `gate_stream`, `trip_stream` | Your own sounds. They have to loop |
| `Way/City` | `size` | Metres across the city, 1000 to start. All of it grows with this, towers too, so it always costs the same to draw |
| | `along` | How far along the Way it is |
| | `moving`, `speed` | Off is parked. A speed below 0 goes back towards the start |
| | `line_dimming`, `line_fade`, `line_gap_length` | How much the line is dimmed around the city (1 = a gap), how softly, and how long the gap is |
| | `gravity_strength`, `gravity_reach` | How hard the city pulls towards its plinths, and how far beside and past the towers that gives way to the Way's gravity |
| | `solid`, `hub_radius` | Whether the city is solid, and how big the hub you stand on is (only for a city of your own that has one) |
| `City/Buildings/CityModel/Towers` | `city_seed` | Another layout, in `city/city.tscn`. Lengths here are for a city 1000 m across |
| | `rings`, `plinth_length`, `hole_radius`, `plinth_width`, `gap` | The plinths: how many rings of them, how long, the hole for the centre line, how wide each is, and the space between |
| | `front_tower_width`, `rear_tower_width` | How fine the half facing into the Way and the half facing the end cap are. Half the width is four times the towers |
| | `front_height`, `rear_height`, `lowest`, `district_size` | How tall the towers are, how low the lowest, and how large the tall and low districts are |
| | `front_giants`, `rear_giants`, `giant_height` | The few that stand far above the rest: how many, and how many times as tall |
| `Way/Physics` | `gravity` | On pulls things out to the walls, or to the plinths in the city. Off is weightless |
| | `strength`, `fade_radius` | How hard it pulls, and how far from the centre line it starts to fade. It is nothing on the line |
| | `solid_ground`, `ground_reach` | Whether anything is solid at all, and how far around each thing the land is |
| | `solid_trees` | Off, trunks, or trunks and crowns. Trunks alone let things through the leaves; crowns cost more |
| | `solid_buildings` | Off, boxes or exact. Boxes are cheaper if your own meshes are very detailed |
| `Walker` | `walk_speed`, `run_boost`, `jump_speed`, `eye_height` | How you walk |
| | `step_height` | Kerbs and doorsteps up to this high don't stop you |
| | `drop_height` | Start walking from higher up than this and you drop from here instead |
| `HUD/Touch` | `show_controls` | The onscreen controls: auto, always or never |
| | `stick_size`, `button_size`, `opacity` | How big they are, as a share of the screen's shorter side, and how clearly they show |
| | `look_degrees` | How far dragging across the screen turns the view |
| `Autoplay` | `enabled`, `wait` | The flight at the start: on or off, and how many seconds without input before it begins |
| | `height`, `speed` | Metres above the ground and the water (46 is 150 feet), and metres per second. Faster also means it follows the smaller hills less closely |
| `Glider` | `trim_speed`, `max_speed`, `glide_ratio`, `stall_speed` | How fast it goes, hands off and in a dive, how far it glides, and how slow it can go |
| | `most_pull`, `max_bank_degrees`, `max_dive_degrees`, the `rate` settings | How tightly it turns, loops and dives, and how quickly it answers |
| | `launch_speed`, `launch_climb_degrees` | The push when you start from your feet, and how steeply |
| | `city_launch_speed`, `city_side_degrees`, `city_climb_degrees` | The same from beside the city, and how far out from it you head. `city_climb_degrees` is for a city of your own with a hub. Too little and its gravity pulls you back |
| | `invert_pitch` | W pulls up and S pushes down |
| | `shadow_darkness`, `shadow_size`, `shadow_height`, `shadow_spread` | The round shadow below you: how dark and how wide as you land, how low it starts to show, and how much wider it is up there |
| | `glider_scene`, `view_distance`, `bank_follow` | Your own glider, how far behind the camera is, and how much it leans |
| | `landing_view_degrees` | How far the view tilts down near the ground, to show your shadow and landing place |
| `Way/EndCap` | `opening_radius`, `passage_length` | How big the opening is, and how far back you can fly into it. A radius of 0 closes it |
| | `terraces`, `buttresses`, `rock_depth`, `rock_scale` | The shape of the stonework and the rock |
| | `chamber_scene` | Your own scene at the far end of the passage |
| | `cap_scene` | Your own scene instead of the whole cap |
| | `works_material`, `rock_material`, `chamber_light_material` | Your own materials |
| `Sun` | colour, energy | How brightly the land is lit, all the way round |
| `demo/loading.tscn` | `picture`, `background`, `bar_color` | Your own loading picture and colours |
| | `fade_time`, `settle_frames` | How long it takes to fade, and how many frames of the finished scene are drawn behind it first |
| `WorldEnvironment` | ambient light, tonemap, glow | Yours: no script touches it |

Most settings are read once, at the start: change them, then press Play. The `Physics` and `Walker` ones can be
changed while it runs, and so can the clouds' and the sound's, except where the inspector says otherwise. So can the trees'
`tree_max_cell_size`, `tree_draw`, `model_distance`, `tree_detail_boost`, `tree_grow_rate` and `tree_variety`. Deleting the `Water`,
`Trees`, `Towns`, `Clouds`, `Sound` or `City` node removes that part. Without the `Loading` node the scene shows at
once and fills in as you watch.

The same picture shows while Godot itself starts, before the progress bar can. That one is set in Project Settings >
Application > Boot Splash.

If it runs slowly, press K to see what the clouds cost. Then try these: the clouds' `resolution_scale` 0.35, `tree_detail_boost` 0, `tree_grid` 14, then `view_distance`.

## The Ringworld

A ring 1,000 km across, with land 50 km wide on the inside that rises ahead of you and meets high overhead. One light hangs in the
middle, so it is always noon, with stars all round. Walls 4 km high stand along both edges of the land, under an open sky. A clear roof with ribs can
arch from one to the other, 15 km up in the middle (`roof` on `Way/Walls`). You can't fly out, roof or not: near its height you climb more and more slowly, and near the walls you
come closer more and more slowly. Lower down you can get right up to them. A rocky ridge runs along the foot of each wall, with a level
walkway on top against the wall, and the fields give way to rough ground before it. There are clouds, towns and trees, though no city.

The keys are the same as in the Way. F walks, on the land and along the walkway. L launches the glider from where you are, level, at least 800 m above
the ground, or from your feet while walking. It glances off the walls and can't get above the roof. At 300 m/s, or 2,400 with Shift, the ring is 3,140 km round, so turn the mouse wheel up to see more of it.

It is its own scene, `demo/ring.tscn`, with its own settings, `demo/ring_settings.tres`, and the same recipe for the land as the Way.

| Where | Setting | What it does |
| --- | --- | --- |
| `Way` > settings | `width`, `land_width` | Metres across the ring, and from one edge of the land to the other |
| | `walkway_width`, `walkway_height` | The walkway along the walls: metres across, and up from the ground's lowest level |
| | `ridge_width`, `ridge_crags` | The ridge it is on: metres from the wall to its foot (0 = no ridge or walkway), and how high its rocks are |
| | `rough_width` | Over how many metres the fields give way to rough ground, and the hills come down, before the ridge |
| | `land_scale` | How large seas, plains and regions are. They are what gives the arch its pattern |
| `Way` | `haze_distance`, `air_height` | How thick the air is near the ground, and how quickly it thins out with height. Less of either: a blacker sky and a clearer arch. More: a bluer sky with fewer stars |
| | `haze_color`, `thin_air_color` | The colour of thick haze, and what thin haze is multiplied by |
| | `view_distance` | How far round the land is drawn in full. Beyond it is the far arch |
| | `arch_resolution` | How finely the far arch is made. Higher takes longer at the start. At 1,000 km across, 32 is the most that is used |
| `Way/Clouds` | `paint_far`, `variety` | Clouds painted on the far land and the arch, and how much cloudier some regions are than others |
| | `wall_gap` | Metres from the walls without clouds, 1,000 by default. They thin out from twice as far. 0 = clouds right up to the walls, whose shadows run down them in streaks |
| `Glider` | `air_launch_height` | The least height you start from with L while flying |
| `Way` | `edge_margin` | How near the edges of the land you can get, without walls |
| `Way/Walls` | `wall_height`, `roof_height` | Metres up to the top of the walls, and to the roof in the middle |
| | `roof` | Shows the clear roof with its ribs. Off by default: open sky above the walls. How high you can fly stays the same |
| | `sheen`, `pane_strength` | How much the glass and the thin frames between its panes show |
| | `rib_spacing`, `rib_width`, `rib_depth`, `rib_reach` | The ribs, and how far away they are still solid things rather than painted on |
| | `rib_foot`, `rib_full` | Metres above the walkway where the ribs begin to grow out of the walls, and where they stand out fully. Below the first you can get right up to the wall |
| | `slow_distance` | How far from the roof and the walls you begin to slow down. Near the ground you do so only just before the wall |
| | `wall_color`, `rib_color`, `sheen_color` | Colours |
| `Way/Light` | `ball_size`, `ball_brightness`, `halo_brightness` | The light in the middle. The colour and strength of the light on the land are on `Sun` |
| `Way/Sky` | `star_brightness`, `star_amount`, `band_brightness` | The stars, and the faint band across them |

## Halcyon, the wheel station

A station of our own design, in the spirit of the great wheels of science fiction: a wheel with a river and terraces all the way round the inside, white
side walls, a light at the hub, and a nebula and a planet outside. The title page offers four sizes:

| Size | Across | Land | River | Top terrace |
| --- | --- | --- | --- | --- |
| Small | 4 km | 0.6 km wide | 40 m wide | 90 m up |
| Medium | 8 km | 1.2 km | 80 m | 185 m |
| Large | 16 km | 1.8 km | 120 m | 280 m |
| Extra large | 32 km | 2.4 km | 160 m | 370 m |

With **Glass roof** off it is open to space: fly up to the hub, or out over the walls. With it on, the way out is through one of its six hatches,
over the middle of the river: look for the white frames lined with light. Outside is a metal hull with rows of windows, and no air and no up, so nothing levels you
until you are back inside. It is the same round the hub. Hull, walls, glass, spokes and hub are all solid. You can get as far away as twice the wheel's width. For far
and fast, turn the mouse wheel up.

The keys are the same as in the Way. F walks: on the terraces, up the ramps between them, over the bridges and into the river to swim. Steps between terraces are too steep, so look for
a ramp. Kerbs and doorsteps you take by yourself. L launches the glider from where you are, level, at least 150 to 600 m up depending on the size, or from your feet while walking. Land,
houses, bridges and tree trunks are solid. The glider glances off walls, glass, spokes and hub, and can go out over the walls or through a hatch. Outside there is no
gravity and no air: it keeps its speed, still steers, and there is nothing to walk on. You hear the river when you are near it, wind while gliding, a hum near the hub, and nothing at all outside.

You start at a town, and going round you come by gardens, farms, orchards, wide pools and more towns. The towns have white houses stepped back floor by floor, with
earth-brown roofs and planted terraces, in rows facing the river. There are villas and pavilions in the gardens, farms and greenhouses among the
strips of crops, orchards in rows, palms by the pools, avenues along the paths, and bridges over the river. Small clouds drift round between the walls, and
grow with the wheel. **Clouds** and **Trees** can be left out on the title page.

With **Low orbit** on, the station goes round close to the planet, 420 km up: its horizon stands over one of the side walls, with land and sea, mountains, deserts, ice, clouds
and a thin bright line of air, and the land moves by under you. The maps of land and clouds are drawn once, while loading. It works in Compatibility too, so also on the web.

Settings worth trying, in `demo/wheel.tscn`:

- `Way`, its `settings`: `section_size` (how wide the land is, and everything across it with it), `terrace_count`, `terrace_rise`, `terrace_variation`,
  `ramp_share`, `river_half_width`, `region_length`.
- `Way`: `piece_cuts` and `lod_distance` for detail against speed, `haze_distance` and `air_share` for the air. Slots for your own ground, wall, water and hull materials.
- `Way/Roof`: `roof`, `hatches`, `roof_rise`, `sheen` and `sheen_color` (the gold in the glass), and the ribs.
- `Way/Sky`: the nebula and the planet: brightness, colours, size (`planet_degrees`) and direction. Also the sun that lights the planet and the hull (`planet_light`, `sun_degrees`).
- `Way/Sky`, Low orbit: `low_orbit` turns it on. `orbit_height` in kilometres (100 to 40,000: lower fills more of the sky) and `planet_radius`. `orbit_direction` says over which wall the planet is,
  `orbit_light` where its sun is, `orbit_start` which part of the planet you start over, and `orbit_minutes` how long a round takes (0 = it stands still). `orbit_seed` gives another planet, `orbit_sea`
  how much of it is sea, `orbit_clouds` how cloudy it is. `map_size` is the detail of its maps. `planet_picture` and `cloud_picture` are for pictures of your own: the whole planet, twice as wide as it is high, north at the top.
- `Way/Hull`: `depth` below the river, and its frames. `Way/Hub`: `spoke_pairs`, `cross_bars`, and the sizes of the spokes, rings and drums.
- `Way/Light`: the light at the hub.
- `Way/Homes`: `detail_distance` (up to where houses have their windows and plants, before they turn into plain boxes) and `draw_distance`. The land is cut into areas, 256 or 512 m round
  and from wall to wall. Near you an area takes one draw for each kind of building in it, and further away one for all of them.
- `Way/Physics`: as in the Way. `strength` is the pull on the land, `fade_radius` how far from the hub it begins to fade (for the medium wheel; it grows with it), `solid_trees` and `solid_buildings` what is solid.
- `Way/Sound`: as in the Way. `hum_reach` is how far from the hub you hear it, for the medium wheel, and `water_reach` how far from the river.
- `Glider`: `air_launch_height`, for the medium wheel. `Walker`: `step_height`, the highest kerb you take without jumping.
- `Way/Trees`: as in the Way. `tree_grid` is how many there are, `tree_detail_boost` how far they go on before thinning out.
- `Way/Clouds`: as in the Way, but `cloud_height`, `cloud_scale` and `wall_gap` are for the medium wheel, and grow with it. The height stays between the top of the walls and the roof.

To see what your graphics card has to spare at each size, run `godot --path . -s tools/speed_test.gd`: it takes the screen's limit off and prints the frame rate at four
places and on a flight round the wheel. Add `-- --orbit`, `--roof` or `--width=32`. The larger wheels draw about twice as many triangles as the medium one, but no more draw calls.

`tools/build_wheel.gd` remakes the scene and its settings, losing changes made in the editor.

## The end cap

The Way starts at a rock wall with an opening in the middle, where the centre line comes in from the earlier
chambers. You can fly in and down the passage as far as its end. The chambers are not built: there is only light.

- `chamber_scene` is placed at the far end of the passage, on the centre line, with +Z pointing back up it to
  the Way. If its root has `fit_opening(radius: float)`, that is called with the opening's radius. For now you
  can look into it but not fly out into it.
- `cap_scene` is placed on the centre line at the very start with +Z pointing down the Way. If its root has
  `fit_way(radius: float)`, that is called with the distance to the ground. If it is closed, set
  `opening_radius` to 0, or you can fly through its middle.

## The city

The city is its own scene, `city/city.tscn`, and shows in the editor when you open it. Everything in it is
under the `Buildings` node. To use your own, name a model `city` (see [Your own models](#your-own-models)), or put it
there and delete `CityModel`.

It is a ring of long plinths round the centre line, with a city on each end: a detailed one whose towers point down into the Way,
and a coarser one at the rear, which is what you see first from the end cap. The plinths, streets and bridges are planned by the
[FloatingCity](https://github.com/JyveAFK/FloatingCity) generator, and noise sets the towers' heights. Its settings are on `Towers`.

- The scene's origin is the middle of the city on the centre line, Z runs down the Way, 1 unit = 1 metre.
- If a node directly under `Buildings` has `fit_city(size: float)`, that is called with the city's size.
- ShaderMaterials that include `way_light.gdshaderinc` get the Way's light and haze by themselves. After adding
  buildings while the game runs, call `fit()` on the city.
- Every mesh under `Buildings` is solid. If a node directly under it has collision shapes of its own, those are
  used instead, and if it has `get_solid_faces() -> PackedVector3Array`, the triangles that returns.
- Down is along the Way, towards the plinths from either end, so you walk the streets with the towers standing up around you.
  Beside the plinths and past the towers the Way's own gravity takes over: step off the edge and you fall to the land.
- A node with `get_city_ends() -> Vector4` directly under `Buildings`, or in `CityModel`, makes it such a city of two ends (see
  `way_city_towers.gd`). Any other city of yours pulls towards a hub in its middle instead, and you walk round its outside. Set
  `hub_radius` to match that hub. In the hole through it, and past the ends, only the Way's gravity is left, which is very weak there.
- When the city moves, everything in its gravity is carried along. Velocities there count from the moving city.

## Gravity and walking

- Any `RigidBody3D` you add, anywhere in the scene, is pulled to the nearest wall by itself and lands on the
  ground. Its mass, `gravity_scale` and damping work as usual, and it moves back with the world.
- Your own `CharacterBody3D` gets solid ground too, but moves itself: add `way.physics.gravity_at(position)`
  to its velocity, use `way.physics.up_at(position)` as its `up_direction`, and set its `safe_margin` to about
  0.02, or it can stick to the ground up to 8 km from the origin. `demo/walker.gd` is an example.
- The land, buildings, trees and the city are solid to these bodies, all on the physics layer `ground_layer`. Land,
  buildings and trees are only solid near one. The flying camera is not a body: it goes through all but the land.
- In deep water the walker swims. Other things sink to the bottom.
- The project uses Jolt Physics (Project Settings > Physics > 3D). Keep it for wide tubes: at 50 km, Godot's own
  physics threw you about while you walked, before the world moved sideways as well. With Jolt, things at rest never go to sleep, so many of them cost more.

## Gliding

- L throws you off the side of the city nearest the camera, clear of the city's own gravity. For the first 2 seconds (`launch_grace`) W does nothing, so that you
  do not dive back into the towers. It is a long way down: hands off it
  glides for the best part of an hour, so hold W and dive. A dive from the city takes about a minute.
- Speed is height. Let go of the keys and it settles to a steady glide; pull S with plenty of speed and it loops.
- Up fades out near the centre line, and swaps over as you cross it, so the glider rolls over gently by itself.
  With gravity off (H) it flies where it points, and slowly loses speed.
- You can fly into the passage in the end cap. You glance off its walls, as there is nothing to land on in there.
- Land anywhere level, on water, or in the city, moving or not. When it stops you are walking, and L takes off again from there.
- The shadow below you gets smaller and darker as you come down. It is part of the shaders for the land, water,
  buildings and city, so a `ground_material` of your own needs `blob_shade()` from `way_light.gdshaderinc` to show it.
- Your own `glider_scene` faces -Z, with its origin under the pilot's feet. If its root has
  `pose(standing: bool, lean: float, delta: float)`, that is called every frame; lean is -1 (left) to 1 (right).

## Sound

- With gates on, each hums from its side within 300 m (`gate_reach`), and there is a soft hum in the tunnel of light. The Hum and gates slider on the options page sets both.
- You only hear wind while gliding, unless `wind_only_gliding` is off: then it follows the camera's own movement.
  Anything else that flies by itself can have wind too:
  while it flies, have it in the group `way_flyer`, with a method `get_airspeed() -> float` in metres per second.
  A method `get_turbulence() -> float`, 0 to 1, makes the wind rougher.
- The hum is quieter where the line is dimmed for the city. The water comes from the side the lake is on.
- In a browser there is no sound until the first click or key press. Browsers insist on that.

## Compatibility and web

It also runs in the Compatibility renderer, which web exports use. To see it on the desktop:
`godot --path . --rendering-method gl_compatibility`.

- **Web build**, on the title page's root node in the inspector (`demo/title.tscn`): Auto switches it on by itself in a browser, On does so on
  the desktop too, to try it, and Off never. It starts with sound off, low cloud quality and detail, a render scale of 80% and no smooth
  edges, each of which you can change there. Players can still change them on the options page, and what they pick is kept.
- **Automatic quality** (`web_auto_quality` there) then changes cloud quality, render scale and smooth edges while you play, to hold `web_target_fps`. A few
  seconds of slow frames, and it draws less, down to `web_lowest_render_scale`. After a while of good ones it tries more, one step at a time, up to what the desktop
  has, and takes back what turns out too slow. If drawing less does not help, it goes back to where it was. Detail only counts from a Start, so it leaves that alone.
  `[Timing] Quality` lines in the browser's console say what it does and at what frame rate.
- It also gives Compatibility the light of Forward+ (`match_desktop_light` on the `Way` node, for use without the web build). Without that, colours are
  darker and stronger, and the haze is thinner, because that renderer adds up light differently.
- In a browser, lines that start with `[Timing]` in the developer tools' console say how long each step of loading took, and which frames in play were long.
- Shaders compile a few at a time behind the loading screen, also those of what you only meet later, and it stays until the frames are steady. And and the distant trees are baked in small steps, because a web
  page freezes while it works on one thing for long.
- Without Thread Support everything runs on one thread, so new land is built there while you fly, in small steps, for 4 to 10 milliseconds a frame: more while
  frames come on time. Very fast flights see the finest land a little later. Towns and villages
  are laid out in small steps too, for 2 milliseconds a frame.
- For the web, turn on Thread Support in the export options if your host sends the cross-origin isolation
  headers it needs. Without it the land is built on the main thread, which leaves less time for drawing.

## Your own scripts and shaders

The world moves so that what you follow stays near the scene's origin, where numbers are finest: back along the Way,
and in tubes more than 16 km across sideways as well. So the centre line is not always at x = 0, y = 0.

- In a script, ask the `Way` node about scene positions: `up_at()`, `angle_of()`, `radius_of()`, `point()`,
  `get_along()`, `get_centre()`. What you place in the scene yourself should move by `-offset` on its signal
  `origin_shifted(offset)`. Physics bodies are moved for you.
- In a shader that includes `way_light.gdshaderinc`, use `way_out(world)` instead of `world.xy`: straight out from
  the centre line, as long as the distance to it. Its other functions take scene positions as before.

## Good to know

- The clouds come from [WebSDFCloud](https://github.com/JyveAFK/WebSDFCloud). They cover solid things
  properly, but see-through materials of your own are drawn behind them unless their render priority is above 1.
- The haze comes from the Way's own shaders, so ordinary materials do not get it. The Environment's
  fog also works, on top.
- The land is lit by the `Sun`'s colour and energy, but from the centre line. Ordinary materials get the
  light as it is, which is only right near the camera.
- Noise is read with 32-bit numbers, so the finest detail gets coarser after thousands of kilometres.

## Licenses

The Way is under the [MIT license](LICENSE). About, on the title page and in the Escape menu, shows it in the game, with the
licenses of Godot, of the parts inside Godot, and of the Godot logo in the loading picture. Whoever gives the game to others has to
include these, and the page does that.

If you add something made by others, such as a model, sound or font, add it to `CREDITS` at the top of `demo/about_page.gd`.
