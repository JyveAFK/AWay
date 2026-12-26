class_name WaySolids
extends RefCounted
## The trees and buildings standing on a patch of ground, as solid triangles for WayPhysics. It asks
## the same code that places what you see, so the two match wherever the patch is, near the camera
## or not. gather() runs on a worker thread, one at a time.

const _MOST_SITES: int = 12 # Town sites remembered.
const _BEYOND: float = 60.0 # Metres a site's farmsteads may lie outside it.

var placer: WayTreePlacer ## Null = no solid trees.
var trees: Array[PackedVector3Array] = [] ## For each WayTreePlacer.Kind, 1 unit tall.
var buildings: Array[Array] = [] ## For each WayTownPlan.Kind, a PackedVector3Array per mesh. Empty = none.
var farms: bool = true
var widest: float = 0.0 ## Metres a building or tree reaches out from its middle, at most.
var tallest: float = 0.0 ## Metres.

var _plinths: Dictionary = {} # Vector2i -> the plinths of the village there by tile: Vector2i -> PackedVector3Array.
var _sites: Dictionary = {} # Vector2i -> its buildings by tile: Vector2i -> Array of [kind and mesh, place in the site].


## Takes the trees from a WayTrees that is ready.
func use_trees(from: WayTrees, crowns: bool) -> void:
	placer = from.get_placer()
	for kind: int in WayTreePlacer.Kind.size():
		trees.append(from.get_solid(kind, crowns))
		_measure(trees[kind], from.tree_height * 1.3) # The tallest trees there are.


## Takes whatever buildings a world has. boxes = a plain box round each.
func use_world(way: WayWorld, boxes: bool) -> void:
	if way.towns != null:
		use_buildings(way.towns, boxes)


## Takes the buildings from a WayTowns. boxes = a plain box round each.
func use_buildings(from: WayTowns, boxes: bool) -> void:
	farms = from.farmsteads
	for kind: int in from.get_library().size():
		var shapes: Array[PackedVector3Array] = []
		for mesh: Mesh in from.get_library()[kind]:
			var faces: PackedVector3Array = mesh.get_faces()
			if boxes:
				var room: AABB = mesh.get_aabb()
				var box: BoxMesh = BoxMesh.new()
				box.size = room.size
				faces = Transform3D(Basis.IDENTITY, room.get_center()) * box.get_faces()
			_measure(faces, WayTownPlan.MOST_STRETCH)
			shapes.append(faces)
		buildings.append(shapes)


func _measure(faces: PackedVector3Array, scale: float) -> void:
	for p: Vector3 in faces:
		widest = maxf(widest, Vector2(p.x, p.z).length() * scale)
		tallest = maxf(tallest, p.y * scale)


## The triangles standing on one square tile, around the tile's own place. s = the calling thread's
## own copy of the settings, finest = the finest cell level.
func gather(s: WaySettings, tile: Vector2i, size: float, finest: int, shared: WaySettings) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var radius: float = s.radius()
	var start_around: float = float(tile.x) * size # (Not a Vector2: too coarse so far round a Ringworld.)
	var start_along: float = float(tile.y) * size
	var angle: float = (start_around + size * 0.5) / radius
	if placer != null:
		var cell: float = s.cell_size() / float(1 << finest)
		var per_cell: int = roundi(cell / size) # Tiles along one side of the finest cell.
		@warning_ignore("integer_division")
		var key: Vector3i = Vector3i(finest, tile.x / per_cell, floori(float(tile.y) / float(per_cell)))
		var planted: Array[PackedFloat32Array] = placer.place(s, key, 1, PackedFloat32Array(), s.farmland, Rect2(start_around - float(key.y) * cell, start_along - float(key.z) * cell, size, size))
		var middle: float = (float(key.y) + 0.5) * cell / radius
		var from_cell: Transform3D = _from_tile(middle - angle, radius, float(key.z) * cell - start_along)
		for kind: int in planted.size():
			for i: int in range(0, planted[kind].size(), placer.stride):
				out.append_array(from_cell * _transform(planted[kind], i) * trees[kind])
	if not buildings.is_empty():
		var site_size: float = s.town_site_size()
		var around: int = s.town_sites_around()
		for l: int in range(s.first_along(floori((start_along - _BEYOND) / site_size)), floori((start_along + size + _BEYOND) / site_size) + 1):
			for a: int in range(floori((start_around - _BEYOND) / site_size), floori((start_around + size + _BEYOND) / site_size) + 1):
				var site: Vector2i = Vector2i(posmod(a, around), l)
				if not _sites.has(site):
					_lay_out(shared, site, size)
				var stands: Transform3D = _from_tile((float(a) + 0.5) * site_size / radius - angle, radius, (float(l) + 0.5) * site_size - start_along)
				if (_plinths[site] as Dictionary).has(tile):
					out.append_array(stands * (_plinths[site][tile] as PackedVector3Array))
				for placed: Array in (_sites[site] as Dictionary).get(tile, []):
					var which: Vector2i = placed[0]
					out.append_array(stands * (placed[1] as Transform3D) * (buildings[which.x][which.y] as PackedVector3Array))
	return out


## Where something on the tube wall stands as seen from the tile: this far round from its middle, and along from its start.
static func _from_tile(turn: float, radius: float, along: float) -> Transform3D:
	return Transform3D(WayFrame.basis_at(turn), WayFrame.point(turn, radius, along, Vector2(0.0, radius)))


## Finds a site's buildings and sorts them by the tile their middle is on.
func _lay_out(shared: WaySettings, site: Vector2i, size: float) -> void:
	var plan: WayTownPlan = WayTownPlan.new()
	for shapes: Array in buildings:
		plan.kinds.append(shapes.size())
	plan.farms = farms
	plan.build(shared, site)
	var radius: float = shared.radius()
	var tiles_around: int = roundi(TAU * radius / size)
	var middle_around: float = (float(site.x) + 0.5) * shared.town_site_size()
	var middle_along: float = (float(site.y) + 0.5) * shared.town_site_size()
	var by_tile: Dictionary = {}
	for key: Vector2i in plan.buffers:
		var buffer: PackedFloat32Array = plan.buffers[key]
		for i: int in range(0, buffer.size(), WayTownPlan.FLOATS):
			var place: Transform3D = _transform(buffer, i)
			var around: float = middle_around + WayFrame.angle_of(place.origin - Vector3(0.0, radius, 0.0)) * radius
			var tile: Vector2i = Vector2i(posmod(floori(around / size), tiles_around), floori((middle_along + place.origin.z) / size))
			if not by_tile.has(tile):
				by_tile[tile] = []
			by_tile[tile].append([key, place])
	if _sites.size() >= _MOST_SITES:
		var oldest: Vector2i = _sites.keys()[0]
		_sites.erase(oldest)
		_plinths.erase(oldest)
	_sites[site] = by_tile
	_plinths[site] = _sort_plinths(plan, middle_around, middle_along, radius, size, tiles_around)


## A village's plinths and bridges, each triangle in every tile it reaches into: they are larger than buildings.
func _sort_plinths(plan: WayTownPlan, middle_around: float, middle_along: float, radius: float, size: float, tiles_around: int) -> Dictionary:
	var by_tile: Dictionary = {}
	if plan.plinths.is_empty():
		return by_tile
	var points: PackedVector3Array = plan.plinths[Mesh.ARRAY_VERTEX]
	for f: int in range(0, points.size(), 3):
		var corners: PackedVector3Array = PackedVector3Array()
		var room: Rect2 = Rect2()
		for k: int in 3:
			var p: Vector3 = points[f + k] + plan.plinths_at
			corners.append(p)
			var at: Vector2 = Vector2(WayFrame.angle_of(p - Vector3(0.0, radius, 0.0)) * radius, p.z)
			room = Rect2(at, Vector2.ZERO) if k == 0 else room.expand(at)
		for l: int in range(floori((middle_along + room.position.y) / size), floori((middle_along + room.end.y) / size) + 1):
			for a: int in range(floori((middle_around + room.position.x) / size), floori((middle_around + room.end.x) / size) + 1):
				var tile: Vector2i = Vector2i(posmod(a, tiles_around), l)
				if not by_tile.has(tile):
					by_tile[tile] = PackedVector3Array()
				by_tile[tile].append_array(corners)
	return by_tile


## One place from a MultiMesh buffer.
static func _transform(b: PackedFloat32Array, i: int) -> Transform3D:
	return Transform3D(Vector3(b[i], b[i + 4], b[i + 8]), Vector3(b[i + 1], b[i + 5], b[i + 9]),
			Vector3(b[i + 2], b[i + 6], b[i + 10]), Vector3(b[i + 3], b[i + 7], b[i + 11]))


## Cuts a lot of triangles into pieces of a manageable size by where they are, so each can be made
## solid in its own frame. size = metres across all of it.
static func split(faces: PackedVector3Array, size: float, pieces: Array[PackedVector3Array]) -> void:
	var step: float = size * 0.125
	var sorted: Dictionary = {}
	for f: int in range(0, faces.size(), 3):
		var middle: Vector3 = (faces[f] + faces[f + 1] + faces[f + 2]) / 3.0
		var key: Vector3i = Vector3i((middle / step).floor())
		var piece: PackedInt32Array = sorted.get(key, PackedInt32Array())
		piece.append(f)
		sorted[key] = piece
	for key: Vector3i in sorted:
		var piece: PackedVector3Array = PackedVector3Array()
		for f: int in sorted[key]:
			piece.append_array([faces[f], faces[f + 1], faces[f + 2]])
		pieces.append(piece)
