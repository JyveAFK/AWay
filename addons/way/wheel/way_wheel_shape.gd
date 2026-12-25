class_name WayWheelShape
extends RefCounted
## What is solid in a wheel station, for drawing it and for keeping things out of it: the hull with the side walls, the glass roof with its hatches, the
## spokes and the hub. WayWheel owns one. WayWheelRoof, WayWheelHull and WayWheelHub put their sizes in it and draw what it says.
##
## A cut across the wheel is in metres as (across from the middle of the river, up from the river banks), as in WayWheelProfile, but of one half only: the
## other is its mirror image. The spokes and the hub are in metres from the middle of the hub.

## What a surface is, for shaders/way_wheel_hull.gdshader: metal plates, plain white structure, light, or a row of windows.
enum Kind { PLATES, WHITE, LIGHT, WINDOWS }

const HATCH_CELLS: int = 2 ## Half as many parts of the roof across as a hatch takes. (See roof_line().)
const BARE: int = 3 ## Parts of the hull at the top that have no frames.
const _WALL_PARTS: int = 9
const _MIDDLE: float = -0.14 # Halfway through the ground, as a share of the section's size: above it you are pushed up, below it out.

## From one rib to the next, and bars that stand out: half their width, and how far. All in metres. Those on the hull are its frames.
var spacing: float = 0.0
var rib_half: float = 0.0
var rib_depth: float = 0.0
var frame_half: float = 0.0
var frame_depth: float = 0.0
## How many times the same piece, four ribs long, goes round the wheel.
var pieces: int = 0
## Metres from the top of the walls to the middle of the roof. 0 = it is open.
var roof_rise: float = 0.0
## How far the frame round a hatch stands out from the glass. It is twice as wide.
var hatch_frame: float = 0.0
## Which pieces have a hatch in the roof, in their middle.
var hatches: PackedInt32Array = PackedInt32Array()
## The hull from the top of a wall, round the outside, to the middle underneath, and what each part of it is.
var hull: PackedVector2Array = PackedVector2Array()
var hull_kinds: PackedInt32Array = PackedInt32Array()
var has_hull: bool = false
var beams: Array[Beam] = [] ## Spokes, and what holds the hub together.
var hub: Array[Rect2] = [] ## Rings and drums round the axis: x = from it, y = along it, one end only.
var ball: float = 0.0 ## Radius of the light in the middle. 0 = you can fly through.

var _s: WayWheelSettings
var _radius: float = 0.0
var _wall: PackedVector2Array = PackedVector2Array()
var _roof: PackedVector2Array = PackedVector2Array()
var _solid: PackedVector2Array = PackedVector2Array() # The walls and the hull as one outline.


## A straight bar with four flat sides, thicker at one end if you like.
class Beam:
	var from: Vector3
	var to: Vector3
	var side: Vector3 # Unit vectors across it.
	var top: Vector3
	var half_from: Vector2 # Half its width along each of those.
	var half_to: Vector2
	var ahead: Vector3
	var length: float

	func _init(a: Vector3, b: Vector3, across: Vector3, thick_a: Vector2, thick_b: Vector2) -> void:
		from = a
		to = b
		length = a.distance_to(b)
		ahead = (b - a) / length
		side = (across - ahead * across.dot(ahead)).normalized()
		top = ahead.cross(side)
		half_from = thick_a
		half_to = thick_b

	## Metres to its surface, below 0 inside, and which way is out.
	func find(p: Vector3) -> Vector4:
		var off: Vector3 = p - from
		var along: float = off.dot(ahead)
		var here: Vector2 = half_from.lerp(half_to, clampf(along / length, 0.0, 1.0))
		var at: Vector3 = Vector3(off.dot(side), off.dot(top), along - length * 0.5)
		var found: Vector4 = WayWheelShape.box(at, Vector3(here.x, here.y, length * 0.5))
		var out: Vector3 = side * found.x + top * found.y + ahead * found.z
		return Vector4(out.x, out.y, out.z, found.w)


## Metres from a point to a box round the origin (w, below 0 inside), and which way is out (x, y, z).
static func box(p: Vector3, half: Vector3) -> Vector4:
	var over: Vector3 = p.abs() - half
	var out: Vector3 = over.max(Vector3.ZERO)
	var far: float = out.length()
	if far <= 0.0:
		var least: int = over.max_axis_index()
		far = over[least]
		out = Vector3.ZERO
		out[least] = 1.0
	else:
		out /= far
	return Vector4(out.x * (-1.0 if p.x < 0.0 else 1.0), out.y * (-1.0 if p.y < 0.0 else 1.0), out.z * (-1.0 if p.z < 0.0 else 1.0), far)


func _init(settings: WayWheelSettings) -> void:
	_s = settings
	_radius = settings.radius()
	set_ribs(0.9, 0.045, 0.055)
	set_roof(0.0, 0)
	for k: int in _WALL_PARTS + 1:
		var t: float = PI * 0.5 * float(k) / float(_WALL_PARTS)
		var size: float = _s.get_section()
		_wall.append(Vector2(_s.get_foot() + size * _s.wall_curve * sin(t), _s.get_top_terrace() + size * _s.wall_height * (1.0 - cos(t))))
	set_hull(0.5)
	has_hull = false


## The spacing asked for is stretched so that a whole number of pieces fits. All are shares of the section's size.
func set_ribs(every: float, wide: float, deep: float) -> void:
	pieces = maxi(roundi(_s.get_length() / (every * _s.get_section()) / 4.0), 3)
	spacing = _s.get_length() / float(pieces * 4)
	rib_half = wide * _s.get_section() * 0.5
	rib_depth = deep * _s.get_section()


func set_roof(rise: float, count: int) -> void:
	roof_rise = rise
	_roof = roof_line(16)
	hatch_frame = _s.get_section() * 0.022
	hatches.clear()
	for i: int in mini(count, pieces):
		@warning_ignore("integer_division")
		hatches.append(i * pieces / count)


## depth = metres from the river banks down to the underside, as a share of the section's size.
func set_hull(depth: float) -> void:
	has_hull = true
	var size: float = _s.get_section()
	var wide: float = _s.get_half_width() / size
	var rim: float = _s.get_rim() / size
	hull.clear()
	hull_kinds.clear()
	var parts: Array = [ # Across, up, and what the part from there to the next is.
		[wide + 0.002, rim - 0.01, Kind.WHITE], [wide + 0.002, rim + 0.02, Kind.WHITE], [wide + 0.14, rim + 0.02, Kind.WHITE], [wide + 0.22, rim - 0.07, Kind.PLATES],
		[wide + 0.255, rim * 0.62, Kind.WHITE], [wide + 0.30, rim * 0.58, Kind.WINDOWS], [wide + 0.30, rim * 0.47, Kind.WHITE], [wide + 0.255, rim * 0.43, Kind.PLATES],
		[wide + 0.22, rim * 0.12, Kind.PLATES], [wide + 0.07, -depth * 0.34, Kind.PLATES], [wide * 0.71, -depth * 0.80, Kind.PLATES],
		[wide * 0.27, -depth, Kind.PLATES], [wide * 0.12, -depth, Kind.WHITE], [wide * 0.10, -depth * 1.16, Kind.WINDOWS], [wide * 0.06, -depth * 1.16, Kind.WHITE], [0.0, -depth * 1.16, Kind.WHITE]]
	for part: Array in parts:
		hull.append(Vector2(part[0], part[1]) * size)
		hull_kinds.append(part[2])
	_solid = _wall.duplicate()
	_solid.append_array(hull)
	_solid.append(Vector2(0.0, _MIDDLE * size))
	_solid.append(Vector2(_s.get_foot(), _MIDDLE * size))


# ---------------------------------------------------------------- lines to draw along

## Up the wall, from its foot to its top.
func wall_line() -> PackedVector2Array:
	return _wall.duplicate()


## Over the roof from the middle down to the wall.
func roof_line(parts: int) -> PackedVector2Array:
	var line: PackedVector2Array = PackedVector2Array()
	for k: int in parts + 1:
		var turn: float = PI * 0.5 * float(k) / float(parts)
		line.append(Vector2(sin(turn) * _s.get_half_width(), _s.get_rim() + cos(turn) * roof_rise))
	return line


## Half the size of a hatch: round the wheel, and across.
func get_hatch_half() -> Vector2:
	return Vector2(spacing * 0.25, _roof[HATCH_CELLS].x)


## The angle round the wheel of the middle of a piece.
func piece_angle(piece: int) -> float:
	return TAU * (float(piece) + 0.5) / float(pieces)


# ---------------------------------------------------------------- how near things are

## The nearest solid thing to a point: metres to its surface (w, below 0 inside), and which way is out (x, y, z). The point is given by its angle round
## the wheel and by (across, up) in the cut there. The way out is x = round the wheel, y = up, z = across. ground = the height of land or water, or -INF to leave it out.
func find_nearest(angle: float, at: Vector2, ground: float) -> Vector4:
	var turned: float = -1.0 if at.x < 0.0 else 1.0
	var p: Vector2 = Vector2(absf(at.x), at.y)
	var best: Vector4 = _find_shell(angle, p)
	if p.x < _s.get_foot() and p.y > _MIDDLE * _s.get_section() and p.y - ground < best.w:
		best = Vector4(0.0, 1.0, 0.0, p.y - ground)
	if roof_rise > 0.0:
		var near: Vector4 = _find_roof(angle, p)
		if near.w < best.w:
			best = near
	best.z *= turned
	# Spokes and hub, from the middle of the hub. There, the wheel is turned so that the point is straight below.
	var out: float = _radius - at.y
	if ball > 0.0:
		var far: float = Vector2(out, at.x).length()
		if far - ball < best.w:
			best = Vector4(0.0, out / maxf(far, 0.001) * -1.0, at.x / maxf(far, 0.001), far - ball)
	for part: Rect2 in hub:
		var centre: Vector2 = part.get_center()
		var near: Vector4 = box(Vector3(out - centre.x, p.x - centre.y, 0.0), Vector3(part.size.x * 0.5, part.size.y * 0.5, INF))
		if near.w < best.w:
			best = Vector4(0.0, -near.x, near.y * turned, near.w)
	if not beams.is_empty():
		var there: Vector3 = WayFrame.point(angle, out, at.x)
		var back: Basis = WayFrame.basis_at(-angle)
		for beam: Beam in beams:
			var near: Vector4 = beam.find(there)
			if near.w < best.w:
				var way: Vector3 = back * Vector3(near.x, near.y, near.z)
				best = Vector4(way.x, way.y, way.z, near.w)
	return best


## The walls inside and the hull outside.
func _find_shell(angle: float, p: Vector2) -> Vector4:
	var inner: Vector2 = _nearest_on(_wall, p)
	var outer: Vector2 = _nearest_on(hull, p)
	var is_out: bool = p.distance_squared_to(outer) < p.distance_squared_to(inner)
	var on: Vector2 = outer if is_out else inner
	var far: float = p.distance_to(on)
	var out: Vector2 = (p - on) / far if far > 0.0001 else Vector2.UP
	if Geometry2D.is_point_in_polygon(p, _solid):
		far = -far
		out = -out
	if is_out and (not has_hull or on.y > hull[BARE].y + 0.01): # No frames there.
		return Vector4(0.0, out.y, out.x, far)
	return _add_bars(angle, out, far, frame_half if is_out else rib_half, frame_depth if is_out else rib_depth)


## Takes in the ribs that stand out from a surface this far away.
func _add_bars(angle: float, out: Vector2, far: float, half: float, depth: float) -> Vector4:
	var beside: float = fposmod(angle * _radius, spacing) - spacing * 0.5
	var over: Vector2 = Vector2(absf(beside) - half, far - depth)
	var bar: float = over.max(Vector2.ZERO).length() + minf(maxf(over.x, over.y), 0.0)
	if depth <= 0.0 or bar >= far:
		return Vector4(0.0, out.y, out.x, far)
	var way: Vector2 = over.max(Vector2.ZERO).normalized() if maxf(over.x, over.y) > 0.0 else Vector2(1.0, 0.0) if over.x > over.y else Vector2(0.0, 1.0)
	return Vector4(way.x * (-1.0 if beside < 0.0 else 1.0), out.y * way.y, out.x * way.y, bar)


## The glass is thin: out is towards the side you are on.
func _find_roof(angle: float, p: Vector2) -> Vector4:
	var on: Vector2 = _nearest_on(_roof, p)
	var far: float = p.distance_to(on)
	var below: bool = p.y < _s.get_rim() + roof_rise * sqrt(maxf(1.0 - pow(p.x / _s.get_half_width(), 2.0), 0.0))
	var out: Vector2 = (p - on) / far if far > 0.0001 else Vector2(0.0, -1.0)
	var hole: Vector2 = get_hatch_half()
	for piece: int in hatches:
		var beside: float = angle_difference(piece_angle(piece), angle) * _radius
		var room: Vector2 = hole - Vector2(absf(beside), p.x)
		if room.x > 0.0 and room.y > 0.0: # In the opening, or right over or under it: its nearest edge.
			var to_side: bool = room.x < room.y
			var edge: float = minf(room.x, room.y)
			far = maxf(far - hatch_frame, 0.0)
			var gone: float = maxf(sqrt(edge * edge + far * far), 0.0001)
			var in_it: float = edge / gone
			return Vector4(-signf(beside) * in_it if to_side else 0.0, out.y * far / gone, out.x * far / gone - (0.0 if to_side else in_it), gone)
		if minf(room.x, room.y) > -2.1 * hatch_frame:
			return Vector4(0.0, out.y, out.x, far - hatch_frame)
	return _add_bars(angle, out, far, rib_half, rib_depth) if below else Vector4(0.0, out.y, out.x, far)


func _nearest_on(line: PackedVector2Array, p: Vector2) -> Vector2:
	var best: Vector2 = line[0]
	var least: float = INF
	for k: int in line.size() - 1:
		var on: Vector2 = Geometry2D.get_closest_point_to_segment(p, line[k], line[k + 1])
		var far: float = p.distance_squared_to(on)
		if far < least:
			least = far
			best = on
	return best
