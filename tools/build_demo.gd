extends SceneTree
## Rebuilds demo/way_settings.tres and demo/demo.tscn, replacing any changes made to them.
## Run: godot --headless --path . -s tools/build_demo.gd


func _init() -> void:
	var settings: WaySettings = WaySettings.new()
	settings.ensure_defaults()
	print("save settings: ", ResourceSaver.save(settings, "res://demo/way_settings.tres"))
	settings = load("res://demo/way_settings.tres")

	@warning_ignore("shadowed_variable_base_class")
	var root: Node3D = Node3D.new()
	root.name = "Demo"

	var way: WayWorld = WayWorld.new()
	way.name = "Way"
	way.settings = settings
	root.add_child(way)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.96, 0.88)
	root.add_child(sun)

	var line: WayLight = WayLight.new()
	line.name = "Light"
	line.sun = sun
	way.add_child(line)

	var cap: WayEndCap = WayEndCap.new()
	cap.name = "EndCap"
	way.add_child(cap)

	var water: WayWater = WayWater.new()
	water.name = "Water"
	way.add_child(water)

	var trees: WayTrees = WayTrees.new()
	trees.name = "Trees"
	way.add_child(trees)

	var towns: WayTowns = WayTowns.new()
	towns.name = "Towns"
	way.add_child(towns)

	var physics: WayPhysics = WayPhysics.new()
	physics.name = "Physics"
	way.add_child(physics)

	var clouds: WayClouds = WayClouds.new()
	clouds.name = "Clouds"
	clouds.draw_distance = 10000.0
	way.add_child(clouds)

	var sound: WaySound = WaySound.new()
	sound.name = "Sound"
	way.add_child(sound)

	# Its own scene, to be worked on separately: only placed here.
	var city: Node3D = load("res://city/city.tscn").instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	way.add_child(city)

	var gates: WayGates = WayGates.new()
	gates.name = "Gates"
	gates.settings = load("res://demo/gates.tres")
	gates.world = &"way"
	gates.leads_to = [&"ring", &"wheel"]
	way.add_child(gates)

	# The environment lives in the scene, so it can be edited in the inspector like any other.
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.74, 0.86)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.80, 0.95)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	env.glow_enabled = true
	var world: WorldEnvironment = WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = env
	root.add_child(world)

	var camera: Camera3D = Camera3D.new()
	camera.name = "FlyCamera"
	camera.set_script(load("res://demo/fly_camera.gd"))
	camera.position = Vector3(0.0, -3700.0, 2500.0)
	camera.rotation_degrees = Vector3(6.0, 180.0, 0.0)
	camera.near = 1.0
	camera.far = 120000.0
	camera.fov = 70.0
	root.add_child(camera)
	camera.way = way
	camera.current = true

	var walker: CharacterBody3D = CharacterBody3D.new()
	walker.name = "Walker"
	walker.set_script(load("res://demo/walker.gd"))
	root.add_child(walker)
	var body: CollisionShape3D = CollisionShape3D.new()
	body.name = "Body"
	body.position = Vector3(0.0, 0.9, 0.0) # The walker's origin is at its feet.
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	body.shape = capsule
	walker.add_child(body)
	walker.way = way
	walker.camera = camera
	camera.walker = walker

	var glider: CharacterBody3D = CharacterBody3D.new()
	glider.name = "Glider"
	glider.set_script(load("res://demo/glider.gd"))
	root.add_child(glider)
	glider.way = way
	glider.camera = camera
	camera.glider = glider

	var balls: Node3D = Node3D.new()
	balls.name = "Balls"
	balls.set_script(load("res://demo/ball_thrower.gd"))
	root.add_child(balls)
	balls.way = way
	balls.camera = camera

	var autoplay: Node = Node.new()
	autoplay.name = "Autoplay"
	autoplay.set_script(load("res://demo/autoplay.gd"))
	root.add_child(autoplay)
	autoplay.way = way
	autoplay.camera = camera

	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "HUD"
	root.add_child(layer)
	var label: Label = Label.new()
	label.name = "Info"
	label.set_script(load("res://demo/hud.gd"))
	label.position = Vector2(12.0, 8.0)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	layer.add_child(label)
	label.way = way
	label.camera = camera

	var menu: CanvasLayer = CanvasLayer.new()
	menu.name = "Menu"
	menu.set_script(load("res://demo/game_menu.gd"))
	root.add_child(menu)
	menu.way = way
	menu.camera = camera
	menu.glider = glider
	menu.autoplay = autoplay

	var touch: Control = Control.new()
	touch.name = "Touch"
	touch.set_script(load("res://demo/touch_controls.gd"))
	touch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(touch)
	touch.camera = camera
	touch.menu = menu

	var compass: WayGateCompass = WayGateCompass.new()
	compass.name = "Compass"
	compass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(compass)
	compass.way = way
	compass.camera = camera
	compass.info = label
	compass.touch = touch
	touch.compass = compass

	var travel: WayGateTravel = WayGateTravel.new()
	travel.name = "GateTravel"
	root.add_child(travel)
	travel.way = way
	travel.camera = camera
	travel.loading_scene = load("res://demo/loading.tscn")

	# Its own scene too: the title page uses it as well.
	var loading: WayLoadingScreen = load("res://demo/loading.tscn").instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	root.add_child(loading)
	loading.way = way

	for node: Node in [way, line, cap, water, trees, towns, physics, clouds, sound, city, sun, world, camera, walker, body, glider, balls, autoplay, layer, label, touch, menu, gates, travel, loading]:
		node.owner = root
	var scene: PackedScene = PackedScene.new()
	print("pack: ", scene.pack(root))
	print("save scene: ", ResourceSaver.save(scene, "res://demo/demo.tscn"))
	quit()
