class_name WayOpener
extends Node
## Opens one of the worlds behind a loading screen, with the choices made on the title page. The title page uses it, and so do
## the gates. Put it under the WayLoadingScreen, which has to be on standby: it goes when that goes.


## Loads the scene, sets the choices on it (as WayOptions.last_start keeps them), puts it in the tree and lets the loading
## screen begin. leaving = a scene to take away first. arrive is called with the new scene once it is in the tree, to put the
## camera somewhere else than where the scene has it. False if the scene could not be opened: `leaving` is gone all the same.
func open(path: String, choices: Dictionary[StringName, Variant], leaving: Node = null, arrive: Callable = Callable()) -> bool:
	var tree: SceneTree = get_tree()
	var loading: WayLoadingScreen = get_parent()
	if leaving != null:
		leaving.queue_free()
		await tree.process_frame
	var began: int = Time.get_ticks_usec()
	ResourceLoader.load_threaded_request(path)
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await tree.process_frame
	var packed: PackedScene = ResourceLoader.load_threaded_get(path) as PackedScene
	if packed == null:
		push_error("WayOpener: could not open %s." % path)
		return false
	WayTimings.note_step("Scene loaded", began)
	await tree.process_frame
	began = Time.get_ticks_usec()
	var scene: Node = packed.instantiate()
	if scene.has_node("Loading"): # Its own, for when it is run by itself.
		scene.get_node("Loading").free()
	var way: WayWorld = scene.get_node("Way")
	var camera: Camera3D = scene.get_node_or_null("FlyCamera")
	_apply(choices, way, camera)
	await tree.process_frame
	tree.root.add_child(scene)
	if arrive.is_valid():
		arrive.call(scene)
	elif camera != null: # Another seed or size may have a hill there.
		camera.global_position = way.keep_inside(camera.global_position, 100.0)
	WayTimings.note_step("World put together", began)
	loading.begin(way)
	tree.current_scene = scene
	return true


## The choices that a world was opened with, or if it was run by itself, those its scene has.
static func read_choices(way: WayWorld, world: WayOptions.World) -> Dictionary[StringName, Variant]:
	if not WayOptions.last_start.is_empty():
		return WayOptions.last_start.duplicate()
	var choices: Dictionary[StringName, Variant] = {&"seed": way.settings.seed, &"width": way.settings.width if world == WayOptions.World.WAY else 0.0,
		&"clouds": true, &"trees": true, &"end_cap": way.end_cap or world != WayOptions.World.WAY, &"roof": false, &"low_orbit": false, &"world": world}
	for child: Node in way.get_children():
		if child is WayClouds:
			choices[&"clouds"] = child.enabled
		elif child is WayTrees:
			choices[&"trees"] = child.forests or child.hedgerows
	return choices


## What is off is never made, so it costs no loading time.
func _apply(choices: Dictionary[StringName, Variant], way: WayWorld, camera: Camera3D) -> void:
	way.settings = way.settings.duplicate() if way.settings != null else WaySettings.new()
	way.settings.seed = choices[&"seed"]
	var width: float = choices[&"width"] # 0 = as the scene has it.
	if choices[&"world"] == WayOptions.World.WHEEL:
		_apply_wheel(choices, way as WayWheel, camera)
	elif choices[&"world"] == WayOptions.World.WAY:
		way.end_cap = choices[&"end_cap"]
		var radius_before: float = way.settings.radius()
		if width > 0.0:
			way.settings.width = width
		if camera != null:
			var r: float = WayFrame.radius_of(camera.position)
			if r > 0.0:
				var moved: float = (r + way.settings.radius() - radius_before) / r
				camera.position *= Vector3(moved, moved, 1.0)
	if WayOptions.match_desktop_light:
		way.match_desktop_light = true
	for child: Node in way.get_children():
		if child is WaySound and WayOptions.is_chosen(&"sound"): # Before it makes them.
			child.enabled = WayOptions.read(&"sound")
		if child is WayClouds:
			child.enabled = choices[&"clouds"]
		elif child is WayTrees and not choices[&"trees"]:
			child.forests = false
			child.hedgerows = false
	WayOptions.apply_detail(way)


## The camera keeps its place in the cut across the land, and the light looks as large, whatever the size.
func _apply_wheel(choices: Dictionary[StringName, Variant], wheel: WayWheel, camera: Camera3D) -> void:
	var was: WayWheelSettings = wheel.settings.duplicate()
	if choices[&"width"] > 0.0:
		wheel.settings.width = choices[&"width"]
	var larger: float = wheel.settings.get_section() / was.get_section()
	if camera != null: # At the start the river banks are at 0.
		camera.position *= larger
		camera.calm_radius *= wheel.settings.width / was.width
		if camera.glider != null:
			camera.glider.air_launch_height *= larger
	for child: Node in wheel.get_children():
		if child is WayRingLight:
			child.ball_size *= wheel.settings.width / was.width
		elif child is WayWheelRoof:
			child.roof = choices[&"roof"]
		elif child is WayWheelSky:
			child.low_orbit = choices[&"low_orbit"]
		elif child is WayPhysics:
			child.fade_radius *= wheel.settings.width / was.width
		elif child is WaySound:
			child.hum_reach *= wheel.settings.width / was.width
