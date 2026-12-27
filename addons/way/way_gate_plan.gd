class_name WayGatePlan
extends RefCounted
## Where the gates to other worlds stand. Each has a home, a place that WaySettings.gate_home() gives, and stands on the most
## level dry ground near it. A gate takes a town's site and is a WayTown with is_gate set, so the land is levelled for it and trees,
## fields, farms and towns keep off it as they do for a town.
##
## One plan is shared by all the threads that build a world, as every one of them needs the same gates. It is safe to use from any.

const FIRST: float = 5500.0 ## Metres from the start to the first gate, about.
const ROOM: float = 1.7 ## The levelled ground reaches this many times as far out as the opening.
const _CLEARING: float = 100.0 # But at least this many metres, so that no trees stand where you come out.
const _REACH: Vector2 = Vector2(1800.0, 1200.0) # How far from its home a gate may stand, around and along.
const _STEP: float = 300.0
const _CLEAR: float = 450.0 # Not straight ahead of the start: the flight at the start goes there.

var spacing: float = 25000.0
var opening: float = 30.0

var _found: Dictionary[int, WayTown] = {}
var _mutex: Mutex = Mutex.new()


## The gate with this number.
func find(number: int, s: WaySettings) -> WayTown:
	_mutex.lock()
	var gate: WayTown = _found.get(number)
	_mutex.unlock()
	if gate == null:
		gate = _place(number, s) # Two threads may both do this. They find the same.
		_mutex.lock()
		_found[number] = gate
		_mutex.unlock()
	return gate


## The gate on a town site, or null.
func on_site(site: Vector2i, s: WaySettings) -> WayTown:
	var size: float = s.town_site_size()
	var around: float = (float(site.x) + 0.5) * size
	var along: float = (float(site.y) + 0.5) * size
	var number: int = s.gate_near(around, along)
	var home: Vector2 = s.gate_home(number)
	var whole: float = PI * s.width
	var off: float = absf(fposmod(around - home.x + whole * 0.5, whole) - whole * 0.5)
	if off > _REACH.x + size * 0.5 or absf(along - home.y) > _REACH.y + size * 0.5:
		return null
	var gate: WayTown = find(number, s)
	return gate if gate.site == site else null


func _place(number: int, s: WaySettings) -> WayTown:
	var fixed: WayTown = s.gate_at_home(number)
	if fixed != null:
		return fixed
	var gate: WayTown = WayTown.new()
	gate.is_gate = true
	gate.radius = maxf(opening * 0.5 * ROOM, _CLEARING)
	var size: float = s.town_site_size()
	var edge: float = gate.radius * WayTown.LEVEL_END # The levelled ground has to end inside the site.
	var home: Vector2 = s.gate_home(number)
	var best: float = INF
	var steps: Vector2i = Vector2i(_REACH / _STEP)
	for i: int in range(-steps.x, steps.x + 1):
		for j: int in range(-steps.y, steps.y + 1):
			var off: Vector2 = Vector2(i, j) * _STEP
			var around: float = fposmod(home.x + off.x, PI * s.width)
			var along: float = home.y + off.y
			var in_site: Vector2 = Vector2(fposmod(around, size), fposmod(along, size))
			if absf(off.x) < _CLEAR or minf(in_site.x, in_site.y) < edge or maxf(in_site.x, in_site.y) > size - edge:
				continue
			var low: float = INF
			var high: float = -INF
			var total: float = 0.0
			for k: int in 7:
				var out: Vector2 = Vector2.from_angle(TAU * float(k) / 6.0) * gate.radius * (1.0 if k < 6 else 0.0)
				var p: Vector2 = s.wall_point(around + out.x)
				var h: float = s.land_at(p.x, p.y, along + out.y)
				low = minf(low, h)
				high = maxf(high, h)
				total += h / 7.0
			# Wet ground only if there is nothing else, and then raised out of the water.
			var bad: float = high - low + off.length() * 0.01 + maxf(5.0 - s.above_water(low), 0.0) * 1000.0
			if bad < best:
				best = bad
				gate.site = Vector2i(posmod(floori(around / size), s.town_sites_around()), floori(along / size))
				gate.around = around
				gate.along = along
				gate.height = maxf(total, s.water_level + 4.0) if s.lakes else total
	return gate
