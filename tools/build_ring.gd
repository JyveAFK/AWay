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

	var walls: WayRingWalls = WayRingWalls.new()
	walls.name = "Walls"
	ring.add_child(walls)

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

	var touch: Control = Control.new()
	touch.name = "Touch"
	touch.set_script(load("res://demo/touch_controls.gd"))
	touch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	touch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(touch)
	touch.camera = camera
	touch.menu = menu

	var loading: WayLoadingScreen = load("res://demo/loading.tscn").instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	scene_root.add_child(loading)
	loading.way = ring

	for node: Node in [ring, sun, light, sky, water, walls, world, camera, layer, label, menu, touch, loading]:
		node.owner = scene_root
	var scene: PackedScene = PackedScene.new()
	print("pack: ", scene.pack(scene_root))
	print("save scene: ", ResourceSaver.save(scene, "res://demo/ring.tscn"))
	quit()
