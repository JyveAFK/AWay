extends SceneTree
## Rebuilds demo/ring_settings.tres and demo/ring.tscn, the Ringworld, replacing any changes made to them.
## Run: godot --headless --path . -s tools/build_ring.gd


func _init() -> void:
	var settings: WayRingSettings = WayRing.make_settings()
	settings.ensure_defaults()
	print("save settings: ", ResourceSaver.save(settings, "res://demo/ring_settings.tres"))
	settings = load("res://demo/ring_settings.tres")

	var scene_root: Node3D = Node3D.new()
	scene_root.name = "Ringworld"

	var ring: WayRing = WayRing.new()
	ring.name = "Way" # What the title page and the tools look for.
	ring.settings = settings
	ring.end_cap = false
	ring.view_distance = 130000.0
	ring.haze_distance = 32000.0
	scene_root.add_child(ring)

	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.96, 0.88)
	scene_root.add_child(sun)

	var light: WayRingLight = WayRingLight.new()
	light.name = "Light"
	light.sun = sun
	ring.add_child(light)

	var sky: WayRingSky = WayRingSky.new()
	sky.name = "Sky"
	ring.add_child(sky)

	var water: WayRingWater = WayRingWater.new()
	water.name = "Water"
	ring.add_child(water)

	var trees: WayTrees = WayTrees.new()
	trees.name = "Trees"
	ring.add_child(trees)

	var towns: WayTowns = WayTowns.new()
	towns.name = "Towns"
	ring.add_child(towns)

	var physics: WayPhysics = WayPhysics.new()
	physics.name = "Physics"
	ring.add_child(physics)

	var clouds: WayClouds = WayClouds.new()
	clouds.name = "Clouds"
	clouds.draw_distance = 15000.0
	clouds.paint_far = true
	clouds.variety = 0.7
	clouds.drift = 0.0 # Round the ring, not from wall to wall.
	clouds.spin = 8.0
	ring.add_child(clouds)

	var sound: WaySound = WaySound.new()
	sound.name = "Sound"
	ring.add_child(sound)

	var walls: WayRingWalls = WayRingWalls.new()
	walls.name = "Walls"
	ring.add_child(walls)

	var gates: WayGates = WayGates.new()
	gates.name = "Gates"
	gates.settings = load("res://demo/gates.tres")
	gates.world = &"ring"
	gates.leads_to = [&"way", &"wheel"]
	ring.add_child(gates)

	# The environment lives in the scene, so it can be edited in the inspector like any other.
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.70, 0.80, 0.95)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	env.glow_enabled = true
	var world: WorldEnvironment = WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = env
	scene_root.add_child(world)

	# Looking round the ring, with the arch in view.
	var camera: Camera3D = Camera3D.new()
	camera.name = "FlyCamera"
	camera.set_script(load("res://demo/fly_camera.gd"))
	camera.position = Vector3(0.0, 1500.0, 0.0)
	camera.rotation_degrees = Vector3(14.0, -90.0, 0.0)
	camera.near = 1.0
	camera.far = 1500000.0
	camera.fov = 70.0
	scene_root.add_child(camera)
	camera.way = ring
	camera.near_share = 0.02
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
	walker.way = ring
	walker.camera = camera
	camera.walker = walker

	var glider: CharacterBody3D = CharacterBody3D.new()
	glider.name = "Glider"
	glider.set_script(load("res://demo/glider.gd"))
	scene_root.add_child(glider)
	glider.way = ring
	glider.camera = camera
	camera.glider = glider

	var balls: Node3D = Node3D.new()
	balls.name = "Balls"
	balls.set_script(load("res://demo/ball_thrower.gd"))
	scene_root.add_child(balls)
	balls.way = ring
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
	label.way = ring
	label.camera = camera

	var menu: CanvasLayer = CanvasLayer.new()
	menu.name = "Menu"
	menu.set_script(load("res://demo/game_menu.gd"))
	scene_root.add_child(menu)
	menu.way = ring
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
	compass.way = ring
	compass.camera = camera
	compass.info = label
	compass.touch = touch
	touch.compass = compass

	var travel: WayGateTravel = WayGateTravel.new()
	travel.name = "GateTravel"
	scene_root.add_child(travel)
	travel.way = ring
	travel.camera = camera
	travel.loading_scene = load("res://demo/loading.tscn")

	var loading: WayLoadingScreen = load("res://demo/loading.tscn").instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	scene_root.add_child(loading)
	loading.way = ring

	for node: Node in [ring, sun, light, sky, water, trees, towns, physics, clouds, sound, walls, world, camera, walker, body, glider, balls, layer, label, menu, touch, gates, travel, loading]:
		node.owner = scene_root
	var scene: PackedScene = PackedScene.new()
	print("pack: ", scene.pack(scene_root))
	print("save scene: ", ResourceSaver.save(scene, "res://demo/ring.tscn"))
	quit()
