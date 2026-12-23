extends SceneTree
## Checks the city: it is as wide as its size says, stays put when parked, moves at its speed, keeps
## its place when the world moves back, stops at the start, and the gap in the line stays on it.
## Run: godot --headless --path . -s tools/city_test.gd

var _failed: bool = false


func _init() -> void:
	_run()


func _check(what: String, passed: bool) -> void:
	print("%s: %s" % ["ok" if passed else "WRONG", what])
	_failed = _failed or not passed


## Metres across the placeholder, tip to tip. (With no display Godot keeps no MultiMesh to measure.)
func _across(placeholder: WayCityPlaceholder) -> float:
	var most: float = 0.0
	for t: Transform3D in placeholder._transforms:
		most = maxf(most, 2.0 * WayFrame.radius_of(t.origin + t.basis.y * 0.5))
	return most


func _run() -> void:
	var way: WayWorld = WayWorld.new()
	way.max_lod = 0
	way.view_distance = 8000.0
	var camera: Camera3D = Camera3D.new()
	way.target = camera
	var line: WayLight = WayLight.new()
	way.add_child(line)
	var city: WayCity = load("res://city/city.tscn").instantiate()
	way.add_child(city)
	camera.position = Vector3(0.0, -3000.0, 2500.0)
	root.add_child(camera)
	root.add_child(way)
	await process_frame
	for size: float in [100.0, 300.0, 1000.0, 3000.0]:
		city.size = size
		var across: float = _across(city.get_node("Buildings/CityModel/Placeholder"))
		_check("size %.0f m is %.0f m across" % [size, across], absf(across - size) < size * 0.01)
	city.size = 1000.0

	for i: int in 10:
		await process_frame
	_check("parked at %.0f m" % city.along, city.along == 10000.0 and way.get_along(city.global_position) == 10000.0)

	camera.position.z = 9000.0 # Far enough for the world to move back.
	await process_frame
	await process_frame
	_check("world moved back %.0f m, city still at %.0f m" % [way.get_origin(), way.get_along(city.global_position)],
		way.get_origin() > 0.0 and absf(way.get_along(city.global_position) - 10000.0) < 0.01)
	var gap: Vector4 = (line.line_material as ShaderMaterial).get_shader_parameter("line_gap")
	_check("gap in the line is on the city, %.0f m long" % (gap.y * 2.0), absf(gap.x - city.global_position.z) < 0.01 and gap.y == 500.0 and gap.w == 1.0)

	city.set_physics_process(false) # Step it by hand: the clock is not to be trusted here.
	city.moving = true
	city.speed = 100.0
	for i: int in 60:
		city._physics_process(1.0 / 60.0)
	city._process(0.0)
	gap = (line.line_material as ShaderMaterial).get_shader_parameter("line_gap")
	_check("moved %.1f m in a second at 100 m/s, with the gap" % (city.along - 10000.0),
		absf(city.along - 10100.0) < 0.1 and absf(gap.x - city.global_position.z) < 0.01)
	city.speed = -1000.0
	for i: int in 1200:
		city._physics_process(1.0 / 60.0)
	city._process(0.0)
	_check("going back, it stops %.0f m from the start" % city.along, city.along == 500.0)

	way.remove_child(city)
	gap = (line.line_material as ShaderMaterial).get_shader_parameter("line_gap")
	_check("without the city there is no gap", gap.w == 0.0)
	city.free()
	print("CITY TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
