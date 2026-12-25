class_name WayWheelBuilder
extends RefCounted
## Builds one piece of a wheel station, from wall to wall, as a mesh of three surfaces: land, side walls and water. Cuts across the
## land (WayWheelProfile) are joined up round the wheel. Every terrace, step and so on is a strip with points of its
## own, so edges stay sharp however coarse the piece is. Every piece has the same points across, and two that meet share a cut, so
## there are never cracks between a fine and a coarse one.
##
## What the shaders read (way_wheel_ground, way_wheel_shell): UV = metres round the wheel, stretched so that textures fit, and metres
## along the ground from the middle of the river. UV2 = on a terrace, metres from its front edge and to its back; on a step, metres up from
## its foot and down from its top; on a wall, metres up from its foot. CUSTOM0 = Strip, path, ramp, and metres straight across from the middle of the river.
## COLOR = town, farms, orchards, pools.

enum Strip { RIVER, TERRACE, STEP, WALL }

const RIVER_POINTS: int = 11 ## Across, an odd number.
const _WALL_POINTS: int = 10
const _RIM: float = 0.03 # Width of the top of the walls, as a share of the section's size.


## One strip in one cut: its points as (across, up), left to right, and what goes with each.
class Line:
	var kind: int
	var points: PackedVector2Array = PackedVector2Array()
	var more: PackedVector2Array = PackedVector2Array() # UV2.
	var path: float = 0.0
	var ramp: float = 0.0


## On a worker thread, with settings of its own. key = level, number round the wheel, 0.
static func build(s: WayWheelSettings, key: Vector3i, rings: int, fit: float) -> ArrayMesh:
	var size: float = s.cell_size() / float(1 << key.x)
	var from: float = float(key.y) * size
	var step: float = size / float(rings)
	var land: _Surface = _Surface.new()
	var walls: _Surface = _Surface.new()
	var water: _Surface = _Surface.new()
	# One more cut at each end, only to find how the ground leans there.
	for ring: int in range(-1, rings + 2):
		var around: float = from + float(ring) * step
		var profile: WayWheelProfile = WayWheelProfile.new(s, around)
		var turn: float = (float(ring) * step - size * 0.5) / s.radius()
		var colour: Color = Color(profile.regions[1], profile.regions[2], profile.regions[3], profile.regions[4])
		var land_lines: Array[Line] = []
		var wall_lines: Array[Line] = []
		draw_cut(s, profile, land_lines, wall_lines)
		land.add_cut(land_lines, s.radius(), turn, around * fit, colour)
		walls.add_cut(wall_lines, s.radius(), turn, around * fit, colour)
		var sheet: Line = Line.new()
		sheet.points = [Vector2(-profile.river, s.water_level), Vector2(profile.river, s.water_level)]
		sheet.more = [Vector2.ZERO, Vector2.ZERO]
		water.add_cut([sheet], s.radius(), turn, around * fit, colour)
	var mesh: ArrayMesh = ArrayMesh.new()
	for surface: _Surface in [land, walls, water]:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface.finish(), [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh


## The strips of land in one cut, from left to right, and those of the walls, which stand on both sides of it.
static func draw_cut(s: WayWheelSettings, p: WayWheelProfile, land: Array[Line], walls: Array[Line]) -> void:
	var left: Array[Line] = []
	var right: Array[Line] = []
	for side: int in 2:
		var lines: Array[Line] = left if side == 0 else right
		var turned: float = -1.0 if side == 0 else 1.0
		var count: int = p.starts[side].size()
		var bank: Line = Line.new()
		bank.kind = Strip.RIVER
		_add(bank, turned, p.river, 0.0, Vector2.ZERO)
		_add(bank, turned, p.river + WayWheelProfile.BANK, 0.0, Vector2.ZERO)
		lines.append(bank)
		for k: int in count:
			var a: float = p.starts[side][k]
			var b: float = p.ends[side][k]
			var up: float = p.heights[side][k]
			var top: Line = Line.new()
			top.kind = Strip.TERRACE
			top.path = p.paths[side][k]
			_add(top, turned, a, up, Vector2(0.0, b - a))
			_add(top, turned, b, up, Vector2(b - a, 0.0))
			lines.append(top)
			if k < count - 1:
				var above: float = p.heights[side][k + 1]
				var rise: Line = Line.new()
				rise.kind = Strip.STEP
				rise.ramp = p.ramps[side][k]
				_add(rise, turned, b, up, Vector2(0.0, above - up))
				_add(rise, turned, p.starts[side][k + 1], above, Vector2(above - up, 0.0))
				lines.append(rise)
		var wall: Line = Line.new()
		wall.kind = Strip.WALL
		for i: int in _WALL_POINTS:
			var t: float = PI * 0.5 * float(i) / float(_WALL_POINTS - 1)
			var high: float = s.get_section() * s.wall_height * (1.0 - cos(t))
			_add(wall, turned, s.get_foot() + s.get_section() * s.wall_curve * sin(t), s.get_top_terrace() + high, Vector2(high, 0.0))
		var rim: Line = Line.new()
		rim.kind = Strip.WALL
		_add(rim, turned, s.get_half_width(), s.get_rim(), Vector2(-1.0, 0.0))
		_add(rim, turned, s.get_half_width() + s.get_section() * _RIM, s.get_rim(), Vector2(-1.0, 0.0))
		for line: Line in [wall, rim]:
			if side == 0:
				line.points.reverse()
				line.more.reverse()
			walls.append(line)
	var bed: Line = Line.new()
	bed.kind = Strip.RIVER
	for i: int in RIVER_POINTS:
		var across: float = p.river * (2.0 * float(i) / float(RIVER_POINTS - 1) - 1.0)
		_add(bed, 1.0, across, p.bed_at(absf(across)), Vector2.ZERO)
	left.reverse()
	for line: Line in left:
		line.points.reverse()
		line.more.reverse()
		land.append(line)
	land.append(bed)
	land.append_array(right)


static func _add(line: Line, turned: float, off: float, up: float, more: Vector2) -> void:
	line.points.append(Vector2(off * turned, up))
	line.more.append(more)


## Collects cuts and joins them up.
class _Surface:
	var _strips: PackedInt32Array = PackedInt32Array() # Points across in each.
	var _wide: int = 0 # All of them together.
	var _cuts: int = 0
	var _points: PackedVector3Array = PackedVector3Array()
	var _colours: PackedColorArray = PackedColorArray()
	var _uvs: PackedVector2Array = PackedVector2Array()
	var _more: PackedVector2Array = PackedVector2Array()
	var _custom: PackedFloat32Array = PackedFloat32Array()

	## turn = the angle from the middle of the piece, whose origin is on the river banks there.
	func add_cut(lines: Array[Line], radius: float, turn: float, around: float, colour: Color) -> void:
		if _cuts == 0:
			for line: Line in lines:
				_strips.append(line.points.size())
				_wide += line.points.size()
		_cuts += 1
		var round_it: float = sin(turn)
		var over: float = 2.0 * sin(turn * 0.5) * sin(turn * 0.5) # 1 - cos, without losing digits.
		var length: float = 0.0
		var middle: float = 0.0
		var lengths: PackedFloat32Array = PackedFloat32Array()
		var last: Vector2 = lines[0].points[0]
		for line: Line in lines:
			for p: Vector2 in line.points:
				var gone: float = last.distance_to(p)
				if last.x < 0.0 and p.x >= 0.0:
					middle = length + gone * (-last.x / maxf(p.x - last.x, 0.001))
				length += gone
				lengths.append(length)
				last = p
		var i: int = 0
		for line: Line in lines:
			for k: int in line.points.size():
				var p: Vector2 = line.points[k]
				_points.append(Vector3(round_it * (radius - p.y), over * radius + p.y * (1.0 - over), p.x))
				_colours.append(colour)
				_uvs.append(Vector2(around, lengths[i] - middle))
				_more.append(line.more[k])
				_custom.append_array([float(line.kind), line.path, line.ramp, p.x])
				i += 1

	func finish() -> Array:
		var normals: PackedVector3Array = PackedVector3Array()
		var indices: PackedInt32Array = PackedInt32Array()
		var rings: int = _cuts - 2
		for ring: int in range(1, rings + 1):
			var first: int = ring * _wide
			for count: int in _strips:
				for k: int in count:
					var i: int = first + k
					var across: Vector3 = _points[first + mini(k + 1, count - 1)] - _points[first + maxi(k - 1, 0)]
					var normal: Vector3 = across.cross(_points[i + _wide] - _points[i - _wide])
					normals.append(normal.normalized() if normal.length_squared() > 1e-12 else Vector3.UP)
					if k < count - 1 and ring < rings:
						var a: int = i - _wide # The cut in front is left out.
						indices.append_array([a, a + _wide, a + 1, a + 1, a + _wide, a + _wide + 1])
				first += count
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points.slice(_wide, _points.size() - _wide)
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = _colours.slice(_wide, _colours.size() - _wide)
		arrays[Mesh.ARRAY_TEX_UV] = _uvs.slice(_wide, _uvs.size() - _wide)
		arrays[Mesh.ARRAY_TEX_UV2] = _more.slice(_wide, _more.size() - _wide)
		arrays[Mesh.ARRAY_CUSTOM0] = _custom.slice(_wide * 4, _custom.size() - _wide * 4)
		arrays[Mesh.ARRAY_INDEX] = indices
		return arrays
