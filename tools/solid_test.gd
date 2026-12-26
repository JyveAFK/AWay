extends SceneTree
## Checks that buildings, trees and the city are solid where they are drawn, and the city's own gravity:
## which way it pulls and where it ends, walking its streets, being carried when it moves, and leaving it.
## Run: godot --headless --fixed-fps 60 --path . -s tools/solid_test.gd
## Add "-- --only=trees,walk" for some of it: buildings, town, trees, pull, walk, moving, leaving.

const _START: float = 3000.0 # Metres along.
const _CITY: float = 20000.0

var _failed: bool = false
var _only: PackedStringArray = PackedStringArray()
var _way: WayWorld
var _physics: WayPhysics
var _towns: WayTowns
var _city: WayCity
var _camera: Camera3D
var _walker: CharacterBody3D
var _balls: Node3D
var _probe: RigidBody3D # Makes what is near it solid.


func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = a.trim_prefix("--only=").split(",")
	_run()


func _check(what: String, passed: bool) -> void:
	print("%s: %s" % ["ok" if passed else "WRONG", what])
	_failed = _failed or not passed


func _run() -> void:
	_way = WayWorld.new()
	_way.view_distance = 5000.0
	_way.max_jobs = 1
	_way.shift_distance = 0.0
	_physics = WayPhysics.new()
	_way.add_child(WayTrees.new())
	_towns = WayTowns.new()
	_way.add_child(_towns)
	_way.add_child(_physics)
	_way.add_child(WaySound.new())
	_city = load("res://city/city.tscn").instantiate()
	_city.along = _CITY
	_way.add_child(_city)
	_camera = Camera3D.new()
	_camera.set_script(load("res://demo/fly_camera.gd"))
	_camera.way = _way
	_walker = CharacterBody3D.new()
	_walker.set_script(load("res://demo/walker.gd"))
	_walker.way = _way
	_walker.camera = _camera
	_camera.walker = _walker
	var solid: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	solid.shape = capsule
	solid.position.y = 0.9
	_walker.add_child(solid)
	_balls = Node3D.new()
	_balls.set_script(load("res://demo/ball_thrower.gd"))
	_balls.way = _way
	_balls.camera = _camera
	_probe = RigidBody3D.new()
	_probe.freeze = true
	_probe.collision_layer = 0
	_camera.position = Vector3(0.0, -3500.0, _START)
	for node: Node in [_way, _camera, _walker, _balls, _probe]:
		root.add_child(node)
	await process_frame
	while not _way.trees.is_ready:
		await process_frame
	var tests: Dictionary = {"buildings": _test_buildings, "town": _test_town, "trees": _test_trees, "pull": _test_city_pull,
		"walk": _test_city_walk, "moving": _test_city_moving, "leaving": _test_city_leaving}
	for test: String in tests:
		if _only.is_empty() or test in _only:
			await tests[test].call()
	print("SOLID TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


# ---------------------------------------------------------------- helpers

## Makes the surroundings of a place solid.
func _ready_at(p: Vector3) -> void:
	_probe.global_position = p
	for i: int in 20:
		await physics_frame
	while _physics._task >= 0 or not _physics._waiting.is_empty() or _physics.is_waiting_at(p):
		await physics_frame
	await physics_frame


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _way.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _height_of(p: Vector3) -> float:
	return _way.get_radius() - _way.radius_of(p)


## The first town past the start with ordinary streets. tools/village_test.gd looks at the ringed villages.
func _find_town() -> WayTown:
	for l: int in 20:
		for a: int in _way.settings.town_sites_around():
			var town: WayTown = _way.settings.town_on(Vector2i(a, l))
			if town != null and town.rings == 0 and town.along > _START:
				return town
	return null


## Starts walking at a scene position and lets the walker land.
func _land(p: Vector3) -> void:
	_camera.global_position = p
	_camera.global_basis = Basis(Vector3.UP, PI)
	_camera.set_walking(true)
	_walker.set_physics_process(false)
	for i: int in 60 * 10:
		await _step(Vector2.ZERO)
		if _walker.is_on_floor():
			return


func _step(wish: Vector2, jump: bool = false) -> void:
	await physics_frame
	while _physics.is_waiting_at(_walker.global_position):
		await physics_frame
	_walker.step(wish, jump, 1.0 / 60.0)


func _turn_view(by: float) -> void:
	_camera.global_basis = Basis(_walker.up_direction, by) * _camera.global_basis


# ---------------------------------------------------------------- on the land

func _test_buildings() -> void:
	var town: WayTown = _find_town()
	var plan: WayTownPlan = WayTownPlan.new()
	for meshes: Array in _towns.get_library():
		plan.kinds.append(meshes.size())
	plan.build(_way.settings, town.site)
	var site: Transform3D = WayTowns.site_transform(_way.settings, town.site)
	var worst: float = 0.0
	var tested: int = 0
	var missed: int = 0
	var slowest: int = 0
	for key: Vector2i in plan.buffers:
		var tall: float = (_towns.get_library()[key.x][key.y] as Mesh).get_aabb().end.y
		for i: int in range(0, plan.buffers[key].size(), WayTownPlan.FLOATS * 9):
			var place: Transform3D = site * WaySolids._transform(plan.buffers[key], i)
			var from: int = Time.get_ticks_msec()
			await _ready_at(place * Vector3(0.0, tall, 0.0))
			slowest = maxi(slowest, Time.get_ticks_msec() - from)
			# Down onto the drawn triangle nearest the middle of the roof.
			var local: Vector3 = Vector3(0.3, tall + 5.0, 0.2)
			var highest: float = -INF
			var faces: PackedVector3Array = (_towns.get_library()[key.x][key.y] as Mesh).get_faces()
			for f: int in range(0, faces.size(), 3):
				var on: Variant = Geometry3D.ray_intersects_triangle(local, Vector3.DOWN, faces[f], faces[f + 1], faces[f + 2])
				if on != null:
					highest = maxf(highest, on.y)
			var hit: Dictionary = _ray(place * local, place * Vector3(0.3, 0.0, 0.2))
			tested += 1
			if hit.is_empty():
				missed += 1
			else:
				worst = maxf(worst, absf(((place.affine_inverse() * (hit.position as Vector3)).y - highest) * place.basis.y.length()))
	_check("%d buildings of %d kinds are solid where they are drawn (%d missed, roofs within %.3f m)" % [tested, plan.buffers.size(), missed, worst], missed == 0 and worst < 0.02 and tested > 20)



## Walks about a town for a while, turning now and then.
func _test_town() -> void:
	var town: WayTown = _find_town()
	var middle: Vector3 = _way.point(town.around / _way.get_radius(), _way.get_radius() - town.height - 60.0, town.along + 33.0)
	await _land(middle)
	_check("starts on top of whatever is below (%.1f m above the ground)" % (_height_of(_walker.global_position) - town.height), _walker.is_on_floor())
	var lowest: float = INF
	var bumps: int = 0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	for i: int in 60 * 90:
		if i % 240 == 0:
			_turn_view(rng.randf_range(1.0, 2.5))
		await _step(Vector2(0.0, 2.0))
		bumps += int(_walker.is_on_wall())
		lowest = minf(lowest, _height_of(_walker.global_position) - _physics.get_ground_height(_walker.global_position))
	_check("walks about town for 90 s, against a wall for %d frames, never under the ground (%.2f m)" % [bumps, lowest], bumps > 30 and lowest > -0.2)
	_camera.set_walking(false)


func _test_trees() -> void:
	var smallest: float = _way.settings.cell_size() / float(1 << _way.get_levels())
	var placer: WayTreePlacer = _way.trees.get_placer()
	var kinds: Array[int] = [0, 0, 0]
	var wrong: int = 0
	var tree: Transform3D
	for l: int in range(int(_START / smallest), 600, 3):
		for a: int in range(0, _way.settings.cells_around() << _way.get_levels(), 7):
			if kinds.min() >= 25:
				break
			var key: Vector3i = Vector3i(_way.get_levels(), a, l)
			var planted: Array[PackedFloat32Array] = WayCellBuilder.build(_way.settings, key, _way.cell_resolution, WayCellBuilder.make_indices(_way.cell_resolution), null, placer).trees
			var angle: float = (float(a) + 0.5) * smallest / _way.get_radius()
			var cell: Transform3D = Transform3D(WayFrame.basis_at(angle), _way.point(angle, _way.get_radius(), float(l) * smallest))
			for kind: int in planted.size():
				if planted[kind].is_empty() or kinds[kind] >= 25:
					continue
				for i: int in range(0, mini(planted[kind].size(), placer.stride * 5), placer.stride):
					var place: Transform3D = cell * WaySolids._transform(planted[kind], i)
					await _ready_at(place * Vector3(0.0, 0.1, 0.0))
					# Knee high, from 3 m to one side, at the trunk's own foot.
					var foot: Vector4 = WayTreeModels._slices(_way.trees._models[kind].get_faces())[1]
					var size: float = place.basis.y.length()
					var at: Vector3 = place * Vector3(foot.x, 1.6 / size, foot.z)
					var hit: Dictionary = _ray(at + place.basis.x.normalized() * 3.0, at)
					kinds[kind] += 1
					var out: float = (hit.position as Vector3).distance_to(at) if not hit.is_empty() else 99.0
					if out > foot.w * size * 1.3 + 0.1 or out < foot.w * size * 0.6 - 0.1:
						wrong += 1
					tree = place
	_check("%d conifers, %d broadleaves and %d palms have solid trunks where they are drawn (%d wrong)" % [kinds[0], kinds[1], kinds[2], wrong], wrong == 0 and kinds.min() > 0)
	await _ready_at(tree.origin)
	var before: Vector3 = tree * Vector3(0.0, 0.1, 0.3)
	var ball: RigidBody3D = _balls.throw()
	ball.global_position = before
	ball.linear_velocity = -tree.basis.z.normalized() * 60.0
	var through: bool = false
	for i: int in 30:
		await physics_frame
		through = through or (tree.affine_inverse() * ball.global_position).z < -0.1
	_check("a ball at 60 m/s bounces off a trunk", not through)
	ball.queue_free()

	for crowns: bool in [false, true]:
		for kind: int in 3:
			var faces: PackedVector3Array = _way.trees.get_solid(kind, crowns)
			var room: AABB = AABB(faces[0], Vector3.ZERO)
			for p: Vector3 in faces:
				room = room.expand(p)
			var drawn: AABB = _way.trees._models[kind].get_aabb()
			@warning_ignore("integer_division")
			_check("kind %d %s: %d triangles, %.2f wide and %.2f tall, of %.2f" % [kind, "with crown" if crowns else "trunk", faces.size() / 3, maxf(room.size.x, room.size.z), room.end.y, maxf(drawn.size.x, drawn.size.z)],
				room.end.y <= 1.0 and faces.size() / 3 < 400 and (maxf(room.size.x, room.size.z) > maxf(drawn.size.x, drawn.size.z) * 0.6 if crowns else maxf(room.size.x, room.size.z) < 0.2))


# ---------------------------------------------------------------- the city

func _in_city(angle: float, radius: float, z: float) -> Vector3:
	return _way.point(angle, radius, _city.along - _way.get_origin() + z)


func _test_city_pull() -> void:
	var right: bool = true
	for k: int in 12:
		for r: float in [131.0, 300.0, 499.0]:
			var p: Vector3 = _in_city(TAU * k / 12.0, r, -450.0 + 80.0 * k)
			right = right and _physics.gravity_at(p).distance_to(_way.up_at(p) * 9.8) < 0.01 and _physics.up_at(p).dot(_way.up_at(p)) < -0.99
	_check("among the towers it pulls to the hub at 9.8, and up is away from it", right)
	var turns: float = 0.0
	for r: int in range(500, 700):
		if _physics.up_at(_in_city(1.0, r, 0.0)).dot(_way.up_at(_in_city(1.0, r, 0.0))) < 0.0:
			turns = r
	_check("the pull turns round %.0f m out" % turns, turns > 520.0 and turns < 600.0)
	var clear: Vector3 = _in_city(1.0, 700.0, 0.0)
	var past: Vector3 = _in_city(1.0, 300.0, 700.0)
	var inside: Vector3 = _in_city(1.0, 80.0, 0.0)
	_check("past the towers, past the ends and in the hole it is the Way's: %.2f, %.2f, %.2f" % [_physics.gravity_at(clear).length(), _physics.gravity_at(past).length(), _physics.gravity_at(inside).length()],
		_physics.gravity_at(clear).dot(clear) > 0.0 and _physics.gravity_at(past).dot(_way.up_at(past)) < 0.0 and _physics.gravity_at(inside).length() < 0.2)
	_physics.gravity = false
	_check("gravity off is weightless there too", _physics.gravity_at(_in_city(1.0, 300.0, 0.0)) == Vector3.ZERO)
	_physics.gravity = true


func _test_city_walk() -> void:
	var from: int = Time.get_ticks_msec()
	_probe.global_position = _in_city(0.0, 200.0, 0.0)
	await physics_frame
	await physics_frame
	while _physics.is_waiting_at(_probe.global_position):
		await physics_frame
	print("(city solid %d ms after the start of this step)" % (Time.get_ticks_msec() - from))
	var worst: float = 0.0
	var walked: float = 0.0
	for k: int in 8:
		await _land(_in_city(TAU * k / 8.0, 520.0, -400.0 + 100.0 * k))
		_check("lands %.1f m from the centre line, feet to the hub" % _way.radius_of(_walker.global_position),
			_walker.is_on_floor() and _walker.global_basis.y.dot(_way.up_at(_walker.global_position)) < -0.99)
		var before: Vector3 = _walker.global_position
		for i: int in 60 * 15:
			await _step(Vector2(0.0, 1.0))
			if i % 180 == 0:
				_turn_view(1.3)
			if i % 200 == 100:
				await _step(Vector2(0.0, 1.0), true)
			walked = maxf(walked, _walker.global_position.distance_to(before))
			worst = maxf(worst, 129.0 - _way.radius_of(_walker.global_position))
		_camera.set_walking(false)
	_check("walks and jumps about, up to %.0f m, never inside the hub (%.2f m)" % [walked, worst], walked > 15.0 and worst < 0.2)
	# All the way round between two rows of towers, on a street near the end where they are low.
	await _land(_in_city(0.0, 140.0, -475.0))
	var turned: float = 0.0
	var last: float = _way.angle_of(_walker.global_position)
	var fell: bool = false
	for i: int in 60 * 60:
		var p: Vector3 = _walker.global_position
		_camera.global_basis = Basis.looking_at(Vector3(p.y, -p.x, 0.0).normalized() + Vector3(0.0, 0.0, -475.0 - (p.z + _way.get_origin() - _city.along)) * 0.1, _walker.up_direction)
		await _step(Vector2(0.0, 4.0))
		var now: float = _way.angle_of(_walker.global_position)
		turned += angle_difference(last, now)
		last = now
		fell = fell or _way.radius_of(_walker.global_position) < 128.0
	_check("runs %.1f times round the hub in a minute" % (absf(turned) / TAU), absf(turned) > TAU and not fell)
	_check("the camera is upright, 1.7 m up (%.2f)" % (_way.radius_of(_camera.global_position) - _way.radius_of(_walker.global_position)),
		absf(_way.radius_of(_camera.global_position) - _way.radius_of(_walker.global_position) - 1.7) < 0.4)
	_camera.set_walking(false)
	var ball: RigidBody3D = _balls.throw()
	ball.global_position = _in_city(0.3, 400.0, -475.0)
	ball.linear_velocity = Vector3.ZERO
	for i: int in 60 * 20:
		await physics_frame
	_check("a ball falls to the hub and stays (%.1f m from the line)" % _way.radius_of(ball.global_position), _way.radius_of(ball.global_position) > 129.0 and _way.radius_of(ball.global_position) < 160.0)
	ball.queue_free()


func _test_city_moving() -> void:
	await _land(_in_city(0.5, 140.0, -475.0))
	for i: int in 60:
		await _step(Vector2.ZERO)
	var ball: RigidBody3D = _balls.throw()
	ball.angular_damp = 20.0
	ball.global_position = _in_city(0.52, 140.0, -475.0)
	ball.linear_velocity = Vector3.ZERO
	for i: int in 600:
		await _step(Vector2.ZERO)
	var walker_at: float = _way.get_along(_walker.global_position) - _city.along
	var ball_at: float = _way.get_along(ball.global_position) - _city.along
	var line_at: float = _city.along
	for speed: float in [50.0, 1000.0, -300.0]:
		_city.speed = speed
		_city.moving = true
		_way.shift_distance = 2000.0 # The world moves back under them, too.
		var worst: float = 0.0
		var shaking: float = 0.0
		var seen: float = INF
		for i: int in 300:
			await _step(Vector2.ZERO)
			worst = maxf(worst, absf(_way.get_along(_walker.global_position) - _city.along - walker_at))
			await process_frame
		# Seen from the camera, the city must not shake.
		for i: int in 60:
			await _step(Vector2.ZERO)
			var between: float = _camera.global_position.z - _city.global_position.z
			if seen < INF:
				shaking = maxf(shaking, absf(between - seen))
			seen = between
		var slid: float = absf(_way.get_along(ball.global_position) - _city.along - ball_at)
		_check("at %.0f m/s (%.0f m so far) the walker stays put (%.3f m) and so does a ball (%.2f m), and the city does not shake (%.4f m)" % [speed, _city.along - line_at, worst, slid, shaking],
			worst < 0.05 and slid < 1.5 and shaking < 0.03 and _walker.is_on_floor())
	_check("and no wind blows from the city's own speed (%.2f m/s)" % _way.sound.get_airspeed(), _way.sound.get_airspeed() < 1.0)
	_city.moving = false
	_camera.set_walking(false)
	ball.queue_free()


func _test_city_leaving() -> void:
	_city.speed = 40.0
	_city.moving = true
	await physics_frame
	await physics_frame
	await _land(_in_city(2.0, 530.0, 0.0))
	# Shot up past the towers: turns over once, and falls to the land with the city's speed.
	_walker.velocity = _walker.up_direction * 70.0
	_walker.global_position = _in_city(2.0, 510.0, 0.0)
	var flips: int = 0
	var jolt: float = 0.0
	var up: Vector3 = _walker.up_direction
	var head: Vector3 = _camera.global_position
	for i: int in 60 * 8:
		await _step(Vector2.ZERO)
		if up.dot(_walker.up_direction) < 0.0:
			flips += 1
		if i > 5:
			jolt = maxf(jolt, (_camera.global_position - head).length())
		head = _camera.global_position
		up = _walker.up_direction
	_check("leaves past the towers: turns over once (%d), now %.0f m out and falling, still going along at %.1f m/s, eyes never jump (%.2f m a frame)" % [flips, _way.radius_of(_walker.global_position), _walker.velocity.z, jolt],
		flips == 1 and _way.radius_of(_walker.global_position) > 700.0 and absf(_walker.velocity.z - 40.0) < 1.0 and _walker.up_direction.dot(_way.up_at(_walker.global_position)) > 0.99 and jolt < 2.5)
	_camera.set_walking(false)
	_city.moving = false
	_city.solid = false
	_city.fit()
	await physics_frame
	await physics_frame
	await physics_frame
	_check("solid off: nothing in the way", _ray(_in_city(0.0, 600.0, 0.0), _in_city(0.0, 0.0, 0.0)).is_empty())
	_city.solid = true
	_city.size = 3000.0
	var from: int = Time.get_ticks_msec()
	await physics_frame
	await physics_frame
	while _physics.is_waiting_at(_in_city(0.0, 400.0, 0.0)):
		await physics_frame
	print("(3 km city solid in %d ms)" % (Time.get_ticks_msec() - from))
	var hit: Dictionary = _ray(_in_city(0.1, 1700.0, -1460.0), _in_city(0.1, 0.0, -1460.0))
	_check("made bigger, it is solid at its new size", not hit.is_empty() and _way.radius_of(hit.position) > 380.0)
