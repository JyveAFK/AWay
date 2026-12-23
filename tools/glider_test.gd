extends SceneTree
## Checks the glider: launching off the city, parked and moving, and landing in it, a steady hands-off glide all round the tube, diving,
## looping, turning, crossing the centre line, weightlessness, landing on ground, water and walls,
## taking off from your feet, moving with the world along the Way and sideways, and the opening in the end cap.
## Run: godot --headless --fixed-fps 60 --path . -s tools/glider_test.gd
## Add "-- --only=landing,water" to pick tests: the names of the _test_ functions, and "--width=90" for a tube
## that many kilometres across.

const _STEP: float = 1.0 / 60.0
const _GLIDER: GDScript = preload("res://demo/glider.gd")

var _failed: bool = false
var _way: WayWorld
var _physics: WayPhysics
var _city: WayCity
var _camera: Camera3D
var _walker: CharacterBody3D
var _glider: CharacterBody3D


func _init() -> void:
	_run()


func _check(what: String, passed: bool) -> void:
	print("%s: %s" % ["ok" if passed else "WRONG", what])
	_failed = _failed or not passed


func _run() -> void:
	var scene: Node = load("res://demo/demo.tscn").instantiate()
	scene.get_node("Loading").free()
	scene.get_node("Autoplay").free()
	_way = scene.get_node("Way")
	for part: String in ["Trees", "Towns", "Clouds"]: # Slow to start, and not needed.
		_way.get_node(part).free()
	_way.view_distance = 5000.0
	_way.max_jobs = 1
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--width="):
			_way.settings.width = float(a.trim_prefix("--width=")) * 1000.0
	_physics = _way.get_node("Physics")
	_city = _way.get_node("City")
	_camera = scene.get_node("FlyCamera")
	_walker = scene.get_node("Walker")
	_glider = scene.get_node("Glider")
	root.add_child(scene)
	await process_frame
	_glider.set_physics_process(false) # Stepped by hand.
	var only: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	for test: Callable in [_test_city_launch, _test_city_landing, _test_glide, _test_dive, _test_loop, _test_turn, _test_centre, _test_weightless, _test_landing, _test_water, _test_wall, _test_feet, _test_moving_back, _test_moving_sideways, _test_end_cap, _test_shadow]:
		if only.is_empty() or test.get_method().trim_prefix("_test_") in only.split(","):
			await test.call()
	print("GLIDER TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


## Flies for this long, calling each(seconds) after every step until it gives true.
func _fly(seconds: float, steer: float, nose: float, each: Callable = Callable()) -> float:
	for i: int in roundi(seconds / _STEP):
		await physics_frame
		_glider.step(steer, nose, 0.0, _STEP)
		if each.is_valid() and each.call(float(i + 1) * _STEP):
			return float(i + 1) * _STEP
	return seconds


func _start(angle: float, radius: float, along: float, ahead: Vector3) -> void:
	_camera._gliding = true
	var p: Vector3 = _way.point(angle, radius, along - _way.get_origin())
	_camera.global_position = p
	_glider.launch(p, ahead, _way.up_at(p))


func _radius() -> float:
	return _way.radius_of(_glider.global_position)


func _tilt() -> float:
	return _glider.global_basis.y.angle_to(_glider.find_up(_glider.global_position))


func _wait_for_city() -> void:
	await physics_frame
	while _physics.is_waiting_at(_city.global_position + Vector3(0.0, 300.0, 0.0)):
		await physics_frame
	await physics_frame


## Launches with the nose let go, held down and pulled up, off a parked city and moving ones.
## Pulling up all the way brings you back towards the centre line, and so the city.
func _test_city_launch() -> void:
	await _wait_for_city()
	for speed: float in [0.0, 50.0, -50.0]:
		_city.moving = speed != 0.0
		_city.speed = speed
		await physics_frame # For it to get going.
		await physics_frame
		for nose: float in [0.0, -1.0, 1.0]:
			_camera.global_position = _way.point(1.0, 3000.0, _city.global_position.z)
			_camera.set_gliding(true)
			var start: float = _radius()
			var nearest: Array[float] = [INF]
			var hit: Array[bool] = [false]
			var spin: Array[float] = [0.0]
			var before: Array[Basis] = [_camera.global_basis]
			var watch: Callable = func(_t: float) -> bool:
				nearest[0] = minf(nearest[0], _radius())
				hit[0] = hit[0] or _glider.phase != _GLIDER.Phase.FLYING
				spin[0] = maxf(spin[0], before[0].get_rotation_quaternion().angle_to(_camera.global_basis.get_rotation_quaternion()))
				before[0] = _camera.global_basis
				return false
			await _fly(6.0, 0.0, nose, watch)
			await _fly(6.0, 0.0, 0.0, watch)
			_check("city at %.0f m/s, nose %.0f: from %.0f m off the line to %.0f m in 12 s, never under %.0f m, tilted %.0f degrees, view turns %.1f degrees a frame at most" % [
				speed, nose, start, _radius(), nearest[0], rad_to_deg(_tilt()), rad_to_deg(spin[0])],
				absf(start - 506.0) < 2.0 and not hit[0] and (nose > 0.0 or nearest[0] > 500.0) and (nose > 0.0 or not _physics.is_aboard(_glider.global_position))
				and _tilt() < 1.0 and spin[0] < deg_to_rad(6.0))
	_city.moving = false
	_check("the flyer group and airspeed (%.0f m/s)" % _glider.get_airspeed(), get_nodes_in_group(&"way_flyer") == [_glider] and _glider.get_airspeed() > 15.0)


## Lands on the hub between the towers of a moving city, and walks there.
func _test_city_landing() -> void:
	_camera.global_position = _way.point(1.0, 700.0, _city.global_position.z)
	await _wait_for_city()
	_city.moving = true
	_city.speed = 50.0
	var space: PhysicsDirectSpaceState3D = _way.get_world_3d().direct_space_state
	for k: int in 60: # Look for a street with nothing over it.
		var angle: float = TAU * float(k) / 60.0
		var top: Vector3 = _way.point(angle, 480.0, _city.global_position.z + 455.0)
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(top, _way.point(angle, 50.0, top.z))
		var hit: Dictionary = space.intersect_ray(ray)
		if hit.is_empty() or absf(_way.radius_of(hit.position) - 130.0) > 3.0:
			continue
		_camera._gliding = true
		_glider.launch(_way.point(angle, 142.0, top.z), Vector3.BACK * 0.3 + _way.up_at(top) * 0.95, -_way.up_at(top), 12.0)
		break
	await _fly(20.0, 0.0, 0.0, func(_t: float) -> bool: return _camera.is_walking())
	for i: int in 60:
		await physics_frame
	var r: float = _way.radius_of(_walker.global_position)
	_check("lands in the moving city and walks there, %.0f m from the line" % r, _camera.is_walking() and _physics.is_aboard(_walker.global_position) and r > 125.0 and r < 145.0)
	_camera.set_walking(false)
	_city.moving = false


func _test_glide() -> void:
	var worst: float = 0.0
	var ratios: Vector2 = Vector2(INF, 0.0)
	var speeds: Vector2 = Vector2(INF, 0.0)
	for k: int in 8:
		var angle: float = TAU * k / 8.0
		_start(angle, 2500.0, 20000.0, Vector3.BACK.rotated(_way.up_at(_way.point(angle, 1.0, 0.0)), PI * 0.25 * k))
		await _fly(40.0, 0.0, 0.0)
		var r: float = _radius()
		var gone: Array[float] = [0.0]
		await _fly(20.0, 0.0, 0.0, func(_t: float) -> bool:
			gone[0] += _glider.get_airspeed() * _STEP
			return false)
		var ratio: float = gone[0] / maxf(_radius() - r, 0.001)
		ratios = Vector2(minf(ratios.x, ratio), maxf(ratios.y, ratio))
		speeds = Vector2(minf(speeds.x, _glider.get_airspeed()), maxf(speeds.y, _glider.get_airspeed()))
		worst = maxf(worst, _glider._frame.y.angle_to(_way.up_at(_glider.global_position)))
	_check("hands off, 8 ways round the tube: %.1f to %.1f forward for 1 down, %.1f to %.1f m/s" % [ratios.x, ratios.y, speeds.x, speeds.y],
		ratios.x > 15.0 and ratios.y < 23.0 and speeds.x > 20.0 and speeds.y < 28.0)
	_check("level with the land (%.1f degrees out)" % rad_to_deg(worst), worst < 0.12)


func _test_dive() -> void:
	_start(1.0, 1500.0, 20000.0, Vector3.BACK)
	await _fly(20.0, 0.0, -1.0)
	var fastest: float = _glider.get_airspeed()
	var r: float = _radius()
	_check("a 20 s dive reaches %.0f m/s and drops %.0f m" % [fastest, r - 1500.0], fastest > 90.0 and fastest < 121.0)
	var top: Array[float] = [INF]
	var lowest: Array[float] = [r]
	await _fly(40.0, 0.0, 0.6, func(_t: float) -> bool:
		if _glider.climb > 1.0:
			top[0] = minf(top[0], _radius())
		else:
			lowest[0] = maxf(lowest[0], _radius())
		return top[0] < INF and _glider.climb < 0.0)
	var most: float = fastest * fastest / (2.0 * 9.8)
	_check("pulling out swaps speed for height, without gaining any energy (%.0f m of %.0f m at most)" % [lowest[0] - top[0], most], lowest[0] - top[0] < most and lowest[0] - top[0] > most * 0.2)


func _test_loop() -> void:
	_start(2.0, 2500.0, 20000.0, Vector3.BACK)
	await _fly(6.0, 0.0, -1.0)
	var inverted: Array[bool] = [false]
	var took: float = await _fly(30.0, 0.0, 1.0, func(_t: float) -> bool:
		var up: float = _glider._frame.y.dot(_way.up_at(_glider.global_position))
		inverted[0] = inverted[0] or up < -0.9
		return inverted[0] and up > 0.95)
	_check("loops in %.1f s" % took, inverted[0] and took < 30.0)


func _test_turn() -> void:
	_start(3.0, 2500.0, 20000.0, Vector3.BACK)
	var turned: Array[float] = [0.0]
	var before: Array[Vector3] = [_glider.velocity]
	var signs: Array[float] = [0.0]
	await _fly(10.0, 1.0, 0.0, func(_t: float) -> bool:
		turned[0] += before[0].angle_to(_glider.velocity)
		signs[0] += _glider.velocity.dot(before[0].cross(_way.up_at(_glider.global_position)))
		before[0] = _glider.velocity
		return false)
	_check("right turns right, %.0f degrees in 10 s" % rad_to_deg(turned[0]), signs[0] > 0.0 and turned[0] > PI)
	await _fly(4.0, 0.0, 0.0)
	_check("let go, the wings come level (%.1f degrees)" % rad_to_deg(_glider.bank), absf(_glider.bank) < 0.03)


func _test_centre() -> void:
	# Clear of the city, straight across the line at speed.
	_start(0.0, 900.0, 25000.0, Vector3.UP)
	_glider.velocity = Vector3.UP * 100.0
	var biggest: Array[float] = [0.0]
	var before: Array[Basis] = [_glider.global_basis]
	await _fly(60.0, 0.0, 0.0, func(_t: float) -> bool:
		biggest[0] = maxf(biggest[0], before[0].get_rotation_quaternion().angle_to(_glider.global_basis.get_rotation_quaternion()))
		before[0] = _glider.global_basis
		return _glider.global_position.y > 1500.0)
	_check("crosses the centre line to the far side (y %.0f m), turning %.1f degrees in a frame at most" % [_glider.global_position.y, rad_to_deg(biggest[0])],
		_glider.global_position.y > 500.0 and biggest[0] < deg_to_rad(3.0))


func _test_weightless() -> void:
	_physics.gravity = false
	_start(1.0, 2500.0, 20000.0, Vector3.BACK)
	var from: Vector3 = _glider.global_position
	await _fly(10.0, 0.0, 0.0)
	var moved: Vector3 = _glider.global_position - from
	_check("weightless, it flies straight on (%.0f m, %.2f m aside)" % [moved.z, Vector2(moved.x, moved.y).length()], moved.z > 200.0 and Vector2(moved.x, moved.y).length() < 0.5)
	_physics.gravity = true


## Middle of a level town, or of a lake: angle and along.
func _find(lake: bool) -> Vector2:
	for l: int in 400:
		for a: int in 40:
			var place: Vector2 = Vector2(TAU * float(a) / 40.0, 14000.0 + float(l) * 25.0)
			var good: bool = true
			for k: int in 17:
				var out: Vector2 = Vector2.from_angle(TAU * k / 8.0) * (0.0 if k == 16 else (150.0 if k > 7 else 70.0))
				var h: float = _way.settings.height(place.x + out.x / _way.get_radius(), place.y + out.y)
				var over: float = _way.settings.above_water(h)
				good = good and (over < -3.0 if lake else (over > 2.0 and absf(h - _way.settings.height(place.x, place.y)) < 4.0))
			if good:
				return place
	return Vector2.ZERO


func _approach(place: Vector2, back: float, height: float) -> void:
	var ground: float = _way.settings.height(place.x, place.y)
	if _way.settings.lakes:
		ground = maxf(ground, _way.settings.water_level)
	_start(place.x, _way.get_radius() - ground - height, place.y - back, Vector3.BACK)


func _test_landing() -> void:
	var place: Vector2 = _find(false)
	_check("found level ground", place != Vector2.ZERO)
	_approach(place, 60.0, 4.0)
	var hits: Array[float] = []
	_glider.touched_down.connect(func(impact: float) -> void: hits.append(impact))
	await _fly(60.0, 0.0, 0.0, func(_t: float) -> bool: return _glider.phase == _GLIDER.Phase.LANDED)
	_check("lands at %.1f m/s down" % (hits[0] if not hits.is_empty() else -1.0), hits.size() == 1)
	_check("and leaves the flyer group", get_nodes_in_group(&"way_flyer").is_empty())
	var took: float = await _fly(30.0, 0.0, 0.0, func(_t: float) -> bool: return _camera.is_walking())
	_check("stops and is walking %.1f s later, glider put away" % took, _camera.is_walking() and not _camera.is_gliding() and _glider.phase == _GLIDER.Phase.AWAY)
	var up: float = _way.get_altitude(_walker.global_position)
	_check("the walker starts at the landing place, %.1f m up" % up, up > -1.0 and up < 4.0)
	_camera.set_walking(false)
	# Straight down, flat out.
	_approach(place, 0.0, 900.0)
	hits.clear()
	_glider._frame = Basis.looking_at(-_way.up_at(_glider.global_position), Vector3.BACK)
	_glider.velocity = -_way.up_at(_glider.global_position) * 115.0
	await _fly(20.0, 0.0, -1.0, func(_t: float) -> bool: return _glider.phase == _GLIDER.Phase.LANDED)
	await _fly(1.0, 0.0, 0.0)
	_check("diving into the ground at %.0f m/s it stops on it (%.1f m up)" % [hits[0] if not hits.is_empty() else -1.0, _way.get_altitude(_glider.global_position)],
		hits.size() == 1 and absf(_way.get_altitude(_glider.global_position)) < 1.5)


func _test_water() -> void:
	var place: Vector2 = _find(true)
	_check("found a lake", place != Vector2.ZERO)
	_approach(place, 40.0, 3.0)
	await _fly(60.0, 0.0, 0.0, func(_t: float) -> bool: return _camera.is_walking())
	var p: Vector3 = _walker.global_position if _camera.is_walking() else _glider.global_position
	_check("lands on water and stays up (%.1f m)" % _glider._altitude(p), _camera.is_walking() and absf(_glider._altitude(p)) < 2.0)
	_camera.set_walking(false)


func _test_wall() -> void:
	_start(1.0, 2500.0, 20000.0, Vector3.BACK)
	var wall: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(400.0, 400.0, 20.0)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = _glider.global_position + Vector3(0.0, 0.0, 80.0)
	await physics_frame
	var furthest: Array[float] = [-INF]
	await _fly(8.0, 0.0, 0.0, func(_t: float) -> bool:
		furthest[0] = maxf(furthest[0], _glider.global_position.z - wall.global_position.z)
		return false)
	_check("glances off a wall (%.1f m short of its middle) and flies on" % -furthest[0], furthest[0] < -10.0 and _glider.phase == _GLIDER.Phase.FLYING)
	wall.free()


func _test_feet() -> void:
	var place: Vector2 = _find(false)
	_camera.set_gliding(false)
	var ground: float = _way.settings.height(place.x, place.y)
	_camera.global_position = _way.point(place.x, _way.get_radius() - ground - 2.0, place.y - _way.get_origin())
	_camera.global_basis = WayFrame.basis_at(place.x) * Basis(Vector3.UP, 0.5)
	_camera.set_walking(true)
	for i: int in 120:
		await physics_frame
	_camera.set_gliding(true)
	var highest: Array[float] = [0.0]
	await _fly(4.0, 0.0, 0.0, func(_t: float) -> bool:
		highest[0] = maxf(highest[0], _way.get_altitude(_glider.global_position))
		return false)
	_check("takes off from your feet, %.0f m up" % highest[0], highest[0] > 6.0 and not _camera.is_walking() and _camera.is_gliding())


func _test_moving_back() -> void:
	_way.shift_distance = 0.0
	_start(1.0, 2500.0, _way.get_origin() + 6000.0, Vector3.BACK)
	await _fly(1.0, 0.0, 0.0)
	var origin: float = _way.get_origin()
	var at: float = _way.get_along(_glider.global_position)
	_way.shift_distance = 1000.0
	var apart: Array[float] = [0.0]
	await _fly(1.0, 0.0, 0.0, func(_t: float) -> bool:
		apart[0] = maxf(apart[0], _camera.global_position.distance_to(_glider.global_position))
		return false)
	var moved: float = _way.get_along(_glider.global_position) - at
	_check("the world moved back %.0f m: the glider flew %.1f m, camera at most %.1f m away" % [_way.get_origin() - origin, moved, apart[0]],
		_way.get_origin() > origin and moved > 20.0 and moved < 32.0 and apart[0] < 18.0)


## Diving away from the centre line, the world moves sideways to keep up. The dive must not show it.
func _test_moving_sideways() -> void:
	_way.shift_distance = 200.0
	_start(2.0, 2500.0, 20000.0, Vector3.BACK)
	await _fly(1.0, 0.0, 0.0)
	var moves: Array[int] = [0]
	var count: Callable = func(offset: Vector3) -> void: moves[0] += int(offset.x != 0.0 or offset.y != 0.0)
	_way.origin_shifted.connect(count)
	var apart: Array[float] = [0.0]
	var jump: Array[float] = [0.0]
	var before: Array[Vector3] = [Vector3(_way.angle_of(_glider.global_position), _radius(), _way.get_along(_glider.global_position))]
	var furthest: Array[float] = [0.0]
	await _fly(12.0, 0.0, -1.0, func(_t: float) -> bool:
		var p: Vector3 = _glider.global_position
		apart[0] = maxf(apart[0], _camera.global_position.distance_to(p))
		furthest[0] = maxf(furthest[0], Vector2(p.x, p.y).length())
		var now: Vector3 = Vector3(_way.angle_of(p), _radius(), _way.get_along(p))
		var moved: float = Vector3((now.x - before[0].x) * now.y, now.y - before[0].y, now.z - before[0].z).length()
		jump[0] = maxf(jump[0], absf(moved - _glider.get_airspeed() * _STEP))
		before[0] = now
		return false)
	_check("diving outwards the world moved sideways %d times: the glider's way jumps %.3f m at most, camera at most %.1f m away, never over %.0f m aside of the origin" % [moves[0], jump[0], apart[0], furthest[0]],
		moves[0] >= 2 and jump[0] < 0.05 and apart[0] < 20.0 and furthest[0] < 300.0)
	_way.origin_shifted.disconnect(count)
	_way.shift_distance = 8192.0


## Through the opening in the end cap and along the passage to its end, and into the rock beside it.
func _test_end_cap() -> void:
	_way.shift_distance = 8192.0
	_start(0.0, 100.0, 2000.0, Vector3.FORWARD)
	_glider.velocity = Vector3.FORWARD * 110.0
	var furthest: Array[float] = [INF]
	var inside: Array[bool] = [true]
	var watch: Callable = func(_t: float) -> bool:
		var p: Vector3 = _glider.global_position
		furthest[0] = minf(furthest[0], _way.get_along(p))
		inside[0] = inside[0] and p.distance_to(_way.keep_off_start(p, 0.0)) < 0.1 and _camera.global_position.distance_to(_way.keep_off_start(_camera.global_position, 0.0)) < 0.1
		return false
	await _fly(60.0, 0.0, 0.0, watch)
	_check("flies in through the opening, %.0f m behind the start, never in the stone" % -furthest[0], furthest[0] < -300.0 and inside[0] and _glider.phase == _GLIDER.Phase.FLYING)
	_start(0.0, 300.0, 200.0 - _way.get_passage_length(), Vector3.FORWARD)
	await _fly(20.0, 0.0, 0.0, watch)
	_check("turns back at the end of the passage (%.0f m of %.0f m)" % [-furthest[0], _way.get_passage_length()],
		furthest[0] >= -_way.get_passage_length() and furthest[0] < 50.0 - _way.get_passage_length() and inside[0] and _glider.phase == _GLIDER.Phase.FLYING)
	_start(0.0, 3500.0, 900.0, Vector3.FORWARD)
	await _fly(12.0, 0.0, 0.0, watch)
	_check("glances off the rock beside it (%.0f m along)" % _way.get_along(_glider.global_position), inside[0] and _way.get_along(_glider.global_position) > 700.0)


## The shadow below: under the glider, towards the wall over land and the hub in the city, and gone afterwards.
func _test_shadow() -> void:
	var look: ShaderMaterial = _way.ground_material as ShaderMaterial
	if look == null:
		look = _way._materials[0]
	_start(1.0, 4000.0, 20000.0, Vector3.BACK)
	await _fly(1.0, 0.0, 0.0)
	_glider._process(0.1)
	var at: Vector4 = look.get_shader_parameter("blob_at")
	var down: Vector4 = look.get_shader_parameter("blob_down")
	var p: Vector3 = _glider.global_position
	_check("the shadow falls from the glider to the wall", Vector3(at.x, at.y, at.z).distance_to(p) < 1.0
		and Vector3(down.x, down.y, down.z).dot(-_way.up_at(p)) > 0.999 and down.w > 0.5)
	var hub: Vector3 = _city.global_position
	_glider.launch(hub + Vector3(0.0, -300.0, 0.0), Vector3.BACK, Vector3.DOWN)
	_glider._process(0.1)
	down = look.get_shader_parameter("blob_down")
	_check("in the city it falls to the hub", down.y > 0.999)
	_camera.set_gliding(false)
	down = look.get_shader_parameter("blob_down")
	_check("put away, there is no shadow", down.w == 0.0)
