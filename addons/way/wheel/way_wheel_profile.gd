class_name WayWheelProfile
extends RefCounted
## One cut across a wheel station's land: the river, its banks, and on both sides terraces stepping up to the foot of
## the wall. Adapted from TerrainTunnel's tunnel_profile.gd. Heights are metres above the banks, and distances metres from the middle of the river.
##
## It only reads the settings, so a worker thread can make these from its own copy of them.

const BANK: float = 2.0 ## Metres of level bank before the first terrace.

## Metres from the middle of the river to its bank.
var river: float = 0.0
## How much of each WayWheelSettings.Region there is.
var regions: PackedFloat32Array
## For each side (0 = towards -Z, 1 = towards +Z), from the river outwards: where each terrace begins, where it gives way to the step up to the next,
## its height, whether a path runs along its front (0 or 1), and how much that step is a ramp (0 to 1). The last terrace has no step.
var starts: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var ends: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var heights: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var paths: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var ramps: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]

var _s: WayWheelSettings


func _init(settings: WayWheelSettings, around: float) -> void:
	_s = settings
	regions = _s.regions_at(around)
	river = _s.river_half_width * _s.get_section_scale() * lerpf(1.0, _s.pool_widening, regions[WayWheelSettings.Region.POOLS])
	for side: int in 2:
		_lay_out(side, around)


## How many terraces a side has: the same all the way round.
static func count_terraces(settings: WayWheelSettings, side: int) -> int:
	var scale: float = settings.get_section_scale()
	var least: int = maxi(roundi(float(settings.terrace_count.x) * scale), 1)
	var most: int = maxi(roundi(float(settings.terrace_count.y) * scale), least)
	return least + mini(int(settings.random(side, 0, 902) * float(most - least + 1)), most - least)


func _lay_out(side: int, around: float) -> void:
	var count: int = count_terraces(_s, side)
	var first: float = river + BANK
	var room: float = _s.get_foot() - first
	var rise: float = _s.get_top_terrace() if count > 1 else 0.0
	var widths: PackedFloat32Array = PackedFloat32Array()
	var steps: PackedFloat32Array = PackedFloat32Array()
	var all_widths: float = 0.0
	var all_steps: float = 0.0
	for k: int in count:
		var which: int = side * 100 + k * 3
		widths.append(maxf(1.0 + _s.terrace_variation * _s.wander(around, 380.0, 0.0, which), 0.3) * (1.3 if k == 0 else 1.0))
		steps.append(maxf(1.0 + _s.terrace_variation * _s.wander(around, 420.0, 0.0, which + 1), 0.3) if k < count - 1 else 0.0)
		all_widths += widths[k]
		all_steps += steps[k]
	var from: float = 1.0 - _s.ramp_share * 2.0
	var at: float = first
	var up: float = 0.0
	var first_wide: float = room * widths[0] / all_widths
	var squeeze: float = 1.0 # Of the terraces behind the first.
	if _s.gates != null and count > 1: # The first makes room for a gate's plinth.
		var level: float = _s.get_gate_room()
		var needed: float = _s.get_gate_reach(side) * (1.0 - smoothstep(level * 0.35, level * 1.9, _s.from_gate(around)))
		needed += _s.step_width + 1.0 - first
		var soft: float = clampf(0.5 + 0.5 * (needed - first_wide) / 40.0, 0.0, 1.0) # The larger of the two, without a corner.
		var wider: float = minf(lerpf(first_wide, needed, soft) + 40.0 * soft * (1.0 - soft), room * 0.95)
		if needed > first_wide - 40.0:
			squeeze = (room - wider) / (room - first_wide)
			first_wide = wider
	for k: int in count:
		var wide: float = first_wide if k == 0 else room * widths[k] / all_widths * squeeze
		var ramp: float = 0.0
		var step: float = 0.0
		if k < count - 1:
			ramp = smoothstep(from, from + 0.15, _s.wander(around, 130.0, 0.0, side * 100 + k * 3 + 2))
			step = minf(lerpf(_s.step_width, _s.ramp_width, ramp), wide * 0.7)
			if k == 0 and _s.gates != null: # No ramp down onto the plinth.
				step = lerpf(step, minf(step, _s.step_width), 1.0 - smoothstep(_s.get_gate_room(), _s.get_gate_room() * 1.6, _s.from_gate(around)))
		starts[side].append(at)
		ends[side].append(at + wide - step)
		heights[side].append(up)
		paths[side].append(1.0 if k == 0 or _s.random(k, side, 903) < 0.65 else 0.0)
		ramps[side].append(ramp)
		at += wide
		if k < count - 1:
			up += rise * steps[k] / all_steps


## Height of the river bed this far from its middle.
func bed_at(off: float) -> float:
	return -_s.river_depth * (1.0 - smoothstep(river * 0.45, river, off))


## Metres along the ground from the middle of the river to where each terrace of a side begins, as WayWheelBuilder stores them in UV.y.
func find_ground_starts(side: int) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var length: float = BANK
	var last: Vector2 = Vector2(0.0, bed_at(0.0))
	for i: int in range(1, (WayWheelBuilder.RIVER_POINTS >> 1) + 1):
		var off: float = river * 2.0 * float(i) / float(WayWheelBuilder.RIVER_POINTS - 1)
		var next: Vector2 = Vector2(off, bed_at(off))
		length += last.distance_to(next)
		last = next
	for k: int in starts[side].size():
		if k > 0:
			length += ends[side][k - 1] - starts[side][k - 1]
			length += Vector2(starts[side][k] - ends[side][k - 1], heights[side][k] - heights[side][k - 1]).length()
		out.append(length)
	return out


## Height of the ground at this many metres from the middle of the river, below 0 towards -Z. Past the foot of a wall, of its face.
func height_at(across: float) -> float:
	var side: int = 1 if across >= 0.0 else 0
	var off: float = absf(across)
	if off <= river:
		return bed_at(off)
	var foot: float = _s.get_foot()
	if off > foot:
		var t: float = minf((off - foot) / (_s.get_half_width() - foot), 1.0)
		return _s.get_top_terrace() + (_s.get_rim() - _s.get_top_terrace()) * (1.0 - sqrt(1.0 - t * t))
	var count: int = starts[side].size()
	for k: int in count:
		if k == count - 1 or off <= ends[side][k]:
			return heights[side][k] if off >= starts[side][k] else 0.0
		if off < starts[side][k + 1]:
			return lerpf(heights[side][k], heights[side][k + 1], (off - ends[side][k]) / maxf(starts[side][k + 1] - ends[side][k], 0.001))
	return heights[side][count - 1]
