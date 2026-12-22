class_name WayFrame
extends RefCounted
## Which way is up, and where things are, inside the tube. Everything that needs an "up" asks here.
##
## The centre line is the scene's Z axis and the Way runs towards +Z. A place on the ground is an
## angle around the tube (0 at the bottom, growing towards +X) and a distance along it.
## Up is towards the centre line, so it differs everywhere around the tube.


## Up at a scene position: straight towards the centre line. On the line itself, where every
## way is down, it gives the fallback.
static func up_at(p: Vector3, fallback: Vector3 = Vector3.UP) -> Vector3:
	var out: Vector2 = Vector2(p.x, p.y)
	var r: float = out.length()
	if r < 0.001:
		return fallback
	return Vector3(-out.x / r, -out.y / r, 0.0)


## Angle around the tube of a scene position, from -PI to PI.
static func angle_of(p: Vector3) -> float:
	return atan2(p.x, -p.y)


## Distance from the centre line.
static func radius_of(p: Vector3) -> float:
	return Vector2(p.x, p.y).length()


## The point at this angle, distance from the centre line, and z.
static func point(angle: float, radius: float, z: float) -> Vector3:
	return Vector3(sin(angle) * radius, -cos(angle) * radius, z)


## A basis standing on the ground at this angle: X around the tube, Y up, Z along the Way.
static func basis_at(angle: float) -> Basis:
	return Basis(Vector3.BACK, angle)
