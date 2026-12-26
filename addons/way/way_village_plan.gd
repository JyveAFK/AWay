class_name WayVillagePlan
extends RefCounted
## Lays out a ringed village: rings of low stone plinths round a square, with the bare ground in the gaps between them,
## bridges from plinth to plinth and ramps down to the ground. The rings, the maze of bridges and the streets on
## each plinth come from the FloatingCity generator (addons/floating_city); the buildings are the towns' own.
## Called by WayTownPlan, on its worker thread.

const _BLOCK_DEPTH: float = 36.0 # Metres across one ring of plinths.
const _BLOCK_WIDTH: float = 36.0 # About how wide a plinth is, going round.
const _CELL: float = 5.0 # Streets are one cell wide.
const _SQUARE: float = 16.0 # Radius of the plinth in the middle.
const _GREEN: float = 4.0 # Extra ground round it, for the ramps.
const _RAMP: float = 2.5 # Metres out for each metre down.
const _RAMP_WIDTH: float = 3.6
const _BRIDGE_WIDTH: float = 3.0
const _BRIDGE_STEPS: int = 4
const _RISE: float = 0.4 # Of a bridge, in its middle.
const _FOOT: float = 1.5 # How far plinths go into the ground.
const _UV_SIZE: float = 4.0 # Metres for one repeat of a texture.
const _EMPTY: float = 0.12 # Share of the plots left as gardens.

const _STONE: Color = Color(0.62, 0.59, 0.54)
const _PAVING: Color = Color(0.76, 0.72, 0.65)
const _STREET: Color = Color(0.6, 0.56, 0.5)
const _GARDEN: Color = Color(0.45, 0.58, 0.31)

## Plots tried for each kind of building, in cells along the street and back from it.
const _PLOTS: Dictionary[int, Vector2i] = {
	WayTownPlan.Kind.COTTAGE: Vector2i(2, 2),
	WayTownPlan.Kind.HOUSE: Vector2i(3, 2),
	WayTownPlan.Kind.BLOCK: Vector2i(3, 3),
}
const _SIDES: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]

var _plan: WayTownPlan
var _town: WayTown
var _tall: float = 1.0 # Of the plinths, above the ground.
var _turned: Basis = Basis.IDENTITY # As the town is.
var _origin: Vector3 = Vector3.ZERO # Of the mesh, in the site's space.
var _st: SurfaceTool = SurfaceTool.new()


## The radius a WayTown needs for this many rings.
static func radius_for(rings: int, gap: float, tall: float) -> float:
	var edge: float = _SQUARE + _GREEN + gap + float(rings) * (_BLOCK_DEPTH + gap) - gap
	# The corners of the plinths reach further out than their middles: 8 of them make the first ring, and at least 16 the others.
	edge = maxf(edge + tall * _RAMP + 1.0, edge / cos(PI / (8.0 if rings == 1 else 16.0)))
	return edge / (WayTown.LEVEL_START - 0.02)


func lay_out(plan: WayTownPlan, town: WayTown, settings: WaySettings) -> void:
	_plan = plan
	_town = town
	_tall = settings.plinth_height
	_turned = Basis(Vector3.UP, -town.turn)
	_origin = _place(Vector3.ZERO).origin
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([town.site, settings.seed, "village"])
	var rings: CityLayoutBlueprint = make_rings(town, settings)
	_add_square(rng.randf())
	for key: Vector2i in rings.nodes:
		_add_block(rings.nodes[key], rng)
	for pair: Array in rings.links:
		_add_bridge(rings.nodes[pair[0]], rings.nodes[pair[1]])
	_st.generate_tangents()
	plan.plinths = _st.commit_to_arrays()
	plan.plinths_at = _origin


## The rings of plinths, which of them are joined by bridges, and where.
func make_rings(town: WayTown, settings: WaySettings) -> CityLayoutBlueprint:
	var gap: float = settings.village_gap
	var s: CityLayoutBlueprint.Settings = CityLayoutBlueprint.Settings.new()
	s.ring_count = town.rings
	s.inner_radius = _SQUARE + _GREEN + gap * 0.5
	s.outer_radius = s.inner_radius + float(town.rings) * (_BLOCK_DEPTH + gap)
	s.target_block_width = _BLOCK_WIDTH
	s.lateral_gap = gap
	s.radial_gap = gap
	s.plinth_height = settings.plinth_height
	s.bridge_width = _BRIDGE_WIDTH
	s.landmark_chance = 0.0
	s.inner_ring_landmarks = false
	s.city_seed = hash([town.site, settings.seed, "rings"])
	return CityLayoutBlueprint.generate(s)


# ---------------------------------------------------------------- plinths

## The eight-sided plinth in the middle with the landmark, and a ramp on every other side.
func _add_square(pick: float) -> void:
	var corners: Array[Vector3] = []
	for k: int in 9:
		corners.append(Vector3(0.0, 0.0, _SQUARE / cos(PI / 8.0)).rotated(Vector3.UP, (float(k) - 0.5) * PI / 4.0))
	for k: int in 8:
		var out: Vector3 = Vector3.BACK.rotated(Vector3.UP, float(k) * PI / 4.0)
		var turned: Transform3D = Transform3D(Basis(Vector3.UP, float(k) * PI / 4.0), Vector3.ZERO)
		_quad(Transform3D.IDENTITY, [Vector3.ZERO, corners[k], corners[k + 1], Vector3.ZERO], Vector3.UP, _PAVING)
		_wall(Transform3D.IDENTITY, corners[k], corners[k + 1], out)
		if k % 2 == 0:
			_ramp(turned, Vector3(0.0, 0.0, _SQUARE), 1.0)
	_plan.add_in_town(_town, Vector2.ZERO, 0.0, WayTownPlan.Kind.LANDMARK, pick, 1.0, _tall)


func _add_block(node: CityNodeData, rng: RandomNumberGenerator) -> void:
	var here: Transform3D = node.block_transform()
	var half: float = node.plinth_depth * 0.5
	var grid: CityBlockGrid = CityBlockGrid.new(node, _CELL, 0.0)
	grid.mark_hub()
	for key: Vector2i in node.neighbors:
		grid.mark_street_to(node.attachments[key])
	# Down to the ground, towards the square and at the edge of the village.
	if node.ring == 0:
		grid.mark_street_to(Vector3(0.0, 0.0, -half))
		_ramp(here, Vector3(0.0, 0.0, -half), -1.0)
	if node.ring == _town.rings - 1:
		grid.mark_street_to(Vector3(0.0, 0.0, half))
		_ramp(here, Vector3(0.0, 0.0, half), 1.0)
	_add_buildings(node, grid, rng)
	for face: Dictionary in node.faces():
		_wall(here, face["a"], face["b"], face["normal"])
	_add_top(node, grid)


## The top, a row of cells at a time: streets, gardens on the plots left over, and paving.
func _add_top(node: CityNodeData, grid: CityBlockGrid) -> void:
	var here: Transform3D = node.block_transform()
	var half: float = node.plinth_depth * 0.5
	var from: float = -half
	for row: int in range(-grid.half_z, grid.half_z + 1):
		var start: float = (float(row) - 0.5) * _CELL
		if start > from + 0.01:
			_strip(node, from, start) # What the cells leave at the edge.
		var to: float = start + _CELL
		var most: int = grid.half_x
		while most >= 0 and not grid.has(Vector2i(most, row)):
			most -= 1
		if most < 0:
			_strip(node, start, to)
		else:
			var edge: float = (float(most) + 0.5) * _CELL
			for side: float in [-1.0, 1.0]:
				_quad(here, [Vector3(side * edge, 0.0, start), Vector3(side * node.half_width_at(start), 0.0, start),
						Vector3(side * node.half_width_at(to), 0.0, to), Vector3(side * edge, 0.0, to)], Vector3.UP, _PAVING)
			var first: int = -most
			for ix: int in range(-most, most + 1):
				var colour: Color = _colour_of(grid, Vector2i(ix, row))
				if ix == most or _colour_of(grid, Vector2i(ix + 1, row)) != colour:
					var left: float = (float(first) - 0.5) * _CELL
					var right: float = (float(ix) + 0.5) * _CELL
					_quad(here, [Vector3(left, 0.0, start), Vector3(right, 0.0, start), Vector3(right, 0.0, to), Vector3(left, 0.0, to)], Vector3.UP, colour)
					first = ix + 1
		from = to
	if half > from + 0.01:
		_strip(node, from, half)


func _strip(node: CityNodeData, from: float, to: float) -> void:
	var a: float = node.half_width_at(from)
	var b: float = node.half_width_at(to)
	_quad(node.block_transform(), [Vector3(-a, 0.0, from), Vector3(a, 0.0, from), Vector3(b, 0.0, to), Vector3(-b, 0.0, to)], Vector3.UP, _PAVING)


func _colour_of(grid: CityBlockGrid, cell: Vector2i) -> Color:
	if grid.is_open(cell):
		return _STREET
	return _GARDEN if grid.is_free(cell) else _PAVING


## One side of a plinth, down into the ground.
func _wall(here: Transform3D, a: Vector3, b: Vector3, out: Vector3) -> void:
	var down: Vector3 = Vector3.DOWN * (_tall + _FOOT)
	_quad(here, [a, b, b + down, a + down], out, _STONE)


## From the edge of a plinth down to the ground, in the direction ahead along z.
func _ramp(here: Transform3D, top: Vector3, ahead: float) -> void:
	var drop: float = _tall + 0.3 # A little into the ground.
	var foot: Vector3 = top + Vector3(0.0, -drop, ahead * drop * _RAMP)
	var side: Vector3 = Vector3.RIGHT * _RAMP_WIDTH * 0.5
	_quad(here, [top - side, top + side, foot + side, foot - side], Vector3.UP, _STREET)
	for turn: float in [-1.0, 1.0]:
		var a: Vector3 = top + side * turn
		var b: Vector3 = foot + side * turn
		_quad(here, [a, b, b, a + Vector3.DOWN * drop], Vector3.RIGHT * turn, _STONE)


## A low arch over the gap, its ends lying just on the plinths.
func _add_bridge(a: CityNodeData, b: CityNodeData) -> void:
	var from: Vector3 = a.to_world(a.attachments[b.key])
	var to: Vector3 = b.to_world(b.attachments[a.key])
	var ahead: Vector3 = (to - from).normalized()
	var length: float = from.distance_to(to) + 1.4
	var here: Transform3D = Transform3D(Basis(Vector3.UP.cross(ahead), Vector3.UP, ahead), (from + to) * 0.5)
	var half: float = _BRIDGE_WIDTH * 0.5
	for k: int in _BRIDGE_STEPS:
		var ends: Array[Vector3] = []
		for at: float in [float(k) / float(_BRIDGE_STEPS), float(k + 1) / float(_BRIDGE_STEPS)]:
			ends.append(Vector3(0.0, 0.03 + _RISE * sin(at * PI), (at - 0.5) * length))
		var side: Vector3 = Vector3.RIGHT * half
		var deep: Vector3 = Vector3.DOWN * 0.45
		_quad(here, [ends[0] - side, ends[0] + side, ends[1] + side, ends[1] - side], Vector3.UP, _STREET)
		_quad(here, [ends[0] - side + deep, ends[0] + side + deep, ends[1] + side + deep, ends[1] - side + deep], Vector3.DOWN, _STONE)
		for turn: float in [-1.0, 1.0]: # A low kerb along each edge, as tall outside as the deck is deep.
			var out: Vector3 = side * turn
			var inner: Vector3 = out * 0.86
			var kerb: Vector3 = Vector3.UP * 0.3
			_quad(here, [ends[0] + out + kerb, ends[1] + out + kerb, ends[1] + out + deep, ends[0] + out + deep], Vector3.RIGHT * turn, _STONE)
			_quad(here, [ends[0] + inner + kerb, ends[1] + inner + kerb, ends[1] + inner, ends[0] + inner], Vector3.LEFT * turn, _STONE)
			_quad(here, [ends[0] + inner + kerb, ends[1] + inner + kerb, ends[1] + out + kerb, ends[0] + out + kerb], Vector3.UP, _STONE)
			if k == 0 or k == _BRIDGE_STEPS - 1:
				var end: Vector3 = ends[0] if k == 0 else ends[1]
				_quad(here, [end + inner + kerb, end + out + kerb, end + out, end + inner], Vector3.FORWARD if k == 0 else Vector3.BACK, _STONE)


# ---------------------------------------------------------------- buildings

## Fills the plots along the streets, each building facing one: taller ones near the square, cottages at the edge.
func _add_buildings(node: CityNodeData, grid: CityBlockGrid, rng: RandomNumberGenerator) -> void:
	var out: float = float(node.ring + 1) / float(_town.rings)
	var free: Array[Vector2i] = grid.free_cells()
	CityLayoutBlueprint.shuffle(free, rng)
	for cell: Vector2i in free:
		if not grid.is_free(cell) or rng.randf() < _EMPTY:
			continue
		var kinds: Array[int] = [WayTownPlan.Kind.COTTAGE]
		if rng.randf() > out * 0.6:
			kinds.push_front(WayTownPlan.Kind.HOUSE)
		if _town.rings > 1 and node.ring == 0 and rng.randf() < 0.35:
			kinds.push_front(WayTownPlan.Kind.BLOCK)
		for kind: int in kinds:
			if _build_on(node, grid, cell, kind, rng):
				break


## Puts a building on a plot that takes in the cell and has a street in front, if there is one.
func _build_on(node: CityNodeData, grid: CityBlockGrid, cell: Vector2i, kind: int, rng: RandomNumberGenerator) -> bool:
	var plots: Array[Array] = [] # First cell, size, side of the street.
	for side: Vector2i in _SIDES:
		var size: Vector2i = _PLOTS[kind] if side.x == 0 else Vector2i(_PLOTS[kind].y, _PLOTS[kind].x)
		for i: int in size.x:
			for j: int in size.y:
				var first: Vector2i = cell - Vector2i(i, j)
				if grid.can_place(first, size) and grid.street_directions(first, size).has(side):
					plots.append([first, size, side])
	if plots.is_empty():
		return false
	var plot: Array = plots[rng.randi() % plots.size()]
	grid.occupy(plot[0], plot[1])
	var at: Vector3 = node.to_world(grid.rect_center(plot[0], plot[1]))
	var facing: Vector2i = plot[2]
	_plan.add_in_town(_town, Vector2(at.x, at.z), node.facing_angle + atan2(float(facing.x), float(facing.y)), kind, rng.randf(), 1.0, _tall)
	return true


# ---------------------------------------------------------------- mesh

## Where a point of the village is in the site's space, with which way is up there. The village is
## worked out flat, x around and z along before the town is turned, y up from the top of the plinths.
func _place(p: Vector3) -> Transform3D:
	var at: Vector2 = Vector2(p.x, p.z).rotated(_town.turn)
	return _plan.stand(_town.around + at.x, _town.along + at.y, _town.height + _tall + p.y)


## A flat four-cornered face, or three-cornered if two of its corners are the same.
func _quad(here: Transform3D, corners: Array[Vector3], out: Vector3, colour: Color) -> void:
	var normal: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0])
	if normal.length_squared() < 0.000001:
		normal = (corners[3] - corners[0]).cross(corners[2] - corners[0])
	var turned: bool = normal.dot(out) < 0.0
	normal = (-normal if turned else normal).normalized()
	_st.set_color(colour.srgb_to_linear())
	var points: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var facing: Vector3 = _turned * (here.basis * normal)
	for corner: Vector3 in corners:
		var stands: Transform3D = _place(here * corner)
		points.append(stands.origin - _origin)
		normals.append(stands.basis * facing)
		uvs.append(CityGeometry.box_uv(corner, normal, _UV_SIZE))
	for second: int in [1, 2]:
		if (corners[second] - corners[0]).cross(corners[second + 1] - corners[0]).length_squared() < 0.000001:
			continue
		for i: int in ([0, second + 1, second] if turned else [0, second, second + 1]):
			_st.set_normal(normals[i])
			_st.set_uv(uvs[i])
			_st.add_vertex(points[i])
