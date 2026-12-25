class_name WayWheelHub
extends Node3D
## The middle of a wheel station: two rings with the light between them, a drum with a dock at each end, and pairs of spokes that straddle the land, from the hub to the
## tops of both side walls. You can fly in between them, and round the light. Put it under a WayWheel, after WayWheelRoof and WayWheelHull.
## Sizes of the hub are shares of the wheel's width, and those at the far end of the spokes shares of the section's size.

## How many pairs. 0 = the hub floats free.
@export_range(0, 12) var spoke_pairs: int = 3
## Where the first pair is, in degrees round the wheel. The camera starts at 0.
@export_range(0.0, 360.0, 1.0) var first_pair: float = 60.0
## Half the width of a spoke where it meets the wall: round the wheel, and across it.
@export var spoke_foot: Vector2 = Vector2(0.10, 0.055)
## And where it meets the hub.
@export var spoke_top: Vector2 = Vector2(0.0045, 0.0035)
## Bars from one spoke of a pair to the other, evenly spread over their length.
@export_range(0, 8) var cross_bars: int = 2

@export_group("Hub")
## The rings on both sides of the light: how far out they begin and end, and where along the axis. The light shines on the land through the gap between them.
@export var ring_from: float = 0.036
@export var ring_to: float = 0.047
@export var ring_near: float = 0.021
@export var ring_far: float = 0.031
## The drums: how thick they are, and where along the axis each begins and ends.
@export var drum_radius: float = 0.019
@export var drum_from: float = 0.046
@export var drum_to: float = 0.094
## Struts that hold each drum.
@export_range(3, 24) var struts: int = 6
## The light in the middle keeps you out. Off = you can fly through it.
@export var solid_light: bool = true

const _STEPS: int = 96 # Parts of the ring once round.

var _wheel: WayWheel
var _shown: MeshInstance3D


func _ready() -> void:
	_wheel = get_parent() as WayWheel
	if _wheel == null:
		push_warning("WayWheelHub: put this node under a WayWheel.")
		return
	_shown = MeshInstance3D.new()
	_shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shown)
	_wheel.origin_shifted.connect(func(_offset: Vector3) -> void: _shown.position = _wheel.get_hub())
	rebuild()


## Makes everything again. Call it after changing sizes while running.
func rebuild() -> void:
	var shape: WayWheelShape = _wheel.get_shape()
	shape.beams.clear()
	shape.hub.clear()
	shape.ball = 0.0
	for child: Node in _wheel.get_children():
		if child is WayRingLight and solid_light:
			shape.ball = child.ball_size * 0.5
	_add_spokes(shape)
	_add_struts(shape)
	var made: WayWheelMesh = WayWheelMesh.new(1.0, Vector2.ZERO)
	_draw_hub(made)
	for beam: WayWheelShape.Beam in shape.beams:
		made.add_beam(beam, WayWheelShape.Kind.WHITE)
	_shown.mesh = made.finish()
	_shown.material_override = _wheel.hull_material
	_shown.position = _wheel.get_hub()
	_wheel.push_hull_look()


## A point round the hub, by its angle, distance from the axis, and place along it.
func _at(angle: float, out: float, along: float) -> Vector3:
	return WayFrame.point(angle, out, along)


func _add_spokes(shape: WayWheelShape) -> void:
	var s: WayWheelSettings = _wheel.settings
	var section: float = s.get_section()
	var wide: float = s.width
	var foot_out: float = s.radius() - s.get_rim()
	var foot_across: float = s.get_half_width() + section * 0.07
	var top_out: float = lerpf(ring_from, ring_to, 0.8) * wide
	var top_across: float = lerpf(ring_near, ring_far, 0.5) * wide
	for i: int in spoke_pairs:
		var angle: float = deg_to_rad(first_pair) + TAU * float(i) / float(spoke_pairs)
		var round_it: Vector3 = Vector3(cos(angle), sin(angle), 0.0)
		for side: float in [-1.0, 1.0]:
			var foot: Vector3 = _at(angle, foot_out, foot_across * side)
			var top: Vector3 = _at(angle, top_out, top_across * side)
			shape.beams.append(WayWheelShape.Beam.new(foot, top, round_it, spoke_foot * section, spoke_top * wide))
			# A wider shoe at the wall.
			var shoe: Vector3 = foot + (top - foot).normalized() * section * 0.22
			shape.beams.append(WayWheelShape.Beam.new(foot, shoe, round_it, Vector2(spoke_foot.x * 2.2, spoke_foot.y * 1.15) * section, spoke_foot * section * 1.1))
		for k: int in cross_bars:
			var t: float = float(k + 1) / float(cross_bars + 1)
			var ends: Array[Vector3] = []
			for side: float in [-1.0, 1.0]:
				ends.append(_at(angle, lerpf(foot_out, top_out, t), lerpf(foot_across, top_across, t) * side))
			var thick: Vector2 = Vector2.ONE * lerpf(spoke_foot.y * section, spoke_top.y * wide, t) * 0.7
			shape.beams.append(WayWheelShape.Beam.new(ends[0], ends[1], round_it, thick, thick))


func _add_struts(shape: WayWheelShape) -> void:
	var wide: float = _wheel.settings.width
	shape.hub.append(Rect2(ring_from * wide, ring_near * wide, (ring_to - ring_from) * wide, (ring_far - ring_near) * wide))
	shape.hub.append(Rect2(-drum_radius * wide * 1.25, drum_from * wide, drum_radius * wide * 2.5, (drum_to - drum_from) * wide))
	for i: int in struts:
		var angle: float = TAU * (float(i) + 0.5) / float(struts)
		var round_it: Vector3 = Vector3(cos(angle), sin(angle), 0.0)
		var thick: Vector2 = Vector2.ONE * wide * 0.0014
		var between: float = lerpf(ring_from, ring_to, 0.5) * wide
		shape.beams.append(WayWheelShape.Beam.new(_at(angle, between, -ring_near * wide), _at(angle, between, ring_near * wide), round_it, thick, thick))
		for side: float in [-1.0, 1.0]:
			shape.beams.append(WayWheelShape.Beam.new(_at(angle, lerpf(ring_from, ring_to, 0.5) * wide, ring_far * wide * 0.99 * side),
				_at(angle, drum_radius * wide * 0.8, lerpf(drum_from, drum_to, 0.22) * wide * side), round_it, thick * 1.5, thick))


## Lines are (along the axis, minus the distance from it), swept once round.
func _draw_hub(made: WayWheelMesh) -> void:
	const PLATES: int = WayWheelShape.Kind.PLATES
	const WHITE: int = WayWheelShape.Kind.WHITE
	const LIGHT: int = WayWheelShape.Kind.LIGHT
	const WINDOWS: int = WayWheelShape.Kind.WINDOWS
	var wide: float = _wheel.settings.width
	var cut: float = (ring_to - ring_from) * 0.22
	# Each part: along, out, and what it is from there to the next. The ring first, round from its inside.
	var ring: Array = [[ring_near + cut, ring_from, WHITE], [ring_far - cut, ring_from, WHITE], [ring_far, ring_from + cut, PLATES], [ring_far, ring_to - cut, WHITE],
		[ring_far - cut, ring_to, WHITE], [lerpf(ring_far, ring_near, 0.35), ring_to, WINDOWS], [lerpf(ring_far, ring_near, 0.65), ring_to, WHITE], [ring_near + cut, ring_to, WHITE], [ring_near, ring_to - cut, WHITE],
		[ring_near, ring_from + cut, WHITE], [ring_near + cut, ring_from, WHITE]]
	_sweep(made, ring, 1.0, wide)
	for part: Array in ring:
		part[0] = -part[0]
	_sweep(made, ring, -1.0, wide)
	var r: float = drum_radius
	var long: float = drum_to - drum_from
	# A drum from its point, which looks at the light, to the dock at its end.
	var drum: Array = [[0.0, 0.0, WHITE], [0.08, 0.62, WHITE], [0.20, 1.0, PLATES], [0.42, 1.0, WINDOWS], [0.47, 1.0, PLATES], [0.60, 1.0, WHITE], [0.62, 1.25, WHITE], [0.72, 1.25, WHITE],
		[0.75, 0.9, PLATES], [0.96, 0.9, WHITE], [1.0, 0.8, LIGHT], [1.0, 0.72, WHITE], [0.86, 0.66, LIGHT], [0.86, 0.60, WHITE], [0.86, 0.0, WHITE]]
	for part: Array in drum:
		part[0] = drum_from + part[0] * long
		part[1] *= r
	_sweep(made, drum, -1.0, wide)
	for part: Array in drum:
		part[0] = -part[0]
	_sweep(made, drum, 1.0, wide)


func _sweep(made: WayWheelMesh, parts: Array, side: float, wide: float) -> void:
	var line: PackedVector2Array = PackedVector2Array()
	var kinds: PackedInt32Array = PackedInt32Array()
	var most: float = 0.0
	for part: Array in parts:
		line.append(Vector2(part[0], 1.0 / wide - part[1]) * wide) # The mesh is made for an axis 1 m from its zero.
		kinds.append(part[2])
		most = maxf(most, part[1] * wide)
	made.add_sweep(line, kinds, side, 0.0, TAU, _STEPS, most)
