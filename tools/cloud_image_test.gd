extends SceneTree
## Flies through thick cloud and looks for broken pixels (not a number, or infinite) in the cloud image.
## They show as black patches with a white glow, and spread. Takes about a minute. It needs a display,
## as it checks what your graphics card really draws.
## Run: godot --path . -s tools/cloud_image_test.gd
## Add "-- --quality=1" for one quality only: 0 low, 1 medium, 2 high.

const _FRAMES: int = 240

var _way: WayWorld
var _clouds: WayClouds
var _camera: Camera3D


func _init() -> void:
	_run()


## Broken pixels in the image the clouds were just drawn into. The depth column holds no colours, but
## it can't hold broken ones either.
func _count_broken() -> int:
	var image: Image = _clouds._views[_clouds._frame % 2].get_texture().get_image()
	image.convert(Image.FORMAT_RGBAF)
	var broken: int = 0
	var values: PackedFloat32Array = image.get_data().to_float32_array()
	for i: int in range(0, values.size(), 4):
		if not is_finite(values[i] + values[i + 1] + values[i + 2] + values[i + 3]):
			broken += 1
	return broken


func _run() -> void:
	var qualities: Array[int] = [0, 1, 2]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--quality="):
			qualities = [int(a.trim_prefix("--quality="))]
	_way = WayWorld.new()
	_way.max_lod = 0
	_way.shift_distance = 0.0
	_way.add_child(WayLight.new())
	_clouds = WayClouds.new()
	_clouds.amount = 0.6
	_way.add_child(_clouds)
	_camera = Camera3D.new()
	_camera.far = 120000.0
	root.add_child(_camera)
	root.add_child(_way)
	await process_frame
	print("%s, %s" % [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name()])
	var failed: bool = false
	for quality: int in qualities:
		_clouds.quality = quality as WayClouds.Quality
		var most: int = 0
		for i: int in _FRAMES:
			_camera.position = WayFrame.point(0.7, _way.get_radius() * 0.62, 3000.0 + float(i) * 25.0)
			_camera.basis = WayFrame.basis_at(0.7) * Basis.from_euler(Vector3(-0.1, PI + 0.5, 0.0))
			await process_frame
			if i % 8 == 7:
				most = maxi(most, _count_broken())
		print("%s: quality %d, at most %d broken pixels" % ["ok" if most == 0 else "WRONG", quality, most])
		failed = failed or most > 0
	print("CLOUD IMAGE TEST %s" % ("FAILED" if failed else "PASSED"))
	quit(1 if failed else 0)
