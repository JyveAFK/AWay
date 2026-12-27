extends Control
## Onscreen controls for phones and tablets: a stick under the left thumb to move, dragging on the right to look, and
## buttons. It also keeps track of what you play with (WayControls.device): these show while that is touch, so using
## a gamepad or the keys puts them away, and touching the screen brings them back.

enum Show { AUTO, ALWAYS, NEVER }

@export var camera: Camera3D
@export var menu: CanvasLayer
@export var compass: WayGateCompass
## Auto: on phones and tablets from the start, unless there is a gamepad, and anywhere else once you touch the screen.
@export var show_controls: Show = Show.AUTO
## Radius of the stick, as a share of the shorter side of the screen.
@export_range(0.05, 0.3, 0.01) var stick_size: float = 0.14
## Radius of the buttons, the same way.
@export_range(0.03, 0.2, 0.005) var button_size: float = 0.075
## How far the view turns when you drag across the shorter side of the screen, in degrees, at a look sensitivity of 1.
@export_range(20.0, 360.0, 5.0) var look_degrees: float = 100.0
@export_range(0.1, 1.0, 0.05) var opacity: float = 0.7

const _DEAD: float = 0.12 # How far the thumb may be from the stick's middle, as a share of its radius.
const _LEFT: float = 0.45 # The share of the screen's width where the stick can be.
const _PIXEL: float = 0.0025 # Radians for one pixel of mouse movement (fly_camera.gd).
const _LOOK: StringName = &"look"
const _STICK: StringName = &"stick"

var _touches: Dictionary[int, StringName] = {} # What each finger is on.
var _middle: Vector2 = Vector2.ZERO # Of the stick, while it is held,
var _thumb: Vector2 = Vector2.ZERO # and where the thumb is from there, 1 = the edge.
var _mode: int = -1 # Flying, walking or gliding, to notice a change.
var _drawn: Array = [] # What it looked like when last drawn.


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	WayControls.release_touch()
	WayControls.device = WayControls.Device.KEYS
	if _is_handheld():
		WayControls.device = WayControls.Device.TOUCH if Input.get_connected_joypads().is_empty() else WayControls.Device.GAMEPAD
	visible = _is_wanted()


func _exit_tree() -> void:
	WayControls.release_touch()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED: # The menu is open: fingers let go without this hearing of it.
		_let_go()
		hide()
	elif what == NOTIFICATION_UNPAUSED:
		visible = _is_wanted()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_let_go()


func _is_handheld() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")


func _is_wanted() -> bool:
	return show_controls == Show.ALWAYS or (show_controls == Show.AUTO and WayControls.device == WayControls.Device.TOUCH)


func _process(_delta: float) -> void:
	var mode: int = 1 if camera.is_walking() else 2 if camera.is_gliding() else 0
	if mode != _mode: # Other buttons now.
		_mode = mode
		WayControls.touch_fast = false
		for finger: int in _touches:
			if _touches[finger] != _STICK and _touches[finger] != _LOOK:
				_touches[finger] = &""
		_update()
	var wanted: bool = _is_wanted()
	if wanted != visible:
		visible = wanted
		if not wanted:
			_let_go()
	var looks: Array = [_mode, _middle, _thumb, _touches.values(), WayControls.touch_fast, WayGateCompass.open, size]
	if visible and looks != _drawn:
		_drawn = looks
		queue_redraw()


func _input(event: InputEvent) -> void:
	_notice(event)
	if not visible: # The first touch only brings them up: you can't see yet what you would press.
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			_press(event.index, event.position)
		else:
			_touches.erase(event.index)
		_update()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		if _touches[event.index] == _STICK:
			_push(event.position)
			_update()
		elif _touches[event.index] == _LOOK:
			camera.turn_view(event.relative / _short() * deg_to_rad(look_degrees) / _PIXEL)


## Keeps WayControls.device up to date.
func _notice(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION: # A touch that Godot passes on as a mouse as well.
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		WayControls.device = WayControls.Device.TOUCH
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.4):
		WayControls.device = WayControls.Device.GAMEPAD
	elif event is InputEventKey or event is InputEventMouseButton:
		WayControls.device = WayControls.Device.KEYS


# ---------------------------------------------------------------- fingers

func _press(finger: int, at: Vector2) -> void:
	var buttons: Dictionary[StringName, Vector2] = _get_buttons()
	for button: StringName in buttons:
		if at.distance_to(buttons[button]) < _short() * button_size * 1.15:
			_touches[finger] = button
			_tap(button)
			return
	if at.x > size.x * _LEFT:
		_touches[finger] = _LOOK
	elif not _touches.values().has(_STICK):
		_touches[finger] = _STICK
		# It comes to the thumb, but stays on the screen.
		var r: float = _short() * stick_size
		var area: Rect2 = _safe_area().grow(-r)
		_middle = at.clamp(area.position, area.end)
		_push(at)


func _push(at: Vector2) -> void:
	_thumb = ((at - _middle) / (_short() * stick_size)).limit_length(1.0)


## What a button does as it goes down. Those you hold are up to _update().
func _tap(button: StringName) -> void:
	match button:
		&"Menu":
			menu.open()
		&"Gates":
			compass.toggle()
		&"Walk", &"Fly":
			camera.change_walking()
		&"Glide":
			camera.set_gliding(true)
		&"Fast", &"Run":
			WayControls.touch_fast = not WayControls.touch_fast


func _update() -> void:
	var held: Array[StringName] = _touches.values()
	if not held.has(_STICK):
		_thumb = Vector2.ZERO
	var push: Vector2 = _thumb.normalized() * clampf(inverse_lerp(_DEAD, 1.0, _thumb.length()), 0.0, 1.0)
	WayControls.touch_move = Vector2(push.x, -push.y)
	WayControls.touch_lift = float(held.has(&"Up")) - float(held.has(&"Down"))
	WayControls.touch_jump = held.has(&"Jump")
	WayControls.touch_looking = held.has(_LOOK)


func _let_go() -> void:
	_touches.clear()
	_thumb = Vector2.ZERO
	WayControls.release_touch()


# ---------------------------------------------------------------- looks

func _short() -> float:
	return maxf(minf(size.x, size.y), 1.0)


## The screen without its notch and rounded corners.
func _safe_area() -> Rect2:
	var all: Rect2 = Rect2(Vector2.ZERO, size)
	if not OS.has_feature("mobile"):
		return all
	var safe: Rect2 = get_viewport().get_screen_transform().affine_inverse() * Rect2(DisplayServer.get_display_safe_area())
	return all.intersection(safe) if safe.has_area() and all.intersects(safe) else all


## The buttons there are now, and their middles.
func _get_buttons() -> Dictionary[StringName, Vector2]:
	var r: float = _short() * button_size
	var area: Rect2 = _safe_area().grow(-r * 1.6)
	var low: Vector2 = area.end
	var high: Vector2 = Vector2(area.end.x, area.position.y)
	var step: float = r * 2.4
	var buttons: Dictionary[StringName, Vector2] = {
		&"Menu": high,
		&"Glide": high - Vector2(step, 0.0),
		(&"Walk" if _mode == 0 else &"Fly"): high - Vector2(step * 2.0, 0.0),
	}
	if compass != null and compass.is_offered():
		buttons[&"Gates"] = high - Vector2(step * 3.0, 0.0)
	if _mode == 0:
		buttons[&"Down"] = low
		buttons[&"Up"] = low - Vector2(0.0, step)
		buttons[&"Fast"] = low - Vector2(step, 0.0)
	elif _mode == 1:
		buttons[&"Jump"] = low
		buttons[&"Run"] = low - Vector2(step, 0.0)
	return buttons


## How far down from the top the row of buttons there reaches.
func get_top_row() -> float:
	return _safe_area().position.y + _short() * button_size * 2.8


func _draw() -> void:
	var font: Font = get_theme_default_font()
	var r: float = _short() * button_size
	var letters: int = maxi(roundi(r * 0.55), 8)
	var buttons: Dictionary[StringName, Vector2] = _get_buttons()
	var held: Array[StringName] = _touches.values()
	for button: StringName in buttons:
		var at: Vector2 = buttons[button]
		_ring(at, r, held.has(button) or (WayControls.touch_fast and button in [&"Fast", &"Run"]) or (WayGateCompass.open and button == &"Gates"))
		var baseline: Vector2 = at + Vector2(-r, (font.get_ascent(letters) - font.get_descent(letters)) * 0.5)
		@warning_ignore("integer_division")
		draw_string_outline(font, baseline, button, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, letters, maxi(letters / 5, 2), Color(0.0, 0.0, 0.0, opacity * 0.6))
		draw_string(font, baseline, button, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, letters, Color(1.0, 1.0, 1.0, opacity))
	var big: float = _short() * stick_size
	var area: Rect2 = _safe_area().grow(-big * 1.4)
	var middle: Vector2 = _middle if held.has(_STICK) else Vector2(area.position.x, area.end.y)
	_ring(middle, big, false)
	_ring(middle + _thumb * big, big * 0.42, held.has(_STICK))


## White with a dark edge, so that it shows on snow and on dark woods. Fuller while held.
func _ring(at: Vector2, r: float, held: bool) -> void:
	var line: float = maxf(r * 0.05, 1.5)
	draw_circle(at, r, Color(0.0, 0.0, 0.0, opacity * 0.25))
	if held:
		draw_circle(at, r, Color(1.0, 1.0, 1.0, opacity * 0.5))
	draw_arc(at, r + line, 0.0, TAU, 48, Color(0.0, 0.0, 0.0, opacity * 0.4), line, true)
	draw_arc(at, r, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, opacity), line, true)
