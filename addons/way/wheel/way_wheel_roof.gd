class_name WayWheelRoof
extends Node3D
## The ribs up a wheel station's side walls, and the glass roof that closes it. With the roof off the wheel is open to space, the ribs end
## above the walls, and you can fly up to the hub and out over the walls. Closed, the way out is through the hatches. Put it under a WayWheel. It is one piece, a few ribs long, shown many times round the wheel.

## OFF = open. Set it before the start, or call rebuild().
@export var roof: bool = false
## How far the middle of the roof is above the top of the walls, as a share of the section's size.
@export_range(0.05, 2.0, 0.01) var roof_rise: float = 0.55
## How much the glass shows where you look at it at a slant, and its colour.
@export_range(0.0, 1.0) var sheen: float = 0.5
@export var sheen_color: Color = Color(1.0, 0.80, 0.50)
## How much the thin frames between the panes show. 0 = none.
@export_range(0.0, 1.0) var pane_strength: float = 0.5
## Openings in the roof, evenly spread round the wheel, to fly out and in through. 0 = none.
@export_range(0, 64) var hatches: int = 6

@export_group("Ribs")
## From one rib to the next, their width, and how far they stand out, as shares of the section's size.
@export_range(0.1, 5.0, 0.01) var rib_spacing: float = 0.9
@export_range(0.005, 0.5, 0.005) var rib_width: float = 0.045
@export_range(0.005, 0.5, 0.005) var rib_depth: float = 0.055
@export var rib_color: Color = Color(0.93, 0.91, 0.90)

const _RIBS: int = 4 # In one piece.
const _STEPS: int = 4 # Parts of the roof from rib to rib.
const _ACROSS: int = 32 # And over it.
const _HATCH_STEPS: int = 2 # Parts of the roof round the wheel that a hatch takes: see WayWheelShape.get_hatch_half().

var _wheel: WayWheel
var _s: WayWheelSettings
var _roof_materials: Array[ShaderMaterial] = [ShaderMaterial.new(), ShaderMaterial.new()] # From below, and from outside.
var _pieces: Array[Node3D] = []
var _shape: WayWheelShape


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
	_shape = _wheel.get_shape()
	_shape.set_ribs(rib_spacing, rib_width, rib_depth)
	_shape.set_roof(get_rise() if roof else 0.0, hatches if roof else 0)
	var ribs: ArrayMesh = _make_ribs()
	var glass: ArrayMesh = _make_roof(false) if roof else null
	var open_glass: ArrayMesh = _make_roof(true) if roof else null
	var frame: ArrayMesh = _make_frame() if roof else null
	for i: int in _shape.pieces:
		var piece: Node3D = Node3D.new()
		add_child(piece)
		_pieces.append(piece)
		_show(piece, ribs, _wheel.wall_material)
		if roof:
			var has_hatch: bool = _shape.hatches.has(i)
			for m: ShaderMaterial in _roof_materials:
				_show(piece, open_glass if has_hatch else glass, m)
			if has_hatch:
				_show(piece, frame, _wheel.hull_material)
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
		m.set_shader_parameter("rib_spacing", _shape.spacing)
		m.set_shader_parameter("rib_width", rib_width * _s.get_section())
		m.set_shader_parameter("sheen", sheen)
		m.set_shader_parameter("sheen_color", sheen_color)
		m.set_shader_parameter("pane_strength", pane_strength)
		m.set_shader_parameter("pane_line", _s.get_section() * 0.006)
		m.set_shader_parameter("pane_size", Vector2(_shape.spacing / 4.0, _s.get_half_width() / 6.0))


func _show(piece: Node3D, mesh: Mesh, material: Material) -> void:
	var shown: MeshInstance3D = MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = material
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_child(shown)


func _place() -> void:
	_wheel.place_pieces(_pieces)


# ---------------------------------------------------------------- making a piece

## Points over the roof from one wall to the other.
func _roof_line() -> PackedVector2Array:
	@warning_ignore("integer_division")
	var line: PackedVector2Array = _shape.roof_line(_ACROSS / 2)
	var all: PackedVector2Array = PackedVector2Array()
	for k: int in range(line.size() - 1, 0, -1):
		all.append(Vector2(-line[k].x, line[k].y))
	all.append_array(line)
	return all


## Up the wall towards +Z, and with the roof off as high as the hull's edge.
func _wall_line() -> PackedVector2Array:
	var line: PackedVector2Array = _shape.wall_line()
	if not roof:
		line.append(line[line.size() - 1] + Vector2(0.0, _s.get_section() * 0.02))
	return line


func _in_hatch(i: int, k: int) -> bool:
	return absi(2 * i + 1 - _RIBS * _STEPS) < _HATCH_STEPS and absi(2 * k + 1 - _ACROSS) < 2 * WayWheelShape.HATCH_CELLS


func _make_roof(hatch: bool) -> ArrayMesh:
	var made: SurfaceTool = SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line: PackedVector2Array = _roof_line()
	var shape: WayWheelMesh = _start_mesh()
	var gone: PackedFloat32Array = [0.0]
	for k: int in _ACROSS:
		gone.append(gone[k] + line[k].distance_to(line[k + 1]))
	var steps: int = _RIBS * _STEPS
	for i: int in steps + 1:
		var around: float = (float(i) / float(_STEPS) - float(_RIBS) * 0.5) * _shape.spacing
		for k: int in _ACROSS + 1:
			var lean: Vector2 = line[mini(k + 1, _ACROSS)] - line[maxi(k - 1, 0)]
			made.set_normal(WayFrame.basis_at(around / _wheel.get_radius()) * Vector3(0.0, -lean.x, lean.y).normalized()) # Inwards.
			made.set_uv(Vector2(float(i) / float(_STEPS) * _shape.spacing, gone[k] - gone[_ACROSS] * 0.5))
			made.add_vertex(shape.at(around, line[k]))
	for i: int in steps:
		for k: int in _ACROSS:
			if hatch and _in_hatch(i, k):
				continue
			var a: int = i * (_ACROSS + 1) + k
			var b: int = a + _ACROSS + 1
			for v: int in [a, a + 1, b, a + 1, b + 1, b]: # Seen from below.
				made.add_index(v)
	return made.commit()


func _start_mesh() -> WayWheelMesh:
	return WayWheelMesh.new(_wheel.get_radius(), Vector2(0.0, _wheel.get_radius()))


## Bars that stand out from the walls, and from the roof if there is one.
func _make_ribs() -> ArrayMesh:
	var made: WayWheelMesh = _start_mesh()
	var one: PackedVector2Array = _wall_line()
	var other: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in one:
		other.append(Vector2(-p.x, p.y))
	var tag: Vector2 = Vector2(-1.0, 0.0) # Not a wall: see way_wheel_shell.gdshader.
	for r: int in _RIBS:
		var around: float = (float(r) + 0.5 - float(_RIBS) * 0.5) * _shape.spacing
		made.add_bar(around, one, 1.0, _shape.rib_half, _shape.rib_depth, tag, not roof)
		made.add_bar(around, other, -1.0, _shape.rib_half, _shape.rib_depth, tag, not roof)
		if roof:
			made.add_bar(around, _roof_line(), -1.0, _shape.rib_half, _shape.rib_depth, tag)
	return made.finish()


## The frame round a hatch, white with a line of light along its inside, above and below the glass.
func _make_frame() -> ArrayMesh:
	var made: WayWheelMesh = _start_mesh()
	var half: Vector2 = _shape.get_hatch_half()
	var thick: float = _shape.hatch_frame
	var line: PackedVector2Array = _roof_line()
	@warning_ignore("integer_division")
	var over: PackedVector2Array = line.slice(_ACROSS / 2 - WayWheelShape.HATCH_CELLS, _ACROSS / 2 + WayWheelShape.HATCH_CELLS + 1)
	for part: Array in [[thick, 0.0, WayWheelShape.Kind.WHITE], [thick * 0.35, -thick * 0.69, WayWheelShape.Kind.LIGHT]]:
		var deep: float = thick if part[2] == WayWheelShape.Kind.WHITE else thick * 0.35
		var tag: Vector2 = Vector2(part[2], 0.0)
		for side: float in [-1.0, 1.0]:
			var lifted: PackedVector2Array = PackedVector2Array()
			for p: Vector2 in over:
				lifted.append(p + Vector2(0.0, deep))
			made.add_bar(side * (half.x + thick + part[1]), lifted, -1.0, part[0], deep * 2.0, tag, true)
			for i: int in _HATCH_STEPS:
				var from: float = lerpf(-half.x - thick * 2.0, half.x + thick * 2.0, float(i) / float(_HATCH_STEPS))
				var to: float = lerpf(-half.x - thick * 2.0, half.x + thick * 2.0, float(i + 1) / float(_HATCH_STEPS))
				var middle: Vector2 = Vector2(side * (half.y + thick + part[1]), over[0].y)
				var wide: float = part[0]
				var cut: Array[Vector2] = [middle + Vector2(-wide, -deep), middle + Vector2(-wide, deep), middle + Vector2(wide, deep), middle + Vector2(wide, -deep)]
				for c: int in 4:
					made.add_quad([made.at(from, cut[c]), made.at(to, cut[c]), made.at(to, cut[(c + 1) % 4]), made.at(from, cut[(c + 1) % 4])], made.at((from + to) * 0.5, middle), tag)
	return made.finish()
