extends Control
## The title page: the project's name, which world, the seed, the size, what is on or off,
## Start and the options. It is small, so it shows almost at once. Start puts the loading screen up, opens the main scene with these choices, and
## leaves the rest to the loading screen.

## The scene to open. It needs a WayWorld called Way. A camera called FlyCamera is kept as high above the
## ground as it is in the scene, whatever the size.
@export_file("*.tscn") var main_scene: String = "res://demo/demo.tscn"
## The scene to open for the Ringworld. Its WayRing is called Way too. It takes the seed, clouds and trees; the other choices are the Way's.
@export_file("*.tscn") var ring_scene: String = "res://demo/ring.tscn"
## The scene to open for Halcyon, the wheel station. Its WayWheel is called Way too. It takes the seed, its own sizes, the roof and the low orbit.
@export_file("*.tscn") var wheel_scene: String = "res://demo/wheel.tscn"
@export var loading_scene: PackedScene
## Where the seed and size shown at first come from.
@export var settings: WaySettings
## The sizes to choose from: metres across the tube, from ground to ground.
@export var sizes: Dictionary[String, float] = {"Small": 10000.0, "Medium": 30000.0, "Large": 50000.0, "Extra large": 90000.0}
## And metres across the wheel station.
@export var wheel_sizes: Dictionary[String, float] = {"Small": 4000.0, "Medium": 8000.0, "Large": 16000.0, "Extra large": 32000.0}

@onready var _name: Label = %Name
@onready var _world: OptionButton = %World
@onready var _seed: SpinBox = %Seed
@onready var _size: OptionButton = %Size
@onready var _clouds: CheckBox = %Clouds
@onready var _trees: CheckBox = %Trees
@onready var _end_cap: CheckBox = %EndCap
@onready var _roof: CheckBox = %Roof
@onready var _low_orbit: CheckBox = %LowOrbit
@onready var _start: Button = %Start
@onready var _middle: Control = $Middle

var _options: WayOptionsPage
var _width: float = 0.0 # The size picked for the Way,
var _wheel_width: float = 8000.0 # and for the wheel station.


func _ready() -> void:
	WayControls.add_menu_buttons()
	_name.text = ProjectSettings.get_setting("application/config/name")
	if settings != null:
		_seed.value = settings.seed
		if not sizes.values().has(settings.width): # One you set yourself.
			sizes = sizes.duplicate()
			sizes["As set"] = settings.width
	_width = settings.width if settings != null else 0.0
	if WayOptions.read_width() in sizes.values(): # Picked the last time, perhaps before the game was closed.
		_width = WayOptions.read_width()
	if WayOptions.read_wheel_width() in wheel_sizes.values():
		_wheel_width = WayOptions.read_wheel_width()
	_world.select(WayOptions.read_world())
	var last: Dictionary[StringName, Variant] = WayOptions.last_start
	if not last.is_empty(): # Back from the Way: as you left it.
		_seed.value = last[&"seed"]
		_world.select(last[&"world"])
		if _is(WayOptions.World.WHEEL):
			_wheel_width = last[&"width"]
		else:
			_width = last[&"width"]
		_clouds.button_pressed = last[&"clouds"]
		_trees.button_pressed = last[&"trees"]
		_end_cap.button_pressed = last[&"end_cap"]
		_roof.button_pressed = last[&"roof"]
		_low_orbit.button_pressed = last[&"low_orbit"]
	_size.item_selected.connect(_pick_size)
	_world.item_selected.connect(func(which: int) -> void:
		WayOptions.save_world(which as WayOptions.World)
		_show_choices())
	_show_choices()
	_start.pressed.connect(start)
	WayOptions.apply_to_window(get_window())
	_make_options()
	resized.connect(_fit)
	_fit()
	_start.grab_focus()


## Each world has its own choices: the Ringworld has one size so far, the wheel station has a roof and a low orbit to choose.
func _show_choices() -> void:
	var wheel: bool = _is(WayOptions.World.WHEEL)
	%SizeRow.visible = not _is(WayOptions.World.RING)
	_end_cap.visible = _is(WayOptions.World.WAY)
	_roof.visible = wheel
	_low_orbit.visible = wheel
	_size.clear()
	var offered: Dictionary[String, float] = _find_sizes()
	for called: String in offered:
		_size.add_item("%s (%s km)" % [called, String.num(offered[called] / 1000.0, 1).trim_suffix(".0")])
		if offered[called] == (_wheel_width if wheel else _width):
			_size.select(_size.item_count - 1)


func _find_sizes() -> Dictionary[String, float]:
	return wheel_sizes if _is(WayOptions.World.WHEEL) else sizes


func _pick_size(which: int) -> void:
	if _is(WayOptions.World.WHEEL):
		_wheel_width = wheel_sizes.values()[which]
		WayOptions.save_wheel_width(_wheel_width)
	else:
		_width = sizes.values()[which]
		WayOptions.save_width(_width)


func _is(world: WayOptions.World) -> bool:
	return _world.selected == world


## Opens the scene of the world that is picked. Done once the loading screen has taken over.
func start() -> void:
	if _start.disabled:
		return
	_start.disabled = true
	_seed.apply() # A number still being typed counts.
	WayOptions.last_start = {&"seed": int(_seed.value), &"width": _find_sizes().values()[_size.selected],
		&"clouds": _clouds.button_pressed, &"trees": _trees.button_pressed,
		&"end_cap": _end_cap.button_pressed, &"roof": _roof.button_pressed, &"low_orbit": _low_orbit.button_pressed, &"world": _world.selected}
	var path: String = [main_scene, ring_scene, wheel_scene][_world.selected]
	var loading: WayLoadingScreen = loading_scene.instantiate()
	loading.standby = true
	get_tree().root.add_child(loading)
	for i: int in 2: # Let it show before the work starts.
		await get_tree().process_frame
	ResourceLoader.load_threaded_request(path)
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var packed: PackedScene = ResourceLoader.load_threaded_get(path) as PackedScene
	if packed == null:
		push_error("Title: could not open %s." % path)
		loading.queue_free()
		_start.disabled = false
		return
	await get_tree().process_frame
	var scene: Node = packed.instantiate()
	if scene.has_node("Loading"): # Its own, for when it is run by itself.
		scene.get_node("Loading").free()
	var way: WayWorld = scene.get_node("Way")
	var camera: Camera3D = scene.get_node_or_null("FlyCamera")
	_apply(way, camera)
	await get_tree().process_frame
	var tree: SceneTree = get_tree()
	tree.root.add_child(scene)
	if camera != null: # Another seed or size may have a hill there.
		camera.global_position = way.keep_inside(camera.global_position, 100.0)
	loading.begin(way)
	tree.current_scene = scene
	queue_free()


## What is off is never made, so it costs no loading time.
func _apply(way: WayWorld, camera: Camera3D) -> void:
	way.settings = way.settings.duplicate() if way.settings != null else WaySettings.new()
	way.settings.seed = int(_seed.value)
	if _is(WayOptions.World.WHEEL):
		_apply_wheel(way as WayWheel, camera)
	elif _is(WayOptions.World.WAY):
		way.end_cap = _end_cap.button_pressed
		var radius_before: float = way.settings.radius()
		way.settings.width = sizes.values()[_size.selected]
		if camera != null:
			var r: float = WayFrame.radius_of(camera.position)
			if r > 0.0:
				var moved: float = (r + way.settings.radius() - radius_before) / r
				camera.position *= Vector3(moved, moved, 1.0)
	for child: Node in way.get_children():
		if child is WayClouds:
			child.enabled = _clouds.button_pressed
		elif child is WayTrees and not _trees.button_pressed:
			child.forests = false
			child.hedgerows = false
	WayOptions.apply_detail(way)


## The camera keeps its place in the cut across the land, and the light looks as large, whatever the size.
func _apply_wheel(wheel: WayWheel, camera: Camera3D) -> void:
	var was: WayWheelSettings = wheel.settings.duplicate()
	wheel.settings.width = wheel_sizes.values()[_size.selected]
	var larger: float = wheel.settings.get_section() / was.get_section()
	if camera != null: # At the start the river banks are at 0.
		camera.position *= larger
		camera.calm_radius *= wheel.settings.width / was.width
		if camera.glider != null:
			camera.glider.air_launch_height *= larger
	for child: Node in wheel.get_children():
		if child is WayRingLight:
			child.ball_size *= wheel.settings.width / was.width
		elif child is WayWheelRoof:
			child.roof = _roof.button_pressed
		elif child is WayWheelSky:
			child.low_orbit = _low_orbit.button_pressed
		elif child is WayPhysics:
			child.fade_radius *= wheel.settings.width / was.width
		elif child is WaySound:
			child.hum_reach *= wheel.settings.width / was.width


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _options.visible:
		_options.close()


## The options page, which takes the place of the rest while it is open.
func _make_options() -> void:
	var holder: CenterContainer = CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_options = WayOptionsPage.new()
	holder.add_child(_options)
	var button: Button = %Options
	button.pressed.connect(func() -> void:
		_middle.hide()
		_options.open())
	_options.closed.connect(func() -> void:
		_middle.show()
		button.grab_focus())


## Sizes the writing to the window.
func _fit() -> void:
	var size_now: int = maxi(roundi(size.y * 0.03), 12)
	theme.default_font_size = size_now
	_name.add_theme_font_size_override("font_size", size_now * 4)
