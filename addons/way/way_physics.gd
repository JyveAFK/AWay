class_name WayPhysics
extends Node3D
## Gravity that pulls out towards the walls, and solid ground, trees, buildings and city. Put it
## under a WayWorld.
##
## A WayCity has its own gravity, towards its plinths or its hub: gravity_at() and up_at() know about both.
##
## Every RigidBody3D in the scene is pulled by itself: just add it, anywhere. Its mass, gravity_scale
## and damping work as usual. A CharacterBody3D gets solid ground too, but moves itself: add
## gravity_at() to its velocity and use up_at() as its up_direction.
## The land and what stands on it are only made solid near these bodies. When the world moves back, they move with it.
## Godot's own downward gravity is switched off for as long as this node is in the scene.

enum Trees { OFF, TRUNKS, TRUNKS_AND_CROWNS }
enum Buildings { OFF, BOXES, EXACT }

## Off = weightless: things keep drifting the way they were going.
@export var gravity: bool = true:
	set(value):
		gravity = value
		_wake()
## The pull of the Way, in metres per second, per second. 9.8 = Earth. The city has its own setting.
@export_range(0.0, 50.0, 0.1) var strength: float = 9.8:
	set(value):
		strength = value
		_wake()
## Gravity is at full strength this many metres from the centre line, and fades to nothing on it.
## 0 = full strength everywhere.
@export_range(0.0, 10000.0, 50.0) var fade_radius: float = 1500.0:
	set(value):
		fade_radius = value
		_wake()

@export_group("Solid ground")
## Off = things fall through the land.
@export var solid_ground: bool = true
## Ground is solid at least this many metres around each body. Raise it for very big ones.
@export_range(5.0, 500.0, 1.0) var ground_reach: float = 25.0
## Of everything solid here, the city too.
@export_flags_3d_physics var ground_layer: int = 1
@export var ground_friction: float = 1.0
## Trunks alone let things through the leaves. Crowns are plain rounded shapes, and cost more.
@export var solid_trees: Trees = Trees.TRUNKS
## Exact follows each mesh. Boxes are plain boxes round them: better for very detailed meshes of your own.
@export var solid_buildings: Buildings = Buildings.EXACT

const _LOOK_EVERY: int = 6 # Physics frames between looks at which ground is needed.
const _KEEP_FRAMES: int = 300 # Physics frames that ground nobody is near is kept.
const _MOST_SQUARES: int = 24 # Smallest cells are cut into tiles no finer than this: big ones make a frame late.
const _SUNK: float = 1.0 # Metres under the ground at which something has slipped through.

var _way: WayWorld
var _bodies: Array[PhysicsBody3D] = [] # Everything looked after, parents before children.
var _tiles: Dictionary = {} # Vector2i(around, along) -> WayGroundTile, solid.
var _waiting: Array[Vector2i] = []
var _task: int = -1
var _building: WayGroundTile
var _solids: WaySolids # What stands on the ground. Null until the trees are ready.
var _reach: float = 0.0 # ground_reach, or more for wide buildings.
var _indices: PackedInt32Array = PackedInt32Array()
var _tile_size: float = 0.0
var _tiles_around: int = 0
var _squares: int = 0 # Along one side of a tile.
var _material: PhysicsMaterial
var _space: RID
var _godot_gravity: float = 0.0
var _city: WayCity # The one made solid.
var _city_fitted: int = 0
var _city_along: float = 0.0
var _city_body: StaticBody3D
var _city_pieces: Array[PackedVector3Array] = [] # Not solid yet.
var _city_task: int = -1
var _aboard: Dictionary = {} # Each body at work -> whether the city carries it.


func _enter_tree() -> void:
	_way = get_parent() as WayWorld
	if _way == null:
		push_warning("WayPhysics: put this node under a WayWorld.")
		set_physics_process(false)
		return
	_way.physics = self
	process_physics_priority = -10 # After the city has moved, before the bodies do.
	_space = get_world_3d().space
	_godot_gravity = PhysicsServer3D.area_get_param(_space, PhysicsServer3D.AREA_PARAM_GRAVITY)
	PhysicsServer3D.area_set_param(_space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	get_tree().node_added.connect(_on_node_added)
	get_tree().node_removed.connect(_on_node_removed)
	for node: Node in get_tree().root.find_children("*", "PhysicsBody3D", true, false):
		_on_node_added(node)
	_way.origin_shifted.connect(_on_origin_shifted)


func _ready() -> void:
	if _way == null:
		return
	_tile_size = _way.settings.cell_size() / float(1 << _way.get_levels())
	_tiles_around = _way.settings.cells_around() << _way.get_levels()
	_squares = _way.get_ground_squares()
	while _squares % 2 == 0 and _squares > _MOST_SQUARES:
		_squares /= 2
		_tile_size *= 0.5
		_tiles_around *= 2
	_indices = WayCellBuilder.make_indices(_squares)
	_material = PhysicsMaterial.new()
	_material.friction = ground_friction
	_reach = ground_reach


func _exit_tree() -> void:
	if _way == null:
		return
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_drop_city()
	get_tree().node_added.disconnect(_on_node_added)
	get_tree().node_removed.disconnect(_on_node_removed)
	_way.origin_shifted.disconnect(_on_origin_shifted)
	PhysicsServer3D.area_set_param(_space, PhysicsServer3D.AREA_PARAM_GRAVITY, _godot_gravity)
	_bodies.clear()
	_way.physics = null


# ---------------------------------------------------------------- public helpers

## The pull at a scene position, in metres per second, per second: straight away from the centre line,
## or the city's among its towers.
func gravity_at(p: Vector3) -> Vector3:
	return _pull(p) if gravity else Vector3.ZERO


## Up for someone standing at a scene position: towards the centre line, or away from what the city's
## towers stand on. The same with gravity off. With a city round a hub it turns right over where the two pulls meet.
func up_at(p: Vector3, fallback: Vector3 = Vector3.UP) -> Vector3:
	var up: Vector3 = _way.up_at(p, fallback)
	var pull: Vector3 = _pull(p)
	if _way.city != null and _way.city.has_ends() and _find_city_share(p) > 0.0:
		return -pull.normalized() if pull.length() > 0.001 else up
	return -up if pull.dot(up) > 0.0 else up


## The Way's pull and the city's together, gravity on or off.
func _pull(p: Vector3) -> Vector3:
	var r: float = _way.radius_of(p)
	var out: float = strength * (smoothstep(0.0, fade_radius, r) if fade_radius > 0.0 else 1.0) * _way.get_pull_share(p)
	var pull: Vector3 = -_way.up_at(p, Vector3.ZERO) * out
	var share: float = _find_city_share(p)
	return pull.lerp(_way.city.down_at(p) * _way.city.gravity_strength, share) if share > 0.0 else pull


func _find_city_share(p: Vector3) -> float:
	var city: WayCity = _way.city
	return city.gravity_share(p) if city != null and city.visible and city.gravity_strength > 0.0 else 0.0


## True where the city's own gravity decides which way is down.
func is_city_down(p: Vector3) -> bool:
	return is_aboard(p) and (not _way.city.has_ends() or _find_city_share(p) > 0.5)


## True in the city's surroundings, where things are carried along with it. A velocity there counts
## from the moving city.
func is_aboard(p: Vector3) -> bool:
	return _way.city != null and _way.city.visible and _way.city.gravity_strength > 0.0 and _way.city.field_at(p) > 0.5


## True while something solid that belongs near a scene position is still being made.
func is_waiting_at(p: Vector3) -> bool:
	if not solid_ground:
		return false
	if is_aboard(p):
		return _way.city != _city or _way.city.fitted != _city_fitted or _city_task >= 0 or not _city_pieces.is_empty()
	return _way.has_ground(p) and not is_solid_at(p) and _way.get_radius() - _way.radius_of(p) - _way.get_height(p) < _reach


## True once the ground under a scene position is solid, with what stands on it.
func is_solid_at(p: Vector3) -> bool:
	return _tiles.has(_tile_at(p))


## Height above the tube wall of the ground under a scene position: the solid ground where there is
## some, and what it will be where there is not.
func get_ground_height(p: Vector3) -> float:
	var tile: WayGroundTile = _tiles.get(_tile_at(p))
	return tile.height(_around_of(p), _way.get_along(p)) if tile != null else _way.get_height(p)


## Squares of ground that are solid now.
func get_tile_count() -> int:
	return _tiles.size()


# ---------------------------------------------------------------- bodies

func _on_node_added(node: Node) -> void:
	# (While a scene is starting, what is not in it yet arrives by itself a moment later.)
	if (node is RigidBody3D or node is CharacterBody3D) and node.is_inside_tree() and not _bodies.has(node):
		if node.get_world_3d() == get_world_3d():
			_bodies.append(node)


func _on_node_removed(node: Node) -> void:
	if node is PhysicsBody3D:
		_bodies.erase(node)
		_aboard.erase(node)


## Bodies at rest sleep, and would not notice that gravity changed.
func _wake() -> void:
	for body: PhysicsBody3D in _bodies:
		if body is RigidBody3D:
			body.sleeping = false


func _physics_process(delta: float) -> void:
	_move_city(delta)
	for body: PhysicsBody3D in _bodies:
		var rigid: RigidBody3D = body as RigidBody3D
		if rigid == null or rigid.sleeping or rigid.freeze:
			continue
		var p: Vector3 = rigid.global_position
		if not rigid.custom_integrator:
			var pull: Vector3 = gravity_at(p) * rigid.gravity_scale
			if pull != Vector3.ZERO:
				rigid.apply_central_force(pull * rigid.mass)
		var clear: Vector3 = _way.stop_move(p - rigid.linear_velocity * delta, p, 0.0)
		if clear != p: # Nothing gets into the end cap, or through a wheel station's glass.
			var out: Vector3 = (clear - p).normalized()
			rigid.global_position = clear
			rigid.linear_velocity -= out * minf(rigid.linear_velocity.dot(out), 0.0) * 1.3
	if solid_ground:
		_collect()
		if Engine.get_physics_frames() % _LOOK_EVERY == 0:
			_look_around()
		_start_job()


## Moves every body back with the world. The camera or target the world follows was moved already,
## and may be part of one of them.
func _on_origin_shifted(offset: Vector3) -> void:
	var followed: Node3D = _way.target if _way.target != null else get_viewport().get_camera_3d()
	var followed_at: Vector3 = followed.global_position if followed != null else Vector3.ZERO
	var places: PackedVector3Array = PackedVector3Array()
	for body: PhysicsBody3D in _bodies:
		places.append(body.global_position - (Vector3.ZERO if body == followed and _way.move_target_on_shift else offset))
	for i: int in _bodies.size():
		_bodies[i].global_position = places[i]
	if followed != null:
		followed.global_position = followed_at
	for tile: WayGroundTile in _tiles.values():
		tile.body.position = _tile_place(tile.key)
	if _city_body != null:
		_city_body.position = _city_place()


# ---------------------------------------------------------------- the city

## Keeps the solid city where the city is, and carries along what is in its surroundings: it moves
## as if the city stood still. Going in or out changes a velocity by the city's own.
func _move_city(delta: float) -> void:
	var city: WayCity = _way.city if _way.city != null and _way.city.visible else null
	if city != _city or (city != null and city.fitted != _city_fitted):
		_drop_city()
		_city = city
		if city != null:
			_make_city()
	if _city_task >= 0 and WorkerThreadPool.is_task_completed(_city_task):
		WorkerThreadPool.wait_for_task_completion(_city_task)
		_city_task = -1
	if _city_task < 0 and not _city_pieces.is_empty():
		_add_shape(_city_body, _city_pieces.pop_back())
	if city == null:
		_aboard.clear()
		return
	var step: Vector3 = Vector3(0.0, 0.0, city.along - _city_along)
	_city_along = city.along
	if _city_body != null:
		_city_body.position = _city_place()
	var speed: Vector3 = step / delta
	if absf(step.z) >= 100.0:
		step = Vector3.ZERO # Put elsewhere, not moving: nothing goes with it.
		speed = Vector3.ZERO
	var places: Dictionary = {}
	for body: PhysicsBody3D in _bodies:
		if not body.can_process():
			_aboard.erase(body)
			continue
		var p: Vector3 = body.global_position
		var inside: bool = is_aboard(p)
		if inside != _aboard.get(body, inside): # (New ones start with a velocity that fits already.)
			body.set(&"linear_velocity" if body is RigidBody3D else &"velocity", _velocity_of(body) + speed * (-1.0 if inside else 1.0))
		_aboard[body] = inside
		if inside and step != Vector3.ZERO:
			places[body] = p + step
	for body: PhysicsBody3D in places: # Noted first: some may be inside others.
		body.global_position = places[body]


## Where the solid city stands in the scene.
func _city_place() -> Vector3:
	var centre: Vector2 = _way.get_centre()
	return Vector3(centre.x, centre.y, _city_along - _way.get_origin())


static func _velocity_of(body: PhysicsBody3D) -> Vector3:
	return (body as RigidBody3D).linear_velocity if body is RigidBody3D else (body as CharacterBody3D).velocity


func _make_city() -> void:
	_city_fitted = _city.fitted
	_city_along = _city.along
	var faces: PackedVector3Array = _city.get_solid_faces() if solid_ground else PackedVector3Array()
	if faces.is_empty():
		return
	_city_body = _make_body()
	add_child(_city_body)
	_city_task = WorkerThreadPool.add_task(WaySolids.split.bind(faces, _city.get_longest() * 2.0, _city_pieces), true, "Way solid city")


func _drop_city() -> void:
	if _city_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_city_task)
		_city_task = -1
	_city_pieces = []
	if _city_body != null:
		_city_body.queue_free()
		_city_body = null
	_city = null


# ---------------------------------------------------------------- solid ground

func _make_body() -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = ground_layer
	body.collision_mask = 0
	body.physics_material_override = _material
	return body


func _add_shape(body: StaticBody3D, faces: PackedVector3Array) -> void:
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var solid: CollisionShape3D = CollisionShape3D.new()
	solid.shape = shape
	body.add_child(solid)


## Finds out what trees and buildings there are, once they are ready.
func _prepare_solids() -> void:
	_solids = _way.make_solids()
	if _way.trees != null and solid_trees != Trees.OFF and _way.trees.get_placer() != null:
		_solids.use_trees(_way.trees, solid_trees == Trees.TRUNKS_AND_CROWNS)
	if solid_buildings != Buildings.OFF:
		_solids.use_world(_way, solid_buildings == Buildings.BOXES)
	_reach = maxf(ground_reach, _solids.widest + 5.0)


func _around_of(p: Vector3) -> float:
	return fposmod(_way.angle_of(p), TAU) * _way.get_radius()


func _tile_at(p: Vector3) -> Vector2i:
	return Vector2i(posmod(floori(_around_of(p) / _tile_size), _tiles_around), floori(_way.get_along(p) / _tile_size))


## Where a tile's body stands in the scene: on the tube wall, at its middle angle and its start.
func _tile_place(key: Vector2i) -> Vector3:
	return _way.point((float(key.x) + 0.5) * _tile_size / _way.get_radius(), _way.get_radius(), float(key.y) * _tile_size - _way.get_origin())


## Finds the ground needed under and just ahead of each body, drops what nobody is near, and lifts
## out anything that slipped through: very fast, or there before the ground was.
func _look_around() -> void:
	var now: int = Engine.get_physics_frames()
	_waiting.clear()
	for body: PhysicsBody3D in _bodies:
		if not body.can_process():
			continue
		var p: Vector3 = body.global_position
		if not _way.has_ground(p):
			continue
		var rigid: RigidBody3D = body as RigidBody3D
		var velocity: Vector3 = _velocity_of(body)
		var height: float = get_ground_height(p)
		var above: float = _way.get_radius() - _way.radius_of(p) - height
		if rigid != null and not rigid.freeze and above < -_SUNK:
			rigid.global_position = _way.point(_way.angle_of(p), _way.get_radius() - height - 0.5, p.z)
			var up: Vector3 = _way.up_at(p)
			rigid.linear_velocity = velocity - up * minf(velocity.dot(up), 0.0)
		if above > maxf(_reach * 2.0, _solids.tallest + _reach if _solids != null else 0.0) + velocity.length() * 2.0:
			continue # Too high to land soon.
		_need(p, now)
		_need(p + velocity * 0.5, now)
	for key: Vector2i in _tiles.keys():
		var tile: WayGroundTile = _tiles[key]
		if now - tile.last_needed > _KEEP_FRAMES:
			tile.body.queue_free()
			_tiles.erase(key)


## Asks for the ground within reach of a place.
func _need(p: Vector3, now: int) -> void:
	var around: float = _around_of(p)
	var along: float = _way.get_along(p)
	for l: int in range(_way.settings.first_along(floori((along - _reach) / _tile_size)), floori((along + _reach) / _tile_size) + 1):
		for a: int in range(floori((around - _reach) / _tile_size), floori((around + _reach) / _tile_size) + 1):
			var key: Vector2i = Vector2i(posmod(a, _tiles_around), l)
			var tile: WayGroundTile = _tiles.get(key)
			if tile != null:
				tile.last_needed = now
			elif not _waiting.has(key) and not (_building != null and _building.key == key):
				_waiting.append(key)


func _start_job() -> void:
	if _task >= 0 or _waiting.is_empty() or (_way.trees != null and not _way.trees.is_ready):
		return
	if _solids == null:
		_prepare_solids()
	_building = _way.make_ground_tile()
	_building.key = _waiting.pop_front()
	_building.size = _tile_size
	_building.squares = _squares
	_task = WorkerThreadPool.add_task(_building.build.bind(_way.settings, _indices, _solids, _way.get_levels()), true, "Way solid ground")


func _collect() -> void:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var tile: WayGroundTile = _building
	_building = null
	tile.body = _make_body()
	if not tile.faces.is_empty(): # Beyond a wheel station's walls there is nothing.
		_add_shape(tile.body, tile.faces)
	tile.faces = PackedVector3Array()
	var angle: float = (float(tile.key.x) + 0.5) * _tile_size / _way.get_radius()
	tile.body.transform = Transform3D(WayFrame.basis_at(angle), _tile_place(tile.key))
	tile.last_needed = Engine.get_physics_frames()
	add_child(tile.body)
	_tiles[tile.key] = tile
