class_name WayTowns
extends Node3D
## Towns and farmsteads. Put it under a WayWorld. Where towns are, and how big, is in the
## WaySettings (Towns), because the ground is levelled for them; this node draws the buildings near
## the camera, one town site at a time, laid out by WayTownPlan on a worker thread, or in small steps where there are none.

## Your own buildings. Empty = the built-in placeholders.
@export var prop_set: WayPropSet
## Farmhouses and barns among the fields.
@export var farmsteads: bool = true
## Buildings are drawn up to this many metres away; the ground takes over their colour beyond.
@export_range(500.0, 20000.0, 100.0) var draw_distance: float = 5000.0
## Shadows from buildings (the light has to have shadows on as well).
@export var building_shadows: bool = false
## Replaces the built-in material of the placeholders, and of the meshes in prop_set.
@export var building_material: Material

## Replaces the built-in stone of ringed villages' plinths and bridges: a copy of materials/way_building.tres, say. Its textures
## repeat every 4 metres.
@export var plinth_material: Material

@export_group("Your own models")
## For your ModelOverride buildings (ids town/... and farm/...), wherever they have no texture of their
## own. Used once it has an albedo texture. Empty = materials/building.tres in your models folder, or
## else addons/way/materials/way_building.tres.
@export var model_material: Material
## Make simpler versions of your models, which Godot uses for towns further away. Off = every triangle
## at any distance, and a quicker start.
@export var model_lods: bool = true

const _MOVE: float = 150.0 # Metres flown before looking again at which sites are near.
const _HERE_MS: float = 2.0 # Milliseconds a frame for laying out sites where there are no threads,
const _HERE_MS_LOADING: float = 20.0 # and behind a loading screen.

var _way: WayWorld
var _library: Array[Array] = [] # Meshes for each WayTownPlan.Kind.
var _kinds: Array[int] = []
var _is_yours: Array[bool] = [] # For each WayTownPlan.Kind: from ModelOverride, with materials of its own.
var _sites: Dictionary = {} # Vector2i -> Node3D, or null for one with nothing on it.
var _waiting: Array[Vector2i] = [] # Nearest last.
var _task: int = -1
var _in_steps: bool = false # A site is being laid out here, without threads.
var _plan: WayTownPlan
var _plan_site: Vector2i
var _looked_from: Vector3 = Vector3(INF, INF, INF)
var _building_count: int = 0
var _waiting_most: int = 0 # Sites found the last time it looked around.


func _ready() -> void:
	_way = get_parent() as WayWorld
	if _way == null:
		push_warning("WayTowns: put this node under a WayWorld.")
		set_process(false)
		return
	_way.towns = self
	_library = (prop_set if prop_set != null else WayPropSet.new()).library()
	var models: WayModels = WayModels.new()
	models.use_spare(model_material)
	for kind: int in _library.size():
		var yours: Array[Mesh] = models.buildings(WayModels.TOWN_IDS[kind], model_lods)
		_is_yours.append(not yours.is_empty())
		if _is_yours[kind]:
			_library[kind] = yours
	for m: ShaderMaterial in models.materials:
		_way.add_material(m)
	for meshes: Array in _library:
		_kinds.append(meshes.size())
	if building_material == null and (prop_set == null or not prop_set.use_mesh_materials):
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load("res://addons/way/shaders/way_building.gdshader")
		building_material = m
	if building_material is ShaderMaterial:
		_way.add_material(building_material)
	if plinth_material == null:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load("res://addons/way/shaders/way_building.gdshader")
		plinth_material = m
	if plinth_material is ShaderMaterial:
		_way.add_material(plinth_material)
	for m: Material in [building_material, plinth_material, _way.ground_material]:
		if m is ShaderMaterial:
			m.set_shader_parameter("town_fade_start", draw_distance * 0.8)
			m.set_shader_parameter("town_fade_end", draw_distance * 0.95)
	_way.origin_shifted.connect(_on_origin_shifted)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _way != null and _way.towns == self:
		_way.towns = null


## The meshes for each WayTownPlan.Kind.
func get_library() -> Array[Array]:
	return _library


## Where a site's node stands: on the tube wall at the site's middle, metres along from the start.
static func site_transform(settings: WaySettings, site: Vector2i) -> Transform3D:
	var size: float = settings.town_site_size()
	var angle: float = (float(site.x) + 0.5) * size / settings.radius()
	return Transform3D(WayFrame.basis_at(angle), WayFrame.point(angle, settings.radius(), (float(site.y) + 0.5) * size))


## Buildings laid out near the camera.
func get_building_count() -> int:
	return _building_count


## True while sites near the camera are still to be laid out.
func is_loading() -> bool:
	return is_processing() and (_is_laying_out() or not _waiting.is_empty() or _looked_from.x == INF)


## How many of the sites last found are laid out, from 0 to 1.
func get_load_progress() -> float:
	if not is_loading():
		return 1.0
	if _looked_from.x == INF:
		return 0.0
	var left: int = _waiting.size() + (1 if _is_laying_out() else 0)
	return clampf(1.0 - float(left) / float(maxi(_waiting_most, 1)), 0.0, 0.99)


func _is_laying_out() -> bool:
	return _task >= 0 or _in_steps


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var p: Vector3 = camera.global_position
	if p.distance_to(_looked_from) > _MOVE:
		_looked_from = p
		_look_around(p)
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_add_site()
	if _in_steps or (_task < 0 and not WayWorld.has_threads):
		_build_here()
	elif _task < 0 and not _waiting.is_empty():
		_next_plan()
		_task = WorkerThreadPool.add_task(_plan.build.bind(_way.settings, _plan_site), false, "Way town")


func _next_plan() -> void:
	_plan_site = _waiting.pop_back()
	_plan = WayTownPlan.new()
	_plan.kinds = _kinds
	_plan.farms = farmsteads


## Without threads: a few milliseconds a frame. See WayWorld.has_threads.
func _build_here() -> void:
	var until: int = Time.get_ticks_usec() + roundi((_HERE_MS if _way.target_fps > 0 else _HERE_MS_LOADING) * 1000.0)
	while Time.get_ticks_usec() < until:
		if not _in_steps:
			if _waiting.is_empty():
				return
			_next_plan()
			_plan.begin(_way.settings, _plan_site)
			_in_steps = true
		elif _plan.step():
			_in_steps = false
			_add_site()


func _on_origin_shifted(offset: Vector3) -> void:
	_looked_from -= offset
	for site: Vector2i in _sites:
		if _sites[site] != null:
			_sites[site].position = _site_middle(site)


func _site_middle(site: Vector2i) -> Vector3:
	var size: float = _way.settings.town_site_size()
	var angle: float = (float(site.x) + 0.5) * size / _way.get_radius()
	return _way.point(angle, _way.get_radius(), (float(site.y) + 0.5) * size - _way.get_origin())


## The numbers round the tube of the sites that can be this near: a Ringworld has far too many to look at them all.
func _find_columns(p: Vector3, reach: float) -> Array[int]:
	var columns: Array[int] = []
	var around: int = _way.settings.town_sites_around()
	var radius: float = _way.get_radius()
	var r: float = maxf(_way.radius_of(p), 0.001)
	var turn: float = acos(clampf((r * r + radius * radius - reach * reach) / (2.0 * r * radius), -1.0, 1.0)) # Angle to a place on the wall that far off.
	var here: float = _way.angle_of(p) / TAU * float(around) - 0.5
	var each_way: float = turn / TAU * float(around)
	var first: int = ceili(here - each_way)
	for a: int in range(first, mini(floori(here + each_way) + 1, first + around)):
		columns.append(posmod(a, around))
	return columns


## Finds the sites near enough to show, and drops those well out of range.
func _look_around(p: Vector3) -> void:
	var size: float = _way.settings.town_site_size()
	var reach: float = draw_distance + size * 0.71
	var along: float = _way.get_along(p)
	_waiting.clear()
	var distances: Dictionary = {}
	for l: int in range(_way.settings.first_along(floori((along - reach) / size)), floori((along + reach) / size) + 1):
		for a: int in _find_columns(p, reach):
			var site: Vector2i = Vector2i(a, l)
			var distance: float = _site_middle(site).distance_to(p)
			if distance < reach and not _sites.has(site) and not (_is_laying_out() and site == _plan_site):
				distances[site] = distance
				_waiting.append(site)
	_waiting_most = _waiting.size()
	_waiting.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return distances[a] > distances[b])
	for site: Vector2i in _sites.keys():
		var far: float = _site_middle(site).distance_to(p)
		var node: Node3D = _sites[site]
		if node != null:
			node.visible = far < reach
		if far > reach + size:
			if node != null:
				_building_count -= node.get_meta("buildings")
				node.queue_free()
			_sites.erase(site)


func _add_site() -> void:
	if _plan.buffers.is_empty():
		_sites[_plan_site] = null
		return
	var middle: Vector3 = _site_middle(_plan_site)
	var node: Node3D = Node3D.new()
	node.transform = Transform3D(WayFrame.basis_at(_way.angle_of(middle)), middle)
	var total: int = 0
	for key: Vector2i in _plan.buffers:
		var buffer: PackedFloat32Array = _plan.buffers[key]
		var multi: MultiMesh = MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = _library[key.x][key.y]
		@warning_ignore("integer_division")
		multi.instance_count = buffer.size() / WayTownPlan.FLOATS
		multi.buffer = buffer
		total += multi.instance_count
		var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
		instance.multimesh = multi
		if _is_yours[key.x]:
			instance.set_instance_shader_parameter("fade_range", Vector2(0.8, 0.95) * draw_distance)
		else:
			instance.material_override = building_material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if building_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(instance)
	if not _plan.plinths.is_empty(): # One mesh for all of a village.
		var stone: MeshInstance3D = MeshInstance3D.new()
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _plan.plinths)
		stone.mesh = mesh
		stone.position = _plan.plinths_at
		stone.material_override = plinth_material
		stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if building_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if plinth_material is ShaderMaterial and plinth_material.shader.resource_path.contains("way_model"):
			stone.set_instance_shader_parameter("fade_range", Vector2(0.8, 0.95) * draw_distance)
		node.add_child(stone)
	node.set_meta("buildings", total)
	_building_count += total
	add_child(node)
	_sites[_plan_site] = node
	_plan = null
