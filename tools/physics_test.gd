extends SceneTree
## Checks gravity, solid ground and walking: which way things fall and how it fades, balls landing
## and coming to rest all round the tube, weightlessness, moving back with the world, and the walker
## standing, walking, jumping and swimming, and all of it again where the world has moved sideways, in a very wide tube.
## Run: godot --headless --fixed-fps 60 --path . -s tools/physics_test.gd
## Add "-- --only=10" for one of its three tubes: 10, 50 or 90 km across.

const _START: float = 3000.0 # Metres along.

var _failed: bool = false
var _way: WayWorld
var _physics: WayPhysics
var _camera: Camera3D
var _walker: CharacterBody3D
var _balls: Node3D


func _init() -> void:
	_run()


func _check(what: String, passed: bool) -> void:
	print("%s: %s" % ["ok" if passed else "WRONG", what])
	_failed = _failed or not passed


func _wait(seconds: float) -> void:
	for i: int in roundi(seconds * 60.0):
		await physics_frame


## A scene position this many metres above the ground.
func _above(angle: float, height: float, along: float) -> Vector3:
	return _way.point(angle, _way.get_radius() - _way.settings.height(angle, along) - height, along - _way.get_origin())


## Metres from something's middle to the solid ground under it.
func _clearance(p: Vector3) -> float:
	return _way.get_radius() - _way.radius_of(p) - _physics.get_ground_height(p)


func _drop(p: Vector3, velocity: Vector3 = Vector3.ZERO) -> RigidBody3D:
	var ball: RigidBody3D = _balls.throw()
	ball.global_position = p
	ball.linear_velocity = velocity
	return ball


func _make(width: float) -> void:
	_way = WayWorld.new()
	_way.settings = WaySettings.new()
	_way.settings.width = width
	_way.view_distance = 5000.0
	_way.max_jobs = 1
	_physics = WayPhysics.new()
	_way.add_child(_physics)
	_camera = Camera3D.new()
	_camera.set_script(load("res://demo/fly_camera.gd"))
	_camera.way = _way
	_camera.near = 1.0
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
	_camera.position = Vector3(0.0, -width * 0.35, _START)
	for node: Node in [_way, _camera, _walker, _balls]:
		root.add_child(node)
	await process_frame


func _run() -> void:
	var only: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	for across: String in ["10", "50", "90"]:
		if not only.is_empty() and not across in only.split(","):
			continue
		await _make(float(across) * 1000.0)
		if across == "10":
			_test_pull()
			await _test_balls()
			await _test_weightless()
			await _test_walking()
			await _test_swimming()
			await _test_moving_back()
		else:
			await _test_far_out()
		if across == "90":
			await _test_falling_far_out()
			await _test_swimming()
			await _test_moving_back()
		for node: Node in [_way, _camera, _walker, _balls]:
			node.queue_free()
		await process_frame
		await process_frame
	print("PHYSICS TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


func _test_pull() -> void:
	var out: bool = true
	for k: int in 12:
		var p: Vector3 = _way.point(TAU * k / 12.0, 4000.0, 0.0)
		out = out and _physics.gravity_at(p).distance_to(-_way.up_at(p) * 9.8) < 0.001
	_check("pulls straight out to the wall at 9.8 all the way round", out)
	var near: float = _physics.gravity_at(Vector3(50.0, 0.0, 0.0)).length()
	var half: float = _physics.gravity_at(Vector3(750.0, 0.0, 0.0)).length()
	_check("fades towards the centre line: %.2f at 750 m, %.2f at 50 m, 0 on it" % [half, near],
		absf(half - 4.9) < 0.01 and near < 0.1 and _physics.gravity_at(Vector3.ZERO) == Vector3.ZERO)


func _test_balls() -> void:
	var dropped: Array[RigidBody3D] = []
	for k: int in 12:
		dropped.append(_drop(_above(TAU * k / 12.0, 20.0, _START)))
		dropped[k].angular_damp = 4.0 # Or they roll downhill for minutes.
	var fast: RigidBody3D = _drop(_above(1.0, 300.0, _START), _way.point(1.0, 400.0, 0.0))
	await _wait(40.0)
	var worst: float = 0.0
	var asleep: int = 0
	var speeds: float = 0.0
	for ball: RigidBody3D in dropped:
		worst = maxf(worst, absf(_clearance(ball.global_position) - 0.5))
		asleep += int(ball.sleeping)
		speeds = maxf(speeds, ball.linear_velocity.length())
	_check("12 balls round the tube lie on the ground (within %.2f m, fastest %.2f m/s, %d asleep)" % [worst, speeds, asleep], worst < 0.6)
	_check("a ball at 400 m/s does not go through the ground (%.2f m up)" % _clearance(fast.global_position), absf(_clearance(fast.global_position) - 0.5) < 0.3)
	var town: Vector2 = _find_town()
	var crate: RigidBody3D = _drop(_above(town.x, 2.0, town.y))
	(crate.get_child(0) as CollisionShape3D).shape = BoxShape3D.new()
	await _solid(crate.global_position)
	await _wait(10.0)
	# Jolt never puts to sleep what is being pulled (see README).
	var jolt: bool = ProjectSettings.get_setting("physics/3d/physics_engine") == "Jolt Physics"
	_check("a crate comes to rest%s" % ("" if jolt else " and sleeps"), (crate.linear_velocity.length() < 0.02 if jolt else crate.sleeping) and absf(_clearance(crate.global_position) - 0.5) < 0.1)
	_physics.gravity = false
	_physics.gravity = true
	_check("changing gravity wakes it", not crate.sleeping)
	crate.queue_free()


func _test_weightless() -> void:
	_physics.gravity = false
	var from: Vector3 = _way.point(2.0, 3000.0, _START)
	var ball: RigidBody3D = _drop(from, Vector3(0.0, 0.0, 10.0))
	ball.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	await _wait(5.0)
	_check("weightless, a ball drifts straight on (%s in 5 s)" % (ball.global_position - from), ball.global_position.distance_to(from + Vector3(0.0, 0.0, 50.0)) < 0.5)
	_physics.gravity = true
	await _wait(5.0)
	_check("and falls %.0f m in 5 s when gravity comes back" % (_way.radius_of(ball.global_position) - 3000.0),
		absf(_way.radius_of(ball.global_position) - 3122.5) < 5.0)
	ball.queue_free()


## Starts the walker by hand at a place and lets it land.
func _land(angle: float, along: float) -> void:
	_camera.global_position = _above(angle, 200.0, along)
	for i: int in 2: # Lets the world move first, or places noted before that would be wrong.
		await process_frame
	_camera.global_basis = WayFrame.basis_at(angle) * Basis(Vector3.UP, PI * 0.5) # Facing round the tube.
	_camera.set_walking(true)
	_walker.set_physics_process(false)
	for i: int in 60 * 8:
		await _solid(_walker.global_position)
		_walker.step(Vector2.ZERO, false, 1.0 / 60.0)
		if _walker.is_on_floor() or _walker.is_swimming():
			break


## Waits for the ground there. The clock runs fast here, but the builders do not.
func _solid(p: Vector3) -> void:
	await physics_frame
	while not _physics.is_solid_at(p):
		await physics_frame


## The middle of the first town past a place, which is level: how far around, as an angle, and along.
func _find_town(from: float = _START) -> Vector2:
	for l: int in 20:
		for a: int in _way.settings.town_sites_around():
			var town: WayTown = _way.settings.town_on(Vector2i(a, l))
			if town != null and town.along > from:
				return Vector2(town.around / _way.get_radius(), town.along)
	return Vector2.ZERO


## The middle of open water.
func _find_lake() -> Vector2:
	for l: int in 200:
		for a: int in 40:
			var place: Vector2 = Vector2(TAU * float(a) / 40.0, _START + float(l) * 25.0)
			var wet: bool = true
			for k: int in 9:
				var out: Vector2 = Vector2.from_angle(TAU * k / 8.0) * (0.0 if k == 8 else 60.0)
				wet = wet and _way.settings.above_water(_way.settings.height(place.x + out.x / _way.get_radius(), place.y + out.y)) < -5.0
			if wet:
				return place
	return Vector2.ZERO


func _test_walking() -> void:
	var worst: float = 0.0
	var shortest: float = INF
	var worst_tilt: float = 0.0
	for k: int in 6:
		await _land(TAU * k / 6.0 + 0.1, _START)
		var from: Vector3 = _walker.global_position
		var swam: bool = false
		for i: int in 60 * 20:
			await _solid(_walker.global_position)
			_walker.step(Vector2(0.0, 1.0), false, 1.0 / 60.0)
			swam = swam or _walker.is_swimming()
			if not _walker.is_swimming():
				worst = maxf(worst, absf(_clearance(_walker.global_position)))
			worst_tilt = maxf(worst_tilt, _walker.global_basis.y.angle_to(_way.up_at(_walker.global_position)))
		if not swam:
			shortest = minf(shortest, _walker.global_position.distance_to(from))
		_camera.set_walking(false)
	_check("walks 20 s at 6 places: at least %.0f m on dry land, never more than %.2f m off the ground" % [shortest, worst], shortest > 85.0 and shortest < INF and worst < 0.6)
	_check("feet to the wall (%.2f degrees out)" % rad_to_deg(worst_tilt), worst_tilt < 0.01)

	var dry: Vector2 = _find_town()
	await _land(dry.x, dry.y)
	await _wait(0.2)
	var still: Vector3 = _walker.global_position
	for i: int in 180:
		await physics_frame
		_walker.step(Vector2.ZERO, false, 1.0 / 60.0)
	_check("stands still (%.3f m in 3 s)" % _walker.global_position.distance_to(still), _walker.is_on_floor() and _walker.global_position.distance_to(still) < 0.02)
	_check("the camera is at eye height, %.2f m" % _clearance(_camera.global_position), absf(_clearance(_camera.global_position) - 1.7) < 0.2)
	var highest: float = 0.0
	var ground: float = _way.radius_of(_walker.global_position)
	for i: int in 90:
		await physics_frame
		_walker.step(Vector2.ZERO, i == 0, 1.0 / 60.0)
		highest = maxf(highest, ground - _way.radius_of(_walker.global_position))
	_check("jumps %.2f m and lands" % highest, highest > 1.0 and highest < 1.5 and _walker.is_on_floor())
	_physics.gravity = false
	for i: int in 120:
		await physics_frame
		_walker.step(Vector2.ZERO, false, 1.0 / 60.0)
	_check("weightless, it stays on its feet", _walker.is_on_floor())
	for i: int in 180:
		await physics_frame
		_walker.step(Vector2.ZERO, i == 0, 1.0 / 60.0)
	_check("until it jumps, and floats away (%.1f m in 3 s)" % (ground - _way.radius_of(_walker.global_position)), ground - _way.radius_of(_walker.global_position) > 14.0)
	_physics.gravity = true
	_camera.set_walking(false)
	_check("flying again, the near plane is back", _camera.near == 1.0 and not _walker.can_process())


func _test_swimming() -> void:
	var wet: Vector2 = _find_lake()
	_check("found a lake", wet != Vector2.ZERO)
	await _land(wet.x, wet.y)
	var worst: float = 0.0
	var swam: int = 0
	for i: int in 300:
		await physics_frame
		_walker.step(Vector2(0.0, 1.0), false, 1.0 / 60.0)
		var up: float = _way.get_radius() - _way.radius_of(_walker.global_position) - _way.settings.water_level
		worst = maxf(worst, absf(up + 1.3))
		swam += int(_walker.is_swimming())
	_check("swims at the surface (within %.2f m, %d of 300 frames)" % [worst, swam], worst < 0.1 and swam > 290)
	_camera.set_walking(false)


## Walks over the place where the world moves back, with a ball lying near.
func _test_moving_back() -> void:
	for own_target: bool in [false, true]:
		_way.target = _walker if own_target else null
		_way.shift_distance = 0.0
		var town: Vector2 = _find_town(_way.get_origin() + _way.settings.cell_size() * 0.6) # Level, so the ball stays.
		await _land(town.x, town.y)
		var ball: RigidBody3D = _drop(_above(town.x, 3.0, town.y + 6.0))
		for i: int in 300:
			await physics_frame
			_walker.step(Vector2.ZERO, false, 1.0 / 60.0)
		var origin: float = _way.get_origin()
		var ball_at: float = _way.get_along(ball.global_position)
		var walker_at: float = _way.get_along(_walker.global_position)
		var camera_at: float = _way.get_along(_camera.global_position)
		_way.shift_distance = 1000.0
		for i: int in 120:
			await physics_frame
			_walker.step(Vector2.ZERO, false, 1.0 / 60.0)
		_check("the world moved back %.0f m: ball moved %.2f m, walker %.2f m, camera %.2f m; ball %.2f m up, on the floor: %s" % [_way.get_origin() - origin,
				_way.get_along(ball.global_position) - ball_at, _way.get_along(_walker.global_position) - walker_at, _way.get_along(_camera.global_position) - camera_at,
				_clearance(ball.global_position), _walker.is_on_floor() or _walker.is_swimming()],
			_way.get_origin() > origin and absf(_way.get_along(ball.global_position) - ball_at) < 1.0 and absf(_way.get_along(_walker.global_position) - walker_at) < 0.05
			and absf(_way.get_along(_camera.global_position) - camera_at) < 0.05 and absf(_clearance(ball.global_position) - 0.5) < 0.3
			and (_walker.is_on_floor() or _walker.is_swimming()))
		_camera.set_walking(false)
	_way.target = null


## Every step is as long as the last, even 45 km from the centre line, because the world has moved.
func _test_far_out() -> void:
	var town: Vector2 = _find_town()
	var shortest: float = INF
	var longest: float = 0.0
	var roughest: float = 0.0 # Most the height changes from one step to the next, in millimetres.
	for turned: float in [PI * 0.5, 0.0]: # Round the tube, then along it.
		await _land(town.x, town.y)
		_camera.global_basis = WayFrame.basis_at(town.x) * Basis(Vector3.UP, turned)
		var rise_before: float = NAN
		for i: int in 600:
			await _solid(_walker.global_position)
			var from: Vector3 = _walker.global_position
			_walker.step(Vector2(0.0, 1.0), false, 1.0 / 60.0)
			if i > 60:
				var moved: Vector3 = _walker.global_position - from
				shortest = minf(shortest, moved.length() * 1000.0)
				longest = maxf(longest, moved.length() * 1000.0)
				var rise: float = moved.dot(_way.up_at(from)) * 1000.0
				roughest = maxf(roughest, absf(rise - rise_before)) if not is_nan(rise_before) else 0.0
				rise_before = rise
		_camera.set_walking(false)
	_check("in a %.0f km tube the scene's origin is %.1f km away, and steps are even, %.1f to %.1f mm, up and down by %.1f mm more or less than the last" % [
			_way.settings.width / 1000.0, _walker.global_position.length() / 1000.0, shortest, longest, roughest],
		_walker.global_position.length() < _way.shift_distance * 1.5 and shortest > 75.0 and longest < 95.0)


func _test_falling_far_out() -> void:
	var worst: float = 0.0
	var out: bool = true
	for k: int in 6:
		var angle: float = TAU * k / 6.0 + 0.2
		_camera.global_position = _above(angle, 500.0, _START) # The world follows the camera.
		await process_frame
		await process_frame
		var p: Vector3 = _above(angle, 5.0, _START)
		out = out and _physics.gravity_at(p).distance_to(_way.up_at(p) * -9.8) < 0.001 and p.length() < _way.shift_distance * 1.5
		var ball: RigidBody3D = _drop(p)
		ball.angular_damp = 4.0
		await _solid(p)
		await _wait(8.0)
		worst = maxf(worst, absf(_clearance(ball.global_position) - 0.5))
		ball.queue_free()
	_check("there it pulls straight out all the way round, and balls land on the ground (within %.2f m)" % worst, out and worst < 0.6)
