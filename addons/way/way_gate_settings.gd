class_name WayGateSettings
extends Resource
## The gates between the worlds. One file, demo/gates.tres, is shared by the WayGates nodes of all the worlds, so that
## turning them on in one turns them on in the others: there is always a way back.

## OFF = no gates: nothing is made, loaded or levelled for them.
@export var enabled: bool = false
## Metres across the opening, the same in every world.
@export_range(100.0, 500.0, 10.0) var opening: float = 300.0
## About how many metres apart they are along the Way. On the Ringworld it is four times this.
@export_range(10000.0, 200000.0, 1000.0) var spacing: float = 25000.0
## Show the other world in the opening. OFF = only light.
@export var view_through: bool = true
## The fewest seconds that going from one world to the other takes. It takes longer if the world is not ready by then.
@export_range(1.0, 20.0, 0.5) var trip_time: float = 3.0
## Your own gate instead of the built-in ring, without anything in the opening. Its origin is the middle of the opening, Y is up and the opening faces along Z.
## 1 unit = 1 metre. If its root has fit_gate(opening: float) that is called with the metres across. The ground is 0.47 of the opening below the origin.
@export var gate_scene: PackedScene

@export_group("Rim colours")
## Of the gates that lead to the Way, and to the Ringworld.
@export var way_color: Color = Color(0.55, 1.0, 0.6)
@export var ring_color: Color = Color(0.35, 0.7, 1.0)
