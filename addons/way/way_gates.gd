class_name WayGates
extends Node3D
## Gates to another world: standing rings with a view of that world in them. Put it under a WayWorld. It shows the gates
## near the camera and sends `entered` when the camera goes through one; demo/gate_travel.gd does the rest.
##
## The view is a picture of the other world taken all round from the gate there (tools/make_gate_views.gd), so only one
## world runs at a time. Where the gates stand: WayGatePlan.

## The camera is about to go through a gate, or has just done so. ahead = the way it is pointing, not from behind.
signal entered(number: int, ahead: bool)

## Shared by all the worlds.
@export var settings: WayGateSettings
## The world on the other side: "way" or "ring".
@export var leads_to: StringName = &"ring"
## What is seen through the gates: six square views in one picture. Only loaded if gates are on.
@export_file("*.webp", "*.png") var view_file: String = ""

var view: Texture2D
var has_views: bool = true ## Off, set before the gates are made, the openings are empty: for taking the pictures.

const SUNK: float = 0.94 ## The ground is this share of the opening's radius below its middle.
const _SHADERS: String = "res://addons/way/shaders/"
const _SHOWN: float = 60000.0 # Metres. Further off they are too small to see.
const _JUMP: float = 1000.0 # Metres in one frame that are not flying but being put somewhere else.

var _way: WayWorld
var _gates: Dictionary[int, Node3D] = {}
var _frame: Mesh
var _disc: Mesh
var _frame_material: ShaderMaterial
var _view_material: ShaderMaterial
var _last: Vector3 = Vector3.INF # Where the camera was a frame ago, from the gate it is nearest to,
var _last_number: int = 0 # and which gate that is.


## For WayWorld, before the land is made. Null = no gates.
func make_plan() -> WayGatePlan:
	if settings == null or not settings.enabled:
		return null
	var plan: WayGatePlan = WayGatePlan.new()
	plan.spacing = maxf(settings.spacing, 10000.0)
	plan.opening = clampf(settings.opening, 100.0, 500.0)
	return plan


func _ready() -> void:
	_way = get_parent() as WayWorld
	if _way == null:
		push_warning("WayGates: put this node under a WayWorld.")
	if _way == null or _way.settings.gates == null:
		set_process(false)
		return
	_way.gates = self
	process_priority = 1 # After the camera and the world have moved.
	var radius: float = get_opening() * 0.5
	if settings.view_through and view_file != "":
		view = load(view_file)
	_disc = WayGateModel.make_disc(radius)
	_view_material = ShaderMaterial.new()
	_view_material.shader = load(_SHADERS + "way_gate_view.gdshader")
	_view_material.set_shader_parameter("rim_color", get_color())
	_view_material.set_shader_parameter("radius", radius)
	_view_material.set_shader_parameter("view", view)
	_view_material.set_shader_parameter("has_view", view != null)
	_way.add_material(_view_material)
	if settings.gate_scene == null:
		_frame = WayGateModel.make_frame(radius, _way.get_radius())
		_frame_material = ShaderMaterial.new()
		_frame_material.shader = load(_SHADERS + "way_gate.gdshader")
		_frame_material.set_shader_parameter("rim_color", get_color())
		_way.add_material(_frame_material)
	_way.origin_shifted.connect(func(_offset: Vector3) -> void: _place())
	# Now, not with the first frame, so that a loading screen sees them.
	_show_near(_way.settings.gate_near(0.0, 0.0))


func _exit_tree() -> void:
	if _way != null and _way.gates == self:
		_way.gates = null


## Metres across the opening.
func get_opening() -> float:
	return _way.settings.gates.opening


## Of the rim: it tells where a gate leads.
func get_color() -> Color:
	return settings.way_color if leads_to == &"way" else settings.ring_color


## The gate there is with this number, or in a ring, which has only so many, the one that stands for it.
func fit_number(number: int) -> int:
	var count: int = _way.settings.gate_count()
	return posmod(number, count) if count > 0 else _way.settings.first_along(number)


## The middle of a gate's opening in the scene. -Z is ahead, down the Way or round the ring.
func get_gate_transform(number: int) -> Transform3D:
	var gate: WayTown = _way.settings.gates.find(number, _way.settings)
	var angle: float = gate.around / _way.get_radius()
	var up: Vector3 = WayFrame.basis_at(angle).y
	var back: Vector3 = -_way.ahead_at(angle)
	return Transform3D(Basis(up.cross(back), up, back),
			_way.point(angle, _way.get_radius() - gate.height - get_opening() * 0.5 * SUNK, gate.along - _way.get_origin()))


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var p: Vector3 = camera.global_position
	var number: int = _way.settings.gate_near(fposmod(_way.angle_of(p), TAU) * _way.get_radius(), _way.get_along(p))
	_show_near(number)
	var here: Vector3 = get_gate_transform(number).affine_inverse() * p
	if number == _last_number and here != _last and here.distance_to(_last) < _JUMP:
		# Looks one frame ahead, so that the opening is never cut open by being too near to be drawn.
		var next: Vector3 = here + (here - _last)
		if signf(_last.z) != signf(next.z):
			var through: Vector3 = _last.lerp(next, _last.z / (_last.z - next.z))
			if Vector2(through.x, through.y).length() < get_opening() * 0.5:
				set_process(false)
				entered.emit(number, next.z < _last.z)
	_last = here
	_last_number = number


## Shows the gates in sight of this one, and drops the others.
func _show_near(number: int) -> void:
	var count: int = _way.settings.gate_count()
	var apart: float = _way.settings.gates.spacing if count == 0 else PI * _way.settings.width / float(count)
	var each_way: int = ceili(_SHOWN / apart)
	var wanted: Dictionary[int, bool] = {}
	for i: int in range(-each_way, each_way + 1):
		wanted[fit_number(number + i)] = true
	for n: int in _gates.keys():
		if not wanted.has(n):
			_gates[n].queue_free()
			_gates.erase(n)
	for n: int in wanted:
		if not _gates.has(n):
			_gates[n] = _make_gate()
			_gates[n].transform = get_gate_transform(n)


func _place() -> void:
	for n: int in _gates:
		_gates[n].transform = get_gate_transform(n)


func _make_gate() -> Node3D:
	var gate: Node3D = Node3D.new()
	if settings.gate_scene != null:
		var own: Node = settings.gate_scene.instantiate()
		gate.add_child(own)
		if own.has_method("fit_gate"):
			own.call("fit_gate", get_opening())
	else:
		gate.add_child(_make_part(_frame, _frame_material))
	if has_views:
		gate.add_child(_make_part(_disc, _view_material))
	add_child(gate)
	return gate


func _make_part(mesh: Mesh, material: Material) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part
