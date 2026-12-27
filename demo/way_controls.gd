class_name WayControls
extends RefCounted
## What moves you, whatever it comes from: the keys, a gamepad or the sticks built into a handheld, and the
## onscreen controls (touch_controls.gd). Flying, walking and gliding all ask here. All static.
##
## Gamepad: left stick or D-pad moves, right stick looks, the triggers go up and down (or turn the glider flat),
## A jumps, the right shoulder button or pressing the left stick goes fast. The other buttons are handled where their
## keys are: Y to walk or fly and X to glide in fly_camera.gd, Start in game_menu.gd and Back in gate_compass.gd.

enum Device { KEYS, GAMEPAD, TOUCH }

const _DEAD: float = 0.2 # How far a stick may be from its middle and still count as let go.
const _PADS: int = 8 # Gamepads that are read. One that is not there reads as let go.
const _TRIGGER_DEAD: float = 0.15
const _MOVE_KEYS: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E]
const _MOVE_BUTTONS: Array[JoyButton] = [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]

## What was used last. The onscreen controls keep it up to date.
static var device: Device = Device.KEYS

# What the onscreen controls are doing.
static var touch_move: Vector2 = Vector2.ZERO # To the right and ahead.
static var touch_lift: float = 0.0
static var touch_fast: bool = false
static var touch_jump: bool = false
static var touch_looking: bool = false # A finger is held for looking about.


## To the right and ahead, each from -1 to 1.
static func move() -> Vector2:
	var by: Vector2 = touch_move
	by.x += _keys(KEY_A, KEY_D) + _buttons(JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT)
	by.y += _keys(KEY_S, KEY_W) + _buttons(JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_UP)
	var stick: Vector2 = _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	return (by + Vector2(stick.x, -stick.y)).clamp(-Vector2.ONE, Vector2.ONE)


## Up (1) and down (-1). For the glider, turning flat to the right and left.
static func lift() -> float:
	var by: float = touch_lift + _keys(KEY_Q, KEY_E)
	for pad: int in _PADS:
		by += _trigger(pad, JOY_AXIS_TRIGGER_RIGHT) - _trigger(pad, JOY_AXIS_TRIGGER_LEFT)
	return clampf(by, -1.0, 1.0)


static func is_fast() -> bool:
	return touch_fast or Input.is_key_pressed(KEY_SHIFT) or _is_pressed(JOY_BUTTON_RIGHT_SHOULDER) or _is_pressed(JOY_BUTTON_LEFT_STICK)


static func is_jumping() -> bool:
	return touch_jump or Input.is_key_pressed(KEY_SPACE) or _is_pressed(JOY_BUTTON_A)


## The right stick: right and down, gentle near its middle.
static func look() -> Vector2:
	var stick: Vector2 = _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	return stick * stick.length()


## Whether anything that moves you is being used. Looking about, going fast and jumping are not that.
static func is_moving() -> bool:
	return move() != Vector2.ZERO or lift() != 0.0


## Whether this event is a movement key or the D-pad going down, however shortly.
static func is_move_press(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and event.keycode in _MOVE_KEYS
	return event is InputEventJoypadButton and event.pressed and event.button_index in _MOVE_BUTTONS


## Godot leaves pressing buttons with a gamepad to each project: A presses and B goes back, on every page.
static func add_menu_buttons() -> void:
	for pair: Array in [[&"ui_accept", JOY_BUTTON_A], [&"ui_cancel", JOY_BUTTON_B]]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = pair[1]
		event.device = -1 # Any.
		if not InputMap.action_has_event(pair[0], event):
			InputMap.action_add_event(pair[0], event)


## Lets go of everything on the screen.
static func release_touch() -> void:
	touch_move = Vector2.ZERO
	touch_lift = 0.0
	touch_fast = false
	touch_jump = false
	touch_looking = false


static func _keys(less: Key, more: Key) -> float:
	return float(Input.is_key_pressed(more)) - float(Input.is_key_pressed(less))


static func _buttons(less: JoyButton, more: JoyButton) -> float:
	return float(_is_pressed(more)) - float(_is_pressed(less))


static func _is_pressed(button: JoyButton) -> bool:
	for pad: int in _PADS:
		if Input.is_joy_button_pressed(pad, button):
			return true
	return false


static func _trigger(pad: int, axis: JoyAxis) -> float:
	return clampf(inverse_lerp(_TRIGGER_DEAD, 1.0, Input.get_joy_axis(pad, axis)), 0.0, 1.0)


## The stick pushed furthest, of all the gamepads there are.
static func _stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	var furthest: Vector2 = Vector2.ZERO
	for pad: int in _PADS:
		var stick: Vector2 = Vector2(Input.get_joy_axis(pad, x), Input.get_joy_axis(pad, y))
		if stick.length() > furthest.length():
			furthest = stick
	return furthest.normalized() * clampf(inverse_lerp(_DEAD, 1.0, furthest.length()), 0.0, 1.0)
