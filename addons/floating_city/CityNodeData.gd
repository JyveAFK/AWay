class_name CityNodeData
extends RefCounted
## One block of the city: a trapezoid stone plinth in a ring, lined with houses.
## All positions are in the spawner's local space, so the whole city can be moved,
## rotated or animated freely.
## Block-local space: +Z points outward from the city centre, street level is y = 0
## and the plinth hangs down to y = -plinth_height.

enum NodeType {
	HOUSES,    ## Dense houses that define the streets
	LANDMARK,  ## One wide building (church, tower, manor) placed among the houses
}

var key: Vector2i = Vector2i.ZERO  ## (ring, sector)
var ring: int = 0
var sector: int = 0
var node_type: NodeType = NodeType.HOUSES

var radius: float = 0.0            ## Distance from the city centre to the block centre
var angle: float = 0.0             ## Polar angle of the block centre
var world_position: Vector3 = Vector3.ZERO
var facing_angle: float = 0.0      ## rotation.y that points local +Z outward

var plinth_depth: float = 30.0     ## Radial extent (local Z)
var plinth_height: float = 10.0    ## Vertical thickness below street level
var half_angle: float = 0.0        ## Half of this ring's sector angle
var lateral_gap: float = 8.0       ## Constant gap to the neighbouring blocks in the same ring
## On a partial (arc) city: true for the first / last block of the ring, whose outer side
## faces open sky instead of a neighbour.
var bolArcStartEdge: bool = false
var bolArcEndEdge: bool = false

var neighbors: Array[Vector2i] = []
## Neighbour key (Vector2i) -> local-space bridge point on this plinth's edge.
var attachments: Dictionary = {}


## Half-width of the trapezoid at a local Z. The slanted sides run parallel to the
## sector boundary, offset by half the gap, so the gaps between blocks are constant.
func half_width_at(local_z: float) -> float:
	return (local_z + radius) * tan(half_angle) - lateral_gap / (2.0 * cos(half_angle))


## Plinth top-face corners in local space, in order around the polygon.
func top_corners() -> PackedVector3Array:
	var hd: float = plinth_depth * 0.5
	var hi: float = half_width_at(-hd)
	var ho: float = half_width_at(hd)
	return PackedVector3Array([
		Vector3(-hi, 0.0, -hd), Vector3(hi, 0.0, -hd),
		Vector3(ho, 0.0, hd), Vector3(-ho, 0.0, hd),
	])


## Plinth outline in local XZ (x, z), same order as top_corners().
func outline_2d() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for v in top_corners():
		pts.append(Vector2(v.x, v.z))
	return pts


## The four side faces. Each: id, a and b (top-edge endpoints at y = 0), dir (a -> b),
## normal (horizontal, outward) and length. A point on a face is a + dir * t.
func faces() -> Array[Dictionary]:
	var c: PackedVector3Array = top_corners()
	var result: Array[Dictionary] = []
	var ids: Array[String] = ["inner", "side_pos", "outer", "side_neg"]
	for i in 4:
		var a: Vector3 = c[i]
		var b: Vector3 = c[(i + 1) % 4]
		var dir: Vector3 = (b - a).normalized()
		var normal := Vector3(dir.z, 0.0, -dir.x)
		if normal.dot((a + b) * 0.5) < 0.0:
			normal = -normal
		result.append({"id": ids[i], "a": a, "b": b, "dir": dir, "normal": normal, "length": a.distance_to(b)})
	return result


## Which face a local edge point lies on.
func face_id_of(local_point: Vector3) -> String:
	var hd: float = plinth_depth * 0.5
	if local_point.z >= hd - 0.01:
		return "outer"
	if local_point.z <= -hd + 0.01:
		return "inner"
	return "side_pos" if local_point.x > 0.0 else "side_neg"


## True if a side face points toward increasing angle (the arc's end) rather than its start.
func faces_arc_end(vc3LocalNormal: Vector3) -> bool:
	var vc3World: Vector3 = vc3LocalNormal.rotated(Vector3.UP, facing_angle)
	var vc3Tangent := Vector3(-sin(angle), 0.0, cos(angle))
	return vc3World.dot(vc3Tangent) > 0.0


func to_world(local: Vector3) -> Vector3:
	return world_position + local.rotated(Vector3.UP, facing_angle)


func to_local(world: Vector3) -> Vector3:
	return (world - world_position).rotated(Vector3.UP, -facing_angle)


func block_transform() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, facing_angle), world_position)
