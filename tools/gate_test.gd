extends SceneTree
## Checks the gates between the worlds: off, nothing changes; on, they stand on level, dry, clear ground at about the distance asked for;
## going through one opens the other world and brings you out of its gate the way you went in, and going back brings you to the
## gate you left from. Run: godot --headless --path . -s tools/gate_test.gd
## Options, after --: --only=land or --only=trip.

const _LONGEST: int = 300000 # Milliseconds.

var _failed: bool = false
var _gates: WayGateSettings = load("res://demo/gates.tres")


func _init() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


func _run() -> void:
	var only: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	await process_frame
	_check(not _gates.enabled, "gates are off to begin with")
	if only != "trip":
		await _test_off()
		_test_land("the Way", load("res://demo/way_settings.tres"), 10000.0)
		_test_land("the Way at 90 km", load("res://demo/way_settings.tres"), 90000.0)
		_test_land("the Way with another seed", load("res://demo/way_settings.tres"), 10000.0, 7)
		_test_land("the Ringworld", load("res://demo/ring_settings.tres"), 0.0)
	if only != "land":
		await _test_trip()
	print("GATE TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


func _test_off() -> void:
	var scene: Node = load("res://demo/demo.tscn").instantiate()
	scene.get_node("Way/Sound").free() # It complains when it goes before its sounds are made.
	root.add_child(scene)
	var way: WayWorld = scene.get_node("Way")
	_check(way.gates == null and way.settings.gates == null and way.get_node("Gates").get_child_count() == 0 and way.get_node("Gates").view == null, "off, none are made and no picture is loaded")
	scene.free()
	await process_frame


func _test_land(called: String, shared: WaySettings, width: float, with_seed: int = 1) -> void:
	var s: WaySettings = shared.duplicate()
	if width > 0.0:
		s.width = width
	s.seed = with_seed
	var before: WaySettings = s.duplicate()
	before.prepare()
	s.gates = WayGatePlan.new()
	s.prepare()
	var level: bool = true
	var dry: bool = true
	var clear: bool = true
	var near: bool = true
	var same: bool = true
	var longest: int = 0
	var in_the_way: int = 0 # Trees that would stand there without the gates.
	var trees: WayTreePlacer = WayTreePlacer.new()
	trees.fields = WayFields.new(s)
	for number: int in 8:
		var began: int = Time.get_ticks_usec()
		var gate: WayTown = s.gates.find(number, s)
		longest = maxi(longest, Time.get_ticks_usec() - began)
		var other: WaySettings = s.duplicate() # Worked out afresh, it is the same.
		other.gates = WayGatePlan.new()
		other.prepare()
		var again: WayTown = other.gates.find(number, other)
		same = same and again.around == gate.around and again.along == gate.along and again.height == gate.height
		var home: Vector2 = s.gate_home(number)
		near = near and s.town_on(gate.site) == gate and Vector2(fposmod(gate.around - home.x + 5000.0, PI * s.width) - 5000.0, gate.along - home.y).length() < 2500.0
		near = near and s.gate_near(gate.around, gate.along) == number
		for k: int in 24:
			var out: Vector2 = Vector2.from_angle(TAU * float(k) / 24.0) * 232.0 * (1.0 if k % 2 == 0 else 0.5)
			var h: float = s.height((gate.around + out.x) / s.radius(), gate.along + out.y)
			level = level and absf(h - gate.height) < 0.5
			dry = dry and s.above_water(h) > 3.0
		# Trees of the cells at the finest level around it.
		trees.max_lod = 6 + s.get_extra_levels()
		var size: float = s.cell_size() / float(1 << trees.max_lod)
		for i: int in range(floori((gate.around - 200.0) / size), floori((gate.around + 200.0) / size) + 1):
			for j: int in range(floori((gate.along - 200.0) / size), floori((gate.along + 200.0) / size) + 1):
				for buffer: PackedFloat32Array in trees.place(before, Vector3i(trees.max_lod, i, j), 4, PackedFloat32Array(), true):
					in_the_way += floori(float(buffer.size()) / float(trees.stride))
				for buffer: PackedFloat32Array in trees.place(s, Vector3i(trees.max_lod, i, j), 4, PackedFloat32Array(), true):
					for t: int in range(0, buffer.size(), trees.stride):
						var place: Vector2 = Vector2((float(i) + 0.5) * size + buffer[t + 3] - gate.around, float(j) * size + buffer[t + 11] - gate.along)
						clear = clear and place.length() > 232.0
	var untouched: bool = true
	for k: int in 200: # Away from gates the land is as it was.
		var angle: float = TAU * float(k) / 200.0
		untouched = untouched and s.height(angle, 17000.0) == before.height(angle, 17000.0)
	print("   %s: a gate is found in up to %.1f ms" % [called, longest / 1000.0])
	_check(near, "%s: gates are near their homes, each on its own site" % called)
	_check(same, "%s: they are the same every time" % called)
	_check(level and dry, "%s: they stand on level, dry ground" % called)
	_check(clear and in_the_way > 0, "%s: no trees on their plinths, where there would be some" % called)
	_check(untouched, "%s: the land elsewhere is as it was" % called)


## Waits until a world is open and its loading screen gone.
func _arrive() -> Node:
	var began: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < _LONGEST:
		await process_frame
		var waiting: bool = false
		for child: Node in root.get_children():
			waiting = waiting or child is WayLoadingScreen
		if current_scene != null and not waiting:
			break
	print("   there in %.1f s" % ((Time.get_ticks_msec() - began) / 1000.0))
	return current_scene


## Flies the camera through a gate and says where it was, seen from the gate.
func _go_through(scene: Node, number: int, ahead: bool) -> Transform3D:
	var camera: Camera3D = scene.get_node("FlyCamera")
	var gates: WayGates = scene.get_node("Way").gates
	camera.set_process(false)
	var way_on: float = -1.0 if ahead else 1.0
	var turn: Basis = Basis.from_euler(Vector3(0.1, (0.0 if ahead else PI) + 0.2, 0.0))
	gates._last = Vector3.INF # Put there, not flown.
	var gone: Array[bool] = [false]
	gates.entered.connect(func(_number: int, _ahead: bool) -> void: gone[0] = true)
	var last: Transform3D = Transform3D.IDENTITY
	for i: int in 60:
		last = Transform3D(turn, Vector3(30.0, -20.0, -way_on * (120.0 - float(i) * 5.0)))
		camera.global_transform = gates.get_gate_transform(number) * last
		await process_frame
		if gone[0]:
			break
	_check(gone[0], "going through gate %d %s is noticed" % [number, "ahead" if ahead else "from behind"])
	return last


func _test_trip() -> void:
	_gates.enabled = true
	WayOptions.last_start = {&"seed": 7, &"width": 30000.0, &"clouds": false, &"trees": false, &"end_cap": true, &"roof": false, &"low_orbit": false, &"world": WayOptions.World.WAY}
	var loading: WayLoadingScreen = load("res://demo/loading.tscn").instantiate()
	loading.standby = true
	root.add_child(loading)
	var opener: WayOpener = WayOpener.new()
	loading.add_child(opener)
	opener.open("res://demo/demo.tscn", WayOptions.last_start)
	var scene: Node = await _arrive()
	var camera: Camera3D = scene.get_node("FlyCamera")
	var gates: WayGates = scene.get_node("Way").gates
	_check(gates != null and gates.get_child_count() > 0, "on, there are gates in the Way")
	# Past the ring but not through it.
	camera.set_process(false)
	var missed: Array[bool] = [true]
	var on_missed: Callable = func(_number: int, _ahead: bool) -> void: missed[0] = false
	gates.entered.connect(on_missed)
	for i: int in 20:
		camera.global_transform = gates.get_gate_transform(1) * Transform3D(Basis.IDENTITY, Vector3(190.0, 0.0, 50.0 - float(i) * 5.0))
		await process_frame
	_check(missed[0], "flying past beside one is not going through")
	gates.entered.disconnect(on_missed)
	camera.speed = 470.0

	var began: int = Time.get_ticks_msec()
	var place: Transform3D = await _go_through(scene, 1, true)
	await process_frame
	current_scene = null
	scene = await _arrive()
	_check(scene.name == "Ringworld", "it leads to the Ringworld")
	_check(Time.get_ticks_msec() - began >= int(_gates.trip_time * 1000.0), "the trip takes at least as long as is set")
	_check_arrival(scene, 1, place, 7)
	_check(is_equal_approx(scene.get_node("FlyCamera").speed, 470.0), "just as fast")
	_check(not paused and not root.disable_3d, "the game goes on")

	place = await _go_through(scene, 1, false)
	await process_frame
	current_scene = null
	scene = await _arrive()
	_check(scene.name == "Demo", "and back to the Way")
	_check_arrival(scene, 1, place, 7)
	_check(scene.get_node("Way").settings.width == 30000.0, "it is as wide as it was")
	_check(scene.get_node("Autoplay").phase == 2, "the flight at the start does not begin")
	_check(int(WayOptions.last_start[&"world"]) == WayOptions.World.WAY, "the title page knows which world you are in")

	# A ring has only so many gates, so a far one of the Way shares one: back at the right one all the same.
	var far: int = 40
	place = await _go_through(scene, far, true)
	await process_frame
	current_scene = null
	scene = await _arrive()
	_check_arrival(scene, far % scene.get_node("Way").settings.gate_count(), place, 7)
	place = await _go_through(scene, far % scene.get_node("Way").settings.gate_count(), false)
	await process_frame
	current_scene = null
	scene = await _arrive()
	_check_arrival(scene, far, place, 7)
	scene.free()
	_gates.enabled = false


func _check_arrival(scene: Node, number: int, place: Transform3D, with_seed: int) -> void:
	var way: WayWorld = scene.get_node("Way")
	var camera: Camera3D = scene.get_node("FlyCamera")
	var there: Transform3D = way.gates.get_gate_transform(number).affine_inverse() * camera.global_transform
	_check(way.settings.seed == with_seed, "the same seed")
	_check(Vector2(there.origin.x - place.origin.x, there.origin.y - place.origin.y).length() < 1.0 and absf(there.origin.z) > 30.0 and absf(there.origin.z) < 60.0
			and signf(there.origin.z) == signf(place.basis.z.z) * -1.0, "out of gate %d, on the far side of it (%s)" % [number, there.origin])
	_check(there.basis.z.angle_to(place.basis.z) < 0.02 and there.basis.y.angle_to(place.basis.y) < 0.02, "looking the same way")
	_check(camera.global_position.length() < 20000.0 or way is WayRing, "near the scene's origin")
