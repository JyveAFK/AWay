class_name WayWheelSolids
extends WaySolids
## The trees, houses and bridges standing on a square of a wheel station's ground, as solid triangles for WayPhysics. What stands where comes from
## WayWheelPlan and WayWheelTreePlacer, as for what you see.

const _MOST_PIECES: int = 4 # Pieces of land whose trees are remembered.
const _KERB: float = 1.5 # Metres that a slope up to the end of a bridge takes. You don't see it.
const _KERB_HEIGHT: float = 0.15

var _wheel: WayWheel
var _homes: WayWheelHomes
var _planted: Dictionary[Vector3i, Array] = {}


func _init(wheel: WayWheel) -> void:
	_wheel = wheel


func use_world(way: WayWorld, boxes: bool) -> void:
	for child: Node in way.get_children():
		if child is WayWheelHomes:
			_homes = child
	if _homes == null:
		return
	var library: Array[Array] = _homes.get_library()
	for kind: int in library.size():
		var bridge: bool = kind == WayWheelShapes.Kind.BRIDGE
		var shapes: Array[PackedVector3Array] = []
		for shape: WayWheelShapes.Shape in library[kind]:
			var faces: PackedVector3Array = PackedVector3Array()
			if boxes and not bridge: # Boxes would make steps in a bridge.
				for block: AABB in shape.blocks:
					if is_equal_approx(block.position.y, shape.blocks[0].position.y):
						block = block.expand(block.position + Vector3.DOWN * WayWheelShapes.DEEP)
					var box: BoxMesh = BoxMesh.new()
					box.size = block.size
					faces.append_array(Transform3D(Basis.IDENTITY, block.get_center()) * box.get_faces())
			else:
				faces = shape.mesh.get_faces()
			if not bridge: # Those are cut up by square, so nobody has to look further for them.
				_measure(faces, 1.0)
			shapes.append(faces)
		buildings.append(shapes)


func gather(s: WaySettings, tile: Vector2i, size: float, finest: int, _shared: WaySettings) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var from: float = float(tile.y) * size
	var angle: float = (float(tile.x) + 0.5) * size / s.radius()
	if placer != null:
		_add_trees(out, s, tile, size, finest, angle)
	if _homes == null:
		return out
	var moved: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -from))
	var length: float = (s as WayWheelSettings).get_length() / float(_wheel.count_areas())
	for area: int in range(floori(float(tile.x) * size / length), floori(float(tile.x + 1) * size / length) + 1):
		for item: WayWheelPlan.Item in _wheel.find_plan(posmod(area, _wheel.count_areas())).items:
			if floori(item.around / size) != tile.x:
				continue
			var bridge: bool = item.kind == WayWheelShapes.Kind.BRIDGE
			if not bridge and floori(item.across / size) != tile.y:
				continue
			var number: int = _homes.find_shape(item)
			var stands: Transform3D = moved * _homes.find_place(item, number, angle, s.radius())
			var faces: PackedVector3Array = stands * (buildings[item.kind][number] as PackedVector3Array)
			if not bridge:
				out.append_array(faces)
				continue
			for side: float in [-1.0, 1.0]:
				var end: float = side * item.span * 0.5
				if floori((end + item.across) / size) == tile.y:
					_add_kerb(out, moved * Transform3D(WayFrame.basis_at(item.around / s.radius() - angle), stands.origin - moved.origin), end, side)
			for f: int in range(0, faces.size(), 3):
				if maxf(maxf(faces[f].z, faces[f + 1].z), faces[f + 2].z) >= 0.0 and minf(minf(faces[f].z, faces[f + 1].z), faces[f + 2].z) <= size:
					out.append_array([faces[f], faces[f + 1], faces[f + 2]])
	return out


## The trees whose foot is on the square. A piece of land is planted as a whole, so it is kept for the squares next to it.
func _add_trees(out: PackedVector3Array, s: WaySettings, tile: Vector2i, size: float, finest: int, angle: float) -> void:
	var cell: float = s.cell_size() / float(1 << finest)
	var key: Vector3i = Vector3i(finest, floori((float(tile.x) + 0.5) * size / cell), 0)
	if not _planted.has(key):
		if _planted.size() >= _MOST_PIECES:
			_planted.erase(_planted.keys()[0])
		_planted[key] = _wheel.plant(s, key)
	var planted: Array = _planted[key]
	var turn: float = (float(key.y) + 0.5) * cell / s.radius() - angle
	var from_piece: Transform3D = _from_tile(turn, s.radius(), -float(tile.y) * size)
	for kind: int in planted.size():
		var buffer: PackedFloat32Array = planted[kind]
		for i: int in range(0, buffer.size(), placer.stride):
			if floori(buffer[i + 11] / size) != tile.y:
				continue
			var foot: Transform3D = from_piece * _transform(buffer, i)
			if absf(foot.origin.x) <= size * 0.5:
				out.append_array(foot * trees[kind])


## A slope from the ground up to the end of a bridge, so that you can walk onto it.
static func _add_kerb(out: PackedVector3Array, place: Transform3D, end: float, side: float) -> void:
	var a: Vector3 = place * Vector3(-2.6, _KERB_HEIGHT, end)
	var b: Vector3 = place * Vector3(2.6, _KERB_HEIGHT, end)
	var c: Vector3 = place * Vector3(-2.6, -0.02, end + side * _KERB)
	var d: Vector3 = place * Vector3(2.6, -0.02, end + side * _KERB)
	out.append_array([a, b, c, b, d, c] if side > 0.0 else [a, c, b, b, c, d])
