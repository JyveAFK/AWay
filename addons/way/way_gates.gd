class_name WayGates
extends Node3D
## Gates to another world: standing rings with a view of that world in them. Put it under a WayWorld. It shows the gates
## near the camera and sends `entered` when the camera goes through one; demo/gate_travel.gd does the rest.
##
## By turns they lead to each of the other worlds, and the rim's colour tells which. The view is a picture of that world taken all round from the
## gate there that leads here (tools/make_gate_views.gd), so only one world runs at a time. Where the gates stand: WayGatePlan.

## The camera is about to go through a gate, or has just done so. ahead = the way it is pointing, not from behind.
signal entered(number: int, ahead: bool)

## Shared by all the worlds.
@export var settings: WayGateSettings
## The world this is: "way", "ring" or "wheel".
@export var world: StringName = &"way"
## The worlds that the gates lead to, by turns.
@export var leads_to: Array[StringName] = [&"ring", &"wheel"]
## Where the pictures seen through the gates are: ring_way.webp is the Ringworld from its gate to the Way. Only loaded if gates are on.
@export_dir var view_folder: String = "res://demo/gate_views"

## What goes through the gates: the camera, unless you set this to what it follows.
var traveller: Node3D:
	set(value):
		if value != traveller:
			_last = Vector3.INF
		traveller = value
var has_views: bool = true ## Off, set before the gates are made, the openings are empty: for taking the pictures.

const SUNK: float = 0.94 ## The ground is this share of the opening's radius below its middle.
const _SHADERS: String = "res://addons/way/shaders/"
const _SHOWN: float = 60000.0 # Metres. Further off they are too small to see.
const _JUMP: float = 1000.0 # Metres in one frame that are not flying but being put somewhere else.
const _LAYER: int = 1 << 31 # Of the solid gates only, for what flies through all else that is solid.

var _way: WayWorld
var _gates: Dictionary[int, Node3D] = {}
var _frame: Mesh
var _disc: Mesh
var _views: Dictionary[StringName, Texture2D] = {} # By the world they are of.
var _frame_materials: Dictionary[StringName, ShaderMaterial] = {}
var _view_materials: Dictionary[StringName, ShaderMaterial] = {}
var _solid: Array[ConcavePolygonShape3D] = [] # Empty = you go through them. Shared by all the gates.
var _has_bodies: bool = false # Gates of your own that are solid by themselves.
var _last: Vector3 = Vector3.INF # Where the camera was a frame ago, from the gate it is nearest to,
var _last_number: int = 0 # and which gate that is.


## For WayWorld, before the land is made. Null = no gates.
func make_plan() -> WayGatePlan:
	if settings == null or not settings.enabled or leads_to.is_empty():
		return null
	var plan: WayGatePlan = WayGatePlan.new()
	plan.spacing = maxf(settings.spacing, 10000.0)
	plan.opening = (get_parent() as WayWorld).settings.fit_gate(clampf(settings.opening, 100.0, 500.0))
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
	_disc = WayGateModel.make_disc(radius)
	var bend: Vector2 = Vector2(1.0 / _way.get_radius(), 0.0)
	var deep: float = 20.0
	if absf(_way.ahead_at(0.0).z) < 0.5: # It faces round the world, not along it.
		bend = Vector2(0.0, bend.x)
	if _way is WayWheel: # Level enough, and the river goes on below.
		deep = 1.2
	if settings.gate_scene == null:
		_frame = WayGateModel.make_frame(radius, bend, deep)
	if settings.solid and settings.gate_scene == null:
		_make_solid([WayGateModel.make_frame(radius, bend, deep, false).get_faces()])
	for there: StringName in leads_to:
		var file: String = "%s/%s_%s.webp" % [view_folder, there, world]
		if settings.view_through and ResourceLoader.exists(file):
			_views[there] = load(file)
		var shown: ShaderMaterial = ShaderMaterial.new()
		shown.shader = load(_SHADERS + "way_gate_view.gdshader")
		shown.set_shader_parameter("rim_color", settings.color_of(there))
		shown.set_shader_parameter("radius", radius)
		shown.set_shader_parameter("view", get_view(there))
		shown.set_shader_parameter("has_view", get_view(there) != null)
		_way.add_material(shown)
		_view_materials[there] = shown
		var stone: ShaderMaterial = ShaderMaterial.new()
		stone.shader = load(_SHADERS + "way_gate.gdshader")
		stone.set_shader_parameter("rim_color", settings.color_of(there))
		stone.set_shader_parameter("in_wheel", _way is WayWheel)
		_way.add_material(stone)
		_frame_materials[there] = stone
	_way.origin_shifted.connect(func(_offset: Vector3) -> void: _place())
	# Now, not with the first frame, so that a loading screen sees them.
	_show_near(_way.settings.gate_near(0.0, 0.0))


func _exit_tree() -> void:
	if _way != null and _way.gates == self:
		_way.gates = null


## Metres across the opening.
func get_opening() -> float:
	return _way.settings.gates.opening


## The world that a gate leads to.
func where_to(number: int) -> StringName:
	return leads_to[posmod(number, leads_to.size())]


## A gate's number among those that lead to the same world.
func find_turn(number: int) -> int:
	return floori(float(number) / float(leads_to.size()))


## The gate that leads to a world and is this one of those that do.
func find_number(to: StringName, turn: int) -> int:
	return fit_number(turn * leads_to.size() + maxi(leads_to.find(to), 0))


## The picture of a world that is seen through the gates to it, or null.
func get_view(there: StringName) -> Texture2D:
	return _views.get(there)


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
	var p: Vector3 = traveller.global_position if traveller != null else camera.global_position
	var number: int = _way.settings.gate_near(fposmod(_way.angle_of(p), TAU) * _way.get_radius(), _way.get_along(p))
	_show_near(number)
	var here: Vector3 = get_gate_transform(number).affine_inverse() * p
	if number == _last_number and here != _last and here.distance_to(_last) < _JUMP:
		# Looks one frame ahead, so that the opening is never cut open by being too near to be drawn.
		var next: Vector3 = here + (here - _last)
		if signf(_last.z) != signf(next.z):
			var through: Vector3 = _last.lerp(next, _last.z / (_last.z - next.z))
			if Vector2(through.x, through.y).length() < get_opening() * 0.5 and through.y > -get_opening() * 0.5 * SUNK:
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
			_gates[n] = _make_gate(where_to(n), get_gate_transform(n))


func _place() -> void:
	for n: int in _gates:
		_gates[n].transform = get_gate_transform(n)


## A gate of your own is in the scene, and ready, before it is told anything.
func _make_gate(there: StringName, place: Transform3D) -> Node3D:
	var gate: Node3D = Node3D.new()
	gate.transform = place
	add_child(gate)
	if settings.gate_scene != null:
		var own: Node = settings.gate_scene.instantiate()
		gate.add_child(own)
		if own.has_method(&"fit_gate"):
			own.call(&"fit_gate", get_opening())
		if own.has_method(&"set_destination"):
			own.call(&"set_destination", there, settings.color_of(there))
		var bodies: Array[Node] = own.find_children("*", "PhysicsBody3D", true, false)
		if own is PhysicsBody3D:
			bodies.append(own)
		for body: PhysicsBody3D in bodies: # The camera has to find them too: see stop_move().
			if settings.solid and body.collision_layer != 0:
				body.collision_layer |= _LAYER
				_has_bodies = true
		if settings.solid and _solid.is_empty() and bodies.is_empty():
			_make_solid(_find_faces(own, Transform3D.IDENTITY))
	else:
		gate.add_child(_make_part(_frame, _frame_materials[there]))
	if not _solid.is_empty():
		gate.add_child(_make_body())
	if has_views:
		gate.add_child(_make_part(_disc, _view_materials[there]))
	return gate


## Tells a gate of your own that someone is &"going_in", or is &"coming_out" of it, by calling its function of that name if it has one.
func tell(number: int, what: StringName, ahead: bool) -> void:
	if settings.gate_scene == null or not _gates.has(number):
		return
	var own: Node = _gates[number].get_child(0)
	if what == &"going_in":
		own.process_mode = Node.PROCESS_MODE_ALWAYS # It goes on moving while the light closes, though its world stands still.
	if own.has_method(what):
		own.call(what, ahead)


# ---------------------------------------------------------------- solid gates

func _make_solid(parts: Array[PackedVector3Array]) -> void:
	for faces: PackedVector3Array in parts:
		var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		_solid.append(shape)


## The triangles of every mesh in a gate of your own, as seen from the gate.
static func _find_faces(node: Node, place: Transform3D) -> Array[PackedVector3Array]:
	var found: Array[PackedVector3Array] = []
	if node is Node3D:
		place *= (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		found.append(place * (node as MeshInstance3D).mesh.get_faces())
	for child: Node in node.get_children():
		found.append_array(_find_faces(child, place))
	return found


func _make_body() -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = (_way.physics.ground_layer if _way.physics != null else 1) | _LAYER
	body.collision_mask = 0
	for shape: ConcavePolygonShape3D in _solid:
		var solid: CollisionShape3D = CollisionShape3D.new()
		solid.shape = shape
		body.add_child(solid)
	return body


## For what flies without a body, like the camera: where a move ends if it has to stay this many metres off the rings and their plinths. It slides along them.
func stop_move(from: Vector3, to: Vector3, clearance: float) -> Vector3:
	var gate: Node3D = _gates.get(_last_number)
	if (_solid.is_empty() and not _has_bodies) or gate == null or from == to:
		return to
	var reach: float = get_opening() + clearance
	if Geometry3D.get_closest_point_to_segment(gate.global_position, from, to).distance_to(gate.global_position) > reach:
		return to
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = clearance
	var ask: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	ask.shape = ball
	ask.collision_mask = _LAYER
	var p: Vector3 = from
	var left: Vector3 = to - from
	for i: int in 6: # Touching already, a cast would go straight through.
		ask.transform.origin = p
		var hit: Dictionary = space.get_rest_info(ask)
		if hit.is_empty():
			break
		var out: Vector3 = p - (hit.point as Vector3)
		p += (out.normalized() if out.length() > 0.001 else hit.normal as Vector3) * (maxf(clearance - out.length(), 0.0) + 0.02)
	for i: int in 5:
		ask.transform.origin = p
		ask.motion = left
		var free: PackedFloat32Array = space.cast_motion(ask)
		if free.is_empty() or free[0] >= 1.0:
			return to if i == 0 and p == from else p + left
		ask.transform.origin = p + left * free[1]
		ask.motion = Vector3.ZERO
		p += left.normalized() * maxf(left.length() * free[0] - 0.01, 0.0) # A little short of it, so that the next cast starts clear.
		var hit: Dictionary = space.get_rest_info(ask)
		if hit.is_empty():
			break
		var out: Vector3 = p - (hit.point as Vector3)
		out = out.normalized() if out.length() > 0.001 else hit.normal as Vector3
		left = left * (1.0 - free[0])
		left -= out * minf(left.dot(out) - 0.001, 0.0)
		if left.length() < 0.002:
			break
	return p


func _make_part(mesh: Mesh, material: Material) -> MeshInstance3D:
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part
