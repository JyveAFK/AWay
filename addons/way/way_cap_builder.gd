class_name WayCapBuilder
extends RefCounted
## Builds the end cap's meshes for WayEndCap: the rock, and the stonework round the opening. Fill in
## the sizes, then call build() on a worker thread and collect the meshes.
##
## The stonework is a brim standing out of the rock, terraces stepping down from it to a collar, the
## passage behind that with a ring of light on each rib, and buttresses from the brim to the land.
## Its vertex colours tell the shader what is what: red = a light, green = has windows, blue = in the
## passage, alpha = how much daylight gets there. Its UVs are metres.

const BRIM: float = 2.4 # The terraces reach this many times the opening's radius.
const _COLLAR: float = 1.2 # The same for the outside of the collar.
const _BRIM_HEIGHT: float = 0.95 # Shares of the rock's depth.
const _FOOT_HEIGHT: float = 0.14
const _RIB: float = 0.94 # How far in the ribs of the passage reach, as a share of its radius.
const _SPOKES: int = 192
const _PANEL: float = 120.0 # The shader's panels, so that a whole number fits round every ring.

var radius: float = 5000.0 # From the centre line to the tube wall.
@warning_ignore("shadowed_global_identifier") var seed: int = 0
var rock_depth: float = 700.0
var rock_scale: float = 3600.0
var rock_rings: int = 112
var opening: float = 0.0 # Radius of the opening. 0 = plain rock.
var passage: float = 0.0 # How far the passage goes back behind the start.
var terraces: int = 5
var buttresses: int = 8

var rock: ArrayMesh
var works: ArrayMesh

var _noise: FastNoiseLite
var _vertices: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _colors: PackedColorArray = PackedColorArray()
var _uvs: PackedVector2Array = PackedVector2Array()
var _indices: PackedInt32Array = PackedInt32Array()
var _shade: float = 1.0 # For the start of the next ring only.


## How far down the Way the collar round the opening stands.
static func collar_height(depth: float) -> float:
	return depth * 0.4


## How far inside the opening's radius the ribs of the passage reach.
static func clear_radius(opening_radius: float) -> float:
	return opening_radius * _RIB


func build() -> void:
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_noise.fractal_octaves = 3
	_noise.frequency = 1.0 / rock_scale
	_noise.seed = seed * 31 + 7
	_build_rock()
	if opening > 0.0:
		_build_round()
		for i: int in buttresses:
			_build_buttress(TAU * float(i) / float(buttresses))
		works = _to_mesh()


# ---------------------------------------------------------------- rock

## How far the rock bulges into the Way at a place on the wall. Round the opening it calms down, so
## that the brim always stands clear of it.
func _rock_height(x: float, y: float) -> float:
	var h: float = _noise.get_noise_2d(x, y) * 0.5 + 0.5
	if opening > 0.0:
		var brim: float = opening * BRIM
		h = lerpf(0.45 + h * 0.3, h, smoothstep(brim, brim + opening, sqrt(x * x + y * y)))
	return clampf(h, 0.0, 0.97) * rock_depth


## Rings of squares, pushed out into the Way by noise. They reach a little past the tube wall, and
## the ground runs into them.
func _build_rock() -> void:
	var spokes: int = rock_rings * 4
	var vw: int = spokes + 1
	var from: float = opening * (BRIM + 0.02)
	var vertices: PackedVector3Array = PackedVector3Array()
	vertices.resize((rock_rings + 1) * vw)
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(vertices.size())
	var reach: float = radius / float(rock_rings)
	for ring: int in rock_rings + 1:
		var r: float = lerpf(from, radius * 1.02, float(ring) / float(rock_rings))
		for k: int in vw:
			var p: Vector3 = WayFrame.point(TAU * float(k % spokes) / float(spokes), r, 0.0)
			p.z = _rock_height(p.x, p.y)
			vertices[ring * vw + k] = p
			normals[ring * vw + k] = Vector3(_rock_height(p.x - reach, p.y) - _rock_height(p.x + reach, p.y),
					_rock_height(p.x, p.y - reach) - _rock_height(p.x, p.y + reach), 2.0 * reach).normalized()
	var indices: PackedInt32Array = PackedInt32Array()
	for ring: int in rock_rings:
		for k: int in spokes:
			var a: int = ring * vw + k
			indices.append_array([a, a + 1, a + vw, a + 1, a + vw + 1, a + vw])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	rock = ArrayMesh.new()
	rock.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


# ---------------------------------------------------------------- stonework

## Everything that goes right round: an outline of points (distance from the centre line, distance
## down the Way), followed from the brim inwards and back to the end of the passage.
func _build_round() -> void:
	var stone: Color = Color(0.0, 0.0, 0.0)
	var windows: Color = Color(0.0, 1.0, 0.0)
	var light: Color = Color(1.0, 0.0, 0.0)
	var inside: Color = Color(0.0, 0.0, 1.0)
	var brim: float = opening * BRIM
	var top: float = rock_depth * _BRIM_HEIGHT
	var foot: float = rock_depth * _FOOT_HEIGHT
	var collar: float = opening * _COLLAR
	var strip: float = opening * 0.016
	var at: Vector2 = Vector2(brim * 1.04, 0.0)
	at = _ring(at, Vector2(at.x, top), stone)
	at = _ring(at, Vector2(brim * 0.985 + strip, top), stone)
	at = _ring(at, Vector2(at.x - strip, top), light)
	var tread: float = (at.x - collar) / float(terraces)
	var drop: float = (top - foot) / float(terraces)
	for i: int in terraces:
		at = _ring(at, Vector2(at.x, at.y - drop), windows)
		var inner: float = at.x - tread
		_shade = 0.45 # Darker at the foot of the step.
		if i < terraces - 1:
			at = _ring(at, Vector2(inner + strip, at.y), stone)
			at = _ring(at, Vector2(inner, at.y), light)
		else:
			at = _ring(at, Vector2(inner, at.y), stone)
	at = _ring(at, Vector2(at.x, collar_height(rock_depth)), windows)
	at = _ring(at, Vector2(opening + strip * 2.0, at.y), stone)
	at = _ring(at, Vector2(opening, at.y), light)
	# The passage: a rib every so often, with a light round the inside of it.
	var length: float = at.y + passage
	var bays: int = maxi(roundi(length / (opening * 0.6)), 1)
	var bay: float = length / float(bays)
	var rib: float = opening * _RIB
	var thick: float = minf(bay * 0.12, opening * 0.06)
	for i: int in bays:
		var next: float = at.y - bay
		at = _ring(at, Vector2(opening, next + thick * 3.0), inside)
		at = _ring(at, Vector2(rib, at.y), inside)
		at = _ring(at, Vector2(rib, at.y - thick), inside)
		at = _ring(at, Vector2(rib, at.y - thick), Color(1.0, 0.0, 1.0))
		at = _ring(at, Vector2(rib, at.y - thick), inside)
		at = _ring(at, Vector2(opening, at.y), inside)


## One stretch of the outline, turned right round the centre line. Gives back its end.
func _ring(from: Vector2, to: Vector2, color: Color) -> Vector2:
	var along: Vector2 = (to - from).normalized()
	var first: int = _vertices.size()
	var around: float = maxf(roundf(TAU * (from.x + to.x) * 0.5 / _PANEL), 1.0) * _PANEL
	for k: int in _SPOKES + 1:
		var share: float = float(k) / float(_SPOKES)
		var angle: float = TAU * float(k % _SPOKES) / float(_SPOKES)
		var normal: Vector3 = WayFrame.point(angle, along.y, -along.x)
		_add(WayFrame.point(angle, from.x, from.y), normal, Color(color, _shade), Vector2(share * around, 0.0))
		_add(WayFrame.point(angle, to.x, to.y), normal, color, Vector2(share * around, from.distance_to(to)))
	_shade = 1.0
	for k: int in _SPOKES:
		var a: int = first + k * 2
		_indices.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	return to


## A buttress from the brim down to the land, wider at its foot, with a lit shaft up the middle.
func _build_buttress(angle: float) -> void:
	var stone: Color = Color(0.0, 0.0, 0.0)
	var windows: Color = Color(0.0, 1.0, 0.0)
	var light: Color = Color(1.0, 0.0, 0.0)
	var top: float = opening * BRIM * 1.03
	var foot: float = radius * 1.02
	# Across at the brim and at the foot, and how far it stands out at each.
	var half: Vector2 = Vector2(opening * 0.10, opening * 0.17)
	var out: Vector2 = Vector2.ONE * rock_depth # Clear of the rock all the way.
	var shaft: Vector2 = Vector2.ONE * opening * 0.014
	var none: Vector2 = Vector2.ZERO
	_face(angle, top, foot, -half, none, -half, out, windows)
	_face(angle, top, foot, -half, out, -shaft, out, stone)
	_face(angle, top, foot, -shaft, out, shaft, out, light)
	_face(angle, top, foot, shaft, out, half, out, stone)
	_face(angle, top, foot, half, out, half, none, windows)


## One long face of a buttress, between two edges. Each edge is metres across and metres out, given
## as x at the brim and y at the foot.
func _face(angle: float, top: float, foot: float, across_a: Vector2, out_a: Vector2, across_b: Vector2, out_b: Vector2, color: Color) -> void:
	var side: Vector3 = WayFrame.point(angle + PI * 0.5, 1.0, 0.0)
	var down: Vector3 = WayFrame.point(angle, 1.0, 0.0)
	var a: Vector3 = down * top + side * across_a.x + Vector3.BACK * out_a.x
	var b: Vector3 = down * top + side * across_b.x + Vector3.BACK * out_b.x
	var c: Vector3 = down * foot + side * across_a.y + Vector3.BACK * out_a.y
	var d: Vector3 = down * foot + side * across_b.y + Vector3.BACK * out_b.y
	var normal: Vector3 = (c - a).cross(d - a).normalized()
	var first: int = _vertices.size()
	_add(a, normal, color, Vector2(0.0, 0.0))
	_add(b, normal, color, Vector2(a.distance_to(b), 0.0))
	_add(c, normal, color, Vector2(0.0, foot - top))
	_add(d, normal, color, Vector2(c.distance_to(d), foot - top))
	_indices.append_array([first, first + 1, first + 2, first + 1, first + 3, first + 2])


func _add(p: Vector3, normal: Vector3, color: Color, uv: Vector2) -> void:
	_vertices.append(p)
	_normals.append(normal)
	_colors.append(color)
	_uvs.append(uv)


func _to_mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
