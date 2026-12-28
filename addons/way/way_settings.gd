class_name WaySettings
extends Resource
## The size of the tube and the recipe for its land.
##
## Every height comes from 3D noise read on the tube's surface, so the land meets itself all the
## way round with no join, and any spot can be worked out on its own, in any order, on any thread.
##
## Layers:
##  1. Biome noise (very large) -> height_curve gives the base land height, roughness_curve says how hilly.
##  2. Detail noise (smaller, fractal) adds hills and ridges on top.
##  3. Settled land (farms and towns) smooths the hills out.
##  4. Lake noise sinks low ground below water_level. Dunes rise in hot, dry places.
##  5. height_limit squeezes the tallest hills, so a narrow tube never fills up.
##  6. Each town stands on ground levelled for it.
##
## Biomes come from three slow noises that vary both along and around the tube: wet or dry
## (moisture_at()), cold or hot (temperature_at()) and wild or settled (settled_at()).

@warning_ignore("shadowed_global_identifier") @export var seed: int = 1
## Metres across the tube, from ground to ground.
@export_range(500.0, 50000.0, 100.0, "or_greater") var width: float = 10000.0
## About how many metres the biggest (most distant) cells should be in a tube 10 km across. The real size
## is worked out so that a whole number of them, at least 4, fits around the tube. In much wider tubes
## they are 2, 4 or 8 times bigger and split that many more times (get_extra_levels()), so that seeing further
## does not take many more cells. The smallest ones stay the same size.
@export_range(500.0, 16000.0) var wanted_cell_size: float = 8000.0

@export_group("Size of regions")
## How many times bigger everything large is: plains and ranges of hills, lakes, wet and dry, cold and hot, and
## settled regions. It multiplies biome_scale, lake_scale, moisture_scale, temperature_scale and settled_scale.
## Hills keep their size and height.
@export_range(0.1, 10.0, 0.05, "or_greater") var land_scale: float = 1.0
## How much bigger they get by themselves in tubes wider than 10 km, on top of land_scale. 0 = not at all,
## 1 = as much as the width. At 0.5 they are 1.7, 2.2 and 3 times bigger at 30, 50 and 90 km.
@export_range(0.0, 1.0, 0.01) var land_scaling: float = 0.5

@export_group("Biome noise (large)")
## Metres across one biome feature (plain, range of hills).
@export var biome_scale: float = 9000.0
## Biome noise (0 to 1) -> base land height as a fraction of max_height.
@export var height_curve: Curve
## Biome noise (0 to 1) -> how strong the detail noise is there (0 flat, 1 full hills).
@export var roughness_curve: Curve
@export var max_height: float = 260.0

@export_group("Detail noise")
## Metres across one hill.
@export var detail_scale: float = 2600.0
## Height in metres the detail noise can add where roughness is 1.
@export var detail_height: float = 700.0
@export_range(1, 8) var detail_octaves: int = 6
## 0 = rolling hills, 1 = sharp ridges.
@export_range(0.0, 1.0) var ridge_amount: float = 0.7
## Tallest the land can get, as a share of the distance from ground to centre line.
@export_range(0.01, 0.6) var height_limit: float = 0.16

@export_group("Lakes")
## OFF = no lakes dug and no water drawn.
@export var lakes: bool = true
## Metres from the tube wall up to the water. It is the same all the way round, so raising it floods
## the low ground everywhere.
@export_range(-100.0, 1000.0, 0.5) var water_level: float = 10.0
## Metres across one lake.
@export var lake_scale: float = 4200.0
## Lake noise (0 to 1) -> how far the ground sinks (0 none, 1 fully below water). Edit to set how
## common lakes are and how steep the shores.
@export var lake_curve: Curve
@export var lake_depth: float = 22.0
## Lakes are only dug in ground that starts out lower than this.
@export var lake_max_altitude: float = 130.0

@export_group("Climate")
## Metres across one wet or dry region. Dry = bare and sandy, wet = grass and forest.
@export var moisture_scale: float = 8000.0
## Metres across one cold or hot region. Cold = conifers, and snow if it is on; hot = desert or palms.
@export var temperature_scale: float = 15000.0
## Snow in the cold and on high ground. OFF = cool grass in the cold, and bare rock above the tree line.
@export var snow: bool = false
## Forest thins out around this height.
@export var tree_line: float = 480.0
## Sand dunes in hot, dry places: height and length in metres. 0 = none.
@export var dune_height: float = 24.0
@export var dune_scale: float = 420.0

@export_group("Forest")
## Share of the land that is forest, roughly: 0 = none, 1 = everywhere trees can grow. The wettest land
## fills first. Farms, towns, water, steep and high ground still keep clear of it. For how close
## together the trees stand, see tree_grid on WayTrees.
@export_range(0.0, 1.0) var forest_amount: float = 0.45

@export_group("Farmland")
@export var farmland: bool = true
## Metres across one settled region (farms and towns) or wild one.
@export var settled_scale: float = 6500.0
## Share of the land that is settled, roughly. Farms still keep off water, sand, snow and steep ground.
@export_range(0.0, 1.0) var settled_share: float = 0.5
## How much the hills are smoothed out in settled land.
@export_range(0.0, 1.0) var settled_smoothing: float = 0.8
## About how wide a field is, in metres around the tube. A whole number of them fits.
@export_range(30.0, 1000.0) var field_width: float = 190.0
## Shortest and longest field, in metres along the Way.
@export var field_length: Vector2 = Vector2(230.0, 500.0)

@export_group("Towns")
@export var towns: bool = true
## About how far apart town sites are, in metres. A whole number of them fits around the tube.
@export_range(1500.0, 20000.0) var town_spacing: float = 3500.0
## Share of the sites used, where the land suits a town.
@export_range(0.0, 1.0) var town_chance: float = 0.85
## Share of the towns that are ringed villages: plinths in rings round a square, with the ground in the gaps between them.
@export_range(0.0, 1.0) var village_share: float = 0.5
## Fewest and most rings of plinths in a village.
@export var village_rings: Vector2i = Vector2i(1, 3)
## Metres of ground between the plinths.
@export_range(3.0, 12.0) var village_gap: float = 6.0
## Metres from the ground to the top of the plinths.
@export_range(0.3, 2.0) var plinth_height: float = 1.0
## Smallest and largest of the other towns, in metres from the middle to the edge.
@export var town_radius: Vector2 = Vector2(150.0, 320.0)
## Metres from one street to the next, both ways.
@export var town_block: Vector2 = Vector2(66.0, 46.0)
@export var street_width: float = 7.0

## The land goes on behind the start as well. WayWorld sets it, from its end_cap.
var endless: bool = false
## Where the gates to other worlds stand. WayWorld sets it, from a WayGates node under it. Null = there are none.
var gates: WayGatePlan

const USUAL_WIDTH: float = 10000.0 ## Metres across: distances on other nodes are meant for this.
const _LUT: int = 256
const _TOWN_START: float = 1800.0 # No town nearer the end cap than this.

var _biome: FastNoiseLite = FastNoiseLite.new()
var _detail: FastNoiseLite = FastNoiseLite.new()
var _ridge: FastNoiseLite = FastNoiseLite.new()
var _moist: FastNoiseLite = FastNoiseLite.new()
var _warmth: FastNoiseLite = FastNoiseLite.new()
var _settled: FastNoiseLite = FastNoiseLite.new()
var _lake: FastNoiseLite = FastNoiseLite.new()
var _dune: FastNoiseLite = FastNoiseLite.new()
var _height_lut: PackedFloat32Array = PackedFloat32Array()
var _rough_lut: PackedFloat32Array = PackedFloat32Array()
var _lake_lut: PackedFloat32Array = PackedFloat32Array()
var _forest_from: float = 0.46 # Moisture where forest begins, and where it is full. Set by prepare().
var _forest_full: float = 0.6
var _townless: bool = false # Set by keep_towns_near().
var _towns: Dictionary = {} # Vector2i(around, along) of each site looked at -> WayTown or null.


## Distance from the centre line to the ground (before hills).
func radius() -> float:
	return width * 0.5


## How many times bigger than their own settings the large regions are (see land_scale).
func get_land_scale() -> float:
	return maxf(land_scale, 0.01) * pow(maxf(width / USUAL_WIDTH, 1.0), land_scaling)


## The number of a cell, town site or the like along the Way, kept from going back past the start if there is
## nothing behind it.
func first_along(number: int) -> int:
	return number if endless else maxi(number, 0)


## How many of the biggest cells fit around the tube.
func cells_around() -> int:
	return maxi(4, roundi(PI * width / wanted_cell_size / float(1 << get_extra_levels())))


## How many times more than usual the biggest cells split, because the tube is wide. Only where a whole
## number of the bigger cells fits round it without changing the size of the smallest by more than 5%.
func get_extra_levels() -> int:
	var count: float = PI * width / wanted_cell_size
	for extra: int in range(roundi(log(maxf(width / USUAL_WIDTH, 1.0)) / log(2.0)), 0, -1):
		var bigger: float = count / float(1 << extra)
		if roundf(bigger) >= 4.0 and absf(roundf(bigger) / bigger - 1.0) < 0.05:
			return extra
	return 0


## Size in metres of the biggest cell, around and along.
func cell_size() -> float:
	return PI * width / float(cells_around())


## Where a cell starting this many metres around counts its metres around from, and which field column that is. The
## start of the tube, unless it is so wide that the numbers get too coarse for the ground's shader (WayRingSettings).
func around_start(_around: float) -> Vector2:
	return Vector2.ZERO


## Fills in any missing curves with sensible defaults.
func ensure_defaults() -> void:
	if height_curve == null:
		height_curve = _curve([[0.0, 0.0], [0.35, 0.05], [0.5, 0.14], [0.7, 0.6], [1.0, 1.0]])
	if roughness_curve == null:
		roughness_curve = _curve([[0.0, 0.05], [0.35, 0.12], [0.5, 0.4], [0.65, 0.9], [1.0, 1.0]])
	if lake_curve == null:
		lake_curve = _curve([[0.0, 0.0], [0.52, 0.0], [0.7, 1.0], [1.0, 1.0]])


static func _curve(points: Array) -> Curve:
	var c: Curve = Curve.new()
	for p: Array in points:
		c.add_point(Vector2(p[0], p[1]))
	return c


## Call once on the main thread before any height queries. Bakes the curves into plain arrays
## so worker threads can read them safely.
func prepare() -> void:
	ensure_defaults()
	var larger: float = get_land_scale()
	_setup(_biome, 0, 1.0 / (biome_scale * larger), 4, FastNoiseLite.FRACTAL_FBM)
	_setup(_detail, 1, 1.0 / detail_scale, detail_octaves, FastNoiseLite.FRACTAL_FBM)
	_setup(_ridge, 2, 1.0 / (detail_scale * 1.7), maxi(detail_octaves - 1, 1), FastNoiseLite.FRACTAL_RIDGED)
	_setup(_moist, 3, 1.0 / (moisture_scale * larger), 6, FastNoiseLite.FRACTAL_FBM)
	_setup(_warmth, 4, 1.0 / (temperature_scale * larger), 2, FastNoiseLite.FRACTAL_FBM)
	_setup(_settled, 5, 1.0 / (settled_scale * larger), 4, FastNoiseLite.FRACTAL_FBM)
	_setup(_lake, 6, 1.0 / (lake_scale * larger), 3, FastNoiseLite.FRACTAL_FBM)
	_setup(_dune, 7, 1.0 / dune_scale, 2, FastNoiseLite.FRACTAL_RIDGED)
	_height_lut = _bake(height_curve)
	_rough_lut = _bake(roughness_curve)
	_lake_lut = _bake(lake_curve)
	# Turns the share into a moisture, from how moisture_at() is spread: 0.45 begins at 0.46.
	var share: float = clampf(forest_amount, 0.0001, 0.9999)
	var middle: float = 0.5 + 0.1495 * log((1.0 - share) / share)
	_forest_from = middle - 0.07
	_forest_full = middle + 0.07
	_towns = {}


## A copy for one thread to use alone: threads sharing one settings object queue up to change
## its user count on every script call, which is much slower. Copies a subclass's variables too.
func thread_copy() -> WaySettings:
	var copy: WaySettings = get_script().new()
	for property: Dictionary in get_property_list():
		if not (property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var value: Variant = get(property.name)
		if value is FastNoiseLite or value is PackedFloat32Array:
			value = value.duplicate()
		elif value is Dictionary:
			value = {} # Each thread finds the towns it needs for itself.
		copy.set(property.name, value)
	return copy


func _setup(n: FastNoiseLite, offset: int, frequency: float, octaves: int, fractal: int) -> void:
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed * 31 + offset * 1013
	n.frequency = frequency
	n.fractal_type = fractal as FastNoiseLite.FractalType
	n.fractal_octaves = octaves


func _bake(c: Curve) -> PackedFloat32Array:
	var a: PackedFloat32Array = PackedFloat32Array()
	a.resize(_LUT)
	for i: int in _LUT:
		a[i] = c.sample(float(i) / float(_LUT - 1))
	return a


static func _lut(a: PackedFloat32Array, t: float) -> float:
	var f: float = clampf(t, 0.0, 1.0) * float(_LUT - 1)
	var i: int = int(f)
	if i >= _LUT - 1:
		return a[_LUT - 1]
	return lerpf(a[i], a[i + 1], f - float(i))


## Ground height in metres above the tube wall, at an angle around and a distance along.
func height(angle: float, along: float) -> float:
	var r: float = radius()
	return height_at(sin(angle) * r, -cos(angle) * r, along)


## The same, from a point on the tube wall (WayFrame.point() at radius()): the land, levelled
## where a town stands. Safe on any thread after prepare(), as long as no other thread is using
## this same object: give each thread its own thread_copy().
func height_at(x: float, y: float, along: float) -> float:
	var h: float = land_at(x, y, along)
	if has_towns():
		var around: float = around_of(x, y)
		var town: WayTown = town_near(around, along)
		if town != null:
			h = lerpf(h, town.height, town.levelling(around, along))
	return h


## The land recipe: override it in a subclass for your own. Never use a hard `if` on height in
## here: it leaves a cliff along that contour. Fade instead.
func land_at(x: float, y: float, along: float) -> float:
	var b: float = _biome.get_noise_3d(x, y, along) * 0.9 + 0.5
	var rough: float = _lut(_rough_lut, b)
	if farmland or towns:
		rough *= 1.0 - settled_smoothing * smoothstep(0.42, 0.58, settled_at(x, y, along))
	var d: float = _detail.get_noise_3d(x, y, along)
	var r: float = _ridge.get_noise_3d(x, y, along) * 0.5 + 0.5
	var base: float = _lut(_height_lut, b) * max_height
	var h: float = base + rough * detail_height * (d * 0.4 + ridge_amount * r * r) + d * 10.0
	if lakes and h < lake_max_altitude * 2.0:
		var sink: float = _lut(_lake_lut, _lake.get_noise_3d(x, y, along) * 0.9 + 0.5)
		if sink > 0.0:
			sink *= smoothstep(lake_max_altitude * 2.0, lake_max_altitude * 0.6, h)
			sink = sink * sink * (3.0 - 2.0 * sink) # Ease in and out for gentle shores.
			h = lerpf(h, minf(h, water_level - lake_depth), sink)
	if dune_height > 0.0:
		var hot: float = smoothstep(0.52, 0.62, temperature_at(x, y, along))
		if hot > 0.0:
			var dry: float = hot * smoothstep(0.38, 0.28, moisture_at(x, y, along))
			if dry > 0.0:
				var shore: float = smoothstep(water_level + 2.0, water_level + 30.0, h) if lakes else 1.0
				h += dry * shore * dune_height * (_dune.get_noise_3d(x, y, along * 0.5) * 0.5 + 0.5)
	# Squeeze smoothly towards the limit from half of it upwards.
	var limit: float = height_limit * radius()
	var over: float = h - limit * 0.5
	if over > 0.0:
		h = limit * 0.5 + over / (1.0 + over / (limit * 0.5))
	return h


# ---------------------------------------------------------------- biomes

## 0 = dry, 1 = wet (forest_amount sets where forest begins), at a point on the tube wall. This and the two below
## are safe on any thread after prepare().
func moisture_at(x: float, y: float, along: float) -> float:
	return clampf(_moist.get_noise_3d(x, y, along) * 0.9 + 0.5, 0.0, 1.0)


## 0 = cold (snow below about 0.3, if it is on), 1 = hot (desert or palms above about 0.62). Before height is
## counted: high ground is colder (see way_ground.gdshader and WayTreePlacer).
func temperature_at(x: float, y: float, along: float) -> float:
	return clampf(_warmth.get_noise_3d(x, y, along) + 0.55, 0.0, 1.0)


## 0 = wild, 1 = settled: farms and towns from about 0.5.
func settled_at(x: float, y: float, along: float) -> float:
	return clampf(_settled.get_noise_3d(x, y, along) * 0.9 + settled_share + 0.05, 0.0, 1.0)


## Height above the water, or above the tube wall with lakes off.
func above_water(h: float) -> float:
	return h - water_level if lakes else h + 100.0


## Forest cover from 0 to 1. Colours the ground and places the trees.
func forest_cover(moist: float, h: float, steep: float) -> float:
	return forest_wetness(moist) * tree_room(h) * smoothstep(0.74, 0.88, steep)


## How much may grow at this distance along, from 0 to 1, whatever the land is like. The Ringworld keeps its walkway clear.
func plant_share(_along: float) -> float:
	return 1.0


## How much of the land this wet is forest, from 0 to 1, before height and slope are counted.
func forest_wetness(moist: float) -> float:
	return smoothstep(_forest_from, _forest_full, moist)


## Whether trees can grow at this height, from 0 (in the water or above the tree line) to 1.
func tree_room(h: float) -> float:
	return smoothstep(1.0, 5.0, above_water(h)) * smoothstep(tree_line * 1.2, tree_line * 0.8, h)


## Farmland from 0 to 1 (fields show from about 0.5): settled, neither too hot nor too cold, off the
## shore and the steep ground.
func farm_cover(settled: float, moist: float, warm: float, h: float, steep: float) -> float:
	if not farmland:
		return 0.0
	return smoothstep(0.46, 0.56, settled) * smoothstep(0.27, 0.35, moist) \
			* smoothstep(0.3, 0.36, warm) * smoothstep(0.78, 0.7, warm) \
			* smoothstep(2.0, 6.0, above_water(h)) * smoothstep(320.0, 220.0, h) * smoothstep(0.93, 0.975, steep)


# ---------------------------------------------------------------- towns

## Metres around the tube of a point on its wall, from 0 at the bottom.
func around_of(x: float, y: float) -> float:
	return fposmod(atan2(x, -y), TAU) * radius()


## The point on the tube wall this many metres around.
func wall_point(around: float) -> Vector2:
	var angle: float = around / radius()
	return Vector2(sin(angle), -cos(angle)) * radius()


## How many town sites fit around the tube.
func town_sites_around() -> int:
	return maxi(1, roundi(PI * width / town_spacing))


## Metres from one town site to the next, both ways.
func town_site_size() -> float:
	return PI * width / float(town_sites_around())


## The town whose site this place is in, or null.
func town_near(around: float, along: float) -> WayTown:
	var size: float = town_site_size()
	return town_on(Vector2i(posmod(floori(around / size), town_sites_around()), floori(along / size)))


## For a thread_copy() that only looks at one patch of land (metres around and along): if no town
## reaches it, stops looking for them at every point, which is a good part of the cost of the land.
func keep_towns_near(patch: Rect2) -> void:
	_townless = true
	for site: Vector2i in town_sites_in(patch):
		if town_on(site) != null:
			_townless = false


## The sites a patch of land touches (metres around and along), as town_on() wants them.
func town_sites_in(patch: Rect2) -> Array[Vector2i]:
	var size: float = town_site_size()
	var sites: Array[Vector2i] = []
	for l: int in range(floori(patch.position.y / size), floori(patch.end.y / size) + 1):
		for a: int in range(floori(patch.position.x / size), floori(patch.end.x / size) + 1):
			sites.append(Vector2i(posmod(a, town_sites_around()), l))
	return sites


## False where there is no town, or gate, to look for.
func has_towns() -> bool:
	return (towns or gates != null) and not _townless


## The town on a site (numbers around and along), or null if there is none. A gate takes the place of a town: see WayTown.is_gate.
func town_on(site: Vector2i) -> WayTown:
	var found: Variant = _towns.get(site, false)
	if found is bool:
		if _towns.size() > 4000:
			_towns.clear() # A very long flight: start again rather than grow for ever.
		found = gates.on_site(site, self) if gates != null else null
		if found == null:
			found = _find_town(site)
		_towns[site] = found
	return found


func _find_town(site: Vector2i) -> WayTown:
	if not towns or site.y < first_along(site.y) or WayHash.unit(site.x, site.y, seed + 40) >= town_chance:
		return null
	var size: float = town_site_size()
	var town: WayTown = WayTown.new()
	town.site = site
	town.around = (float(site.x) + 0.35 + 0.3 * WayHash.unit(site.x, site.y, seed + 41)) * size
	town.along = (float(site.y) + 0.35 + 0.3 * WayHash.unit(site.x, site.y, seed + 42)) * size
	# Room for the levelled edge inside the site, so neighbouring sites never meet.
	var most: float = size * 0.33 / WayTown.LEVEL_END
	town.radius = minf(lerpf(town_radius.x, town_radius.y, WayHash.unit(site.x, site.y, seed + 43)), most)
	town.turn = WayHash.unit(site.x, site.y, seed + 44) * PI
	if WayHash.unit(site.x, site.y, seed + 45) < village_share:
		var fewest: int = maxi(village_rings.x, 1)
		town.rings = fewest + int(WayHash.unit(site.x, site.y, seed + 46) * float(maxi(village_rings.y - fewest, 0) + 1))
		while town.rings > 1 and WayVillagePlan.radius_for(town.rings, village_gap, plinth_height) > most:
			town.rings -= 1
		town.radius = WayVillagePlan.radius_for(town.rings, village_gap, plinth_height)
	if not endless and town.along < _TOWN_START + town.radius * WayTown.LEVEL_END:
		return null
	# The land has to suit: settled, not too hot, cold, steep or wet, over the whole town.
	var middle: Vector2 = wall_point(town.around)
	var warm: float = temperature_at(middle.x, middle.y, town.along)
	if settled_at(middle.x, middle.y, town.along) < 0.48 or warm < 0.28 or warm > 0.78:
		return null
	var low: float = INF
	var high: float = -INF
	var total: float = 0.0
	for k: int in 9:
		var out: Vector2 = Vector2.from_angle(TAU * float(k) / 8.0) * town.radius * (1.0 if k < 8 else 0.0)
		var p: Vector2 = wall_point(town.around + out.x)
		var h: float = land_at(p.x, p.y, town.along + out.y)
		low = minf(low, h)
		high = maxf(high, h)
		total += h / 9.0
	if above_water(low) < 1.0 or high - low > town.radius * 0.25 or high > tree_line:
		return null
	town.height = maxf(total, water_level + 4.0) if lakes else total
	return town


# ---------------------------------------------------------------- gates to other worlds

## About where a gate should stand, in metres around and along. WayGatePlan finds level, dry ground near there. Gates are
## numbered from 0 near the start.
func gate_home(number: int) -> Vector2:
	return Vector2(0.0, WayGatePlan.FIRST + float(number) * gates.spacing)


## The number of the gate whose home is nearest to a place, and the most there are (0 = no end to them).
func gate_near(_around: float, along: float) -> int:
	return first_along(roundi((along - WayGatePlan.FIRST) / gates.spacing))


func gate_count() -> int:
	return 0


## A gate whose place is fixed, and which needs no search. Null = look for level ground near its home.
func gate_at_home(_number: int) -> WayTown:
	return null


## The widest opening, in metres, up to the one asked for, that there is room for.
func fit_gate(opening: float) -> float:
	return opening
