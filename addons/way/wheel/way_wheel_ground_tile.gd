class_name WayWheelGroundTile
extends WayGroundTile
## One square of a wheel station's solid ground, with the feet of its walls: the same strips as WayWheelBuilder draws, so you stand on what you see. A
## strip that reaches into the squares beside this one is in all of them. Beyond the walls a square is empty.

var _cuts: Array[PackedVector2Array] = [] # For each cut round the wheel: where each part of its ground begins and ends, as (across, up).


func build(shared: WaySettings, _indices: PackedInt32Array, solids: WaySolids, finest: int) -> void:
	var s: WayWheelSettings = shared.thread_copy()
	var radius: float = s.radius()
	var step: float = size / float(squares)
	var start_around: float = float(key.x) * size
	var from: float = float(key.y) * size
	if from > s.get_half_width() or from + size < -s.get_half_width():
		return
	for i: int in squares + 1:
		var land: Array[WayWheelBuilder.Line] = []
		var walls: Array[WayWheelBuilder.Line] = []
		WayWheelBuilder.draw_cut(s, WayWheelProfile.new(s, start_around + float(i) * step), land, walls)
		land.append_array(walls)
		var parts: PackedVector2Array = PackedVector2Array()
		for line: WayWheelBuilder.Line in land:
			for k: int in line.points.size() - 1:
				parts.append(line.points[k])
				parts.append(line.points[k + 1])
		_cuts.append(parts)
	for k: int in range(0, _cuts[0].size(), 2):
		for i: int in squares:
			var one: PackedVector2Array = _cuts[i]
			var next: PackedVector2Array = _cuts[i + 1]
			if maxf(one[k + 1].x, next[k + 1].x) < from or minf(one[k].x, next[k].x) > from + size:
				continue
			var turn: float = (float(i) * step - size * 0.5) / radius
			var a: Vector3 = _place(one[k], turn, radius, from)
			var b: Vector3 = _place(one[k + 1], turn, radius, from)
			var c: Vector3 = _place(next[k], turn + step / radius, radius, from)
			var d: Vector3 = _place(next[k + 1], turn + step / radius, radius, from)
			faces.append_array([a, c, b, b, c, d])
	if solids != null:
		faces.append_array(solids.gather(s, key, size, finest, shared))


static func _place(p: Vector2, turn: float, radius: float, from: float) -> Vector3:
	return WayFrame.point(turn, radius - p.y, p.x - from, Vector2(0.0, radius))


func height(around: float, along: float) -> float:
	if _cuts.is_empty():
		return 0.0
	var at: float = clampf((around / size - float(key.x)) * float(squares), 0.0, float(squares))
	var i: int = mini(int(at), squares - 1)
	var one: PackedVector2Array = _cuts[i]
	var next: PackedVector2Array = _cuts[i + 1]
	var best: float = -INF
	for k: int in range(0, one.size(), 2):
		var a: Vector2 = one[k].lerp(next[k], at - float(i))
		var b: Vector2 = one[k + 1].lerp(next[k + 1], at - float(i))
		if along >= a.x and along <= b.x:
			best = maxf(best, lerpf(a.y, b.y, (along - a.x) / maxf(b.x - a.x, 0.0001)))
	return best if best > -INF else 0.0
