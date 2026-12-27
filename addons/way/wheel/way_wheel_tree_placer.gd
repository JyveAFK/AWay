class_name WayWheelTreePlacer
extends WayTreePlacer
## Decides where trees grow in a piece of a wheel station: orchards in rows where the ground shader paints them, avenues along the
## paths, groves in the gardens, palms by the pools, a few between the houses. Never on a path, a step, a ramp or what WayWheelPlan puts there. Runs on worker threads.
##
## Every tree has a fixed place, and a rank that says how far away it still shows. A coarser piece holds those of the lowest ranks only, so nothing
## moves when pieces split.

const SPOT: float = 8.0 ## Metres of texture along each side of the squares that hold a tree at most. The shader's orchards have the same.


## Whether pieces of this level have trees.
func plants(level: int) -> bool:
	return level >= top_lod and forests


## The ground is not darkened under trees here.
func shades(_level: int) -> bool:
	return false


## One MultiMesh buffer per Kind, in the piece's own space, as place() makes them. plans = the areas it lies in, by number.
func plant(s: WayWheelSettings, key: Vector3i, fit: float, plans: Dictionary[int, WayWheelPlan]) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var rows: Vector2i = find_rows(s, key, fit)
	plant_rows(s, key, fit, plans, rows.x, rows.y, out)
	return out


## The first row of squares in a piece, and the first after it. A square belongs to the piece that its start is in.
func find_rows(s: WayWheelSettings, key: Vector3i, fit: float) -> Vector2i:
	var size: float = s.cell_size() / float(1 << key.x)
	var from: float = float(key.y) * size
	return Vector2i(ceili(from * fit / SPOT - 0.001), ceili((from + size) * fit / SPOT - 0.001))


## Adds the trees of some of a piece's rows, up to `last` but without it, to `out`.
func plant_rows(s: WayWheelSettings, key: Vector3i, fit: float, plans: Dictionary[int, WayWheelPlan], first: int, last: int, out: Array[PackedFloat32Array]) -> void:
	var size: float = s.cell_size() / float(1 << key.x)
	var from: float = float(key.y) * size
	var highest: float = pow(0.25, float(max_lod - tree_level(key.x)))
	var crowded: float = pow(float(grid) / 20.0, 2.0) # The setting that the other worlds use for this.
	var frames: int = WayWheelPlan.frames_in_area(s)
	var in_frame: int = roundi(WayWheelPlan.FRAME / SPOT)
	for i: int in range(first, last):
		var texture: float = (float(i) + 0.5) * SPOT
		var profile: WayWheelProfile = WayWheelProfile.new(s, texture / fit)
		@warning_ignore("integer_division")
		var frame: int = i / in_frame
		@warning_ignore("integer_division")
		var plan: WayWheelPlan = plans[frame / frames]
		var from_gate: float = s.from_gate(texture / fit) if s.gates != null else INF
		var region: int = -1 # Where one gives way to the next: only a few trees.
		for r: int in profile.regions.size():
			if profile.regions[r] >= WayWheelPlan.SURE:
				region = r
		for side: int in 2:
			var grounds: PackedFloat32Array = profile.find_ground_starts(side)
			for k: int in grounds.size():
				var wide: float = profile.ends[side][k] - profile.starts[side][k]
				for j: int in range(ceili(grounds[k] / SPOT - 0.5), ceili((grounds[k] + wide) / SPOT - 0.5)):
					var which: int = j * 2 + side
					var rank: float = s.random(i, which, 970)
					if rank > highest:
						continue
					var tree: Vector4 = _choose(s, region, i, j, side, (float(j) + 0.5) * SPOT - grounds[k], profile.paths[side][k] > 0.5)
					if tree.w <= 0.0 or s.random(i, which, 971) > tree.z * crowded:
						continue
					var at: Vector2 = Vector2(texture + tree.x, (float(j) + 0.5) * SPOT - grounds[k] + tree.y)
					if at.y < WayWheelPlan.PATH + 1.0 or at.y > wide - 2.5 or plan.is_taken(frame, side, k, at, 2.0):
						continue
					if k == 0 and from_gate < INF and Vector2(from_gate, (profile.starts[side][k] + at.y) * (1.0 if side == 1 else -1.0) - s.get_gate_across()).length() < s.get_gate_room() + 6.0: # On a gate's plinth.
						continue
					var kind: int = _choose_kind(s, region, i, which)
					var off: float = (profile.starts[side][k] + at.y) * (1.0 if side == 1 else -1.0)
					_put(out[kind], (at.x / fit - from - size * 0.5) / s.radius(), s.radius(), profile.heights[side][k] - 0.3, off,
							height * tree.w * (1.35 if kind == Kind.CONIFER else 1.0), rank, s.random(i, which, 972), s.random(i, which, 973))


## A tree for one square: how far from its middle (x round, y from the front), how likely, and how large. front = metres from the terrace's front.
func _choose(s: WayWheelSettings, region: int, i: int, j: int, side: int, front: float, path: bool) -> Vector4:
	var which: int = j * 2 + side
	var loose: Vector2 = Vector2(s.random(i, which, 974) - 0.5, s.random(i, which, 975) - 0.5) * SPOT * 0.9
	var large: float = 0.65 + 0.6 * s.random(i, which, 976)
	if region == WayWheelSettings.Region.ORCHARDS:
		return Vector4(0.0, 0.0, 0.94, 0.42 + 0.12 * large)
	if path and front >= 4.0 and front < 4.0 + SPOT and region != WayWheelSettings.Region.FARMS: # An avenue.
		return Vector4(0.0, WayWheelPlan.PATH + 2.2 - front, 0.8 if i % 2 == 0 else 0.0, 0.5 + 0.1 * large)
	match region:
		WayWheelSettings.Region.TOWN: # Along the streets, and some between the houses.
			var column: int = i % 8
			if column == 0 or column == 7:
				return Vector4(1.0 if column == 0 else -1.0, 0.0, 0.7, 0.45 + 0.2 * large)
			return Vector4(loose.x, loose.y, 0.28, large * 0.7)
		WayWheelSettings.Region.FARMS:
			return Vector4(loose.x, loose.y, 0.03, large)
		WayWheelSettings.Region.POOLS:
			return Vector4(loose.x, loose.y, 0.07 + 0.25 * smoothstep(0.5, 0.8, _find_grove(s, i, j, side)), large)
		-1:
			return Vector4(loose.x, loose.y, 0.08, large)
	return Vector4(loose.x, loose.y, 0.04 + 0.7 * smoothstep(0.48, 0.78, _find_grove(s, i, j, side)), large)


## Slowly changing from 0 to 1: high where there is a grove. It does not have to meet round the wheel, only to be the same every time.
func _find_grove(s: WayWheelSettings, i: int, j: int, side: int) -> float:
	var x: float = float(i) / 6.0
	var y: float = float(j) / 5.0
	var a: int = floori(x)
	var b: int = floori(y)
	var u: float = smoothstep(0.0, 1.0, x - float(a))
	var v: float = smoothstep(0.0, 1.0, y - float(b))
	var salt: int = 977 + side
	return lerpf(lerpf(s.random(a, b, salt), s.random(a + 1, b, salt), u), lerpf(s.random(a, b + 1, salt), s.random(a + 1, b + 1, salt), u), v)


func _choose_kind(s: WayWheelSettings, region: int, i: int, which: int) -> int:
	var roll: float = s.random(i, which, 979)
	if region == WayWheelSettings.Region.POOLS:
		return Kind.PALM if roll < 0.8 else Kind.BROADLEAF
	if region == WayWheelSettings.Region.ORCHARDS or region == WayWheelSettings.Region.FARMS:
		return Kind.BROADLEAF
	return Kind.CONIFER if roll < 0.22 else (Kind.PALM if roll > 0.95 else Kind.BROADLEAF)


## Adds a tree, standing up from the ground at this angle from the piece's middle.
func _put(buffer: PackedFloat32Array, angle: float, radius: float, h: float, across: float, scale: float, rank: float, turn: float, tint: float) -> void:
	var up_x: float = -sin(angle)
	var up_y: float = cos(angle)
	var over: float = 2.0 * sin(angle * 0.5) * sin(angle * 0.5) # 1 - cos, without losing digits.
	var cs: float = cos(turn * TAU) * scale
	var sn: float = sin(turn * TAU) * scale
	buffer.append_array([
		up_y * cs, up_x * scale, up_y * sn, -up_x * (radius - h),
		-up_x * cs, up_y * scale, -up_x * sn, over * radius + up_y * h,
		-sn, 0.0, cs, across])
	if stride == 20: # White.
		buffer.append_array([1.0, 1.0, 1.0, 1.0])
	buffer.append_array([rank, tint, 0.0, 0.0])
