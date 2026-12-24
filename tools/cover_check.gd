extends RefCounted
## For the tests: looks at which pieces of which cells are really switched on, not at what WayWorld planned, and
## finds land that is drawn twice or not at all.


## x = squares drawn twice, y = big cells that are built but not covered from edge to edge, z = cells drawn in part.
static func find_faults(way: WayWorld) -> Vector3i:
	var doubles: int = 0
	var in_part: int = 0
	var area: Dictionary = {} # Big cell -> how much of it is covered: 1 = all.
	for key: Vector3i in way._nodes:
		var cell: MeshInstance3D = way._nodes[key]
		if not cell.visible:
			continue
		var root: Vector3i = WayWorld._root_of(key)
		var squares: Array[Vector3i] = _drawn_squares(way, key)
		in_part += int(squares[0] != key)
		area[root] = area.get(root, 0.0) + squares.size() / pow(4.0, squares[0].x)
		var k: Vector3i = key
		while k.x > 0:
			k = WayWorld._parent(k)
			if not way._nodes.has(k) or not way._nodes[k].visible:
				continue
			for square: Vector3i in squares:
				doubles += int(_draws_in(way, k, square))
	var holes: int = 0
	for root: Vector3i in way._base:
		holes += int(way._nodes.has(root) and not is_equal_approx(area.get(root, 0.0), 1.0))
	return Vector3i(doubles, holes, in_part)


## The cell drawn at a place, in metres round and along, or (-1, 0, 0).
static func cell_at(way: WayWorld, around: float, along: float) -> Vector3i:
	for level: int in range(way.get_levels(), -1, -1):
		var size: float = way.settings.cell_size() / float(1 << level)
		var key: Vector3i = Vector3i(level, posmod(floori(around / size), way.settings.cells_around() << level), floori(along / size))
		if way._nodes.has(key) and way._nodes[key].visible:
			var finer: float = size / float(1 << way._cuts)
			if _draws_in(way, key, Vector3i(level + way._cuts, posmod(floori(around / finer), way.settings.cells_around() << (level + way._cuts)), floori(along / finer))):
				return key
	return Vector3i(-1, 0, 0)


## The cell itself if all of it is drawn, or else each piece that is.
static func _drawn_squares(way: WayWorld, key: Vector3i) -> Array[Vector3i]:
	var pieces: PackedByteArray = way._nodes[key].get_meta("pieces", way._all_pieces)
	if pieces == way._all_pieces:
		return [key]
	var out: Array[Vector3i] = []
	for i: int in pieces.size():
		if pieces[i] == 1:
			out.append(Vector3i(key.x + way._cuts, (key.y << way._cuts) + (i & ((1 << way._cuts) - 1)), (key.z << way._cuts) + (i >> way._cuts)))
	return out


## Whether a cell is drawn anywhere in a smaller square.
static func _draws_in(way: WayWorld, key: Vector3i, square: Vector3i) -> bool:
	var level: int = key.x + way._cuts
	for piece: Vector3i in _drawn_squares(way, key):
		if piece == key:
			return true
		var d: int = square.x - level
		if (d >= 0 and Vector3i(level, square.y >> d, square.z >> d) == piece) or (d < 0 and Vector3i(square.x, piece.y >> -d, piece.z >> -d) == square):
			return true
	return false
