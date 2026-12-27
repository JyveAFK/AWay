class_name WayWheelPlan
extends RefCounted
## What stands on the land in one area of a wheel station, a stretch of it from wall to wall: houses in rows facing the river in the towns, villas and pavilions in
## the gardens, farms, and bridges. It uses the same regions, terraces, paths and squares of 64 m (FRAME) as the ground shader paints, so
## houses stand on the lawns and the streets stay free. Made on worker threads, by whoever needs it first (WayWheel.find_plan()): WayWheelHomes draws it, and
## WayWheelTreePlacer keeps trees off it.
##
## "Metres of texture" are metres round the wheel, stretched a touch so that textures fit: what the shader calls UV.x.

const FRAME: float = 64.0 ## Metres of texture from one street to the next.
const PATH: float = 6.0 ## Metres that the kerb and the path take at the front of a terrace.
const FIRST_ROW: float = 12.0 ## Metres from the front of a terrace to the first row of houses.
const ROW: float = 30.0 ## Metres from one row to the next. The shader paints far roofs with the same two.
const BACK: float = 5.0 ## Metres kept free at the back of a terrace.
const SURE: float = 0.7 ## From this share up the shader paints nothing but that region.

## One thing that stands there.
class Item:
	var kind: WayWheelShapes.Kind
	var pick: float ## 0 to 1: which of the meshes, and its tint.
	var around: float ## Metres round the wheel.
	var across: float ## Metres across from the middle of the river.
	var up: float ## Metres above the banks.
	var turn: float ## Of its front, from +Z.
	var span: float = 0.0 ## Metres a bridge has to reach.

var items: Array[Item] = []

var _taken: Dictionary = {} # Vector3i(frame, side, terrace) -> PackedVector4Array: middle (texture metres, metres from the front), half sizes.
var _bridges: Dictionary = {} # Frames that begin with a bridge.
var _s: WayWheelSettings
var _fit: float = 1.0
var _next: int = 0 # The frame to fill next, and the last.
var _last: int = 0


## Frames in one area. Bigger wheels have longer ones, so that they do not have many more to draw.
static func frames_in_area(settings: WayWheelSettings) -> int:
	return 4 if settings.get_section_scale() < 2.5 else 8


static func count_areas(settings: WayWheelSettings, fit: float) -> int:
	return roundi(settings.get_length() * fit / FRAME / float(frames_in_area(settings)))


## s = settings that no other thread uses. fit = texture metres in a metre round the wheel.
static func build(s: WayWheelSettings, area: int, fit: float) -> WayWheelPlan:
	var plan: WayWheelPlan = begin(s, area, fit)
	while not plan.fill_next():
		pass
	return plan


## An empty one, to fill bit by bit with fill_next().
static func begin(s: WayWheelSettings, area: int, fit: float) -> WayWheelPlan:
	var plan: WayWheelPlan = WayWheelPlan.new()
	plan._s = s
	plan._fit = fit
	plan._next = area * frames_in_area(s)
	plan._last = plan._next + frames_in_area(s) - 1
	return plan


## Fills one more frame. True once all are done.
func fill_next() -> bool:
	_fill(_next)
	_next += 1
	if _next <= _last:
		return false
	_s = null
	return true


## Whether something stands within margin metres of a place on a terrace. at = texture metres round the wheel, and metres from the terrace's front.
func is_taken(frame: int, side: int, terrace: int, at: Vector2, margin: float) -> bool:
	for box: Vector4 in _taken.get(Vector3i(frame, side, terrace), PackedVector4Array()):
		if absf(at.x - box.x) < box.z + margin and absf(at.y - box.y) < box.w + margin:
			return true
	if terrace == 0 and at.y < FIRST_ROW: # The ways onto the bridges.
		var into: float = at.x - float(frame) * FRAME
		return into < 5.0 + margin and _bridges.has(frame)
	return false


func _dice(frame: int, side: int, terrace: int, salt: int) -> float:
	return _s.random(frame, side * 64 + terrace, salt)


func _fill(frame: int) -> void:
	var middle: float = (float(frame) + 0.5) * FRAME / _fit
	var here: WayWheelProfile = WayWheelProfile.new(_s, middle)
	_add_bridge(frame)
	var beside: Array[WayWheelProfile] = []
	for off: float in [-27.0, -20.0, -13.0, -6.0, 0.0, 6.0, 13.0, 20.0, 27.0]:
		beside.append(WayWheelProfile.new(_s, middle + off))
	var region: int = -1
	for i: int in here.regions.size():
		if here.regions[i] >= SURE:
			region = i
	var by_gate: bool = _s.gates != null and _s.from_gate(middle) < _s.get_gate_room() + FRAME
	for side: int in 2:
		for k: int in here.starts[side].size():
			if by_gate and k == 0: # Its plinth is there.
				continue
			# What is level all along the frame. Terraces wander, so it is less than there is in the middle.
			var front: float = 0.0
			var back: float = INF
			var up: float = -INF
			var down: float = INF
			for p: WayWheelProfile in beside:
				front = maxf(front, p.starts[side][k])
				back = minf(back, p.ends[side][k])
				up = maxf(up, p.heights[side][k] + 0.1)
				down = minf(down, p.heights[side][k])
			var spot: Array = [frame, side, k, here.starts[side][k], front, up]
			var room: float = back - front - FIRST_ROW - BACK
			if room < 11.0 or up - down > WayWheelShapes.DEEP - 0.3: # Too narrow, or too steep for the foundations.
				continue
			var roll: float = _dice(frame, side, k, 910)
			match region:
				WayWheelSettings.Region.TOWN:
					_add_rows(spot, room)
				WayWheelSettings.Region.FARMS:
					if roll < 0.12:
						_add(spot, WayWheelShapes.Kind.FARMHOUSE, -14.0, 0.0, 911)
						_add(spot, WayWheelShapes.Kind.BARN, 11.0, 0.0, 912)
					elif roll < 0.26:
						for row: int in mini(floori(room / 14.0), 3):
							_add(spot, WayWheelShapes.Kind.GREENHOUSE, -14.0, float(row) * 14.0, 913)
							_add(spot, WayWheelShapes.Kind.GREENHOUSE, 14.0, float(row) * 14.0, 914)
				WayWheelSettings.Region.ORCHARDS:
					if roll < 0.10:
						_add(spot, WayWheelShapes.Kind.FARMHOUSE, 0.0, 0.0, 911)
				WayWheelSettings.Region.POOLS:
					if roll < (0.55 if k == 0 else 0.2):
						_add(spot, WayWheelShapes.Kind.VILLA, lerpf(-14.0, 14.0, _dice(frame, side, k, 915)), 0.0, 911)
					elif roll > 0.85:
						_add(spot, WayWheelShapes.Kind.PAVILION, 0.0, 0.0, 911)
				_:
					if roll < 0.24:
						_add(spot, WayWheelShapes.Kind.VILLA, lerpf(-14.0, 14.0, _dice(frame, side, k, 915)), 0.0, 911)
					elif roll > 0.9:
						_add(spot, WayWheelShapes.Kind.PAVILION, 0.0, minf(room * 0.3, room - 10.0), 911)


## Rows of houses, one behind the other, with a gap here and there for a park.
func _add_rows(spot: Array, room: float) -> void:
	for row: int in floori(maxf(room - 13.0, 0.0) / ROW) + 1:
		var at: float = float(row) * ROW
		var deep: float = room - at
		var roll: float = _dice(spot[0], spot[1], spot[2], 920 + row)
		if roll < 0.12:
			continue
		if deep >= 16.0 and roll > 0.93:
			_add(spot, WayWheelShapes.Kind.TOWER, 0.0, at, 930 + row)
		elif deep >= 16.0 and roll > 0.55:
			_add(spot, WayWheelShapes.Kind.FLATS, 0.0, at, 930 + row)
		elif deep >= 13.0 and roll > 0.34:
			_add(spot, WayWheelShapes.Kind.TERRACE, 0.0, at, 930 + row)
		elif deep >= 11.0:
			_add(spot, WayWheelShapes.Kind.VILLA, -13.0, at, 930 + row)
			_add(spot, WayWheelShapes.Kind.VILLA, 13.0, at, 940 + row)


## beside = metres from the middle of the frame, behind = from the front of the first row. spot = frame, side, terrace, where that begins in the middle of
## the frame, the furthest it begins anywhere in it, and its height.
func _add(spot: Array, kind: WayWheelShapes.Kind, beside: float, behind: float, salt: int) -> void:
	var side: int = spot[1]
	var foot: Vector2 = WayWheelShapes.FOOTPRINTS[kind]
	var from_front: float = spot[4] - spot[3] + FIRST_ROW + behind + foot.y * 0.5
	var item: Item = Item.new()
	item.kind = kind
	item.pick = _dice(spot[0], side, spot[2], salt + 100)
	var texture: float = (float(spot[0]) + 0.5) * FRAME + beside * _fit
	item.around = texture / _fit
	item.across = (spot[3] + from_front) * (1.0 if side == 1 else -1.0)
	item.up = spot[5]
	item.turn = PI if side == 1 else 0.0
	items.append(item)
	var key: Vector3i = Vector3i(spot[0], side, spot[2])
	var boxes: PackedVector4Array = _taken.get(key, PackedVector4Array())
	boxes.append(Vector4(texture, from_front, foot.x * 0.5, foot.y * 0.5))
	_taken[key] = boxes


## Where a street meets the river: at every fourth one in a town, and every eighth elsewhere.
func _add_bridge(frame: int) -> void:
	if frame % 4 != 0:
		return
	var around: float = float(frame) * FRAME / _fit
	if _s.gates != null and _s.from_gate(around) < _s.get_gate_room() + 10.0:
		return
	var here: WayWheelProfile = WayWheelProfile.new(_s, around)
	if frame % 8 != 0 and here.regions[WayWheelSettings.Region.TOWN] < 0.5:
		return
	var item: Item = Item.new()
	item.kind = WayWheelShapes.Kind.BRIDGE
	item.pick = _dice(frame, 0, 0, 950)
	item.around = around
	item.span = (here.river + WayWheelProfile.BANK + 0.8) * 2.0
	items.append(item)
	_bridges[frame] = true
