extends SceneTree
## Rebuilds demo/wheel_settings.tres and demo/wheel.tscn, Halcyon the wheel station, replacing any changes made to them.
## Run: godot --headless --path . -s tools/build_wheel.gd


func _init() -> void:
	var settings: WayWheelSettings = WayWheel.make_settings()
	settings.ensure_defaults()
	print("save settings: ", ResourceSaver.save(settings, "res://demo/wheel_settings.tres"))
	settings = load("res://demo/wheel_settings.tres")

	var scene_root: Node3D = Node3D.new()
	scene_root.name = "Halcyon"

	var wheel: WayWheel = WayWheel.new()
	wheel.name = "Way" # What the title page and the tools look for.
	wheel.settings = settings
	wheel.end_cap = false
	wheel.haze_distance = 3800.0
	wheel.haze_color = Color(0.90, 0.80, 0.74)
	scene_root.add_child(wheel)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.96, 0.88)
	scene_root.add_child(sun)

	var light: WayRingLight = WayRingLight.new()
	light.name = "Light"
	light.sun = sun
	light.ball_size = 260.0
	light.halo_size = 10.0
	wheel.add_child(light)

	var sky: WayWheelSky = WayWheelSky.new()
	sky.name = "Sky"
	wheel.add_child(sky)

	var roof: WayWheelRoof = WayWheelRoof.new()
	roof.name = "Roof"
	wheel.add_child(roof)

	var hull: WayWheelHull = WayWheelHull.new()
	hull.name = "Hull"
	wheel.add_child(hull)

	var hub: WayWheelHub = WayWheelHub.new()
	hub.name = "Hub"
	wheel.add_child(hub)

	var trees: WayTrees = WayTrees.new()
	trees.name = "Trees"
	trees.tree_height = 11.0
	trees.tree_detail_boost = 3 # There is not much land in view, so trees can go on for longer.
	trees.model_distance = 90.0
	trees.ground_shade_strength = 0.0
	wheel.add_child(trees)

	var homes: WayWheelHomes = WayWheelHomes.new()
	homes.name = "Homes"
	wheel.add_child(homes)

	var physics: WayPhysics = WayPhysics.new()
	physics.name = "Physics"
	wheel.add_child(physics)

	# Small ones, that fit between the walls. All of these grow with the wheel.
	var clouds: WayClouds = WayClouds.new()
	clouds.name = "Clouds"
	clouds.amount = 0.12
	clouds.cloud_height = 396.0
	clouds.cloud_scale = 0.1
	clouds.wall_gap = 130.0
	clouds.draw_distance = 20000.0
	clouds.drift = 0.0
	clouds.spin = 3.0
	wheel.add_child(clouds)

	var sound: WaySound = WaySound.new()
	sound.name = "Sound"
	sound.hum_reach = 2800.0
	sound.water_reach = 250.0
	wheel.add_child(sound)

	var gates: WayGates = WayGates.new()
	gates.name = "Gates"
	gates.settings = load("res://demo/gates.tres")
	gates.world = &"wheel"
	gates.leads_to = [&"way", &"ring"]
	wheel.add_child(gates)

	# The environment lives in the scene, so it can be edited in the inspector like any other.
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.78, 0.95)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	env.glow_enabled = true
	var world: WorldEnvironment = WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = env
	scene_root.add_child(world)

	# Looking round the wheel, with the land rising ahead.
	var camera: Camera3D = Camera3D.new()
	camera.name = "FlyCamera"
	camera.set_script(load("res://demo/fly_camera.gd"))
	camera.position = Vector3(0.0, 230.0, 150.0)
	camera.rotation_degrees = Vector3(10.0, -100.0, 0.0)
	camera.near = 1.0
	camera.far = 100000.0
	camera.fov = 70.0
	scene_root.add_child(camera)
	camera.way = wheel
	camera.near_share = 0.02
	camera.speed = 120.0
	camera.calm_radius = 480.0
	camera.current = true

	var walker: CharacterBody3D = CharacterBody3D.new()
	walker.name = "Walker"
	walker.set_script(load("res://demo/walker.gd"))
	scene_root.add_child(walker)
	var body: CollisionShape3D = CollisionShape3D.new()
	body.name = "Body"
	body.position = Vector3(0.0, 0.9, 0.0) # The walker's origin is at its feet.
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	body.shape = capsule
	walker.add_child(body)
	walker.way = wheel
	walker.camera = camera
	camera.walker = walker

	var glider: CharacterBody3D = CharacterBody3D.new()
	glider.name = "Glider"
	glider.set_script(load("res://demo/glider.gd"))
	scene_root.add_child(glider)
	glider.way = wheel
	glider.camera = camera
	camera.glider = glider
	glider.air_launch_height = 300.0 # Under the roof, if there is one.

	var balls: Node3D = Node3D.new()
	balls.name = "Balls"
	balls.set_script(load("res://demo/ball_thrower.gd"))
	scene_root.add_child(balls)
	balls.way = wheel
	balls.camera = camera

	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "HUD"
	scene_root.add_child(layer)
	var label: Label = Label.new()
	label.name = "Info"
	label.set_script(load("res://demo/hud.gd"))
	label.position = Vector2(12.0, 8.0)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	layer.add_child(label)
	label.way = wheel
	label.camera = camera

	var menu: CanvasLayer = CanvasLayer.new()
	menu.name = "Menu"
	menu.set_script(load("res://demo/game_menu.gd"))
	scene_root.add_child(menu)
	menu.way = wheel
	menu.camera = camera
	menu.glider = glider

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
	compass.way = wheel
	compass.camera = camera
	compass.info = label
	compass.touch = touch
	touch.compass = compass

	var travel: WayGateTravel = WayGateTravel.new()
	travel.name = "GateTravel"
	scene_root.add_child(travel)
	travel.way = wheel
	travel.camera = camera
	travel.loading_scene = load("res://demo/loading.tscn")

	var loading: WayLoadingScreen = load("res://demo/loading.tscn").instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	scene_root.add_child(loading)
	loading.way = wheel

	for node: Node in [wheel, sun, light, sky, roof, hull, hub, trees, homes, physics, clouds, sound, world, camera, walker, body, glider, balls, layer, label, menu, touch, gates, travel, loading]:
		node.owner = scene_root
	var scene: PackedScene = PackedScene.new()
	print("pack: ", scene.pack(scene_root))
	print("save scene: ", ResourceSaver.save(scene, "res://demo/wheel.tscn"))
	quit()
