extends SceneTree
## Checks the About page: opening and closing it on the title page and in the Escape menu, that every license is on it, scrolling
## with keys, a gamepad, the mouse and a finger, and that it fits the window.
## Run: godot --headless --path . -s tools/about_test.gd
## With a display (no --headless), add "-- --shots" to save pictures to user://about.

const _SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(720, 1280), Vector2i(640, 360)]

var _failed: bool = false


func _init() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


func _wait(frames: int) -> void:
	for i: int in frames:
		await process_frame


func _shoot(called: String) -> void:
	if OS.get_cmdline_user_args().has("--shots") and DisplayServer.get_name() != "headless":
		await _wait(5)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://about/%s.png" % called)


func _send(key: Key, down: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	await _wait(2)


func _send_pad(button: JoyButton, down: bool) -> void:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)
	await _wait(2)


func _send_mouse(button: MouseButton, at: Vector2, down: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.global_position = at
	event.pressed = down
	Input.parse_input_event(event)
	await _wait(2)


func _finish_writing(page: WayAboutPage) -> void:
	while not page._waiting.is_empty():
		await process_frame
	await _wait(2)


func _read(page: WayAboutPage) -> String:
	var all: PackedStringArray = []
	for child: Node in page._text.get_children():
		if child is Label:
			all.append(child.text)
	return "\n".join(all)


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute("user://about")
	_check(WayAboutPage.LICENSE.strip_edges() == FileAccess.get_file_as_string("res://LICENSE").strip_edges(), "the page has the text of LICENSE")
	root.size = _SIZES[0]
	change_scene_to_file("res://demo/title.tscn")
	await _wait(3)
	var title: Control = current_scene
	await _shoot("title")
	var page: WayAboutPage = title._about
	title.get_node("%About").pressed.emit()
	await _finish_writing(page)
	_check(page.visible and not title.get_node("Middle").visible, "About opens the page in place of the title")
	_check(_read(page).contains("Andrea Calabró") and _read(page).contains("JyveAFK"), "it starts with the Way's license and the logo's credit")
	_check(root.gui_get_focus_owner() == page._back, "Back has the focus")

	await _send(KEY_RIGHT, true)
	await _send(KEY_RIGHT, false)
	_check(root.gui_get_focus_owner() == page._tabs[0], "right goes on to the first tab")
	await _send(KEY_RIGHT, true)
	await _send(KEY_RIGHT, false)
	await _send(KEY_ENTER, true)
	await _send(KEY_ENTER, false)
	await _finish_writing(page)
	_check(_read(page).contains(Engine.get_license_text().strip_edges()), "Godot's license, picked with the keys")

	page._tabs[2].button_pressed = true
	page._tabs[2].pressed.emit()
	var began: int = Time.get_ticks_usec()
	var longest: int = 0
	while not page._waiting.is_empty():
		var frame: int = Time.get_ticks_usec()
		await process_frame
		longest = maxi(longest, Time.get_ticks_usec() - frame)
	await _wait(2)
	print("written in %.0f ms, longest frame %.0f ms" % [(Time.get_ticks_usec() - began) / 1000.0, longest / 1000.0])
	var said: String = _read(page)
	var missing: int = 0
	for part: Dictionary in Engine.get_copyright_info():
		for files: Dictionary in part["parts"]:
			for who: String in files["copyright"]:
				missing += int(not said.contains(who))
			missing += int(not said.contains(files["license"]))
		missing += int(not said.contains(part["name"]))
	_check(missing == 0, "all %d parts of Godot, with owners and licenses" % Engine.get_copyright_info().size())
	var held: Control = root.gui_get_focus_owner()
	await _send(KEY_DOWN, true)
	await _wait(20)
	await _send(KEY_DOWN, false)
	var down_to: int = page._scroll.scroll_vertical
	_check(down_to > 0 and root.gui_get_focus_owner() == held, "down scrolls (%d) and keeps the focus" % down_to)
	await _send(KEY_PAGEDOWN, true)
	await _send(KEY_PAGEDOWN, false)
	_check(page._scroll.scroll_vertical > down_to + 100, "a page down")
	down_to = page._scroll.scroll_vertical
	await _send_pad(JOY_BUTTON_DPAD_DOWN, true)
	await _wait(20)
	await _send_pad(JOY_BUTTON_DPAD_DOWN, false)
	_check(page._scroll.scroll_vertical > down_to, "the D-pad scrolls")

	down_to = page._scroll.scroll_vertical
	var at: Vector2 = page._scroll.get_global_rect().get_center()
	await _send_mouse(MOUSE_BUTTON_WHEEL_DOWN, at, true)
	await _send_mouse(MOUSE_BUTTON_WHEEL_DOWN, at, false)
	_check(page._scroll.scroll_vertical > down_to, "the mouse wheel scrolls")
	down_to = page._scroll.scroll_vertical
	Input.emulate_touch_from_mouse = true # Godot then takes it for a touch screen.
	await _send_mouse(MOUSE_BUTTON_LEFT, at, true)
	for i: int in 10:
		var motion: InputEventMouseMotion = InputEventMouseMotion.new()
		motion.relative = Vector2(0.0, -15.0)
		motion.position = at + motion.relative * (i + 1)
		motion.global_position = motion.position
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(motion)
		await process_frame
	await _send_mouse(MOUSE_BUTTON_LEFT, at + Vector2(0.0, -150.0), false)
	Input.emulate_touch_from_mouse = false
	_check(page._scroll.scroll_vertical > down_to + 50, "so does dragging with a finger")

	at = page._tabs[3].get_global_rect().get_center()
	await _send_mouse(MOUSE_BUTTON_LEFT, at, true)
	await _send_mouse(MOUSE_BUTTON_LEFT, at, false)
	_check(page._tabs[3].button_pressed, "a click picks a tab")
	await _finish_writing(page)
	_check(page._scroll.scroll_vertical == 0, "another tab starts at the top")
	said = _read(page)
	missing = 0
	for text: String in Engine.get_license_info().values():
		missing += int(not said.contains(text.strip_edges()))
	_check(missing == 0, "all %d license texts" % Engine.get_license_info().size())

	for window: Vector2i in _SIZES:
		root.size = window
		await _wait(4)
		_check(Rect2(Vector2.ZERO, window).encloses(page.get_global_rect()), "fits %s: %s" % [window, page.get_global_rect()])
		for i: int in page._tabs.size():
			page._tabs[i].button_pressed = true
			page._tabs[i].pressed.emit()
			await _finish_writing(page)
			await _shoot("%dx%d_%d" % [window.x, window.y, i])
	await _send_pad(JOY_BUTTON_B, true)
	await _send_pad(JOY_BUTTON_B, false)
	_check(not page.visible and title.get_node("Middle").visible and root.gui_get_focus_owner() == title.get_node("%About"), "B on a gamepad goes back")
	await _shoot("title_small")

	var menu: Node = load("res://demo/game_menu.gd").new()
	var way: WayWorld = WayWorld.new() # Not in the tree: the menu only asks it for its parts.
	menu.way = way
	root.size = _SIZES[0]
	root.add_child(menu)
	menu.open()
	await _shoot("menu")
	menu._open_about()
	await _finish_writing(menu._about)
	_check(paused and menu._about.visible and not menu._card.visible and not _read(menu._about).is_empty(), "it opens from the Escape menu while paused")
	await _send(KEY_ESCAPE, true)
	await _send(KEY_ESCAPE, false)
	_check(menu.is_open() and menu._card.visible and not menu._about.visible, "Escape goes back to the menu")
	await _send(KEY_ESCAPE, true)
	await _send(KEY_ESCAPE, false)
	_check(not menu.is_open() and not paused, "and again goes on")
	menu.queue_free()
	way.free()
	print("FAILED" if _failed else "All good")
	quit(1 if _failed else 0)
