extends SceneTree
## Checks being on foot, gliding and hearing in Halcyon, the wheel station: land, houses, bridges and trees solid where they are drawn, walking on terraces, up a ramp, over a
## bridge, into the river and against a wall, the glider's launch, flight and landing, glass, spokes and walls that stop it, gravity and air that end at the hull, thrown balls, the
## touch buttons, and wind, river and hum where they belong.
## Run: godot --headless --fixed-fps 60 --path . -s tools/wheel_life_test.gd
## Options, after --: --width=4 to 32 for its size in kilometres, --only=walk,glide to pick tests: the names of the _test_ functions.

var _failed: bool = false
var _way: WayWheel
var _s: WayWheelSettings
var _physics: WayPhysics
var _camera: Camera3D
var _walker: CharacterBody3D
var _glider: CharacterBody3D
var _balls: Node3D


func _init() -> void:
	_run()


func _check(what: String, passed: bool) -> void:
	print("%s: %s" % ["ok" if passed else "WRONG", what])
	_failed = _failed or not passed


func _wait(seconds: float) -> void:
	for i: int in roundi(seconds * 60.0):
		await physics_frame


func _run() -> void:
	var width: float = 8000.0
	var only: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
		elif a.begins_with("--width="):
			width = float(a.trim_prefix("--width=")) * 1000.0
	var scene: Node = load("res://demo/wheel.tscn").instantiate()
	scene.get_node("Loading").free()
	_way = scene.get_node("Way")
	_way.settings = _way.settings.duplicate()
	var before: float = _way.settings.get_section()
	_way.settings.width = width
	_s = _way.settings
	_physics = _way.get_node("Physics")
	_physics.fade_radius *= width / 8000.0 # As the title page does.
	_camera = scene.get_node("FlyCamera")
	_camera.calm_radius *= width / 8000.0
	_way.get_node("Light").ball_size *= width / 8000.0
	_way.get_node("Sound").hum_reach *= width / 8000.0
	_walker = scene.get_node("Walker")
	_glider = scene.get_node("Glider")
	_glider.air_launch_height *= _s.get_section() / before
	_balls = scene.get_node("Balls")
	root.add_child(scene)
	await process_frame
	while not _way.trees.is_ready:
		await process_frame
	print("-- %.0f km across" % (width / 1000.0))
	for test: Callable in [_test_solid, _test_walk, _test_ramp, _test_bridge, _test_wall, _test_glide, _test_glider_stops, _test_outside, _test_balls, _test_touch, _test_sound]:
		if only.is_empty() or test.get_method().trim_prefix("_test_") in only.split(","):
			await test.call()
	print("WHEEL LIFE TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


# ---------------------------------------------------------------- places

func _profile(around: float) -> WayWheelProfile:
	return WayWheelProfile.new(_s, around)


## A scene position by metres round the wheel, metres above the river banks, and metres across.
func _at(around: float, up: float, across: float) -> Vector3:
	return _way.point(around / _s.radius(), _way.get_radius() - up, across - _way.get_origin())


func _up(p: Vector3) -> float:
	return _way.get_radius() - _way.radius_of(p)


## Metres from a place down to the solid ground.
func _clearance(p: Vector3) -> float:
	return _up(p) - _physics.get_ground_height(p)


## Puts the camera somewhere, flying, and lets the world follow it there. It looks round the wheel, or across it.
func _go(p: Vector3, across: float = 0.0) -> void:
	if _camera.is_gliding():
		_camera.set_gliding(false)
	if _camera.is_walking():
		_camera.set_walking(false)
	WayControls.release_touch()
	_camera.global_position = p
	_camera.global_basis = WayFrame.basis_at(_way.angle_of(p)) * Basis(Vector3.UP, -PI * 0.5 if across == 0.0 else PI if across > 0.0 else 0.0)
	await process_frame
	await process_frame


## What a ray straight down from a place meets, in metres above the banks. -INF = nothing.
func _find_top(around: float, across: float, from: float) -> float:
	var p: Vector3 = _at(around, from, across)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p, _at(around, -30.0, across), 1, [_walker.get_rid(), _glider.get_rid()])
	var hit: Dictionary = _camera.get_world_3d().direct_space_state.intersect_ray(ray)
	return _up(hit.position) if not hit.is_empty() else -INF


## The first thing of a kind, and past a share of the wheel.
func _find_item(kind: WayWheelShapes.Kind, share: float) -> WayWheelPlan.Item:
	for i: int in _way.count_areas():
		for item: WayWheelPlan.Item in _way.find_plan((roundi(share * _way.count_areas()) + i) % _way.count_areas()).items:
			if item.kind == kind:
				return item
	return null


## Metres round of a stretch of terrace with nothing on it for `length` metres, and metres across, on a side's terrace number k.
func _find_free(share: float, k: int, length: float) -> Vector2:
	for i: int in 2000:
		var around: float = fposmod(share * _s.get_length() + float(i) * 11.0, _s.get_length() - length * 2.0)
		var p: WayWheelProfile = _profile(around)
		var across: float = (p.starts[1][k] + 3.0)
		var good: bool = true
		for m: int in ceili(length / 5.0) + 1:
			var here: WayWheelProfile = _profile(around + float(m) * 5.0)
			good = good and across > here.starts[1][k] + 1.0 and across < here.ends[1][k] - 1.0 and across < here.starts[1][k] + WayWheelPlan.PATH
		if good:
			return Vector2(around, across)
	return Vector2(INF, INF)


# ---------------------------------------------------------------- what is solid

func _test_solid() -> void:
	# Someone standing about makes things solid.
	for share: float in [0.0, 0.52]:
		var place: Vector2 = _find_free(share, 0, 60.0)
		await _go(_at(place.x, 3.0, place.y))
		_camera.set_walking(true)
		await _wait(4.0)
		var worst: float = 0.0
		var said: float = 0.0
		var count: int = 0
		for i: int in 60:
			var around: float = place.x + float(i % 10) * 4.0 - 18.0
			var across: float = place.y + float(i) * 0.7 - 20.0
			if across < _profile(around).river + 0.2 or not _physics.is_solid_at(_at(around, 1.0, across)) or _is_near_things(around, across):
				continue
			var top: float = _find_top(around, across, _profile(around).height_at(across) + 1.5)
			count += 1
			worst = maxf(worst, absf(top - _profile(around).height_at(across)))
			said = maxf(said, absf(top - _physics.get_ground_height(_at(around, 1.0, across))))
		_check("the land is solid where it is drawn, to within %.2f m at %d places, and where it says it is to %.2f m" % [worst, count, said], count > 15 and worst < 0.35 and said < 0.1)
	for kind: int in WayWheelShapes.IDS.size():
		if kind == WayWheelShapes.Kind.BRIDGE:
			continue
		var item: WayWheelPlan.Item = _find_item(kind as WayWheelShapes.Kind, 0.1)
		if item == null:
			continue
		var foot: Vector2 = WayWheelShapes.FOOTPRINTS[kind]
		await _go(_at(item.around, item.up + 2.0, item.across + signf(-item.across) * (foot.y * 0.5 + 3.0)))
		_camera.set_walking(true)
		await _wait(4.0)
		var top: float = _find_top(item.around + 1.3, item.across + 1.0, item.up + 60.0) - item.up
		var beside: float = _find_top(item.around + foot.x * 0.5 + 1.0, item.across, item.up + 0.5) - item.up
		_check("a %s is solid, %.1f m high in the middle, and beside it is not (%.1f)" % [WayWheelShapes.IDS[kind].trim_prefix("wheel/"), top, beside], top > 2.5 and beside < 0.6)
	# Trees: where a piece of land has one, there is a trunk.
	var found: Vector3 = _find_tree()
	await _go(_at(found.x + 5.0, found.y + 2.0, found.z))
	_camera.set_walking(true)
	await _wait(4.0)
	var trunk: Vector3 = _at(found.x, found.y + 1.5, found.z)
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(trunk + Vector3(0.0, 0.0, 4.0), trunk, 1, [_walker.get_rid()])
	var hit: Dictionary = _camera.get_world_3d().direct_space_state.intersect_ray(ray)
	var off: float = (hit.position as Vector3).distance_to(trunk) if not hit.is_empty() else INF
	_check("a tree's trunk is solid just where the tree is drawn, its bark %.2f m from the middle" % off, off < 1.5)


func _is_near_things(around: float, across: float) -> bool:
	for area: int in _way.count_areas():
		for item: WayWheelPlan.Item in _way.find_plan(area).items:
			var foot: Vector2 = WayWheelShapes.FOOTPRINTS[item.kind] if item.kind != WayWheelShapes.Kind.BRIDGE else Vector2(6.0, item.span)
			if absf(around - item.around) < foot.x * 0.5 + 2.0 and absf(across - item.across) < foot.y * 0.5 + 2.0:
				return true
	for tree: Vector3 in _find_trees(_way.settings.cell_size() / float(1 << _way.get_levels()), around):
		if Vector2(tree.x - around, tree.z - across).length() < 2.0:
			return true
	return false


## Metres round, up and across of the trees in the piece of land at some place.
func _find_trees(cell: float, around: float) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var key: Vector3i = Vector3i(_way.get_levels(), floori(around / cell), 0)
	for buffer: PackedFloat32Array in _way.plant(_s, key):
		for i: int in range(0, buffer.size(), _way.trees.get_placer().stride):
			var from_hub: Vector3 = Vector3(buffer[i + 3], buffer[i + 7] - _s.radius(), 0.0)
			out.append(Vector3((float(key.y) + 0.5) * cell + WayFrame.angle_of(from_hub) * _s.radius(), _s.radius() - from_hub.length(), buffer[i + 11]))
	return out


func _find_tree() -> Vector3:
	var cell: float = _s.cell_size() / float(1 << _way.get_levels())
	for i: int in 40:
		var trees: PackedVector3Array = _find_trees(cell, _s.get_length() * 0.55 + float(i) * cell)
		if not trees.is_empty():
			return trees[0]
	return Vector3.ZERO


# ---------------------------------------------------------------- walking

## Walks for some seconds. Gives metres walked, the worst distance off the ground, and the highest it got above the banks.
func _walk(seconds: float, fast: bool) -> Vector3:
	WayControls.touch_move = Vector2(0.0, 1.0)
	WayControls.touch_fast = fast
	var walked: float = 0.0
	var off: float = 0.0
	var high: float = -INF
	var before: Vector3 = _walker.global_position + Vector3(0.0, 0.0, _way.get_origin())
	for i: int in roundi(seconds * 60.0):
		await physics_frame
		var now: Vector3 = _walker.global_position + Vector3(0.0, 0.0, _way.get_origin())
		walked += before.distance_to(now)
		off = maxf(off, absf(_clearance(_walker.global_position)))
		high = maxf(high, _up(now - Vector3(0.0, 0.0, _way.get_origin())))
		before = now
	WayControls.release_touch()
	return Vector3(walked, off, high)


func _test_walk() -> void:
	for share: float in [0.02, 0.5]:
		var place: Vector2 = _find_free(share, 1, 70.0)
		_check("there is a path to walk on at %.0f m round" % place.x, place.x < INF)
		await _go(_at(place.x, _s.get_section() * 0.8, place.y))
		_camera.set_walking(true)
		await _wait(6.0)
		var ground: float = _profile(place.x).heights[1][1]
		_check("from %.0f m up you come down and stand on a terrace, %.2f m off it" % [_s.get_section() * 0.8, _up(_walker.global_position) - ground], _walker.is_on_floor() and absf(_up(_walker.global_position) - ground) < 0.3)
		var up: Vector3 = _way.up_at(_walker.global_position)
		_check("with your feet to the ground", _walker.global_basis.y.dot(up) > 0.99999 and _camera.global_basis.y.dot(up) > 0.9)
		var went: Vector3 = await _walk(10.0, false)
		_check("ten seconds of walking go %.1f m, never more than %.2f m off the ground" % [went.x, went.y], absf(went.x - 50.0) < 4.0 and went.y < 0.5)
	_check("near things are not cut away while walking: %.2f m" % _camera.near, _camera.near < _walker.walk_near + 0.001)
	# A step from one terrace to the next is a wall.
	var step: Vector2 = _find_step()
	await _go(_at(step.x, _profile(step.x).height_at(step.y) + 2.0, step.y), 1.0)
	_camera.set_walking(true)
	await _wait(3.0)
	var stood: float = _up(_walker.global_position)
	var climbed: Vector3 = await _walk(4.0, false)
	_check("a steep step stops you: you got %.1f m up it" % (climbed.z - stood), climbed.z - stood < 2.0)
	# The river.
	var middle: float = _find_open_water()
	await _go(_at(middle, 20.0, 0.0), 1.0)
	_camera.set_walking(true)
	await _wait(6.0)
	_check("in the river you swim, %.1f m under the banks" % -_up(_walker.global_position), _walker.is_swimming() and absf(_up(_walker.global_position) - _s.water_level + _walker.swim_depth) < 0.3)
	await _walk(60.0, false)
	_check("and get out onto the bank by yourself, %.1f m up" % _up(_walker.global_position), not _walker.is_swimming() and _up(_walker.global_position) > -0.3)


## A place a few metres before a steep step, in the open.
func _find_step() -> Vector2:
	for i: int in 3000:
		var around: float = _s.get_length() * 0.3 + float(i) * 13.0
		var p: WayWheelProfile = _profile(fposmod(around, _s.get_length()))
		if p.ramps[1][0] == 0.0 and p.heights[1][1] - p.heights[1][0] > 8.0:
			var place: Vector2 = Vector2(fposmod(around, _s.get_length()), p.ends[1][0] - 3.0)
			if not _is_near_things(place.x, place.y) and not _is_near_things(place.x, place.y + 2.0):
				return place
	return Vector2(INF, INF)


## Metres round the wheel of a place without bridges.
func _find_open_water() -> float:
	for i: int in 200:
		var around: float = _s.get_length() * 0.4 + float(i) * 23.0
		if not _is_near_things(around, 0.0) and not _is_near_things(around + 4.0, 0.0) and not _is_near_things(around, _profile(around).river + 3.0) and _profile(around).regions[WayWheelSettings.Region.POOLS] < 0.01:
			return around
	return 0.0


## Up the middle of a ramp onto the next terrace.
func _test_ramp() -> void:
	var tried: int = 0
	var climbed: int = 0
	for i: int in 4000:
		var around: float = 20.0 + float(i) * 17.0
		if around > _s.get_length() - 20.0 or tried >= 4:
			break
		var p: WayWheelProfile = _profile(around)
		if p.ramps[1].size() < 2 or p.ramps[1][0] < 0.999:
			continue
		var rise: float = p.heights[1][1] - p.heights[1][0]
		var clear: bool = rise > 5.0
		for k: int in 20: # Nothing in the way.
			clear = clear and not _is_near_things(around, p.ends[1][0] - 8.0 + float(k) * 4.0)
		if not clear:
			continue
		tried += 1
		print("   a ramp %.0f m up over %.0f m" % [rise, p.starts[1][1] - p.ends[1][0]])
		await _go(_at(around, p.heights[1][0] + 2.0, p.ends[1][0] - 6.0), 1.0)
		_camera.set_walking(true)
		await _wait(3.0)
		var went: Vector3 = await _walk((p.starts[1][1] - p.ends[1][0]) * 1.6 / _walker.walk_speed + 4.0, false)
		climbed += int(went.z > p.heights[1][1] - 0.6)
	_check("%d of %d ramps take you up to the next terrace" % [climbed, tried], tried > 0 and climbed == tried)


func _test_bridge() -> void:
	for share: float in [0.0, 0.45]:
		var item: WayWheelPlan.Item = _find_item(WayWheelShapes.Kind.BRIDGE, share)
		await _go(_at(item.around, 3.0, -item.span * 0.5 - 4.0), 1.0)
		_camera.set_walking(true)
		await _wait(4.0)
		var began: float = _way.get_along(_walker.global_position)
		var went: Vector3 = await _walk((item.span + 8.0) / _walker.walk_speed + 1.0, false)
		var ended: float = _way.get_along(_walker.global_position)
		_check("you walk over a bridge of %.0f m, from %.0f to %.0f m across, %.1f m up in the middle" % [item.span, began, ended, went.z], began < -item.span * 0.5 and ended > item.span * 0.5 and went.z > 1.5)
	var foot: Vector2 = WayWheelShapes.FOOTPRINTS[WayWheelShapes.Kind.VILLA]
	var house: WayWheelPlan.Item = null
	var front: float = 0.0
	for area: int in _way.count_areas(): # One on level ground. On a slope the front of its terrace is higher.
		for item: WayWheelPlan.Item in _way.find_plan(area).items:
			if house == null and item.kind == WayWheelShapes.Kind.VILLA:
				front = -signf(item.across)
				if item.up - _profile(item.around).height_at(item.across + front * foot.y * 0.5) < 0.15:
					house = item
	await _go(_at(house.around, house.up + 2.0, house.across + front * (foot.y * 0.5 + 4.0)), -front)
	_camera.set_walking(true)
	await _wait(3.0)
	await _walk(4.0, false)
	var up: float = _up(_walker.global_position) - house.up
	var off: float = absf(_way.get_along(_walker.global_position) - house.across)
	_check("you step up on a villa's terrace, %.2f m, and its front stops you %.1f m from its middle" % [up, off], up > 0.2 and up < 0.4 and off > 4.0 and off < 8.0)


func _test_wall() -> void:
	for side: float in [-1.0, 1.0]:
		var around: float = _s.get_length() * 0.35
		await _go(_at(around, _s.get_top_terrace() + 3.0, side * (_s.get_foot() - 15.0)), side)
		_camera.set_walking(true)
		await _wait(4.0)
		await _walk(20.0, true)
		var p: Vector3 = _walker.global_position
		_check("running at the wall gets you %.0f m up it, not through it" % (_up(p) - _s.get_top_terrace()), absf(_way.get_along(p)) < _s.get_half_width() and _up(p) < _s.get_rim() - 5.0 and _way.has_ground(p))
		_camera.global_basis = WayFrame.basis_at(_way.angle_of(p)) * Basis(Vector3.UP, -PI * 0.5)
		var ran: Vector3 = await _walk(40.0, true) # Past a rib or two.
		p = _walker.global_position
		_check("and along it for %.0f m you stay inside, %.1f m off the ground" % [ran.x, _clearance(p)], _way.has_ground(p) and _clearance(p) > -0.5 and _way.find_nearest(p + _way.up_at(p) * 0.9, false).w > 0.3)


# ---------------------------------------------------------------- the glider

func _start_glider(p: Vector3, ahead: Vector3, speed: float) -> void:
	_camera._gliding = true
	_glider.launch(p, ahead, Vector3.BACK if absf(ahead.dot(_way.up_at(p))) > 0.99 else Vector3.ZERO, speed)


func _test_glide() -> void:
	await _go(_at(100.0, 50.0, 100.0))
	_camera.global_basis = _camera.global_basis * Basis(Vector3.RIGHT, -0.6) # Looking down.
	_camera.set_gliding(true)
	var high: float = _way.get_altitude(_glider.global_position)
	var up: Vector3 = _way.up_at(_glider.global_position)
	_check("launched low down, it starts level, %.0f m up, below where a roof would be" % high, absf(high - _glider.air_launch_height) < 5.0 and _up(_glider.global_position) < _s.get_rim() and absf(_glider.velocity.normalized().dot(up)) < 0.01)
	await process_frame
	_check("the glider is not cut away: near plane %.1f m, camera %.1f m off" % [_camera.near, _camera.global_position.distance_to(_glider.global_position)], _camera.near < 4.0 and _camera.global_position.distance_to(_glider.global_position) > _camera.near * 2.0)
	var was: float = _up(_glider.global_position)
	var from: float = _way.angle_of(_glider.global_position)
	await _wait(60.0)
	var sunk: float = was - _up(_glider.global_position)
	var flown: float = angle_difference(from, _way.angle_of(_glider.global_position)) * _way.get_radius()
	_check("a minute hands off goes %.0f m round the wheel and %.0f m down" % [flown, sunk], flown > 1200.0 and sunk > 40.0 and sunk < 150.0)
	_check("upright, and drawn where it is", _glider.global_basis.y.dot(_way.up_at(_glider.global_position)) > 0.95 and _glider._model.global_position.distance_to(_glider.global_position) < 1.0)
	WayControls.touch_move = Vector2(0.0, 1.0) # Nose down.
	var seconds: int = 0
	while _glider.phase == _glider.Phase.FLYING and seconds < 90:
		await _wait(1.0)
		seconds += 1
	WayControls.release_touch()
	_check("a dive ends on the ground after %d s, %.1f m from it" % [seconds, _clearance(_glider.global_position)], seconds < 90 and _clearance(_glider.global_position) < 40.0 and _clearance(_glider.global_position) > -1.0)
	await _wait(12.0)
	_check("and then you walk", _camera.is_walking())
	var free: Vector2 = _find_free(0.4, 1, 60.0) # With no house in front of you.
	await _go(_at(free.x, _profile(free.x).heights[1][1] + 2.0, free.y))
	_camera.set_walking(true)
	await _wait(3.0)
	_camera.set_gliding(true)
	await _wait(1.0)
	_check("from your feet it takes off where you stand", _glider.phase == _glider.Phase.FLYING and _way.get_altitude(_glider.global_position) < 90.0)
	# Down the river, to land on it.
	var water: float = _find_open_water()
	await _go(_at(water, 30.0, 0.0))
	_start_glider(_at(water, 6.0, 0.0), WayFrame.basis_at(water / _s.radius()) * Vector3.RIGHT, 20.0)
	WayControls.touch_move = Vector2(0.0, 0.3)
	for i: int in 20:
		if _glider.phase == _glider.Phase.FLYING:
			await _wait(0.5)
	WayControls.release_touch()
	_check("it lands on the river, %.1f m over it" % (_up(_glider.global_position) - _s.water_level), _glider.phase != _glider.Phase.FLYING and absf(_up(_glider.global_position) - _s.water_level) < 5.0)


func _test_glider_stops() -> void:
	var roof: WayWheelRoof = _way.get_node("Roof")
	roof.roof = true
	roof.rebuild()
	# At the glass and the walls, as fast as it goes.
	var got_out: int = 0
	var view_out: int = 0
	var in_glass: int = 0
	var hatch: float = _way.get_shape().piece_angle(_way.get_shape().hatches[1]) * _s.radius()
	for i: int in 16:
		var around: float = hatch + _s.get_length() / float(_way.get_shape().hatches.size()) * (0.3 + 0.4 * float(i) / 16.0)
		var p: Vector3 = _at(around, _s.get_rim() * 0.9, _s.get_foot() * (float(i % 5) - 2.0) * 0.4)
		await _go(p)
		p = _camera.global_position # The world may have moved.
		var up: Vector3 = _way.up_at(p)
		_start_glider(p, (up * float(i % 4) + Vector3(0.0, 0.0, 1.0 if i % 2 == 0 else -1.0) + up.cross(Vector3.BACK) * 0.5).normalized(), 250.0)
		for k: int in 60 * 6:
			await physics_frame
			got_out += int(not _way.is_inside(_glider.global_position))
			in_glass += int(_way.find_nearest(_glider.global_position, false).w < 0.6)
			view_out += int(not _way.is_inside(_camera.global_position))
	_check("at 250 m/s, glass and walls let neither the glider nor the view through (%d, %d, %d)" % [got_out, view_out, in_glass], got_out + view_out + in_glass == 0)
	# Straight up through a hatch, with gravity off.
	_physics.gravity = false
	await _go(_at(hatch, _s.get_rim(), 0.0))
	_start_glider(_at(hatch, _s.get_rim(), 0.0), _way.up_at(_at(hatch, 0.0, 0.0)), 100.0)
	var most: float = 0.0
	for i: int in roundi(240.0 * _s.get_section_scale()):
		await physics_frame
		most = maxf(most, _up(_glider.global_position) - _way.get_ceiling(_glider.global_position))
	_check("a hatch lets it through, to %.0f m over the glass" % most, most > 50.0)
	_physics.gravity = true
	roof.roof = false
	roof.rebuild()
	var beam: WayWheelShape.Beam = _way.get_shape().beams[0]
	var middle: Vector3 = _way.get_hub() + (beam.from + beam.to) * 0.5
	await _go(middle + beam.side * 300.0)
	middle = _camera.global_position - beam.side * 300.0
	_start_glider(middle + beam.side * 300.0, -beam.side, 100.0)
	var nearest: float = INF
	var through: bool = false
	for i: int in 60 * 6:
		await physics_frame
		nearest = minf(nearest, _way.find_nearest(_glider.global_position, false).w)
		through = through or (_glider.global_position - middle).dot(beam.side) < 0.0
	_check("a spoke stops it, %.1f m from its surface" % nearest, nearest > 0.6 and nearest < 5.0 and not through)


# ---------------------------------------------------------------- outside, balls

func _test_outside() -> void:
	# Out over the wall and on into space.
	var p: Vector3 = _at(200.0, _s.get_rim() + 60.0, _s.get_half_width() - 100.0)
	await _go(p)
	p = _camera.global_position # The world may have moved.
	_start_glider(p, (Vector3.BACK + _way.up_at(p) * 0.4).normalized(), 100.0)
	await _wait(10.0 * _s.get_section_scale())
	var speed: float = _glider.velocity.length()
	_check("the glider gets out over a wall, and is weightless there", not _way.has_ground(_glider.global_position) and _physics.gravity_at(_glider.global_position) == Vector3.ZERO and _glider.phase == _glider.Phase.FLYING)
	await _wait(20.0)
	_check("without air it keeps its speed: %.2f and %.2f m/s" % [speed, _glider.velocity.length()], absf(_glider.velocity.length() - speed) < 0.5)
	var ahead: Vector3 = _glider.velocity.normalized()
	WayControls.touch_move = Vector2(0.0, -1.0)
	await _wait(2.0)
	WayControls.release_touch()
	_check("but still turns, %.0f degrees in 2 s" % rad_to_deg(ahead.angle_to(_glider.velocity)), ahead.angle_to(_glider.velocity) > 0.4)
	var said: Array[String] = []
	_camera.said.connect(func(what: String) -> void: said.append(what))
	_camera.change_walking() # Lets go of the glider.
	_camera.change_walking()
	_check("out there you can't walk, and are told so: %s" % [said], not _camera.is_walking() and not _camera.is_gliding() and said.size() == 1)
	# Under the hull, and back at the hull from outside at speed.
	p = _at(200.0, -_s.get_section() * 1.5, 0.0)
	await _go(p)
	p = _camera.global_position # The world may have moved.
	_start_glider(p, _way.up_at(p), 200.0)
	var entered: bool = false
	for i: int in 60 * 10:
		await physics_frame
		entered = entered or _way.has_ground(_glider.global_position)
	_check("from below, the hull keeps it out", not entered)


func _test_balls() -> void:
	var place: Vector2 = _find_free(0.7, 0, 60.0)
	await _go(_at(place.x, 12.0, place.y))
	_camera.set_walking(true)
	await _wait(3.0)
	var ball: RigidBody3D = _balls.throw()
	await _wait(12.0)
	_check("a ball falls and comes to rest on the ground, %.2f m off it" % _clearance(ball.global_position), absf(_clearance(ball.global_position) - 0.5) < 0.6 and ball.linear_velocity.length() < 2.0)
	var roof: WayWheelRoof = _way.get_node("Roof")
	roof.roof = true
	roof.rebuild()
	var got_out: int = 0
	var balls: Array[RigidBody3D] = []
	for i: int in 8:
		ball = _balls.throw()
		ball.global_position = _at(place.x + 300.0, _s.get_rim(), (float(i) - 3.5) * _s.get_foot() * 0.2)
		ball.linear_velocity = _way.up_at(ball.global_position) * 150.0 + Vector3(0.0, 0.0, float(i) * 20.0)
		balls.append(ball)
	await _wait(8.0)
	for one: RigidBody3D in balls:
		got_out += int(not _way.has_ground(one.global_position))
	_check("balls thrown at the glass at 150 m/s stay in", got_out == 0)
	roof.roof = false
	roof.rebuild()
	await _go(_at(0.0, 0.0, _s.width))
	ball = _balls.throw()
	await _wait(5.0)
	var aside: float = (-_camera.global_basis.z).angle_to(ball.linear_velocity)
	_check("outside, a ball drifts straight on, at %.1f m/s" % ball.linear_velocity.length(), aside < 0.01 and ball.linear_velocity.length() > 5.0)


# ---------------------------------------------------------------- buttons and sound

func _test_touch() -> void:
	await _go(_at(300.0, 60.0, 60.0))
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


## Loudness of wind, hum and water in dB once it has settled.
func _listen() -> Vector3:
	var sound: WaySound = _way.sound
	await _wait(4.0)
	return Vector3(sound._wind.volume_db, sound._hum.volume_db, sound._water.volume_db)


func _test_sound() -> void:
	await _go(_at(500.0, 5.0, _profile(500.0).river + 4.0))
	var river: Vector3 = await _listen()
	_check("by the river you hear water and no wind: wind %.0f, hum %.0f, water %.0f dB" % [river.x, river.y, river.z], river.z > -12.0 and river.x < -70.0)
	await _go(_at(500.0, 5.0, _profile(500.0).river + 30.0))
	await _listen()
	var to_it: Vector3 = _way.sound._water_way
	_check("from the side it is on", to_it.z < -0.5)
	await _go(_at(500.0, _s.get_top_terrace() + 10.0, _s.get_foot() - 20.0))
	var wall: Vector3 = await _listen()
	_check("up by the wall it is fainter: %.0f dB" % wall.z, wall.z < river.z - 10.0)
	await _go(_way.get_hub() + Vector3(0.0, -_s.width * 0.03, 0.0))
	var hub: Vector3 = await _listen()
	_check("at the hub there is a hum: %.0f dB, and %.0f by the river" % [hub.y, river.y], hub.y > -14.0 and hub.y > river.y + 10.0)
	await _go(_at(500.0, 100.0, 100.0))
	_camera.set_gliding(true)
	var gliding: Vector3 = await _listen()
	_check("gliding there is wind: %.0f dB" % gliding.x, gliding.x > -12.0)
	await _go(_way.get_hub() + Vector3(0.0, 0.0, _s.width * 0.15))
	_start_glider(_camera.global_position, Vector3.BACK, 50.0)
	var space: Vector3 = await _listen()
	_check("and outside, nothing at all: %.0f, %.0f, %.0f dB" % [space.x, space.y, space.z], maxf(maxf(space.x, space.y), space.z) < -60.0)
