class_name WayGateSettings
extends Resource
## The gates between the worlds. One file, demo/gates.tres, is shared by the WayGates nodes of all the worlds, so that
## turning them on in one turns them on in the others: there is always a way back.

## OFF = no gates: nothing is made, loaded or levelled for them.
@export var enabled: bool = false
## Metres across the opening. The smallest Halcyon has no room for more than 242.
@export_range(10.0, 500.0, 1.0) var opening: float = 30.0
## About how many metres apart they are along the Way. On the Ringworld they come in pairs, four times this apart. Halcyon always has two.
@export_range(10000.0, 200000.0, 1000.0) var spacing: float = 25000.0
## Show the other world in the opening of a gate that you have come out of, as it was when you left it. OFF = every gate has the swirl of light, and no pictures are taken.
@export var view_through: bool = true
## Pixels across each of the six views in such a picture. 1024 takes 33 MB of graphics memory for each gate near you, 2048 four times that.
@export_enum("Soft:512", "Medium:1024", "Sharp:2048") var picture_size: int = 1024
## You can bump into the rings and stand on their plinths. OFF = you go through them.
@export var solid: bool = true
## The fewest seconds that going from one world to the other takes. It takes longer if the world is not ready by then.
@export_range(1.0, 20.0, 0.5) var trip_time: float = 3.0
## Your own gate instead of the built-in one, addons/way/gate/way_gate.tscn (or of the one for "gate" in the Models dock), without anything in the opening. Its meshes are made solid, unless it has bodies of its own. Its origin is the middle of the opening, Y is up and the opening faces along Z.
## 1 unit = 1 metre. The ground is 0.47 of the opening below the origin. The script on its root can have any of these functions, which are called for each gate:
## fit_gate(opening: float) with the metres across; set_destination(world: StringName, color: Color) with "way", "ring" or "wheel" and the rim colour below;
## going_in(ahead: bool) as someone goes into it, and coming_out(ahead: bool) as someone comes out of it. ahead = towards its -Z.
@export var gate_scene: PackedScene

@export_group("Rim colours")
## Of the gates that lead to the Way, to the Ringworld, and to Halcyon.
@export var way_color: Color = Color(0.55, 1.0, 0.6)
@export var ring_color: Color = Color(0.35, 0.7, 1.0)
@export var wheel_color: Color = Color(1.0, 0.68, 0.24)


func color_of(world: StringName) -> Color:
	return ring_color if world == &"ring" else wheel_color if world == &"wheel" else way_color
