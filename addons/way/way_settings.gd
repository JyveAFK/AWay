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
##  3. height_limit squeezes the tallest hills, so a narrow tube never fills up.

@export var seed: int = 1
## Metres across the tube, from ground to ground.
@export_range(500.0, 50000.0, 100.0, "or_greater") var width: float = 10000.0
## About how many metres the biggest (most distant) cells should be. The real size is worked out
## so that a whole number of them, at least 4, fits around the tube.
@export_range(500.0, 16000.0) var wanted_cell_size: float = 8000.0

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

@export_group("Climate")
## Metres across one wet or dry region. Dry = bare and sandy, wet = grass and forest.
@export var moisture_scale: float = 8000.0
## Forest thins out around this height.
@export var tree_line: float = 480.0

const _LUT: int = 256

var _biome: FastNoiseLite = FastNoiseLite.new()
var _detail: FastNoiseLite = FastNoiseLite.new()
var _ridge: FastNoiseLite = FastNoiseLite.new()
var _moist: FastNoiseLite = FastNoiseLite.new()
var _height_lut: PackedFloat32Array = PackedFloat32Array()
var _rough_lut: PackedFloat32Array = PackedFloat32Array()


## Distance from the centre line to the ground (before hills).
func radius() -> float:
	return width * 0.5


## How many of the biggest cells fit around the tube.
func cells_around() -> int:
	return maxi(4, roundi(PI * width / wanted_cell_size))


## Size in metres of the biggest cell, around and along.
func cell_size() -> float:
	return PI * width / float(cells_around())


## Fills in any missing curves with sensible defaults.
func ensure_defaults() -> void:
	if height_curve == null:
		height_curve = _curve([[0.0, 0.0], [0.35, 0.05], [0.5, 0.14], [0.7, 0.6], [1.0, 1.0]])
	if roughness_curve == null:
		roughness_curve = _curve([[0.0, 0.05], [0.35, 0.12], [0.5, 0.4], [0.65, 0.9], [1.0, 1.0]])


static func _curve(points: Array) -> Curve:
	var c: Curve = Curve.new()
	for p: Array in points:
		c.add_point(Vector2(p[0], p[1]))
	return c


## Call once on the main thread before any height queries. Bakes the curves into plain arrays
## so worker threads can read them safely.
func prepare() -> void:
	ensure_defaults()
	_setup(_biome, 0, 1.0 / biome_scale, 4, FastNoiseLite.FRACTAL_FBM)
	_setup(_detail, 1, 1.0 / detail_scale, detail_octaves, FastNoiseLite.FRACTAL_FBM)
	_setup(_ridge, 2, 1.0 / (detail_scale * 1.7), maxi(detail_octaves - 1, 1), FastNoiseLite.FRACTAL_RIDGED)
	_setup(_moist, 3, 1.0 / moisture_scale, 6, FastNoiseLite.FRACTAL_FBM)
	_height_lut = _bake(height_curve)
	_rough_lut = _bake(roughness_curve)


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
		copy.set(property.name, value)
	return copy


func _setup(n: FastNoiseLite, offset: int, frequency: float, octaves: int, fractal: int) -> void:
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed * 31 + offset * 1013
	n.frequency = frequency
	n.fractal_type = fractal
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


## The same, from a point on the tube wall (WayFrame.point() at radius()). This is the land recipe:
## override it in a subclass for your own. Safe on any thread after prepare(). Never use a hard
## `if` on height in here: it leaves a cliff along that contour. Fade instead.
func height_at(x: float, y: float, along: float) -> float:
	var b: float = _biome.get_noise_3d(x, y, along) * 0.9 + 0.5
	var rough: float = _lut(_rough_lut, b)
	var d: float = _detail.get_noise_3d(x, y, along)
	var r: float = _ridge.get_noise_3d(x, y, along) * 0.5 + 0.5
	var h: float = _lut(_height_lut, b) * max_height + rough * detail_height * (d * 0.4 + ridge_amount * r * r) + d * 10.0
	# Squeeze smoothly towards the limit from half of it upwards.
	var limit: float = height_limit * radius()
	var over: float = h - limit * 0.5
	if over > 0.0:
		h = limit * 0.5 + over / (1.0 + over / (limit * 0.5))
	return h


## 0 = dry, 1 = wet (forest above about 0.46), at a point on the tube wall. Safe on any thread
## after prepare().
func moisture_at(x: float, y: float, along: float) -> float:
	return clampf(_moist.get_noise_3d(x, y, along) * 0.9 + 0.5, 0.0, 1.0)


## Forest cover from 0 to 1. Only colours the ground so far; forests should be placed with it too.
func forest_cover(moist: float, h: float, steep: float) -> float:
	return smoothstep(0.46, 0.6, moist) * smoothstep(tree_line * 1.2, tree_line * 0.8, h) * smoothstep(0.74, 0.88, steep)
