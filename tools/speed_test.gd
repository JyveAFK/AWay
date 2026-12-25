extends SceneTree
## Measures how fast Halcyon draws on this machine, at every size, and prints a table to copy. Run with a display, from the project's folder:
## godot --path . -s tools/speed_test.gd
## Add "-- --width=32" for one size only, "--orbit" for the low orbit, "--roof" for the glass roof, "--round=20" for the seconds a flight round the wheel takes,
## and before the "--", "--rendering-method gl_compatibility" for the renderer that the web has.
##
## The screen's own limit of 60 or so frames is taken off, so the numbers say how much there is to spare. "fps" is from the time a frame takes on average,
## "worst" is the longest frame, "graphics" what the graphics card needs for one (0 where it can't say), and "drawing" what the processor needs to send it there.

const _LONG: float = 3.0 # Seconds at each place.

# Name, height above the banks and metres across, both as shares of the section, then degrees up and degrees turned (90 = ahead round the wheel).
const _PLACES: Array[Array] = [
	["at the start", 0.52, 0.34, -10.0, 100.0],
	["by the river", 0.02, 0.10, 2.0, 80.0],
	["high up", 1.6, 0.0, -10.0, 60.0],
	["outside", 1.0, -3.0, -5.0, 10.0],
]

var _around: float = 20.0
var _headed: bool = false


func _init() -> void:
	_run()


func _run() -> void:
	var sizes: Array[float] = [4.0, 8.0, 16.0, 32.0]
	var given: PackedStringArray = OS.get_cmdline_user_args()
	for a: String in given:
		if a.begins_with("--width="):
			sizes = [float(a.trim_prefix("--width="))]
		elif a.begins_with("--round="):
			_around = float(a.trim_prefix("--round="))
	await process_frame
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("Halcyon on %s, %s, %d x %d, %d threads%s%s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_method(),
		root.size.x, root.size.y, OS.get_processor_count(), ", low orbit" if given.has("--orbit") else "", ", roof" if given.has("--roof") else ""])
	for kilometres: float in sizes:
		await _try_size(kilometres, given)
	quit()


func _try_size(kilometres: float, given: PackedStringArray) -> void:
	var scene: Node = load("res://demo/wheel.tscn").instantiate()
	scene.get_node("Loading").free()
	var wheel: WayWheel = scene.get_node("Way")
	var larger: float = kilometres * 1000.0 / wheel.settings.width
	wheel.settings = wheel.settings.duplicate()
	wheel.settings.width *= larger
	wheel.get_node("Light").ball_size *= larger
	wheel.get_node("Roof").roof = given.has("--roof")
	wheel.get_node("Sky").low_orbit = given.has("--orbit")
	root.add_child(scene)
	scene.get_node("HUD").visible = false
	var camera: Camera3D = scene.get_node("FlyCamera")
	camera.set_process(false)
	camera.set_process_unhandled_input(false)
	var section: float = wheel.settings.get_section()
	for place: Array in _PLACES:
		_look(wheel, camera, 0.0, place[1] * section, place[2] * section, place[3], place[4])
		await _wait(wheel)
		if not _headed:
			_headed = true
			print("%-6s %-16s %6s %9s %9s %9s %7s %10s" % ["size", "where", "fps", "worst", "graphics", "drawing", "draws", "triangles"])
		await _measure("%.0f km" % kilometres, place[0], Callable(), _LONG)
	_look(wheel, camera, 0.0, 0.5 * section, 0.0, -5.0, 90.0)
	await _wait(wheel)
	# All the way round, which makes and drops pieces, trees and houses as it goes.
	await _measure("%.0f km" % kilometres, "flying round", func(share: float) -> void: _look(wheel, camera, share * TAU, 0.5 * section, 0.0, -5.0, 90.0), _around)
	scene.queue_free()
	for i: int in 5:
		await process_frame


func _look(wheel: WayWheel, camera: Camera3D, angle: float, up: float, along: float, pitch: float, turned: float) -> void:
	camera.global_position = wheel.keep_inside(wheel.point(angle, wheel.get_radius() - up, along - wheel.get_origin()), 5.0)
	camera.global_basis = WayFrame.basis_at(angle) * Basis.from_euler(Vector3(deg_to_rad(pitch), PI + deg_to_rad(turned), 0.0))
	camera.fit_near()


func _wait(wheel: WayWheel) -> void:
	for i: int in 5:
		await process_frame
	while wheel.is_loading() or wheel.get_node("Homes").is_loading() or wheel.get_node("Sky").is_loading() or not wheel.trees.is_ready:
		await process_frame
	for i: int in 60: # Trees fade in and clouds settle.
		await process_frame


func _measure(size: String, where: String, move: Callable, seconds: float) -> void:
	var began: int = Time.get_ticks_usec()
	var last: int = began
	var frames: int = 0
	var longest: float = 0.0
	var graphics: float = 0.0
	var drawing: float = 0.0
	var most_draws: int = 0
	var most_triangles: int = 0
	while last - began < roundi(seconds * 1.0e6):
		if move.is_valid():
			move.call(float(last - began) / (seconds * 1.0e6))
		await process_frame
		var now: int = Time.get_ticks_usec()
		longest = maxf(longest, float(now - last) / 1000.0)
		last = now
		frames += 1
		graphics += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		drawing += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()
		most_draws = maxi(most_draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		most_triangles = maxi(most_triangles, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	print("%-6s %-16s %6.0f %6.1f ms %6.2f ms %6.2f ms %7d %10d" % [size, where, frames * 1.0e6 / float(last - began), longest, graphics / frames, drawing / frames, most_draws, most_triangles])
