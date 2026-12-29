extends CanvasLayer
## The menu on Escape, or Start on a gamepad: pauses the game, and offers to go on, the options, the About page, and the title page for
## another seed or size. It also puts the options (WayOptions) to use on the Way and what flies in it.
##
## A browser keeps Escape to itself while the mouse is held for looking about, and lets go of the mouse.
## So that opens the menu too.

@export var way: WayWorld
@export var camera: Camera3D
@export var glider: CharacterBody3D
@export var autoplay: Node
@export_file("*.tscn") var title_scene: String = "res://demo/title.tscn"

const _SAME_PRESS: int = 400 # Milliseconds in which Escape and losing the mouse are one and the same.

var _root: Control
var _card: PanelContainer
var _resume: Button
var _options: WayOptionsPage
var _about: WayAboutPage
var _clouds: WayClouds
var _held: bool = false # The mouse was held by the window a frame ago.
var _lost_at: int = -_SAME_PRESS # When the mouse was let go of.
var _wind_db: float = 0.0 # As the scene has them.
var _hum_db: float = 0.0
var _water_db: float = 0.0
var _gate_db: float = 0.0
var _trip_db: float = 0.0
var _view_distance: float = 0.0
var _view_height: float = 0.0


func _ready() -> void:
	layer = 50 # Under the loading screen.
	process_mode = Node.PROCESS_MODE_ALWAYS
	WayControls.add_menu_buttons()
	_make_menu()
	for child: Node in way.get_children():
		if child is WayClouds:
			_clouds = child
			WayOptions.in_scene[&"cloud_height"] = _clouds.cloud_height
	if way.sound != null:
		WayOptions.in_scene[&"sound"] = way.sound.enabled
		_wind_db = way.sound.wind_db
		_hum_db = way.sound.hum_db
		_water_db = way.sound.water_db
		_gate_db = way.sound.gate_db
		_trip_db = way.sound.trip_db
	if glider != null:
		_view_distance = glider.view_distance
		_view_height = glider.view_height
	WayOptions.apply_to_window(get_window())
	for key: StringName in WayOptions.DEFAULTS:
		if WayOptions.is_chosen(key):
			_apply(key)
	if WayAutoQuality.is_offered():
		var auto: WayAutoQuality = WayAutoQuality.new()
		auto.name = "AutoQuality"
		auto.clouds = _clouds
		add_child(auto)


func _process(_delta: float) -> void:
	var held: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if _held and not held and camera != null and camera.is_looking():
		_lost_at = Time.get_ticks_msec()
		open()
	_held = held


func _unhandled_input(event: InputEvent) -> void:
	var asked: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	if event is InputEventJoypadButton and event.pressed: # B only goes back.
		asked = event.button_index == JOY_BUTTON_START or (event.button_index == JOY_BUTTON_B and is_open())
	if not asked:
		return
	if Time.get_ticks_msec() - _lost_at < _SAME_PRESS:
		return
	get_viewport().set_input_as_handled()
	if _options.visible:
		_options.close()
	elif _about.visible:
		_about.close()
	elif is_open():
		resume()
	else:
		open()


func is_open() -> bool:
	return _root.visible


## Pauses the game and shows the menu. Not while something else has it paused, such as the loading screen.
func open() -> void:
	if is_open() or get_tree().paused:
		return
	get_tree().paused = true
	if camera != null:
		camera.set_looking(false)
	if _clouds != null:
		_clouds.process_mode = Node.PROCESS_MODE_ALWAYS # They are drawn for the size of the window, which may change.
	_root.show()
	_show_card()


func resume() -> void:
	if not is_open():
		return
	_root.hide()
	if _clouds != null:
		_clouds.process_mode = Node.PROCESS_MODE_INHERIT
	get_tree().paused = false


func back_to_title() -> void:
	resume()
	get_tree().change_scene_to_file(title_scene)


func _open_options() -> void:
	if _clouds != null: # K changes it as well.
		WayOptions.notice_clouds(_clouds)
	if way.sound != null: # So that you hear what the sliders do.
		way.sound.process_mode = Node.PROCESS_MODE_ALWAYS
	_card.hide()
	_options.open()


func _open_about() -> void:
	_card.hide()
	_about.open()


func _show_card() -> void:
	if way.sound != null:
		way.sound.process_mode = Node.PROCESS_MODE_INHERIT
	_card.show()
	_resume.grab_focus()


## Puts one option to use. What only counts from the next Start is up to the title page.
func _apply(key: StringName) -> void:
	var value: Variant = WayOptions.read(key)
	match key:
		&"sound":
			if way.sound != null:
				way.sound.enabled = value
		&"wind_volume":
			if way.sound != null:
				way.sound.wind_db = _wind_db + linear_to_db(value)
		&"hum_volume":
			if way.sound != null:
				way.sound.hum_db = _hum_db + linear_to_db(value)
				way.sound.gate_db = _gate_db + linear_to_db(value)
				way.sound.trip_db = _trip_db + linear_to_db(value)
		&"water_volume":
			if way.sound != null:
				way.sound.water_db = _water_db + linear_to_db(value)
		&"cloud_quality":
			if _clouds != null:
				_clouds.quality = value
		&"cloud_height":
			if _clouds != null:
				_clouds.cloud_height = value
		&"glider_camera":
			if glider != null:
				glider.view_distance = _view_distance * WayOptions.GLIDER_CAMERAS[value]
				glider.view_height = _view_height * WayOptions.GLIDER_CAMERAS[value]
		&"look_sensitivity":
			if camera != null:
				camera.look_sensitivity = value
		&"invert_pitch":
			if glider != null:
				glider.invert_pitch = value
		&"autoplay":
			if autoplay != null:
				autoplay.enabled = value


func _on_changed(key: StringName) -> void:
	_apply(key)


# ---------------------------------------------------------------- one-off setup

func _make_menu() -> void:
	_root = Control.new()
	_root.theme = WayOptionsPage.make_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var middle: CenterContainer = CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(middle)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", WayOptionsPage.make_card())
	middle.add_child(_card)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	_card.add_child(rows)
	var heading: Label = Label.new()
	heading.text = "Paused"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(heading)
	_resume = _add_button(rows, "Resume", resume)
	_add_button(rows, "Options", _open_options)
	_add_button(rows, "About", _open_about)
	_add_button(rows, "Back to title page", back_to_title)
	_options = WayOptionsPage.new()
	middle.add_child(_options)
	_options.changed.connect(_on_changed)
	_options.closed.connect(_show_card)
	_about = WayAboutPage.new()
	middle.add_child(_about)
	_about.closed.connect(_show_card)
	_root.resized.connect(_fit)
	_fit()
	_root.hide()


func _add_button(rows: VBoxContainer, says: String, does: Callable) -> Button:
	var button: Button = Button.new()
	button.text = "   %s   " % says
	button.pressed.connect(does)
	rows.add_child(button)
	return button


## Sizes the writing to the window.
func _fit() -> void:
	_root.theme.default_font_size = maxi(roundi(minf(_root.size.y, _root.size.x) * 0.03), 12)
