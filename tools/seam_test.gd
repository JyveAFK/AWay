extends SceneTree
## Measures the cracks between shown cells, all round the tube and across the join where it meets
## itself: how far each edge point, moved as the ground shader moves it, sits from the edge drawn
## by the cell next door. Then the same after a jump, while big cells give way piece by piece. Run: godot --headless --path . -s tools/seam_test.gd

const Cover: GDScript = preload("res://tools/cover_check.gd")

var _way: WayWorld
var _stitched: int = 0
var _join_edges: int = 0
var _worst: float = 0.0
var _worst_at_join: float = 0.0
var _drawn: Dictionary = {} # Cell key -> its vertex positions in the scene, stitching included.


func _init() -> void:
	_run()


func _run() -> void:
	_way = WayWorld.new()
	_way.view_distance = 20000.0
	var target: Node3D = Node3D.new()
	target.position = WayFrame.point(0.01, 4700.0, 12000.0) # Beside the join, at angle 0.
	_way.target = target
	root.add_child(target)
	root.add_child(_way)
	await process_frame
	while _way.is_loading():
		await process_frame
	for i: int in 30:
		await process_frame
	_look("all built")
	var passed: bool = _stitched > 0 and _join_edges > 0 and _worst < 0.05 and _worst_at_join < 0.05
	# Four looks at land that is still being built.
	target.position.z += 60000.0
	var in_part: int = 0
	for left: float in [0.8, 0.6, 0.4, 0.2]:
		await process_frame
		await process_frame
		while _way.get_load_progress() < 1.0 - left:
			await process_frame
		in_part += Cover.find_faults(_way).z
		_look("%.0f%% still to build" % (left * 100.0))
		passed = passed and _stitched > 0 and _worst < 0.1 # Where cells differ by 5 levels and more, the moves are kept less exactly.
	passed = passed and in_part > 0
	print("SEAM TEST %s" % ("PASSED" if passed else "FAILED"))
	quit(0 if passed else 1)


func _look(when: String) -> void:
	var n: int = _way.cell_resolution
	_drawn.clear()
	_stitched = 0
	_join_edges = 0
	_worst = 0.0
	_worst_at_join = 0.0
	var worst_raw: float = 0.0
	var most_drop: int = 0
	for key: Vector3i in _way._nodes:
		if _way._nodes[key].visible:
			_drawn[key] = _positions(key, true)
	for key: Vector3i in _drawn:
		if _way._nodes[key].get_meta("pieces", _way._all_pieces) != _way._all_pieces:
			continue # Its neighbours come to it; its own outer edges are looked at when it is whole.
		var raw: PackedVector3Array = _positions(key, false)
		var size: float = _way.settings.cell_size() / float(1 << key.x)
		for e: int in 4:
			var across: Vector2 = [Vector2(0.0, -0.001), Vector2(0.0, 1.001), Vector2(-0.001, 0.0), Vector2(1.001, 0.0)][e]
			var at_join: bool = e == 2 and key.y == 0 or e == 3 and key.y == (_way.settings.cells_around() << key.x) - 1
			for k: int in n + 1:
				var way_along: float = clampf(float(k) / float(n) + 0.0001, 0.0, 0.9999)
				var place: Vector2 = Vector2(float(key.y) + (way_along if e < 2 else across.x), float(key.z) + (across.y if e < 2 else way_along)) * size
				var next: Vector3i = Cover.cell_at(_way, fposmod(place.x, TAU * _way.get_radius()), place.y)
				if next.x < 0 or next.x > key.x:
					continue # Finer next door (checked from its side), or the end of the ground.
				var d: int = key.x - next.x
				most_drop = maxi(most_drop, d)
				_stitched += int(d > 0)
				_join_edges += int(at_join)
				# The row or column of the other cell's points that this edge lies on, and the two either side of here.
				var number: int = (key.z + int(e == 1)) if e < 2 else posmod(key.y + int(e == 3), _way.settings.cells_around() << key.x)
				var first: int = (next.z if e < 2 else next.y) << d
				if number == 0 and first > 0:
					number = _way.settings.cells_around() << key.x
				var line_at: int = ((number - first) * n) >> d
				var here: int = (((key.y if e < 2 else key.z) - ((next.y if e < 2 else next.z) << d)) * n + k) >> d
				var line: PackedVector3Array = PackedVector3Array()
				for i: int in [here, mini(here + 1, n)]:
					line.append(_drawn[next][line_at * (n + 1) + i if e < 2 else i * (n + 1) + line_at])
				var v: int = WayCellBuilder.edge_vertex(e, k, n)
				var gap: float = _distance(_drawn[key][v], line)
				_worst = maxf(_worst, gap)
				worst_raw = maxf(worst_raw, _distance(raw[v], line))
				if at_join:
					_worst_at_join = maxf(_worst_at_join, gap)
	print("%s: %d cells shown, %d edge points next to coarser cells (up to %d levels), %d on the join" % [when, _drawn.size(), _stitched, most_drop, _join_edges])
	print("   worst crack before stitching: %.2f m, after: %.4f m, on the join: %.4f m" % [worst_raw, _worst, _worst_at_join])


## Scene positions of a cell's points, with or without what the ground shader does to its edges.
func _positions(key: Vector3i, stitched: bool) -> PackedVector3Array:
	var cell: MeshInstance3D = _way._nodes[key]
	var arrays: Array = cell.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var moves: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var far_moves: PackedByteArray = arrays[Mesh.ARRAY_CUSTOM2]
	var drops: Vector4i = cell.get_meta("edge_drop", Vector4i.ZERO)
	for v: int in points.size():
		var p: Vector3 = points[v]
		var edge: int = floori(uvs[v].x)
		var move: float = 0.0
		if edge > 4:
			var row: int = (edge - 5) & 1
			var column: int = (edge - 5) >> 1
			var around: int = (drops[row] >> (column * 28)) & 15
			var along: int = (drops[2 + column] >> (row * 28)) & 15
			if around > 4:
				move = moves[v * 4 + around - 5]
			elif along > 4:
				move = far_moves.decode_half(v * 8 + (along - 5) * 2)
		elif edge > 0:
			var part: int = mini(floori((uvs[v].x - float(edge)) / WayCellBuilder.EDGE_SPAN * WayCellBuilder.EDGE_PARTS + 0.01), WayCellBuilder.EDGE_PARTS - 1)
			var drop: int = (drops[edge - 1] >> (part * 4)) & 15
			if drop > 0:
				move = moves[v * 4 + drop - 1] if drop <= 4 else far_moves.decode_half(v * 8 + (drop - 5) * 2)
		if stitched and move != 0.0:
			p += Vector3(-p.x, _way.get_radius() - p.y, 0.0).normalized() * move
		points[v] = cell.transform * p
	return points


## Distance from a point to a line of straight pieces.
func _distance(p: Vector3, line: PackedVector3Array) -> float:
	var best: float = INF
	for i: int in line.size() - 1:
		best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return best
