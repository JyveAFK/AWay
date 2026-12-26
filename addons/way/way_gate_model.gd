class_name WayGateModel
extends RefCounted
## The built-in gate: a ring of pale stone blocks on a dark metal frame, two feet and a round plinth. The origin is the middle of the
## opening, which faces along Z. Vertex colours: the surface's own, and alpha 0 where it glows (see way_gate.gdshader).

const _STONE: Color = Color(0.6, 0.58, 0.55)
const _METAL: Color = Color(0.13, 0.145, 0.17)
const _GLOW: Color = Color(1.0, 1.0, 1.0, 0.0)


## The opening itself, to put the view on.
static func make_disc(radius: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	for i: int in 128:
		st.add_vertex(Vector3.ZERO)
		for k: int in [i + 1, i]:
			var a: float = TAU * float(k) / 128.0
			st.add_vertex(Vector3(cos(a), sin(a), 0.0) * radius)
	return st.commit()


## Everything round the opening. curve = metres from the ground to the centre line: the plinth bends with the land.
static func make_frame(radius: float, curve: float) -> ArrayMesh:
	var r: float = radius
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1) # Every edge is sharp.
	for i: int in 24:
		_arc(st, _STONE, Vector2(r * 1.07, r * 1.25), Vector2(-r, r) * 0.1, TAU * (float(i) + 0.06) / 24.0, TAU * (float(i) + 0.94) / 24.0, 5)
	_arc(st, _METAL, Vector2(r * 1.012, r * 1.2), Vector2(-r, r) * 0.075, 0.0, TAU, 120)
	for i: int in 12:
		_arc(st, _METAL, Vector2(r * 1.2, r * 1.33), Vector2(-r, r) * 0.06, TAU * (float(i) + 0.36) / 12.0, TAU * (float(i) + 0.64) / 12.0, 4)
	_arc(st, _GLOW, Vector2(r * 0.995, r * 1.014), Vector2(-r, r) * 0.03, 0.0, TAU, 128)
	for side: float in [-1.0, 1.0]:
		var face: float = side * r * 0.1
		_arc(st, _GLOW, Vector2(r * 1.145, r * 1.165), Vector2(face, face + side * r * 0.006), 0.0, TAU, 128)
		for k: int in 3:
			var size: Vector3 = Vector3(0.34 - 0.07 * float(k), 0.32, 0.5 - 0.1 * float(k)) * r
			_box(st, _METAL if k == 1 else _STONE, Vector3(side * (0.86 + 0.07 * float(k)), -0.94 + 0.17 * float(k), 0.0) * r, size)
	# The plinth lies on the ground, and goes down into it where that is not quite level.
	var ground: Transform3D = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, -r * WayGates.SUNK, 0.0))
	_arc(st, _STONE, Vector2(0.0, r * 1.55), Vector2(-20.0, 1.5), 0.0, TAU, 96, ground, curve)
	_arc(st, _STONE, Vector2(0.0, r * 1.48), Vector2(0.0, 4.0), 0.0, TAU, 96, ground, curve)
	_arc(st, _GLOW, Vector2(r * 1.42, r * 1.44), Vector2(4.0, 4.4), 0.0, TAU, 96, ground, curve)
	st.generate_normals()
	return st.commit()


## Part of a flat ring round Z: from and to these distances from the middle, these places along Z, and these angles.
static func _arc(st: SurfaceTool, colour: Color, out: Vector2, deep: Vector2, from: float, to: float, steps: int, place: Transform3D = Transform3D.IDENTITY, curve: float = INF) -> void:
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
			_quad(st, _at(p, a, place, curve), _at(p, b, place, curve), _at(q, b, place, curve), _at(q, a, place, curve))
	if to - from < TAU - 0.001:
		_quad(st, _at(corners[0], from, place, curve), _at(corners[1], from, place, curve), _at(corners[2], from, place, curve), _at(corners[3], from, place, curve))
		_quad(st, _at(corners[3], to, place, curve), _at(corners[2], to, place, curve), _at(corners[1], to, place, curve), _at(corners[0], to, place, curve))


static func _at(p: Vector2, angle: float, place: Transform3D, curve: float) -> Vector3:
	var at: Vector3 = place * Vector3(cos(angle) * p.x, sin(angle) * p.x, p.y)
	return at + Vector3.UP * (at.x * at.x * 0.5 / curve)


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
