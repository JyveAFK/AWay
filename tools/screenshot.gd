extends SceneTree
## Renders test shots of the demo to user://shots. Run with a display:
## godot --path . -s tools/screenshot.gd
## Add "-- --only=start,cap" to pick shots, or "--view=name:angle:height:along:pitch:yaw" for your
## own (repeatable): degrees around the tube, metres above the tube wall, metres along, then
## degrees up and degrees turned (0 = down the Way, 180 = back to the start).
## "--width=90" renders a tube that many kilometres across, "--open" one without the end cap, and "--clouds=2000"
## clouds that many metres up. "--ring" renders the Ringworld instead, where 90 degrees turned looks ahead round it; with "--roof", its roof too.
## "--light" gives the Compatibility renderer the desktop's light, as the web build has it.
## "--wheel" renders the wheel station, also with "--width=4" to 32, "--roof", and "--orbit" or "--orbit=400" for a low orbit, that
## many kilometres up ("--over=120,18" for where over the planet, in degrees). There, heights are above the river banks and along is metres across.

var shots: Array = [
	["start", 0.0, 1300.0, 2500.0, 6.0, 0.0],
	["low", 20.0, 500.0, 14000.0, 4.0, 25.0],
	["centre", 0.0, 4700.0, 20000.0, 0.0, 0.0],
	["across", 0.0, 900.0, 26000.0, 35.0, 90.0],
	["overhead", 0.0, 900.0, 26000.0, 75.0, 0.0],
	["cap", 0.0, 1500.0, 14000.0, 12.0, 180.0],
	["opening", 20.0, 2500.0, 5000.0, 15.0, 180.0],
	["passage", 0.0, 4500.0, -1500.0, 0.0, 0.0],
	["city", 0.0, 4100.0, 8300.0, 14.0, 0.0],
	["city_front", 0.0, 4300.0, 12700.0, 14.0, 195.0],
	["city_streets", 0.0, 4700.0, 10900.0, 4.0, 165.0],
	["city_land", 0.0, 1300.0, 6500.0, 40.0, 0.0],
	["city_line", 0.0, 4990.0, 7500.0, 0.0, 0.0],
	["far_away", 130.0, 1200.0, 900000.0, 6.0, 0.0],
]

var ring_shots: Array = [
	["ring_start", 0.0, 1500.0, 0.0, 14.0, 90.0],
	["ring_up", 0.0, 1500.0, 0.0, 50.0, 90.0],
	["ring_low", 40.0, 500.0, -9000.0, 5.0, 60.0],
	["ring_edge", 100.0, 3000.0, 23000.0, 5.0, 40.0],
	["ring_high", 180.0, 13000.0, 0.0, -5.0, 90.0],
	["ring_down", 250.0, 2500.0, 5000.0, -35.0, 90.0],
	["ring_ground", 30.0, 12.0, 2000.0, 8.0, 90.0],
	["ring_light", 0.0, 1500.0, 0.0, 85.0, 90.0],
	["ring_wall", 60.0, 1800.0, 21000.0, 4.0, 55.0],
	["ring_foot", 60.0, 320.0, 23500.0, -2.0, 60.0],
	["ring_walkway", 60.0, 126.0, 24905.0, 2.0, 88.0],
	["ring_roof", 60.0, 14000.0, 6000.0, 12.0, 70.0],
]

# For a wheel 8 km across.
var wheel_shots: Array = [
	["wheel_start", 0.0, 230.0, 150.0, 10.0, 100.0],
	["wheel_river", 20.0, 8.0, 30.0, 6.0, 95.0],
	["wheel_terrace", 75.0, 150.0, 430.0, 4.0, 70.0],
	["wheel_wall", 140.0, 330.0, 560.0, 2.0, 110.0],
	["wheel_down", 200.0, 420.0, 0.0, -35.0, 90.0],
	["wheel_high", 250.0, 1500.0, 0.0, 0.0, 90.0],
	["wheel_planet", 300.0, 300.0, -350.0, 28.0, 45.0],
	["wheel_hub", 0.0, 3100.0, 0.0, 40.0, 90.0],
	["wheel_spoke", 48.0, 500.0, 0.0, 25.0, 90.0],
	["wheel_far", 40.0, -4000.0, -6500.0, 42.0, 45.0],
	["wheel_side", 300.0, 1000.0, 8500.0, 18.0, 180.0],
	["wheel_hull", 20.0, -350.0, 1000.0, 12.0, 125.0],
	["wheel_under", 100.0, -520.0, 200.0, 8.0, 95.0],
	["wheel_over", 0.0, 600.0, 900.0, -10.0, 115.0],
	["wheel_dock", 0.0, 3950.0, 1300.0, 0.0, 180.0],
]


func _init() -> void:
	_run()


func _run() -> void:
	var is_ring: bool = OS.get_cmdline_user_args().has("--ring")
	var is_wheel: bool = OS.get_cmdline_user_args().has("--wheel")
	var path: String = "res://demo/demo.tscn"
	if is_ring:
		shots = ring_shots
		path = "res://demo/ring.tscn"
	elif is_wheel:
		shots = wheel_shots
		path = "res://demo/wheel.tscn"
	var scene: Node = load(path).instantiate()
	scene.get_node("Loading").free()
	if scene.has_node("Autoplay"):
		scene.get_node("Autoplay").free()
	var way: WayWorld = scene.get_node("Way")
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--width="):
			var larger: float = float(a.trim_prefix("--width=")) * 1000.0 / way.settings.width
			way.settings.width *= larger
			if is_wheel: # As the title page does.
				way.get_node("Light").ball_size *= larger
		elif a == "--roof" and is_ring:
			way.get_node("Walls").roof = true
		elif a == "--roof" and is_wheel:
			way.get_node("Roof").roof = true
		elif (a == "--orbit" or a.begins_with("--orbit=")) and is_wheel: # Kilometres up.
			way.get_node("Sky").low_orbit = true
			if a.contains("="):
				way.get_node("Sky").orbit_height = float(a.trim_prefix("--orbit="))
		elif a.begins_with("--over=") and is_wheel: # Where over the planet: degrees round it, and north.
			var at: PackedStringArray = a.trim_prefix("--over=").split(",")
			way.get_node("Sky").orbit_start = Vector2(float(at[0]), float(at[1]))
		elif a == "--open" and not is_ring and not is_wheel:
			way.end_cap = false
		elif a == "--light":
			way.match_desktop_light = true
		elif a.begins_with("--clouds="):
			way.get_node("Clouds").cloud_height = float(a.trim_prefix("--clouds="))
	root.add_child(scene)
	var camera: Camera3D = scene.get_node("FlyCamera")
	var towns: Node3D = way.get_node_or_null("Homes" if is_wheel else "Towns")
	way.target_fps = 0
	scene.get_node("HUD").visible = OS.get_cmdline_user_args().has("--hud")
	scene.get_node("HUD/Info").shown = true
	camera.set_process(false)
	camera.set_process_unhandled_input(false)
	var custom: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--view="):
			var v: PackedStringArray = a.trim_prefix("--view=").split(":")
			custom.append([v[0], float(v[1]), float(v[2]), float(v[3]), float(v[4]), float(v[5])])
		elif a.begins_with("--only="):
			var wanted: PackedStringArray = a.trim_prefix("--only=").split(",")
			shots = shots.filter(func(shot: Array) -> bool: return shot[0] in wanted)
	if not custom.is_empty():
		shots = custom
	await process_frame
	root.disable_3d = true # Nothing to see until the trees are baked.
	while way.trees != null and not way.trees.is_ready:
		await process_frame
	root.disable_3d = false
	DirAccess.make_dir_recursive_absolute("user://shots")
	for shot: Array in shots:
		var angle: float = deg_to_rad(shot[1])
		camera.global_position = way.keep_inside(way.point(angle, way.get_radius() - shot[2], shot[3] - way.get_origin()), 12.0)
		camera.global_basis = WayFrame.basis_at(angle) * Basis.from_euler(Vector3(deg_to_rad(shot[4]), PI + deg_to_rad(shot[5]), 0.0))
		camera.fit_near()
		var t: int = Time.get_ticks_msec()
		for i: int in 4:
			await process_frame
		RenderingServer.render_loop_enabled = false # Nothing to see yet: leave the time to the builders.
		while way.is_loading() or (towns != null and towns.is_loading()):
			await process_frame
		RenderingServer.render_loop_enabled = true
		while is_wheel and way.get_node("Sky").is_loading():
			await process_frame
		for i: int in 24: # Enough for the clouds to smooth out.
			await process_frame
		var image: Image = root.get_texture().get_image()
		image.save_png("user://shots/%s.png" % shot[0])
		print("shot %s: %d cells, %d triangles drawn, %d draw calls, loaded in %.1f s, origin %.0f" % [shot[0], way.get_cell_count(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			(Time.get_ticks_msec() - t) / 1000.0, way.get_origin()])
	print("saved to ", ProjectSettings.globalize_path("user://shots"))
	quit()
