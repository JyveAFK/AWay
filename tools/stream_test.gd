extends SceneTree
## Flies a target, with water, trees and towns, down and around the Way with no display and checks the streaming rules: no cell
## is ever drawn on top of another, there is always ground under the target, nothing is built
## behind the start, and moving the world back keeps heights and distances in step.
## Run: godot --headless --path . -s tools/stream_test.gd
## Add "-- --speed=2400" to set the speed in metres per second.


func _init() -> void:
	_run()


func _run() -> void:
	var speed: float = 2400.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--speed="):
			speed = float(a.trim_prefix("--speed="))
	var way: WayWorld = WayWorld.new()
	var target: Camera3D = Camera3D.new() # The water and the towns follow the camera.
	way.target = target
	var towns: WayTowns = WayTowns.new()
	for part: Node3D in [WayWater.new(), WayTrees.new(), towns]:
		way.add_child(part)
	target.position = WayFrame.point(0.0, 3800.0, 1000.0)
	root.add_child(target)
	root.add_child(way)
	await process_frame
	var began: int = Time.get_ticks_msec()
	while way.is_loading():
		await process_frame
	var took: float = float(Time.get_ticks_msec() - began) / 1000.0
	print("first build: %d cells in %.1f s, %.0f ms per cell on %d builders" % [
		way.get_build_count(), took, took * 1000.0 * way.get_max_builders() / way.get_build_count(), way.get_max_builders()])
	var fixed: float = way.settings.height(0.7, 5000.0)
	var shifts: Array[int] = [0]
	way.origin_shifted.connect(func(_offset: Vector3) -> void: shifts[0] += 1)
	var doubles: int = 0
	var gaps: int = 0
	var behind: int = 0
	var flown: float = 1000.0
	var angle: float = 0.0
	var step: float = speed / 60.0
	for frame: int in 1200:
		# Down the Way, and once and a half around it, so the join is crossed too.
		flown += step
		angle += TAU * 1.5 / 1200.0
		target.global_position = WayFrame.point(angle, 3800.0, target.global_position.z + step)
		await create_timer(0.0166).timeout # Real time, so the worker threads get a fair 60 fps.
		var covered: bool = false
		for key: Vector3i in way._nodes:
			if key.z < 0:
				behind += 1
			if not way._nodes[key].visible:
				continue
			var k: Vector3i = key
			while k.x > 0:
				k = WayWorld._parent(k)
				if way._nodes.has(k) and way._nodes[k].visible:
					doubles += 1
			covered = covered or key == _key_at(way, key.x, target.global_position)
		if not covered:
			gaps += 1
	print("trees: %d cells planted   buildings near: %d" % [_planted(way), towns.get_building_count()])
	var along: float = way.get_along(target.global_position)
	print("flew to %.0f m along in 1200 frames at %.0f m/s, world moved back %d times, scene z %.0f" % [along, speed, shifts[0], target.global_position.z])
	print("cells drawn twice: %d   frames with no ground under the target: %d   cells behind the start: %d" % [doubles, gaps, behind])
	var here: Vector3 = WayFrame.point(0.7, 4000.0, 5000.0 - way.get_origin())
	var height_error: float = absf(way.get_height(here) - fixed)
	print("distance error: %.3f m   height error at a fixed point: %.3f m" % [absf(along - flown), height_error])
	var passed: bool = doubles == 0 and gaps == 0 and behind == 0 and shifts[0] > 0 and absf(along - flown) < 1.0 and height_error < 0.05 and _planted(way) > 0
	print("STREAM TEST %s" % ("PASSED" if passed else "FAILED"))
	quit(0 if passed else 1)


func _planted(way: WayWorld) -> int:
	var count: int = 0
	for key: Vector3i in way._nodes:
		count += int(way._nodes[key].get_child_count() > 0)
	return count


func _key_at(way: WayWorld, level: int, p: Vector3) -> Vector3i:
	var size: float = way.settings.cell_size() / float(1 << level)
	return Vector3i(level, floori(fposmod(WayFrame.angle_of(p), TAU) * way.get_radius() / size), floori(way.get_along(p) / size))
