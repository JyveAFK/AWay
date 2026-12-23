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

var _sites: Dictionary = {} # Vector2i -> its buildings by tile: Vector2i -> Array of [kind and mesh, place in the site].


## Takes the trees from a WayTrees that is ready.
func use_trees(from: WayTrees, crowns: bool) -> void:
	placer = from.get_placer()
	for kind: int in WayTreePlacer.Kind.size():
		trees.append(from.get_solid(kind, crowns))
		_measure(trees[kind], from.tree_height * 1.3) # The tallest trees there are.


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
	var start: Vector2 = Vector2(tile) * size
	var angle: float = (start.x + size * 0.5) / radius
	var to_tile: Transform3D = Transform3D(WayFrame.basis_at(angle), WayFrame.point(angle, radius, 0.0)).inverse()
	if placer != null:
		var cell: float = s.cell_size() / float(1 << finest)
		var per_cell: int = roundi(cell / size) # Tiles along one side of the finest cell.
		@warning_ignore("integer_division")
		var key: Vector3i = Vector3i(finest, tile.x / per_cell, floori(float(tile.y) / float(per_cell)))
		var planted: Array[PackedFloat32Array] = placer.place(s, key, 1, PackedFloat32Array(), s.farmland, Rect2(start, Vector2(size, size)))
		var middle: float = (float(key.y) + 0.5) * cell / radius
		var from_cell: Transform3D = to_tile * Transform3D(WayFrame.basis_at(middle), WayFrame.point(middle, radius, float(key.z) * cell - start.y))
		for kind: int in planted.size():
			for i: int in range(0, planted[kind].size(), placer.stride):
				out.append_array(from_cell * _transform(planted[kind], i) * trees[kind])
	if not buildings.is_empty():
		var site_size: float = s.town_site_size()
		var around: int = s.town_sites_around()
		var first: Vector2i = Vector2i(((start - Vector2.ONE * _BEYOND) / site_size).floor())
		var last: Vector2i = Vector2i(((start + Vector2.ONE * (size + _BEYOND)) / site_size).floor())
		for l: int in range(s.first_along(first.y), last.y + 1):
			for a: int in range(first.x, last.x + 1):
				var site: Vector2i = Vector2i(posmod(a, around), l)
				if not _sites.has(site):
					_lay_out(shared, site, size)
				var stands: Transform3D = WayTowns.site_transform(s, site)
				stands.origin.z = (float(l) + 0.5) * site_size - start.y
				for placed: Array in (_sites[site] as Dictionary).get(tile, []):
					var which: Vector2i = placed[0]
					out.append_array(to_tile * stands * (placed[1] as Transform3D) * (buildings[which.x][which.y] as PackedVector3Array))
	return out


## Finds a site's buildings and sorts them by the tile their middle is on.
func _lay_out(shared: WaySettings, site: Vector2i, size: float) -> void:
	var plan: WayTownPlan = WayTownPlan.new()
	for shapes: Array in buildings:
		plan.kinds.append(shapes.size())
	plan.farms = farms
	plan.build(shared, site)
	var radius: float = shared.radius()
	var tiles_around: int = roundi(TAU * radius / size)
	var middle: Vector2 = (Vector2(site) + Vector2(0.5, 0.5)) * shared.town_site_size()
	var by_tile: Dictionary = {}
	for key: Vector2i in plan.buffers:
		var buffer: PackedFloat32Array = plan.buffers[key]
		for i: int in range(0, buffer.size(), WayTownPlan.FLOATS):
			var place: Transform3D = _transform(buffer, i)
			var around: float = middle.x + WayFrame.angle_of(place.origin - Vector3(0.0, radius, 0.0)) * radius
			var tile: Vector2i = Vector2i(posmod(floori(around / size), tiles_around), floori((middle.y + place.origin.z) / size))
			if not by_tile.has(tile):
				by_tile[tile] = []
			by_tile[tile].append([key, place])
	if _sites.size() >= _MOST_SITES:
		_sites.erase(_sites.keys()[0])
	_sites[site] = by_tile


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
