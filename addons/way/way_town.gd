class_name WayTown
extends RefCounted
## Where one town is, how big, and which way its streets run. WaySettings.town_on() finds them.
## Its middle is on the tube wall, `around` metres around and `along` metres along.

## The ground is level out to the first of these (as a share of the radius), and wild again from
## the second.
const LEVEL_START: float = 0.95
const LEVEL_END: float = 1.6

var site: Vector2i = Vector2i.ZERO
var around: float = 0.0
var along: float = 0.0
var radius: float = 200.0
var height: float = 0.0 ## Of the levelled ground, above the tube wall.
var turn: float = 0.0 ## Of the streets, in radians.
var is_gate: bool = false ## Level ground for a gate to another world, and no buildings.
var rings: int = 0 ## Rings of plinths, in a ringed village. 0 = a town with streets both ways.


## How much of the ground's height comes from the town here: 1 in it, 0 well away.
func levelling(p_around: float, p_along: float) -> float:
	var d: float = Vector2(p_around - around, p_along - along).length()
	return 1.0 - smoothstep(radius * LEVEL_START, radius * LEVEL_END, d)


## Position in the town's own streets (x and y, metres from the middle), and in z how much this
## is town rather than country, from 0 to 1.
func spot(p_around: float, p_along: float) -> Vector3:
	var p: Vector2 = Vector2(p_around - around, p_along - along)
	var d: float = p.length()
	p = p.rotated(-turn)
	return Vector3(p.x, p.y, 1.0 - smoothstep(radius * 0.8, radius * 1.15, d))
