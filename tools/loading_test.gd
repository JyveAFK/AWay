extends SceneTree
## Checks the loading screen: it holds the game until everything is made, its progress never goes back,
## and it puts back all it changed when it goes. Then the title page: Start opens the scene with the
## choices made there, and what is off is never made. Run: godot --headless --path . -s tools/loading_test.gd
## With a display (no --headless) the tree baking is included. Add "-- --shots" there to save pictures
## of it to user://loading.

const _LONGEST: int = 300000 # Milliseconds.

var _failed: bool = false


func _init() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


func _shoot(called: String) -> void:
	if OS.get_cmdline_user_args().has("--shots") and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://loading/%s.png" % called)


func _count_hidden(scene: Node) -> int:
	var hidden: int = 0
	for thing: Node in scene.find_children("*", "GeometryInstance3D", true, false):
		hidden += 1 if thing.layers == 0 else 0
	return hidden


## Presses Start on the title page, with clouds and trees both on or both off.
func _test_title(on: bool) -> void:
	WayOptions.last_start.clear() # Or it remembers the time before.
	var title: Control = load("res://demo/title.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await process_frame
	_check(title.get_node("%Name").text == "The Way" and title.get_node("%Seed").value == 1.0, "the title page shows the name and the seed")
	await _shoot("title")
	title.get_node("%Seed").get_line_edit().text = "7" # Typed, without pressing Enter.
	_check(title.get_node("%Size").item_count == 4 and title.get_node("%Size").selected == 0, "it offers four sizes, and starts at the one in the settings")
	if on:
		title.get_node("%Size").select(3)
	title.get_node("%Clouds").button_pressed = on
	title.get_node("%Trees").button_pressed = on
	title.get_node("%EndCap").button_pressed = on
	title.start()
	var began: int = Time.get_ticks_msec()
	var texts: Array[String] = []
	var loading: WayLoadingScreen = root.get_child(-1)
	_check(loading.standby, "Start puts the loading screen up at once")
	while is_instance_valid(loading) and Time.get_ticks_msec() - began < _LONGEST:
		var doing: String = loading._label.text.get_slice("   ", 0)
		if not texts.has(doing):
			texts.append(doing)
		await process_frame
	print("   %.1f s: %s" % [(Time.get_ticks_msec() - began) / 1000.0, ", ".join(texts)])
	_check(not is_instance_valid(title) and current_scene != null and current_scene.name == "Demo" and not paused, "the main scene has taken over")
	var way: WayWorld = current_scene.get_node("Way")
	_check(way.settings.seed == 7 and load("res://demo/way_settings.tres").seed == 1, "it has the seed that was typed, and the settings file is left alone")
	var width: float = 90000.0 if on else 10000.0
	var camera: Camera3D = current_scene.get_node("FlyCamera")
	_check(way.settings.width == width and is_equal_approx(way.get_radius(), width * 0.5) and load("res://demo/way_settings.tres").width == 10000.0, "it is %.0f km across" % (width / 1000.0))
	_check(absf(way.get_radius() - way.radius_of(camera.global_position) - 1300.0) < 1.0 and camera.global_position.length() < 9000.0, "the camera starts 1300 m up, near the scene's origin")
	_check(camera.far > way.get_view_distance(), "it sees to the end of the view")
	var clouds: WayClouds = way.get_node("Clouds")
	_check((clouds._sheet != null) == on and (way.trees.get_placer() != null) == on, "clouds and trees are %s" % ("made" if on else "never made"))
	_check(way.end_cap == on and way.get_node("EndCap").get_child_count() > 0 == on, "the end cap is %s" % ("there" if on else "left out"))
	_check(texts.has("Gathering the clouds") == on and (on or not texts.has("Preparing the trees")), "the progress only names what is made")
	await _shoot("title_on" if on else "title_off")
	if not on:
		clouds.enabled = true
		for i: int in 3:
			await process_frame
		_check(clouds._sheet != null and clouds._sheet.visible, "clouds can still be turned on later")
	current_scene.free()


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute("user://loading")
	var scene: Node = load("res://demo/demo.tscn").instantiate()
	var way: WayWorld = scene.get_node("Way")
	var towns: WayTowns = way.get_node("Towns")
	var camera: Camera3D = scene.get_node("FlyCamera")
	var loading: WayLoadingScreen = scene.get_node("Loading")
	var fps: int = way.target_fps
	var modes: Array[int] = []
	for node: Node in [way] + way.get_children():
		modes.append(node.process_mode)
	var start: Vector3 = camera.position
	var ended: Array[bool] = [false]
	loading.finished.connect(func() -> void: ended[0] = true)
	var began: int = Time.get_ticks_msec()
	root.add_child(scene)
	_check(paused, "the game is paused while loading")
	_check(root.disable_3d, "3D is off while building")

	var last: float = 0.0
	var back: bool = false
	var steps: int = 0 # Different values the bar has had.
	var texts: Array[String] = []
	while not ended[0] and Time.get_ticks_msec() - began < _LONGEST:
		await process_frame
		if ended[0]:
			break
		var now: float = loading.get_progress()
		back = back or now < last
		steps += 1 if now > last else 0
		last = now
		var doing: String = loading._label.text.get_slice("   ", 0)
		if doing != "" and not texts.has(doing):
			texts.append(doing)
			print("   %5.1f s  %s" % [(Time.get_ticks_msec() - began) / 1000.0, loading._label.text])
			for i: int in 6: # The bar catches up.
				await process_frame
			await _shoot("%d" % texts.size())
	print("   %5.1f s  finished" % ((Time.get_ticks_msec() - began) / 1000.0))
	_check(ended[0], "it finishes")
	_check(not back and steps > 10 and last > 0.99, "progress only goes up (%d steps), to %.0f%%" % [steps, last * 100.0])
	_check(texts.has("Shaping the landscape") and texts.has("Gathering the clouds"), "it says what is being made")
	_check(way.trees.is_ready and not way.is_loading() and not towns.is_loading(), "everything is made by then (%d cells, %d buildings)" % [way.get_cell_count(), towns.get_building_count()])
	_check(camera.position == start, "the camera has not moved")
	_check(not paused and not root.disable_3d and way.target_fps == fps, "the game goes on as it was set")
	var same: bool = true
	var nodes: Array[Node] = [way]
	nodes.append_array(way.get_children().slice(0, modes.size() - 1))
	for i: int in modes.size():
		same = same and nodes[i].process_mode == modes[i]
	_check(same, "process modes are put back")
	_check(_count_hidden(scene) == 0 and way.get_node("Clouds").visible, "everything hidden while painting is back")
	await _shoot("fading")
	var frames: int = 0
	while is_instance_valid(loading) and frames < 2000:
		await process_frame
		frames += 1
	_check(not is_instance_valid(loading), "it removes itself")
	await _shoot("after")
	scene.free()

	# Taken away halfway through, it must not leave the game paused.
	scene = load("res://demo/demo.tscn").instantiate()
	scene.get_node("Way/Sound").free() # It complains when it goes before its sounds are made.
	root.add_child(scene)
	for i: int in 3:
		await process_frame
	scene.get_node("Loading").free()
	_check(not paused and not root.disable_3d, "taken away early, the game goes on")
	scene.free()

	# With no camera there is nothing to wait for (this gives a warning).
	scene = load("res://demo/demo.tscn").instantiate()
	scene.get_node("Way/Sound").free() # It complains when it goes before its sounds are made.
	scene.get_node("Loading").fade_time = 0.0
	scene.get_node("FlyCamera").current = false
	root.add_child(scene)
	scene.get_node("FlyCamera").clear_current(false)
	for i: int in 3:
		await process_frame
	_check(not paused and not scene.has_node("Loading"), "with no camera it does not wait for ever")
	scene.free()

	await _test_title(true)
	await _test_title(false)
	print("LOADING TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
