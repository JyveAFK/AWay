class_name WayWheelShapes
extends WayPlaceholders
## The built-in buildings and bridges of a wheel station: white, stepped back floor by floor, with flat earth-brown roofs and planted
## terraces. Like the ones in WayPlaceholders they are made from boxes with vertex colours, in metres, origin at the middle of the footprint
## on the ground, front facing +Z (the river). Vertex alpha 0.5 marks glass. All have foundations, for ground that is not quite level.
##
## From afar a building is a few plain boxes, the same for every kind, so that a whole area of them is a single MultiMesh.

enum Kind { VILLA, TERRACE, FLATS, TOWER, FARMHOUSE, BARN, GREENHOUSE, PAVILION, BRIDGE }

## Your own models, for WayModels: one id for each Kind.
const IDS: Array[String] = ["wheel/villa", "wheel/terrace", "wheel/flats", "wheel/tower", "wheel/farmhouse", "wheel/barn",
	"wheel/greenhouse", "wheel/pavilion", "wheel/bridge"]
## Metres of ground each Kind takes, along the front and back from it. A bridge's depends on the river.
const FOOTPRINTS: Array[Vector2] = [Vector2(20.0, 14.0), Vector2(44.0, 14.0), Vector2(44.0, 16.0), Vector2(18.0, 16.0), Vector2(16.0, 12.0),
	Vector2(24.0, 12.0), Vector2(26.0, 9.0), Vector2(10.0, 10.0), Vector2(6.0, 0.0)]
const DEEP: float = 5.0 ## Metres that foundations go down.
const BAY: float = 26.0 ## Metres between the piers of a bridge, about.
const MOST_BAYS: int = 14

const _WHITES: Array[Color] = [Color(0.95, 0.93, 0.89), Color(0.96, 0.91, 0.84), Color(0.92, 0.92, 0.92)]
const _ROOF: Color = Color(0.50, 0.36, 0.26)
const _DECK: Color = Color(0.70, 0.52, 0.40)
const _PLANTS: Color = Color(0.24, 0.40, 0.17)
const _STONE: Color = Color(0.80, 0.76, 0.70)
const _PANE: Color = Color(0.42, 0.50, 0.55, 0.5)
const _FLOOR: float = 3.3


## A building's mesh, and what stands in for it from afar.
class Shape:
	var mesh: Mesh
	var blocks: Array[AABB] = []

	## Several meshes to choose from can share the blocks of the first.
	static func of(whole: Mesh) -> Shape:
		var shape: Shape = Shape.new()
		shape.mesh = whole
		var room: AABB = whole.get_aabb()
		room.size.y += minf(room.position.y, 0.0)
		room.position.y = 0.0
		shape.blocks.append(room)
		return shape


## The built-in ones of a Kind. For BRIDGE, one for each number of bays, from 1 to MOST_BAYS.
static func shapes(kind: Kind) -> Array[Shape]:
	var out: Array[Shape] = []
	match kind:
		Kind.VILLA:
			for i: int in 3:
				out.append(_stepped(_WHITES[i], [Vector2(15.0 + i, 11.0), Vector2(10.0, 7.5 - i * 0.6)], [0.0, -2.0 + 2.0 * i], 3.4))
		Kind.TERRACE:
			for i: int in 2:
				out.append(_stepped(_WHITES[i], [Vector2(42.0, 12.0), Vector2(40.0, 9.5), Vector2(18.0 + 10.0 * i, 7.0)], [0.0, 0.0, -8.0 + 13.0 * i], 7.0))
		Kind.FLATS:
			for i: int in 2:
				out.append(_stepped(_WHITES[i * 2], [Vector2(42.0, 15.0), Vector2(40.0, 13.0), Vector2(34.0, 11.0), Vector2(26.0, 9.0), Vector2(14.0, 7.0)].slice(0, 5 - i),
						[0.0, 0.0, 2.0 - 4.0 * i, 4.0 - 8.0 * i, 6.0], 4.2))
		Kind.TOWER:
			var floors: PackedVector2Array = PackedVector2Array()
			var moved: PackedFloat32Array = PackedFloat32Array()
			for i: int in 9:
				floors.append(Vector2(16.0 - float(i) * 0.9, 14.0 - float(i) * 0.9))
				moved.append(0.0)
			out.append(_stepped(_WHITES[0], floors, moved, 5.0))
		Kind.FARMHOUSE:
			out.append(_stepped(_WHITES[1], [Vector2(14.0, 9.0), Vector2(8.0, 6.0)], [0.0, -2.5], 3.5))
		Kind.BARN:
			out.append(_barn())
		Kind.GREENHOUSE:
			out.append(_greenhouse())
		Kind.PAVILION:
			out.append(_pavilion())
		Kind.BRIDGE:
			for bays: int in range(1, MOST_BAYS + 1):
				out.append(_bridge(bays))
	return out


## The box that far buildings are made of: 1 m each way, its bottom in the middle at the origin, white with a band of shade for the windows, and a brown roof.
static func far_block() -> ArrayMesh:
	var st: SurfaceTool = _begin()
	_box(st, Transform3D.IDENTITY, Vector3(0.0, 0.5, 0.0), Vector3.ONE, Color(0.80, 0.79, 0.77))
	_quad(st, Transform3D.IDENTITY, [Vector3(-0.5, 1.001, 0.5), Vector3(0.5, 1.001, 0.5), Vector3(0.5, 1.001, -0.5), Vector3(-0.5, 1.001, -0.5)], Vector3.UP, _ROOF)
	return _finish(st)


# ---------------------------------------------------------------- buildings

## Floors on top of each other, each with a size (along the front and back) and moved sideways. They are level at the back, so every
## roof is a terrace in front of the floor above it, with plants along its edge. bay = metres between the posts in the windows.
static func _stepped(wall: Color, floors: PackedVector2Array, moved: PackedFloat32Array, bay: float) -> Shape:
	var st: SurfaceTool = _begin()
	var shape: Shape = Shape.new()
	var none: Transform3D = Transform3D.IDENTITY
	var back: float = -floors[0].y * 0.5
	# A stone terrace all round, on its foundations.
	_box(st, none, Vector3(0.0, (0.25 - DEEP) * 0.5, 0.5), Vector3(floors[0].x + 3.0, DEEP + 0.25, floors[0].y + 3.0), _STONE)
	for i: int in floors.size():
		var size: Vector3 = Vector3(floors[i].x, _FLOOR, floors[i].y)
		var low: float = 0.25 + float(i) * _FLOOR
		var middle: Vector3 = Vector3(moved[i], low + _FLOOR * 0.5, back + size.z * 0.5)
		var front: float = middle.z + size.z * 0.5
		_box(st, none, middle, size, wall)
		shape.blocks.append(AABB(middle - size * 0.5, size))
		# Glass along the front between white posts, and strips of it round the other sides.
		_box(st, none, Vector3(middle.x, low + 1.45, front), Vector3(size.x - 1.6, 2.2, 0.12), _PANE)
		var posts: int = maxi(roundi((size.x - 1.6) / bay), 1)
		for k: int in range(1, posts):
			_box(st, none, Vector3(middle.x + (float(k) / float(posts) - 0.5) * (size.x - 1.6), low + 1.45, front + 0.08), Vector3(0.5, 2.3, 0.2), wall)
		_box(st, none, Vector3(middle.x, low + 1.7, middle.z - size.z * 0.12), Vector3(size.x + 0.12, 1.3, size.z * 0.5), _PANE)
		_box(st, none, Vector3(middle.x, low + 1.7, middle.z), Vector3(size.x * 0.7, 1.1, size.z + 0.08), _PANE)
		# The roof: an edge that casts a line of shade, and either a terrace or plain brown.
		var top: float = low + _FLOOR
		_box(st, none, Vector3(middle.x, top - 0.12, middle.z + 0.2), Vector3(size.x + 0.9, 0.36, size.z + 0.9), wall.darkened(0.06))
		var last: bool = i == floors.size() - 1
		_box(st, none, Vector3(middle.x, top, middle.z + 0.2), Vector3(size.x + 0.3, 0.2, size.z + 0.3), _ROOF if last else _DECK)
		if not last:
			_box(st, none, Vector3(middle.x, top + 0.35, front + 0.1), Vector3(size.x - 0.4, 0.7, 0.8), _PLANTS.lightened(0.06 * float(i % 3)))
			for side: float in [-1.0, 1.0]:
				_box(st, none, Vector3(middle.x + side * (size.x * 0.5 - 0.3), top + 0.3, middle.z), Vector3(0.7, 0.6, size.z - 0.6), _PLANTS)
		elif size.x > 9.0: # Something on the roof: a skylight and a pergola's worth of shade.
			_box(st, none, Vector3(middle.x - size.x * 0.2, top + 0.4, middle.z), Vector3(size.x * 0.3, 0.7, size.z * 0.4), _PANE)
			_box(st, none, Vector3(middle.x + size.x * 0.25, top + 0.9, middle.z), Vector3(2.4, 1.6, 2.4), wall)
	shape.mesh = _finish(st)
	return shape


static func _barn() -> Shape:
	var st: SurfaceTool = _begin()
	var none: Transform3D = Transform3D.IDENTITY
	_box(st, none, Vector3(0.0, (0.2 - DEEP) * 0.5, 0.0), Vector3(23.0, DEEP + 0.2, 12.5), _STONE)
	_house(st, none, Vector3(21.0, 4.8, 10.5), 2.6, _WHITES[1], _ROOF, false, 0.8)
	_box(st, none, Vector3(-3.0, 1.9, 5.3), Vector3(5.0, 3.8, 0.12), _WOOD)
	_box(st, none, Vector3(6.0, 2.6, 5.3), Vector3(6.0, 1.2, 0.12), _PANE)
	var shape: Shape = Shape.new()
	shape.mesh = _finish(st)
	shape.blocks = [AABB(Vector3(-10.5, 0.0, -5.25), Vector3(21.0, 6.0, 10.5))]
	return shape


static func _greenhouse() -> Shape:
	var st: SurfaceTool = _begin()
	var none: Transform3D = Transform3D.IDENTITY
	_box(st, none, Vector3(0.0, (0.7 - DEEP) * 0.5, 0.0), Vector3(25.0, DEEP + 0.7, 8.6), _WHITES[0])
	_house(st, none, Vector3(24.4, 2.4, 8.0), 2.0, _PANE.lightened(0.25), _PANE.lightened(0.18), false)
	for i: int in 7:
		var x: float = (float(i) / 6.0 - 0.5) * 24.4
		for side: float in [-1.0, 1.0]:
			_box(st, none, Vector3(x, 1.3, side * 4.05), Vector3(0.25, 2.6, 0.2), _WHITES[0])
			var lean: Transform3D = Transform3D(Basis(Vector3.RIGHT, side * atan2(2.0, 4.45)), Vector3(x, 3.35, side * 2.2))
			_box(st, lean, Vector3.ZERO, Vector3(0.25, 0.22, 4.9), _WHITES[0])
	var shape: Shape = Shape.new()
	shape.mesh = _finish(st)
	shape.blocks = [AABB(Vector3(-12.2, 0.0, -4.0), Vector3(24.4, 3.3, 8.0))]
	return shape


## A round roof on eight posts.
static func _pavilion() -> Shape:
	var st: SurfaceTool = _begin()
	_cone(st, Vector3(0.0, -DEEP, 0.0), 4.6, 4.6, DEEP + 0.4, 16, _STONE)
	_cone(st, Vector3(0.0, 0.4, 0.0), 4.6, 0.01, 0.01, 16, _DECK)
	for i: int in 8:
		var turn: Transform3D = Transform3D(Basis(Vector3.UP, TAU * float(i) / 8.0), Vector3.ZERO)
		_box(st, turn, Vector3(0.0, 2.0, 3.9), Vector3(0.35, 3.2, 0.35), _WHITES[0])
	_cone(st, Vector3(0.0, 3.5, 0.0), 4.9, 4.9, 0.4, 16, _WHITES[0])
	_cone(st, Vector3(0.0, 3.9, 0.0), 5.0, 0.6, 1.7, 16, _ROOF)
	_cone(st, Vector3(0.0, 5.6, 0.0), 0.6, 0.05, 1.0, 8, _WHITES[0])
	var shape: Shape = Shape.new()
	shape.mesh = _finish(st)
	shape.blocks = [AABB(Vector3(-3.6, 0.0, -3.6), Vector3(7.2, 4.6, 7.2))]
	return shape


# ---------------------------------------------------------------- bridges

## How far a bridge's deck is above the banks: a slow rise to the middle. t = -1 to 1 along it.
static func deck_at(t: float, bays: int) -> float:
	return 0.15 + (1.6 + 0.35 * float(bays)) * (1.0 - t * t)


## A white bridge on arches along Z, over the river, `bays` x BAY metres long.
static func _bridge(bays: int) -> Shape:
	var st: SurfaceTool = _begin()
	var steps: int = 8 # In each arch.
	var half: float = 2.6
	var wall: Color = _WHITES[0]
	var long: float = BAY * float(bays)
	var cuts: Array[Vector3] = [] # Along, deck, underside.
	for bay: int in bays:
		for i: int in steps + 1:
			var u: float = float(i) / float(steps) * 2.0 - 1.0
			var z: float = (float(bay) + 0.5 + u * 0.46) * BAY - long * 0.5
			var top: float = deck_at(z / (long * 0.5), bays)
			cuts.append(Vector3(z, top, lerpf(-4.5, top - 0.7, sqrt(maxf(1.0 - u * u, 0.0)))))
	cuts.push_front(Vector3(-long * 0.5, deck_at(-1.0, bays), -DEEP))
	cuts.append(Vector3(long * 0.5, deck_at(1.0, bays), -DEEP))
	for i: int in cuts.size() - 1:
		var a: Vector3 = cuts[i]
		var b: Vector3 = cuts[i + 1]
		var pier: bool = (i % (steps + 1)) == 0 # Down into the river bed.
		var low_a: float = -10.0 if pier and i > 0 and i < cuts.size() - 2 else a.z
		var low_b: float = -10.0 if pier and i > 0 and i < cuts.size() - 2 else b.z
		_across(st, [Vector2(-half, a.y), Vector2(half, a.y)], [Vector2(-half, b.y), Vector2(half, b.y)], a.x, b.x, Vector3.UP, _DECK)
		_across(st, [Vector2(half, low_a), Vector2(-half, low_a)], [Vector2(half, low_b), Vector2(-half, low_b)], a.x, b.x, Vector3.DOWN, wall.darkened(0.1))
		for side: float in [-1.0, 1.0]:
			var out: float = side * (half + 0.3)
			_across(st, [Vector2(out, low_a), Vector2(out, a.y + 0.95)], [Vector2(out, low_b), Vector2(out, b.y + 0.95)], a.x, b.x, Vector3(side, 0.0, 0.0), wall)
			_across(st, [Vector2(out, a.y + 0.95), Vector2(side * half, a.y + 0.95)], [Vector2(out, b.y + 0.95), Vector2(side * half, b.y + 0.95)], a.x, b.x, Vector3.UP, wall)
			_across(st, [Vector2(side * half, a.y), Vector2(side * half, a.y + 0.95)], [Vector2(side * half, b.y), Vector2(side * half, b.y + 0.95)], a.x, b.x, Vector3(-side, 0.0, 0.0), wall)
		if pier and i > 0 and i < cuts.size() - 2:
			for end: float in [a.x, b.x]:
				var facing: Vector3 = Vector3(0.0, 0.0, signf(end - (a.x + b.x) * 0.5))
				_face(st, [Vector3(-half - 0.3, -10.0, end), Vector3(half + 0.3, -10.0, end), Vector3(half + 0.3, a.z, end), Vector3(-half - 0.3, a.z, end)], facing, wall)
	var shape: Shape = Shape.new()
	shape.mesh = _finish(st)
	for k: int in 3: # Low, high and low again.
		var from: float = (float(k) / 3.0 - 0.5) * long
		shape.blocks.append(AABB(Vector3(-half, deck_at(0.66 if k != 1 else 0.2, bays) - 1.0, from), Vector3(half * 2.0, 1.5, long / 3.0)))
	return shape


## A strip from one cut across to the next.
static func _across(st: SurfaceTool, one: Array[Vector2], other: Array[Vector2], from: float, to: float, normal: Vector3, colour: Color) -> void:
	_face(st, [Vector3(one[0].x, one[0].y, from), Vector3(one[1].x, one[1].y, from), Vector3(other[1].x, other[1].y, to), Vector3(other[0].x, other[0].y, to)], normal, colour)


## A four-sided face with its front on the side of its normal, whichever way its corners go.
static func _face(st: SurfaceTool, corners: Array[Vector3], normal: Vector3, colour: Color) -> void:
	if (corners[1] - corners[0]).cross(corners[2] - corners[0]).dot(normal) > 0.0:
		corners.reverse()
	_quad(st, Transform3D.IDENTITY, corners, normal, colour)
