class_name WayPhysics
extends Node3D
## Gravity that pulls out towards the walls, and solid ground. Put it under a WayWorld.
##
## Every RigidBody3D in the scene is pulled by itself: just add it, anywhere. Its mass, gravity_scale
## and damping work as usual. A CharacterBody3D gets solid ground too, but moves itself: add
## gravity_at() to its velocity and use WayFrame.up_at() as its up_direction.
## Ground is only made solid near these bodies. When the world moves back, they move with it.
## Godot's own downward gravity is switched off for as long as this node is in the scene.

## Off = weightless: things keep drifting the way they were going.
@export var gravity: bool = true:
	set(value):
		gravity = value
		_wake()
## Metres per second, per second. 9.8 = Earth.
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
@export_flags_3d_physics var ground_layer: int = 1
@export var ground_friction: float = 1.0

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
var _indices: PackedInt32Array = PackedInt32Array()
var _tile_size: float = 0.0
var _tiles_around: int = 0
var _squares: int = 0 # Along one side of a tile.
var _material: PhysicsMaterial
var _space: RID
var _godot_gravity: float = 0.0


func _enter_tree() -> void:
	_way = get_parent() as WayWorld
	if _way == null:
		push_warning("WayPhysics: put this node under a WayWorld.")
		set_physics_process(false)
		return
	_way.physics = self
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
	_tile_size = _way.settings.cell_size() / float(1 << _way.max_lod)
	_tiles_around = _way.settings.cells_around() << _way.max_lod
	_squares = _way.cell_resolution
	while _squares % 2 == 0 and _squares > _MOST_SQUARES:
		_squares /= 2
		_tile_size *= 0.5
		_tiles_around *= 2
	_indices = WayCellBuilder.make_indices(_squares)
	_material = PhysicsMaterial.new()
	_material.friction = ground_friction


func _exit_tree() -> void:
	if _way == null:
		return
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	get_tree().node_added.disconnect(_on_node_added)
	get_tree().node_removed.disconnect(_on_node_removed)
	_way.origin_shifted.disconnect(_on_origin_shifted)
	PhysicsServer3D.area_set_param(_space, PhysicsServer3D.AREA_PARAM_GRAVITY, _godot_gravity)
	_bodies.clear()
	_way.physics = null


# ---------------------------------------------------------------- public helpers

## The pull at a scene position, in metres per second, per second: straight away from the centre line.
func gravity_at(p: Vector3) -> Vector3:
	var r: float = WayFrame.radius_of(p)
	if not gravity or r < 0.001:
		return Vector3.ZERO
	return Vector3(p.x / r, p.y / r, 0.0) * strength * (smoothstep(0.0, fade_radius, r) if fade_radius > 0.0 else 1.0)


## True once the ground under a scene position is solid.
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


## Bodies at rest sleep, and would not notice that gravity changed.
func _wake() -> void:
	for body: PhysicsBody3D in _bodies:
		if body is RigidBody3D:
			body.sleeping = false


func _physics_process(_delta: float) -> void:
	for body: PhysicsBody3D in _bodies:
		var rigid: RigidBody3D = body as RigidBody3D
		if rigid == null or rigid.sleeping or rigid.freeze:
			continue
		var p: Vector3 = rigid.global_position
		if not rigid.custom_integrator:
			var pull: Vector3 = gravity_at(p) * rigid.gravity_scale
			if pull != Vector3.ZERO:
				rigid.apply_central_force(pull * rigid.mass)
		var clear: Vector3 = _way.keep_off_start(p, 0.0)
		if clear != p: # Nothing gets into the end cap.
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
		tile.body.position -= offset


# ---------------------------------------------------------------- solid ground

func _around_of(p: Vector3) -> float:
	return fposmod(WayFrame.angle_of(p), TAU) * _way.get_radius()


func _tile_at(p: Vector3) -> Vector2i:
	return Vector2i(posmod(floori(_around_of(p) / _tile_size), _tiles_around), floori(_way.get_along(p) / _tile_size))


## Finds the ground needed under and just ahead of each body, drops what nobody is near, and lifts
## out anything that slipped through: very fast, or there before the ground was.
func _look_around() -> void:
	var now: int = Engine.get_physics_frames()
	_waiting.clear()
	for body: PhysicsBody3D in _bodies:
		if not body.can_process():
			continue
		var p: Vector3 = body.global_position
		var rigid: RigidBody3D = body as RigidBody3D
		var velocity: Vector3 = rigid.linear_velocity if rigid != null else (body as CharacterBody3D).velocity
		var height: float = get_ground_height(p)
		var above: float = _way.get_radius() - WayFrame.radius_of(p) - height
		if rigid != null and not rigid.freeze and above < -_SUNK:
			rigid.global_position = WayFrame.point(WayFrame.angle_of(p), _way.get_radius() - height - 0.5, p.z)
			var up: Vector3 = WayFrame.up_at(p)
			rigid.linear_velocity = velocity - up * minf(velocity.dot(up), 0.0)
		if above > ground_reach * 2.0 + velocity.length() * 2.0:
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
	for l: int in range(maxi(floori((along - ground_reach) / _tile_size), 0), floori((along + ground_reach) / _tile_size) + 1):
		for a: int in range(floori((around - ground_reach) / _tile_size), floori((around + ground_reach) / _tile_size) + 1):
			var key: Vector2i = Vector2i(posmod(a, _tiles_around), l)
			var tile: WayGroundTile = _tiles.get(key)
			if tile != null:
				tile.last_needed = now
			elif not _waiting.has(key) and not (_building != null and _building.key == key):
				_waiting.append(key)


func _start_job() -> void:
	if _task >= 0 or _waiting.is_empty():
		return
	_building = WayGroundTile.new()
	_building.key = _waiting.pop_front()
	_building.size = _tile_size
	_building.squares = _squares
	_task = WorkerThreadPool.add_task(_building.build.bind(_way.settings, _indices), true, "Way solid ground")


func _collect() -> void:
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var tile: WayGroundTile = _building
	_building = null
	var shape: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
	shape.set_faces(tile.faces)
	tile.faces = PackedVector3Array()
	var solid: CollisionShape3D = CollisionShape3D.new()
	solid.shape = shape
	tile.body = StaticBody3D.new()
	tile.body.collision_layer = ground_layer
	tile.body.collision_mask = 0
	tile.body.physics_material_override = _material
	tile.body.add_child(solid)
	var angle: float = (float(tile.key.x) + 0.5) * _tile_size / _way.get_radius()
	tile.body.transform = Transform3D(WayFrame.basis_at(angle),
			WayFrame.point(angle, _way.get_radius(), float(tile.key.y) * _tile_size - _way.get_origin()))
	tile.last_needed = Engine.get_physics_frames()
	add_child(tile.body)
	_tiles[tile.key] = tile
