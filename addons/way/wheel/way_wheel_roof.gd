class_name WayWheelRoof
extends Node3D
## The ribs up a wheel station's side walls, and the glass roof that closes it. With the roof off the wheel is open to space, the ribs end
## above the walls, and you can fly up to the hub. Put it under a WayWheel. It is one piece, a few ribs long, shown many times round the wheel.

## OFF = open. Set it before the start, or call rebuild().
@export var roof: bool = false
## How far the middle of the roof is above the top of the walls, as a share of the section's size.
@export_range(0.05, 2.0, 0.01) var roof_rise: float = 0.55
## How much the glass shows where you look at it at a slant, and its colour.
@export_range(0.0, 1.0) var sheen: float = 0.5
@export var sheen_color: Color = Color(1.0, 0.80, 0.50)
## How much the thin frames between the panes show. 0 = none.
@export_range(0.0, 1.0) var pane_strength: float = 0.5

@export_group("Ribs")
## From one rib to the next, their width, and how far they stand out, as shares of the section's size.
@export_range(0.1, 5.0, 0.01) var rib_spacing: float = 0.9
@export_range(0.005, 0.5, 0.005) var rib_width: float = 0.045
@export_range(0.005, 0.5, 0.005) var rib_depth: float = 0.055
@export var rib_color: Color = Color(0.93, 0.91, 0.90)

const _RIBS: int = 4 # In one piece.
const _STEPS: int = 4 # Parts of the roof from rib to rib.
const _ACROSS: int = 32 # And over it.
const _RISE: int = 9 # Parts of a rib up the wall.

var _wheel: WayWheel
var _s: WayWheelSettings
var _roof_materials: Array[ShaderMaterial] = [ShaderMaterial.new(), ShaderMaterial.new()] # From below, and from outside.
var _pieces: Array[Node3D] = []
var _spacing: float = 0.0 # As it fits.


func _ready() -> void:
	_wheel = get_parent() as WayWheel
	if _wheel == null:
		push_warning("WayWheelRoof: put this node under a WayWheel.")
		return
	_roof_materials[0].shader = load("res://addons/way/shaders/way_ring_roof.gdshader")
	_roof_materials[0].render_priority = 1 # Over the light in the middle and all else inside.
	_roof_materials[1].shader = load("res://addons/way/shaders/way_ring_roof_outside.gdshader")
	_roof_materials[1].render_priority = -1
	for m: ShaderMaterial in _roof_materials:
		_wheel.add_material(m)
	_wheel.origin_shifted.connect(func(_offset: Vector3) -> void: _place())
	rebuild()


## Makes everything again. Call it after changing sizes, or the roof, while running.
func rebuild() -> void:
	for piece: Node3D in _pieces:
		remove_child(piece)
		piece.queue_free()
	_pieces.clear()
	_s = _wheel.settings
	var count: int = maxi(roundi(_s.get_length() / (rib_spacing * _s.get_section()) / float(_RIBS)), 3)
	_spacing = _s.get_length() / float(count * _RIBS)
	_wheel.set_roof(get_rise() if roof else 0.0)
	var ribs: ArrayMesh = _make_ribs()
	var glass: ArrayMesh = _make_roof() if roof else null
	for i: int in count:
		var piece: Node3D = Node3D.new()
		add_child(piece)
		_pieces.append(piece)
		_show(piece, ribs, _wheel.wall_material)
		if roof:
			for m: ShaderMaterial in _roof_materials:
				_show(piece, glass, m)
	_place()
	push_look()


## Metres from the top of the walls to the middle of the roof.
func get_rise() -> float:
	return roof_rise * _s.get_section()


## Sends the settings to the shaders. Call it after changing colours and the like while running.
func push_look() -> void:
	var wall: ShaderMaterial = _wheel.wall_material as ShaderMaterial
	if wall != null:
		wall.set_shader_parameter("rib_color", rib_color)
		wall.set_shader_parameter("wall_height", _s.get_rim() - _s.get_top_terrace())
	for m: ShaderMaterial in _roof_materials:
		m.set_shader_parameter("rib_color", rib_color)
		m.set_shader_parameter("rib_spacing", _spacing)
		m.set_shader_parameter("rib_width", rib_width * _s.get_section())
		m.set_shader_parameter("sheen", sheen)
		m.set_shader_parameter("sheen_color", sheen_color)
		m.set_shader_parameter("pane_strength", pane_strength)
		m.set_shader_parameter("pane_line", _s.get_section() * 0.006)
		m.set_shader_parameter("pane_size", Vector2(_spacing / 4.0, _s.get_half_width() / 6.0))


func _show(piece: Node3D, mesh: Mesh, material: Material) -> void:
	var shown: MeshInstance3D = MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = material
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_child(shown)


func _place() -> void:
	for i: int in _pieces.size():
		var angle: float = TAU * (float(i) + 0.5) / float(_pieces.size())
		_pieces[i].transform = Transform3D(WayFrame.basis_at(angle), _wheel.point(angle, _wheel.get_radius(), -_wheel.get_origin()))


# ---------------------------------------------------------------- making a piece

## A point of the piece: metres round from its middle, and across and up in the cut there.
func _at(around: float, p: Vector2) -> Vector3:
	var radius: float = _wheel.get_radius()
	return WayFrame.point(around / radius, radius - p.y, p.x, Vector2(0.0, radius))


## Points over the roof from one wall to the other.
func _roof_line() -> PackedVector2Array:
	var line: PackedVector2Array = PackedVector2Array()
	for k: int in _ACROSS + 1:
		var turn: float = PI * float(k) / float(_ACROSS)
		line.append(Vector2(-cos(turn) * _s.get_half_width(), _s.get_rim() + sin(turn) * get_rise()))
	return line


## Up the wall towards +Z, and with the roof off a little above it.
func _wall_line() -> PackedVector2Array:
	var line: PackedVector2Array = PackedVector2Array()
	var section: float = _s.get_section()
	for k: int in _RISE + 1:
		var t: float = PI * 0.5 * float(k) / float(_RISE)
		line.append(Vector2(_s.get_foot() + section * _s.wall_curve * sin(t), _s.get_top_terrace() + section * _s.wall_height * (1.0 - cos(t))))
	if not roof:
		line.append(line[_RISE] + Vector2(0.0, section * 0.05))
	return line


func _make_roof() -> ArrayMesh:
	var made: SurfaceTool = SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line: PackedVector2Array = _roof_line()
	var gone: PackedFloat32Array = [0.0]
	for k: int in _ACROSS:
		gone.append(gone[k] + line[k].distance_to(line[k + 1]))
	var steps: int = _RIBS * _STEPS
	for i: int in steps + 1:
		var around: float = (float(i) / float(_STEPS) - float(_RIBS) * 0.5) * _spacing
		for k: int in _ACROSS + 1:
			var lean: Vector2 = line[mini(k + 1, _ACROSS)] - line[maxi(k - 1, 0)]
			made.set_normal(WayFrame.basis_at(around / _wheel.get_radius()) * Vector3(0.0, -lean.x, lean.y).normalized()) # Inwards.
			made.set_uv(Vector2(float(i) / float(_STEPS) * _spacing, gone[k] - gone[_ACROSS] * 0.5))
			made.add_vertex(_at(around, line[k]))
	for i: int in steps:
		for k: int in _ACROSS:
			var a: int = i * (_ACROSS + 1) + k
			var b: int = a + _ACROSS + 1
			for v: int in [a, a + 1, b, a + 1, b + 1, b]: # Seen from below.
				made.add_index(v)
	return made.commit()


## Bars that stand out from the walls, and from the roof if there is one.
func _make_ribs() -> ArrayMesh:
	var made: SurfaceTool = SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	var one: PackedVector2Array = _wall_line()
	var other: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in one:
		other.append(Vector2(-p.x, p.y))
	for r: int in _RIBS:
		var around: float = (float(r) + 0.5 - float(_RIBS) * 0.5) * _spacing
		_add_rib(made, around, one, 1.0)
		_add_rib(made, around, other, -1.0)
		if roof:
			_add_rib(made, around, _roof_line(), -1.0)
	return made.commit()


## side = 1 if inwards is to the left when going along the line, -1 if to the right.
func _add_rib(made: SurfaceTool, around: float, line: PackedVector2Array, side: float) -> void:
	var wide: float = rib_width * _s.get_section() * 0.5
	var deep: float = rib_depth * _s.get_section()
	var last: int = line.size() - 1
	var inner: PackedVector2Array = PackedVector2Array()
	for k: int in last + 1:
		var lean: Vector2 = (line[mini(k + 1, last)] - line[maxi(k - 1, 0)]).normalized()
		inner.append(line[k] + Vector2(-lean.y, lean.x) * side * deep)
	for k: int in last:
		var a: Vector2 = line[k]
		var b: Vector2 = line[k + 1]
		_add_quad(made, [_at(around - wide, inner[k]), _at(around - wide, inner[k + 1]), _at(around + wide, inner[k + 1]), _at(around + wide, inner[k])], _at(around, (a + b) * 0.5))
		for turned: float in [-1.0, 1.0]:
			_add_quad(made, [_at(around + turned * wide, a), _at(around + turned * wide, b), _at(around + turned * wide, inner[k + 1]), _at(around + turned * wide, inner[k])], _at(around, (a + inner[k + 1]) * 0.5))
	if not roof:
		_add_quad(made, [_at(around - wide, line[last]), _at(around - wide, inner[last]), _at(around + wide, inner[last]), _at(around + wide, line[last])], _at(around, line[last - 1]))


## Four corners round the edge of a flat side that faces away from `behind`.
func _add_quad(made: SurfaceTool, corners: Array[Vector3], behind: Vector3) -> void:
	var normal: Vector3 = (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized()
	var turned: bool = normal.dot(corners[0] - behind) > 0.0 # Fronts are clockwise.
	for i: int in ([0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]):
		made.set_normal(normal if turned else -normal)
		made.set_uv2(Vector2(-1.0, 0.0)) # Not a wall: see way_wheel_shell.gdshader.
		made.add_vertex(corners[i])
