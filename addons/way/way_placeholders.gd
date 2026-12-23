class_name WayPlaceholders
extends RefCounted
## Simple built-in buildings made from boxes and cones with vertex colours, in metres, origin at
## the middle of the footprint on the ground, front facing +Z. Swap any of them for your own
## through a WayPropSet. Vertex alpha 0.5 marks glass. From TerrainTunnel's placeholders
## (Downhill Surf's town and SolarPunkGlider's farm).

const _WALLS: Array[Color] = [Color(0.97, 0.95, 0.88), Color(0.98, 0.9, 0.78), Color(0.93, 0.93, 0.96), Color(0.99, 0.85, 0.72), Color(0.86, 0.9, 0.8)]
const _ROOFS: Array[Color] = [Color(0.72, 0.3, 0.22), Color(0.3, 0.42, 0.5), Color(0.8, 0.5, 0.26), Color(0.32, 0.5, 0.42), Color(0.5, 0.33, 0.3)]
const _BARN_WALLS: Array[Color] = [Color(0.66, 0.24, 0.18), Color(0.42, 0.3, 0.22), Color(0.3, 0.45, 0.33), Color(0.8, 0.75, 0.62)]
const _WOOD: Color = Color(0.45, 0.3, 0.22)
const _GLASS: Color = Color(0.32, 0.45, 0.6, 0.5)
const _SOLAR: Color = Color(0.12, 0.2, 0.38)


## The placeholder meshes for a WayTownPlan.Kind.
static func make(kind: int) -> Array:
	match kind:
		WayTownPlan.Kind.COTTAGE:
			return _several(4, cottage)
		WayTownPlan.Kind.HOUSE:
			return _several(4, town_house)
		WayTownPlan.Kind.BLOCK:
			return _several(3, block)
		WayTownPlan.Kind.LANDMARK:
			return [clock_tower(), chapel()]
		WayTownPlan.Kind.FARMHOUSE:
			return _several(2, farmhouse)
		WayTownPlan.Kind.BARN:
			return _several(2, barn)
		WayTownPlan.Kind.SILO:
			return _several(1, silo)
	return _several(1, shed)


static func _several(count: int, maker: Callable) -> Array:
	var out: Array = []
	for i: int in count:
		out.append(maker.call(i + 1))
	return out


# ---------------------------------------------------------------- building blocks

static func _begin() -> SurfaceTool:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.index()
	return st.commit()


@warning_ignore("shadowed_global_identifier")
static func _random(seed: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed
	return rng


static func _pick(rng: RandomNumberGenerator, colours: Array[Color]) -> Color:
	return colours[rng.randi() % colours.size()]


static func _quad(st: SurfaceTool, xf: Transform3D, corners: Array[Vector3], normal: Vector3, colour: Color) -> void:
	st.set_color(colour.srgb_to_linear())
	st.set_normal((xf.basis * normal).normalized())
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.add_vertex(xf * corners[i])


static func _tri(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3, colour: Color) -> void:
	st.set_color(colour.srgb_to_linear())
	st.set_normal((xf.basis * (b - a).cross(c - a)).normalized())
	for p: Vector3 in [a, c, b]:
		st.add_vertex(xf * p)


## A box by its middle and size. No underside: nobody sees it.
static func _box(st: SurfaceTool, xf: Transform3D, middle: Vector3, size: Vector3, colour: Color) -> void:
	var h: Vector3 = size * 0.5
	var faces: Array[Basis] = [ # Outwards, then the two directions across the face.
		Basis(Vector3.RIGHT, Vector3.BACK, Vector3.UP),
		Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.UP),
		Basis(Vector3.UP, Vector3.RIGHT, Vector3.BACK),
		Basis(Vector3.BACK, Vector3.LEFT, Vector3.UP),
		Basis(Vector3.FORWARD, Vector3.RIGHT, Vector3.UP),
	]
	for f: Basis in faces:
		var c: Vector3 = middle + f.x * h
		var u: Vector3 = f.y * h
		var v: Vector3 = f.z * h
		_quad(st, xf, [c - u - v, c + u - v, c + u + v, c - u + v], f.x, colour)


## Cone (r1 above r0) or cylinder along +Y from its base, without ends.
static func _cone(st: SurfaceTool, base: Vector3, r0: float, r1: float, tall: float, sides: int, colour: Color) -> void:
	st.set_color(colour.srgb_to_linear())
	for i: int in sides:
		var corners: Array[Vector3] = []
		var normals: Array[Vector3] = []
		for k: int in 2:
			var out: Vector3 = Vector3.RIGHT.rotated(Vector3.DOWN, TAU * float(i + k) / float(sides))
			corners.append_array([base + out * r0, base + out * r1 + Vector3(0.0, tall, 0.0)])
			normals.append((out + Vector3(0.0, (r0 - r1) / tall, 0.0)).normalized())
		for c: int in [0, 2, 1, 2, 3, 1]:
			st.set_normal(normals[c >> 1])
			st.add_vertex(corners[c])


## Walls with a gable roof, its ridge along x, sunk a little into the ground. solar = the share of
## the front slope with solar panels.
static func _house(st: SurfaceTool, xf: Transform3D, size: Vector3, roof_tall: float, wall: Color, roof: Color, details: bool, solar: float = 0.0) -> void:
	var w: float = size.x
	var h: float = size.y
	var d: float = size.z
	_box(st, xf, Vector3(0.0, h * 0.5 - 0.75, 0.0), Vector3(w, h + 1.5, d), wall)
	var top: float = h + roof_tall
	var x: float = w * 0.5 + 0.45 # Roof overhang.
	var z: float = d * 0.5 + 0.45
	var eave: float = h - 0.15
	var back: Vector3 = Vector3(0.0, z, -roof_tall).normalized()
	var front: Vector3 = Vector3(0.0, z, roof_tall).normalized()
	_quad(st, xf, [Vector3(-x, eave, -z), Vector3(x, eave, -z), Vector3(x, top, 0.0), Vector3(-x, top, 0.0)], back, roof)
	_quad(st, xf, [Vector3(x, eave, z), Vector3(-x, eave, z), Vector3(-x, top, 0.0), Vector3(x, top, 0.0)], front, roof.darkened(0.08))
	_tri(st, xf, Vector3(w * 0.5, h, -d * 0.5), Vector3(w * 0.5, top - 0.1, 0.0), Vector3(w * 0.5, h, d * 0.5), wall)
	_tri(st, xf, Vector3(-w * 0.5, h, d * 0.5), Vector3(-w * 0.5, top - 0.1, 0.0), Vector3(-w * 0.5, h, -d * 0.5), wall)
	if solar > 0.0: # Panels lying on the front slope, a hand's width above it.
		var lean: Transform3D = Transform3D(Basis(Vector3.RIGHT, atan2(roof_tall, z)), Vector3(0.0, (eave + top) * 0.5, z * 0.5) + front * 0.12)
		_box(st, xf * lean, Vector3.ZERO, Vector3(w * solar, 0.08, sqrt(z * z + roof_tall * roof_tall) * 0.72), _SOLAR)
	if not details:
		return
	_box(st, xf, Vector3(-w * 0.15, 1.0, d * 0.5 + 0.03), Vector3(1.0, 2.0, 0.08), _WOOD)
	for floor_y: float in ([1.6, 4.3] if h > 4.5 else [1.6]):
		for wx: float in [w * 0.22, -w * 0.38]:
			_box(st, xf, Vector3(wx, floor_y, d * 0.5 + 0.03), Vector3(1.0, 1.0, 0.08), _GLASS)
			_box(st, xf, Vector3(wx, floor_y, -d * 0.5 - 0.03), Vector3(1.0, 1.0, 0.08), _GLASS)
	_box(st, xf, Vector3(-w * 0.3, top - 0.2, -d * 0.18), Vector3(0.6, 1.6, 0.6), wall.darkened(0.25))


# ---------------------------------------------------------------- towns

## A cottage about 8 x 6 m.
@warning_ignore("shadowed_global_identifier")
static func cottage(seed: int) -> ArrayMesh:
	var rng: RandomNumberGenerator = _random(seed)
	var st: SurfaceTool = _begin()
	var size: Vector3 = Vector3(rng.randf_range(7.0, 9.5), rng.randf_range(3.0, 3.8), rng.randf_range(5.5, 7.0))
	_house(st, Transform3D.IDENTITY, size, rng.randf_range(2.0, 3.0), _pick(rng, _WALLS), _pick(rng, _ROOFS), true, 0.6 if seed % 2 == 0 else 0.0)
	return _finish(st)


## A town house of two or three floors, about 11 x 9 m.
@warning_ignore("shadowed_global_identifier")
static func town_house(seed: int) -> ArrayMesh:
	var rng: RandomNumberGenerator = _random(seed + 20)
	var st: SurfaceTool = _begin()
	var size: Vector3 = Vector3(rng.randf_range(10.0, 12.0), 6.0 + 2.8 * float(seed % 2), rng.randf_range(8.0, 10.0))
	_house(st, Transform3D.IDENTITY, size, rng.randf_range(2.8, 3.8), _pick(rng, _WALLS), _pick(rng, _ROOFS), true)
	return _finish(st)


## A flat-roofed block of flats or offices, about 13 x 11 m and four to six floors.
@warning_ignore("shadowed_global_identifier")
static func block(seed: int) -> ArrayMesh:
	var rng: RandomNumberGenerator = _random(seed + 40)
	var st: SurfaceTool = _begin()
	var floors: int = 3 + seed
	var size: Vector3 = Vector3(rng.randf_range(12.0, 13.5), float(floors) * 3.2 + 0.6, rng.randf_range(10.0, 11.5))
	var wall: Color = _pick(rng, _WALLS)
	_box(st, Transform3D.IDENTITY, Vector3(0.0, size.y * 0.5 - 1.0, 0.0), size + Vector3(0.0, 2.0, 0.0), wall)
	_box(st, Transform3D.IDENTITY, Vector3(0.0, size.y + 0.2, 0.0), Vector3(size.x + 0.5, 0.4, size.z + 0.5), wall.darkened(0.25))
	_box(st, Transform3D.IDENTITY, Vector3(size.x * 0.2, size.y + 1.4, 0.0), Vector3(3.0, 2.2, 3.0), wall.darkened(0.15))
	for f: int in floors:
		for side: float in [-1.0, 1.0]:
			_box(st, Transform3D.IDENTITY, Vector3(0.0, 1.9 + float(f) * 3.2, side * (size.z * 0.5 + 0.03)), Vector3(size.x * 0.85, 1.3, 0.08), _GLASS)
	return _finish(st)


## A clock tower about 28 m tall.
static func clock_tower() -> ArrayMesh:
	var st: SurfaceTool = _begin()
	var stone: Color = Color(0.9, 0.85, 0.76)
	var trim: Color = Color(0.78, 0.72, 0.64)
	var none: Transform3D = Transform3D.IDENTITY
	_box(st, none, Vector3(0.0, 0.5, 0.0), Vector3(7.5, 3.0, 7.5), trim)
	_box(st, none, Vector3(0.0, 10.0, 0.0), Vector3(5.2, 17.0, 5.2), stone)
	_box(st, none, Vector3(0.0, 18.7, 0.0), Vector3(5.9, 0.4, 5.9), trim)
	_box(st, none, Vector3(0.0, 21.0, 0.0), Vector3(5.6, 4.2, 5.6), stone)
	_box(st, none, Vector3(0.0, 23.2, 0.0), Vector3(6.1, 0.4, 6.1), trim)
	for k: int in 4: # A pale face each side, its hands at ten to two.
		var face: Transform3D = Transform3D(Basis(Vector3.UP, float(k) * PI * 0.5), Vector3.ZERO)
		_box(st, face, Vector3(0.0, 21.0, 2.85), Vector3(2.8, 2.8, 0.1), Color(0.98, 0.96, 0.88))
		for hand: float in [0.55, -0.95]:
			var turned: Transform3D = face * Transform3D(Basis(Vector3.BACK, hand), Vector3(0.0, 21.0, 2.93))
			_box(st, turned, Vector3(0.0, 0.5, 0.0), Vector3(0.12, 1.0, 0.05), Color(0.12, 0.12, 0.14))
	_spire(st, Vector3(0.0, 23.4, 0.0), 3.2, 4.6, Color(0.32, 0.48, 0.52))
	return _finish(st)


## A small chapel: a nave about 8 x 15 m with a tower and spire at the front.
static func chapel() -> ArrayMesh:
	var st: SurfaceTool = _begin()
	var stone: Color = Color(0.86, 0.83, 0.76)
	var roof: Color = Color(0.36, 0.4, 0.44)
	# The nave runs along z: a house turned a quarter.
	_house(st, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.0, 0.0, -2.0)), Vector3(15.0, 6.0, 8.0), 4.0, stone, roof, false)
	_box(st, Transform3D.IDENTITY, Vector3(0.0, 6.5, 7.0), Vector3(4.2, 15.0, 4.2), stone)
	_box(st, Transform3D.IDENTITY, Vector3(0.0, 1.4, 9.14), Vector3(1.6, 2.8, 0.1), _WOOD)
	for z: float in [-8.0, -3.0, 2.0]:
		for x: float in [-4.03, 4.03]:
			_box(st, Transform3D.IDENTITY, Vector3(x, 3.0, z), Vector3(0.08, 2.4, 1.0), _GLASS)
	_spire(st, Vector3(0.0, 14.0, 7.0), 2.3, 7.5, roof)
	return _finish(st)


## A four-sided pointed roof.
static func _spire(st: SurfaceTool, base: Vector3, half: float, tall: float, colour: Color) -> void:
	var corners: Array[Vector3] = [Vector3(-half, 0.0, -half), Vector3(half, 0.0, -half), Vector3(half, 0.0, half), Vector3(-half, 0.0, half)]
	for k: int in 4:
		_tri(st, Transform3D(Basis.IDENTITY, base), corners[(k + 1) % 4], corners[k], Vector3(0.0, tall, 0.0), colour.darkened(0.08 * float(k % 2)))


# ---------------------------------------------------------------- farms

## A two-storey farmhouse about 10 x 7 m with a porch.
@warning_ignore("shadowed_global_identifier")
static func farmhouse(seed: int) -> ArrayMesh:
	var rng: RandomNumberGenerator = _random(seed + 60)
	var st: SurfaceTool = _begin()
	var roof: Color = _pick(rng, _ROOFS)
	_house(st, Transform3D.IDENTITY, Vector3(rng.randf_range(9.0, 11.0), 5.6, rng.randf_range(6.5, 7.5)), 3.0, _pick(rng, _WALLS), roof, true, 0.7 if seed % 2 == 0 else 0.0)
	_box(st, Transform3D.IDENTITY, Vector3(-1.5, 2.6, 4.2), Vector3(2.6, 0.2, 1.6), roof.darkened(0.1))
	return _finish(st)


## A big barn about 20 x 11 m, its big doors in the long front.
@warning_ignore("shadowed_global_identifier")
static func barn(seed: int) -> ArrayMesh:
	var rng: RandomNumberGenerator = _random(seed + 80)
	var st: SurfaceTool = _begin()
	var wall: Color = _pick(rng, _BARN_WALLS)
	var d: float = rng.randf_range(10.0, 12.0)
	_house(st, Transform3D.IDENTITY, Vector3(rng.randf_range(17.0, 23.0), 5.5, d), 4.0, wall, Color(0.42, 0.38, 0.38), false, 0.85 if seed % 2 == 0 else 0.0)
	_box(st, Transform3D.IDENTITY, Vector3(0.0, 2.2, d * 0.5 + 0.04), Vector3(4.5, 4.4, 0.1), wall.darkened(0.35))
	return _finish(st)


## A round silo about 5 m across and 12 m tall.
static func silo(_seed: int) -> ArrayMesh:
	var st: SurfaceTool = _begin()
	var steel: Color = Color(0.82, 0.84, 0.86)
	_cone(st, Vector3(0.0, -1.0, 0.0), 2.5, 2.5, 12.0, 14, steel.darkened(0.1))
	_cone(st, Vector3(0.0, 11.0, 0.0), 2.6, 0.3, 1.6, 14, steel)
	return _finish(st)


## A shed about 8 x 5 m with a sloping roof, its open side in front.
@warning_ignore("shadowed_global_identifier")
static func shed(seed: int) -> ArrayMesh:
	var rng: RandomNumberGenerator = _random(seed + 100)
	var st: SurfaceTool = _begin()
	var wall: Color = _pick(rng, _BARN_WALLS).lightened(0.1)
	_box(st, Transform3D.IDENTITY, Vector3(0.0, 1.0, 0.0), Vector3(8.0, 4.0, 5.0), wall)
	_box(st, Transform3D(Basis(Vector3.RIGHT, -0.23), Vector3(0.0, 3.6, 0.0)), Vector3.ZERO, Vector3(8.6, 0.2, 5.8), Color(0.45, 0.45, 0.47))
	_box(st, Transform3D.IDENTITY, Vector3(0.0, 1.4, 2.54), Vector3(4.8, 2.8, 0.08), wall.darkened(0.45))
	return _finish(st)
