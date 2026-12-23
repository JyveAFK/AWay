extends SceneTree
## Bakes the block of cloud that WayClouds rolls round the tube. Takes a few seconds.
## Run: godot --headless --path . -s tools/bake_clouds.gd
## That replaces the built-in block, using the settings at the top of way_cloud_data.gd. Add
## "-- --seed=5 --to=res://my_clouds.res" for one of your own; give it to the Clouds node's data. If a
## block is already there, its settings are kept, so edit them in the inspector and bake it again.


func _init() -> void:
	var path: String = "res://addons/way/clouds/way_clouds.res"
	var wanted_seed: int = -1
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			wanted_seed = int(a.trim_prefix("--seed="))
		elif a.begins_with("--to="):
			path = a.trim_prefix("--to=")
	var data: WayCloudData = null
	if path != "res://addons/way/clouds/way_clouds.res" and ResourceLoader.exists(path):
		data = load(path) as WayCloudData
	if data == null:
		data = WayCloudData.new()
	if wanted_seed >= 0:
		data.seed = wanted_seed
	var t: int = Time.get_ticks_msec()
	WayCloudBaker.new().bake(data)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var error: Error = ResourceSaver.save(data, path, ResourceSaver.FLAG_COMPRESS)
	print("baked in %.1f s, saved to %s: %s" % [(Time.get_ticks_msec() - t) / 1000.0, path, error_string(error)])
	quit(0 if error == OK else 1)
