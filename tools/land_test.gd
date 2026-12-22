extends SceneTree
## Checks what grows and stands on the land, with no display: fields meet themselves round the tube,
## coarse cells hold a subset of their smaller cells' trees, trees stand on the ground and out of
## the water and the towns, and towns are level, dry and clear of each other.
## Run: godot --headless --path . -s tools/land_test.gd

var _failed: int = 0


func _init() -> void:
	var s: WaySettings = WaySettings.new()
	s.prepare()
	_test_fields(s)
	_test_trees(s)
	_test_towns(s)
	_test_lakes(s)
	print("LAND TEST %s" % ("PASSED" if _failed == 0 else "FAILED"))
	quit(0 if _failed == 0 else 1)


func _check(what: String, passed: bool) -> void:
	print("%s  %s" % ["ok    " if passed else "FAILED", what])
	if not passed:
		_failed += 1


func _test_fields(s: WaySettings) -> void:
	var fields: WayFields = WayFields.new(s)
	var round_tube: float = PI * s.width
	var different: int = 0
	for i: int in 4000:
		var p: Vector2 = Vector2(WayHash.unit(i, 0, 1) * 2000.0 - 1000.0, WayHash.unit(i, 0, 2) * 50000.0)
		var a: Vector4 = fields.sample(p)
		var b: Vector4 = fields.sample(p + Vector2(round_tube, 0.0))
		if a.x != b.x or a.z != b.z or absf(a.y - b.y) > 0.1:
			different += 1
	# A point within rounding of an edge may fall either side of it.
	_check("fields meet themselves round the tube (%d of 4000 points differ)" % different, different <= 4)


func _test_trees(s: WaySettings) -> void:
	var placer: WayTreePlacer = WayTreePlacer.new()
	placer.fields = WayFields.new(s)
	var indices: PackedInt32Array = WayCellBuilder.make_indices(48)
	var total: int = 0
	var lost: int = 0
	var wet: int = 0
	var in_town: int = 0
	var worst_lift: float = 0.0
	var kinds: Array[int] = [0, 0, 0]
	var cells: Array[Vector3i] = []
	for k: int in 14: # Spread around and along, and the first one round a town.
		cells.append(Vector3i(4, (k * 5) % (s.cells_around() << 4), 6 + k * 7))
	var town: WayTown = _towns(s)[0]
	var size: float = s.cell_size() / 16.0
	cells[0] = Vector3i(4, floori(town.around / size), floori(town.along / size))
	for key: Vector3i in cells:
		var coarse: Dictionary = _trees_in(s, key, indices, placer)
		var fine: Dictionary = {}
		for q: int in 4:
			fine.merge(_trees_in(s, Vector3i(5, key.y * 2 + (q & 1), key.z * 2 + (q >> 1)), indices, placer))
		for at: Vector2i in coarse:
			if not fine.has(at):
				lost += 1
		for at: Vector2i in fine:
			var tree: Array = fine[at]
			var around: float = tree[1]
			var along: float = tree[2]
			var ground: float = s.height(around / s.radius(), along)
			total += 1
			kinds[tree[0]] += 1
			worst_lift = maxf(worst_lift, tree[3] - ground)
			if ground < s.water_level:
				wet += 1
			var near: WayTown = s.town_near(around, along)
			if near != null and near.spot(around, along).z > 0.05:
				in_town += 1
	print("%d trees: %d conifers, %d broadleaf, %d palms" % [total, kinds[0], kinds[1], kinds[2]])
	_check("trees of every kind", kinds.min() > 0)
	_check("coarse cells hold only trees their smaller cells hold (%d lost)" % lost, lost == 0)
	_check("no trees in the water (%d) or in towns (%d)" % [wet, in_town], wet == 0 and in_town == 0)
	_check("trees stand on the ground (highest %.1f m above it)" % worst_lift, worst_lift < 6.0)


## Trees by place (to the decimetre): kind, metres around, metres along, height above the tube wall.
func _trees_in(s: WaySettings, key: Vector3i, indices: PackedInt32Array, placer: WayTreePlacer) -> Dictionary:
	var planted: Array[PackedFloat32Array] = WayCellBuilder.build(s, key, 48, indices, null, placer).trees
	var size: float = s.cell_size() / float(1 << key.x)
	var out: Dictionary = {}
	for kind: int in planted.size():
		for b: int in range(0, planted[kind].size(), WayTreePlacer.FLOATS):
			var x: float = planted[kind][b + 3]
			var y: float = s.radius() - planted[kind][b + 7]
			var around: float = (float(key.y) + 0.5) * size + atan2(x, y) * s.radius()
			var along: float = float(key.z) * size + planted[kind][b + 11]
			out[Vector2i(roundi(around * 2.0), roundi(along * 2.0))] = [kind, around, along, s.radius() - Vector2(x, y).length()]
	return out


func _towns(s: WaySettings) -> Array[WayTown]:
	var out: Array[WayTown] = []
	for l: int in 40:
		for a: int in s.town_sites_around():
			var town: WayTown = s.town_on(Vector2i(a, l))
			if town != null:
				out.append(town)
	return out


func _test_towns(s: WaySettings) -> void:
	var towns: Array[WayTown] = _towns(s)
	var worst_slope: float = 0.0
	var wet: int = 0
	var outside: int = 0
	var buildings: int = 0
	var worst_height: float = 0.0
	var half: float = s.town_site_size() * 0.5
	for town: WayTown in towns:
		var middle: Vector2 = (Vector2(town.site) + Vector2(0.5, 0.5)) * half * 2.0
		if maxf(absf(town.around - middle.x), absf(town.along - middle.y)) + town.radius * WayTown.LEVEL_END > half:
			outside += 1
		for k: int in 16:
			var at: Vector2 = Vector2.from_angle(TAU * float(k) / 16.0) * town.radius * 0.9
			var h: float = s.height((town.around + at.x) / s.radius(), town.along + at.y)
			worst_slope = maxf(worst_slope, absf(h - town.height))
			if h <= s.water_level:
				wet += 1
	for town: WayTown in towns.slice(0, 6):
		var plan: WayTownPlan = WayTownPlan.new()
		plan.kinds = [4, 4, 3, 2, 2, 2, 1, 1]
		plan.build(s, town.site)
		var middle: Vector2 = (Vector2(town.site) + Vector2(0.5, 0.5)) * half * 2.0
		for key: Vector2i in plan.buffers:
			var buffer: PackedFloat32Array = plan.buffers[key]
			for b: int in range(0, buffer.size(), WayTownPlan.FLOATS):
				var p: Vector2 = Vector2(buffer[b + 3], s.radius() - buffer[b + 7])
				var ground: float = s.height(middle.x / s.radius() + atan2(p.x, p.y), middle.y + buffer[b + 11])
				buildings += 1
				worst_height = maxf(worst_height, absf(s.radius() - p.length() - ground))
	print("%d towns in the first %.0f km, %d buildings in six of their sites" % [towns.size(), 40.0 * half * 2.0 / 1000.0, buildings])
	_check("towns are level (%.2f m) and dry" % worst_slope, towns.size() > 6 and worst_slope < 0.1 and wet == 0)
	_check("towns keep inside their own sites", outside == 0)
	_check("buildings stand on the ground (within %.2f m)" % worst_height, buildings > 200 and worst_height < 0.5)


func _test_lakes(s: WaySettings) -> void:
	var dry: WaySettings = WaySettings.new()
	dry.lakes = false
	dry.prepare()
	var high: WaySettings = WaySettings.new()
	high.water_level = 60.0
	high.prepare()
	var under: Array[int] = [0, 0, 0]
	var points: int = 0
	for l: int in 60:
		for a: int in 60:
			var angle: float = TAU * float(a) / 60.0
			points += 1
			under[0] += int(s.height(angle, l * 500.0) < s.water_level)
			under[1] += int(high.height(angle, l * 500.0) < high.water_level)
			under[2] += int(dry.height(angle, l * 500.0) < s.water_level - s.lake_depth * 0.8)
	print("under water: %.0f%%, with the level at 60 m %.0f%%" % [under[0] * 100.0 / points, under[1] * 100.0 / points])
	_check("there are lakes, and raising the water floods more land", under[0] > points / 50 and under[1] > under[0])
	_check("lakes off digs no lake beds (%d)" % under[2], under[2] == 0)
