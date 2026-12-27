extends SceneTree
## Checks the Escape menu and the options: pausing, going on, each option reaching what it is for, saving and
## reading them back, and going back to the title page, which remembers the last start.
## Run: godot --headless --path . -s tools/menu_test.gd
## Your own saved options are neither read nor changed. With a display (no --headless), add "-- --shots" to save
## pictures to user://menu.

const _LONGEST: int = 300000 # Milliseconds.
const _FILE: String = "user://menu_test.cfg"

var _failed: bool = false


func _init() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


func _shoot(called: String) -> void:
	if OS.get_cmdline_user_args().has("--shots") and DisplayServer.get_name() != "headless":
		for i: int in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://menu/%s.png" % called)


func _press(key: Key) -> void:
	for down: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event)
	await process_frame


func _pick(page: WayOptionsPage, option: String, which: int) -> void:
	var list: OptionButton = page.find_child(option, true, false)
	list.select(which)
	list.item_selected.emit(which)


## Presses Start and waits until the Way has taken over.
func _start(title: Control) -> Node:
	title.start()
	var began: int = Time.get_ticks_msec()
	while (current_scene == null or current_scene.name != "Demo" or paused) and Time.get_ticks_msec() - began < _LONGEST:
		await process_frame
		if current_scene != null and current_scene.has_node("Menu") and paused and not current_scene.get_node("Menu").is_open():
			current_scene.get_node("Menu").open()
			if current_scene.get_node("Menu").is_open():
				_check(false, "no menu while loading")
				break
	while root.has_node("Loading"): # Fading.
		await process_frame
	return current_scene


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute("user://menu")
	change_scene_to_file("res://demo/title.tscn")
	for i: int in 3:
		await process_frame
	var title: Control = current_scene
	await _shoot("title")
	title.get_node("%Options").pressed.emit()
	await process_frame
	var page: WayOptionsPage = title._options
	_check(page.find_child("cloud_height", true, false).value == 1000.0, "it starts with clouds at 1000 m")
	_check(page.visible and not title.get_node("Middle").visible, "Options opens the page in place of the title")
	_pick(page, "detail", WayOptions.Detail.LOW)
	await _shoot("title_options")
	await _press(KEY_ESCAPE)
	_check(not page.visible and title.get_node("Middle").visible, "Escape closes it")
	title.get_node("%Seed").get_line_edit().text = "7"
	title.get_node("%Trees").button_pressed = false

	var scene: Node = await _start(title)
	var way: WayWorld = scene.get_node("Way")
	var menu: Node = scene.get_node("Menu")
	var camera: Camera3D = scene.get_node("FlyCamera")
	var glider: Node = scene.get_node("Glider")
	var clouds: WayClouds = way.get_node("Clouds")
	var plain: Node = load("res://demo/demo.tscn").instantiate() # To compare with.
	_check(is_equal_approx(way.view_distance, plain.get_node("Way").view_distance * 0.65), "low detail sees less far")
	_check(glider.invert_pitch == plain.get_node("Glider").invert_pitch and way.sound.wind_db == plain.get_node("Way/Sound").wind_db,
		"what was not touched is as in the scene")

	camera.set_looking(true)
	await _press(KEY_ESCAPE)
	_check(menu.is_open() and paused and not camera.is_looking(), "Escape pauses, opens the menu and lets go of the mouse")
	await _shoot("menu")
	var at: Vector3 = camera.global_position
	for i: int in 20:
		await process_frame
	_check(camera.global_position == at, "nothing moves meanwhile")
	await _press(KEY_ESCAPE)
	_check(not menu.is_open() and not paused, "Escape again goes on")

	await _press(KEY_K) # Medium to high.
	await _press(KEY_ESCAPE)
	menu._open_options()
	page = menu._options
	_check(page.find_child("cloud_quality", true, false).selected == WayClouds.Quality.HIGH, "the page shows what K chose")
	_pick(page, "cloud_quality", WayClouds.Quality.LOW)
	page.find_child("cloud_height", true, false).value = 2500.0
	page.find_child("sound", true, false).button_pressed = false
	_check(not way.sound.enabled, "sound off")
	page.find_child("hum_volume", true, false).value = 0.5
	_check(not way.sound.enabled, "and moving a slider leaves it off")
	page.find_child("sound", true, false).button_pressed = true
	_check(way.sound.enabled, "sound on")
	page.find_child("master_volume", true, false).value = 0.5
	page.find_child("wind_volume", true, false).value = 0.5
	page.find_child("hum_volume", true, false).value = 0.0
	page.find_child("water_volume", true, false).value = 0.25
	page.find_child("render_scale", true, false).value = 0.5
	_pick(page, "glider_camera", 2)
	page.find_child("look_sensitivity", true, false).value = 2.0
	page.find_child("invert_pitch", true, false).button_pressed = true
	page.find_child("autoplay", true, false).button_pressed = false
	await _shoot("options")
	_check(clouds.quality == WayClouds.Quality.LOW, "cloud quality")
	_check(clouds.cloud_height == 2500.0 and absf(way.get_radius() - clouds.get_base_radius() - 2500.0) < 0.1, "cloud height")
	_check(is_equal_approx(AudioServer.get_bus_volume_linear(0), 0.5), "master volume")
	var was: WaySound = plain.get_node("Way/Sound")
	_check(absf(way.sound.wind_db - was.wind_db + 6.02) < 0.01 and way.sound.hum_db < -200.0 and absf(way.sound.water_db - was.water_db + 12.04) < 0.01, "wind, hum and water volumes")
	_check(root.scaling_3d_scale == 0.5, "render scale")
	_check(is_equal_approx(glider.view_distance, plain.get_node("Glider").view_distance * 1.6), "glider camera")
	_check(glider.invert_pitch and not scene.get_node("Autoplay").enabled, "invert pitch, and autoplay off")
	for i: int in 200: # Long enough for the sounds to follow.
		await process_frame
	_check(not is_nan(way.sound._hum.volume_db) and way.sound._hum.volume_db < -60.0, "no hum at 0%%: %.0f dB" % way.sound._hum.volume_db)
	await _press(KEY_ESCAPE)
	_check(menu.is_open() and not page.visible, "Escape goes from the options back to the menu")
	menu.resume()
	var facing: Vector3 = -camera.global_basis.z
	var turned: Array[float] = []
	for sensitivity: float in [1.0, 2.0]:
		camera.look_sensitivity = sensitivity
		camera._looking = true
		var motion: InputEventMouseMotion = InputEventMouseMotion.new()
		motion.relative = Vector2(40.0, 0.0)
		camera._unhandled_input(motion)
		turned.append(facing.angle_to(-camera.global_basis.z))
		facing = -camera.global_basis.z
	camera._looking = false
	_check(absf(turned[1] / turned[0] - 2.0) < 0.05, "twice the sensitivity turns twice as far")

	WayOptions.save_width(50000.0) # (To the player's own file it saves nothing here.)
	WayOptions.save_wheel_width(16000.0)
	WayOptions.save_world(WayOptions.World.RING)
	WayOptions.save(_FILE)
	var saved: Dictionary = WayOptions._chosen.duplicate()
	WayOptions.load_from("user://not_there.cfg")
	_check(WayOptions.read(&"master_volume") == 1.0 and not WayOptions.is_chosen(&"detail") and WayOptions.read_width() == 0.0 and WayOptions.read_world() == WayOptions.World.WAY, "no file: everything as in the scene")
	WayOptions.load_from(_FILE)
	_check(WayOptions._chosen == saved and saved.size() == 13, "saved and read back (%d options)" % saved.size())
	_check(WayOptions.read_width() == 50000.0 and WayOptions.read_wheel_width() == 16000.0 and WayOptions.read_world() == WayOptions.World.RING, "the size and the Ringworld too")
	var started: Dictionary = WayOptions.last_start.duplicate()
	WayOptions.last_start.clear() # As after closing the game.
	var fresh: Control = load("res://demo/title.tscn").instantiate()
	root.add_child(fresh)
	_check(fresh.get_node("%Size").selected == 2 and fresh.get_node("%Seed").value == 1.0, "the title page opens with the saved size")
	_check(fresh.get_node("%World").selected == 1 and not fresh.get_node("%SizeRow").visible, "and with the Ringworld")
	fresh.get_node("%World").select(2)
	fresh.get_node("%World").item_selected.emit(2)
	_check(fresh.get_node("%Size").selected == 2 and fresh.get_node("%Roof").visible and fresh.get_node("%Clouds").visible and fresh.get_node("%Trees").visible and not fresh.get_node("%EndCap").visible, "the wheel station shows its own saved size and choices")
	fresh.get_node("%World").select(0)
	fresh.get_node("%World").item_selected.emit(0)
	_check(WayOptions.read_world() == WayOptions.World.WAY and fresh.get_node("%SizeRow").visible, "picking the Way keeps that")
	fresh.get_node("%Size").select(3)
	fresh.get_node("%Size").item_selected.emit(3)
	_check(WayOptions.read_width() == 90000.0, "picking a size keeps it")
	fresh.free()
	WayOptions.last_start.assign(started)
	var broken: ConfigFile = ConfigFile.new()
	broken.set_value("options", "detail", 99)
	broken.set_value("options", "wind_volume", "loud")
	broken.set_value("options", "cloud_height", 1.0e9)
	broken.set_value("title", "width", "wide")
	broken.set_value("title", "ring", "round")
	broken.set_value("title", "world", 7)
	broken.save(_FILE)
	WayOptions.load_from(_FILE)
	_check(WayOptions.read(&"detail") == 2 and WayOptions.read(&"wind_volume") == 1.0 and WayOptions.read(&"cloud_height") == 5000.0 and WayOptions.read_width() == 0.0 and WayOptions.read_world() == WayOptions.World.WAY, "nonsense in the file does no harm")
	var old: ConfigFile = ConfigFile.new()
	old.set_value("title", "ring", true)
	old.save(_FILE)
	WayOptions.load_from(_FILE)
	_check(WayOptions.read_world() == WayOptions.World.RING, "a file from before there were three worlds still opens the Ringworld")
	WayOptions._chosen.assign(saved)
	DirAccess.remove_absolute(_FILE)

	await _press(KEY_ESCAPE)
	var began: int = Time.get_ticks_msec()
	menu.back_to_title()
	await process_frame
	await process_frame
	title = current_scene
	_check(title != null and title.name == "Title" and not paused and not is_instance_valid(way), "back at the title page, in %d ms" % (Time.get_ticks_msec() - began))
	_check(title.get_node("%Seed").value == 7 and title.get_node("%Size").selected == 0 and title.get_node("%Clouds").button_pressed
		and not title.get_node("%Trees").button_pressed, "it remembers the seed, the size, clouds and trees")
	title.get_node("%Seed").get_line_edit().text = "8"
	title.get_node("%Size").select(1)
	scene = await _start(title)
	way = scene.get_node("Way")
	_check(way.settings.seed == 8 and way.settings.width == 30000.0, "started again with another seed and size")
	_check(scene.get_node("Glider").invert_pitch and scene.get_node("Way/Clouds").quality == WayClouds.Quality.LOW and not scene.get_node("Autoplay").enabled,
		"the options still count")
	scene.free()
	plain.free()
	print("MENU TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
