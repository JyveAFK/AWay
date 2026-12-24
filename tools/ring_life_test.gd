extends SceneTree
## Checks what lives on the Ringworld: towns within the edges of the land and on level ground, trees and buildings solid where
## they are drawn, walking on both sides of the ring and along the walkway by the wall, the glider's launch, flight, landing, walls and
## roof, the touch buttons, and clouds that stay where they are as the world moves.
## Run: godot --headless --fixed-fps 60 --path . -s tools/ring_life_test.gd
## Add "-- --only=walk,glide" to pick tests: the names of the _test_ functions.

const _STEP: float = 1.0 / 60.0
const _LONGEST: int = 120000 # Milliseconds.

var _failed: bool = false
var _way: WayRing
var _physics: WayPhysics
var _camera: Camera3D
var _walker: CharacterBody3D
var _glider: CharacterBody3D
var _town: WayTown


func _init() -> void:
	_run()


func _check(what: String, passed: bool) -> void:
	print("%s: %s" % ["ok" if passed else "WRONG", what])
	_failed = _failed or not passed


func _wait(seconds: float) -> void:
	for i: int in roundi(seconds * 60.0):
		await physics_frame


func _run() -> void:
	var scene: Node = load("res://demo/ring.tscn").instantiate()
	scene.get_node("Loading").free()
	_way = scene.get_node("Way")
	_way.view_distance = 15000.0
	_physics = _way.get_node("Physics")
	_camera = scene.get_node("FlyCamera")
	_walker = scene.get_node("Walker")
	_glider = scene.get_node("Glider")
	root.add_child(scene)
	await process_frame
	_find_town()
	var only: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	for test: Callable in [_test_towns, _test_solid, _test_walk, _test_walkway, _test_glide, _test_glider_walls, _test_touch, _test_clouds]:
		if only.is_empty() or test.get_method().trim_prefix("_test_") in only.split(","):
			await test.call()
	print("RING LIFE TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


## The first town on the far side of the ring, where numbers are at their coarsest.
func _find_town() -> void:
	var s: WaySettings = _way.settings
	var half_round: int = floori(float(s.town_sites_around()) * 0.5)
	for a: int in range(half_round, half_round + 200):
		for l: int in range(-8, 8):
			if _town == null:
				_town = s.town_on(Vector2i(a, l))


func _angle(around: float) -> float:
	return around / _way.get_radius()


## A scene position this many metres above the ground.
func _above(angle: float, height: float, along: float) -> Vector3:
	return _way.point(angle, _way.get_radius() - _way.settings.height(angle, along) - height, along - _way.get_origin())


## Puts the camera somewhere and lets the world follow it there.
func _go(p: Vector3) -> void:
	if _camera.is_gliding():
		_camera.set_gliding(false)
	if _camera.is_walking():
		_camera.set_walking(false)
	_camera.global_position = p
	_camera.global_basis = WayFrame.basis_at(_way.angle_of(p)) * Basis(Vector3.UP, -PI * 0.5) # Looking round the ring.
	await process_frame
	await process_frame


## Metres from a place down to the solid ground.
func _clearance(p: Vector3) -> float:
	return _way.get_radius() - _way.radius_of(p) - _physics.get_ground_height(p)


# ---------------------------------------------------------------- towns and trees

func _test_towns() -> void:
	var s: WaySettings = _way.settings
	var count: int = 0
	var worst: float = 0.0
	var farthest: float = 0.0
	for a: int in 250:
		for l: int in range(-9, 9):
			var town: WayTown = s.town_on(Vector2i(a, l))
			if town == null:
				continue
			count += 1
			farthest = maxf(farthest, absf(town.along) + town.radius * WayTown.LEVEL_END)
			for k: int in 8:
				var out: Vector2 = Vector2.from_angle(TAU * float(k) / 8.0) * town.radius * 0.9
				worst = maxf(worst, absf(s.height(_angle(town.around + out.x), town.along + out.y) - town.height))
	_check("%d towns on a quarter of the ring, none past the edge of the land (%.0f m of %.0f)" % [count, farthest, _way.get_half_width()], count > 50 and farthest < _way.get_half_width())
	_check("their ground is level to %.2f m" % worst, worst < 0.05)
	await _go(_above(_angle(_town.around), 300.0, _town.along))
	var towns: WayTowns = _way.get_node("Towns")
	var began: int = Time.get_ticks_msec()
	while towns.is_loading() and Time.get_ticks_msec() - began < _LONGEST:
		await process_frame
	_check("%d buildings are drawn near a town on the far side" % towns.get_building_count(), towns.get_building_count() > 50)


## How high the ground or what stands on it is here, by a ray straight down. Above the tube wall.
func _find_top(around: float, along: float, from: float) -> float:
	var p: Vector3 = _above(_angle(around), from, along)
	var down: Vector3 = -_way.up_at(p)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p, p + down * (from + 20.0))
	var hit: Dictionary = _camera.get_world_3d().direct_space_state.intersect_ray(ray)
	return _way.get_radius() - _way.radius_of(hit.position) if not hit.is_empty() else -INF


func _test_solid() -> void:
	# Someone standing in the town makes it solid. The landmark is in its middle.
	await _go(_above(_angle(_town.around) + 30.0 / _way.get_radius(), 3.0, _town.along))
	_camera.set_walking(true)
	await _wait(5.0)
	await physics_frame
	var top: float = _find_top(_town.around, _town.along, 100.0) - _town.height
	_check("the landmark in the middle of a town is solid, %.1f m high" % top, top > 5.0)
	# Trees: where the cell builder puts one, there is a trunk, and just beside it there is not.
	var found: Vector2 = _find_tree()
	_check("there are trees near the far side", found.x < INF)
	if found.x == INF:
		return
	await _go(_above(_angle(found.x) + 6.0 / _way.get_radius(), 3.0, found.y))
	_camera.set_walking(true)
	await _wait(5.0)
	await physics_frame
	var foot: Vector3 = _above(_angle(found.x), 1.5, found.y)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(foot + Vector3(0.0, 0.0, 4.0), foot, 1, [_walker.get_rid()])
	var hit: Dictionary = _camera.get_world_3d().direct_space_state.intersect_ray(ray)
	var off: float = (hit.position as Vector3).distance_to(foot) if not hit.is_empty() else INF
	_check("a tree's trunk is solid just where the tree is drawn, its bark %.2f m from the middle" % off, off < 1.5)


## Metres around and along of a tree in the woods or hedges near the town.
func _find_tree() -> Vector2:
	var s: WaySettings = _way.settings
	var placer: WayTreePlacer = _way.trees.get_placer()
	var level: int = _way.get_levels()
	var cell: float = s.cell_size() / float(1 << level)
	for i: int in 40:
		for j: int in range(-10, 10):
			var key: Vector3i = Vector3i(level, floori(_town.around / cell) + i, floori(_town.along / cell) + j)
			for buffer: PackedFloat32Array in placer.place(s.thread_copy(), key, 1, PackedFloat32Array(), true):
				if buffer.is_empty():
					continue
				var from_middle: Vector3 = Vector3(buffer[3], buffer[7] - _way.get_radius(), 0.0)
				var turn: float = WayFrame.angle_of(from_middle)
				return Vector2((float(key.y) + 0.5) * cell + turn * _way.get_radius(), float(key.z) * cell + buffer[11])
	return Vector2(INF, INF)


# ---------------------------------------------------------------- walking

## Walks for some seconds. Gives metres walked, the worst distance off the ground, and the most uneven step.
func _walk(seconds: float, fast: bool) -> Vector3:
	WayControls.touch_move = Vector2(0.0, 1.0)
	WayControls.touch_fast = fast
	await _wait(1.0)
	var walked: float = 0.0
	var off: float = 0.0
	var steps: PackedFloat32Array = PackedFloat32Array()
	var origin: Vector3 = Vector3(_way.get_centre().x, _way.get_centre().y, -_way.get_origin())
	var before: Vector3 = _walker.global_position - origin
	for i: int in roundi(seconds * 60.0):
		await physics_frame
		origin = Vector3(_way.get_centre().x, _way.get_centre().y, -_way.get_origin())
		var now: Vector3 = _walker.global_position - origin
		steps.append(Vector2(angle_difference(WayFrame.angle_of(before), WayFrame.angle_of(now)) * _way.get_radius(), now.z - before.z).length())
		walked += steps[-1]
		off = maxf(off, absf(_clearance(_walker.global_position)))
		before = now
	WayControls.release_touch()
	return Vector3(walked, off, 0.0)


func _test_walk() -> void:
	for place: Vector2 in [Vector2(_find_dry(0.02), 0.0), Vector2(_find_dry(PI - 0.01), 0.0)]:
		await _go(_above(place.x, 1500.0, place.y))
		_camera.set_walking(true)
		await _wait(8.0)
		_check("from 1,500 m up you come down and stand on the ground at %.0f degrees, %.2f m off it" % [rad_to_deg(place.x), _clearance(_walker.global_position)],
				_walker.is_on_floor() and absf(_clearance(_walker.global_position)) < 0.1)
		var up: Vector3 = _way.up_at(_walker.global_position)
		_check("with your feet to the ground", _walker.global_basis.y.dot(up) > 0.99999 and _camera.global_basis.y.dot(up) > 0.9)
		var went: Vector3 = await _walk(10.0, false)
		_check("ten seconds of walking go %.1f m, never more than %.2f m off the ground" % [went.x, went.y], absf(went.x - 50.0) < 4.0 and went.y < 0.5)
	_check("near things are not cut away while walking: %.2f m" % _camera.near, _camera.near < _walker.walk_near + 0.001)


## An angle from this one on where the middle of the land is dry, level and without trees.
func _find_dry(angle: float) -> float:
	var s: WaySettings = _way.settings
	for i: int in 400:
		var a: float = angle + float(i) * 200.0 / _way.get_radius()
		var good: bool = true
		for k: int in 8:
			var here: float = a + float(k) * 10.0 / _way.get_radius()
			var h: float = s.height(here, 0.0)
			var wall: Vector2 = s.wall_point(here * _way.get_radius())
			good = good and h > s.water_level + 3.0 and absf(s.height(here + 10.0 / _way.get_radius(), 0.0) - h) < 2.0
			good = good and s.forest_wetness(s.moisture_at(wall.x, wall.y, 0.0)) <= 0.0 and s.settled_at(wall.x, wall.y, 0.0) < 0.4
		if good:
			return a
	return angle


## Along the foot of the wall, where the land has a level walkway.
func _test_walkway() -> void:
	var s: WayRingSettings = _way.settings
	for side: float in [-1.0, 1.0]:
		var along: float = side * (_way.get_half_width() - s.walkway_width * 0.5)
		await _go(_above(1.0, 20.0, along))
		_camera.set_walking(true)
		await _wait(6.0)
		var height: float = _way.get_radius() - _way.radius_of(_walker.global_position)
		_check("you stand on the walkway, %.2f m up" % height, _walker.is_on_floor() and absf(height - s.walkway_height) < 0.2)
		var went: Vector3 = await _walk(20.0, true)
		height = _way.get_radius() - _way.radius_of(_walker.global_position)
		_check("running along it for 20 s goes %.0f m, and it stays level: %.2f m up" % [went.x, height], absf(went.x - 400.0) < 25.0 and absf(height - s.walkway_height) < 0.2)
		_camera.global_basis = WayFrame.basis_at(_way.angle_of(_camera.global_position)) * Basis(Vector3.UP, PI if side > 0.0 else 0.0)
		await _walk(8.0, true)
		var room: float = _way.get_half_width() - absf(_way.get_along(_walker.global_position))
		_check("the wall stops you, %.1f m from the edge of the land" % room, room > 1.0 and room < 5.0 and absf(_clearance(_walker.global_position)) < 0.1)


# ---------------------------------------------------------------- the glider

func _test_glide() -> void:
	var angle: float = _find_dry(PI - 0.01)
	await _go(_above(angle, 50.0, 0.0))
	_camera.global_basis = _camera.global_basis * Basis(Vector3.RIGHT, -0.6) # Looking down.
	_camera.set_gliding(true)
	var up: Vector3 = _way.up_at(_glider.global_position)
	_check("launched low down, it starts %.0f m up" % _way.get_altitude(_glider.global_position), absf(_way.get_altitude(_glider.global_position) - _glider.air_launch_height) < 20.0)
	_check("level, at %.0f m/s" % _glider.velocity.length(), absf(_glider.velocity.normalized().dot(up)) < 0.01 and _glider.velocity.length() > 20.0)
	await process_frame
	_check("the glider is not cut away: near plane %.1f m, camera %.1f m off" % [_camera.near, _camera.global_position.distance_to(_glider.global_position)], _camera.near < 4.0 and _camera.global_position.distance_to(_glider.global_position) > _camera.near * 2.0)
	var high: float = _way.get_radius() - _way.radius_of(_glider.global_position)
	var from: float = _way.angle_of(_glider.global_position)
	await _wait(60.0)
	var sunk: float = high - (_way.get_radius() - _way.radius_of(_glider.global_position))
	var flown: float = angle_difference(from, _way.angle_of(_glider.global_position)) * _way.get_radius()
	_check("a minute hands off goes %.0f m round the ring and %.0f m down" % [flown, sunk], flown > 1200.0 and sunk > 40.0 and sunk < 150.0)
	_check("upright, and drawn where it is", _glider.global_basis.y.dot(_way.up_at(_glider.global_position)) > 0.95 and _glider._model.global_position.distance_to(_glider.global_position) < 1.0)
	WayControls.touch_move = Vector2(0.0, 1.0) # Nose down.
	var seconds: int = 0
	while _camera.is_gliding() and _glider.phase == _glider.Phase.FLYING and seconds < 60:
		await _wait(1.0)
		seconds += 1
	WayControls.release_touch()
	_check("a dive ends on the ground after %d s" % seconds, seconds < 60 and absf(_way.get_altitude(_glider.global_position)) < 3.0)
	await _wait(12.0)
	_check("and then you walk", _camera.is_walking())
	_camera.set_gliding(true)
	await _wait(1.0)
	_check("from your feet it takes off where you stand, %.0f m up" % _way.get_altitude(_glider.global_position), _glider.phase == _glider.Phase.FLYING and _way.get_altitude(_glider.global_position) < 60.0)
	await _go(_above(angle, 3000.0, 0.0))
	_camera.set_gliding(true)
	_check("launched high up, it starts right there", absf(_way.get_altitude(_glider.global_position) - 3000.0) < 10.0)


func _test_glider_walls() -> void:
	for up: float in [1000.0, 5000.0]:
		await _go(_way.point(0.5, _way.get_radius() - up, _way.get_half_width() - 1500.0 - _way.get_origin()))
		_glider.launch(_camera.global_position, Vector3.BACK, _way.up_at(_camera.global_position), 100.0)
		_camera._gliding = true
		var nearest: float = INF
		var highest: float = -INF
		for i: int in 60 * 30:
			await physics_frame
			nearest = minf(nearest, _way.get_half_width() - absf(_way.get_along(_glider.global_position)))
			highest = maxf(highest, _way.get_radius() - _way.radius_of(_glider.global_position) - _way.get_ceiling(_glider.global_position))
		_check("flying at the wall %.0f m up, it glances off %.0f m from it" % [up, nearest], nearest > 1.0 and highest < 1.0)
	_physics.gravity = false
	await _go(_way.point(0.5, _way.get_radius() - _way.get_ceiling(_way.point(0.5, 1000.0, 0.0)) + 500.0, -_way.get_origin()))
	_glider.launch(_camera.global_position, _way.up_at(_camera.global_position), Vector3.BACK, 100.0)
	_camera._gliding = true
	await _wait(20.0)
	var over: float = _way.get_radius() - _way.radius_of(_glider.global_position) - _way.get_ceiling(_glider.global_position)
	_physics.gravity = true
	_check("weightless and straight up, the roof stops it, %.1f m below the limit" % -over, over < 1.0)


# ---------------------------------------------------------------- buttons and clouds

func _test_touch() -> void:
	await _go(_above(_find_dry(0.02), 200.0, 0.0))
	var touch: Control = _camera.get_parent().get_node("HUD/Touch")
	touch._tap(&"Walk")
	_check("the Walk button starts walking", _camera.is_walking())
	touch._tap(&"Fly")
	_check("and Fly ends it", not _camera.is_walking())
	touch._tap(&"Glide")
	await _wait(0.5)
	_check("the Glide button launches the glider", _camera.is_gliding() and _glider.phase == _glider.Phase.FLYING)
	touch._tap(&"Fly")
	_check("and Fly lets go of it", not _camera.is_gliding())


## Where a place is in the block of cloud, as cloud_place() works it out in the shaders: round (0 to 1) and along.
func _cloud_place(clouds: WayClouds, angle: float, along: float) -> Vector2:
	var m: ShaderMaterial = clouds._sheet_material
	var p: Vector3 = _way.point(angle, _way.get_radius(), along - _way.get_origin())
	var out: Vector2 = Vector2(p.x, p.y) - _way.get_centre()
	var from: Vector2 = m.get_shader_parameter("cloud_from")
	var turn: float = atan2(out.x * from.y + out.y * from.x, out.x * from.x - out.y * from.y)
	return Vector2(fposmod(turn / TAU * float(m.get_shader_parameter("cloud_tiles")) + float(m.get_shader_parameter("cloud_turn")), 1.0),
			fposmod((p.z + float(m.get_shader_parameter("cloud_along"))) / float(m.get_shader_parameter("cloud_tile_length")), 1.0))


func _test_clouds() -> void:
	var clouds: WayClouds = _way.get_node("Clouds")
	clouds.spin = 0.0
	_check("the clouds begin %.0f m up" % (_way.get_radius() - clouds.get_base_radius()), is_equal_approx(_way.get_radius() - clouds.get_base_radius(), clouds.cloud_height))
	var angle: float = PI - 0.004
	var most: float = 0.0
	var first: Vector2 = Vector2.INF
	for i: int in 5: # Past the far side, where angles jump from PI to -PI.
		await _go(_way.point(angle + (float(i) - 2.0) * 0.016, _way.get_radius() - 1500.0, float(i) * 3000.0 - 6000.0 - _way.get_origin()))
		await process_frame
		var place: Vector2 = _cloud_place(clouds, angle, 1000.0)
		if first == Vector2.INF:
			first = place
		most = maxf(most, maxf(absf(wrapf(place.x - first.x, -0.5, 0.5)), absf(wrapf(place.y - first.y, -0.5, 0.5))) * float(clouds._sheet_material.get_shader_parameter("cloud_tile_length")))
	_check("they stay where they are as the world moves with you, to %.2f m" % most, most < 0.5)
	var ground: ShaderMaterial = _way.ground_material
	_check("far land is painted with cloud from where the real ones end", is_equal_approx(ground.get_shader_parameter("far_clouds"), clouds.get_draw_distance()) and ground.get_shader_parameter("far_cloud_map") != null)
	var sheet: ShaderMaterial = clouds._sheet_material
	_check("clouds and their shadows keep off the walls", sheet.get_shader_parameter("cloud_wall_gap") == clouds.wall_gap
			and clouds._marches[0].get_shader_parameter("cloud_wall_gap") == clouds.wall_gap and ground.get_shader_parameter("cloud_wall_gap") == clouds.wall_gap)
	clouds.paint_far = false
	await process_frame
	await process_frame
	_check("their shadows end where they do, painted far clouds or not", is_equal_approx(sheet.get_shader_parameter("shadows_until"), clouds.get_draw_distance()))
	clouds.paint_far = true
	clouds.enabled = false
	await process_frame
	await process_frame
	_check("without clouds, none are painted", ground.get_shader_parameter("far_clouds") == 0.0)
	clouds.enabled = true
