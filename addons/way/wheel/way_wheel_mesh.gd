class_name WayWheelMesh
extends RefCounted
## Collects what a wheel station's roof, hull and hub are built of: bars, beams, and lines swept round the wheel. What is made is round `centre`, with
## the axis along Z. Lines are cuts across the wheel: (across, up), where up is towards the axis from `radius` out.

var _made: SurfaceTool = SurfaceTool.new()
var _radius: float
var _centre: Vector2


func _init(radius: float, centre: Vector2) -> void:
	_radius = radius
	_centre = centre
	_made.begin(Mesh.PRIMITIVE_TRIANGLES)


func finish() -> ArrayMesh:
	return _made.commit()


## A point this many metres round, at (across, up) in the cut there.
func at(around: float, p: Vector2) -> Vector3:
	return WayFrame.point(around / _radius, _radius - p.y, p.x, _centre)


## Four corners round the edge of a flat side that faces away from `behind`. tag goes in UV2.
func add_quad(corners: Array[Vector3], behind: Vector3, tag: Vector2, uvs: PackedVector2Array = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]) -> void:
	var normal: Vector3 = (corners[2] - corners[0]).cross(corners[3] - corners[1]).normalized()
	var turned: bool = normal.dot(corners[0] - behind) > 0.0 # Fronts are clockwise.
	for i: int in ([0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]):
		_made.set_normal(normal if turned else -normal)
		_made.set_uv(uvs[i])
		_made.set_uv2(tag)
		_made.add_vertex(corners[i])


## A bar along a line that stands out from it by `deep`. side = 1 if that is to the left when going along the line, -1 if to the right.
## ends = it stands free, so its ends and its back show too.
func add_bar(around: float, line: PackedVector2Array, side: float, wide: float, deep: float, tag: Vector2, ends: bool = false) -> void:
	var last: int = line.size() - 1
	var inner: PackedVector2Array = PackedVector2Array()
	for k: int in last + 1:
		var one: Vector2 = (line[maxi(k, 1)] - line[maxi(k, 1) - 1]).normalized()
		var other: Vector2 = (line[mini(k, last - 1) + 1] - line[mini(k, last - 1)]).normalized()
		var lean: Vector2 = (one + other).normalized()
		inner.append(line[k] + Vector2(-lean.y, lean.x) * side * deep)
	for k: int in last:
		var a: Vector2 = line[k]
		var b: Vector2 = line[k + 1]
		add_quad([at(around - wide, inner[k]), at(around - wide, inner[k + 1]), at(around + wide, inner[k + 1]), at(around + wide, inner[k])], at(around, (a + b) * 0.5), tag)
		for turned: float in [-wide, wide]:
			add_quad([at(around + turned, a), at(around + turned, b), at(around + turned, inner[k + 1]), at(around + turned, inner[k])], at(around, (a + inner[k + 1]) * 0.5), tag)
	if ends:
		for k: int in last: # The side that lies against the line, which shows if nothing is there.
			add_quad([at(around - wide, line[k]), at(around - wide, line[k + 1]), at(around + wide, line[k + 1]), at(around + wide, line[k])], at(around, (inner[k] + inner[k + 1]) * 0.5), tag)
		for k: int in [0, last]:
			add_quad([at(around - wide, line[k]), at(around - wide, inner[k]), at(around + wide, inner[k]), at(around + wide, line[k])], at(around, line[1 if k == 0 else last - 1]), tag)


## Sweeps a line round from one place to another. The outside is to the left when going along the line, for side = 1. Smooth round the wheel, with sharp
## edges along it. UV = metres round and metres along the line. kinds = a WayWheelShape.Kind for each part.
func add_sweep(line: PackedVector2Array, kinds: PackedInt32Array, side: float, from: float, to: float, steps: int, uv_radius: float) -> void:
	var gone: float = 0.0
	for k: int in line.size() - 1:
		var length: float = line[k].distance_to(line[k + 1])
		var lean: Vector2 = (line[k + 1] - line[k]) / maxf(length, 0.0001)
		var out: Vector3 = Vector3(0.0, lean.x * side, -lean.y * side)
		for i: int in steps:
			var a: float = lerpf(from, to, float(i) / float(steps))
			var b: float = lerpf(from, to, float(i + 1) / float(steps))
			var corners: Array[Vector3] = [at(a, line[k]), at(b, line[k]), at(b, line[k + 1]), at(a, line[k + 1])]
			var places: Array[Vector2] = [Vector2(a, gone), Vector2(b, gone), Vector2(b, gone + length), Vector2(a, gone + length)]
			for c: int in ([0, 1, 2, 0, 2, 3] if side > 0.0 else [0, 2, 1, 0, 3, 2]):
				_made.set_normal(WayFrame.basis_at(places[c].x / _radius) * out)
				_made.set_uv(Vector2(places[c].x / _radius * uv_radius, places[c].y))
				_made.set_uv2(Vector2(kinds[k], 0.0))
				_made.add_vertex(corners[c])
		gone += length


## A beam with its edges cut off, in place: see WayWheelShape.Beam. `centre` has to be the middle of the hub.
func add_beam(beam: WayWheelShape.Beam, kind: int) -> void:
	const CORNERS: Array[Vector2] = [Vector2(1.0, 0.6), Vector2(0.6, 1.0), Vector2(-0.6, 1.0), Vector2(-1.0, 0.6), Vector2(-1.0, -0.6), Vector2(-0.6, -1.0), Vector2(0.6, -1.0), Vector2(1.0, -0.6)]
	var hub: Vector3 = Vector3(_centre.x, _centre.y, 0.0)
	var ends: Array[Vector3] = [hub + beam.from, hub + beam.to]
	var middle: Vector3 = (ends[0] + ends[1]) * 0.5
	var gone: float = 0.0
	for k: int in 8:
		var c: Vector2 = CORNERS[k]
		var d: Vector2 = CORNERS[(k + 1) % 8]
		var quad: Array[Vector3] = [_corner(beam, ends[0], c * beam.half_from), _corner(beam, ends[1], c * beam.half_to),
			_corner(beam, ends[1], d * beam.half_to), _corner(beam, ends[0], d * beam.half_from)]
		var wide: float = quad[0].distance_to(quad[3])
		add_quad(quad, middle, Vector2(kind, 0.0), [Vector2(0.0, gone), Vector2(beam.length, gone), Vector2(beam.length, gone + wide), Vector2(0.0, gone + wide)])
		gone += wide


func _corner(beam: WayWheelShape.Beam, end: Vector3, off: Vector2) -> Vector3:
	return end + beam.side * off.x + beam.top * off.y
