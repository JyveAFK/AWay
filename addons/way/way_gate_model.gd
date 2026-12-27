class_name WayGateModel
extends RefCounted
## Makes the meshes of the built-in gate, way_gate.tscn: a ring of pale stone blocks on a dark metal frame with two feet, a round plinth, and the
## lights on both. tools/build_gate.gd saves them. The origin is the middle of the opening, which faces along Z. What would be under the ground is left out, as a river may run through there. Vertex colours: the surface's own, and alpha 0 where it glows (see way_gate.gdshader).

const _STONE: Color = Color(0.6, 0.58, 0.55)
const _METAL: Color = Color(0.13, 0.145, 0.17)
const _GLOW: Color = Color(1.0, 1.0, 1.0, 0.0)
const _GAP: float = 0.31 # Half the angle at the bottom of the ring that is under the ground.
const _DECK: float = 1.0 / 37.5 # Height of the plinth, times the opening's radius.
const _EDGE: Vector2 = Vector2(1.48, 1.62) # The plinth slopes down to the ground between these two, times the opening's radius, so that you can walk up.


## The opening itself, down to the ground, to put the view on.
static func make_disc(radius: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	for i: int in 128:
		st.add_vertex(Vector3.ZERO)
		for k: int in [i + 1, i]:
			var a: float = TAU * float(k) / 128.0
			st.add_vertex(Vector3(cos(a), maxf(sin(a), -WayGates.SUNK), 0.0) * radius)
	return st.commit()


## Metres from the ground up to the top of the plinth of a gate with this opening.
static func get_deck(opening: float) -> float:
	return opening * 0.5 * _DECK


## The stone blocks, the frame and the feet.
static func make_ring(r: float) -> ArrayMesh:
	var st: SurfaceTool = _begin()
	for i: int in 24:
		if i >= 16 and i < 20: # Under the ground.
			continue
		_arc(st, _STONE, Vector2(r * 1.07, r * 1.25), Vector2(-r, r) * 0.1, TAU * (float(i) + 0.06) / 24.0, TAU * (float(i) + 0.94) / 24.0, 5)
	_arc(st, _METAL, Vector2(r * 1.012, r * 1.2), Vector2(-r, r) * 0.075, -PI * 0.5 + _GAP, PI * 1.5 - _GAP, 108)
	for i: int in 12:
		if i == 8 or i == 9:
			continue
		_arc(st, _METAL, Vector2(r * 1.2, r * 1.33), Vector2(-r, r) * 0.06, TAU * (float(i) + 0.36) / 12.0, TAU * (float(i) + 0.64) / 12.0, 4)
	for side: float in [-1.0, 1.0]:
		for k: int in 3:
			var size: Vector3 = Vector3(0.34 - 0.07 * float(k), 0.32, 0.5 - 0.1 * float(k)) * r
			_box(st, _METAL if k == 1 else _STONE, Vector3(side * (0.86 + 0.07 * float(k)), -0.94 + 0.17 * float(k), 0.0) * r, size)
	return _finish(st)


## bend = 1 / metres from the ground to the centre line, along X and Z: the plinth bends with the land. deep = metres that its edge goes down into
## the ground, for where that is not quite level.
static func make_plinth(r: float, bend: Vector2, deep: float) -> ArrayMesh:
	var st: SurfaceTool = _begin()
	var outs: Array[Vector2] = [] # Metres out, and up.
	for k: int in 6:
		outs.append(Vector2(r * _EDGE.x * float(k) / 5.0, r * _DECK))
	outs.append(Vector2(r * _EDGE.y, 0.0))
	outs.append(Vector2(r * _EDGE.y, -deep))
	for i: int in outs.size() - 1:
		_band(st, _STONE, outs[i], outs[i + 1], -r * WayGates.SUNK, bend, i + 1)
	return _finish(st)


## Round the opening, on both faces of the ring, and round the plinth.
static func make_lights(r: float, bend: Vector2) -> ArrayMesh:
	var st: SurfaceTool = _begin()
	_arc(st, _GLOW, Vector2(r * 0.995, r * 1.014), Vector2(-r, r) * 0.03, -PI * 0.5 + _GAP, PI * 1.5 - _GAP, 116)
	for side: float in [-1.0, 1.0]:
		var face: float = side * r * 0.1
		_arc(st, _GLOW, Vector2(r * 1.145, r * 1.165), Vector2(face, face + side * r * 0.006), -PI * 0.5 + _GAP * 1.6, PI * 1.5 - _GAP * 1.6, 108)
	var up: float = r * (_DECK + 0.002)
	_band(st, _GLOW, Vector2(r * 1.42, up), Vector2(r * 1.44, up), -r * WayGates.SUNK, bend)
	return _finish(st)


## How far the land rises from under a level plinth to its edge, as a share of the plinth's height.
static func find_rise(r: float, bend: Vector2) -> float:
	return r * _EDGE.y * _EDGE.y * maxf(bend.x, bend.y) * 0.5 / _DECK


static func _begin() -> SurfaceTool:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1) # Every edge is sharp.
	return st


static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	st.index()
	return st.commit()


## Once round the plinth, from one distance from its middle to another (x), and one height above the ground to another (y). slabs = above 0, it is laid with slabs, a little different in each band.
static func _band(st: SurfaceTool, colour: Color, from: Vector2, to: Vector2, ground: float, bend: Vector2, slabs: int = 0) -> void:
	st.set_color(colour)
	for i: int in 96:
		var a: float = TAU * float(i) / 96.0
		var b: float = TAU * float(i + 1) / 96.0
		if slabs > 0:
			st.set_color(colour * Color(0.8, 0.8, 0.8) * (0.86 + 0.14 * WayHash.unit(i >> 2, slabs, 0)))
		var inner: Vector3 = _bent(from, b, ground, bend)
		if from.x > 0.0:
			_quad(st, _bent(from, a, ground, bend), inner, _bent(to, b, ground, bend), _bent(to, a, ground, bend))
		else:
			for p: Vector3 in [inner, _bent(to, b, ground, bend), _bent(to, a, ground, bend)]:
				st.add_vertex(p)


static func _bent(at: Vector2, angle: float, ground: float, bend: Vector2) -> Vector3:
	var x: float = cos(angle) * at.x
	var z: float = sin(angle) * at.x
	return Vector3(x, ground + at.y + (x * x * bend.x + z * z * bend.y) * 0.5, z)


## Part of a flat ring round Z: from and to these distances from the middle, these places along Z, and these angles.
static func _arc(st: SurfaceTool, colour: Color, out: Vector2, deep: Vector2, from: float, to: float, steps: int) -> void:
	if deep.x > deep.y:
		deep = Vector2(deep.y, deep.x)
	st.set_color(colour)
	var corners: Array[Vector2] = [Vector2(out.x, deep.x), Vector2(out.y, deep.x), Vector2(out.y, deep.y), Vector2(out.x, deep.y)]
	for i: int in steps:
		var a: float = lerpf(from, to, float(i) / float(steps))
		var b: float = lerpf(from, to, float(i + 1) / float(steps))
		for k: int in 4:
			var p: Vector2 = corners[k]
			var q: Vector2 = corners[(k + 1) % 4]
			_quad(st, _at(p, a), _at(p, b), _at(q, b), _at(q, a))
	if to - from < TAU - 0.001:
		_quad(st, _at(corners[0], from), _at(corners[1], from), _at(corners[2], from), _at(corners[3], from))
		_quad(st, _at(corners[3], to), _at(corners[2], to), _at(corners[1], to), _at(corners[0], to))


static func _at(p: Vector2, angle: float) -> Vector3:
	return Vector3(cos(angle) * p.x, sin(angle) * p.x, p.y)


static func _box(st: SurfaceTool, colour: Color, middle: Vector3, size: Vector3) -> void:
	st.set_color(colour)
	for axis: int in 3:
		var u: Vector3 = Vector3.ZERO
		var v: Vector3 = Vector3.ZERO
		var w: Vector3 = Vector3.ZERO
		w[axis] = size[axis] * 0.5
		u[(axis + 1) % 3] = size[(axis + 1) % 3] * 0.5
		v[(axis + 2) % 3] = size[(axis + 2) % 3] * 0.5
		_quad(st, middle + w - u - v, middle + w - u + v, middle + w + u + v, middle + w + u - v)
		_quad(st, middle - w - u - v, middle - w + u - v, middle - w + u + v, middle - w - u + v)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for p: Vector3 in [a, b, c, a, c, d]:
		st.add_vertex(p)
