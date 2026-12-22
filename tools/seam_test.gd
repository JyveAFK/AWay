extends SceneTree
## Measures the cracks between shown cells, all round the tube and across the join where it meets
## itself: how far each edge point, moved as the ground shader moves it, sits from the edge drawn
## by the cell next door. Run: godot --headless --path . -s tools/seam_test.gd

var _way: WayWorld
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
	var n: int = _way.cell_resolution
	var shown: Array[Vector3i] = []
	for key: Vector3i in _way._nodes:
		if _way._nodes[key].visible:
			shown.append(key)
			_drawn[key] = _positions(key, true)
	var worst: float = 0.0
	var worst_raw: float = 0.0
	var worst_at_join: float = 0.0
	var edges: int = 0
	var join_edges: int = 0
	var stitched: int = 0
	var sides: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]
	for key: Vector3i in shown:
		var drops: Vector4 = _way._nodes[key].get_meta("edge_drop", Vector4.ZERO)
		var raw: PackedVector3Array = _positions(key, false)
		for e: int in 4:
			var around: int = _way.settings.cells_around() << key.x
			var na: int = posmod(key.y + sides[e].x, around)
			var next: Vector3i = Vector3i(-1, 0, 0)
			for d: int in key.x + 1:
				var k: Vector3i = Vector3i(key.x - d, na >> d, (key.z + sides[e].y) >> d)
				if _drawn.has(k):
					next = k
					break
			if next.x < 0:
				continue # Finer next door (checked from its side), or the end of the ground.
			edges += 1
			var at_join: bool = na != key.y + sides[e].x
			if at_join:
				join_edges += 1
			if drops[e] > 0.0:
				stitched += 1
			var line: PackedVector3Array = PackedVector3Array()
			for k: int in n + 1:
				line.append(_drawn[next][WayCellBuilder.edge_vertex(e ^ 1, k, n)])
			for k: int in n + 1:
				var v: int = WayCellBuilder.edge_vertex(e, k, n)
				var gap: float = _distance(_drawn[key][v], line)
				worst = maxf(worst, gap)
				worst_raw = maxf(worst_raw, _distance(raw[v], line))
				if at_join:
					worst_at_join = maxf(worst_at_join, gap)
	print("shown cells: %d   edges checked: %d (%d next to coarser cells, %d on the join)" % [shown.size(), edges, stitched, join_edges])
	print("worst crack before stitching: %.2f m, after: %.4f m, on the join: %.4f m" % [worst_raw, worst, worst_at_join])
	var passed: bool = stitched > 0 and join_edges > 0 and worst < 0.05
	print("SEAM TEST %s" % ("PASSED" if passed else "FAILED"))
	quit(0 if passed else 1)


## Scene positions of a cell's points, with or without what the ground shader does to its edges.
func _positions(key: Vector3i, stitched: bool) -> PackedVector3Array:
	var cell: MeshInstance3D = _way._nodes[key]
	var arrays: Array = cell.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var moves: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var drops: Vector4 = cell.get_meta("edge_drop", Vector4.ZERO)
	for v: int in points.size():
		var p: Vector3 = points[v]
		var e: int = roundi(uvs[v].x) - 1
		if stitched and e >= 0 and drops[e] > 0.0:
			p += Vector3(-p.x, _way.get_radius() - p.y, 0.0).normalized() * moves[v * 4 + int(drops[e]) - 1]
		points[v] = cell.transform * p
	return points


## Distance from a point to a line of straight pieces.
func _distance(p: Vector3, line: PackedVector3Array) -> float:
	var best: float = INF
	for i: int in line.size() - 1:
		best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, line[i], line[i + 1])))
	return best
