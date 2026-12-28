extends SceneTree
## Checks land and towns made in small steps, for where there are no threads, as on most web pages, in the Way and on the Ringworld: a cell, town or village made
## that way is the same as one made in one go, no step takes long, and flying over new land that way leaves no holes, draws nothing twice and
## keeps the time a frame spends on it short. Run: godot --headless --path . -s tools/small_steps_test.gd

const Cover: GDScript = preload("res://tools/cover_check.gd")
const _LONGEST: int = 60000 # Milliseconds.
const _FRAMES: int = 300
const _SPEED: float = 300.0 # Metres per second.

var _failed: bool = false
var _way: WayWorld
var _camera: Camera3D


func _init() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


func _run() -> void:
	await process_frame
	await _try_world("the Way", WayWorld.new(), 20000.0)
	await _try_world("the Ringworld", WayRing.new(), 0.0)
	print("SMALL STEPS TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


func _wait() -> void:
	var began: int = Time.get_ticks_msec()
	for i: int in 3:
		await process_frame
	while _way.is_loading() and Time.get_ticks_msec() - began < _LONGEST:
		await process_frame


func _try_world(title: String, world: WayWorld, along: float) -> void:
	print(title)
	_way = world
	for part: Node3D in [WayWater.new(), WayTrees.new(), WayTowns.new()]:
		_way.add_child(part)
	_camera = Camera3D.new()
	_way.target = _camera
	root.add_child(_camera)
	root.add_child(_way)
	_camera.global_position = _way.point(0.0, _way.get_radius() - 600.0, along - _way.get_origin())
	await _wait()
	_check(not _way.is_loading(), "the land is there")
	_compare()
	var village: Vector2i = _compare_towns()
	WayWorld.has_threads = false
	await _fly()
	await _visit(village)
	WayWorld.has_threads = true
	_way.queue_free()
	_camera.queue_free()
	await process_frame


## Cells of every size, made both ways. In between the steps the game asks about other places, which must not matter.
func _compare() -> void:
	var different: int = 0
	var trees: int = 0
	var fewest: int = 1000000
	var times: PackedFloat32Array = PackedFloat32Array()
	for number: int in (_way.get_levels() + 1) * 3:
		var level: int = number % (_way.get_levels() + 1)
		var key: Vector3i = Vector3i(level, (number * 7 + 1) % (_way.settings.cells_around() << level), (number * 5 + 2) % (1 << level))
		var whole: Dictionary = _way.call("_build_cell", key)
		var job: WayWorld.CellJob = _way.call("_begin_cell", key)
		var steps: int = 0
		var done: bool = false
		while not done:
			var began: int = Time.get_ticks_usec()
			done = job.step()
			times.append(float(Time.get_ticks_usec() - began) / 1000.0)
			steps += 1
			_way.settings.height(float(steps) * 0.1, float(steps) * 700.0)
		fewest = mini(fewest, steps)
		for buffer: PackedFloat32Array in whole.trees:
			trees += buffer.size()
		different += int(whole.trees != job.result.trees or whole.arrays != job.result.arrays)
	times.sort()
	_check(different == 0 and trees > 0 and fewest > 60, "cells made in steps, %d at least, are the same as those made in one go" % fewest)
	# Not the very longest: that is as much about what else this machine does.
	var long: float = times[floori(float(times.size()) * 0.999)]
	_check(long < 5.0, "a step takes %.1f ms at most" % long)


## The first towns and villages, laid out both ways. Returns the site of a village.
func _compare_towns() -> Vector2i:
	var village: Vector2i = Vector2i(-1, 0)
	var counts: Vector2i = Vector2i.ZERO # Towns, villages.
	var different: int = 0
	var times: PackedFloat32Array = PackedFloat32Array()
	for number: int in 4000:
		var site: Vector2i = Vector2i(number % _way.settings.town_sites_around(), 0)
		@warning_ignore("integer_division")
		site.y = number / _way.settings.town_sites_around() + (0 if _way is WayRing else 2)
		var town: WayTown = _way.settings.town_on(site)
		if town == null or town.is_gate or (counts.y if town.rings > 0 else counts.x) >= 5:
			continue
		counts += Vector2i(0, 1) if town.rings > 0 else Vector2i(1, 0)
		if town.rings > 0:
			village = site
		var plans: Array[WayTownPlan] = [WayTownPlan.new(), WayTownPlan.new()]
		for plan: WayTownPlan in plans:
			for meshes: Array in _way.towns.get_library():
				plan.kinds.append(meshes.size())
		plans[0].build(_way.settings, site)
		var began: int = Time.get_ticks_usec()
		plans[1].begin(_way.settings, site)
		times.append(float(Time.get_ticks_usec() - began) / 1000.0)
		var done: bool = false
		while not done:
			began = Time.get_ticks_usec()
			done = plans[1].step()
			times.append(float(Time.get_ticks_usec() - began) / 1000.0)
		different += int(plans[0].buffers != plans[1].buffers or plans[0].plinths != plans[1].plinths or plans[0].plinths_at != plans[1].plinths_at)
	times.sort()
	_check(different == 0 and counts.x > 2 and counts.y > 2, "%d towns and %d villages laid out in %d steps are the same as those laid out in one go" % [counts.x, counts.y, times.size()])
	var long: float = times[floori(float(times.size()) * 0.995)]
	_check(long < 5.0, "a step takes %.1f ms at most" % long)
	return village


## Without threads the buildings round a village come too, as many as with threads.
func _visit(site: Vector2i) -> void:
	var size: float = _way.settings.town_site_size()
	var counts: PackedInt32Array = PackedInt32Array()
	for threads: bool in [false, true]:
		WayWorld.has_threads = threads
		for far: bool in [true, false]: # Away first, so that all of it is made again.
			var angle: float = (float(site.x) + 0.5) * size / _way.get_radius() + (PI if far else 0.0)
			_camera.global_position = _way.point(angle, _way.get_radius() - 600.0, (float(site.y) + 0.5) * size - _way.get_origin())
			for i: int in 3:
				await process_frame
			var began: int = Time.get_ticks_msec()
			while _way.towns.is_loading() and Time.get_ticks_msec() - began < _LONGEST:
				await process_frame
		counts.append(_way.towns.get_building_count())
	_check(counts[0] > 0 and counts[0] == counts[1], "without threads %d buildings are there round a village, and %d with" % [counts[0], counts[1]])


func _fly() -> void:
	_way.set_process(false) # Called from here, to time them.
	_way.towns.set_process(false)
	var began: int = _way.get_build_count()
	var times: PackedFloat32Array = PackedFloat32Array()
	var faults: int = 0
	var bare: int = 0
	var angle: float = _way.angle_of(_camera.global_position)
	var along: float = _way.get_along(_camera.global_position)
	for frame: int in _FRAMES:
		var gone: float = float(frame) * _SPEED / 60.0
		if _way is WayRing: # Round it.
			_camera.global_position = _way.point(angle + gone / _way.get_radius(), _way.get_radius() - 600.0, along - _way.get_origin())
		else:
			_camera.global_position = _way.point(angle, _way.get_radius() - 600.0, along + gone - _way.get_origin())
		var now: int = Time.get_ticks_usec()
		_way._process(1.0 / 60.0)
		_way.towns._process(1.0 / 60.0)
		times.append(float(Time.get_ticks_usec() - now) / 1000.0)
		var found: Vector3i = Cover.find_faults(_way)
		faults += found.x + found.y
		var around: float = fposmod(_way.angle_of(_camera.global_position), TAU) * _way.get_radius()
		bare += int(Cover.cell_at(_way, around, _way.get_along(_camera.global_position)).x < 0)
		await process_frame
	times.sort()
	var built: int = _way.get_build_count() - began
	_check(built > 10 and faults == 0 and bare == 0, "flying without threads makes %d cells, with no land missing or drawn twice" % built)
	var long: float = times[floori(float(times.size()) * 0.95)]
	_check(long < 20.0, "and takes %.1f ms of a frame, or less, in 95 of 100" % long)
	_way.set_process(true)
	_way.towns.set_process(true)
	await _wait()
	_check(not _way.is_loading(), "once you stop, all of it gets made")
