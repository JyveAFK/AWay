class_name WayOptions
extends RefCounted
## What you pick on the options page, which world, and the size of the tube and of the wheel, kept in a file for next time, and the title page's
## other choices, kept until the game closes. All static, so the title page and the Way itself share it.
##
## Until you touch an option, what is set in the scene stays as it is. The loudness and the glider's camera
## distance are multiples of what the scene has. Tools (run with -s) never read or write the file.

enum Detail { LOW, MEDIUM, HIGH }
## The worlds on the title page, in its order.
enum World { WAY, RING, WHEEL }

const FILE: String = "user://options.cfg"
## Every option, and what the page shows until you touch it.
const DEFAULTS: Dictionary[StringName, Variant] = {
	&"sound": true,
	&"master_volume": 1.0,
	&"wind_volume": 1.0,
	&"hum_volume": 1.0,
	&"water_volume": 1.0,
	&"cloud_quality": WayClouds.Quality.MEDIUM,
	&"cloud_height": 1000.0,
	&"detail": Detail.MEDIUM,
	&"render_scale": 1.0,
	&"smooth_edges": true,
	&"auto_quality": false,
	&"fullscreen": false,
	&"glider_camera": 1,
	&"look_sensitivity": 1.0,
	&"invert_pitch": false,
	&"autoplay": true,
}
## The glider's camera: how many times as far away as the scene has it, for close, medium and far.
const GLIDER_CAMERAS: Array[float] = [0.7, 1.0, 1.6]

## The least and most of each number that is not from 0 to 4.
const RANGES: Dictionary[StringName, Vector2] = {&"cloud_height": Vector2(300.0, 5000.0)}

const _SECTION: String = "options"
const _TITLE: String = "title"
# For low, medium and high detail. The first three multiply what the scene has, the last is added.
const _VIEW: Array[float] = [0.65, 1.0, 1.4] # How far you see, and how far away the haze is.
const _LOD: Array[float] = [0.8, 1.0, 1.25] # How far away the ground is still fine.
const _TREES: Array[float] = [0.7, 1.0, 1.2] # Trees along one side of a cell.
const _TREE_BOOST: Array[int] = [-1, 0, 0]

## What Start was last pressed with: world, seed, width, clouds, trees, end_cap, roof and low_orbit. Empty = not yet.
static var last_start: Dictionary[StringName, Variant] = {}

## What the scene has for an option, shown until you touch it, where that can differ from DEFAULTS.
static var in_scene: Dictionary[StringName, Variant] = {}

## What the web build (see title.gd) starts with instead: these count until you choose something else on the options page, and are never saved.
static var starting: Dictionary[StringName, Variant] = {}
## The web build's light: see WayWorld.match_desktop_light. False = as the scene has it.
static var match_desktop_light: bool = false

static var _width: float = 0.0
static var _wheel_width: float = 0.0
static var _world: World = World.WAY
static var _chosen: Dictionary[StringName, Variant] = {} # Only the options you have touched.
static var _loaded: bool = false


static func read(key: StringName) -> Variant:
	_load()
	return _chosen.get(key, starting.get(key, in_scene.get(key, DEFAULTS[key])))


## Whether you have ever set it, or the web build does. If not, the scene decides.
static func is_chosen(key: StringName) -> bool:
	_load()
	return _chosen.has(key) or starting.has(key)


## Whether a player has set it, on the options page or with K.
static func is_picked(key: StringName) -> bool:
	_load()
	return _chosen.has(key)


static func choose(key: StringName, value: Variant) -> void:
	_load()
	_chosen[key] = value


## As if it was never picked.
static func forget(key: StringName) -> void:
	_load()
	_chosen.erase(key)


## K changes the clouds too: that counts as picked.
static func notice_clouds(clouds: WayClouds) -> void:
	if clouds.quality != read(&"cloud_quality"):
		choose(&"cloud_quality", clouds.quality)


## Metres across the tube last picked on the title page, also the time before. 0 = never.
static func read_width() -> float:
	_load()
	return _width


## Keeps the size for next time.
static func save_width(width: float) -> void:
	_load()
	_width = width
	save()


## The same for the wheel station.
static func read_wheel_width() -> float:
	_load()
	return _wheel_width


static func save_wheel_width(width: float) -> void:
	_load()
	_wheel_width = width
	save()


## The world last picked on the title page, also the time before.
static func read_world() -> World:
	_load()
	return _world


## Keeps the world for next time.
static func save_world(world: World) -> void:
	_load()
	_world = world
	save()


## Writes the options to the file.
static func save(path: String = FILE) -> void:
	if path == FILE and _is_tool():
		return
	var file: ConfigFile = ConfigFile.new()
	for key: StringName in _chosen:
		file.set_value(_SECTION, key, _chosen[key])
	if _width > 0.0:
		file.set_value(_TITLE, "width", _width)
	if _wheel_width > 0.0:
		file.set_value(_TITLE, "wheel_width", _wheel_width)
	file.set_value(_TITLE, "world", _world)
	var error: Error = file.save(path)
	if error != OK:
		push_warning("WayOptions: could not save %s (%s)." % [path, error_string(error)])


## Forgets everything and reads the options from a file. What makes no sense in it is left out.
static func load_from(path: String) -> void:
	_loaded = true
	_chosen.clear()
	_width = 0.0
	_wheel_width = 0.0
	_world = World.WAY
	var file: ConfigFile = ConfigFile.new()
	if file.load(path) != OK:
		return # Nothing saved yet.
	_width = _read_width(file, "width")
	_wheel_width = _read_width(file, "wheel_width")
	var world: Variant = file.get_value(_TITLE, "world", World.WAY)
	if world is int and world in World.values():
		_world = world as World
	var ring: Variant = file.get_value(_TITLE, "ring", false) # From when there were only two worlds.
	if not file.has_section_key(_TITLE, "world") and ring is bool and ring:
		_world = World.RING
	for key: StringName in DEFAULTS:
		var value: Variant = file.get_value(_SECTION, key, DEFAULTS[key])
		if not file.has_section_key(_SECTION, key) or typeof(value) != typeof(DEFAULTS[key]):
			continue
		if value is int:
			value = clampi(value, 0, 2) # Each of these is one of three.
		elif value is float:
			var most: Vector2 = RANGES.get(key, Vector2(0.0, 4.0))
			value = clampf(value, most.x, most.y)
		_chosen[key] = value


static func _read_width(file: ConfigFile, key: String) -> float:
	var width: Variant = file.get_value(_TITLE, key, 0.0)
	return maxf(width, 0.0) if width is float and is_finite(width) else 0.0


static func _load() -> void:
	if not _loaded:
		_loaded = true
		if not _is_tool():
			load_from(FILE)


static func _is_tool() -> bool:
	return Engine.get_main_loop().get_script() != null


# ---------------------------------------------------------------- putting them to use

## The options that need no Way: the overall loudness, fullscreen, the render scale and smooth edges.
static func apply_to_window(window: Window) -> void:
	if is_chosen(&"master_volume"):
		AudioServer.set_bus_volume_linear(0, read(&"master_volume"))
	apply_view(window)
	if is_chosen(&"fullscreen") and can_fill_screen() and is_fullscreen(window) != read(&"fullscreen"):
		window.mode = Window.MODE_FULLSCREEN if read(&"fullscreen") else Window.MODE_WINDOWED


## Of those, only the render scale and smooth edges.
static func apply_view(window: Window) -> void:
	if is_chosen(&"render_scale"):
		window.scaling_3d_scale = maxf(read(&"render_scale"), 0.25)
	if is_chosen(&"smooth_edges"):
		var usual: int = ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d")
		window.msaa_3d = maxi(usual, Viewport.MSAA_2X) as Viewport.MSAA if read(&"smooth_edges") else Viewport.MSAA_DISABLED


## In a browser, that is up to the browser.
static func can_fill_screen() -> bool:
	return not OS.has_feature("web")


static func is_fullscreen(window: Window) -> bool:
	return window.mode == Window.MODE_FULLSCREEN or window.mode == Window.MODE_EXCLUSIVE_FULLSCREEN


## Sets how much is drawn. Only before the world is in the scene.
static func apply_detail(way: WayWorld) -> void:
	var detail: int = read(&"detail")
	way.view_distance *= _VIEW[detail]
	way.haze_distance *= _VIEW[detail]
	way.lod_distance *= _LOD[detail]
	for child: Node in way.get_children():
		if child is WayTrees:
			child.tree_grid = maxi(roundi(child.tree_grid * _TREES[detail]), 4)
			child.tree_detail_boost = clampi(child.tree_detail_boost + _TREE_BOOST[detail], 0, maxi(child.tree_detail_boost, 2))
