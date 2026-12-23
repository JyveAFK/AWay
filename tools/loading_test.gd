extends SceneTree
## Checks the loading screen: it holds the game until everything is made, its progress never goes back,
## and it puts back all it changed when it goes. Run: godot --headless --path . -s tools/loading_test.gd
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
	print("LOADING TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
