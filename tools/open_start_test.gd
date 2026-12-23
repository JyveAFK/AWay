extends SceneTree
## Checks the Way without its end cap (end_cap off on WayWorld): flying back past where the start was there is always
## ground, drawn once, with towns and trees; cells on both sides of it agree; what is solid there is what is drawn; and
## nothing holds you, the city, the line or the light at the start. Then that all of it still stops there with the cap.
## Run: godot --headless --path . -s tools/open_start_test.gd

const _SPEED: float = 2400.0 # Metres per second.

var _failed: bool = false


func _init() -> void:
	_run()


func _check(what: String, passed: bool) -> void:
	print("%s: %s" % ["ok" if passed else "WRONG", what])
	_failed = _failed or not passed


func _settings(endless: bool) -> WaySettings:
	var s: WaySettings = WaySettings.new()
	s.endless = endless
	s.prepare()
	return s


func _count_towns(s: WaySettings, from: int, to: int) -> int:
	var count: int = 0
	for l: int in range(from, to):
		for a: int in s.town_sites_around():
			count += int(s.town_on(Vector2i(a, l)) != null)
	return count


func _placer(s: WaySettings) -> WayTreePlacer:
	var placer: WayTreePlacer = WayTreePlacer.new()
	placer.fields = WayFields.new(s)
	placer.crowns = PackedFloat32Array([0.25, 0.4, 0.5])
	placer.shade_lod = 6
	return placer


## Cells on both sides of the start have the same edge: heights, colours and the shade under trees.
func _test_edges(s: WaySettings) -> void:
	var placer: WayTreePlacer = _placer(s)
	var indices: PackedInt32Array = WayCellBuilder.make_indices(48)
	var size: float = s.cell_size() / 64.0
	var checked: int = 0
	var dark: int = 0
	var apart: Vector3 = Vector3.ZERO # Metres, colour, shade.
	for a: int in s.cells_around() << 6:
		var middle: Vector2 = s.wall_point((float(a) + 0.5) * size)
		if checked >= 10 or s.forest_cover(s.moisture_at(middle.x, middle.y, 0.0), s.height_at(middle.x, middle.y, 0.0), 1.0) < 0.3:
			continue
		checked += 1
		var behind: Array = (WayCellBuilder.build(s, Vector3i(6, a, -1), 48, indices, null, placer).mesh as ArrayMesh).surface_get_arrays(0)
		var ahead: Array = (WayCellBuilder.build(s, Vector3i(6, a, 0), 48, indices, null, placer).mesh as ArrayMesh).surface_get_arrays(0)
		for k: int in 49:
			var v: int = 48 * 49 + k
			var off: Vector3 = behind[Mesh.ARRAY_VERTEX][v] - ahead[Mesh.ARRAY_VERTEX][k] - Vector3(0.0, 0.0, size)
			var tint: Color = behind[Mesh.ARRAY_COLOR][v] - ahead[Mesh.ARRAY_COLOR][k]
			var shade: float = ahead[Mesh.ARRAY_CUSTOM1][k * 4 + 3]
			dark += int(shade > 0.1)
			apart = apart.max(Vector3(off.length(), maxf(maxf(absf(tint.r), absf(tint.g)), maxf(absf(tint.b), absf(tint.a))), absf(behind[Mesh.ARRAY_CUSTOM1][v * 4 + 3] - shade)))
	_check("%d pairs of cells agree at the start: %.3f m, colour %.3f and shade %.3f apart (%d dark points)" % [checked, apart.x, apart.y, apart.z, dark],
		checked > 3 and dark > 10 and apart.x < 0.05 and apart.y < 0.02 and apart.z < 0.01)


## Behind the start too, a coarse cell holds only trees that its smaller cells hold.
func _test_trees(s: WaySettings) -> void:
	var placer: WayTreePlacer = _placer(s)
	var total: int = 0
	var lost: int = 0
	for n: int in 12:
		var key: Vector3i = Vector3i(4, (n * 5) % (s.cells_around() << 4), -1 - n * 3)
		var fine: Dictionary = {}
		for q: int in 4:
			fine.merge(_trees_in(s, placer, Vector3i(5, key.y * 2 + (q & 1), key.z * 2 + (q >> 1))))
		for at: Vector2i in _trees_in(s, placer, key):
			total += 1
			lost += int(not fine.has(at))
	_check("%d trees behind the start, %d of them not in the smaller cells" % [total, lost], total > 200 and lost == 0)


func _trees_in(s: WaySettings, placer: WayTreePlacer, key: Vector3i) -> Dictionary:
	var out: Dictionary = {}
	var size: float = s.cell_size() / float(1 << key.x)
	for buffer: PackedFloat32Array in placer.place(s, key, 1, PackedFloat32Array(), true):
		for b: int in range(0, buffer.size(), placer.stride):
			var around: float = (float(key.y) + 0.5) * size + atan2(buffer[b + 3], s.radius() - buffer[b + 7]) * s.radius()
			out[Vector2i(roundi(around * 2.0), roundi((float(key.z) * size + buffer[b + 11]) * 2.0))] = true
	return out


## Solid trees and buildings behind the start stand where they are drawn: over ground of the right height, in the tile.
func _test_solids(way: WayWorld) -> void:
	var s: WaySettings = way.settings
	var town: WayTown = null
	for l: int in range(-1, -30, -1):
		for a: int in s.town_sites_around():
			if town == null:
				town = s.town_on(Vector2i(a, l))
	var physics: WayPhysics = way.physics
	physics._prepare_solids()
	var size: float = physics._tile_size
	var found: Array[int] = [0, 0] # Triangles in the town's middle tile, and in forest.
	var outside: int = 0
	var places: Array[Vector2] = [Vector2(town.around, town.along)]
	for k: int in 3000: # Then the first forest there is.
		var at: Vector2 = Vector2(WayHash.unit(k, 1, 5) * TAU * s.radius(), -300.0 - WayHash.unit(k, 2, 5) * 20000.0)
		var wall: Vector2 = s.wall_point(at.x)
		if s.forest_cover(s.moisture_at(wall.x, wall.y, at.y), s.height_at(wall.x, wall.y, at.y), 1.0) > 0.9:
			places.append(at)
			break
	for i: int in places.size():
		for step: int in 6: # A few tiles in a row: one alone can be empty.
			var key: Vector2i = Vector2i(posmod(floori(places[i].x / size) + step, physics._tiles_around), floori(places[i].y / size))
			var faces: PackedVector3Array = physics._solids.gather(s, key, size, way.get_levels(), s)
			@warning_ignore("integer_division")
			found[i] += faces.size() / 3
			for p: Vector3 in faces:
				var ground: float = s.height((float(key.x) + 0.5) * size / s.radius() + atan2(p.x, s.radius() - p.y), float(key.y) * size + p.z)
				var above: float = s.radius() - Vector2(p.x, s.radius() - p.y).length() - ground
				outside += int(p.z < -60.0 or p.z > size + 60.0 or above < -30.0 or above > 80.0)
	_check("solid behind the start: %d triangles in a town at %.0f m, %d in forest, %d of the corners out of place" % [found[0], town.along, found[1], outside],
		found[0] > 0 and found[1] > 0 and outside == 0)


func _run() -> void:
	var open: WaySettings = _settings(true)
	var closed: WaySettings = _settings(false)
	_check("the land in front of the start is the same", is_equal_approx(open.height(0.7, 9000.0), closed.height(0.7, 9000.0)))
	var towns_behind: int = _count_towns(open, -20, 0)
	_check("%d towns in the 70 km behind the start, %d with the cap" % [towns_behind, _count_towns(closed, -20, 0)], towns_behind > 5 and _count_towns(closed, -20, 0) == 0)
	_test_edges(open)
	_test_trees(open)

	var way: WayWorld = WayWorld.new()
	way.end_cap = false
	way.settings = WaySettings.new()
	way.view_distance = 30000.0
	var camera: Camera3D = Camera3D.new()
	way.target = camera
	var towns: WayTowns = WayTowns.new()
	var cap: WayEndCap = WayEndCap.new()
	var light: WayLight = WayLight.new()
	var city: WayCity = load("res://city/city.tscn").instantiate()
	for part: Node3D in [WayWater.new(), WayTrees.new(), towns, cap, light, WayPhysics.new(), city]:
		way.add_child(part)
	camera.position = way.point(0.0, 4000.0, 6000.0)
	root.add_child(camera)
	root.add_child(way)
	await process_frame
	while way.is_loading():
		await process_frame
	_check("no cap is made", cap.get_child_count() == 0 and not cap.is_loading() and way.get_passage_length() == 0.0)
	var doubles: int = 0
	var gaps: int = 0
	for frame: int in 900:
		camera.global_position.z -= _SPEED / 60.0
		await create_timer(0.0166).timeout # Real time, so the worker threads get a fair 60 fps.
		var covered: bool = false
		for key: Vector3i in way._nodes:
			if not way._nodes[key].visible:
				continue
			var k: Vector3i = key
			while k.x > 0:
				k = WayWorld._parent(k)
				doubles += int(way._nodes.has(k) and way._nodes[k].visible)
			var size: float = way.settings.cell_size() / float(1 << key.x)
			covered = covered or (key.y == floori(fposmod(way.angle_of(camera.global_position), TAU) * way.get_radius() / size)
				and key.z == floori(way.get_along(camera.global_position) / size))
		gaps += int(not covered)
	var along: float = way.get_along(camera.global_position)
	_check("flew back to %.0f m: %d cells drawn twice, %d frames with no ground" % [along, doubles, gaps], along < -29000.0 and doubles == 0 and gaps == 0 and way.get_origin() < 0.0)
	while way.is_loading() or towns.is_loading():
		await process_frame
	_check("%d buildings near there" % towns.get_building_count(), towns.get_building_count() > 0)
	var p: Vector3 = way.point(0.4, 2000.0, -50000.0)
	_check("nothing holds you back", way.keep_off_start(p, 10.0) == p and way.keep_inside(p, 10.0) == p)
	var line: Transform3D = light._line.transform
	_check("the line goes on behind you", line.origin.z - line.basis.y.length() * 0.5 < camera.global_position.z - 29000.0)
	_check("the light and the far haze too", way.ground_material.get_shader_parameter("way_begins") < -1.0e8 and way._far_ends[0].visible)
	city.along = -12000.0
	await physics_frame
	await process_frame
	_check("the city can go there", city.along == -12000.0)
	_test_solids(way)
	way.free()

	way = WayWorld.new()
	way.settings = WaySettings.new()
	way.max_lod = 0
	way.view_distance = 8000.0
	way.target = camera
	way.add_child(WayEndCap.new())
	camera.global_position = Vector3(0.0, -4000.0, 1500.0)
	root.add_child(way)
	for i: int in 3:
		await process_frame
	var behind: int = 0
	for key: Vector3i in way._base:
		behind += int(key.z < 0)
	p = way.point(0.4, 3000.0, -500.0)
	_check("with the cap on, no land behind it, and you are kept out of it", behind == 0 and way.keep_off_start(p, 10.0).z > 0.0
		and is_equal_approx(way.ground_material.get_shader_parameter("way_begins"), -way.get_origin()))
	way.queue_free() # (Not free(): it can still be in the middle of its own frame.)
	await process_frame
	print("OPEN START TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
