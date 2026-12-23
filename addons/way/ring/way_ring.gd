class_name WayRing
extends WayWorld
## A Ringworld: a ring about 1,000 km across, with land on the inside that rises ahead of you and meets high
## overhead. It is a WayWorld, so it streams the same land in the same way, and most of what works in the Way can
## work here too. What differs:
##
##  - The land runs round the ring instead of along a tube: "forward" is around, and along (Z) is from one edge
##    of the land to the other, with 0 in the middle.
##  - Land in full detail reaches view_distance both ways round. The rest of the ring, the far arch, is made once
##    at the start, of the same cells with far fewer points, and is hidden wherever the real land is.
##  - The scene starts with the middle of the land at angle 0 at its origin, so y is the height there.
##  - The haze is air that thins out with height (air_height), so that the arch and the stars show through it. haze_distance
##    is for looking along the ground. haze_curve, haze_scaling and end_cap are not used.
##
## Give it WayRingSettings. WayRingLight, WayRingSky and WayRingWater go under it in place of WayLight and WayWater.

@export_group("Ring")
## Metres up at which the air is 2.7 times thinner. Higher = a bluer sky, with fewer stars.
@export_range(500.0, 50000.0, 100.0) var air_height: float = 6000.0
## The haze where there is little of it, such as overhead, is multiplied by this.
@export var thin_air_color: Color = Color(0.42, 0.66, 1.0)
## Squares along one side of each big cell of the far arch. More = finer land and lakes on it, and a longer start.
@export_range(4, 48) var arch_resolution: int = 24
## How near the edges of the land you can get, in metres.
@export_range(0.0, 5000.0) var edge_margin: float = 200.0

var _arch: Dictionary[Vector3i, MeshInstance3D] = {}
var _arch_queue: Array[Vector3i] = []
var _arch_tasks: Array[int] = []
var _arch_results: Array[Dictionary] = [] # _mutex.
var _arch_indices: PackedInt32Array = PackedInt32Array()
var _arch_total: int = 0


func _enter_tree() -> void:
	if _size > 0.0:
		return
	if not settings is WayRingSettings:
		if settings != null:
			push_warning("WayRing: needs WayRingSettings. Using the built-in ones.")
		settings = make_settings()
	end_cap = false
	_centre = Vector2(0.0, roundf(settings.radius()))
	super()


func _ready() -> void:
	super()
	_arch_indices = WayCellBuilder.make_indices(arch_resolution)
	for a: int in _around: # The far side last, as the nearest are the ones you see first.
		for l: int in range(-_rows(), _rows()):
			_arch_queue.append(Vector3i(0, a, l))
	_arch_queue.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return mini(a.y, _around - a.y) > mini(b.y, _around - b.y))
	_arch_total = _arch_queue.size()
	origin_shifted.connect(func(_offset: Vector3) -> void:
		for key: Vector3i in _arch:
			_arch[key].position = _cell_place(key))


func _exit_tree() -> void:
	super()
	_arch_queue.clear()
	for task: int in _arch_tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_arch_tasks.clear()


## The land as it is without settings of your own: 1,000 km across, 50 km wide, without towns so far.
static func make_settings() -> WayRingSettings:
	var made: WayRingSettings = WayRingSettings.new()
	made.width = 1000000.0
	made.land_scaling = 0.0
	made.land_scale = 5.0
	made.towns = false
	return made


# ---------------------------------------------------------------- public helpers

## Metres from the middle of the land to its edges.
func get_half_width() -> float:
	return settings.half_width()


## The middle of the ring in the scene, where the light is.
func get_hub() -> Vector3:
	return Vector3(_centre.x, _centre.y, -_origin)


## Nothing here grows with the width: the ring's distances are its own.
func get_look_scale() -> float:
	return 1.0


## Keeps things between the edges of the land.
func keep_off_start(p: Vector3, clearance: float) -> Vector3:
	var most: float = maxf(get_half_width() - edge_margin - clearance, 0.0)
	p.z = clampf(p.z, -most - _origin, most - _origin)
	return p


func push_look() -> void:
	super()
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("ring_half", get_half_width())
		m.set_shader_parameter("ring_middle", -_origin)
		m.set_shader_parameter("air_height", air_height)
		m.set_shader_parameter("thin_air_color", thin_air_color)


func is_loading() -> bool:
	return super() or not is_arch_ready()


func get_load_progress() -> float:
	if not is_loading():
		return 1.0
	var land: float = super()
	return minf(lerpf(land, float(_arch.size()) / float(maxi(_arch_total, 1)), 0.4), 0.99)


func is_arch_ready() -> bool:
	return _arch_total > 0 and _arch.size() == _arch_total


# ---------------------------------------------------------------- the land near you

func _process(delta: float) -> void:
	super(delta)
	_build_arch()


func _rows() -> int:
	return settings.cells_to_edge()


## The big cells within view_distance both ways round, from edge to edge.
func _find_roots() -> Array[Vector3i]:
	var roots: Array[Vector3i] = []
	var here: float = _eye.x * _radius
	var first: int = floori((here - get_view_distance()) / _size)
	var last: int = mini(floori((here + get_view_distance()) / _size), first + _around - 1)
	for a: int in range(first, last + 1):
		for l: int in range(-_rows(), _rows()):
			roots.append(Vector3i(0, posmod(a, _around), l))
	return roots


func _add_cell(key: Vector3i, mesh: Mesh, planted: Array[PackedFloat32Array]) -> void:
	super(key, mesh, planted)
	_tell_around(_nodes[key], key)


## Tells the ground's shader where the cell counts its metres around from: a whole number of field columns.
func _tell_around(cell: MeshInstance3D, key: Vector3i) -> void:
	var from: Vector2 = settings.around_start(float(key.y) * _size / float(1 << key.x))
	var fit: float = maxf(roundf(TAU * _radius / TEXTURE_WRAP), 1.0) * TEXTURE_WRAP / (TAU * _radius)
	cell.set_instance_shader_parameter("around_from", Vector2(from.y, fposmod(from.x * fit, TEXTURE_WRAP)))


func _resolve() -> void:
	super()
	_show_arch()


func _push_origin() -> void:
	super()
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("ring_middle", -_origin)


## There is no end to see: the ring closes, and the sky is behind it.
func _make_far_ends() -> void:
	pass


# ---------------------------------------------------------------- the far arch

## Hands the arch to worker threads a few cells at a time, and adds what is finished.
func _build_arch() -> void:
	if _arch_queue.is_empty() and _arch_tasks.is_empty():
		return
	for i: int in range(_arch_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_arch_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_arch_tasks[i])
			_arch_tasks.remove_at(i)
	while _arch_tasks.size() < get_builder_count() and not _arch_queue.is_empty():
		_arch_tasks.append(WorkerThreadPool.add_task(_build_arch_cell.bind(_arch_queue.pop_back()), true, "Way ring arch"))
	_mutex.lock()
	var made: Array[Dictionary] = _arch_results
	_arch_results = []
	_mutex.unlock()
	for r: Dictionary in made:
		var key: Vector3i = r.key
		var cell: MeshInstance3D = MeshInstance3D.new()
		cell.mesh = r.mesh
		cell.transform = Transform3D(WayFrame.basis_at((float(key.y) + 0.5) * _size / _radius), _cell_place(key))
		cell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tell_around(cell, key)
		add_child(cell)
		_arch[key] = cell
	if not made.is_empty():
		_show_arch()


## On a worker thread.
func _build_arch_cell(key: Vector3i) -> void:
	var result: Dictionary = WayCellBuilder.build(settings, key, arch_resolution, _arch_indices, ground_material)
	_mutex.lock()
	_arch_results.append(result)
	_mutex.unlock()


## The arch shows where there is no real land yet. Once its big cell is built, there always is.
func _show_arch() -> void:
	for key: Vector3i in _arch:
		_arch[key].visible = not (_base.has(key) and _nodes.has(key))
