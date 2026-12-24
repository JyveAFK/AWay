class_name WayRingWalls
extends Node3D
## A Ringworld's walls and roof, which hold its air in: straight walls along both edges of the land, and from their
## tops a clear arched roof, with ribs up the walls and over the roof to show how large it all is. Put it under a WayRing.
## It also sets how high you can fly: near the roof and the walls you climb or approach more and more slowly, and never
## get out. That stays with the roof off.
##
## It is one piece, some eight ribs long, shown many times round the ring.

@export_group("Walls")
## Metres from the ground's lowest level to the top of the walls.
@export_range(500.0, 50000.0, 100.0) var wall_height: float = 4000.0
@export var wall_color: Color = Color(0.46, 0.49, 0.53)

@export_group("Roof")
## OFF = open sky above the walls. The limit to how high you can fly stays.
@export var roof: bool = false
## Metres from the ground's lowest level to the roof, over the middle of the land.
@export_range(1000.0, 100000.0, 100.0) var roof_height: float = 15000.0
## How much the glass shows where you look at it at a slant. 0 = only the ribs and frames show.
@export_range(0.0, 1.0) var sheen: float = 0.22
@export var sheen_color: Color = Color(0.80, 0.90, 1.0)
## How much the thin frames between the panes show. 0 = none.
@export_range(0.0, 1.0) var pane_strength: float = 0.35

@export_group("Ribs")
## About how many metres from one rib to the next: a whole number of them fits round the ring.
@export_range(1000.0, 100000.0, 100.0) var rib_spacing: float = 12500.0
## Metres round the ring, and how far they stand out from the wall and roof.
@export_range(10.0, 2000.0) var rib_width: float = 220.0
@export_range(10.0, 2000.0) var rib_depth: float = 350.0
## The ribs grow out of the walls on the way up, so that nothing stands in the way below. They begin this many metres
## above the walkway, and stand out fully at the second. You can get right up to the wall below the first.
@export_range(0.0, 5000.0, 10.0) var rib_foot: float = 200.0
@export_range(10.0, 10000.0, 10.0) var rib_full: float = 1800.0
@export var rib_color: Color = Color(0.60, 0.63, 0.66)
## Metres away up to which ribs are solid things. Further off they are painted on the walls and roof.
@export_range(10000.0, 500000.0, 1000.0) var rib_reach: float = 90000.0

@export_group("Flying")
## Metres from the roof at which climbing begins to slow down, and from the walls at which nearing them does.
## Near the ground you slow down only just before the wall.
@export_range(100.0, 20000.0, 100.0) var slow_distance: float = 4000.0

const _RIBS: int = 8 # In one piece.
const _STEPS: int = 4 # Round, from rib to rib. Even, so that there is a row of points under the middle of each rib.
const _ACROSS: int = 64 # Over the roof.
const _RISE: int = 12 # Parts of a rib where it grows out of the wall.
const _FOOT: float = -300.0 # The walls begin this far below the ground's lowest level.

var _ring: WayRing
var _wall_material: ShaderMaterial = ShaderMaterial.new()
var _roof_materials: Array[ShaderMaterial] = [ShaderMaterial.new(), ShaderMaterial.new()] # From below, and from outside.
var _pieces: Array[Node3D] = []
var _half: float = 0.0 # From the middle of the land to the walls.
var _spacing: float = 0.0 # From rib to rib, as it fits.
var _rib_from: float = 0.0 # Metres up between which the ribs grow out of the walls.
var _rib_to: float = 0.0
# The piece being made.
var _vertices: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _colours: PackedColorArray = PackedColorArray()
var _uvs: PackedVector2Array = PackedVector2Array()
var _sinks: PackedFloat32Array = PackedFloat32Array() # CUSTOM0: see way_ring_wall.gdshader.
var _indices: PackedInt32Array = PackedInt32Array()


func _ready() -> void:
	_ring = get_parent() as WayRing
	if _ring == null:
		push_warning("WayRingWalls: put this node under a WayRing.")
		return
	_wall_material.shader = load("res://addons/way/shaders/way_ring_wall.gdshader")
	_roof_materials[0].shader = load("res://addons/way/shaders/way_ring_roof.gdshader")
	_roof_materials[0].render_priority = 1 # Over the light in the middle and all else inside.
	_roof_materials[1].shader = load("res://addons/way/shaders/way_ring_roof_outside.gdshader")
	_roof_materials[1].render_priority = -1
	for m: ShaderMaterial in [_wall_material, _roof_materials[0], _roof_materials[1]]:
		_ring.add_material(m)
	_ring.origin_shifted.connect(func(_offset: Vector3) -> void: _place())
	rebuild()


## Makes everything again. Call it after changing sizes while running.
func rebuild() -> void:
	for piece: Node3D in _pieces:
		remove_child(piece)
		piece.queue_free()
	_pieces.clear()
	_half = _ring.get_half_width() - 1.0 # Just inside the edge of the land.
	var round_ring: float = TAU * _ring.get_radius()
	var count: int = maxi(roundi(round_ring / rib_spacing / float(_RIBS)), 3)
	_spacing = round_ring / float(count * _RIBS)
	var settings: WayRingSettings = _ring.settings
	var floor_height: float = settings.walkway_height if settings.has_ridge() else 0.0
	_rib_from = minf(floor_height + rib_foot, wall_height * 0.8)
	_rib_to = clampf(floor_height + rib_full, _rib_from + 10.0, wall_height)
	_ring.set_shell(wall_height, get_roof_height(), rib_depth + 150.0, slow_distance, _rib_from, _rib_to)

	var walls: ArrayMesh = _make_walls()
	var ribs: ArrayMesh = _make_ribs()
	var glass: ArrayMesh = _make_roof() if roof else null
	for i: int in count:
		var piece: Node3D = Node3D.new()
		add_child(piece)
		_pieces.append(piece)
		_show(piece, walls, _wall_material)
		var solid: MeshInstance3D = _show(piece, ribs, _wall_material)
		solid.visibility_range_end = rib_reach + float(_RIBS) * _spacing + _half
		if roof:
			for m: ShaderMaterial in _roof_materials:
				_show(piece, glass, m)
	_place()
	push_look()


## Sends the settings to the shaders. Call it after changing colours and the like while running.
func push_look() -> void:
	for m: ShaderMaterial in [_wall_material, _roof_materials[0], _roof_materials[1]]:
		m.set_shader_parameter("rib_color", rib_color)
		m.set_shader_parameter("rib_spacing", _spacing)
		m.set_shader_parameter("rib_width", rib_width)
	_wall_material.set_shader_parameter("wall_color", wall_color)
	_wall_material.set_shader_parameter("rib_reach", rib_reach)
	_wall_material.set_shader_parameter("panel_size", Vector2(_spacing / 16.0, 500.0))
	for m: ShaderMaterial in _roof_materials:
		m.set_shader_parameter("sheen", sheen)
		m.set_shader_parameter("sheen_color", sheen_color)
		m.set_shader_parameter("pane_strength", pane_strength)
		m.set_shader_parameter("pane_size", Vector2(_spacing / 4.0, _half / 8.0))


## Metres up to the roof in the middle: never lower than the walls.
func get_roof_height() -> float:
	return maxf(roof_height, wall_height + 100.0)


func _show(piece: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var shown: MeshInstance3D = MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = material
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_child(shown)
	return shown


## Each piece hangs from its own middle, on the ground, as the ring's hub is too far away for fine numbers.
func _place() -> void:
	for i: int in _pieces.size():
		var angle: float = TAU * float(i) / float(_pieces.size())
		_pieces[i].transform = Transform3D(WayFrame.basis_at(angle), _ring.point(angle, _ring.get_radius(), -_ring.get_origin()))


# ---------------------------------------------------------------- making a piece

## A point of the piece: metres round from its start, metres up, and metres from the middle of the land.
func _at(around: float, up: float, along: float) -> Vector3:
	var radius: float = _ring.get_radius()
	return WayFrame.point((around - float(_RIBS) * _spacing * 0.5) / radius, radius - up, along, Vector2(0.0, radius))


## The same for a direction: straight round, up and along there.
func _facing(around: float, direction: Vector3) -> Vector3:
	return WayFrame.basis_at((around - float(_RIBS) * _spacing * 0.5) / _ring.get_radius()) * direction


## Four corners in order round the edge, seen from the side their normals point to.
func _add_quad(corners: Array[Vector3], normals: Array[Vector3], uvs: Array[Vector2], colour: Color, sinks: Array[Vector3] = []) -> void:
	var first: int = _vertices.size()
	for i: int in 4:
		_vertices.append(corners[i])
		_normals.append(normals[i])
		_uvs.append(uvs[i])
		_colours.append(colour)
		var sink: Vector3 = sinks[i] if not sinks.is_empty() else Vector3.ZERO
		_sinks.append_array([sink.x, sink.y, sink.z])
	var turned: bool = (corners[1] - corners[0]).cross(corners[2] - corners[0]).dot(normals[0]) > 0.0 # Fronts are clockwise.
	_indices.append_array([first, first + 2, first + 1, first, first + 3, first + 2] if turned else [first, first + 1, first + 2, first, first + 2, first + 3])


func _finish_mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colours
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_CUSTOM0] = _sinks
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_vertices = PackedVector3Array()
	_normals = PackedVector3Array()
	_colours = PackedColorArray()
	_uvs = PackedVector2Array()
	_sinks = PackedFloat32Array()
	_indices = PackedInt32Array()
	return mesh


## Both walls, with a beam along the top of each.
func _make_walls() -> ArrayMesh:
	var beam: float = rib_depth * 0.7
	# Metres up and in from the wall, going up it, and which way each strip faces: up and in.
	var line: Array[Vector2] = [Vector2(_FOOT, 0.0), Vector2(wall_height - beam, 0.0), Vector2(wall_height - beam, beam), Vector2(wall_height, beam), Vector2(wall_height, 0.0)]
	var faces: Array[Vector2] = [Vector2(0.0, 1.0), Vector2(-1.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 0.0)]
	for i: int in _RIBS * _STEPS:
		var from: float = float(i) * _spacing / float(_STEPS)
		var to: float = float(i + 1) * _spacing / float(_STEPS)
		for side: float in [-1.0, 1.0]:
			for k: int in faces.size():
				var a: Vector2 = line[k]
				var b: Vector2 = line[k + 1]
				var normal: Vector3 = _facing((from + to) * 0.5, Vector3(0.0, faces[k].x, -side * faces[k].y))
				_add_quad([_at(from, a.x, side * (_half - a.y)), _at(from, b.x, side * (_half - b.y)), _at(to, b.x, side * (_half - b.y)), _at(to, a.x, side * (_half - a.y))],
						[normal, normal, normal, normal], [Vector2(from, a.x), Vector2(from, b.x), Vector2(to, b.x), Vector2(to, a.x)],
						Color.BLACK if k == 0 else Color.WHITE)
	return _finish_mesh()


## Points over the roof from one wall to the other, as metres along and up.
func _roof_line() -> PackedVector2Array:
	var line: PackedVector2Array = PackedVector2Array()
	for k: int in _ACROSS + 1:
		var turn: float = PI * float(k) / float(_ACROSS)
		line.append(Vector2(-cos(turn) * _half, wall_height + sin(turn) * (get_roof_height() - wall_height)))
	return line


## Which way is in, square to the roof at a point of the line, as along and up.
func _roof_normal(p: Vector2) -> Vector2:
	var rise: float = get_roof_height() - wall_height
	return -Vector2(p.x / (_half * _half), (p.y - wall_height) / (rise * rise)).normalized()


func _make_roof() -> ArrayMesh:
	var line: PackedVector2Array = _roof_line()
	var across: PackedFloat32Array = [0.0]
	for k: int in _ACROSS:
		across.append(across[k] + line[k].distance_to(line[k + 1]))
	var middle: float = across[_ACROSS] * 0.5 # Panes count from the middle, so both sides are alike.
	for i: int in _RIBS * _STEPS:
		var from: float = float(i) * _spacing / float(_STEPS)
		var to: float = float(i + 1) * _spacing / float(_STEPS)
		for k: int in _ACROSS:
			var a: Vector2 = line[k]
			var b: Vector2 = line[k + 1]
			var na: Vector2 = _roof_normal(a)
			var nb: Vector2 = _roof_normal(b)
			_add_quad([_at(from, a.y, a.x), _at(from, b.y, b.x), _at(to, b.y, b.x), _at(to, a.y, a.x)],
					[_facing(from, Vector3(0.0, na.y, na.x)), _facing(from, Vector3(0.0, nb.y, nb.x)), _facing(to, Vector3(0.0, nb.y, nb.x)), _facing(to, Vector3(0.0, na.y, na.x))],
					[Vector2(from, across[k] - middle), Vector2(from, across[k + 1] - middle), Vector2(to, across[k + 1] - middle), Vector2(to, across[k] - middle)], Color.WHITE)
	return _finish_mesh()


## Points up the wall on one side (-1 or 1) where the rib there grows out of it.
func _rise_line(side: float) -> PackedVector2Array:
	var line: PackedVector2Array = PackedVector2Array()
	for k: int in _RISE + 1:
		line.append(Vector2(side * _half, lerpf(_rib_from, _rib_to, float(k) / float(_RISE))))
	return line


## How many metres a rib stands out at a point of its line.
func _depth_at(p: Vector2) -> float:
	return rib_depth * _ring.rib_share(p.y) if p.y < wall_height - 0.5 else rib_depth


## The ribs: up one wall, over the roof if there is one, and down the other wall.
func _make_ribs() -> ArrayMesh:
	var lines: Array[PackedVector2Array] = []
	var one: PackedVector2Array = _rise_line(-1.0)
	var other: PackedVector2Array = _rise_line(1.0)
	other.reverse()
	if roof:
		one.append_array(_roof_line())
		one.append_array(other)
		lines.append(one)
	else:
		one.append(Vector2(-_half, wall_height))
		other.insert(0, Vector2(_half, wall_height))
		lines.append(one)
		lines.append(other)
	for r: int in _RIBS:
		var middle: float = (float(r) + 0.5) * _spacing
		for line: PackedVector2Array in lines:
			var gone: float = 0.0
			for k: int in line.size() - 1:
				if line[k].distance_to(line[k + 1]) < 0.01:
					continue # They stand out fully only at the top of the wall.
				_add_rib_part(middle, line[k], line[k + 1], gone)
				gone += line[k].distance_to(line[k + 1])
			if not roof: # Close the top.
				var top: Vector2 = line[0] if line[0].y > line[1].y else line[line.size() - 1]
				var back: Vector3 = _facing(middle, Vector3(0.0, 0.0, signf(top.x) * rib_depth))
				var up: Vector3 = _facing(middle, Vector3.UP)
				var from: Vector3 = _at(middle - rib_width * 0.5, top.y, top.x)
				var to: Vector3 = _at(middle + rib_width * 0.5, top.y, top.x)
				_add_quad([from, from - back, to - back, to], [up, up, up, up], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO],
						Color.WHITE, [Vector3.ZERO, back, back, Vector3.ZERO])
	return _finish_mesh()


## From a to b on the line, gone = metres along the rib at a.
func _add_rib_part(middle: float, a: Vector2, b: Vector2, gone: float) -> void:
	var in_a: Vector2 = Vector2(-signf(a.x), 0.0) if a.y <= wall_height + 0.5 else _roof_normal(a)
	var in_b: Vector2 = Vector2(-signf(b.x), 0.0) if b.y <= wall_height + 0.5 else _roof_normal(b)
	var deep_a: Vector3 = _facing(middle, Vector3(0.0, in_a.y, in_a.x))
	var deep_b: Vector3 = _facing(middle, Vector3(0.0, in_b.y, in_b.x))
	var from_uv: Vector2 = Vector2(0.0, gone)
	var to_uv: Vector2 = Vector2(0.0, gone + a.distance_to(b))
	var uvs: Array[Vector2] = [from_uv, to_uv, to_uv, from_uv]
	var depth_a: float = _depth_at(a)
	var depth_b: float = _depth_at(b)
	var sink_a: Vector3 = -deep_a * depth_a
	var sink_b: Vector3 = -deep_b * depth_b
	# The front leans where the rib grows out of the wall.
	var lean: float = (depth_b - depth_a) / a.distance_to(b)
	var front_a: Vector3 = (deep_a - _facing(middle, Vector3(0.0, (b.y - a.y), (b.x - a.x)).normalized()) * lean).normalized()
	var front_b: Vector3 = (deep_b - _facing(middle, Vector3(0.0, (b.y - a.y), (b.x - a.x)).normalized()) * lean).normalized()
	var edges: Array[Vector3] = []
	for side: float in [-1.0, 1.0]:
		var around: float = middle + side * rib_width * 0.5
		var from: Vector3 = _at(around, a.y, a.x)
		var to: Vector3 = _at(around, b.y, b.x)
		var out: Vector3 = _facing(middle, Vector3(side, 0.0, 0.0))
		_add_quad([from, to, to - sink_b, from - sink_a], [out, out, out, out], uvs, Color.WHITE, [Vector3.ZERO, Vector3.ZERO, sink_b, sink_a])
		edges.append(from - sink_a)
		edges.append(to - sink_b)
	_add_quad([edges[0], edges[1], edges[3], edges[2]], [front_a, front_b, front_b, front_a], uvs, Color.WHITE, [sink_a, sink_b, sink_b, sink_a])
