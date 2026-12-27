class_name WayGateCompass
extends Control
## The compass to the gates: a strip along the top with a marker for the nearest gate to each other world, in its rim's colour, and how far it is.
## Filled = you have come out of that gate, so it shows where it leads; hollow = still unknown. M, Back on a gamepad or the Gates button on a touch screen shows
## and hides it. Only where there are gates, and `compass` is on for this world's Way/Gates.
##
## In the Way the markers point straight at the gates, across the tube if need be. In a ring they point along the land, as you can't fly straight through the roof.

@export var way: WayWorld
@export var camera: Camera3D
## The read-out in the corner. The strip goes below it if they would touch.
@export var info: Label
@export var touch: Control

const NAMES: Dictionary[StringName, String] = {&"way": "The Way", &"ring": "Ringworld", &"wheel": "Halcyon"}
const _VIEW: float = PI / 3.0 # The strip shows this far to each side. Beyond that a marker waits at the end, with an arrow.
const _STEEP: float = 0.6 # Radians up or down from which there is an arrow for that too.
const _SEARCH: float = 0.25 # Seconds between looking for nearer gates.


## Where a gate is, seen from the traveller.
class Mark:
	var number: int
	var there: StringName
	var known: bool
	var distance: float # Metres.
	var bearing: float # Radians to the right of the way you look.
	var steep: float # Radians up.


## Whether it shows. Kept from world to world until the game closes.
static var open: bool = false

var _nearest: Dictionary[StringName, int] = {} # World -> the gate to it.
var _wait: float = 0.0
var _marks: Array[Mark] = []
var _heading: float = 0.0 # Radians to the right of the way ahead.


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Whether this world has one.
func is_offered() -> bool:
	return way != null and way.gates != null and way.gates.compass


func toggle() -> void:
	if not is_offered():
		if camera != null:
			camera.said.emit("There are no gates in this world" if way == null or way.gates == null else "There is no compass in this world")
		return
	open = not open


func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK):
		toggle()


func _process(delta: float) -> void:
	visible = open and is_offered() and camera != null
	if not visible:
		_wait = 0.0
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = _SEARCH
		_search()
	_take_bearings()
	queue_redraw()


func _where() -> Vector3:
	return camera.glider.global_position if camera.is_gliding() else camera.global_position


func _search() -> void:
	var gates: WayGates = way.gates
	var p: Vector3 = _where()
	var near: int = way.settings.gate_near(fposmod(way.angle_of(p), TAU) * way.get_radius(), way.get_along(p))
	var best: Dictionary[StringName, float] = {}
	_nearest.clear()
	for i: int in range(-gates.leads_to.size(), gates.leads_to.size() + 1):
		var number: int = gates.fit_number(near + i)
		var there: StringName = gates.where_to(number)
		var away: float = _find_way(number, p).length()
		if away < best.get(there, INF):
			best[there] = away
			_nearest[there] = number


## The way to a gate, in metres: right, up and back, as seen by someone standing here and facing ahead.
func _find_way(number: int, p: Vector3) -> Vector3:
	var gate: Vector3 = way.gates.get_gate_transform(number).origin
	var angle: float = way.angle_of(p)
	var up: Vector3 = way.up_at(p)
	var ahead: Vector3 = way.ahead_at(angle)
	var right: Vector3 = ahead.cross(up)
	var to: Vector3 = gate - p
	if way.settings.gate_count() > 0: # A ring, with its land unrolled.
		var on: float = angle_difference(angle, way.angle_of(gate)) * way.get_radius()
		return Vector3((way.get_along(gate) - way.get_along(p)) * right.z, way.radius_of(p) - way.radius_of(gate), -on)
	return Vector3(right.dot(to), up.dot(to), -ahead.dot(to))


func _take_bearings() -> void:
	var gates: WayGates = way.gates
	var p: Vector3 = _where()
	var up: Vector3 = way.up_at(p)
	var ahead: Vector3 = way.ahead_at(way.angle_of(p))
	var look: Vector3 = -camera.global_basis.z
	if absf(look.dot(up)) > 0.95: # Straight up or down: the way the top of the picture points.
		look = camera.global_basis.y * -signf(look.dot(up))
	_heading = atan2(look.dot(ahead.cross(up)), look.dot(ahead))
	_marks.clear()
	for there: StringName in gates.leads_to:
		if not _nearest.has(there):
			continue
		var mark: Mark = Mark.new()
		mark.number = _nearest[there]
		mark.there = there
		mark.known = gates.views != null and gates.views.find_link(mark.number, there) >= 0
		var to: Vector3 = _find_way(mark.number, p)
		mark.distance = to.length()
		mark.bearing = wrapf(atan2(to.x, -to.z) - _heading, -PI, PI)
		mark.steep = atan2(to.y, Vector2(to.x, to.z).length())
		_marks.append(mark)


static func write_distance(metres: float) -> String:
	if metres < 995.0:
		return "%d m" % (roundi(metres / 10.0) * 10)
	return ("%.1f km" if metres < 99950.0 else "%.0f km") % (metres / 1000.0)


# ---------------------------------------------------------------- looks

func _draw() -> void:
	var font: Font = get_theme_default_font()
	var letters: int = clampi(roundi(minf(size.x * 0.03, size.y * 0.026)), 11, 40)
	var unit: float = float(letters)
	var half: float = minf(size.x * 0.42, unit * 17.0)
	var middle: float = size.x * 0.5
	var top: float = _find_top(middle - half, unit)
	var line: float = top + unit * 1.5
	draw_style_box(_make_back(unit), Rect2(middle - half - unit, top, (half + unit) * 2.0, unit * 2.3))
	# Marks every 15 degrees, longer straight ahead down the world, back, and to the sides.
	for i: int in 24:
		var x: float = wrapf(TAU * float(i) / 24.0 - _heading, -PI, PI) / _VIEW
		if absf(x) < 1.0:
			var long: float = unit * (0.7 if i % 6 == 0 else 0.35)
			draw_line(Vector2(middle + x * half, line - long), Vector2(middle + x * half, line + long * 0.4), Color(1.0, 1.0, 1.0, 0.75 * (1.0 - x * x * 0.8)), maxf(unit * 0.09, 1.0), true)
	var peak: Vector2 = Vector2(middle, top + unit * 0.1)
	draw_colored_polygon(PackedVector2Array([peak + Vector2(-0.4, -0.3) * unit, peak + Vector2(0.4, -0.3) * unit, peak + Vector2(0.0, 0.35) * unit]), Color.WHITE)
	# The nearest first: the others make room.
	var marks: Array[Mark] = _marks.duplicate()
	marks.sort_custom(func(a: Mark, b: Mark) -> bool: return a.distance < b.distance)
	var taken: Array[Rect2] = []
	var filled: Array[float] = []
	for mark: Mark in marks:
		var aside: float = clampf(mark.bearing / _VIEW, -1.0, 1.0)
		var at: Vector2 = Vector2(middle + aside * half, line - unit * 0.1)
		for x: float in filled: # Beside a nearer one, not under it. An arrow at the end needs more room.
			var gap: float = unit * (2.6 if absf(aside) == 1.0 else 1.9)
			if absf(at.x - x) < gap:
				at.x = x + gap * (-aside if absf(aside) == 1.0 else 1.0 if at.x >= x and x + gap < middle + half else -1.0)
		filled.append(at.x)
		var says: String = "%s  %s" % [NAMES.get(mark.there, String(mark.there)), write_distance(mark.distance)]
		var wide: float = font.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1.0, letters).x
		var room: Rect2 = Rect2(clampf(at.x - wide * 0.5, unit * 0.5, maxf(size.x - wide - unit * 0.5, unit * 0.5)), top + unit * 2.6, wide, unit * 1.3)
		for other: Rect2 in taken:
			if room.grow(unit * 0.4).intersects(other):
				room.position.y = other.end.y + unit * 0.2
		taken.append(room)
		_draw_mark(mark, at, unit, aside)
		var baseline: Vector2 = Vector2(room.position.x, room.position.y + font.get_ascent(letters))
		draw_string_outline(font, baseline, says, HORIZONTAL_ALIGNMENT_LEFT, -1.0, letters, maxi(roundi(unit * 0.3), 3), Color(0.0, 0.0, 0.0, 0.8))
		draw_string(font, baseline, says, HORIZONTAL_ALIGNMENT_LEFT, -1.0, letters, way.gates.settings.color_of(mark.there).lerp(Color.WHITE, 0.45))


func _draw_mark(mark: Mark, at: Vector2, unit: float, aside: float) -> void:
	var colour: Color = way.gates.settings.color_of(mark.there)
	var r: float = unit * 0.62
	draw_circle(at, r + unit * 0.2, Color(0.0, 0.0, 0.0, 0.7), true, -1.0, true)
	if mark.known:
		draw_circle(at, r, colour, true, -1.0, true)
	else:
		draw_arc(at, r - unit * 0.1, 0.0, TAU, 32, colour, unit * 0.2, true)
	var ways: Array[Vector2] = []
	if absf(aside) == 1.0:
		ways.append(Vector2(signf(aside), 0.0))
	if absf(mark.steep) > _STEEP:
		ways.append(Vector2(0.0, -signf(mark.steep)))
	for to: Vector2 in ways:
		var tip: Vector2 = at + to * unit * 1.45
		var side: Vector2 = to.orthogonal() * unit * 0.45
		var arrow: PackedVector2Array = PackedVector2Array([tip, tip - to * unit * 0.55 + side, tip - to * unit * 0.55 - side])
		draw_colored_polygon(arrow, colour)


## Under the read-out, or the buttons of the onscreen controls, if it would be in their way.
func _find_top(left: float, unit: float) -> float:
	var top: float = unit * 0.9
	if touch != null and touch.visible:
		top += touch.get_top_row()
	if info != null and info.visible and info.text != "" and info.position.x + info.get_minimum_size().x > left - unit * 1.5:
		top = maxf(top, info.position.y + info.get_minimum_size().y + unit * 0.9)
	return top


func _make_back(unit: float) -> StyleBoxFlat:
	var back: StyleBoxFlat = StyleBoxFlat.new()
	back.bg_color = Color(0.04, 0.06, 0.09, 0.5)
	back.set_corner_radius_all(roundi(unit * 1.15))
	return back
