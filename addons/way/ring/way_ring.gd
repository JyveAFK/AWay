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
## Give it WayRingSettings. WayRingLight, WayRingSky, WayRingWater and WayRingWalls go under it in place of WayLight and WayWater. WayTrees, WayTowns,
## WayPhysics, WayClouds and WaySound go under it as in the Way.

@export_group("Ring")
## Metres up at which the air is 2.7 times thinner. Higher = a bluer sky, with fewer stars.
@export_range(500.0, 50000.0, 100.0) var air_height: float = 6000.0
## The haze where there is little of it, such as overhead, is multiplied by this.
@export var thin_air_color: Color = Color(0.42, 0.66, 1.0)
## Squares along one side of each big cell of the far arch. More = finer land and lakes on it, and a longer start.
## It is painted from one picture of the whole ring with as many points, which may be 4,096 long at most.
@export_range(4, 64) var arch_resolution: int = 32
## How near the edges of the land you can get, in metres, if there are no walls. With walls, see WayRingWalls.
@export_range(0.0, 5000.0) var edge_margin: float = 200.0

const _NEAREST: float = 2.0 # Metres from the edge of the land, just inside the wall: how near its foot you get.
const _SLOW_LOW: float = 120.0 # Metres from the wall at which nearing it slows down near the ground.
const _ARCH_HEIGHT: float = 1500.0 # Metres: the highest land its picture can hold.

var _arch: Dictionary[Vector3i, MeshInstance3D] = {}
var _arch_queue: Array[Vector3i] = []
var _arch_tasks: Array[int] = []
var _arch_results: Array[Dictionary] = [] # _mutex.
var _arch_indices: PackedInt32Array = PackedInt32Array()
var _arch_total: int = 0
var _arch_squares: int = 0 # arch_resolution, as far as the picture has room for it.
var _arch_land: Image # That picture: the colours of the cells' points (see WayCellBuilder),
var _arch_shape: Image # and how far under water they are, their height, and how level.
var _arch_settings: WaySettings # The same land without its small hills: they would only fray the shores of the arch.
# The walls and roof, set by WayRingWalls: metres up to the top of the walls and to the middle of the roof (0 = there
# are none), how near you can get, and how near you begin to slow down.
var _wall_height: float = 0.0
var _roof_height: float = 0.0
var _shell_gap: float = 0.0
var _slow_distance: float = 0.0
var _rib_from: float = 0.0 # Metres up at which the walls' ribs begin to stand out,
var _rib_to: float = 1.0 # and at which they do so fully.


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
	_arch_squares = clampi(floori(4096.0 / float(_around)), 1, arch_resolution)
	_arch_land = Image.create_empty(_around * _arch_squares, 2 * _rows() * _arch_squares + 1, false, Image.FORMAT_RGBA8)
	_arch_shape = Image.create_empty(_arch_land.get_width(), _arch_land.get_height(), false, Image.FORMAT_RGBA8)
	_arch_settings = settings.duplicate()
	_arch_settings.detail_octaves = mini(settings.detail_octaves, 2)
	_arch_settings.dune_height = 0.0
	_arch_settings.towns = false # Far smaller than its squares.
	_arch_settings.prepare()
	_arch_indices = WayCellBuilder.make_indices(_arch_squares)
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


## The land as it is without settings of your own: 1,000 km across, 50 km wide.
static func make_settings() -> WayRingSettings:
	var made: WayRingSettings = WayRingSettings.new()
	made.width = 1000000.0
	made.land_scaling = 0.0
	made.land_scale = 5.0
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
	var most: float = _most_along(clearance, _radius - radius_of(p))
	p.z = clampf(p.z, -most - _origin, most - _origin)
	return p


## Also below the roof.
func keep_inside(p: Vector3, clearance: float) -> Vector3:
	p = keep_off_start(p, clearance)
	var over: float = _radius - radius_of(p) - (get_ceiling(p) - clearance)
	if over > 0.0:
		p -= up_at(p) * over
	return super(p, clearance)


## Nearing a wall, or climbing towards the roof, gets slower and slower, and never quite gets there. Sideways under the
## roof, where it comes down to the walls, you follow it down. Moving away is never slowed. Near the ground you can go
## right up to the wall.
func ease_move(from: Vector3, to: Vector3, clearance: float) -> Vector3:
	if _slow_distance <= 0.0:
		return to
	var up: float = _radius - radius_of(to)
	var most: float = _most_along(clearance, up)
	var slow: float = lerpf(minf(_SLOW_LOW, _slow_distance), _slow_distance, rib_share(up))
	var side: float = signf(to.z - from.z)
	var gap: float = most - side * (from.z + _origin)
	to.z = side * (most - _ease_gap(gap, side * (to.z - from.z), slow)) - _origin if side != 0.0 else to.z
	var before: float = get_ceiling(from) - clearance - _radius + radius_of(from)
	var after: float = get_ceiling(to) - clearance - _radius + radius_of(to)
	if after < before: # Beside the walls the roof is low, so it slows you from nearer to it: not down at the ground.
		to += up_at(to) * (after - _ease_gap(before, before - after, minf(_slow_distance, get_ceiling(to) * 0.5)))
	return to


func get_room(p: Vector3) -> float:
	var room: float = super(p)
	if _wall_height > 0.0:
		room = minf(room, get_half_width() - absf(get_along(p)))
		room = minf(room, get_ceiling(p) + _shell_gap - _radius + radius_of(p))
	return maxf(room, 0.0)


## How high above the tube wall you can be at a scene position: just below the roof, or where it would be. INF = no limit.
func get_ceiling(p: Vector3) -> float:
	if _wall_height <= 0.0:
		return INF
	var share: float = minf(absf(get_along(p)) / get_half_width(), 1.0)
	return _wall_height + (_roof_height - _wall_height) * sqrt(1.0 - share * share) - _shell_gap


## WayRingWalls says here where the walls and roof are: metres up to the top of the walls and to the roof over the
## middle of the land, how near to them you can get, and how near you begin to slow down. Then how high up the ribs begin
## to stand out from the walls, and do so fully: below that you can get nearer.
func set_shell(wall: float, roof: float, gap: float, slow_distance: float, rib_from: float, rib_to: float) -> void:
	_wall_height = wall
	_roof_height = roof
	_shell_gap = gap
	_slow_distance = slow_distance
	_rib_from = rib_from
	_rib_to = maxf(rib_to, rib_from + 1.0)


## How far the ribs stand out from the walls this many metres up: 0 = not at all, 1 = fully.
func rib_share(up: float) -> float:
	return smoothstep(_rib_from, _rib_to, up)


## How far from the middle of the land you can get, this many metres up.
func _most_along(clearance: float, up: float) -> float:
	var gap: float = lerpf(_NEAREST, _shell_gap, rib_share(up)) if _wall_height > 0.0 else edge_margin
	return maxf(get_half_width() - gap - clearance, 0.0)


## What is left of a gap after moving this far towards the end of it: the speed falls with the gap, once that is less
## than slow. Exact, so it does not depend on the frame rate.
func _ease_gap(gap: float, move: float, slow: float) -> float:
	var free: float = maxf(gap - slow, 0.0)
	if move <= free:
		return gap - move
	return maxf(gap - free, 0.0) * exp(-(move - free) / slow)


func push_look() -> void:
	super()
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("ring_half", get_half_width())
		m.set_shader_parameter("ring_middle", -_origin)
		m.set_shader_parameter("air_height", air_height)
		m.set_shader_parameter("thin_air_color", thin_air_color)
		if m == ground_material:
			m.set_shader_parameter("walkway_width", settings.walkway_width)
			m.set_shader_parameter("ridge_width", settings.ridge_width)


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
		var place: Vector2i = Vector2i(key.y, key.z + _rows()) * _arch_squares
		_arch_land.blit_rect(r.land, Rect2i(Vector2i.ZERO, r.land.get_size()), place)
		_arch_shape.blit_rect(r.shape, Rect2i(Vector2i.ZERO, r.shape.get_size()), place)
	if not made.is_empty():
		_show_arch()
		if is_arch_ready():
			_paint_arch()


## On a worker thread.
func _build_arch_cell(key: Vector3i) -> void:
	var result: Dictionary = WayCellBuilder.build(_arch_settings, key, _arch_squares, _arch_indices, ground_material)
	_draw_arch_cell(result)
	_mutex.lock()
	_arch_results.append(result)
	_mutex.unlock()


## On a worker thread: a cell's points as two small pictures, for the big ones.
func _draw_arch_cell(result: Dictionary) -> void:
	var n: int = _arch_squares
	var arrays: Array = result.arrays # Not from the mesh: asking for those waits for the main thread, which may be waiting for this one to end.
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var land: Image = Image.create_empty(n, n + 1, false, Image.FORMAT_RGBA8)
	var shape: Image = Image.create_empty(n, n + 1, false, Image.FORMAT_RGBA8)
	for j: int in n + 1:
		for i: int in n: # The last column is the next cell's first.
			var v: int = j * (n + 1) + i
			var up: Vector2 = Vector2(-points[v].x, _radius - points[v].y)
			var height: float = _radius - up.length()
			var wet: float = 0.5 - (height - settings.water_level) / (2.0 * maxf(settings.lake_depth, 1.0)) if settings.lakes else 0.0
			land.set_pixel(i, j, colours[v])
			shape.set_pixel(i, j, Color(wet, height / _ARCH_HEIGHT, up.normalized().dot(Vector2(normals[v].x, normals[v].y))))
	result.land = land
	result.shape = shape


## Once all of the arch is made: from here on the ground's shader reads it from the pictures. Those blend smoothly where
## it is near and average out where it is far, instead of leaving stray pixels.
func _paint_arch() -> void:
	if not ground_material is ShaderMaterial:
		return
	var pictures: Dictionary[String, Image] = {"arch_land": _arch_land, "arch_shape": _arch_shape}
	for parameter: String in pictures:
		pictures[parameter].generate_mipmaps()
		ground_material.set_shader_parameter(parameter, ImageTexture.create_from_image(pictures[parameter]))
	ground_material.set_shader_parameter("arch_scale", float(_arch_squares) / _size)
	ground_material.set_shader_parameter("arch_height", _ARCH_HEIGHT)
	for key: Vector3i in _arch:
		_arch[key].set_instance_shader_parameter("arch_from", settings.around_start(float(key.y) * _size).x)
	_arch_land = null
	_arch_shape = null


## The arch shows where there is no real land yet. Once its big cell is built, there always is.
func _show_arch() -> void:
	for key: Vector3i in _arch:
		_arch[key].visible = not (_base.has(key) and _nodes.has(key))
