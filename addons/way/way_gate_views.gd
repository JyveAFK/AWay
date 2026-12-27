class_name WayGateViews
extends RefCounted
## The pictures seen through the gates. A gate shows a swirl of light until you have been through it from the other side: as you leave a
## world, a picture is taken all round from the gate you go into, and the gate you come out of shows it from then on. They are kept on disk with
## the gate each leads back to. demo/gate_travel.gd makes one of these for the world you are in.

const _MOST_MB: float = 100.0 # The oldest are deleted once they take more than this.
const _QUALITY: float = 0.92
const _LONGEST_WAIT: float = 4.0 # Seconds that a picture waits for the finest land around the gate. Then it is taken as it is.
# The way each view looks, and what is up in it, in the order of way_gate_views.gdshaderinc.
const _VIEWS: Array[Array] = [[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP], [Vector3.UP, Vector3.BACK],
		[Vector3.DOWN, Vector3.FORWARD], [Vector3.BACK, Vector3.UP], [Vector3.FORWARD, Vector3.UP]]

static var folder: String = "user://way_gate_views" ## Safe to delete at any time.
# For the whole game, by name of the gate that shows it (see _name_of()).
static var _links: Dictionary[String, int] = {} # The gate on the other side that each leads back to.
static var _has: Dictionary[String, bool] = {} # Those with a picture.
static var _newest: Dictionary[String, Image] = {} # The last picture taken, as it may not be on disk yet.
static var _saving: int = -1 # WorkerThreadPool id.
static var _listed: bool = false

var _world: StringName
var _about: Dictionary[StringName, String] # For each world the gates lead to, a hash of all that decides how both worlds look.
var _tasks: Dictionary[String, int] = {}
var _loaded: Dictionary[String, Image] = {}


func _init(world: StringName, about: Dictionary[StringName, String]) -> void:
	_world = world
	for there: StringName in about:
		_about[there] = about[there].md5_text().left(12)
	if not _listed:
		_listed = true
		for file: String in DirAccess.get_files_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray():
			var parts: PackedStringArray = file.get_basename().split("-")
			if file.get_extension() == "jpg" and parts.size() == 3 and parts[2].replace("m", "-").is_valid_int():
				var name: String = "%s-%s" % [parts[0], parts[1]]
				_links[name] = int(parts[2].replace("m", "-"))
				_has[name] = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for id: int in _tasks.values():
			WorkerThreadPool.wait_for_task_completion(id)


func _name_of(number: int, there: StringName) -> String:
	return "%s_%s-%s" % [_world, _write(number), _about.get(there, "")]


static func _path(name: String) -> String:
	return "%s/%s-%s.jpg" % [folder, name, _write(_links[name])]


# Below 0 it gets an m, as - parts a file's name.
static func _write(number: int) -> String:
	return str(number).replace("-", "m")


## The gate in the other world that this one leads back to, or -1 if you have never come out of it.
func find_link(number: int, there: StringName) -> int:
	return _links.get(_name_of(number, there), -1)


## You came out of this gate, having gone into gate `source` of the other world, which looked like this. Null = no picture was taken, so an older one stays.
func keep(number: int, there: StringName, source: int, picture: Image) -> void:
	finish_saving()
	var name: String = _name_of(number, there)
	if _has.has(name) and (picture != null or _links[name] != source):
		DirAccess.remove_absolute(_path(name))
		_has.erase(name)
	_links[name] = source
	if picture != null:
		_newest.clear()
		_has[name] = true
		_newest[name] = picture
		_saving = WorkerThreadPool.add_task(_save.bind(picture, _path(name)), false, "Way gate picture")


## Waits until the last picture is on disk.
static func finish_saving() -> void:
	if _saving >= 0:
		WorkerThreadPool.wait_for_task_completion(_saving)
		_saving = -1


## The picture that a gate shows, with mipmaps, or null while it is being loaded or if there is none: see is_unknown().
func fetch(number: int, there: StringName, largest: int) -> Image:
	var name: String = _name_of(number, there)
	if is_unknown(number, there):
		return null
	if not _tasks.has(name):
		_tasks[name] = WorkerThreadPool.add_task(_load.bind(name, _path(name), _newest.get(name), largest), false, "Way gate picture")
	if not WorkerThreadPool.is_task_completed(_tasks[name]):
		return null
	WorkerThreadPool.wait_for_task_completion(_tasks[name])
	_tasks.erase(name)
	var picture: Image = _loaded.get(name)
	_loaded.erase(name)
	if picture == null: # Damaged: do not try again.
		DirAccess.remove_absolute(_path(name))
		_has.erase(name)
	return picture


## Whether a gate has no picture.
func is_unknown(number: int, there: StringName) -> bool:
	return not _has.has(_name_of(number, there))


# On any thread.
func _load(name: String, path: String, newest: Image, largest: int) -> void:
	var picture: Image = Image.new()
	if newest != null:
		picture.copy_from(newest)
	elif picture.load_jpg_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return
	if picture.get_width() * 2 != picture.get_height() * 3:
		return
	if picture.get_width() > largest * 3:
		picture.resize(largest * 3, largest * 2, Image.INTERPOLATE_BILINEAR)
	picture.generate_mipmaps()
	_loaded[name] = picture


# On any thread. Written beside it first, so that quitting half way can't leave half a picture.
static func _save(picture: Image, path: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var draft: String = path + ".tmp"
	if picture.save_jpg(draft, _QUALITY) != OK or DirAccess.rename_absolute(draft, path) != OK:
		DirAccess.remove_absolute(draft)
		push_warning("WayGateViews: can't write %s, so this view is gone after the game closes." % path)
		return
	var files: Array[Dictionary] = []
	var total: int = 0
	for file: String in DirAccess.get_files_at(folder):
		var other: String = folder.path_join(file)
		total += FileAccess.get_size(other)
		if other != path:
			files.append({"path": other, "size": FileAccess.get_size(other), "time": FileAccess.get_modified_time(other)})
	files.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
	for file: Dictionary in files:
		if float(total) <= _MOST_MB * 1048576.0:
			return
		if DirAccess.remove_absolute(file.path) == OK:
			total -= int(file.size)


## Takes the picture: the world as it is now, all round from `place`, as six square views of `size` pixels in one. The scene has to be hidden behind
## something, as its own view is switched off meanwhile. Null if there is no screen.
static func take(way: WayWorld, place: Transform3D, size: int, near: float) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var tree: SceneTree = way.get_tree()
	var screen: Viewport = way.get_viewport()
	var seen_by: Camera3D = screen.get_camera_3d()
	var clouds: WayClouds = null
	for child: Node in way.get_children():
		if child is WayClouds:
			clouds = child
	var was_off: bool = screen.disable_3d
	var was_fps: int = way.target_fps
	screen.disable_3d = true
	way.target_fps = 0 # Build at full speed.
	var began: int = Time.get_ticks_msec()
	while _is_building(way) and Time.get_ticks_msec() - began < int(_LONGEST_WAIT * 1000.0):
		await tree.process_frame
	var frame: SubViewport = SubViewport.new()
	frame.size = Vector2i(size, size)
	frame.msaa_3d = screen.msaa_3d
	frame.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera: Camera3D = Camera3D.new()
	camera.fov = 90.0
	camera.near = near
	camera.far = seen_by.far if seen_by != null else 120000.0
	frame.add_child(camera)
	way.add_child(frame)
	var has_clouds: bool = clouds != null and clouds.enabled and clouds.amount > 0.0
	if has_clouds:
		clouds.drawn_for = frame
	var picture: Image = Image.create_empty(size * 3, size * 2, false, Image.FORMAT_RGB8)
	for i: int in _VIEWS.size():
		camera.global_transform = place.orthonormalized() * Transform3D(Basis.looking_at(_VIEWS[i][0], _VIEWS[i][1]), Vector3.ZERO)
		for k: int in 10 if has_clouds else 3: # The clouds smooth out.
			await tree.process_frame
		await RenderingServer.frame_post_draw
		var view: Image = frame.get_texture().get_image()
		view.convert(Image.FORMAT_RGB8)
		@warning_ignore("integer_division")
		picture.blit_rect(view, Rect2i(0, 0, size, size), Vector2i(i % 3, i / 3) * size)
	if has_clouds:
		clouds.drawn_for = null
	frame.queue_free()
	way.target_fps = was_fps
	screen.disable_3d = was_off
	return picture


static func _is_building(way: WayWorld) -> bool:
	for child: Node in way.get_children():
		if (child is WayTowns or child is WayWheelHomes) and child.is_loading():
			return true
	return way.is_loading()
