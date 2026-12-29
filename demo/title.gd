extends Control
## The title page: the project's name, which world, the seed, the size, what is on or off,
## Start, the options and the About page. It is small, so it shows almost at once. Start puts the loading screen up, and WayOpener opens the
## scene with these choices.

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

## The web build: lighter settings to start with, and the desktop's light. AUTO = on by itself in a browser. ON = on the desktop too, to
## try it there. OFF = browsers get the same as the desktop. Players can still change the options, and what they pick is kept.
enum WebBuild { AUTO, ON, OFF }
@export_group("Web build")
@export var web_build: WebBuild = WebBuild.AUTO
## Off also saves making the sounds while loading. They are made when a player switches them on.
@export var web_sound: bool = false
## The light and colours of Forward+ in the Compatibility renderer, which browsers use. With ON on the desktop, it only shows if you
## run with --rendering-method gl_compatibility.
@export var web_match_desktop_light: bool = true
@export var web_cloud_quality: WayClouds.Quality = WayClouds.Quality.LOW
## How far you see, how far off the land is fine, and how many trees.
@export var web_detail: WayOptions.Detail = WayOptions.Detail.LOW
@export_range(0.3, 1.0, 0.05) var web_render_scale: float = 0.8
## Smoothing the edges of things (MSAA) costs more than anything else here.
@export var web_smooth_edges: bool = false
## Changes the cloud quality, render scale and smooth edges while you play: less when frames are slow, more when there is room. They are then only where it
## starts. What a player picks on the options page stays as it is. Off = they stay as set here.
@export var web_auto_quality: bool = true
## The frame rate it tries to hold.
@export_range(20, 120, 1, "suffix:fps") var web_target_fps: int = 60
## It never goes below this render scale.
@export_range(0.3, 1.0, 0.05) var web_lowest_render_scale: float = 0.5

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
var _about: WayAboutPage
var _width: float = 0.0 # The size picked for the Way,
var _wheel_width: float = 8000.0 # and for the wheel station.


func _ready() -> void:
	WayControls.add_menu_buttons()
	_use_web_build()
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
	_make_pages()
	resized.connect(_fit)
	_fit()
	_start.grab_focus()


func _use_web_build() -> void:
	var on: bool = web_build == WebBuild.ON or (web_build == WebBuild.AUTO and OS.has_feature("web"))
	WayOptions.starting.clear()
	WayAutoQuality.clear()
	WayOptions.match_desktop_light = on and web_match_desktop_light
	WayTimings.forced = on
	if on:
		WayOptions.starting = {&"sound": web_sound, &"cloud_quality": web_cloud_quality, &"detail": web_detail,
			&"render_scale": web_render_scale, &"smooth_edges": web_smooth_edges, &"auto_quality": web_auto_quality}
		WayAutoQuality.set_up(float(web_target_fps), minf(web_lowest_render_scale, web_render_scale))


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
	WayTimings.start("Start pressed")
	var path: String = [main_scene, ring_scene, wheel_scene][_world.selected]
	var loading: WayLoadingScreen = loading_scene.instantiate()
	loading.standby = true
	get_tree().root.add_child(loading)
	for i: int in 2: # Let it show before the work starts.
		await get_tree().process_frame
	var opener: WayOpener = WayOpener.new()
	loading.add_child(opener)
	if not await opener.open(path, WayOptions.last_start):
		loading.queue_free()
		_start.disabled = false
		return
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _options.visible:
			_options.close()
		elif _about.visible:
			_about.close()


## The options and the About page. Either takes the place of the rest while it is open.
func _make_pages() -> void:
	var holder: CenterContainer = CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_options = WayOptionsPage.new()
	holder.add_child(_options)
	_about = WayAboutPage.new()
	holder.add_child(_about)
	_link_page(%Options, _options.open, _options.closed)
	_link_page(%About, _about.open, _about.closed)


func _link_page(button: Button, open: Callable, closed: Signal) -> void:
	button.pressed.connect(func() -> void:
		_middle.hide()
		open.call())
	closed.connect(func() -> void:
		_middle.show()
		button.grab_focus())


## Sizes the writing to the window.
func _fit() -> void:
	var size_now: int = maxi(roundi(size.y * 0.03), 12)
	theme.default_font_size = size_now
	_name.add_theme_font_size_override("font_size", size_now * 4)
