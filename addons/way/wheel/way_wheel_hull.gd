class_name WayWheelHull
extends Node3D
## The metal hull round the outside of a wheel station, with a frame at every rib, and rows of windows. Put it under a WayWheel, after WayWheelRoof.
## It is one piece, four ribs long, shown many times round the wheel. Its colours are the wheel's hull_material.

## How far it reaches below the river banks, as a share of the section's size.
@export_range(0.3, 2.0, 0.01) var depth: float = 0.5
@export_group("Frames")
## Their width, and how far they stand out, as shares of the section's size.
@export_range(0.005, 0.5, 0.005) var frame_width: float = 0.06
@export_range(0.0, 0.2, 0.005) var frame_depth: float = 0.03

const _STEPS: int = 16 # Parts of a piece round the wheel.

var _wheel: WayWheel
var _pieces: Array[MeshInstance3D] = []


func _ready() -> void:
	_wheel = get_parent() as WayWheel
	if _wheel == null:
		push_warning("WayWheelHull: put this node under a WayWheel.")
		return
	_wheel.origin_shifted.connect(func(_offset: Vector3) -> void: _wheel.place_pieces(_pieces))
	rebuild()


## Makes everything again. Call it after changing sizes while running, also those of the ribs.
func rebuild() -> void:
	var shape: WayWheelShape = _wheel.get_shape()
	var section: float = (_wheel.settings as WayWheelSettings).get_section()
	shape.frame_half = frame_width * section * 0.5
	shape.frame_depth = frame_depth * section
	shape.set_hull(depth)
	for piece: MeshInstance3D in _pieces:
		remove_child(piece)
		piece.queue_free()
	_pieces.clear()
	var mesh: ArrayMesh = _make()
	for i: int in shape.pieces:
		var piece: MeshInstance3D = MeshInstance3D.new()
		piece.mesh = mesh
		piece.material_override = _wheel.hull_material
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(piece)
		_pieces.append(piece)
	_wheel.place_pieces(_pieces)
	_wheel.push_hull_look()


func _make() -> ArrayMesh:
	var shape: WayWheelShape = _wheel.get_shape()
	var radius: float = _wheel.get_radius()
	var made: WayWheelMesh = WayWheelMesh.new(radius, Vector2(0.0, radius))
	for side: float in [1.0, -1.0]:
		var line: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in shape.hull:
			line.append(Vector2(p.x * side, p.y))
		made.add_sweep(line, shape.hull_kinds, side, -shape.spacing * 2.0, shape.spacing * 2.0, _STEPS, radius)
		if shape.frame_depth > 0.0:
			for r: int in 4:
				made.add_bar((float(r) - 1.5) * shape.spacing, line.slice(WayWheelShape.BARE), side, shape.frame_half, shape.frame_depth, Vector2(WayWheelShape.Kind.WHITE, 0.0))
	return made.finish()
