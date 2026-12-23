class_name WayCloudBaker
extends RefCounted
## Fills a WayCloudData: heaps up puffs of cloud, measures the distance to the nearest cloud
## everywhere, and makes the noise. Takes some seconds; run it with tools/bake_clouds.gd.
## From WebSDFCloud's WebCloudBaker.

const _FAR: float = 1.0e20
const _MAP: int = 128 # Pixels along each side of the map of where clouds gather.

var _data: WayCloudData
var _density: PackedFloat32Array = PackedFloat32Array()
var _gather: PackedFloat32Array = PackedFloat32Array() # 0 to 1, spread evenly.


func bake(data: WayCloudData) -> void:
	_data = data
	_density.resize(data.voxels.x * data.voxels.y * data.voxels.z)
	_density.fill(0.0)
	_make_gather()
	_add_clouds()
	for i: int in _density.size():
		_density[i] = minf(_density[i] * 1.6, 1.0)
	_store_shape(_measure())
	_store_map()
	data.billow_bytes = _make_noise(data.seed + 7, 4.0, 3)
	data.wisp_bytes = _make_noise(data.seed + 13, 8.0, 2)


## Noise that says where clouds gather, turned into ranks: a value of 0.7 means that 70% of the
## block has less. So an amount of 0.3 keeps clouds on about 30% of it.
func _make_gather() -> void:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = _data.seed
	noise.frequency = 0.028
	noise.fractal_octaves = 3
	var image: Image = noise.get_seamless_image(_MAP, _MAP)
	image.convert(Image.FORMAT_RF)
	var values: PackedFloat32Array = image.get_data().to_float32_array()
	var order: Array = range(values.size())
	order.sort_custom(func(a: int, b: int) -> bool: return values[a] < values[b])
	_gather.resize(values.size())
	for rank: int in order.size():
		_gather[order[rank]] = float(rank) / float(order.size() - 1)


func _gather_at(across: float, along: float) -> float:
	return _gather[posmod(floori(along * _MAP), _MAP) * _MAP + posmod(floori(across * _MAP), _MAP)]


func _add_clouds() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _data.seed
	for i: int in _data.big_clouds + _data.small_clouds:
		var at: Vector2 = Vector2.ZERO
		for attempt: int in 24:
			at = Vector2(rng.randf(), rng.randf())
			if rng.randf() < _gather_at(at.x, at.y):
				break
		at *= _data.tile_size
		var base: float = _data.voxel_size().y + rng.randf() * _data.base_variation
		if i >= _data.big_clouds:
			var small: float = rng.randf_range(_data.small_radius.x, _data.small_radius.y)
			for k: int in rng.randi_range(1, 3):
				var puff: float = small * rng.randf_range(0.6, 1.0)
				var by: Vector2 = Vector2(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.7, 0.7)) * small
				_add_puff(Vector3(at.x + by.x, base + puff * 0.45, at.y + by.y), puff, base)
			continue
		var size: float = lerpf(_data.big_radius.x, _data.big_radius.y, pow(rng.randf(), 1.5))
		_add_puff(Vector3(at.x, base + size * 0.4, at.y), size, base)
		for k: int in rng.randi_range(7, 13):
			var out: float = size * rng.randf_range(0.3, 1.1)
			var puff: float = size * rng.randf_range(0.35, 0.7)
			var by: Vector2 = Vector2.from_angle(rng.randf() * TAU) * out
			# Puffs near the middle sit higher.
			var lift: float = maxf(1.0 - out / size, 0.0) * size * rng.randf_range(0.4, 0.9)
			_add_puff(Vector3(at.x + by.x, base + puff * 0.55 + lift, at.y + by.y), puff, base)
		if rng.randf() < _data.tower_chance:
			var top: Vector3 = Vector3(at.x, base + size * 0.6, at.y)
			var puff: float = size * 0.85
			while puff > _data.small_radius.x: # They shrink as they go up.
				top += Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.5, 0.75), rng.randf_range(-0.2, 0.2)) * puff
				if top.y + puff > _data.height - _data.voxel_size().y:
					break
				_add_puff(top, puff, base)
				for k: int in rng.randi_range(2, 4):
					var by: Vector2 = Vector2.from_angle(rng.randf() * TAU) * puff * rng.randf_range(0.45, 0.75)
					_add_puff(top + Vector3(by.x, rng.randf_range(-0.3, 0.3) * puff, by.y), puff * rng.randf_range(0.5, 0.75), base)
				puff *= rng.randf_range(0.82, 0.95)


## Adds a ball of cloud, cut off flat at its base. It wraps round the sides of the block.
func _add_puff(middle: Vector3, size: float, base: float) -> void:
	var voxel: Vector3 = _data.voxel_size()
	var n: Vector3i = _data.voxels
	for z: int in range(floori((middle.z - size) / voxel.z), ceili((middle.z + size) / voxel.z) + 1):
		var dz: float = (float(z) + 0.5) * voxel.z - middle.z
		for y: int in range(maxi(floori(base / voxel.y), 0), mini(ceili((middle.y + size) / voxel.y) + 1, n.y - 1)):
			var up: float = (float(y) + 0.5) * voxel.y
			if up < base:
				continue
			var dy: float = up - middle.y
			var fade: float = minf((up - base) / voxel.y, 1.0)
			var row: int = (posmod(z, n.z) * n.y + y) * n.x
			for x: int in range(floori((middle.x - size) / voxel.x), ceili((middle.x + size) / voxel.x) + 1):
				var dx: float = (float(x) + 0.5) * voxel.x - middle.x
				var value: float = (1.0 - sqrt(dx * dx + dy * dy + dz * dz) / size) * fade
				var i: int = row + posmod(x, n.x)
				if value > _density[i]:
					_density[i] = value


## Metres from every voxel to the nearest cloud, or below 0 to the nearest clear air. Any density at
## all counts as cloud: the shader's noise only ever takes cloud away, so jumping by this is safe.
func _measure() -> PackedFloat32Array:
	var to_cloud: PackedFloat32Array = PackedFloat32Array()
	var to_air: PackedFloat32Array = PackedFloat32Array()
	to_cloud.resize(_density.size())
	to_air.resize(_density.size())
	for i: int in _density.size():
		to_cloud[i] = 0.0 if _density[i] > 0.0 else _FAR
		to_air[i] = _FAR if _density[i] > 0.0 else 0.0
	for axis: int in 3:
		_spread(to_cloud, axis)
		_spread(to_air, axis)
	for i: int in _density.size():
		to_cloud[i] = sqrt(to_cloud[i]) - sqrt(to_air[i])
	return to_cloud


## One pass of the exact distance transform (Felzenszwalb and Huttenlocher) on squared distances,
## along one axis (0 across, 1 up, 2 along). Across and along wrap round.
func _spread(field: PackedFloat32Array, axis: int) -> void:
	var n: Vector3i = _data.voxels
	var strides: Vector3i = Vector3i(1, n.x, n.x * n.y)
	var count: int = n[axis]
	var stride: int = strides[axis]
	var spacing: float = _data.voxel_size()[axis]
	var pad: int = 0 if axis == 1 else mini(ceili(_data.reach / spacing) + 1, count)
	var length: int = count + pad * 2
	var line: PackedFloat32Array = PackedFloat32Array()
	line.resize(length)
	var from: PackedInt32Array = PackedInt32Array()
	from.resize(length)
	var starts: PackedFloat32Array = PackedFloat32Array()
	starts.resize(length + 1)
	var other: int = 1 if axis == 0 else 0
	var another: int = 1 if axis == 2 else 2
	for b: int in n[another]:
		for a: int in n[other]:
			var first: int = a * strides[other] + b * strides[another]
			for j: int in length:
				line[j] = field[first + posmod(j - pad, count) * stride]
			# The lowest parabola at each place along the line.
			var last: int = -1
			for q: int in length:
				if line[q] >= _FAR:
					continue
				var at: float = float(q) * spacing
				var meet: float = -_FAR
				while last >= 0:
					var before: float = float(from[last]) * spacing
					meet = ((line[q] + at * at) - (line[from[last]] + before * before)) / (2.0 * (at - before))
					if meet > starts[last]:
						break
					last -= 1
					meet = -_FAR
				last += 1
				from[last] = q
				starts[last] = meet
				starts[last + 1] = _FAR
			if last < 0:
				continue # Nothing on this line: it stays far.
			var k: int = 0
			for j: int in count:
				var here: float = float(j + pad) * spacing
				while starts[k + 1] < here:
					k += 1
				var gap: float = here - float(from[k]) * spacing
				field[first + j * stride] = gap * gap + line[from[k]]


func _store_shape(distances: PackedFloat32Array) -> void:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(_density.size() * 2)
	for i: int in _density.size():
		bytes[i * 2] = roundi((clampf(distances[i] / _data.reach, -1.0, 1.0) * 0.5 + 0.5) * 255.0)
		bytes[i * 2 + 1] = roundi(_density[i] * 255.0)
	_data.shape_bytes = bytes


func _store_map() -> void:
	var n: Vector3i = _data.voxels
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(n.x * n.z * 2)
	for z: int in n.z:
		for x: int in n.x:
			var sum: float = 0.0
			for y: int in n.y:
				sum += _density[(z * n.y + y) * n.x + x]
			var i: int = (z * n.x + x) * 2
			bytes[i] = roundi(sum / float(n.y) * 255.0)
			bytes[i + 1] = roundi(_gather_at((float(x) + 0.5) / float(n.x), (float(z) + 0.5) / float(n.z)) * 255.0)
	_data.map_bytes = bytes


func _make_noise(noise_seed: int, cells: float, octaves: int) -> PackedByteArray:
	var n: int = _data.noise_voxels
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = noise_seed
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	noise.fractal_octaves = octaves
	noise.frequency = cells / float(n)
	var bytes: PackedByteArray = PackedByteArray()
	for image: Image in noise.get_seamless_image_3d(n, n, n, true, 0.15):
		image.convert(Image.FORMAT_L8)
		bytes.append_array(image.get_data())
	return bytes
