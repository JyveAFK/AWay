class_name WayCellBuilder
extends RefCounted
## Builds one ground cell as a mesh. Runs on worker threads: reads settings only, touches
## nothing in the scene.
##
## A cell's node stands on the tube wall at the cell's middle angle, turned so its own Y is up
## (WayFrame.basis_at()). The curve inside the cell is baked into the mesh, so plain materials work.
## Vertex data: COLOR moisture, forest cover, farmland and temperature, CUSTOM1 the place in a town
## (WayTown.spot()) and how dark the ground is under trees, UV.x which edge the point is on (1 to 4,
## 0 inside) plus how far along it (0 to EDGE_SPAN), or which corner it is (5 to 8), UV.y metres around the tube (from WaySettings.around_start()),
## CUSTOM0 and CUSTOM2 edge stitching (see Job._stitch()).
## Trees for the cell come from WayTreePlacer.

const MAX_EDGE_DROP: int = 8 # Edges are stitched to neighbours up to this many levels coarser.
const EDGE_SPAN: float = 0.875 # Below 1, and exact in a float. way_ground.gdshader has it too.
const EDGE_PARTS: int = 8 # Each edge can meet a different cell along every eighth of it.


## key = level, number around, number along. squares = squares along one side. trees = null for none.
static func build(shared: WaySettings, key: Vector3i, squares: int, indices: PackedInt32Array, material: Material, trees: WayTreePlacer = null) -> Dictionary:
	var job: Job = Job.new(shared, key, squares, indices, material, trees)
	while not job.step():
		pass
	return job.result


## The same in small steps, for where there are no threads, as on most web pages: then the game can draw a frame in between.
## The steps' order matters: each stage reads what the ones before it made.
class Job:
	enum Stage { TOWNS, HEIGHTS, CLIMATE, POINTS, TREES, SHADE, SKIRTS, FAR_TOWNS, EDGES, MESH }

	const _SHADED: int = 60 # Trees whose shade is painted in a step.

	var result: Dictionary = {} ## Empty until step() says it is done.
	var _s: WaySettings
	var _key: Vector3i
	var _n: int
	var _indices: PackedInt32Array
	var _material: Material
	var _placer: WayTreePlacer
	var _stage: Stage = Stage.TOWNS
	var _next: int = 0 # What the stage does next: a row, a column, an edge.
	var _radius: float
	var _size: float
	var _step: float
	var _turn: float # Angle of one square.
	var _start_around: float
	var _start_along: float
	var _counted_from: float # UV.y is metres around from here.
	var _skirt: float
	var _most_drop: int
	var _has_towns: bool = false
	var _patch: Rect2 # Where towns are looked for,
	var _sites: Array[Vector2i] = [] # and the sites still to look at.
	var _wall: PackedVector2Array = PackedVector2Array() # Point on the tube wall for each column.
	var _heights: PackedFloat32Array = PackedFloat32Array()
	var _climate: PackedVector3Array = PackedVector3Array()
	var _stride: int
	var _vertices: PackedVector3Array = PackedVector3Array()
	var _normals: PackedVector3Array = PackedVector3Array()
	var _colours: PackedColorArray = PackedColorArray()
	var _uvs: PackedVector2Array = PackedVector2Array()
	var _spots: PackedFloat32Array = PackedFloat32Array() # Place in a town, and shade under trees (CUSTOM1).
	var _moves: PackedFloat32Array = PackedFloat32Array()
	var _far_moves: PackedByteArray = PackedByteArray() # Four 16-bit floats a point.
	var _most_forest: float = 0.0
	var _most_farm: float = 0.0
	var _planted: Array[PackedFloat32Array] = []
	var _counts: Array[int] = [0, 0, 0]
	var _rows: Vector2i = Vector2i.ZERO # Of trees.
	var _reach: float = 0.0
	var _least: float
	var _shade: PackedVector3Array = PackedVector3Array()

	func _init(shared: WaySettings, key: Vector3i, squares: int, indices: PackedInt32Array, material: Material, trees: WayTreePlacer) -> void:
		# A private copy: threads calling into one shared settings object slow each other down a lot, and
		# between two steps the game asks the shared one about other places.
		_s = shared.thread_copy()
		_key = key
		_n = squares
		_indices = indices
		_material = material
		_placer = trees
		_radius = _s.radius()
		_size = _s.cell_size() / float(1 << key.x)
		_step = _size / float(_n)
		_turn = _step / _radius
		_start_around = float(key.y) * _size
		_start_along = float(key.z) * _size
		_counted_from = _s.around_start(_start_around).x
		_skirt = _size * 0.03 + 2.0
		_least = _step * 1.25 # A smaller patch could fall between the points.
		_most_drop = mini(key.x, MAX_EDGE_DROP) # Never coarser than a big cell.
		var angle: float = float(key.y) * _size / _radius
		_wall.resize(_n + 3)
		for i: int in _n + 3:
			var at: float = angle + float(i - 1) * _turn
			_wall[i] = Vector2(sin(at), -cos(at)) * _radius
		_heights.resize((_n + 3) * (_n + 3))
		_climate.resize((_n + 1) * (_n + 1))
		_stride = WayCellBuilder._climate_stride(_s, key, _n)
		var total: int = (_n + 1) * (_n + 1) + 4 * (_n + 1)
		_vertices.resize(total)
		_normals.resize(total)
		_colours.resize(total)
		_uvs.resize(total)
		_spots.resize(total * 4)
		_moves.resize(total * 4)
		_far_moves.resize(total * 8)
		_look_for_towns(Rect2(_start_around, _start_along, _size, _size).grow(_step * 2.0 + 20.0))

	## Does a little more. True once it is done.
	func step() -> bool:
		match _stage:
			Stage.TOWNS:
				if _find_town():
					_has_towns = _s.has_towns()
					_begin(Stage.HEIGHTS)
			Stage.HEIGHTS:
				_add_heights(_next)
				_go_on(1, _n + 3, Stage.CLIMATE)
			Stage.CLIMATE:
				if _next <= _n:
					WayCellBuilder._add_climate(_s, _key, _n, _stride, _next, _climate)
					_next += _stride
				else:
					WayCellBuilder._fill_climate(_n, _stride, _climate)
					_begin(Stage.POINTS)
			Stage.POINTS:
				_add_points(_next)
				_go_on(1, _n + 1, Stage.TREES)
				if _stage == Stage.TREES and not _begin_trees():
					_begin(Stage.SKIRTS)
			Stage.TREES:
				_placer.place_rows(_s, _key, _n, _heights, _most_farm > 0.3, Rect2(), _reach, _shade, Vector2i(_next, _next + 1), _planted, _counts)
				_go_on(1, _rows.y, Stage.SHADE)
				if _stage == Stage.SHADE:
					_placer.trim(_planted, _counts)
			Stage.SHADE:
				WayCellBuilder._shade_ground(_spots, _shade, _n, _step, _least, _next, mini(_next + _SHADED, _shade.size()))
				_go_on(_SHADED, _shade.size(), Stage.SKIRTS)
			Stage.SKIRTS:
				_add_skirts()
				if (_s.towns or _s.gates != null) and _most_drop > 0: # The coarser cells' points reach further than this one's.
					var wide: float = _size * float(1 << _most_drop)
					_look_for_towns(Rect2(float(_key.y >> _most_drop) * wide, float(_key.z >> _most_drop) * wide, wide, wide))
				_begin(Stage.FAR_TOWNS)
			Stage.FAR_TOWNS:
				if _find_town():
					for e: int in 4:
						_mark_edge(e)
					_begin(Stage.EDGES if _most_drop > 0 else Stage.MESH)
			Stage.EDGES:
				@warning_ignore("integer_division")
				_stitch(_next / _most_drop, _next % _most_drop + 1)
				_go_on(1, _most_drop * 4, Stage.MESH)
			Stage.MESH:
				_make_mesh()
				return true
		return false

	func _begin(stage: Stage) -> void:
		_stage = stage
		_next = 0

	## On to the next part of the stage, or to the stage after it once all `count` are done.
	func _go_on(done: int, count: int, after: Stage) -> void:
		_next += done
		if _next >= count:
			_begin(after)

	func _look_for_towns(patch: Rect2) -> void:
		_patch = patch
		_sites = _s.town_sites_in(patch)

	## Looks at one more site: each takes a while the first time. True once the settings know the towns in the patch.
	func _find_town() -> bool:
		if not _sites.is_empty():
			_s.town_on(_sites.pop_back())
			return false
		if _patch.has_area():
			_s.keep_towns_near(_patch)
		_patch = Rect2()
		return true

	## Heights on a grid one square wider than the cell, so edge normals match the neighbours.
	func _add_heights(j: int) -> void:
		var gw: int = _n + 3
		var along: float = _start_along + float(j - 1) * _step
		for i: int in gw:
			_heights[j * gw + i] = _s.height_at(_wall[i].x, _wall[i].y, along)

	## One column of points: those at one angle.
	func _add_points(i: int) -> void:
		var s: WaySettings = _s
		var heights: PackedFloat32Array = _heights
		var gw: int = _n + 3
		var vw: int = _n + 1
		# Up and across at this column, seen from the cell's middle.
		var angle: float = float(i) * _turn - _size / _radius * 0.5
		var up: Vector3 = Vector3(-sin(angle), cos(angle), 0.0)
		var across: Vector3 = Vector3(cos(angle), sin(angle), 0.0)
		var around: float = _start_around + float(i) * _step
		for j: int in vw:
			var g: int = (j + 1) * gw + i + 1
			var h: float = heights[g]
			var r: float = _radius - h
			# Ground gets narrower as it rises, so slopes around the tube get steeper.
			var climb_x: float = (heights[g + 1] - heights[g - 1]) / (2.0 * _turn * r)
			var climb_z: float = (heights[g + gw] - heights[g - gw]) / (2.0 * _step)
			var steep: float = 1.0 / sqrt(climb_x * climb_x + climb_z * climb_z + 1.0) # 1 = flat.
			var along: float = _start_along + float(j) * _step
			var here: Vector3 = _climate[j * vw + i]
			var moist: float = here.x
			var warm: float = here.y
			var forest: float = s.forest_cover(moist, h, steep) * s.plant_share(along)
			var farm: float = s.farm_cover(here.z, moist, warm, h, steep)
			var town: WayTown = s.town_near(around, along) if _has_towns else null
			var spot: Vector3 = town.spot(around, along) if town != null else Vector3.ZERO
			if town != null and town.is_gate:
				spot.z = minf(spot.z * 4.0, 1.0) # Forest floor as far as there are trees, then grass.
			forest *= (1.0 - farm) * (1.0 - spot.z)
			farm *= 1.0 - spot.z
			_most_forest = maxf(_most_forest, forest)
			_most_farm = maxf(_most_farm, farm)
			var v: int = j * vw + i
			_vertices[v] = WayFrame.point(angle, r, float(j) * _step, Vector2(0.0, _radius))
			_normals[v] = (up - across * climb_x - Vector3(0.0, 0.0, climb_z)) * steep
			_colours[v] = Color(moist, forest, farm, warm)
			_uvs[v] = Vector2(0.0, around - _counted_from)
			if town != null and town.is_gate:
				spot = Vector3.ZERO # Plain ground: no streets to paint.
			_spots[v * 4] = spot.x
			_spots[v * 4 + 1] = spot.y
			_spots[v * 4 + 2] = -spot.z if town != null and town.rings > 0 else spot.z # Below 0: a ringed village.

	## False if there are none here. Trees come before the skirts, which copy the shade under them.
	func _begin_trees() -> bool:
		if _placer == null or not _placer.plants(_key.x) or not (_most_forest > 0.0 or _most_farm > 0.3):
			return false
		_reach = maxf(_placer.widest_shade(), _least) if _placer.shades(_key.x) else 0.0
		_planted = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
		_rows = _placer.find_place_rows(_s, _key, _reach)
		_next = _rows.x
		return true

	## Skirts: a strip hanging away from the centre line along each edge hides any crack left
	## between cells of different detail. The side ones lean out under the next cell: hanging
	## straight, every one of them would be exactly edge-on from the centre line, and slivers that
	## thin give stray black pixels.
	func _add_skirts() -> void:
		var vw: int = _n + 1
		var centre: Vector2 = Vector2(0.0, _radius)
		for e: int in 4:
			for k: int in vw:
				var src: int = WayCellBuilder.edge_vertex(e, k, _n)
				var dst: int = vw * vw + e * vw + k
				var out: Vector2 = (Vector2(_vertices[src].x, _vertices[src].y) - centre).normalized() * _skirt
				_vertices[dst] = _vertices[src] + Vector3(out.x, out.y, 0.0)
				if e >= 2:
					_vertices[dst] += Vector3(-out.y, out.x, 0.0) * (-0.1 if e == 2 else 0.1)
				_normals[dst] = _normals[src]
				_colours[dst] = _colours[src]
				_uvs[dst] = _uvs[src]
				for c: int in 4:
					_spots[dst * 4 + c] = _spots[src * 4 + c]

	## Says in UV.x which edge its points are on, and which corner those at its ends are.
	func _mark_edge(e: int) -> void:
		var n: int = _n
		for k: int in range(1, n):
			for v: int in _edge_points(e, k): # The point and the skirt point under it.
				_uvs[v].x = float(e + 1) + EDGE_SPAN * float(k) / float(n)
		for k: int in [0, n]:
			for v: int in WayCellBuilder._corner_points(e, k, n):
				_uvs[v].x = float(5 + (e if e < 2 else signi(k)) + 2 * (signi(k) if e < 2 else e - 2))

	func _edge_points(e: int, k: int) -> Array[int]:
		return [WayCellBuilder.edge_vertex(e, k, _n), (_n + 1) * (_n + 1) + e * (_n + 1) + k]

	## Edge stitching: where the cell next door is coarser, its edge is a straight line between
	## its own (wider spaced) points, so this cell's edge points in between sit above or below it
	## and leave a crack. For each point of edge e, stores how far up it has to move to lie on that line
	## when the neighbour is d levels coarser: 1 to 4 (CUSTOM0) or 5 to 8 (CUSTOM2). The ground shader picks
	## the right one from the cell's edge_drop, set by WayWorld. Corners lie on the points of cells up to
	## 4 levels coarser, so they only have moves for 5 to 8: for the edge round the tube in CUSTOM0, for
	## the one along it in CUSTOM2.
	func _stitch(e: int, d: int) -> void:
		var n: int = _n
		var number: int = _key.y if e < 2 else _key.z
		var m: int = 1 << d
		var offset: int = (number - ((number >> d) << d)) * n # This cell's start on the coarse grid, in steps.
		var k0: int = -m * 2
		var r0: float = 0.0
		var r1: float = 0.0
		for k: int in range(0 if d > 4 else 1, n + 1 if d > 4 else n):
			var before: int = (((offset + k) >> d) << d) - offset
			if before == k:
				continue # On a point of the coarse edge already: nothing to move.
			if before != k0:
				r0 = r1 if before == k0 + m else _radius - WayCellBuilder._edge_height(_s, _key, e, before, n, _heights)
				r1 = _radius - WayCellBuilder._edge_height(_s, _key, e, before + m, n, _heights)
				k0 = before
			var line: float
			if e < 2:
				# Around the tube the coarse edge cuts straight across the curve: find where
				# this point's own up direction meets it.
				var a0: float = float(k - k0) * _turn
				var a1: float = float(k0 + m - k) * _turn
				line = r0 * r1 * sin(a0 + a1) / (r0 * sin(a0) + r1 * sin(a1))
			else:
				line = lerpf(r0, r1, float(k - k0) / float(m))
			var move: float = _radius - line - WayCellBuilder._edge_height(_s, _key, e, k, n, _heights)
			var corner: bool = k == 0 or k == n
			for v: int in WayCellBuilder._corner_points(e, k, n) if corner else _edge_points(e, k):
				if d <= 4:
					_moves[v * 4 + d - 1] = move
				elif corner and e < 2:
					_moves[v * 4 + d - 5] = move
				else:
					_far_moves.encode_half(v * 8 + (d - 5) * 2, move)

	func _make_mesh() -> void:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vertices
		arrays[Mesh.ARRAY_NORMAL] = _normals
		arrays[Mesh.ARRAY_COLOR] = _colours
		arrays[Mesh.ARRAY_TEX_UV] = _uvs
		arrays[Mesh.ARRAY_CUSTOM0] = _moves
		arrays[Mesh.ARRAY_CUSTOM1] = _spots
		arrays[Mesh.ARRAY_CUSTOM2] = _far_moves
		arrays[Mesh.ARRAY_INDEX] = _indices
		var mesh: ArrayMesh = ArrayMesh.new()
		var format: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		format |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
		format |= Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
		mesh.surface_set_material(0, _material)
		mesh.custom_aabb = mesh.get_aabb().grow(_skirt) # Room for the stitching to move points.
		result = {"key": _key, "mesh": mesh, "arrays": arrays, "trees": _planted}


## Darkens the points near each tree from one number up to another (see WayTreePlacer.place() for shade), softly towards the edge. Where
## trees stand close together it adds up, but never past fully dark.
static func _shade_ground(spots: PackedFloat32Array, shade: PackedVector3Array, n: int, step: float, least: float, from: int, to: int) -> void:
	for number: int in range(from, to):
		var tree: Vector3 = shade[number]
		if tree.z <= 0.0:
			continue
		var r: float = maxf(tree.z, least)
		var most: float = tree.z * tree.z / (r * r) # A patch made wider is made fainter.
		for j: int in range(maxi(ceili((tree.y - r) / step), 0), mini(floori((tree.y + r) / step), n) + 1):
			for i: int in range(maxi(ceili((tree.x - r) / step), 0), mini(floori((tree.x + r) / step), n) + 1):
				var dx: float = float(i) * step - tree.x
				var dz: float = float(j) * step - tree.y
				var inside: float = 1.0 - (dx * dx + dz * dz) / (r * r)
				if inside > 0.0:
					var at: int = (j * (n + 1) + i) * 4 + 3
					spots[at] = 1.0 - (1.0 - spots[at]) * (1.0 - most * inside * inside)


## Moisture, temperature and how settled each point is change slowly, so small cells only work them out about
## every 60 m, and blend in between: the same places in every cell, so neighbours agree. This is how many points apart.
static func _climate_stride(s: WaySettings, key: Vector3i, n: int) -> int:
	var parts: int = 7 + s.get_extra_levels() # A big cell is cut into 2 to the power of this.
	var stride: int = maxi((n << key.x) >> parts, 1)
	return 1 if stride << parts != n << key.x or n % stride != 0 else stride


## Works them out along column i.
static func _add_climate(s: WaySettings, key: Vector3i, n: int, stride: int, i: int, out: PackedVector3Array) -> void:
	var size: float = s.cell_size() / float(1 << key.x)
	var step: float = size / float(n)
	var wall: Vector2 = s.wall_point(float(key.y) * size + float(i) * step)
	for j: int in range(0, n + 1, stride):
		var along: float = float(key.z) * size + float(j) * step
		out[j * (n + 1) + i] = Vector3(s.moisture_at(wall.x, wall.y, along), s.temperature_at(wall.x, wall.y, along), s.settled_at(wall.x, wall.y, along))


## Fills in along the worked-out rows, then between them.
static func _fill_climate(n: int, stride: int, out: PackedVector3Array) -> void:
	if stride == 1:
		return
	var vw: int = n + 1
	for j: int in range(0, vw, stride):
		for i: int in vw:
			var past: int = i % stride
			if past > 0:
				var at: int = j * vw + i - past
				out[at + past] = out[at].lerp(out[at + stride], float(past) / float(stride))
	for j: int in vw:
		var past: int = j % stride
		if past > 0:
			var row: int = (j - past) * vw
			for i: int in vw:
				out[j * vw + i] = out[row + i].lerp(out[row + stride * vw + i], float(past) / float(stride))


## Vertex index of point k along edge e (0: start, 1: far end, 2 and 3: the two sides).
static func edge_vertex(e: int, k: int, n: int) -> int:
	var vw: int = n + 1
	match e:
		0:
			return k
		1:
			return n * vw + k
		2:
			return k * vw
	return k * vw + n


## The corner at the start (k = 0) or end (k = n) of an edge, and the two skirt points under it.
static func _corner_points(e: int, k: int, n: int) -> Array[int]:
	var row: int = e if e < 2 else signi(k)
	var column: int = signi(k) if e < 2 else e - 2
	var main: int = (n + 1) * (n + 1)
	return [edge_vertex(e, k, n), main + row * (n + 1) + column * n, main + (2 + column) * (n + 1) + row * n]


## Ground height at point k along edge e, which may lie past the cell's corners.
static func _edge_height(s: WaySettings, key: Vector3i, e: int, k: int, n: int, heights: PackedFloat32Array) -> float:
	var i: int = k if e < 2 else (0 if e == 2 else n)
	var j: int = k if e >= 2 else (0 if e == 0 else n)
	if i >= -1 and i <= n + 1 and j >= -1 and j <= n + 1:
		return heights[(j + 1) * (n + 3) + i + 1]
	var size: float = s.cell_size() / float(1 << key.x)
	return s.height((float(key.y) + float(i) / float(n)) * size / s.radius(), (float(key.z) + float(j) / float(n)) * size)


## Triangles for a cell: the same for all of them, so made once.
static func make_indices(n: int) -> PackedInt32Array:
	return make_pieces(n, 0)[0]


## The same triangles in separate pieces, so that a cell can be drawn without some of them: it is cut in two both ways
## this many times (n has to divide by that). One piece after the other round the tube, then the next row along it.
static func make_pieces(n: int, cuts: int) -> Array[PackedInt32Array]:
	var vw: int = n + 1
	var main: int = vw * vw
	var side: int = 1 << cuts
	var width: int = n >> cuts # Of a piece, in squares.
	var pieces: Array[PackedInt32Array] = []
	for row: int in side:
		for column: int in side:
			var out: PackedInt32Array = PackedInt32Array()
			for j: int in range(row * width, (row + 1) * width):
				for i: int in range(column * width, (column + 1) * width):
					var a: int = j * vw + i
					out.append_array([a, a + 1, a + vw, a + 1, a + vw + 1, a + vw])
			# Skirt strips, drawn both ways round so they show from either side.
			for e: int in 4:
				var place: int = row if e < 2 else column
				if place != (0 if e == 0 or e == 2 else side - 1):
					continue
				var first: int = (column if e < 2 else row) * width
				for k: int in range(first, first + width):
					var a: int = edge_vertex(e, k, n)
					var b: int = edge_vertex(e, k + 1, n)
					var c: int = main + e * vw + k
					var d: int = c + 1
					out.append_array([a, b, c, b, d, c, a, c, b, b, c, d])
			pieces.append(out)
	return pieces
