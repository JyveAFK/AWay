class_name WayWheelSettings
extends WaySettings
## The size of a wheel station (WayWheel) and the recipe for its land: a river down the middle and terraces stepping up on both
## sides, all the way round. `width` is metres across the wheel, from river bank to river bank through the hub. The terraces come from TerrainTunnel's
## tunnel_profile.gd, bent round until the end meets the start. Of what WaySettings has, only seed, width and the
## water are used: heights are metres above the river banks, so the water is a little below 0.

## Metres, in a wheel 4 km across, that everything across the land is measured by. The land is about 2.7 times this wide. Each
## doubling of the wheel adds as much again, so bigger wheels have more land, but look slimmer.
@export_range(50.0, 1000.0, 1.0) var section_size: float = 220.0

@export_group("River")
## Metres from the middle of the river to its bank, in a wheel 4 km across. It grows like the land.
@export_range(2.0, 100.0, 0.5) var river_half_width: float = 20.0
@export_range(1.0, 50.0, 0.5) var river_depth: float = 7.0
## How many times wider the river gets where there are pools.
@export_range(1.0, 4.0, 0.05) var pool_widening: float = 2.2

@export_group("Terraces")
## Fewest and most terraces on each side, in a wheel 4 km across. Bigger ones have more, and steps about as high.
@export var terrace_count: Vector2i = Vector2i(3, 6)
## Height of the top terrace above the banks, as a share of the section's size.
@export_range(0.0, 0.9, 0.01) var terrace_rise: float = 0.42
## How much the terraces differ in width and height. 0 = all alike.
@export_range(0.0, 1.0, 0.01) var terrace_variation: float = 0.6
## Metres a step between two terraces takes, seen from above. Small = steep.
@export_range(0.5, 30.0, 0.5) var step_width: float = 3.0
## Here and there a step opens out into a ramp this wide, for a path to the next terrace.
@export_range(1.0, 200.0, 1.0) var ramp_width: float = 55.0
## Share of the steps that are ramps, roughly.
@export_range(0.0, 1.0, 0.01) var ramp_share: float = 0.18

@export_group("Regions round the wheel")
## About how many metres one region (gardens, town, farms, orchards, pools) goes round, in a wheel 4 km across.
@export_range(200.0, 10000.0, 50.0) var region_length: float = 900.0
## Metres over which one gives way to the next.
@export_range(10.0, 2000.0, 10.0) var region_blend: float = 220.0

@export_group("Side walls")
## How far the land curves up into the walls, and how high the walls are above the top terrace, as shares of the section's size.
@export_range(0.02, 0.5, 0.01) var wall_curve: float = 0.13
@export_range(0.1, 2.0, 0.01) var wall_height: float = 0.45

## What a region is. GARDENS is what is left where the others are 0.
enum Region { GARDENS, TOWN, FARMS, ORCHARDS, POOLS }

const SMALLEST: float = 4000.0 ## Metres across: sizes above are meant for this.

var _regions: PackedInt32Array = PackedInt32Array() # Set by prepare().


## How many times larger things across the land are than in a wheel 4 km across.
func get_section_scale() -> float:
	return maxf(1.0 + log(width / SMALLEST) / log(2.0), 0.5)


## Metres everything across the land is measured by.
func get_section() -> float:
	return section_size * get_section_scale()


## Metres once round the wheel, along the river banks.
func get_length() -> float:
	return PI * width


## Metres from the middle of the river to the foot of the side walls, the same all the way round.
func get_foot() -> float:
	return get_section() * 1.35


## Metres from the middle of the river to the side walls where they stand upright.
func get_half_width() -> float:
	return get_section() * (1.35 + wall_curve)


## Metres up to the top terrace and to the top of the walls.
func get_top_terrace() -> float:
	return get_section() * terrace_rise


func get_rim() -> float:
	return get_section() * (terrace_rise + wall_height)


## Metres from the middle of the river to a wall's face, this many metres up.
func wall_at(up: float) -> float:
	var t: float = clampf(inverse_lerp(get_top_terrace(), get_rim(), up), 0.0, 1.0)
	return get_foot() + get_section() * wall_curve * sqrt(1.0 - (1.0 - t) * (1.0 - t))


## The biggest pieces of land are about a sixteenth of the way round.
func cells_around() -> int:
	return 16


## So that the smallest pieces are about 50 m long at any size, with WayWorld's max_lod at its usual 6. Below 0 in small wheels.
func get_extra_levels() -> int:
	return roundi(log(cell_size() / 50.0) / log(2.0)) - 6


func prepare() -> void:
	towns = false
	farmland = false
	lakes = true
	super()
	var count: int = maxi(roundi(get_length() / (region_length * get_section_scale())), 5)
	_regions.resize(count)
	# You start at a town. All five kinds come by before any of them comes again, and never the same twice in a row, not even where the end meets the start.
	var left: Array[int] = []
	for i: int in count:
		if left.is_empty():
			left = [Region.GARDENS, Region.TOWN, Region.FARMS, Region.ORCHARDS, Region.POOLS]
		var kinds: Array[int] = left.filter(func(kind: int) -> bool: return i == 0 or (kind != _regions[i - 1] and (i < count - 1 or kind != _regions[0])))
		if kinds.is_empty():
			kinds = [Region.GARDENS, Region.FARMS, Region.ORCHARDS, Region.POOLS]
			kinds.erase(_regions[i - 1])
		_regions[i] = kinds[mini(int(random(i, 0, 900) * float(kinds.size())), kinds.size() - 1)] if i > 0 else Region.TOWN as int
		left.erase(_regions[i])


func thread_copy() -> WaySettings:
	var copy: WayWheelSettings = super()
	copy._regions = _regions.duplicate()
	return copy


## How much of each Region there is this many metres round: they add up to 1.
func regions_at(around: float) -> PackedFloat32Array:
	var shares: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	var count: int = _regions.size()
	var size: float = get_length() / float(count)
	var at: float = fposmod(around, get_length()) / size
	var here: int = mini(int(at), count - 1)
	var blend: float = minf(region_blend / size, 1.0)
	var into: float = at - float(here)
	# Half of each blend lies on either side of the border.
	var side: int = -1 if into < 0.5 else 1
	var other: float = 0.5 * smoothstep(blend * 0.5, 0.0, into if side < 0 else 1.0 - into)
	shares[_regions[here]] += 1.0 - other
	shares[_regions[posmod(here + side, count)]] += other
	if gates != null: # Gates stand in gardens.
		var park: float = 1.0 - smoothstep(get_gate_room() * 1.1, get_gate_room() * 2.0, from_gate(around))
		for i: int in shares.size():
			shares[i] *= 1.0 - park
		shares[Region.GARDENS] += park
	return shares


## Slowly changing numbers from -1 to 1 round the wheel, about `every` metres from one to the next, that meet where
## the wheel closes.
func wander(around: float, every: float, shift: float, which: int) -> float:
	var count: int = maxi(roundi(get_length() / every), 4)
	var x: float = fposmod(around / get_length(), 1.0) * float(count) + shift
	var i: int = floori(x)
	var f: float = x - float(i)
	f = f * f * (3.0 - 2.0 * f)
	return lerpf(random(posmod(i, count), which, 901), random(posmod(i + 1, count), which, 901), f) * 2.0 - 1.0


## The same number from 0 to 1 every time for the same three.
func random(a: int, b: int, c: int) -> float:
	var h: int = (a * 374761393 + b * 668265263 + c * 1274126177 + seed * 2246822519) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1103515245) & 0xFFFFFFFF
	h = ((h ^ (h >> 16)) * 1540483477) & 0xFFFFFFFF
	return float((h ^ (h >> 15)) >> 8) / 16777216.0


## Metres round the wheel of a point on it, from 0 up.
func round_at(x: float, y: float) -> float:
	return fposmod(atan2(x, -y), TAU) * radius()


## The land and, past the foot of the walls, their curved face. along = metres across from the middle of the river.
func land_at(x: float, y: float, along: float) -> float:
	return WayWheelProfile.new(self, round_at(x, y)).height_at(along)


# ---------------------------------------------------------------- gates to other worlds

## Two gates stand by the river, or astride it if they are large: one a little way on from the start, and one on the far side of the wheel. The first terrace is
## wide enough there for the ground to be level: see WayWheelProfile.
func gate_home(number: int) -> Vector2:
	return Vector2(clampf(get_length() * 0.06, 1000.0, 4000.0) + float(posmod(number, 2)) * get_length() * 0.5, get_gate_across())


func gate_near(around: float, _along: float) -> int:
	return 0 if absf(angle_difference(around / radius(), gate_home(0).x / radius())) < PI * 0.5 else 1


func gate_count() -> int:
	return 2


func gate_at_home(number: int) -> WayTown:
	var gate: WayTown = WayTown.new()
	gate.is_gate = true
	gate.radius = get_gate_room()
	gate.around = gate_home(number).x
	gate.along = get_gate_across()
	return gate


## It has to fit between the walls, and under the roof.
func fit_gate(opening: float) -> float:
	return minf(opening, get_section() * 1.1)


## The gates make their own room: there are no sites here, and no levelling as in the other worlds.
func has_towns() -> bool:
	return false


## Metres round the wheel from a gate that are kept clear for it. Only with gates.
func get_gate_room() -> float:
	return maxf(_get_gate_half(), 60.0)


## Metres from the middle of the river to the middle of a gate. 0 = astride it, on a plinth that reaches well over both banks. Only with gates.
func get_gate_across() -> float:
	var bank: float = river_half_width * get_section_scale() + WayWheelProfile.BANK
	return 0.0 if _get_gate_half() > bank * 1.5 else bank + WayWheelPlan.PATH + _get_gate_half()


## Metres from the middle of the river that the first terrace of a side (0 = towards -Z, 1 = towards +Z) has to reach for a gate. Only with gates.
func get_gate_reach(side: int) -> float:
	return _get_gate_half() + get_gate_across() if side == 1 or get_gate_across() == 0.0 else 0.0


func _get_gate_half() -> float:
	return gates.opening * 0.5 * WayGatePlan.ROOM


## Metres round the wheel to the nearest gate. Only with gates.
func from_gate(around: float) -> float:
	return absf(angle_difference(around / radius(), gate_home(gate_near(around, 0.0)).x / radius())) * radius()
