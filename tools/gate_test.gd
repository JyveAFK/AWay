extends SceneTree
## Checks the gates between the worlds: off, nothing changes; on, they stand on level, dry, clear ground at about the distance asked for;
## Halcyon makes room for its two; the rings are solid; going through one opens the world it leads to and brings you out of its gate the way you went in,
## flying, walking or gliding, and going back brings you to the gate you left from; pictures of where you came from are kept, and other gates stay unknown; the compass points at the nearest ones. The pictures
## themselves are only taken if there is a display, so leave out --headless to test that too. Run: godot --headless --path . -s tools/gate_test.gd
## Options, after --: --only=land, --only=solid, --only=own, --only=views, --only=compass or --only=trip.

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
	WayGateViews.folder = "user://way_gate_views_test"
	_clear_views()
	_check(not _gates.enabled, "gates are off to begin with")
	if only == "" or only == "land":
		await _test_off()
		_test_land("the Way", load("res://demo/way_settings.tres"), 10000.0)
		_test_land("the Way at 90 km", load("res://demo/way_settings.tres"), 90000.0)
		_test_land("the Way with another seed", load("res://demo/way_settings.tres"), 10000.0, 7)
		_test_land("the Way with large gates", load("res://demo/way_settings.tres"), 10000.0, 1, 300.0)
		_test_land("the Ringworld", load("res://demo/ring_settings.tres"), 0.0)
		for width: float in [4000.0, 8000.0, 16000.0, 32000.0]:
			for opening: float in [30.0, 300.0]:
				_test_wheel(width, opening)
	if only == "" or only == "solid":
		for called: String in ["demo", "ring", "wheel"]:
			for opening: float in [30.0, 300.0]:
				await _test_solid(called, opening)
	if only == "" or only == "own":
		await _test_own()
	if only == "" or only == "views":
		await _test_views()
	if only == "" or only == "compass":
		await _test_compass()
	if only == "" or only == "trip":
		await _test_trip()
	_clear_views()
	print("GATE TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


func _clear_views() -> void:
	WayGateViews.finish_saving()
	_forget()
	if DirAccess.dir_exists_absolute(WayGateViews.folder):
		for file: String in DirAccess.get_files_at(WayGateViews.folder):
			DirAccess.remove_absolute(WayGateViews.folder.path_join(file))
		DirAccess.remove_absolute(WayGateViews.folder)


## As if the game had been closed.
func _forget() -> void:
	WayGateViews._links.clear()
	WayGateViews._has.clear()
	WayGateViews._newest.clear()
	WayGateViews._listed = false


func _fetch(views: WayGateViews, number: int, largest: int = 1024) -> Image:
	while not views.is_unknown(number, &"ring"):
		var picture: Image = views.fetch(number, &"ring", largest)
		if picture != null:
			return picture
		await process_frame
	return null


func _press_m() -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_M
	event.pressed = true
	root.push_input(event)
	for i: int in 2: # Drawn frames: on a slow machine there are several physics frames to each.
		await process_frame


func _test_compass() -> void:
	for called: String in ["demo", "ring", "wheel"]:
		for on: bool in [false, true]:
			_gates.enabled = on
			WayOptions.last_start = {}
			WayGateCompass.open = false
			var scene: Node = load("res://demo/%s.tscn" % called).instantiate()
			for child: String in ["Loading", "Autoplay"]:
				if scene.has_node(child):
					scene.get_node(child).free()
			root.add_child(scene)
			current_scene = scene
			var compass: WayGateCompass = scene.get_node("HUD/Compass")
			var camera: Camera3D = scene.get_node("FlyCamera")
			camera.set_process(false)
			await process_frame
			await _press_m()
			_check(compass.visible == on, "%s: M shows the compass %s" % [called, "" if on else "nowhere without gates"])
			if on:
				await _check_compass(called, scene.get_node("Way"), camera, compass)
				await _press_m()
				_check(not compass.visible, "%s: M hides it" % called)
				scene.get_node("Way").gates.compass = false
				await _press_m()
				_check(not compass.visible and not WayGateCompass.open, "%s: with compass off there is none" % called)
			current_scene = null
			scene.free()
			await process_frame
	WayGateCompass.open = false
	_gates.enabled = false


func _check_compass(called: String, way: WayWorld, camera: Camera3D, compass: WayGateCompass) -> void:
	var gates: WayGates = way.gates
	var steady: bool = true
	var turned: bool = true
	var nearest: bool = true
	var apart: bool = true
	var unknown: bool = true
	for number: int in [0, 1, 0]:
		for from: Vector3 in [Vector3(300.0, 60.0, 900.0), Vector3(-500.0, 0.0, -700.0), Vector3(100.0, 20.0, 1500.0)]:
			var place: Transform3D = gates.get_gate_transform(number)
			camera.global_position = way.keep_inside(place * from, 20.0)
			gates._last = Vector3.INF
			await _tick(2)
			place = gates.get_gate_transform(number)
			var p: Vector3 = camera.global_position
			var up: Vector3 = way.up_at(p)
			for turn: float in [0.0, -PI * 0.5, 0.4, PI]:
				camera.global_basis = Basis.looking_at((place.origin - p).slide(up), up).rotated(up, turn) # To the left, by this much.
				compass._wait = 0.0
				compass._process(0.0)
				var there: StringName = gates.where_to(number)
				var found: WayGateCompass.Mark = null
				for mark: WayGateCompass.Mark in compass._marks:
					if mark.there == there:
						found = mark
				nearest = nearest and found != null and found.number == number and compass._marks.size() == gates.leads_to.size()
				if found == null:
					continue
				steady = steady and (turn != 0.0 or absf(found.bearing) < 0.12)
				turned = turned and absf(angle_difference(found.bearing, turn)) < 0.12
				apart = apart and absf(found.distance - p.distance_to(place.origin)) < 0.12 * found.distance
				unknown = unknown and not found.known
	_check(nearest, "%s: it has the nearest gate to each world" % called)
	_check(steady, "%s: facing a gate, its marker is in the middle" % called)
	_check(turned, "%s: it slides the other way as you turn" % called)
	_check(unknown, "%s: they are all unknown" % called)
	_check(apart, "%s: and says how far it is" % called)
	# From far off, against looking at every gate there is about.
	var right_one: bool = true
	for k: int in 12:
		var angle: float = TAU * float(k) / 12.0
		var along: float = 60000.0 + float(k) * 4000.0 if way.settings.gate_count() == 0 else 0.0
		camera.global_position = way.keep_inside(way.point(angle, way.get_radius() - 300.0, along - way.get_origin()), 20.0)
		await _tick(2)
		compass._wait = 0.0
		compass._process(0.0)
		for mark: WayGateCompass.Mark in compass._marks:
			for n: int in range(maxi(mark.number - 4, 0), mark.number + 5):
				if gates.where_to(gates.fit_number(n)) == mark.there:
					right_one = right_one and compass._find_way(gates.fit_number(n), compass._where()).length() >= mark.distance - 0.1
	_check(right_one, "%s: also from far away" % called)


func _test_views() -> void:
	var about: Dictionary[StringName, String] = {&"ring": "seed 1"}
	var other: Dictionary[StringName, String] = {&"ring": "seed 2"}
	var picture: Image = Image.create_empty(192, 128, false, Image.FORMAT_RGB8)
	picture.fill(Color(0.2, 0.5, 0.8))
	var views: WayGateViews = WayGateViews.new(&"way", about)
	_check(views.is_unknown(0, &"ring") and views.find_link(0, &"ring") == -1, "a gate is unknown to begin with")
	views.keep(-4, &"ring", 12, picture)
	var shown: Image = await _fetch(views, -4)
	_check(shown != null and shown.get_width() == 192 and shown.has_mipmaps() and views.find_link(-4, &"ring") == 12, "once you came out of it, it shows a picture and leads back")
	_check(views.is_unknown(0, &"ring"), "the others stay unknown")
	WayGateViews.finish_saving()
	_forget()
	views = WayGateViews.new(&"way", about)
	shown = await _fetch(views, -4)
	_check(shown != null and absf(shown.get_pixel(50, 50).b - 0.8) < 0.03 and views.find_link(-4, &"ring") == 12, "it is still there after closing the game")
	shown = await _fetch(views, -4, 32)
	_check(shown != null and shown.get_width() == 96, "it is made smaller if that is set")
	_check(WayGateViews.new(&"way", other).is_unknown(-4, &"ring"), "with another seed it is unknown")
	views.keep(-4, &"ring", 13, picture)
	WayGateViews.finish_saving()
	_check(DirAccess.get_files_at(WayGateViews.folder).size() == 1, "a new picture takes the place of the old one")
	_forget()
	views = WayGateViews.new(&"way", about)
	var file: FileAccess = FileAccess.open(WayGateViews.folder.path_join(DirAccess.get_files_at(WayGateViews.folder)[0]), FileAccess.WRITE)
	file.store_string("no picture")
	file.close()
	shown = await _fetch(views, -4)
	_check(shown == null and views.is_unknown(-4, &"ring"), "with a damaged file it is unknown again (the error above is meant)")
	_clear_views()


## A gate you came out of shows the world behind it, and the one beside it does not.
func _check_views(scene: Node, known: int, unknown: int) -> void:
	var gates: WayGates = scene.get_node("Way").gates
	_check(gates.views.find_link(known, gates.where_to(known)) >= 0, "gate %d leads back" % known)
	if DisplayServer.get_name() != "headless":
		_check(gates.get_view(known) != null, "gate %d shows where you came from" % known)
	_check(gates.get_view(unknown) == null and gates.views.is_unknown(unknown, gates.where_to(unknown)), "gate %d is unknown" % unknown)


func _test_off() -> void:
	var scene: Node = load("res://demo/demo.tscn").instantiate()
	scene.get_node("Way/Sound").free() # It complains when it goes before its sounds are made.
	root.add_child(scene)
	var way: WayWorld = scene.get_node("Way")
	_check(way.gates == null and way.settings.gates == null and way.get_node("Gates").get_child_count() == 0, "off, none are made")
	scene.free()
	await process_frame


func _test_land(called: String, shared: WaySettings, width: float, with_seed: int = 1, opening: float = 30.0) -> void:
	var s: WaySettings = shared.duplicate()
	if width > 0.0:
		s.width = width
	s.seed = with_seed
	var before: WaySettings = s.duplicate()
	before.prepare()
	s.gates = WayGatePlan.new()
	s.gates.opening = opening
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
		other.gates.opening = opening
		other.prepare()
		var again: WayTown = other.gates.find(number, other)
		same = same and again.around == gate.around and again.along == gate.along and again.height == gate.height
		var home: Vector2 = s.gate_home(number)
		near = near and s.town_on(gate.site) == gate and Vector2(fposmod(gate.around - home.x + 5000.0, PI * s.width) - 5000.0, gate.along - home.y).length() < 2500.0
		near = near and s.gate_near(gate.around, gate.along) == number
		for k: int in 24:
			var out: Vector2 = Vector2.from_angle(TAU * float(k) / 24.0) * gate.radius * 0.91 * (1.0 if k % 2 == 0 else 0.5)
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
						clear = clear and place.length() > gate.radius * 0.91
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


## In Halcyon the ground is level and dry on both sides of the river, with nothing on it, and nothing changes further away.
func _test_wheel(width: float, opening: float) -> void:
	var s: WayWheelSettings = load("res://demo/wheel_settings.tres").duplicate()
	s.width = width
	var before: WayWheelSettings = s.duplicate()
	before.prepare()
	s.gates = WayGatePlan.new()
	s.gates.opening = s.fit_gate(opening)
	s.prepare()
	var level: bool = true
	var clear: bool = true
	var fits: bool = true
	var dry: bool = true
	var half: float = s.gates.opening * 0.5 * WayGatePlan.ROOM
	for number: int in 2:
		var gate: WayTown = s.gates.find(number, s)
		fits = fits and s.gate_near(gate.around, 0.0) == number and gate.along + half < s.get_foot()
		for k: int in 48:
			for share: float in [0.3, 0.6, 0.9, 0.99]:
				var out: Vector2 = Vector2.from_angle(TAU * float(k) / 48.0) * half * share + Vector2(0.0, gate.along)
				var profile: WayWheelProfile = WayWheelProfile.new(s, gate.around + out.x)
				dry = dry and (absf(out.y) > profile.river + 1.0 or gate.along == 0.0)
				level = level and (absf(out.y) < profile.river or absf(profile.height_at(out.y)) < 0.01)
		for area: int in WayWheelPlan.count_areas(s, 1.0):
			for item: WayWheelPlan.Item in WayWheelPlan.build(s, area, 1.0).items:
				var off: float = angle_difference(item.around / s.radius(), gate.around / s.radius()) * s.radius()
				clear = clear and Vector2(off, item.across - gate.along).length() > half + 5.0
	var untouched: bool = true
	var tidy: bool = true
	for k: int in 400:
		var around: float = s.get_length() * float(k) / 400.0
		var profile: WayWheelProfile = WayWheelProfile.new(s, around)
		for side: int in 2:
			if s.from_gate(around) > s.get_gate_room() * 2.2:
				untouched = untouched and profile.starts[side] == WayWheelProfile.new(before, around).starts[side]
			for i: int in profile.starts[side].size():
				tidy = tidy and profile.ends[side][i] > profile.starts[side][i] and (i == 0 or profile.starts[side][i] > profile.ends[side][i - 1]) and profile.ends[side][i] <= s.get_foot() + 0.01
	var called: String = "Halcyon at %d km, gates of %d m" % [roundi(width / 1000.0), roundi(s.gates.opening)]
	_check(fits, "%s: there is room for them" % called)
	_check(dry and (opening > 100.0 or s.get_gate_across() > 0.0), "%s: %s the river" % [called, "beside" if s.get_gate_across() > 0.0 else "astride"])
	_check(level, "%s: the ground is level under them" % called)
	_check(clear, "%s: no houses or bridges there" % called)
	_check(tidy, "%s: the terraces behind them are in order" % called)
	_check(untouched, "%s: elsewhere they are as they were" % called)


# ---------------------------------------------------------------- a gate of your own

## A scene with a moving part, particles and a script that notes what it is told, also on the root, where it outlives its world.
func _make_own(with_body: bool) -> PackedScene:
	var script: GDScript = GDScript.new()
	script.source_code = """extends Node3D
var told: Array = []
@onready var part: MeshInstance3D = $Part
func note(what: Array) -> void:
	told.append(what)
	var all: Array = get_tree().root.get_meta(&"told", [])
	all.append(what)
	get_tree().root.set_meta(&"told", all)
func fit_gate(opening: float) -> void: note(["fit", opening, part != null])
func set_destination(world: StringName, color: Color) -> void: note(["to", world, color])
func going_in(ahead: bool) -> void: note(["in", ahead, can_process()])
func coming_out(ahead: bool) -> void: note(["out", ahead, get_parent().transform.origin])
"""
	script.reload()
	var own: Node3D = Node3D.new()
	own.set_script(script)
	var part: MeshInstance3D = MeshInstance3D.new()
	part.name = "Part"
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = 150.0
	ring.outer_radius = 190.0
	part.mesh = ring
	part.rotation.x = PI * 0.5
	var sparks: GPUParticles3D = GPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.process_material = ParticleProcessMaterial.new()
	sparks.draw_pass_1 = QuadMesh.new()
	sparks.local_coords = true
	var player: AnimationPlayer = AnimationPlayer.new()
	player.name = "Player"
	var turning: Animation = Animation.new()
	turning.length = 10.0
	turning.loop_mode = Animation.LOOP_LINEAR
	var track: int = turning.add_track(Animation.TYPE_VALUE)
	turning.track_set_path(track, "Part:rotation")
	turning.track_insert_key(track, 0.0, Vector3(PI * 0.5, 0.0, 0.0))
	turning.track_insert_key(track, 10.0, Vector3(PI * 0.5, 0.0, TAU))
	var library: AnimationLibrary = AnimationLibrary.new()
	library.add_animation(&"turn", turning)
	player.add_animation_library(&"", library)
	player.autoplay = "turn"
	var parts: Array[Node] = [part, sparks, player]
	if with_body:
		var body: StaticBody3D = StaticBody3D.new()
		var solid: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(60.0, 40.0, 30.0)
		solid.shape = box
		solid.position.y = 170.0
		body.add_child(solid)
		parts.append_array([body, solid])
	for node: Node in parts:
		if node.get_parent() == null:
			own.add_child(node)
	for node: Node in parts:
		node.owner = own
	var scene: PackedScene = PackedScene.new()
	scene.pack(own)
	own.free()
	return scene


func _test_own() -> void:
	_gates.enabled = true
	_gates.opening = 300.0
	for with_body: bool in [false, true]:
		var called: String = "your own gate, solid by %s" % ("its bodies" if with_body else "its meshes")
		_gates.gate_scene = _make_own(with_body)
		root.set_meta(&"told", [])
		WayOptions.last_start = {}
		var scene: Node = load("res://demo/wheel.tscn").instantiate()
		scene.get_node("Loading").free()
		root.add_child(scene)
		current_scene = scene
		var gates: WayGates = scene.get_node("Way").gates
		var own: Node = gates._gates[0].get_child(0)
		_check(own.told == [["fit", 300.0, true], ["to", &"way", _gates.way_color]], "%s: told its size, where it leads and the colour, once it is ready" % called)
		_check(gates._gates[1].get_child(0).told[1] == ["to", &"ring", _gates.ring_color], "%s: so is the other, which leads elsewhere" % called)
		var turned: float = own.part.rotation.z
		await _tick(30)
		_check(own.part.rotation.z > turned and own.get_node("Sparks").emitting, "%s: its animation and particles go on" % called)
		scene.get_node("FlyCamera").global_transform = gates.get_gate_transform(0) * Transform3D(Basis.IDENTITY, Vector3(0.0, 20.0, 100.0))
		await _tick(4)
		var place: Transform3D = gates.get_gate_transform(0)
		var end: Vector3 = place.affine_inverse() * gates.stop_move(place * Vector3(0.0, 170.0, 80.0), place * Vector3(0.0, 170.0, -80.0), 3.0)
		_check(end.z > 14.0, "%s: the camera stops at it (%s)" % [called, end])
		if with_body:
			current_scene = null
			scene.free()
			continue
		root.set_meta(&"told", [])
		await _go_through(scene, 0, true)
		var told: Array = root.get_meta(&"told")
		_check(told == [["in", true, true]], "%s: told that someone goes in, and still moving (%s)" % [called, told])
		await process_frame
		current_scene = null
		scene = await _arrive()
		told = root.get_meta(&"told").filter(func(what: Array) -> bool: return what[0] == "out")
		gates = scene.get_node("Way").gates
		_check(told.size() == 1 and told[0][1] and (told[0][2] as Vector3).distance_to(gates.get_gate_transform(1).origin) < 1.0, "%s: the one there is told that someone comes out" % called)
		current_scene = null
		scene.free()
	_gates.gate_scene = null
	_gates.opening = 30.0
	# The built-in scene, here and in another world.
	for called: String in ["demo", "wheel"]:
		var scene: Node = load("res://demo/%s.tscn" % called).instantiate()
		scene.get_node("Loading").free()
		root.add_child(scene)
		var way: WayWorld = scene.get_node("Way")
		var own: Node3D = way.gates._gates[0].get_child(0)
		var lit: bool = true
		for part: MeshInstance3D in own.find_children("*", "MeshInstance3D", true, false):
			var rim: ShaderMaterial = part.material_override
			lit = lit and rim in way.get_materials() and rim.get_shader_parameter("rim_color") == _gates.color_of(way.gates.where_to(0)) and rim.get_shader_parameter("in_wheel") == (called == "wheel")
		_check(own.scene_file_path.ends_with("way_gate.tscn") and is_equal_approx(own.scale.x, 1.0) and own.get_child_count() == 3, "%s: without one, the built-in scene stands there" % called)
		_check(lit, "%s: with the world's light, and the colour of where it leads" % called)
		_check(way.gates._solid.size() == 2, "%s: the ring and plinth are solid, the lights are not" % called)
		scene.free()
	_gates.enabled = false
	WayOptions.last_start = {}
	await process_frame


# ---------------------------------------------------------------- solid

## Waits for physics frames.
func _tick(count: int) -> void:
	for i: int in count:
		await physics_frame


func _test_solid(called: String, opening: float) -> void:
	_gates.enabled = true
	_gates.opening = opening
	WayOptions.last_start = {}
	var scene: Node = load("res://demo/%s.tscn" % called).instantiate()
	for child: String in ["Loading", "Autoplay", "GateTravel"]:
		if scene.has_node(child):
			scene.get_node(child).free()
	root.add_child(scene)
	current_scene = scene
	var way: WayWorld = scene.get_node("Way")
	var gates: WayGates = way.gates
	var camera: Camera3D = scene.get_node("FlyCamera")
	var walker: CharacterBody3D = camera.walker
	var glider: CharacterBody3D = camera.glider
	called = "%s, %d m" % [called, roundi(opening)]
	var place: Transform3D = gates.get_gate_transform(0)
	camera.global_transform = place * Transform3D(Basis.IDENTITY, Vector3(0.0, 20.0, 100.0))
	await _tick(4)
	place = gates.get_gate_transform(0) # The world may have moved.
	var r: float = gates.get_opening() * 0.5
	# Flying at the ring stops you, at any speed. Through the opening it does not.
	for speed: float in [3.0, 60.0, 400.0]:
		var p: Vector3 = Vector3(0.0, r * 1.15, 40.0)
		for i: int in ceili(100.0 / speed) + 2:
			p = place.affine_inverse() * gates.stop_move(place * p, place * (p + Vector3(0.0, 0.0, -speed)), 3.0)
		_check(p.z > r * 0.1 or Vector2(p.x, p.y - r * 1.15).length() > r * 0.1, "%s: the camera does not fly through the ring at %d m a frame (%s)" % [called, roundi(speed), p])
	var free: Vector3 = place * Vector3(10.0, 0.0, -300.0)
	_check(gates.stop_move(place * Vector3(10.0, 0.0, 300.0), free, 3.0) == free, "%s: it does fly through the opening" % called)
	# Walking up the side of the plinth, onto it and through.
	gates.entered.connect(func(_number: int, _ahead: bool) -> void: walker.set_meta(&"through", true))
	camera.global_transform = place * Transform3D(Basis.IDENTITY, Vector3(r * 0.36, -r * WayGates.SUNK + 12.0, r * 1.75))
	gates._last = Vector3.INF # Put there, not flown.
	camera.set_walking(true)
	walker.set_physics_process(false)
	var from: Vector3 = place.affine_inverse() * walker.global_position
	var least: float = INF
	for i: int in 60 * 40:
		await physics_frame
		camera.global_basis = gates.get_gate_transform(0).basis
		walker.step(Vector2(0.0, 4.0 if i > 180 else 0.0), false, 1.0 / 60.0)
		var here: Vector3 = gates.get_gate_transform(0).affine_inverse() * walker.global_position
		if here.z < r * 1.2:
			least = minf(least, here.y + r * WayGates.SUNK)
		if walker.has_meta(&"through"):
			break
	var there: Vector3 = gates.get_gate_transform(0).affine_inverse() * walker.global_position
	_check(walker.has_meta(&"through"), "%s: you can walk up the plinth and through the gate (from %s to %s)" % [called, from, there])
	_check(least > WayGateModel.get_deck(r * 2.0) - 0.1 and least < WayGateModel.get_deck(r * 2.0) + 1.5, "%s: on top of the plinth (%.2f m up)" % [called, least])
	camera.set_walking(false)
	walker.set_physics_process(true)
	# The glider bounces off the ring.
	place = gates.get_gate_transform(0)
	camera.set_gliding(true)
	glider.set_physics_process(false)
	glider.launch(place * Vector3(0.0, r * 1.16, 60.0), place.basis * Vector3.FORWARD, place.basis.y, 30.0)
	var nearest: float = INF
	for i: int in 180:
		await physics_frame
		glider.step(0.0, 0.0, 0.0, 1.0 / 60.0)
		var here: Vector3 = gates.get_gate_transform(0).affine_inverse() * glider.global_position
		if Vector2(here.x, here.y).length() > r * 1.02:
			nearest = minf(nearest, here.z)
	_check(nearest > r * 0.075, "%s: the glider does not go through the ring (%.1f m)" % [called, nearest])
	camera.set_gliding(false)
	_gates.enabled = false
	_gates.opening = 30.0
	current_scene = null
	scene.free()
	await process_frame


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
	if camera.is_walking() or camera.is_gliding():
		camera.change_walking()
		await process_frame
	camera.set_process(false)
	var way_on: float = -1.0 if ahead else 1.0
	var turn: Basis = Basis.from_euler(Vector3(0.1, (0.0 if ahead else PI) + 0.2, 0.0))
	gates._last = Vector3.INF # Put there, not flown.
	var gone: Array[bool] = [false]
	gates.entered.connect(func(_number: int, _ahead: bool) -> void: gone[0] = true)
	var last: Transform3D = Transform3D.IDENTITY
	for i: int in 60:
		last = Transform3D(turn, Vector3(3.0, -2.0, -way_on * (120.0 - float(i) * 5.0)))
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
		camera.global_transform = gates.get_gate_transform(0) * Transform3D(Basis.IDENTITY, Vector3(19.0, 0.0, 50.0 - float(i) * 5.0))
		await process_frame
	_check(missed[0], "flying past beside one is not going through")
	gates.entered.disconnect(on_missed)
	camera.speed = 470.0

	var began: int = Time.get_ticks_msec()
	var place: Transform3D = await _go_through(scene, 0, true)
	await process_frame
	current_scene = null
	scene = await _arrive()
	_check(scene.name == "Ringworld", "it leads to the Ringworld")
	_check(Time.get_ticks_msec() - began >= int(_gates.trip_time * 1000.0), "the trip takes at least as long as is set")
	_check_arrival(scene, 0, place, 7)
	_check_views(scene, 0, 1)
	_check(is_equal_approx(scene.get_node("FlyCamera").speed, 470.0), "just as fast")
	_check(not paused and not root.disable_3d, "the game goes on")

	place = await _go_through(scene, 0, false)
	await process_frame
	current_scene = null
	scene = await _arrive()
	_check(scene.name == "Demo", "and back to the Way")
	_check_arrival(scene, 0, place, 7)
	_check_views(scene, 0, 1)
	_check(scene.get_node("Way").settings.width == 30000.0, "it is as wide as it was")
	_check(scene.get_node("Autoplay").phase == 2, "the flight at the start does not begin")
	_check(int(WayOptions.last_start[&"world"]) == WayOptions.World.WAY, "the title page knows which world you are in")

	# A ring has only so many gates, so a far one of the Way shares one: back at the right one all the same.
	var far: int = 80
	place = await _go_through(scene, far, true)
	await process_frame
	current_scene = null
	scene = await _arrive()
	_check_arrival(scene, scene.get_node("Way").gates.find_number(&"way", 40), place, 7)
	place = await _go_through(scene, scene.get_node("Way").gates.find_number(&"way", 40), false)
	await process_frame
	current_scene = null
	scene = await _arrive()
	_check_arrival(scene, far, place, 7)

	# To Halcyon and back, on foot, and on from there in the glider.
	var width: float = 30000.0
	for way_there: String in ["on foot", "gliding"]:
		camera = scene.get_node("FlyCamera")
		var there: Dictionary = await _carry_through(scene, 1, way_there == "on foot")
		await process_frame
		current_scene = null
		scene = await _arrive()
		_check(scene.name == "Halcyon", "%s to Halcyon" % way_there)
		_check(scene.get_node("Way").settings.width == 8000.0, "which has its own size")
		await _check_going(scene, 0, there, way_there)
		there = await _carry_through(scene, 0, way_there == "on foot")
		await process_frame
		current_scene = null
		scene = await _arrive()
		_check(scene.name == "Demo" and scene.get_node("Way").settings.width == width, "and back to the Way, as wide as it was")
		await _check_going(scene, 1, there, way_there)
	# From Halcyon's far gate to the Ringworld.
	place = await _go_through(scene, 1, true)
	await process_frame
	current_scene = null
	scene = await _arrive()
	place = await _go_through(scene, 1, true)
	await process_frame
	current_scene = null
	scene = await _arrive()
	_check(scene.name == "Ringworld", "from Halcyon's other gate to the Ringworld")
	_check(scene.get_node("Way").gates.where_to(1) == &"wheel", "out of the gate that leads back")
	_check_arrival(scene, 1, place, 7)
	_check(WayOptions.last_start[&"width"] == width, "the title page still knows the size of the Way")
	scene.free()
	_gates.enabled = false



## Walks or glides through a gate, and says how: place and velocity, seen from the gate.
func _carry_through(scene: Node, number: int, on_foot: bool) -> Dictionary:
	var camera: Camera3D = scene.get_node("FlyCamera")
	var gates: WayGates = scene.get_node("Way").gates
	if camera.is_walking() or camera.is_gliding():
		camera.change_walking()
	gates._last = Vector3.INF
	var r: float = gates.get_opening() * 0.5
	camera.global_transform = gates.get_gate_transform(number) * Transform3D(Basis.IDENTITY, Vector3(5.0, -r * WayGates.SUNK + 4.0, 12.0) if on_foot else Vector3(5.0, 10.0, 60.0))
	await _tick(3)
	var place: Transform3D = gates.get_gate_transform(number)
	var body: CharacterBody3D = camera.walker if on_foot else camera.glider
	if on_foot:
		camera.set_walking(true)
	else:
		camera.go_on_gliding(place * Vector3(5.0, 10.0, 60.0), place.basis * Vector3(0.0, 0.0, -40.0), place.basis.y, 0.0)
	body.set_physics_process(false)
	var gone: Array[bool] = [false]
	gates.entered.connect(func(_number: int, _ahead: bool) -> void: gone[0] = true)
	var last: Dictionary = {}
	for i: int in 60 * 20:
		await physics_frame
		if gone[0] or not is_instance_valid(gates):
			break
		place = gates.get_gate_transform(number)
		if on_foot:
			camera.global_basis = place.basis
			body.step(Vector2(0.0, 1.0 if i > 60 else 0.0), false, 1.0 / 60.0)
		else:
			body.step(0.3, 0.0, 0.0, 1.0 / 60.0)
		last = {"at": place.affine_inverse() * body.global_position, "velocity": place.basis.inverse() * body.velocity}
	_check(gone[0], "gate %d is gone through %s" % [number, "on foot" if on_foot else "gliding"])
	return last


func _check_going(scene: Node, number: int, there: Dictionary, how: String) -> void:
	var way: WayWorld = scene.get_node("Way")
	var camera: Camera3D = scene.get_node("FlyCamera")
	var on_foot: bool = how == "on foot"
	_check(camera.is_walking() == on_foot and camera.is_gliding() == not on_foot, "still %s" % how)
	var body: CharacterBody3D = camera.walker if on_foot else camera.glider
	var place: Transform3D = way.gates.get_gate_transform(number)
	var at: Vector3 = place.affine_inverse() * body.global_position
	var velocity: Vector3 = place.basis.inverse() * body.velocity
	_check(absf(at.x - there.at.x) < 5.0 and at.z < -15.0 and at.z > -70.0, "past gate %d (%s)" % [number, at])
	if on_foot:
		await _tick(90)
		var up: float = (place.affine_inverse() * body.global_position).y + way.gates.get_opening() * 0.5 * WayGates.SUNK
		_check(body.is_on_floor() and absf(up - WayGateModel.get_deck(way.gates.get_opening())) < 0.6, "standing on its plinth (%.2f m up)" % up)
	else:
		_check(velocity.distance_to(there.velocity) < 6.0, "just as fast the same way (%s, was %s)" % [velocity, there.velocity])


func _check_arrival(scene: Node, number: int, place: Transform3D, with_seed: int) -> void:
	var way: WayWorld = scene.get_node("Way")
	var camera: Camera3D = scene.get_node("FlyCamera")
	var there: Transform3D = way.gates.get_gate_transform(number).affine_inverse() * camera.global_transform
	_check(way.settings.seed == with_seed, "the same seed")
	_check(Vector2(there.origin.x - place.origin.x, there.origin.y - place.origin.y).length() < 1.0 and absf(there.origin.z) > 30.0 and absf(there.origin.z) < 60.0
			and signf(there.origin.z) == signf(place.basis.z.z) * -1.0, "out of gate %d, on the far side of it (%s)" % [number, there.origin])
	_check(there.basis.z.angle_to(place.basis.z) < 0.02 and there.basis.y.angle_to(place.basis.y) < 0.02, "looking the same way")
	_check(camera.global_position.length() < 20000.0 or way is WayRing, "near the scene's origin")
