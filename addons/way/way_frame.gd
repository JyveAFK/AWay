class_name WayFrame
extends RefCounted
## Which way is up, and where things are, inside the tube. Everything that needs an "up" asks here.
##
## The centre line runs along Z and the Way runs towards +Z. A place on the ground is an
## angle around the tube (0 at the bottom, growing towards +X) and a distance along it.
## Up is towards the centre line, so it differs everywhere around the tube.
##
## centre is the x and y of the centre line. In the scene that changes as the world is moved back, so for
## scene positions use the functions with the same names on WayWorld, which fill it in. Everything here
## is worked out in 64 bits before it is put in a Vector3, so nothing is lost when the line is far away.


## Up at a scene position: straight towards the centre line. On the line itself, where every
## way is down, it gives the fallback.
static func up_at(p: Vector3, fallback: Vector3 = Vector3.UP, centre: Vector2 = Vector2.ZERO) -> Vector3:
	var x: float = p.x - centre.x
	var y: float = p.y - centre.y
	var r: float = sqrt(x * x + y * y)
	if r < 0.001:
		return fallback
	return Vector3(-x / r, -y / r, 0.0)


## Angle around the tube of a scene position, from -PI to PI.
static func angle_of(p: Vector3, centre: Vector2 = Vector2.ZERO) -> float:
	return atan2(p.x - centre.x, centre.y - p.y)


## Distance from the centre line.
static func radius_of(p: Vector3, centre: Vector2 = Vector2.ZERO) -> float:
	var x: float = p.x - centre.x
	var y: float = p.y - centre.y
	return sqrt(x * x + y * y)


## The point at this angle, distance from the centre line, and z.
static func point(angle: float, radius: float, z: float, centre: Vector2 = Vector2.ZERO) -> Vector3:
	return Vector3(centre.x + sin(angle) * radius, centre.y - cos(angle) * radius, z)


## A basis standing on the ground at this angle: X around the tube, Y up, Z along the Way.
static func basis_at(angle: float) -> Basis:
	return Basis(Vector3.BACK, angle)
