class_name WayOptionsPage
extends PanelContainer
## The options page, opened from the title page and from the Escape menu. What you change is kept in
## WayOptions, used at once and saved. Something new goes in WayOptions.DEFAULTS, _ready() here, and
## _apply() in game_menu.gd if it is about the Way itself.

## An option was changed, and is in WayOptions.
signal changed(key: StringName)
signal closed

const _SAVE_AFTER: float = 0.5 # Seconds after the last change, so dragging a slider is one save.

var _back: Button
var _refresh: Array[Callable] = [] # One for each option: shows what it is now.
var _controls: Array[Control] = [] # What you set things with, all as wide,
var _values: Array[Label] = [] # and the values beside the sliders.
var _columns: BoxContainer
var _refreshing: bool = false
var _unsaved: float = 0.0 # Seconds until it is saved. 0 = nothing to save.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = make_theme()
	add_theme_stylebox_override("panel", make_card())
	var rows: VBoxContainer = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	add_child(rows)
	_columns = BoxContainer.new()
	_columns.add_theme_constant_override("separation", 40)
	rows.add_child(_columns)

	var sound: GridContainer = _add_group(_add_column(), "Sound")
	_add_switch(sound, "Sound", &"sound")
	_add_slider(sound, "Master", &"master_volume", 0.0, 1.0)
	_add_slider(sound, "Glider wind", &"wind_volume", 0.0, 1.0)
	_add_slider(sound, "Hum and gates", &"hum_volume", 0.0, 1.0)
	_add_slider(sound, "Water", &"water_volume", 0.0, 1.0)
	var controls: GridContainer = _add_group(sound.get_parent(), "Controls")
	_add_slider(controls, "Look sensitivity", &"look_sensitivity", 0.2, 3.0)
	_add_switch(controls, "Glider: W up, S down", &"invert_pitch")

	var view: GridContainer = _add_group(_add_column(), "View")
	if WayAutoQuality.is_offered():
		_add_switch(view, "Automatic quality", &"auto_quality")
	_add_list(view, "Cloud quality", &"cloud_quality", ["Low", "Medium", "High"])
	var heights: Vector2 = WayOptions.RANGES[&"cloud_height"]
	_add_slider(view, "Cloud height", &"cloud_height", heights.x, heights.y, 100.0, "%d m", 1.0)
	_add_list(view, "Detail", &"detail", ["Low", "Medium", "High"])
	_add_slider(view, "Render scale", &"render_scale", 0.3, 1.0)
	_add_switch(view, "Smooth edges", &"smooth_edges")
	_add_list(view, "Glider camera", &"glider_camera", ["Close", "Medium", "Far"])
	if WayOptions.can_fill_screen():
		_add_switch(view, "Fullscreen", &"fullscreen")
	var start: GridContainer = _add_group(view.get_parent(), "At the start")
	_add_switch(start, "Autoplay flight", &"autoplay")

	var note: Label = Label.new()
	note.text = "Detail and autoplay count from the next Start.\nA lower render scale, or no smooth edges, is faster."
	if WayAutoQuality.is_offered():
		note.text = "Detail and autoplay count from the next Start. Automatic quality sets cloud quality, render scale and smooth edges, except those you pick. Switch it off and on again to hand them all back."
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.modulate.a = 0.7
	rows.add_child(note)
	_back = Button.new()
	_back.text = "   Back   "
	_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back.pressed.connect(close)
	rows.add_child(_back)
	get_viewport().size_changed.connect(_fit)
	_fit()
	hide()


func _exit_tree() -> void:
	_save()


func _process(delta: float) -> void:
	if _unsaved > 0.0:
		_unsaved -= delta
		if _unsaved <= 0.0:
			_save()


func open() -> void:
	if WayOptions.is_chosen(&"fullscreen"): # The system has ways of its own to change it.
		WayOptions.choose(&"fullscreen", WayOptions.is_fullscreen(get_window()))
	_show_all()
	show()
	_back.grab_focus()


func _show_all() -> void:
	_refreshing = true
	for show_now: Callable in _refresh:
		show_now.call()
	_refreshing = false


func close() -> void:
	_save()
	hide()
	closed.emit()


## The look of a card for a menu, shared with the Escape menu.
static func make_card() -> StyleBoxFlat:
	var card: StyleBoxFlat = StyleBoxFlat.new()
	card.bg_color = Color(0.06, 0.08, 0.11, 0.88)
	card.set_corner_radius_all(12)
	card.set_content_margin_all(24.0)
	return card


## The same for what is on the card: buttons and sliders that stand out from it.
static func make_theme() -> Theme:
	var made: Theme = Theme.new()
	for look: Array in [["normal", 0.12], ["hover", 0.22], ["pressed", 0.16], ["hover_pressed", 0.22]]:
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.bg_color = Color(1.0, 1.0, 1.0, look[1])
		box.set_corner_radius_all(4)
		box.set_content_margin_all(6.0)
		for kind: String in ["Button", "OptionButton"]:
			made.set_stylebox(look[0], kind, box)
	var track: StyleBoxFlat = StyleBoxFlat.new()
	track.bg_color = Color(1.0, 1.0, 1.0, 0.18)
	track.set_corner_radius_all(4)
	track.content_margin_top = 4.0
	track.content_margin_bottom = 4.0
	made.set_stylebox("slider", "HSlider", track)
	return made


func _save() -> void:
	if _unsaved != 0.0:
		_unsaved = 0.0
		WayOptions.save()


func _change(key: StringName, value: Variant) -> void:
	if _refreshing:
		return
	WayOptions.choose(key, value)
	if key == &"auto_quality":
		WayAutoQuality.switch(value)
		_show_all()
	WayOptions.apply_to_window(get_window())
	_unsaved = _SAVE_AFTER
	changed.emit(key)
	if key == &"auto_quality":
		for other: StringName in WayAutoQuality.KEYS:
			changed.emit(other)


## Sizes the writing to the window: two columns side by side, or one above the other in a narrow window.
func _fit() -> void:
	var window: Vector2 = get_viewport_rect().size
	_columns.vertical = window.x < window.y
	var across: float = 0.036 if _columns.vertical else 0.018
	var down: float = 0.0165 if _columns.vertical else 0.03 # So that Back still fits below it all.
	_columns.add_theme_constant_override("separation", 16 if _columns.vertical else 40)
	var size_now: int = maxi(roundi(minf(window.x * across, window.y * down)), 10)
	theme.default_font_size = size_now
	for control: Control in _controls:
		control.custom_minimum_size.x = size_now * 8.0
	for value: Label in _values:
		value.custom_minimum_size.x = size_now * 3.2


# ---------------------------------------------------------------- making the rows

func _add_column() -> VBoxContainer:
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns.add_child(column)
	return column


## A heading with rows of three under it: the name, what you set it with, and its value.
func _add_group(column: Node, heading: String) -> GridContainer:
	var label: Label = Label.new()
	label.text = heading
	label.modulate = Color(1.0, 0.85, 0.55)
	column.add_child(label)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	column.add_child(grid)
	return grid


## Fills one row. Gives back the label for its value.
func _add_row(grid: GridContainer, called: String, control: Control) -> Label:
	var label: Label = Label.new()
	label.text = called
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(label)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(control)
	_controls.append(control)
	var value: Label = Label.new()
	grid.add_child(value)
	_values.append(value)
	return value


## The value beside it is written as `says`, after multiplying it by `times`.
func _add_slider(grid: GridContainer, called: String, key: StringName, from: float, to: float, step: float = 0.05, says: String = "%d%%", times: float = 100.0) -> void:
	var slider: HSlider = HSlider.new()
	slider.min_value = from
	slider.max_value = to
	slider.step = step
	var value: Label = _add_row(grid, called, slider)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slider.value_changed.connect(func(now: float) -> void:
		value.text = says % roundi(now * times)
		_change(key, now))
	slider.name = key
	_refresh.append(func() -> void:
		slider.value = WayOptions.read(key)
		value.text = says % roundi(slider.value * times))


## A button that says On or Off: a box without its tick is hard to see on a dark card.
func _add_switch(grid: GridContainer, called: String, key: StringName) -> void:
	var button: Button = Button.new()
	button.name = key
	button.toggle_mode = true
	button.text = "Off"
	_add_row(grid, called, button)
	button.toggled.connect(func(on: bool) -> void:
		button.text = "On" if on else "Off"
		_change(key, on))
	_refresh.append(func() -> void: button.button_pressed = WayOptions.read(key))


func _add_list(grid: GridContainer, called: String, key: StringName, names: Array[String]) -> void:
	var list: OptionButton = OptionButton.new()
	list.name = key
	for each: String in names:
		list.add_item(each)
	_add_row(grid, called, list)
	list.item_selected.connect(func(which: int) -> void: _change(key, which))
	_refresh.append(func() -> void: list.select(WayOptions.read(key)))
