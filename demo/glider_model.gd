extends Node3D
## The built-in hang glider and its pilot, made from simple shapes (from SolarPunkGlider's
## glider_model.gd). It faces -Z, and its origin is under the pilot. glider.gd calls pose().

@export var span: float = 10.0
@export var sail_color: Color = Color(0.96, 0.95, 0.88)
@export var stripe_color: Color = Color(0.35, 0.68, 0.38)
@export var edge_color: Color = Color(0.95, 0.72, 0.2)
@export var pilot_color: Color = Color(0.22, 0.38, 0.55)

const _BANDS: int = 6 # Stripes on each half of the sail.
const _TUBE: Color = Color(0.3, 0.3, 0.32)

var _wing: Node3D
var _pilot: Node3D # Its origin is at the hips.
var _stand: float = 0.0 # 0 = lying in the harness, 1 = on your feet.
var _shift: float = 0.0
var _paints: Dictionary = {} # Color -> StandardMaterial3D


func _ready() -> void:
	_wing = Node3D.new()
	add_child(_wing)
	_pilot = Node3D.new()
	add_child(_pilot)
	_make_wing()
	_make_pilot()
	pose(false, 0.0, 0.0)


## Moves the pilot: standing or lying, and leaning into the turn (-1 = left, 1 = right).
func pose(standing: bool, lean: float, delta: float) -> void:
	_stand = lerpf(_stand, 1.0 if standing else 0.0, 1.0 - exp(-delta * 2.5))
	_shift = lerpf(_shift, lean, 1.0 - exp(-delta * 4.0))
	_wing.position = Vector3(0.0, lerpf(1.45, 2.05, _stand), 0.25 * _stand)
	_pilot.position = Vector3(_shift * 0.3, lerpf(0.6, 0.95, _stand), lerpf(0.35, 0.25, _stand))
	_pilot.rotation.x = lerpf(-PI * 0.5, 0.0, _stand)


func _make_wing() -> void:
	var nose: Vector3 = Vector3(0.0, 0.35, -2.4)
	var tail: Vector3 = Vector3(0.0, 0.25, 0.7)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		var tip: Vector3 = Vector3(span * 0.5 * side, 0.55, 0.9)
		for i: int in _BANDS:
			var a: float = float(i) / float(_BANDS)
			var b: float = float(i + 1) / float(_BANDS)
			st.set_color(edge_color if i == _BANDS - 1 else (sail_color if i % 2 == 0 else stripe_color))
			var corners: Array[Vector3] = [nose.lerp(tip, a), nose.lerp(tip, b), tail.lerp(tip, b), tail.lerp(tip, a)]
			for k: int in ([0, 1, 2, 0, 2, 3] if side > 0.0 else [0, 2, 1, 0, 3, 2]):
				st.add_vertex(corners[k])
		_add_tube(_wing, nose, tip, 0.05, _TUBE)
	st.generate_normals()
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.8
	_add(_wing, st.commit(), paint)
	_add_tube(_wing, nose, tail + Vector3(0.0, 0.0, 0.3), 0.05, _TUBE)
	# The frame the pilot holds, and the strap they hang from.
	var top: Vector3 = Vector3(0.0, 0.3, -0.4)
	var left: Vector3 = top + Vector3(-0.75, -1.35, -0.9)
	var right: Vector3 = top + Vector3(0.75, -1.35, -0.9)
	_add_tube(_wing, top, left, 0.03, _TUBE)
	_add_tube(_wing, top, right, 0.03, _TUBE)
	_add_tube(_wing, left, right, 0.03, _TUBE)
	_add_tube(_wing, top, Vector3(0.0, -0.75, 0.1), 0.015, Color(0.1, 0.1, 0.1))


func _make_pilot() -> void:
	_add_ball(0.2, Vector3(0.0, 0.36, 0.0), pilot_color, Vector3(1.1, 2.0, 0.9))
	_add_ball(0.16, Vector3(0.0, 0.88, 0.0), edge_color, Vector3.ONE) # Helmet.
	for side: float in [-1.0, 1.0]:
		var shoulder: Vector3 = Vector3(0.24 * side, 0.62, 0.0)
		_add_tube(_pilot, shoulder, shoulder + Vector3(0.06 * side, 0.63, -0.25), 0.055, pilot_color)
		var hip: Vector3 = Vector3(0.11 * side, 0.0, 0.0)
		_add_tube(_pilot, hip, hip + Vector3(0.0, -0.9, 0.0), 0.075, pilot_color)
		_add_ball(0.09, hip + Vector3(0.0, -0.9, -0.04), Color(0.2, 0.15, 0.1), Vector3(0.8, 0.7, 1.6)) # Boot.


func _paint(colour: Color) -> StandardMaterial3D:
	if not _paints.has(colour):
		var paint: StandardMaterial3D = StandardMaterial3D.new()
		paint.albedo_color = colour
		_paints[colour] = paint
	return _paints[colour]


func _add(parent: Node3D, mesh: Mesh, paint: Material) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = paint
	parent.add_child(part)
	return part


func _add_tube(parent: Node3D, from: Vector3, to: Vector3, radius: float, colour: Color) -> void:
	var tube: CylinderMesh = CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = from.distance_to(to)
	tube.radial_segments = 6
	tube.rings = 1
	var along: Vector3 = (to - from).normalized()
	var side: Vector3 = (Vector3.UP if absf(along.y) < 0.99 else Vector3.FORWARD).cross(along).normalized()
	_add(parent, tube, _paint(colour)).transform = Transform3D(Basis(side, along, side.cross(along)), (from + to) * 0.5)


func _add_ball(radius: float, at: Vector3, colour: Color, stretch: Vector3) -> void:
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 16
	ball.rings = 8
	_add(_pilot, ball, _paint(colour)).transform = Transform3D(Basis.from_scale(stretch), at)
