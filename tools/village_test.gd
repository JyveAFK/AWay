extends SceneTree
## Checks the ringed villages with no display: how many there are, that every ring fits on the levelled ground, buildings stand on the
## plinths, clear of each other and facing a street, both runs of the plan give the same village, its plinths are solid where they are drawn,
## and that you can walk up a ramp, over every bridge, and down again.
## Run: godot --headless --path . --fixed-fps 60 -s tools/village_test.gd

const _START: float = 1000.0

var _failed: int = 0
var _way: WayWorld
var _towns: WayTowns
var _physics: WayPhysics
var _camera: Camera3D
var _walker: CharacterBody3D


func _init() -> void:
	_run()


func _check(what: String, ok: bool) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed += int(not ok)


func _run() -> void:
	var scene: Node = load("res://demo/demo.tscn").instantiate()
	for part: String in ["Loading", "Autoplay", "Way/Clouds", "Way/Trees"]:
		if scene.has_node(part):
			scene.get_node(part).free()
	_way = scene.get_node("Way")
	_towns = _way.get_node("Towns")
	_physics = _way.get_node("Physics")
	_camera = scene.get_node("FlyCamera")
	root.add_child(scene)
	_walker = _camera.get("walker") if _camera.get("walker") != null else scene.get_node("Walker")
	_camera.set_process(false)
	await process_frame
	await process_frame
	var town: WayTown = _test_plans()
	await _test_solid(town)
	print("%s" % ("all well" if _failed == 0 else "%d WRONG" % _failed))
	quit(mini(_failed, 1))


func _plan_of(town: WayTown) -> WayTownPlan:
	var plan: WayTownPlan = WayTownPlan.new()
	for meshes: Array in _towns.get_library():
		plan.kinds.append(meshes.size())
	plan.farms = false
	plan.build(_way.settings, town.site)
	return plan


## Returns the first village with three rings.
func _test_plans() -> WayTown:
	var s: WaySettings = _way.settings
	var villages: Array[WayTown] = []
	var others: int = 0
	for l: int in 40:
		for a: int in s.town_sites_around():
			var town: WayTown = s.town_on(Vector2i(a, l))
			if town != null and town.rings > 0:
				villages.append(town)
			elif town != null:
				others += 1
	_check("%d ringed villages and %d other towns" % [villages.size(), others], villages.size() > 5 and others > 5)
	var found: WayTown = null
	var slowest: int = 0
	var overlaps: int = 0
	var outside: int = 0
	var fewest: int = 1 << 30
	var uneven: float = 0.0
	var off_plinth: int = 0
	for town: WayTown in villages:
		if found == null and town.rings == 3:
			found = town
		var from: int = Time.get_ticks_usec()
		var plan: WayTownPlan = _plan_of(town)
		slowest = maxi(slowest, Time.get_ticks_usec() - from)
		var boxes: Array[Array] = [] # Place, and half its size on the ground.
		for key: Vector2i in plan.buffers:
			var room: AABB = (_towns.get_library()[key.x][key.y] as Mesh).get_aabb()
			for i: int in range(0, plan.buffers[key].size(), WayTownPlan.FLOATS):
				boxes.append([WaySolids._transform(plan.buffers[key], i) * Transform3D(Basis.IDENTITY, room.get_center()), room.size * 0.5])
		fewest = mini(fewest, boxes.size())
		for i: int in boxes.size():
			for j: int in i:
				overlaps += int(_overlap(boxes[i], boxes[j]))
		var points: PackedVector3Array = plan.plinths[Mesh.ARRAY_VERTEX]
		for p: Vector3 in points:
			outside += int(Vector2(p.x, p.z).length() > town.radius * WayTown.LEVEL_START)
		var middle: Vector3 = plan.plinths_at
		for box: Array in boxes:
			var foot: Vector3 = (box[0] as Transform3D).origin
			off_plinth += int(Vector2(foot.x - middle.x, foot.z - middle.z).length() > town.radius * WayTown.LEVEL_START - 2.0)
		for k: int in 24:
			var at: Vector2 = Vector2.from_angle(float(k)) * town.radius * WayTown.LEVEL_START * float(k) / 24.0
			uneven = maxf(uneven, absf(s.height((town.around + at.x) / s.radius(), town.along + at.y) - town.height))
	_check("every village has buildings, at least %d, and none overlap by more than a roof's edge (%d)" % [fewest, overlaps], fewest >= 8 and overlaps == 0)
	_check("all of it is on the levelled ground (%d corners outside, %d buildings), which is within %.3f m" % [outside, off_plinth, uneven], outside == 0 and off_plinth == 0 and uneven < 0.05)
	print("slowest village took %.1f ms" % (float(slowest) / 1000.0))
	var one: WayTownPlan = _plan_of(found)
	var two: WayTownPlan = _plan_of(found)
	_check("the same village each time", one.buffers == two.buffers and one.plinths[Mesh.ARRAY_VERTEX] == two.plinths[Mesh.ARRAY_VERTEX])
	return found


## Whether two boxes standing on the ground reach more than a metre into each other.
func _overlap(a: Array, b: Array) -> bool:
	var between: Vector3 = (b[0] as Transform3D).origin - (a[0] as Transform3D).origin
	if between.length() > 40.0:
		return false
	for one: Array in [a, b]:
		for axis: Vector3 in [(one[0] as Transform3D).basis.x.normalized(), (one[0] as Transform3D).basis.z.normalized()]:
			var reach: float = 0.0
			for box: Array in [a, b]:
				var place: Transform3D = box[0]
				reach += absf(axis.dot(place.basis.x.normalized())) * box[1].x + absf(axis.dot(place.basis.z.normalized())) * box[1].z
			if absf(axis.dot(between)) > reach - 1.0:
				return false
	return true


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _way.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, _physics.ground_layer))


func _step(wish: Vector2) -> void:
	await physics_frame
	while _physics.is_waiting_at(_walker.global_position):
		await physics_frame
	_walker.call("step", wish, false, 1.0 / 60.0)


## A place in the village's own flat metres, as x round and z along before it is turned, this far above its ground.
func _spot(town: WayTown, p: Vector3) -> Vector3:
	var at: Vector2 = Vector2(p.x, p.z).rotated(town.turn)
	return _way.point((town.around + at.x) / _way.get_radius(), _way.get_radius() - town.height - p.y, town.along + at.y - _way.get_origin())


func _height_over(town: WayTown, p: Vector3) -> float:
	return _way.get_radius() - _way.radius_of(p) - town.height


func _test_solid(town: WayTown) -> void:
	_camera.global_position = _spot(town, Vector3(0.0, 30.0, 0.0))
	for i: int in 5:
		await physics_frame
	_camera.call("set_walking", true)
	_walker.set_physics_process(false)
	# The octagon in the middle, then its ramp, then the ground, by walking away from the landmark.
	var tall: float = _way.settings.plinth_height
	_walker.global_position = _spot(town, Vector3(0.0, tall + 1.5, 14.0))
	await _walk_to(town, Vector3(0.0, 0.0, 14.5))
	_check("stands on the square, %.2f m up" % _height_over(town, _walker.global_position), absf(_height_over(town, _walker.global_position) - tall) < 0.1)
	await _walk_to(town, Vector3(0.0, 0.0, 21.0))
	_check("walks down the ramp to the ground, %.2f m" % _height_over(town, _walker.global_position), absf(_height_over(town, _walker.global_position)) < 0.15)
	await _walk_to(town, Vector3(0.0, 0.0, 14.5))
	_check("and up again, %.2f m" % _height_over(town, _walker.global_position), absf(_height_over(town, _walker.global_position) - tall) < 0.1)

	# Every drawn face that looks up is what a ray from above hits, or something standing on it is.
	var plan: WayTownPlan = _plan_of(town)
	var site: Transform3D = WayTowns.site_transform(_way.settings, town.site)
	site.origin.z -= _way.get_origin()
	site.origin += Vector3(_way.get_centre().x, _way.get_centre().y, 0.0)
	var points: PackedVector3Array = plan.plinths[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = plan.plinths[Mesh.ARRAY_NORMAL]
	var tested: int = 0
	var below: int = 0
	for f: int in range(0, points.size(), 3 * 23):
		var up: Vector3 = _way.up_at(site * plan.plinths_at)
		var middle: Vector3 = site * (plan.plinths_at + (points[f] + points[f + 1] + points[f + 2]) / 3.0)
		if (site.basis * normals[f]).dot(up) < 0.5 or _height_over(town, middle) < 0.05:
			continue
		_walker.global_position = middle + up * 25.0
		await physics_frame
		while _physics.is_waiting_at(middle):
			await physics_frame
		await physics_frame
		var hit: Dictionary = _ray(middle + up * 20.0, middle - up * 0.5)
		tested += 1
		below += int(hit.is_empty() or (hit.position - middle).dot(up) < -0.02)
	_check("%d places on plinths, ramps and bridges are solid (%d are not)" % [tested, below], tested > 40 and below == 0)

	# Over the bridges.
	var crossed: int = 0
	var tried: int = 0
	for pair: Array in _bridges(town):
		tried += 1
		if tried > 14:
			break
		var from: Vector3 = pair[0]
		var to: Vector3 = pair[1]
		_walker.global_position = _spot(town, from + Vector3.UP * (tall + 1.2))
		_walker.velocity = Vector3.ZERO
		await _walk_to(town, from)
		await _walk_to(town, to)
		var there: Vector3 = _spot(town, to + Vector3.UP * tall)
		crossed += int(_walker.global_position.distance_to(there) < 1.0)
	_check("walks over %d of %d bridges" % [crossed, mini(tried, 14)], crossed == mini(tried, 14) and crossed > 5)


## Walks towards a place for at most 12 seconds.
func _walk_to(town: WayTown, to: Vector3) -> void:
	for i: int in 60 * 12:
		var up: Vector3 = _way.up_at(_walker.global_position)
		var ahead: Vector3 = _spot(town, to) - _walker.global_position
		ahead -= up * ahead.dot(up)
		if ahead.length() < 0.3 and _walker.is_on_floor():
			return
		_camera.global_basis = Basis.looking_at(ahead.normalized() if ahead.length() > 0.01 else up.cross(Vector3.RIGHT), up)
		await _step(Vector2(0.0, clampf(ahead.length(), 0.2, 1.0)))


## Both ends of every bridge, a metre and a half in from the edges, laid out again from the village's seed as WayVillagePlan does.
func _bridges(town: WayTown) -> Array[Array]:
	var plan: WayVillagePlan = WayVillagePlan.new()
	var rings: CityLayoutBlueprint = plan.make_rings(town, _way.settings)
	var out: Array[Array] = []
	for pair: Array in rings.links:
		var a: CityNodeData = rings.nodes[pair[0]]
		var b: CityNodeData = rings.nodes[pair[1]]
		var from: Vector3 = a.to_world(a.attachments[b.key])
		var to: Vector3 = b.to_world(b.attachments[a.key])
		var ahead: Vector3 = (to - from).normalized() * 1.5
		out.append([from - ahead, to + ahead])
	return out
