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
## CUSTOM0 and CUSTOM2 edge stitching (see build()).
## Trees for the cell come from WayTreePlacer.

const MAX_EDGE_DROP: int = 8 # Edges are stitched to neighbours up to this many levels coarser.
const EDGE_SPAN: float = 0.875 # Below 1, and exact in a float. way_ground.gdshader has it too.
const EDGE_PARTS: int = 8 # Each edge can meet a different cell along every eighth of it.


## key = level, number around, number along. squares = squares along one side. trees = null for none.
static func build(shared: WaySettings, key: Vector3i, squares: int, indices: PackedInt32Array, material: Material, trees: WayTreePlacer = null) -> Dictionary:
	# A private copy: threads calling into one shared settings object slow each other down a lot.
	var s: WaySettings = shared.thread_copy()
	var n: int = squares
	var radius: float = s.radius()
	var size: float = s.cell_size() / float(1 << key.x)
	var step: float = size / float(n)
	var turn: float = step / radius # Angle of one square.
	var start_angle: float = float(key.y) * size / radius
	var start_along: float = float(key.z) * size
	var half_angle: float = size / radius * 0.5

	var start_around: float = float(key.y) * size
	var counted_from: float = s.around_start(start_around).x # UV.y is metres around from here.
	s.keep_towns_near(Rect2(start_around, start_along, size, size).grow(step * 2.0 + 20.0))

	# Heights on a grid one square wider than the cell, so edge normals match the neighbours.
	var gw: int = n + 3
	var wall: PackedVector2Array = PackedVector2Array() # Point on the tube wall for each column.
	wall.resize(gw)
	for i: int in gw:
		var angle: float = start_angle + float(i - 1) * turn
		wall[i] = Vector2(sin(angle), -cos(angle)) * radius
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(gw * gw)
	for j: int in gw:
		var along: float = start_along + float(j - 1) * step
		for i: int in gw:
			heights[j * gw + i] = s.height_at(wall[i].x, wall[i].y, along)

	var vw: int = n + 1
	var main: int = vw * vw
	var total: int = main + 4 * vw
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colours: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()
	vertices.resize(total)
	normals.resize(total)
	colours.resize(total)
	uvs.resize(total)
	var spots: PackedFloat32Array = PackedFloat32Array() # Place in a town, and shade under trees (CUSTOM1).
	spots.resize(total * 4)
	var climate: PackedVector3Array = _climate(s, key, n)
	var has_towns: bool = s.has_towns()
	var most_forest: float = 0.0
	var most_farm: float = 0.0
	for i: int in vw:
		# Up and across at this column, seen from the cell's middle.
		var angle: float = float(i) * turn - half_angle
		var up: Vector3 = Vector3(-sin(angle), cos(angle), 0.0)
		var across: Vector3 = Vector3(cos(angle), sin(angle), 0.0)
		var around: float = start_around + float(i) * step
		for j: int in vw:
			var g: int = (j + 1) * gw + i + 1
			var h: float = heights[g]
			var r: float = radius - h
			# Ground gets narrower as it rises, so slopes around the tube get steeper.
			var climb_x: float = (heights[g + 1] - heights[g - 1]) / (2.0 * turn * r)
			var climb_z: float = (heights[g + gw] - heights[g - gw]) / (2.0 * step)
			var steep: float = 1.0 / sqrt(climb_x * climb_x + climb_z * climb_z + 1.0) # 1 = flat.
			var along: float = start_along + float(j) * step
			var here: Vector3 = climate[j * vw + i]
			var moist: float = here.x
			var warm: float = here.y
			var forest: float = s.forest_cover(moist, h, steep) * s.plant_share(along)
			var farm: float = s.farm_cover(here.z, moist, warm, h, steep)
			var town: WayTown = s.town_near(around, along) if has_towns else null
			var spot: Vector3 = town.spot(around, along) if town != null else Vector3.ZERO
			if town != null and town.is_gate:
				spot.z = minf(spot.z * 4.0, 1.0) # Forest floor as far as there are trees, then grass.
			forest *= (1.0 - farm) * (1.0 - spot.z)
			farm *= 1.0 - spot.z
			most_forest = maxf(most_forest, forest)
			most_farm = maxf(most_farm, farm)
			var v: int = j * vw + i
			vertices[v] = WayFrame.point(angle, r, float(j) * step, Vector2(0.0, radius))
			normals[v] = (up - across * climb_x - Vector3(0.0, 0.0, climb_z)) * steep
			colours[v] = Color(moist, forest, farm, warm)
			uvs[v] = Vector2(0.0, around - counted_from)
			if town != null and town.is_gate:
				spot = Vector3.ZERO # Plain ground: no streets to paint.
			spots[v * 4] = spot.x
			spots[v * 4 + 1] = spot.y
			spots[v * 4 + 2] = -spot.z if town != null and town.rings > 0 else spot.z # Below 0: a ringed village.

	# Trees come before the skirts, which copy the shade under them.
	var planted: Array[PackedFloat32Array] = []
	if trees != null and trees.plants(key.x) and (most_forest > 0.0 or most_farm > 0.3):
		var shade: PackedVector3Array = PackedVector3Array()
		var least: float = step * 1.25 # A smaller patch could fall between the points.
		var reach: float = maxf(trees.widest_shade(), least) if trees.shades(key.x) else 0.0
		planted = trees.place(s, key, n, heights, most_farm > 0.3, Rect2(), reach, shade)
		_shade_ground(spots, shade, n, step, least)

	# Skirts: a strip hanging away from the centre line along each edge hides any crack left
	# between cells of different detail. The side ones lean out under the next cell: hanging
	# straight, every one of them would be exactly edge-on from the centre line, and slivers that
	# thin give stray black pixels.
	var skirt: float = size * 0.03 + 2.0
	var centre: Vector2 = Vector2(0.0, radius)
	for e: int in 4:
		for k: int in vw:
			var src: int = edge_vertex(e, k, n)
			var dst: int = main + e * vw + k
			var out: Vector2 = (Vector2(vertices[src].x, vertices[src].y) - centre).normalized() * skirt
			vertices[dst] = vertices[src] + Vector3(out.x, out.y, 0.0)
			if e >= 2:
				vertices[dst] += Vector3(-out.y, out.x, 0.0) * (-0.1 if e == 2 else 0.1)
			normals[dst] = normals[src]
			colours[dst] = colours[src]
			uvs[dst] = uvs[src]
			for c: int in 4:
				spots[dst * 4 + c] = spots[src * 4 + c]

	# Edge stitching: where the cell next door is coarser, its edge is a straight line between
	# its own (wider spaced) points, so this cell's edge points in between sit above or below it
	# and leave a crack. For each edge point, store how far up it has to move to lie on that line
	# when the neighbour is 1 to 4 (CUSTOM0) or 5 to 8 (CUSTOM2) levels coarser. The ground shader picks
	# the right one from the cell's edge_drop, set by WayWorld. Corners lie on the points of cells up to
	# 4 levels coarser, so they only have moves for 5 to 8: for the edge round the tube in CUSTOM0, for
	# the one along it in CUSTOM2.
	var moves: PackedFloat32Array = PackedFloat32Array()
	moves.resize(total * 4)
	var far_moves: PackedByteArray = PackedByteArray() # Four 16-bit floats a point.
	far_moves.resize(total * 8)
	var most_drop: int = mini(key.x, MAX_EDGE_DROP) # Never coarser than a big cell.
	if (s.towns or s.gates != null) and most_drop > 0: # The coarser cells' points reach further than this one's.
		var wide: float = size * float(1 << most_drop)
		s.keep_towns_near(Rect2(float(key.y >> most_drop) * wide, float(key.z >> most_drop) * wide, wide, wide))
	for e: int in 4:
		var number: int = key.y if e < 2 else key.z
		for k: int in range(1, n):
			for v: int in [edge_vertex(e, k, n), main + e * vw + k]: # The point and the skirt point under it.
				uvs[v].x = float(e + 1) + EDGE_SPAN * float(k) / float(n)
		for k: int in [0, n]:
			for v: int in _corner_points(e, k, n):
				uvs[v].x = float(5 + (e if e < 2 else signi(k)) + 2 * (signi(k) if e < 2 else e - 2))
		for d: int in range(1, most_drop + 1):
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
					r0 = r1 if before == k0 + m else radius - _edge_height(s, key, e, before, n, heights)
					r1 = radius - _edge_height(s, key, e, before + m, n, heights)
					k0 = before
				var line: float
				if e < 2:
					# Around the tube the coarse edge cuts straight across the curve: find where
					# this point's own up direction meets it.
					var a0: float = float(k - k0) * turn
					var a1: float = float(k0 + m - k) * turn
					line = r0 * r1 * sin(a0 + a1) / (r0 * sin(a0) + r1 * sin(a1))
				else:
					line = lerpf(r0, r1, float(k - k0) / float(m))
				var move: float = radius - line - _edge_height(s, key, e, k, n, heights)
				var corner: bool = k == 0 or k == n
				for v: int in _corner_points(e, k, n) if corner else ([edge_vertex(e, k, n), main + e * vw + k] as Array[int]):
					if d <= 4:
						moves[v * 4 + d - 1] = move
					elif corner and e < 2:
						moves[v * 4 + d - 5] = move
					else:
						far_moves.encode_half(v * 8 + (d - 5) * 2, move)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_CUSTOM0] = moves
	arrays[Mesh.ARRAY_CUSTOM1] = spots
	arrays[Mesh.ARRAY_CUSTOM2] = far_moves
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	var format: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	format |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	format |= Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	mesh.surface_set_material(0, material)
	mesh.custom_aabb = mesh.get_aabb().grow(skirt) # Room for the stitching to move points.
	return {"key": key, "mesh": mesh, "arrays": arrays, "trees": planted}


## Darkens the points near each tree (see WayTreePlacer.place() for shade), softly towards the edge. Where
## trees stand close together it adds up, but never past fully dark.
static func _shade_ground(spots: PackedFloat32Array, shade: PackedVector3Array, n: int, step: float, least: float) -> void:
	for tree: Vector3 in shade:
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


## Moisture, temperature and how settled each point is. They change slowly, so small cells only work
## them out about every 60 m and blend in between: the same places in every
## cell, so neighbours agree.
static func _climate(s: WaySettings, key: Vector3i, n: int) -> PackedVector3Array:
	var size: float = s.cell_size() / float(1 << key.x)
	var step: float = size / float(n)
	var parts: int = 7 + s.get_extra_levels() # A big cell is cut into 2 to the power of this.
	var stride: int = maxi((n << key.x) >> parts, 1)
	if stride << parts != n << key.x or n % stride != 0:
		stride = 1
	var vw: int = n + 1
	var out: PackedVector3Array = PackedVector3Array()
	out.resize(vw * vw)
	for i: int in range(0, vw, stride):
		var wall: Vector2 = s.wall_point(float(key.y) * size + float(i) * step)
		for j: int in range(0, vw, stride):
			var along: float = float(key.z) * size + float(j) * step
			out[j * vw + i] = Vector3(s.moisture_at(wall.x, wall.y, along), s.temperature_at(wall.x, wall.y, along), s.settled_at(wall.x, wall.y, along))
	if stride == 1:
		return out
	for j: int in range(0, vw, stride): # Fill in along the worked-out rows, then between them.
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
	return out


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
