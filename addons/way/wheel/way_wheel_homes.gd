class_name WayWheelHomes
extends Node3D
## The houses, farms and bridges of a wheel station. Put it under a WayWheel. What stands where is in WayWheelPlan, one for each area: a stretch
## of the land from wall to wall.
##
## Near the camera an area has one MultiMesh for every shape in it, and all of them share a material. Further away the whole area is a single
## MultiMesh of plain boxes, about the size of its houses. One dissolves into the other, so an area costs a few draw calls when you are near and one when you are not.

## Buildings are drawn up to this many metres away, and the ground paints their roofs beyond. It takes in all of the smaller wheels.
@export_range(500.0, 40000.0, 100.0) var draw_distance: float = 6000.0
## Up to here they have their windows, plants and arches, and then turn into plain boxes over the next fifth.
@export_range(100.0, 10000.0, 50.0) var detail_distance: float = 900.0
## Shadows from buildings (the light has to have shadows on as well).
@export var building_shadows: bool = false
## Replaces the built-in material of the built-in buildings. See shaders/way_wheel_building.gdshader.
@export var building_material: Material

@export_group("Your own models")
## For your ModelOverride buildings (ids wheel/...), wherever they have no texture of their own. As on WayTowns.
@export var model_material: Material
## Make simpler versions of your models, which Godot uses for areas further away.
@export var model_lods: bool = true

const FLOATS: int = 16 ## Per building in a MultiMesh buffer: 12 for its place, then its tint.
const _MOVE: float = 60.0 # Metres flown before looking again at which areas are near.
const _HERE_MS: float = 2.0 # Milliseconds a frame for this where there are no threads,
const _HERE_MS_LOADING: float = 20.0 # and behind a loading screen.
const _FAR_KEY: Vector2i = Vector2i(-1, 0)

var _wheel: WayWheel
var _library: Array[Array] = [] # WayWheelShapes.Shape for each WayWheelShapes.Kind.
var _is_yours: Array[bool] = []
var _bridges: PackedFloat32Array = PackedFloat32Array() # How long each of the bridges is as it was made.
var _far_mesh: Mesh
var _far_material: ShaderMaterial
var _areas: Dictionary[int, Node3D] = {}
var _waiting: Array[int] = [] # Nearest last.
var _waiting_most: int = 0
var _task: int = -1
var _task_area: int = 0
var _area_plan: WayWheelPlan # What is being put in the area, where there are no threads,
var _next_item: int = -1 # and how far it is with that. -1 = nothing is.
var _made: Dictionary[Vector2i, PackedFloat32Array] = {} # By the task: kind and number, or _FAR_KEY -> buffer.
var _looked_from: Vector3 = Vector3(INF, INF, INF)
var _building_count: int = 0


func _ready() -> void:
	_wheel = get_parent() as WayWheel
	if _wheel == null:
		push_warning("WayWheelHomes: put this node under a WayWheel.")
		set_process(false)
		return
	_make_library()
	_make_materials()
	_wheel.origin_shifted.connect(_on_origin_shifted)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _make_library() -> void:
	var models: WayModels = WayModels.new()
	models.use_spare(model_material)
	for kind: int in WayWheelShapes.IDS.size():
		var shapes: Array[WayWheelShapes.Shape] = []
		for mesh: Mesh in models.buildings(WayWheelShapes.IDS[kind], model_lods):
			shapes.append(WayWheelShapes.Shape.of(mesh))
		_is_yours.append(not shapes.is_empty())
		if shapes.is_empty():
			shapes = WayWheelShapes.shapes(kind as WayWheelShapes.Kind)
		_library.append(shapes)
	for shape: WayWheelShapes.Shape in _library[WayWheelShapes.Kind.BRIDGE]:
		_bridges.append(maxf(shape.mesh.get_aabb().size.z, 1.0))
	for m: ShaderMaterial in models.materials:
		_wheel.add_material(m)
	_far_mesh = WayWheelShapes.far_block()


func _make_materials() -> void:
	var shader: Shader = load("res://addons/way/shaders/way_wheel_building.gdshader")
	if building_material == null:
		building_material = ShaderMaterial.new()
		building_material.shader = shader
	_far_material = ShaderMaterial.new()
	_far_material.shader = shader
	for m: Material in [building_material, _far_material]:
		if m is ShaderMaterial:
			_wheel.add_material(m)
	var near_end: float = detail_distance * 1.2
	if building_material is ShaderMaterial:
		building_material.set_shader_parameter("shown_from", Vector2(-2.0, -1.0))
		building_material.set_shader_parameter("shown_until", Vector2(detail_distance * 1.07, near_end))
	# Boxes are there a little before the houses go, or you would see through both.
	_far_material.set_shader_parameter("shown_from", Vector2(detail_distance * 0.93, detail_distance * 1.07))
	_far_material.set_shader_parameter("shown_until", Vector2(0.8, 0.95) * draw_distance)
	if _wheel.ground_material is ShaderMaterial:
		_wheel.ground_material.set_shader_parameter("roofs_from", Vector2(0.8, 0.95) * draw_distance)


## The shapes for each WayWheelShapes.Kind.
func get_library() -> Array[Array]:
	return _library


## Houses, farms and bridges that are there, however far away.
func get_building_count() -> int:
	return _building_count


## True while areas near the camera are still to be made.
func is_loading() -> bool:
	return is_processing() and (_task >= 0 or _next_item >= 0 or not _waiting.is_empty() or _looked_from.x == INF)


## How many of the areas last looked for are made, from 0 to 1.
func get_load_progress() -> float:
	if not is_loading():
		return 1.0
	if _looked_from.x == INF:
		return 0.0
	return clampf(1.0 - float(_waiting.size() + int(_task >= 0 or _next_item >= 0)) / float(maxi(_waiting_most, 1)), 0.0, 0.99)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	if camera.global_position.distance_to(_looked_from) > _MOVE:
		_looked_from = camera.global_position
		_look_around(_looked_from)
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_add_area()
	if not WayWorld.has_threads:
		_build_here()
	elif _task < 0 and not _waiting.is_empty():
		_task_area = _waiting.pop_back()
		_task = WorkerThreadPool.add_task(_build.bind(_task_area), false, "Wheel homes")


func _on_origin_shifted(offset: Vector3) -> void:
	_looked_from -= offset
	for area: int in _areas:
		_areas[area].position = _place(area).origin


## Where an area's node stands: on the river banks, in its middle.
func _place(area: int) -> Transform3D:
	var angle: float = (float(area) + 0.5) * TAU / float(_wheel.count_areas())
	return Transform3D(WayFrame.basis_at(angle), _wheel.point(angle, _wheel.get_radius(), -_wheel.get_origin()))


## Metres to the nearest part of an area, at the height of the banks. Never more than it is.
func _find_distance(area: int, p: Vector3) -> float:
	var turn: float = TAU / float(_wheel.count_areas())
	var angle: float = _wheel.angle_of(p)
	var middle: float = (float(area) + 0.5) * turn
	var off: float = angle_difference(middle, angle)
	var near: float = middle + clampf(off, -turn * 0.5, turn * 0.5)
	var across: float = clampf(_wheel.get_along(p), -_wheel.settings.get_foot(), _wheel.settings.get_foot())
	return p.distance_to(_wheel.point(near, _wheel.get_radius(), across - _wheel.get_origin())) - _wheel.settings.get_top_terrace()


## Switches areas between their houses and their boxes, finds those to make, and drops those far out of range.
func _look_around(p: Vector3) -> void:
	_waiting.clear()
	var distances: Dictionary[int, float] = {}
	for area: int in _wheel.count_areas():
		var distance: float = _find_distance(area, p) - _MOVE
		distances[area] = distance
		if _areas.has(area):
			_show_area(area, distance)
			if distance > draw_distance * 1.3:
				_building_count -= _areas[area].get_meta("buildings")
				_areas[area].queue_free()
				_areas.erase(area)
		elif distance < draw_distance and not ((_task >= 0 or _next_item >= 0) and _task_area == area):
			_waiting.append(area)
	_waiting_most = _waiting.size()
	_waiting.sort_custom(func(a: int, b: int) -> bool: return distances[a] > distances[b])


func _show_area(area: int, distance: float) -> void:
	_areas[area].visible = distance < draw_distance
	var far: MultiMeshInstance3D = _areas[area].get_child(0)
	for child: Node3D in _areas[area].get_children():
		child.visible = child == far or distance < detail_distance * 1.2


# ---------------------------------------------------------------- making an area

## Without threads: a few buildings at a time, for a few milliseconds a frame. See WayWorld.has_threads.
func _build_here() -> void:
	var until: int = Time.get_ticks_usec() + roundi((_HERE_MS if _wheel.target_fps > 0 else _HERE_MS_LOADING) * 1000.0)
	while Time.get_ticks_usec() < until:
		if _next_item < 0:
			if _waiting.is_empty():
				return
			_task_area = _waiting.pop_back()
			_area_plan = null
			_made = {_FAR_KEY: PackedFloat32Array()}
			_next_item = 0
		elif _area_plan == null:
			_area_plan = _wheel.find_plan_slowly(_task_area)
		elif _next_item < _area_plan.items.size():
			_put_items(_task_area, _area_plan, _next_item, mini(_next_item + 8, _area_plan.items.size()), _made)
			_next_item += 8
		else:
			_next_item = -1
			_area_plan = null
			_add_area()


## On a worker thread.
func _build(area: int) -> void:
	var plan: WayWheelPlan = _wheel.find_plan(area)
	var made: Dictionary[Vector2i, PackedFloat32Array] = {_FAR_KEY: PackedFloat32Array()}
	_put_items(area, plan, 0, plan.items.size(), made)
	_made = made


## Adds some of what stands in an area, up to `last` but without it, to the buffers of its shapes.
func _put_items(area: int, plan: WayWheelPlan, first: int, last: int, made: Dictionary[Vector2i, PackedFloat32Array]) -> void:
	var radius: float = _wheel.settings.radius()
	var middle: float = (float(area) + 0.5) * TAU / float(_wheel.count_areas())
	for item: WayWheelPlan.Item in plan.items.slice(first, last):
		var number: int = find_shape(item)
		var place: Transform3D = find_place(item, number, middle, radius)
		var tint: float = 0.9 + 0.12 * fposmod(item.pick * 37.0, 1.0)
		var key: Vector2i = Vector2i(item.kind, number)
		var buffer: PackedFloat32Array = made.get(key, PackedFloat32Array())
		_put(buffer, place, tint)
		made[key] = buffer
		for block: AABB in _library[item.kind][number].blocks: # A touch smaller, so that it stays inside the house while both are there.
			var bottom: Vector3 = block.position + block.size * Vector3(0.5, 0.0, 0.5)
			_put(made[_FAR_KEY], place * Transform3D(Basis.from_scale(block.size - Vector3(0.3, 0.1, 0.3)), bottom), tint)


## Which of its kind's shapes something is.
func find_shape(item: WayWheelPlan.Item) -> int:
	if item.kind == WayWheelShapes.Kind.BRIDGE:
		return _find_bridge(item.span)
	var count: int = _library[item.kind].size()
	return mini(int(item.pick * float(count)), count - 1)


## Where it stands, as seen from the river banks at this angle round the wheel.
func find_place(item: WayWheelPlan.Item, number: int, from_angle: float, radius: float) -> Transform3D:
	var stretch: float = item.span / _bridges[number] if item.kind == WayWheelShapes.Kind.BRIDGE else 1.0
	var angle: float = item.around / radius - from_angle
	var over: float = 2.0 * sin(angle * 0.5) * sin(angle * 0.5) # 1 - cos, without losing digits.
	return Transform3D(WayFrame.basis_at(angle) * Basis(Vector3.UP, item.turn) * Basis.from_scale(Vector3(1.0, 1.0, stretch)),
			Vector3(sin(angle) * (radius - item.up), over * radius + item.up * cos(angle), item.across))


static func _put(buffer: PackedFloat32Array, place: Transform3D, tint: float) -> void:
	var b: Basis = place.basis
	var p: Vector3 = place.origin
	buffer.append_array([
		b.x.x, b.y.x, b.z.x, p.x,
		b.x.y, b.y.y, b.z.y, p.y,
		b.x.z, b.y.z, b.z.z, p.z,
		tint, tint, tint, 1.0])


## The bridge that has to be stretched or squeezed the least.
func _find_bridge(span: float) -> int:
	var best: int = 0
	for i: int in _bridges.size():
		if absf(log(span / _bridges[i])) < absf(log(span / _bridges[best])):
			best = i
	return best


func _add_area() -> void:
	var node: Node3D = Node3D.new()
	node.transform = _place(_task_area)
	node.add_child(_make_instance(_far_mesh, _made[_FAR_KEY], _far_material)) # The first child: see _show_area().
	var total: int = 0
	for key: Vector2i in _made:
		if key == _FAR_KEY:
			continue
		var yours: bool = _is_yours[key.x]
		var instance: MultiMeshInstance3D = _make_instance(_library[key.x][key.y].mesh, _made[key], null if yours else building_material)
		if yours:
			instance.set_instance_shader_parameter("fade_range", Vector2(1.07, 1.2) * detail_distance)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if building_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		total += instance.multimesh.instance_count
		node.add_child(instance)
	node.set_meta("buildings", total)
	_building_count += total
	add_child(node)
	_areas[_task_area] = node
	_show_area(_task_area, _find_distance(_task_area, _looked_from) - _MOVE)
	_made = {}


func _make_instance(mesh: Mesh, buffer: PackedFloat32Array, material: Material) -> MultiMeshInstance3D:
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	@warning_ignore("integer_division")
	multi.instance_count = buffer.size() / FLOATS
	if not buffer.is_empty():
		multi.buffer = buffer
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
