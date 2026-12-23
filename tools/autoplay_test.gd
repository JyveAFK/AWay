extends SceneTree
## Checks the flight that starts by itself (demo/autoplay.gd): it waits, swoops down and follows the land
## smoothly, clear of the ground, the water, trees and buildings, and only moving yourself ends it.
## Run: godot --headless --path . -s tools/autoplay_test.gd   Add "-- --width=90" for another size.

const _DELTA: float = 1.0 / 60.0

var _failed: bool = false
var _scene: Node
var _way: WayWorld
var _camera: Camera3D
var _auto: Node


func _init() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


## Opens the demo with the land left out, so that only the flight is tested, and the title page's choices.
func _open(land_seed: int, width: float) -> void:
	_scene = load("res://demo/demo.tscn").instantiate()
	_scene.get_node("Loading").free()
	_way = _scene.get_node("Way")
	for child: Node in _way.get_children():
		if not child is WayCity: # The city is what the tallest things are measured against last.
			child.free()
	_way.settings = _way.settings.duplicate()
	_way.settings.seed = land_seed
	_camera = _scene.get_node("FlyCamera")
	_camera.position.y -= width * 0.5 - _way.settings.radius()
	_way.settings.width = width
	_auto = _scene.get_node("Autoplay")
	root.add_child(_scene)
	_auto.set_process(false) # Stepped by hand.
	_camera.set_process(false)


func _altitude() -> float:
	return _way.get_radius() - _way.radius_of(_camera.global_position) - _way.get_surface_height(_camera.global_position)


## Ten minutes of flight.
func _test_path(land_seed: int, width: float) -> void:
	_open(land_seed, width)
	await process_frame
	var start_height: float = _altitude()
	var began: int = Time.get_ticks_usec()
	_auto.start()
	_auto.set_process(false) # Still stepped by hand.
	print("seed %d, %.0f km: %.0f m up, the way down takes %.0f s, first frame's work %.1f ms" % [land_seed, width / 1000.0, start_height, _auto._swoop_time, (Time.get_ticks_usec() - began) / 1000.0])
	var lowest: float = INF
	var total: float = 0.0
	var highest: float = 0.0
	var count: int = 0
	var push: float = 0.0
	var steepest: float = 0.0
	var spin: float = 0.0
	var slowest: int = 0
	var tilt: float = 0.0
	var before: float = _way.get_radius() - _way.radius_of(_camera.global_position)
	var rise: float = 0.0
	for i: int in 36000:
		var facing: Quaternion = _camera.global_basis.get_rotation_quaternion()
		began = Time.get_ticks_usec()
		_auto.step(_DELTA)
		slowest = maxi(slowest, Time.get_ticks_usec() - began)
		if i % 600 == 0: # The world moves back as you go.
			await process_frame
		var h: float = _auto._height_at(_auto._time, _auto._along) # In doubles, unlike the camera's place.
		var rise_now: float = (h - before) / _DELTA
		before = h
		if i > 1:
			push = maxf(push, absf(rise_now - rise) / _DELTA)
		rise = rise_now
		steepest = maxf(steepest, absf(rise_now))
		spin = maxf(spin, facing.angle_to(_camera.global_basis.get_rotation_quaternion()) / _DELTA)
		tilt = maxf(tilt, absf(_camera.global_basis.x.dot(_way.up_at(_camera.global_position))))
		var up: float = _altitude()
		lowest = minf(lowest, up)
		if _auto._time > _auto._swoop_time:
			total += up
			highest = maxf(highest, up)
			count += 1
	print("   above the ground: lowest %.1f m, average %.0f m, highest %.0f m. %.0f km flown, origin at %.0f km" % [lowest, total / count, highest, _way.get_along(_camera.global_position) / 1000.0, _way.get_origin() / 1000.0])
	print("   fastest climb or drop %.0f m/s, hardest push %.1f m/s², fastest turn of the view %.1f degrees a second, slowest frame %.2f ms" % [steepest, push, rad_to_deg(spin), slowest / 1000.0])
	_check(lowest > _auto.height - 3.0, "it stays %.0f m above the ground and the water, give or take 3" % _auto.height)
	_check(push < 30.0 and rad_to_deg(spin) < 20.0 and tilt < 0.01, "it is smooth, and level")
	_check(_camera.global_basis.z.z < -0.7, "it faces down the Way")
	_scene.free()


## The tallest building in any town, and the tallest tree, against the height it flies at.
func _test_clearance() -> void:
	var tallest: float = 0.0
	for kind: int in WayTownPlan.Kind.values():
		for mesh: Mesh in WayPlaceholders.make(kind):
			tallest = maxf(tallest, mesh.get_aabb().end.y * (WayTownPlan.MOST_STRETCH if kind == WayTownPlan.Kind.BLOCK else 1.0))
	_open(1, 10000.0)
	_check(tallest + 5.0 < _auto.height, "the tallest building is %.1f m, and it flies at %.0f m" % [tallest, _auto.height])
	_scene.free()


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _mouse(by: float) -> InputEventMouseMotion:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.relative = Vector2(by, 0.0)
	return event


func _key(down: bool, key: Key = KEY_W) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.pressed = down
	return event


func _button(which: JoyButton, down: bool = true) -> InputEventJoypadButton:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = which
	event.pressed = down
	return event


func _axis(which: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = which
	event.axis_value = value
	return event


## Looking about turns the view, not the flight, and it goes back by itself.
func _test_looking() -> void:
	_send(_axis(JOY_AXIS_RIGHT_X, 1.0))
	await create_timer(0.6).timeout
	var side: Vector3 = -_camera.global_basis.z
	var up: Vector3 = _way.up_at(_camera.global_position)
	_check(_auto.is_flying() and side.z < 0.7, "the right stick looks to the side, and it flies on")
	_check(side.dot(Vector3.BACK.cross(up)) > 0.3, "to the right")
	_check(absf(_camera.global_basis.x.dot(up)) < 0.02, "with the view level")
	_send(_axis(JOY_AXIS_RIGHT_X, 0.0))
	_send(_axis(JOY_AXIS_RIGHT_Y, 1.0))
	await create_timer(1.5).timeout
	_check(_auto.is_flying() and _camera.global_basis.y.dot(up) > 0.0, "looking all the way down does not turn it over")
	_send(_axis(JOY_AXIS_RIGHT_Y, 0.0))
	await create_timer(5.0).timeout
	_check(_camera.global_basis.z.z < -0.85, "let go, the view goes back ahead")


func _wait_frames(count: int) -> void:
	for i: int in count:
		await process_frame


## Real frames and real input.
func _test_input() -> void:
	_open(1, 10000.0)
	_auto.wait = 0.5
	_auto.set_process(true)
	_camera.set_process(true)
	var start: Vector3 = _camera.global_position
	while _way.is_loading():
		await process_frame
	_check(not _auto.is_flying() and _camera.global_position.distance_to(start) < 0.1, "it does not set off before the land is there")
	await create_timer(0.3).timeout
	_send(_mouse(50.0))
	await create_timer(0.3).timeout
	_check(_auto.phase == _auto.Phase.WAITING, "moving the mouse while it waits makes it wait again")
	await create_timer(0.5).timeout
	_check(_auto.is_flying(), "then it sets off")
	await create_timer(2.0).timeout
	_check(_camera.global_position.z > start.z + 50.0, "and flies: %.0f m so far" % (_camera.global_position.z - start.z))
	_send(_mouse(2.0))
	_send(_key(false))
	_check(_auto.is_flying(), "a knock on the desk, or letting go of a key, does not end it")
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	for event: InputEvent in [_mouse(200.0), click, _key(true, KEY_K), _key(false, KEY_K), _key(true, KEY_G), _key(false, KEY_G), _button(JOY_BUTTON_A), _axis(JOY_AXIS_RIGHT_X, 0.1)]:
		_send(event)
		await _wait_frames(3)
	_check(_auto.is_flying(), "nor do the mouse, a click, or buttons that are not for moving")
	await _test_looking()
	_send(_key(true))
	_check(not _auto.is_flying(), "a movement key ends it")
	var before: Vector3 = _camera.global_position
	await create_timer(0.3).timeout
	_check(_camera.global_position.distance_to(before) > 20.0, "and that same key flies the camera")
	_send(_key(false))
	await create_timer(1.0).timeout
	_check(not _auto.is_flying(), "it does not start again")
	for way_out: String in ["the left stick", "a trigger", "the D-pad", "the onscreen stick", "walking", "the glider"]:
		_camera.set_gliding(false)
		_auto.start()
		await _wait_frames(3)
		match way_out:
			"the left stick": _send(_axis(JOY_AXIS_LEFT_Y, -1.0))
			"a trigger": _send(_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0))
			"the D-pad": _send(_button(JOY_BUTTON_DPAD_UP))
			"the onscreen stick": WayControls.touch_move = Vector2(0.0, 0.5)
			"walking": _send(_key(true, KEY_F))
			"the glider": _send(_key(true, KEY_L))
		await _wait_frames(2)
		_check(not _auto.is_flying() and _camera.autopilot == null, "%s ends it" % way_out)
		for axis: JoyAxis in [JOY_AXIS_LEFT_Y, JOY_AXIS_TRIGGER_RIGHT]:
			_send(_axis(axis, 0.0))
		_send(_button(JOY_BUTTON_DPAD_UP, false))
		WayControls.release_touch()
		if _camera.is_walking():
			_camera.set_walking(false)
	_scene.free()

	# A movement key before it has started: someone is at the controls.
	_open(1, 10000.0)
	_auto.wait = 0.2
	_auto.set_process(true)
	_send(_key(true))
	_send(_key(false))
	while _way.is_loading():
		await process_frame
	await create_timer(0.5).timeout
	_check(_auto.phase == _auto.Phase.OFF, "a movement key while it waits means it never starts")
	_scene.free()

	_open(1, 10000.0)
	_auto.wait = 0.0
	_auto.enabled = false
	_auto.set_process(true)
	while _way.is_loading():
		await process_frame
	await _wait_frames(5)
	_check(not _auto.is_flying(), "switched off, it never starts")
	_scene.free()


func _run() -> void:
	await process_frame
	var width: float = 10000.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--width="):
			width = float(a.trim_prefix("--width=")) * 1000.0
	_test_clearance()
	for land_seed: int in [1, 7, 42]:
		await _test_path(land_seed, width)
	await _test_input()
	print("AUTOPLAY TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
