class_name WayTownPlan
extends RefCounted
## Lays out the buildings of one town site: its town, if it has one, and the farmsteads in the
## fields around. Runs on worker threads, or in steps (begin() and step()) where there are none: only reads. The streets the ground shader paints come
## from the same WayTown.spot() positions and WaySettings.town_block. A ringed village is laid out by
## WayVillagePlan, which also makes its plinths.

enum Kind { COTTAGE, HOUSE, BLOCK, LANDMARK, FARMHOUSE, BARN, SILO, SHED }

const FLOATS: int = 16 ## Per building in a MultiMesh buffer: 12 for its place, then its tint.
const MOST_STRETCH: float = 1.5 ## Blocks are made up to this many times taller.
const _FARMS: int = 5 # Farmstead spots along each side of a site.

var kinds: Array[int] = [] ## How many meshes there are of each Kind.
var farms: bool = true
var buffers: Dictionary = {} ## Vector2i(kind, mesh number) -> PackedFloat32Array, around the site's middle.

var plinths: Array = [] ## Of a ringed village: mesh arrays, around plinths_at. Empty = none.
var plinths_at: Vector3 = Vector3.ZERO ## The village's middle, from the site's.

var _s: WaySettings
var _middle_around: float = 0.0 # Of the site, in metres. (Not a Vector2: too coarse so far round a Ringworld.)
var _middle_along: float = 0.0
var _site: Vector2i
var _town: WayTown # On the site, or null.
var _village: WayVillagePlan # While it is being laid out.
var _next_row: int = 0 # Of the town's blocks,
var _last_row: int = -1
var _next_farm: int = 0 # and the next farmstead spot.


func build(shared: WaySettings, site: Vector2i) -> void:
	begin(shared, site)
	while not step():
		pass


## For making it in small steps, where there are no threads, as on most web pages: call this, then step() until it says it is done.
func begin(shared: WaySettings, site: Vector2i) -> void:
	_s = shared.thread_copy()
	var size: float = _s.town_site_size()
	_middle_around = (float(site.x) + 0.5) * size
	_middle_along = (float(site.y) + 0.5) * size
	_site = site
	_town = _s.town_on(site)
	if _town != null and _town.rings > 0:
		_village = WayVillagePlan.new()
		_village.begin(self, _town, _s)
	elif _town != null and not _town.is_gate:
		_last_row = ceili(_town.radius / _s.town_block.y)
		_next_row = -_last_row
		add_in_town(_town, Vector2.ZERO, 0.0, Kind.LANDMARK, WayHash.unit(_town.site.x, _town.site.y, 60), 1.0)


## Does a little more. True once it is done.
func step() -> bool:
	if _village != null:
		if _village.step(self):
			_village = null
	elif _next_row <= _last_row:
		_lay_out_row(_town, _next_row)
		_next_row += 1
	elif farms and _s.farmland and _next_farm < _FARMS * _FARMS:
		@warning_ignore("integer_division")
		_lay_out_farm(_site, _next_farm % _FARMS, _next_farm / _FARMS, _s.town_site_size() / float(_FARMS), _town)
		_next_farm += 1
	else:
		return true
	return false


## One row of a town's blocks. A block has two rows of plots, back to back, each facing its own street. Tall buildings in the
## middle, then houses, then cottages, and gaps towards the edge.
func _lay_out_row(town: WayTown, j: int) -> void:
	var block: Vector2 = _s.town_block
	var reach: int = ceili(town.radius / block.x)
	var depth: float = (block.y - _s.street_width) * 0.5 # Of one row of plots.
	var plots: int = maxi(1, floori((block.x - _s.street_width) / 14.0))
	var plot: float = (block.x - _s.street_width) / float(plots)
	for i: int in range(-reach, reach + 1):
		if i == 0 and j == 0:
			continue # The square.
		for k: int in plots * 2:
			var roll: int = (i + 64) * 1024 + (j + 64) * 16 + k
			var side: float = 1.0 if k < plots else -1.0
			var at: Vector2 = Vector2(
					float(i) * block.x + (float(k % plots) - float(plots - 1) * 0.5) * plot,
					float(j) * block.y + side * (depth - 7.0))
			var out: float = at.length() / town.radius + (WayHash.unit(town.site.x, roll, 61) - 0.5) * 0.25
			if at.length() > town.radius * 0.93 or WayHash.unit(town.site.x, roll, 62) < smoothstep(0.35, 1.1, out) * 0.6 + 0.06:
				continue
			var kind: int = Kind.BLOCK if out < 0.3 else (Kind.HOUSE if out < 0.62 else Kind.COTTAGE)
			var stretch: float = lerpf(0.8, MOST_STRETCH, WayHash.unit(town.site.x, roll, 64)) if kind == Kind.BLOCK else 1.0
			add_in_town(town, at, 0.0 if side > 0.0 else PI, kind, WayHash.unit(town.site.y, roll, 63), stretch)


## Adds a building at a place in the town, in metres from its middle, raised this far above its ground.
func add_in_town(town: WayTown, at: Vector2, turn: float, kind: int, pick: float, stretch: float, raised: float = 0.0) -> void:
	var p: Vector2 = at.rotated(town.turn)
	# The town's own axes are x around and y along; a basis stands with z along, so turns go the other way.
	_place(town.around + p.x, town.along + p.y, town.height + raised, turn - town.turn, kind, pick, stretch)


## A farmhouse, a barn, a silo and a shed round a yard, where there are fields.
func _lay_out_farm(site: Vector2i, i: int, j: int, spacing: float, town: WayTown) -> void:
	var gx: int = site.x * _FARMS + i
	var gz: int = site.y * _FARMS + j
	if WayHash.unit(gx, gz, 70) > 0.6:
		return
	var around: float = (float(gx) + 0.15 + 0.7 * WayHash.unit(gx, gz, 71)) * spacing
	var along: float = (float(gz) + 0.15 + 0.7 * WayHash.unit(gx, gz, 72)) * spacing
	if town != null and Vector2(around - town.around, along - town.along).length() < town.radius * WayTown.LEVEL_END + 60.0:
		return
	var wall: Vector2 = _s.wall_point(around)
	var h: float = _s.height_at(wall.x, wall.y, along)
	var beside: Vector2 = _s.wall_point(around + 40.0)
	var climb_x: float = (_s.height_at(beside.x, beside.y, along) - h) / 40.0
	var climb_z: float = (_s.height_at(wall.x, wall.y, along + 40.0) - h) / 40.0
	var steep: float = 1.0 / sqrt(climb_x * climb_x + climb_z * climb_z + 1.0)
	var farm: float = _s.farm_cover(_s.settled_at(wall.x, wall.y, along), _s.moisture_at(wall.x, wall.y, along),
			_s.temperature_at(wall.x, wall.y, along), h, steep)
	if farm < 0.7:
		return
	var turn: float = float(int(WayHash.unit(gx, gz, 73) * 4.0)) * PI * 0.5 # Square to the fields.
	var yard: Array[Vector3] = [Vector3(0.0, -16.0, Kind.FARMHOUSE), Vector3(26.0, 2.0, Kind.BARN), Vector3(27.0, 19.0, Kind.SILO), Vector3(-19.0, 5.0, Kind.SHED)]
	for part: int in yard.size():
		var out: Vector2 = Vector2(yard[part].x, yard[part].y).rotated(-turn)
		var p: Vector2 = _s.wall_point(around + out.x)
		var ground: float = _s.height_at(p.x, p.y, along + out.y)
		var facing: float = turn + (-PI * 0.5 if part == 1 else (PI * 0.5 if part == 3 else 0.0)) # Onto the yard.
		_place(around + out.x, along + out.y, ground, facing, int(yard[part].z), WayHash.unit(gx, gz, 74 + part), 1.0)


## A place this far around, along and above the tube wall, in the space of a node at the site's middle on the
## tube wall, and how things stand there.
func stand(around: float, along: float, h: float) -> Transform3D:
	var radius: float = _s.radius()
	var angle: float = (around - _middle_around) / radius
	return Transform3D(WayFrame.basis_at(angle), WayFrame.point(angle, radius - h, along - _middle_along, Vector2(0.0, radius)))


## Adds a building, standing up from the ground where it is, in the space of a node at the site's
## middle on the tube wall. pick (0 to 1) chooses its mesh and tint.
func _place(around: float, along: float, h: float, turn: float, kind: int, pick: float, stretch: float) -> void:
	var stands: Transform3D = stand(around, along, h - 0.2) # A little into the ground.
	var basis: Basis = stands.basis * Basis(Vector3.UP, turn) * Basis.from_scale(Vector3(1.0, stretch, 1.0))
	var p: Vector3 = stands.origin
	var number: float = pick * float(kinds[kind])
	var key: Vector2i = Vector2i(kind, int(number))
	var tint: float = 0.86 + 0.2 * fposmod(number * 7.0, 1.0)
	var buffer: PackedFloat32Array = buffers.get(key, PackedFloat32Array())
	buffer.append_array([
		basis.x.x, basis.y.x, basis.z.x, p.x,
		basis.x.y, basis.y.y, basis.z.y, p.y,
		basis.x.z, basis.y.z, basis.z.z, p.z,
		tint, tint, tint, 1.0])
	buffers[key] = buffer
