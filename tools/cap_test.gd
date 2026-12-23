extends SceneTree
## Checks the end cap: nothing gets through the rock, the opening lets you in as far as the end of the
## passage, that still holds after the world moves back, balls stay inside it, walking starts in front
## of it, everything drawn is behind where you are stopped, a closed cap stays closed, and your own
## scenes are placed and told their sizes.
## Run: godot --headless --path . -s tools/cap_test.gd

var _failed: bool = false


func _init() -> void:
	_run()


func _check(what: String, passed: bool) -> void:
	print("%s: %s" % ["ok" if passed else "WRONG", what])
	_failed = _failed or not passed


## A world with nothing but land and an end cap, watched from inside the first few kilometres.
func _make(cap: WayEndCap) -> WayWorld:
	var way: WayWorld = WayWorld.new()
	way.max_lod = 0
	way.view_distance = 8000.0
	var camera: Camera3D = Camera3D.new()
	camera.name = "Camera"
	camera.position = Vector3(0.0, -300.0, 2500.0)
	way.target = camera
	way.add_child(camera)
	way.add_child(cap)
	root.add_child(way)
	return way


func _built(cap: WayEndCap) -> void:
	await process_frame
	while cap._task >= 0:
		await process_frame


## A scene whose root has one method, which keeps what it is called with.
func _slot(method: String) -> PackedScene:
	var script: GDScript = GDScript.new()
	script.source_code = "extends Node3D\nvar told: float = 0.0\nfunc %s(size: float) -> void:\n\ttold = size\n" % method
	script.reload()
	var node: Node3D = Node3D.new()
	node.set_script(script)
	var scene: PackedScene = PackedScene.new()
	scene.pack(node)
	node.free()
	return scene


func _run() -> void:
	var cap: WayEndCap = WayEndCap.new()
	var way: WayWorld = _make(cap)
	way.add_child(WayPhysics.new())
	await _built(cap)
	var most: float = WayCapBuilder.clear_radius(cap.opening_radius)
	var far: float = -cap.passage_length
	var p: Vector3 = way.keep_inside(Vector3(3000.0, 0.0, 100.0), 10.0)
	_check("rock stops you %.0f m down the Way" % p.z, is_equal_approx(p.z, cap.rock_depth + 10.0) and p.x == 3000.0)
	p = way.keep_inside(Vector3(0.0, 300.0, -2000.0), 10.0)
	_check("the opening lets you in", p.is_equal_approx(Vector3(0.0, 300.0, -2000.0)))
	p = way.keep_inside(Vector3(0.0, most + 20.0, -2000.0), 10.0)
	_check("the passage wall stops you at %.0f m from the line" % p.y, is_equal_approx(p.y, most - 10.0) and p.z == -2000.0)
	p = way.keep_inside(Vector3(0.0, 0.0, -90000.0), 10.0)
	_check("the passage ends at %.0f m" % p.z, is_equal_approx(p.z, far + 10.0))

	# Every point drawn is behind where a camera is stopped: from straight ahead, and from the line.
	var inside: int = 0
	for mesh: Mesh in [(cap.get_node("Rock") as MeshInstance3D).mesh, (cap.get_node("Works") as MeshInstance3D).mesh]:
		for v: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var r: float = WayFrame.radius_of(v)
			if r > most + 1.0 and v.z > 0.0 and way.keep_off_start(v + Vector3.FORWARD, 0.0).is_equal_approx(v + Vector3.FORWARD):
				inside += 1
			elif r < most - 1.0:
				inside += 1
	_check("%d points of the cap stick out past that" % inside, inside == 0)

	# Fly from the land into the passage in frame-sized steps. Sliding along the edge adds to a step, but it
	# never throws you anywhere.
	var at: Vector3 = Vector3(0.0, -1800.0, 3000.0)
	var jump: float = 0.0
	for i: int in 400:
		var next: Vector3 = way.keep_inside(at + (Vector3(0.0, 0.0, far) - at).normalized() * 40.0, 3.0)
		jump = maxf(jump, next.distance_to(at))
		at = next
	_check("flown in to %.0f m, longest step %.0f m of 40" % [at.z, jump], at.z < far + 50.0 and jump < 60.0)

	var ball: RigidBody3D = RigidBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	ball.add_child(shape)
	ball.position = Vector3(0.0, -800.0, -1000.0)
	ball.linear_velocity = Vector3(0.0, -80.0, -30.0)
	way.add_child(ball)
	for i: int in 240:
		await physics_frame
	_check("a ball thrown at the passage wall is %.0f m from the line" % WayFrame.radius_of(ball.position),
			WayFrame.radius_of(ball.position) <= most + 2.0 and ball.position.z < -1000.0)

	# Walking starts on land, so from the passage you come down in front of the cap.
	var walker: CharacterBody3D = CharacterBody3D.new()
	walker.set_script(load("res://demo/walker.gd"))
	walker.way = way
	walker.camera = way.get_node("Camera")
	walker.camera.position = Vector3(0.0, -300.0, -2000.0)
	way.add_child(walker)
	walker.start()
	_check("walking from the passage starts %.0f m down the Way" % walker.position.z, walker.position.z >= cap.rock_depth)
	walker.stop()
	walker.free()

	way.get_node("Camera").position.z = 9000.0
	await process_frame
	await process_frame
	var back: float = way.get_origin()
	p = way.keep_inside(Vector3(0.0, 0.0, -90000.0), 10.0)
	_check("world moved back %.0f m: cap and passage went with it" % back, back > 0.0
			and is_equal_approx(cap.position.z, -back) and is_equal_approx(way.get_along(p), far + 10.0))
	way.queue_free()
	await process_frame

	cap = WayEndCap.new()
	cap.opening_radius = 0.0
	way = _make(cap)
	await _built(cap)
	p = way.keep_inside(Vector3(0.0, 0.0, -100.0), 10.0)
	_check("closed, it stops you at the centre too, and has no stonework",
			is_equal_approx(p.z, cap.rock_depth + 10.0) and not cap.has_node("Works") and not cap.has_node("ChamberLight"))
	way.queue_free()
	await process_frame

	cap = WayEndCap.new()
	cap.chamber_scene = _slot("fit_opening")
	way = _make(cap)
	await _built(cap)
	var chamber: Node3D = cap.get_child(0)
	_check("your chamber is at %.0f m, told %.0f m" % [chamber.position.z, chamber.get("told")],
			chamber.position.z == far and chamber.get("told") == cap.opening_radius and not cap.has_node("ChamberLight"))
	way.queue_free()
	await process_frame

	cap = WayEndCap.new()
	cap.cap_scene = _slot("fit_way")
	way = _make(cap)
	await process_frame
	_check("your cap is told %.0f m, and replaces the built-in one" % cap.get_child(0).get("told"),
			cap.get_child(0).get("told") == way.get_radius() and cap.get_child_count() == 1)
	way.queue_free()
	await process_frame
	print("CAP TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
