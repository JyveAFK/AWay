class_name WayRingSettings
extends WaySettings
## The size of a Ringworld and the recipe for its land: a tube so wide and so short that it is a ring. `width` is
## metres across the ring. Everything else about the land is as in WaySettings, apart from wanted_cell_size, which is not used:
## the biggest cells are made to fit between the edges of the land.

## Metres from one edge of the land to the other, about: whole cells have to fit both ways.
@export_range(5000.0, 400000.0, 1000.0) var land_width: float = 50000.0

@export_group("Foot of the walls")
## A rocky ridge runs along both edges of the land, with a level walkway on top of it against the wall. This is how
## many metres wide the walkway is, from the wall. The ground's smallest squares are about 2 m.
@export_range(10.0, 500.0, 1.0) var walkway_width: float = 45.0
## Metres from the ground's lowest level up to the walkway. It is the same all the way round the ring.
@export_range(0.0, 1000.0, 1.0) var walkway_height: float = 120.0
## Metres from the wall to the foot of the ridge, walkway included. 0 = neither ridge nor walkway.
@export_range(0.0, 5000.0, 10.0) var ridge_width: float = 520.0
## How many metres high the crags on the ridge are, about. 0 = a smooth bank.
@export_range(0.0, 500.0, 1.0) var ridge_crags: float = 110.0
## Metres from the foot of the ridge over which the fields give way to rough ground, and hills come down to the ridge.
@export_range(0.0, 10000.0, 50.0) var rough_width: float = 1600.0

const _BIGGEST_CELL: float = 26000.0
const _PAIR: float = 9000.0 # Metres from the first gate of a pair to the second.

var _half: float = 0.0 # half_width(), kept by prepare() as every point of the land needs it.
var _crags: FastNoiseLite = FastNoiseLite.new()


## The big cells there are from the middle of the land to one edge.
func cells_to_edge() -> int:
	return maxi(1, ceili(land_width * 0.5 / _BIGGEST_CELL))


## Metres from the middle of the land to its edges.
func half_width() -> float:
	return cell_size() * float(cells_to_edge())


func cells_around() -> int:
	return maxi(8, roundi(PI * width * float(cells_to_edge()) * 2.0 / land_width))


func get_extra_levels() -> int:
	return maxi(roundi(log(cell_size() / 8000.0) / log(2.0)), 0)


## No town whose levelled ground would reach past the edges of the land.
func _find_town(site: Vector2i) -> WayTown:
	var town: WayTown = super(site)
	return town if town != null and absf(town.along) + town.radius * WayTown.LEVEL_END < half_width() else null


func around_start(around: float) -> Vector2:
	var fields: WayFields = WayFields.new(self)
	var column: float = floorf(around / fields.column_width)
	return Vector2(column * fields.column_width, column)


func prepare() -> void:
	super()
	_half = half_width()
	_setup(_crags, 8, 1.0 / 260.0, 4, FastNoiseLite.FRACTAL_RIDGED)


## Whether there is a ridge with a walkway along the walls.
func has_ridge() -> bool:
	return ridge_width > 0.0


## Metres from the nearest edge of the land. After prepare().
func from_edge(along: float) -> float:
	return _half - absf(along)


## The land, with the ridge and the walkway along its edges.
func land_at(x: float, y: float, along: float) -> float:
	var h: float = super(x, y, along)
	var off: float = from_edge(along)
	if not has_ridge() or off >= ridge_width + rough_width:
		return h
	# Hills come down towards the ridge, softly, so that it stands out all the way round.
	var low: float = maxf(walkway_height * 0.6, 10.0)
	if h > 0.0:
		h = lerpf(h, low * (1.0 - exp(-h / low)), smoothstep(ridge_width + rough_width, ridge_width, off))
	var down: float = clampf((off - walkway_width) / maxf(ridge_width - walkway_width, 1.0), 0.0, 1.0) # 0 = on the walkway, 1 = at the foot.
	if down >= 1.0:
		return h
	# A short steep drop off the walkway, then the bank.
	h = lerpf(walkway_height, h, 0.12 * smoothstep(0.0, 0.05, down) + 0.88 * smoothstep(0.0, 1.0, down))
	if ridge_crags > 0.0 and down > 0.0:
		h += ridge_crags * (_crags.get_noise_3d(x, y, along) * 0.5 + 0.1) * smoothstep(0.0, 0.3, down) * smoothstep(1.0, 0.5, down)
	return h


## Nobody farms or builds towns near the ridge.
func settled_at(x: float, y: float, along: float) -> float:
	var settled: float = super(x, y, along)
	if not has_ridge():
		return settled
	return settled * smoothstep(ridge_width, ridge_width + maxf(rough_width, 1.0), from_edge(along))


## No trees on the walkway, and few near it.
func plant_share(along: float) -> float:
	if not has_ridge():
		return 1.0
	return smoothstep(walkway_width + 10.0, maxf(ridge_width, walkway_width + 20.0), from_edge(along))


## The gates stand along the middle of the land, all the way round, in pairs: one to each of the other worlds, not far from each other.
func gate_home(number: int) -> Vector2:
	number = posmod(number, gate_count())
	return Vector2(WayGatePlan.FIRST + float(number >> 1) * _pair_length() + float(number & 1) * _PAIR, 0.0)


func gate_near(around: float, _along: float) -> int:
	var best: int = 0
	var least: float = INF
	for second: int in 2:
		var number: int = posmod(roundi((around - gate_home(second).x) / _pair_length()) * 2 + second, gate_count())
		var off: float = absf(angle_difference(around / radius(), gate_home(number).x / radius()))
		if off < least:
			least = off
			best = number
	return best


## A ring is so long that the pairs are further apart than the gates in the Way.
func gate_count() -> int:
	return maxi(roundi(PI * width / (gates.spacing * 4.0)), 1) * 2


func _pair_length() -> float:
	return PI * width / float(gate_count()) * 2.0
