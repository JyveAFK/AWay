extends SceneTree
## Checks the web build's settings (title.gd): off by themselves on the desktop, and with On what they start with, that what a player
## chose wins and nothing else is saved, sounds that are only made once wanted, and the light. Run: godot --headless --path . -s tools/web_build_test.gd
## With a display and --rendering-method gl_compatibility it also checks that every shader is prepared behind the loading screen.

const _FILE: String = "user://web_build_test.cfg"
const _LONGEST: int = 300000 # Milliseconds.

var _failed: bool = false


func _init() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


func _open_title(web_build: int) -> Control:
	var title: Control = load("res://demo/title.tscn").instantiate()
	title.web_build = web_build
	root.add_child(title)
	current_scene = title
	return title


func _run() -> void:
	await process_frame
	var title: Control = _open_title(0)
	_check(WayOptions.starting.is_empty() and not WayOptions.match_desktop_light and not WayTimings.is_on(), "Auto does nothing on the desktop")
	_check(WayOptions.read(&"sound") and WayOptions.read(&"detail") == WayOptions.Detail.MEDIUM and root.scaling_3d_scale == 1.0, "the options are as ever")
	var edges: Viewport.MSAA = root.msaa_3d
	title.free()
	title = _open_title(1)
	_check(not WayOptions.read(&"sound") and WayOptions.read(&"cloud_quality") == WayClouds.Quality.LOW and WayOptions.read(&"detail") == WayOptions.Detail.LOW, "On starts with sound off and lighter settings")
	_check(is_equal_approx(root.scaling_3d_scale, 0.8) and root.msaa_3d == Viewport.MSAA_DISABLED, "and draws less")
	WayOptions.choose(&"cloud_quality", WayClouds.Quality.HIGH)
	WayOptions.choose(&"smooth_edges", true)
	WayOptions.apply_to_window(root)
	_check(WayOptions.read(&"cloud_quality") == WayClouds.Quality.HIGH and root.msaa_3d == edges, "what a player picks wins")
	WayOptions.save(_FILE)
	var file: ConfigFile = ConfigFile.new()
	file.load(_FILE)
	_check(file.get_section_keys("options").size() == 2, "and only that is saved")
	DirAccess.remove_absolute(_FILE)

	title.start()
	var began: int = Time.get_ticks_msec()
	var most: int = 0
	while (current_scene == null or current_scene.name != "Demo" or paused) and Time.get_ticks_msec() - began < _LONGEST:
		await process_frame
		var loading: WayLoadingScreen = root.get_node_or_null("Loading")
		if loading != null:
			most = maxi(most, loading._stand_ins.size())
	var way: WayWorld = current_scene.get_node("Way")
	_check(way.trees.is_ready and not way.is_loading(), "the Way opens")
	_check(way.match_desktop_light and way.ground_material.get_shader_parameter("match_desktop"), "with the desktop's light")
	_check(way.get_node("Clouds").quality == WayClouds.Quality.HIGH, "and the clouds that were picked")
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_check(most > 10, "the loading screen drew one of everything (%d)" % most)
	else:
		_check(most == 0, "nothing extra is drawn while loading in this renderer")
	var left: int = 0
	for thing: Node in current_scene.get_node("FlyCamera").get_children():
		left += 1 if thing is GeometryInstance3D else 0
	_check(left == 0, "and left nothing behind")
	var sound: WaySound = way.sound
	for i: int in 10:
		await process_frame
	_check(not sound.enabled and sound._wind.stream == null and sound._tasks.is_empty(), "no sounds are made while they are off")
	sound.enabled = true
	while sound._hum.stream == null and Time.get_ticks_msec() - began < _LONGEST:
		await process_frame
	while not sound._tasks.is_empty() and Time.get_ticks_msec() - began < _LONGEST:
		await process_frame
	_check(sound._wind.playing and sound._hum.playing and sound._water.playing, "switched on, they are made and play")
	current_scene.free()
	print("WEB BUILD TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
