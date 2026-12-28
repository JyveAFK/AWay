class_name WayTreePlacer
extends RefCounted
## Decides where trees grow in a cell. Runs on worker threads: only reads. From the tree part of
## NoisyTerrain's _build(), with up and distances following the tube.
##
## Trees live on one fixed grid at the finest level. Each square of a cell's tree grid stands for
## 4^n finest squares and picks one of them (by hash, one level at a time), so a coarse cell holds
## exactly a subset of the trees its smaller cells hold: same spot, size, turn and tint. Nothing
## moves when cells split or merge.

enum Kind { CONIFER, BROADLEAF, PALM }

## Floats per tree in a MultiMesh buffer: 12 for its place, then rank, tint, autumn, snow. 20 puts a
## white colour before the last four (see WayTrees._make_placer()).
var stride: int = 16
var grid: int = 20 ## Squares along one side of a cell.
var max_lod: int = 6
var top_lod: int = 3 ## The coarsest cell level that gets trees.
var top_level: int = 4 ## The tree level those cells hold.
var boost: int = 1 ## Levels finer than its own that a cell's trees come from.
var height: float = 18.0
var forests: bool = true
var hedgerows: bool = true
var fields: WayFields
var crowns: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0]) ## Metres of ground darkened round a tree of each Kind, for each metre of its height.
var shade_lod: int = 100 ## The coarsest cell level whose ground is darkened under trees.


## The tree level a cell holds: its own level plus the boost, at most the finest.
func tree_level(cell_level: int) -> int:
	return mini(cell_level + boost, max_lod)


## Whether cells of this level have trees.
func plants(level: int) -> bool:
	return level >= top_lod and (forests or hedgerows)


## Whether the ground of cells of this level is darkened under trees.
func shades(level: int) -> bool:
	return level >= shade_lod and plants(level)


## The widest patch of darkened ground there is, in metres from the trunk.
func widest_shade() -> float:
	return maxf(crowns[0], maxf(crowns[1], crowns[2])) * height * 1.3


## Mirrors tree_autumn() in shaders/way_tree_fade.gdshaderinc.
static func autumn(warm: float) -> float:
	return smoothstep(0.36, 0.40, warm) * smoothstep(0.47, 0.43, warm)


## One MultiMesh buffer per Kind, in the cell's own space. heights = the cell's grid from
## WayCellBuilder.build(), so trees stand on the ground as this cell draws it; empty = on the true ground.
## within = only trees in this patch, in metres around and along from the cell's corner; no size = the whole cell.
## reach = over 0 also fills shade: for each tree, metres around and along from the cell's corner and how far
## it darkens the ground. That includes trees up to reach metres outside the cell, so neighbours agree.
func place(s: WaySettings, key: Vector3i, n: int, heights: PackedFloat32Array, farmed: bool, within: Rect2 = Rect2(), reach: float = 0.0, shade: PackedVector3Array = PackedVector3Array()) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	var counts: Array[int] = [0, 0, 0]
	place_rows(s, key, n, heights, farmed, within, reach, shade, find_place_rows(s, key, reach), out, counts)
	trim(out, counts)
	return out


## The rows of tree squares place() goes through, from x up to but not including y, for doing them a few at a time.
func find_place_rows(s: WaySettings, key: Vector3i, reach: float) -> Vector2i:
	var t: int = grid << (tree_level(key.x) - key.x)
	var rim: int = _find_rim(s, key, reach)
	return Vector2i(-rim if s.endless else -mini(rim, key.z * t), t + rim)


## Squares looked at outside the cell.
func _find_rim(s: WaySettings, key: Vector3i, reach: float) -> int:
	var size: float = s.cell_size() / float(1 << key.x)
	return ceili(reach / size * float(grid << (tree_level(key.x) - key.x)))


## Takes off the room left over once all rows are done. counts = how many trees of each Kind there are.
func trim(out: Array[PackedFloat32Array], counts: Array[int]) -> void:
	for kind: int in 3:
		out[kind].resize(counts[kind] * stride)


## Some of the rows of place(), added to out, counts and shade. The rows have to come in order.
func place_rows(s: WaySettings, key: Vector3i, n: int, heights: PackedFloat32Array, farmed: bool, within: Rect2, reach: float, shade: PackedVector3Array,
		rows: Vector2i, out: Array[PackedFloat32Array], counts: Array[int]) -> void:
	var radius: float = s.radius()
	var size: float = s.cell_size() / float(1 << key.x)
	var step: float = size / float(n)
	var gw: int = n + 3
	var start_around: float = float(key.y) * size
	var start_along: float = float(key.z) * size
	var level: int = tree_level(key.x)
	var t: int = grid << (level - key.x)
	var fine: float = s.cell_size() / float(1 << max_lod) / float(grid)
	var all_around: int = (s.cells_around() << key.x) * t
	var rim: int = _find_rim(s, key, reach)
	for tj: int in range(rows.x, rows.y):
		for ti: int in range(-rim, t + rim):
			var outside: bool = ti < 0 or tj < 0 or ti >= t or tj >= t
			var gx: int = key.y * t + ti
			var gz: int = key.z * t + tj
			var lap: float = 0.0 # Metres, where the rim crosses the join in the tube.
			if gx < 0 or gx >= all_around:
				lap = PI * s.width * (-1.0 if gx < 0 else 1.0)
				gx = posmod(gx, all_around)
			var fx: int = gx
			var fz: int = gz
			for l: int in range(level, max_lod):
				var q: int = int(WayHash.unit(fx, fz, 1000 + l) * 4.0)
				fx = fx * 2 + (q & 1)
				fz = fz * 2 + (q >> 1)
			var around: float = (float(fx) + WayHash.unit(fx, fz, 11)) * fine
			var along: float = (float(fz) + WayHash.unit(fx, fz, 12)) * fine
			if within.has_area() and not within.has_point(Vector2(around - start_around, along - start_along)):
				continue
			var from_corner: Vector2 = Vector2(around + lap - start_around, along - start_along)
			if outside and (minf(from_corner.x, from_corner.y) < -reach or maxf(from_corner.x, from_corner.y) > size + reach):
				continue
			# Tested on the true ground, not this cell's mesh, so every level agrees. The dice
			# roll that thins the forest edge comes before the height lookups (the slow part).
			var roll: float = WayHash.unit(fx, fz, 13)
			var share: float = s.plant_share(along)
			if share <= 0.02:
				continue
			var wall: Vector2 = s.wall_point(around)
			var moist: float = s.moisture_at(wall.x, wall.y, along)
			var in_forest: bool = forests and roll < pow(s.forest_wetness(moist), 0.6)
			var in_field: bool = farmed and hedgerows and fields.has_tree(Vector2(around, along))
			if not in_forest and not in_field:
				continue
			var town: WayTown = s.town_near(around, along) if s.has_towns() else null
			if town != null and town.spot(around, along).z > 0.02:
				continue
			var ground: float = s.height_at(wall.x, wall.y, along)
			if s.tree_room(ground) <= 0.02:
				continue # In the water, or above the tree line.
			# Slope across about 15 m, like a mid-detail cell sees it: small bumps don't stop trees.
			var beside: Vector2 = s.wall_point(around + 15.0)
			var climb_x: float = s.height_at(beside.x, beside.y, along) - ground
			var climb_z: float = s.height_at(wall.x, wall.y, along + 15.0) - ground
			var steep: float = 15.0 / sqrt(climb_x * climb_x + climb_z * climb_z + 225.0)
			var warm: float = s.temperature_at(wall.x, wall.y, along)
			var farm: float = 0.0
			if farmed:
				farm = s.farm_cover(s.settled_at(wall.x, wall.y, along), moist, warm, ground, steep)
			if farm > 0.45:
				if not in_field or roll > 0.8:
					continue
			else:
				var cover: float = s.forest_cover(moist, ground, steep) * share if in_forest else 0.0
				if cover <= 0.02 or roll > pow(cover, 0.6):
					continue
			# Cold and hot places have their own trees, mixed where they meet.
			var climate: float = warm - maxf(ground - 200.0, 0.0) * 0.0003 + (WayHash.unit(fx, fz, 18) - 0.5) * 0.04
			var kind: int = Kind.CONIFER if climate < 0.385 else (Kind.PALM if climate > 0.605 else Kind.BROADLEAF)
			var scale: float = height * (0.7 + 0.6 * WayHash.unit(fx, fz, 15))
			if reach > 0.0:
				shade.append(Vector3(from_corner.x, from_corner.y, crowns[kind] * scale))
				if outside:
					continue
			# Rank: the coarsest level that still holds this tree sets its range, so the distance
			# thinning drops trees in the same order the coarse cells do.
			var c: int = level
			var ux: int = gx
			var uz: int = gz
			while c > top_level:
				var px: int = ux >> 1
				var pz: int = uz >> 1
				if int(WayHash.unit(px, pz, 1000 + c - 1) * 4.0) != ((ux & 1) | ((uz & 1) << 1)):
					break
				c -= 1
				ux = px
				uz = pz
			var rank_top: float = pow(0.25, float(max_lod - c))
			var rank_bottom: float = 0.0 if c == top_level else rank_top * 0.25
			var rank: float = lerpf(rank_bottom, rank_top, WayHash.unit(fx, fz, 14))
			# Sit on this cell's drawn ground.
			var h: float = ground - 0.4
			if not heights.is_empty():
				var u: float = (around - start_around) / step
				var w: float = (along - start_along) / step
				var i0: int = clampi(int(u), 0, n - 1)
				var j0: int = clampi(int(w), 0, n - 1)
				var g: int = (j0 + 1) * gw + i0 + 1
				var tx: float = u - float(i0)
				var tz: float = w - float(j0)
				h = lerpf(lerpf(heights[g], heights[g + 1], tx), lerpf(heights[g + gw], heights[g + gw + 1], tx), tz) - 0.4
			var angle: float = (around - start_around - size * 0.5) / radius
			var turn: float = TAU * WayHash.unit(fx, fz, 16)
			var cs: float = cos(turn) * scale
			var sn: float = sin(turn) * scale
			var up_x: float = -sin(angle)
			var up_y: float = cos(angle)
			var b: int = counts[kind] * stride
			if out[kind].size() <= b:
				out[kind].resize(b + 128 * stride)
			var buffer: PackedFloat32Array = out[kind]
			buffer[b] = up_y * cs
			buffer[b + 1] = up_x * scale
			buffer[b + 2] = up_y * sn
			buffer[b + 3] = -up_x * (radius - h)
			buffer[b + 4] = -up_x * cs
			buffer[b + 5] = up_y * scale
			buffer[b + 6] = -up_x * sn
			buffer[b + 7] = radius - up_y * (radius - h)
			buffer[b + 8] = -sn
			buffer[b + 9] = 0.0
			buffer[b + 10] = cs
			buffer[b + 11] = along - start_along
			if stride == 20: # White.
				for i: int in range(12, 16):
					buffer[b + i] = 1.0
			var custom: int = b + stride - 4 # Custom data comes last.
			buffer[custom] = rank
			buffer[custom + 1] = WayHash.unit(fx, fz, 17) # Tint.
			buffer[custom + 2] = autumn(warm) * (1.0 if WayHash.unit(fx, fz, 19) > 0.3 else 0.3) if kind == Kind.BROADLEAF else 0.0
			buffer[custom + 3] = smoothstep(0.29, 0.22, warm - maxf(ground - 150.0, 0.0) * 0.00035) if s.snow else 0.0
			counts[kind] += 1
