extends SceneTree
## Checks the clouds: whole blocks fit round tubes of any width, they are as high above the land in each and stay below the centre line,
## jumps through clear air never land in or beyond cloud once the block is rolled up, amount hides
## about the right share, spin turns them, their shadows end where they do, and the clouds stay put when the world moves back.
## Run: godot --headless --path . -s tools/cloud_test.gd

var _failed: bool = false
var _clouds: WayClouds
var _way: WayWorld


func _init() -> void:
	_run()


func _check(what: String, passed: bool) -> void:
	print("%s: %s" % ["ok" if passed else "WRONG", what])
	_failed = _failed or not passed


func _value(name: String) -> float:
	return _clouds._marches[0].get_shader_parameter(name)


func _setup(width: float, cloud_scale: float) -> void:
	if _way != null:
		_way.free()
	_way = WayWorld.new()
	_way.settings = WaySettings.new()
	_way.settings.width = width
	_way.max_lod = 0
	_way.view_distance = 8000.0
	_way.shift_distance = 0.0
	_clouds = WayClouds.new()
	_clouds.cloud_scale = cloud_scale
	_way.add_child(_clouds)
	root.add_child(_way)


## The stored distance and density at a scene position, read as the graphics card does.
func _read(p: Vector3) -> Vector2:
	var data: WayCloudData = _clouds.data
	var n: Vector3i = data.voxels
	var r: float = _way.radius_of(p)
	var at: Vector3 = Vector3(_way.angle_of(p) / TAU * _value("cloud_tiles"),
		(_value("cloud_base") - r) / (_value("cloud_base") - _value("cloud_top")), p.z / _value("cloud_tile_length"))
	var inside: bool = at.y >= 0.0 and at.y <= 1.0
	at = at * Vector3(n) - Vector3.ONE * 0.5
	at.y = clampf(at.y, 0.0, float(n.y - 1))
	var low: Vector3i = Vector3i(at.floor())
	var part: Vector3 = at - at.floor()
	var sum: Vector2 = Vector2.ZERO
	for k: int in 8:
		var off: Vector3i = Vector3i(k & 1, (k >> 1) & 1, k >> 2)
		var v: Vector3i = low + off
		var i: int = ((posmod(v.z, n.z) * n.y + mini(v.y, n.y - 1)) * n.x + posmod(v.x, n.x)) * 2
		var w: float = 1.0
		for axis: int in 3:
			w *= part[axis] if off[axis] == 1 else 1.0 - part[axis]
		sum += Vector2(data.shape_bytes[i], data.shape_bytes[i + 1]) / 255.0 * w
	return Vector2((sum.x * 2.0 - 1.0) * _value("shape_reach"), sum.y if inside else 0.0)


func _check_jumps() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	var jumps: int = 0
	var bad: int = 0
	var longest: float = 0.0
	for i: int in 6000:
		var p: Vector3 = _way.point(rng.randf() * TAU, rng.randf_range(_value("cloud_top"), _value("cloud_base")), rng.randf() * 18000.0)
		var jump: float = (_read(p).x - _value("shape_margin")) * _value("squeeze")
		if jump <= 0.0:
			continue
		jumps += 1
		longest = maxf(longest, jump)
		for k: int in 12: # Anywhere as far as the jump goes must be clear.
			var way: Vector3 = Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			if _read(p + way * jump * rng.randf_range(0.5, 1.0)).y > 0.0:
				bad += 1
	_check("%d jumps of up to %.0f m, %d went into cloud" % [jumps, longest, bad], jumps > 500 and bad == 0)


## Metres from the tube wall to a distance from the centre line.
func _height_of(from_line: float) -> float:
	return _way.get_radius() - from_line


func _run() -> void:
	for width: float in [10000.0, 3000.0, 30000.0, 50000.0, 90000.0]:
		for cloud_scale: float in [1.0, 0.4]:
			_setup(width, cloud_scale)
			await process_frame
			var tiles: float = _value("cloud_tiles")
			var base: float = _value("cloud_base")
			var top: float = _value("cloud_top")
			var round_middle: float = PI * (base + top)
			_check("%.0f km wide, scale %.1f: %.0f round the tube, clouds %.0f to %.0f m from the line" % [width / 1000.0, cloud_scale, tiles, top, base],
				tiles >= 1.0 and tiles == roundf(tiles) and top > 0.0 and top < base
				and absf(_height_of(base) - minf(1000.0, width * 0.35)) < 0.1
				and absf(round_middle / tiles - _value("cloud_tile_length")) < 1.0)
			_check_jumps()
	_setup(10000.0, 1.0)
	await process_frame

	var map: PackedByteArray = _clouds.data.map_bytes
	var full: int = 0
	var some: int = 0
	for i: int in range(0, map.size(), 2):
		if map[i] > 8:
			full += 1
			if float(map[i + 1]) / 255.0 > 1.0 - 0.3:
				some += 1
	var area: float = float(map.size()) / 2.0
	_check("cloud over %.0f%% of the land at amount 1, %.0f%% at 0.3" % [100.0 * full / area, 100.0 * some / area],
		full / area > 0.5 and some / area > 0.15 and some / area < 0.36)

	var camera: Camera3D = Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0.0, -3000.0, 9000.0)
	_clouds.drift = 0.0
	await process_frame
	await process_frame
	var mark: float = camera.position.z + _value("cloud_along")
	_way.shift_distance = 8192.0
	for i: int in 3:
		await process_frame
	var length: float = _value("cloud_tile_length")
	var off: float = fposmod(camera.position.z + _value("cloud_along") - mark + length * 0.5, length) - length * 0.5
	_check("world moved back %.0f m, clouds moved %.2f m" % [_way.get_origin(), off], _way.get_origin() > 0.0 and absf(off) < 0.1)
	var turned: float = _clouds._turned
	_clouds.spin = 50.0
	for i: int in 5:
		await process_frame
	turned = (_clouds._turned - turned) * _clouds.get_base_radius()
	var same: bool = is_equal_approx(_clouds._marches[_clouds._frame % 2].get_shader_parameter("cloud_region"), wrapf(_way.angle_of(root.get_camera_3d().global_position) - _clouds._turned, -PI, PI))
	same = same and is_equal_approx(_clouds._sheet_material.get_shader_parameter("cloud_region"), wrapf(_way.angle_of(root.get_camera_3d().global_position) - _clouds._turned, -PI, PI))
	_check("spin moved the clouds %.2f m round the tube, and their shadows with them" % turned, turned > 0.0 and same)
	var tall: float = _clouds.get_base_radius() - _clouds.get_top_radius()
	_clouds.cloud_height = 5000.0 # As high as they go: 3500.
	_check_jumps()
	_clouds.cloud_height = 2000.0
	_check("moved up to %.0f m while running" % _height_of(_value("cloud_base")), absf(_height_of(_value("cloud_base")) - 2000.0) < 0.1
		and _value("cloud_top") < _value("cloud_base") and _clouds.get_base_radius() - _clouds.get_top_radius() < tall)
	for distance: float in [5000.0, 7000.0]: # Both nearer than view_distance, which also limits them.
		_clouds.draw_distance = distance
		await process_frame
		await process_frame
		_check("drawn up to %.0f m, their shadows end there too" % distance, is_equal_approx(_value("draw_distance"), distance)
			and is_equal_approx(_clouds._sheet_material.get_shader_parameter("shadows_until"), distance))
	_clouds.enabled = false
	await process_frame
	_check("turned off, nothing is drawn", not _clouds._sheet.visible)
	print("CLOUD TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
