extends SceneTree
## Checks the onscreen controls and gamepads, with made-up touches and sticks: when the controls show, moving, looking
## and going up and down with several fingers at once, each button, and the menu.
## Run: godot --headless --path . -s tools/controls_test.gd

var _failed: bool = false
var _scene: Node
var _way: WayWorld
var _camera: Camera3D
var _touch: Control
var _menu: CanvasLayer


func _init() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _finger(index: int, at: Vector2, down: bool) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = down
	_send(event)


func _drag(index: int, from: Vector2, to: Vector2) -> void:
	var event: InputEventScreenDrag = InputEventScreenDrag.new()
	event.index = index
	event.position = to
	event.relative = to - from
	_send(event)


func _key(key: Key) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		_send(event)


func _button(which: JoyButton, down: bool) -> void:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = which
	event.pressed = down
	_send(event)


func _axis(which: JoyAxis, value: float) -> void:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = which
	event.axis_value = value
	_send(event)


func _wait_frames(count: int) -> void:
	for i: int in count:
		await process_frame


func _tap(button: StringName) -> void:
	var buttons: Dictionary[StringName, Vector2] = _touch._get_buttons()
	_check(buttons.has(button), "there is a button %s" % button)
	if not buttons.has(button):
		return
	_finger(5, buttons[button], true)
	await _wait_frames(2)
	_finger(5, buttons[button], false)
	await _wait_frames(2)


## How far the camera goes in half a second, in its own directions.
func _moved() -> Vector3:
	var from: Vector3 = _camera.global_position
	var facing: Basis = _camera.global_basis
	await create_timer(0.5).timeout
	return (_camera.global_position - from) * facing


func _test_touch() -> void:
	var short: float = minf(_touch.size.x, _touch.size.y)
	var left: Vector2 = Vector2(_touch.size.x * 0.2, _touch.size.y * 0.6)
	var right: Vector2 = Vector2(_touch.size.x * 0.65, _touch.size.y * 0.5)
	_check(not _touch.visible, "on a computer they do not show")
	_finger(0, left, true)
	await _wait_frames(2)
	_check(_touch.visible and WayControls.move() == Vector2.ZERO, "touching the screen brings them up, and that touch does nothing else")
	_finger(0, left, false)

	_finger(0, left, true)
	_drag(0, left, left + Vector2(0.0, -short * 0.3))
	_check(WayControls.move().is_equal_approx(Vector2(0.0, 1.0)), "the stick pushed all the way up is full ahead")
	var by: Vector3 = await _moved()
	_check(by.z < -80.0 and absf(by.x) < 5.0, "and flies ahead: %.0f m" % -by.z)
	_drag(0, left, left + Vector2(short * _touch.stick_size * 0.5, 0.0))
	_check(WayControls.move().x > 0.3 and WayControls.move().x < 0.6, "half way is slower: %.2f" % WayControls.move().x)

	var facing: Vector3 = -_camera.global_basis.z
	var aside: Vector3 = _camera.global_basis.x
	_finger(1, right, true)
	_drag(1, right, right + Vector2(short * 0.2, 0.0))
	var turned: float = rad_to_deg(facing.angle_to(-_camera.global_basis.z))
	_check(turned > 15.0 and turned < 25.0 and aside.dot(-_camera.global_basis.z) > 0.0, "meanwhile a second finger looks to the right: %.0f degrees" % turned)
	_check(_camera.is_looking_about() and not _camera.is_looking(), "without taking hold of the mouse")
	_finger(1, right, false)
	_finger(0, left, false)
	_check(WayControls.move() == Vector2.ZERO and not _camera.is_looking_about(), "let go, it stops")

	for button: StringName in [&"Up", &"Down"]:
		_finger(2, _touch._get_buttons()[button], true)
		by = await _moved()
		_check(by.y * (1.0 if button == &"Up" else -1.0) > 80.0, "%s goes %.0f m" % [button, by.y])
		_finger(2, Vector2.ZERO, false)
	await _tap(&"Fast")
	_check(WayControls.is_fast(), "Fast stays on")
	await _tap(&"Fast")
	_check(not WayControls.is_fast(), "until you tap it again")
	await _tap(&"Fast")

	await _tap(&"Walk")
	_check(_camera.is_walking() and not WayControls.is_fast(), "Walk walks, and not at a run")
	_finger(2, _touch._get_buttons()[&"Jump"], true)
	_check(WayControls.is_jumping(), "Jump jumps")
	_finger(2, Vector2.ZERO, false)
	_check(not WayControls.is_jumping(), "once")
	await _tap(&"Fly")
	_check(not _camera.is_walking(), "Fly flies again")
	await _tap(&"Glide")
	_check(_camera.is_gliding(), "Glide glides")
	_finger(0, left, true)
	_drag(0, left, left + Vector2(short * 0.3, 0.0))
	await create_timer(0.5).timeout
	_check(_scene.get_node("Glider").bank > 0.2, "the stick to the right banks to the right")
	await _tap(&"Menu")
	_check(_menu.is_open() and paused and not _touch.visible, "Menu opens the menu, with the controls out of the way")
	_finger(0, left, false)
	_menu.resume()
	await _wait_frames(2)
	_check(_touch.visible and WayControls.move() == Vector2.ZERO, "back from it, they show, and nothing is stuck")
	await _tap(&"Fly")
	_check(not _camera.is_gliding(), "Fly lets go of the glider")


func _test_gamepad() -> void:
	_axis(JOY_AXIS_LEFT_X, 0.1)
	await _wait_frames(2)
	_check(_touch.visible and WayControls.move() == Vector2.ZERO, "a stick that does not quite rest in its middle does nothing")
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_LEFT_Y, -1.0)
	var by: Vector3 = await _moved()
	_check(by.z < -80.0 and not _touch.visible, "the left stick flies ahead, and puts the onscreen controls away")
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	by = await _moved()
	_check(by.y < -80.0, "the left trigger goes down")
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_button(JOY_BUTTON_RIGHT_SHOULDER, true)
	_check(WayControls.is_fast(), "the right shoulder button goes fast")
	_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	var aside: Vector3 = _camera.global_basis.x
	_axis(JOY_AXIS_RIGHT_X, 1.0)
	await create_timer(0.3).timeout
	_check(aside.dot(-_camera.global_basis.z) > 0.2, "the right stick looks to the right")
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	for step: Array in [[JOY_BUTTON_Y, true, false], [JOY_BUTTON_Y, false, false], [JOY_BUTTON_X, false, true], [JOY_BUTTON_Y, false, false]]:
		_button(step[0], true)
		_button(step[0], false)
		await _wait_frames(2)
		_check(_camera.is_walking() == step[1] and _camera.is_gliding() == step[2], "%s: %s" % ["Y" if step[0] == JOY_BUTTON_Y else "X", "walking" if step[1] else "gliding" if step[2] else "flying"])

	_button(JOY_BUTTON_BACK, true)
	_button(JOY_BUTTON_BACK, false)
	_check(not WayGateCompass.open, "Back brings up no compass where there are no gates")

	_button(JOY_BUTTON_START, true)
	_button(JOY_BUTTON_START, false)
	await _wait_frames(2)
	_check(_menu.is_open(), "Start opens the menu")
	_button(JOY_BUTTON_DPAD_DOWN, true)
	_button(JOY_BUTTON_DPAD_DOWN, false)
	await _wait_frames(2)
	_button(JOY_BUTTON_A, true)
	_button(JOY_BUTTON_A, false)
	await _wait_frames(2)
	_check(_menu._options.visible, "the D-pad and A get to the options")
	_button(JOY_BUTTON_B, true)
	_button(JOY_BUTTON_B, false)
	await _wait_frames(2)
	_check(_menu.is_open() and not _menu._options.visible, "B goes back to the menu")
	_button(JOY_BUTTON_B, true)
	_button(JOY_BUTTON_B, false)
	await _wait_frames(2)
	_check(not _menu.is_open() and not paused, "and B again goes on")


func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720) # Without a display it is tiny.
	_scene = load("res://demo/demo.tscn").instantiate()
	_scene.get_node("Loading").free()
	_scene.get_node("Autoplay").free()
	_way = _scene.get_node("Way")
	for child: Node in _way.get_children(): # Only the controls are tested.
		if not child is WayCity:
			child.free()
	_camera = _scene.get_node("FlyCamera")
	_touch = _scene.get_node("HUD/Touch")
	_menu = _scene.get_node("Menu")
	root.add_child(_scene)
	await _wait_frames(3)
	await _test_touch()
	await _test_gamepad()
	_key(KEY_TAB)
	await _wait_frames(2)
	_check(WayControls.device == WayControls.Device.KEYS and _camera.is_looking(), "and the keys still work")
	_touch.show_controls = _touch.Show.ALWAYS
	await _wait_frames(2)
	_check(_touch.visible, "set to always, they always show")
	_scene.free()
	print("CONTROLS TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
