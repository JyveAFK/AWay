extends SceneTree
## Checks that trees near you show early while new land is being built, not at the end. Jumps to land not seen before, in the
## Way and on the Ringworld, and prints how much of the countdown was left when trees could first show ahead of the
## camera, at half of the places there and at nearly all. Then flies fast over new land and prints how often there were trees
## ahead. Run: godot --headless --path . -s tools/tree_wait_test.gd
## Options, after "--": --width=90 for another size of the Way, --speed=916 for the flight in metres per second.

const Cover: GDScript = preload("res://tools/cover_check.gd")
const _LONGEST: int = 180000 # Milliseconds.
const _DASH: float = 6.0 # Seconds.
const _DASH_SPEED: float = 6000.0 # Metres per second.
const _FLIGHT: float = 25.0 # Seconds.

var _failed: bool = false
var _way: WayWorld
var _camera: Camera3D
var _speed: float = 916.0


func _init() -> void:
	_run()


func _run() -> void:
	var width: float = 10.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--width="):
			width = float(a.trim_prefix("--width="))
		elif a.begins_with("--speed="):
			_speed = float(a.trim_prefix("--speed="))
	var tube: WaySettings = WaySettings.new()
	tube.width = width * 1000.0
	_way = WayWorld.new()
	_way.settings = tube
	await _try_out("The Way, %.0f km" % width, Vector3(0.0, 0.0, 1.0), 200000.0)
	_way = WayRing.new()
	_way.view_distance = 130000.0 # As in the demo.
	_way.settings = WayRing.make_settings()
	await _try_out("The Ringworld", Vector3(1.0, 0.0, 0.0), 400000.0)
	print("TREE WAIT TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


## ahead = which way to look and fly, at angle 0: x is round, z is along. jump = metres to the new land.
func _try_out(what: String, ahead: Vector3, jump: float) -> void:
	_camera = Camera3D.new()
	_way.end_cap = false
	_way.target_fps = 0
	_way.add_child(WayTrees.new())
	root.add_child(_way)
	root.add_child(_camera)
	await process_frame # The world knows its size from here on.
	_place(0.0, 0.0, ahead)
	_way.target = _camera
	await process_frame
	while _way.is_loading():
		await process_frame

	_place(ahead.x * jump, ahead.z * jump, ahead)
	await _count_down("%s, new land" % what, ahead)

	# On over new land, at an even speed whatever the frame rate.
	var at: Vector2 = Vector2(ahead.x, ahead.z) * jump
	var flown: float = 0.0
	var frames: int = 0
	var with_trees: float = 0.0
	var began: int = Time.get_ticks_msec()
	while flown < _FLIGHT:
		flown = (Time.get_ticks_msec() - began) / 1000.0
		_place(at.x + ahead.x * flown * _speed, at.y + ahead.z * flown * _speed, ahead)
		await create_timer(0.0166).timeout
		frames += 1
		with_trees += _share_with_trees(ahead)
	print("   flying at %.0f m/s: trees at %.0f%% of the places ahead, %d cells waiting at the end" % [_speed, 100.0 * with_trees / frames, _way.get_pending_count()])
	# Faster than cells can be built, then a sudden stop.
	at += Vector2(ahead.x, ahead.z) * flown * _speed
	began = Time.get_ticks_msec()
	flown = 0.0
	while flown < _DASH:
		flown = (Time.get_ticks_msec() - began) / 1000.0
		_place(at.x + ahead.x * flown * _DASH_SPEED, at.y + ahead.z * flown * _DASH_SPEED, ahead)
		await create_timer(0.0166).timeout
	await _count_down("%s, stopping after a dash" % what, ahead)
	_way.queue_free()
	_camera.queue_free()
	await process_frame


## Waits until everything is built, watching when trees could first show ahead.
func _count_down(what: String, ahead: Vector3) -> void:
	await process_frame
	await process_frame
	var began: int = Time.get_ticks_msec()
	var most: int = _way.get_pending_count()
	var left: Array[int] = [-1, -1, -1, -1] # Cells still waiting at the first trees, at half of the places, at 90% of them, and under you.
	var wrong: int = 0
	print(what)
	while Time.get_ticks_msec() - began < _LONGEST:
		var share: float = _share_with_trees(ahead)
		var faults: Vector3i = Cover.find_faults(_way)
		wrong += faults.x + faults.y
		var under: float = float(_has_trees(fposmod(_way.angle_of(_camera.position), TAU) * _way.get_radius(), _way.get_along(_camera.position)))
		for i: int in 4:
			if left[i] < 0 and (share if i < 3 else under) >= [0.001, 0.5, 0.9, 1.0][i]:
				left[i] = _way.get_pending_count()
				print("   %s: %d of %d cells waiting, after %.1f s" % [["first trees", "half", "nearly all", "under you"][i], left[i], most, (Time.get_ticks_msec() - began) / 1000.0])
		if not _way.is_loading():
			break
		await process_frame
	print("   everything built after %.1f s" % ((Time.get_ticks_msec() - began) / 1000.0))
	_check(wrong == 0, "no land is missing or drawn twice")
	_check(left[0] > most * 0.6 and left[2] > most * 0.5 and left[3] > most * 0.5, "trees ahead show early in the countdown")


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


## Puts the camera 300 m above the land at these metres round and along, looking ahead and level.
func _place(around: float, along: float, ahead: Vector3) -> void:
	var angle: float = around / _way.get_radius()
	var r: float = _way.get_radius() - maxf(_way.settings.height(angle, along), 0.0) - 300.0
	_camera.position = _way.point(angle, r, along - _way.get_origin())
	var up: Vector3 = _way.up_at(_camera.position)
	var across: Vector3 = Vector3(up.y, -up.x, 0.0)
	_camera.basis = Basis.looking_at(across * ahead.x + Vector3(0.0, 0.0, ahead.z), up)


## The share of the places up to 2 km ahead, 45 degrees to either side, where the cell shown is one that has trees if any grow there.
func _share_with_trees(ahead: Vector3) -> float:
	var good: int = 0
	var all: int = 0
	var around: float = fposmod(_way.angle_of(_camera.position), TAU) * _way.get_radius()
	var along: float = _way.get_along(_camera.position)
	for out: int in range(250, 2001, 250):
		for side: int in range(-out, out + 1, 250):
			all += 1
			var a: float = around + ahead.x * out + ahead.z * side
			var l: float = along + ahead.z * out + ahead.x * side
			good += int(_has_trees(a, l))
	return float(good) / float(all)


## Whether the cell shown at these metres round and along is one that has trees.
func _has_trees(around: float, along: float) -> bool:
	return Cover.cell_at(_way, around, along).x >= _way.trees.get_placer().top_lod
