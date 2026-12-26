extends SceneTree
## Checks what grows and stands on the land, with no display: fields meet themselves round the tube,
## coarse cells hold a subset of their smaller cells' trees, trees stand on the ground and out of
## the water and the towns, the ground is darker under them, the forest amount does what it says, snow can be on or off, land_scale and wide tubes make regions larger and hills no taller, and towns are level, dry and clear of each other.
## Run: godot --headless --path . -s tools/land_test.gd

var _failed: int = 0


func _init() -> void:
	var s: WaySettings = WaySettings.new()
	s.prepare()
	_test_fields(s)
	_test_trees(s)
	_test_shade(s)
	_test_forest_amount()
	_test_towns(s)
	_test_lakes(s)
	_test_snow()
	_test_land_scale()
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


## The ground is dark under each tree, and cells side by side agree along their edge, also where the tube
## meets itself.
func _test_shade(s: WaySettings) -> void:
	var placer: WayTreePlacer = WayTreePlacer.new()
	placer.fields = WayFields.new(s)
	placer.crowns = PackedFloat32Array([0.25, 0.4, 0.5])
	placer.shade_lod = 6
	var indices: PackedInt32Array = WayCellBuilder.make_indices(48)
	var last: int = (s.cells_around() << 6) - 1
	var size: float = s.cell_size() / 64.0
	var light: int = 0
	var trees: int = 0
	var clear: int = 0
	var points: int = 0
	var edge_points: int = 0
	var worst: float = 0.0
	# Pairs of cells beside each other: across the join, then further round.
	var pairs: Array[Vector2i] = []
	for k: int in 400:
		var a: int = last if k % 2 == 0 else (k * 37) % last
		var middle: Vector2 = s.wall_point(float(a + 1) * size)
		var along: float = (float(k * 3) + 0.5) * size
		if pairs.size() < 10 and s.forest_cover(s.moisture_at(middle.x, middle.y, along), s.height_at(middle.x, middle.y, along), 1.0) > 0.3:
			pairs.append(Vector2i(a, k * 3))
	for pair: Vector2i in pairs:
		var left: Dictionary = WayCellBuilder.build(s, Vector3i(6, pair.x, pair.y), 48, indices, null, placer)
		var right: Dictionary = WayCellBuilder.build(s, Vector3i(6, posmod(pair.x + 1, last + 1), pair.y), 48, indices, null, placer)
		var above: Dictionary = WayCellBuilder.build(s, Vector3i(6, pair.x, pair.y + 1), 48, indices, null, placer)
		var shade: PackedFloat32Array = _shade_of(left)
		var beside: PackedFloat32Array = _shade_of(right)
		var ahead: PackedFloat32Array = _shade_of(above)
		for k: int in 49:
			worst = maxf(worst, maxf(absf(shade[k * 49 + 48] - beside[k * 49]), absf(shade[48 * 49 + k] - ahead[k])))
			edge_points += int(beside[k * 49] > 0.1) + int(ahead[k] > 0.1)
		for v: float in shade:
			points += 1
			clear += int(v < 0.05)
		for buffer: PackedFloat32Array in left.trees:
			for b: int in range(0, buffer.size(), placer.stride):
				var turn: float = atan2(buffer[b + 3], s.radius() - buffer[b + 7])
				var i: int = clampi(roundi((turn * s.radius() / size + 0.5) * 48.0), 0, 48)
				var j: int = clampi(roundi(buffer[b + 11] / size * 48.0), 0, 48)
				trees += 1
				light += int(shade[j * 49 + i] < 0.3)
	print("%d trees in %d patches of forest, %.0f%% of the ground there is clear of shade" % [trees, pairs.size(), clear * 100.0 / maxi(points, 1)])
	_check("the ground is darker under every tree (%d are not)" % light, trees > 200 and light == 0)
	_check("cells side by side agree on the shade (%.4f apart, %d dark points)" % [worst, edge_points], edge_points > 100 and worst < 0.01)


func _shade_of(built: Dictionary) -> PackedFloat32Array:
	var spots: PackedFloat32Array = (built.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_CUSTOM1]
	var out: PackedFloat32Array = PackedFloat32Array()
	for v: int in 49 * 49:
		out.append(spots[v * 4 + 3])
	return out


## The painted forest covers about the share asked for, and the trees go with it.
func _test_forest_amount() -> void:
	var amounts: Array[float] = [0.0, 0.2, 0.45, 0.7, 1.0]
	var shares: Array[float] = []
	var trees: Array[int] = []
	var stray: int = 0
	var worst: float = 0.0
	for amount: float in amounts:
		var s: WaySettings = WaySettings.new()
		s.forest_amount = amount
		s.prepare()
		var share: float = 0.0
		for l: int in 100:
			for a: int in 40:
				var wall: Vector2 = s.wall_point(PI * s.width * float(a) / 40.0)
				share += s.forest_wetness(s.moisture_at(wall.x, wall.y, l * 1500.0)) / 4000.0
		shares.append(share)
		worst = maxf(worst, absf(share - amount))
		var placer: WayTreePlacer = WayTreePlacer.new()
		placer.fields = WayFields.new(s)
		placer.hedgerows = false
		var count: int = 0
		for k: int in 12:
			var built: Dictionary = WayCellBuilder.build(s, Vector3i(4, k * 5, 6 + k * 7), 48, WayCellBuilder.make_indices(48), null, placer)
			var planted: int = 0
			for buffer: PackedFloat32Array in built.trees:
				@warning_ignore("integer_division")
				planted += buffer.size() / placer.stride
			count += planted
			var painted: float = 0.0
			for colour: Color in (built.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
				painted = maxf(painted, colour.g)
			stray += int((planted > 40 and painted < 0.1) or (planted == 0 and painted > 0.6))
		trees.append(count)
	print("forest amount %s gives shares %s and %s trees" % [amounts, shares.map(func(v: float) -> float: return snappedf(v, 0.01)), trees])
	_check("forest covers about the share asked for (within %.2f)" % worst, worst < 0.08 and shares[0] == 0.0 and shares[4] > 0.999)
	_check("more forest means more trees, and none means none", trees[0] == 0 and trees[1] < trees[2] and trees[2] < trees[3] and trees[3] < trees[4])
	_check("trees stand where forest is painted (%d cells differ)" % stray, stray == 0)


## Trees by place (to the decimetre): kind, metres around, metres along, height above the tube wall.
func _trees_in(s: WaySettings, key: Vector3i, indices: PackedInt32Array, placer: WayTreePlacer) -> Dictionary:
	var planted: Array[PackedFloat32Array] = WayCellBuilder.build(s, key, 48, indices, null, placer).trees
	var size: float = s.cell_size() / float(1 << key.x)
	var out: Dictionary = {}
	for kind: int in planted.size():
		for b: int in range(0, planted[kind].size(), placer.stride):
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
				var off: Vector2 = Vector2(atan2(p.x, p.y) * s.radius() + middle.x - town.around, middle.y + buffer[b + 11] - town.along)
				if town.rings > 0 and off.length() < town.radius:
					ground += s.plinth_height # Buildings of a ringed village stand on plinths.
				buildings += 1
				worst_height = maxf(worst_height, absf(s.radius() - p.length() - ground))
	print("%d towns in the first %.0f km, %d buildings in six of their sites" % [towns.size(), 40.0 * half * 2.0 / 1000.0, buildings])
	_check("towns are level (%.2f m) and dry" % worst_slope, towns.size() > 6 and worst_slope < 0.1 and wet == 0)
	_check("towns keep inside their own sites", outside == 0)
	_check("buildings stand on the ground or their plinths (within %.2f m)" % worst_height, buildings > 200 and worst_height < 0.5)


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
	@warning_ignore("integer_division")
	_check("there are lakes, and raising the water floods more land", under[0] > points / 50 and under[1] > under[0])
	_check("lakes off digs no lake beds (%d)" % under[2], under[2] == 0)


## Trees carry snow only with snow on. Where they stand is the same.
func _test_snow() -> void:
	var trees: Array[int] = [0, 0]
	var snowy: Array[int] = [0, 0]
	for on: int in 2:
		var s: WaySettings = WaySettings.new()
		s.snow = on == 1
		s.prepare()
		var placer: WayTreePlacer = WayTreePlacer.new()
		placer.fields = WayFields.new(s)
		for k: int in 40:
			for buffer: PackedFloat32Array in placer.place(s, Vector3i(4, (k * 5) % (s.cells_around() << 4), 6 + k * 3), 1, PackedFloat32Array(), true):
				for b: int in range(0, buffer.size(), placer.stride):
					trees[on] += 1
					snowy[on] += int(buffer[b + placer.stride - 1] > 0.0)
	_check("snow on %d of %d trees with it on, on %d with it off" % [snowy[1], trees[1], snowy[0]], snowy[1] > 20 and snowy[0] == 0 and trees[0] == trees[1])
	_check("snow is off unless you turn it on", not WaySettings.new().snow)


## How often each kind of region changes along the Way, and how high the land gets.
func _test_land_scale() -> void:
	var usual: Dictionary = _measure_land(10000.0, 1.0, 0.5)
	for case: Vector3 in [Vector3(10000.0, 2.0, 0.5), Vector3(90000.0, 1.0, 0.5), Vector3(90000.0, 1.0, 0.0)]:
		var now: Dictionary = _measure_land(case.x, case.y, case.z)
		var wanted: float = case.y * pow(case.x / 10000.0, case.z)
		var times: Array[float] = []
		var right: bool = true
		for i: int in 4:
			times.append(snappedf(float(usual.changes[i]) / float(maxi(now.changes[i], 1)), 0.01))
			right = right and times[i] > wanted * 0.75 and times[i] < wanted * 1.33
		_check("%.0f km, land_scale %.0f, land_scaling %.1f: regions %.1f times larger (wet, warm, settled, lakes: %s), land up to %.0f m (usually %.0f)" % [
			case.x / 1000.0, case.y, case.z, wanted, times, now.highest, usual.highest], right and now.highest < 1300.0)


func _measure_land(width: float, land_scale: float, land_scaling: float) -> Dictionary:
	var s: WaySettings = WaySettings.new()
	s.width = width
	s.land_scale = land_scale
	s.land_scaling = land_scaling
	s.prepare()
	var changes: Array[int] = [0, 0, 0, 0]
	var highest: float = 0.0
	for a: int in 12:
		var wall: Vector2 = s.wall_point(float(a) / 12.0 * PI * width)
		var was: Array[bool] = [false, false, false, false]
		for l: int in 6000:
			var along: float = float(l) * 200.0
			var now: Array[bool] = [s.moisture_at(wall.x, wall.y, along) > 0.5, s.temperature_at(wall.x, wall.y, along) > 0.55,
				s.settled_at(wall.x, wall.y, along) > 0.55, s._lake.get_noise_3d(wall.x, wall.y, along) > 0.0]
			for i: int in 4:
				changes[i] += int(l > 0 and now[i] != was[i])
			was = now
			if l % 8 == 0:
				highest = maxf(highest, s.land_at(wall.x, wall.y, along))
	return {"changes": changes, "highest": highest}
