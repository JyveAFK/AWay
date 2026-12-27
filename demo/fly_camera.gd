extends Camera3D
## Free-flight camera for the demo. Right mouse button (or Tab) to look, WASD to fly,
## Q/E down/up, Z/C roll, Shift to go fast, mouse wheel to change speed, G for feet to the wall,
## F to walk (see walker.gd) and L to glide (see glider.gd): both borrow this camera and its looking about.
## Gamepads and touch: see way_controls.gd. Here, Y is F and X is L.

@export var way: WayWorld
## Takes over from flying when you press F.
@export var walker: CharacterBody3D
## Takes over when you press L.
@export var glider: CharacterBody3D
@export var speed: float = 300.0
@export var boost: float = 8.0
@export var min_clearance: float = 3.0
## Keep the camera's feet towards the nearest wall: it levels itself, and flying round the tube
## follows the curve of the land. Off = nothing turns the camera but you.
@export var feet_to_wall: bool = true
## Metres from the centre line where that has no effect, so nothing spins as you cross it. It
## comes in gradually, and is at full strength three times as far out.
@export var calm_radius: float = 500.0
## How quickly the camera levels itself. Higher = quicker.
@export var level_rate: float = 1.6
## How far the view turns with the mouse, here and while walking and gliding. 1 = as usual.
@export_range(0.1, 5.0, 0.05) var look_sensitivity: float = 1.0
## Share of the distance to the ground, walls and roof nearer than which nothing is drawn. The Ringworld uses it: seeing so far, the
## Compatibility renderer would otherwise draw things through each other. 0 = `near` stays as it is.
@export_range(0.0, 0.2, 0.005) var near_share: float = 0.0

const _LOOK: float = 0.0025
const _STICK_LOOK: float = 800.0 # A gamepad's stick, pushed all the way, turns the view like this many pixels a second.
const _STEEPEST: float = 0.05 # Closest the view may get to straight up or down, in radians.

## Something the person flying should know, to show for a moment.
signal said(text: String)

## Flies the camera in place of the controls while it is set, and is told where you look: see autoplay.gd.
var autopilot: Node

var _near: float = 1.0 # As the scene has it.
var _looking: bool = false
var _walking: bool = false
var _gliding: bool = false


func _ready() -> void:
	_near = near
	if way != null:
		far = maxf(far, way.get_view_distance() * 1.5) # In a wide tube you see further. (The corners of the view are further off than its middle.)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			set_looking(event.pressed)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			speed *= 1.25
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			speed /= 1.25
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			set_looking(not _looking)
		elif event.keycode == KEY_G:
			feet_to_wall = not feet_to_wall
		elif event.keycode == KEY_F:
			change_walking()
		elif event.keycode == KEY_L and glider != null:
			set_gliding(true)
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_Y:
			change_walking()
		elif event.button_index == JOY_BUTTON_X and glider != null:
			set_gliding(true)
	elif event is InputEventMouseMotion and _looking:
		turn_view(event.relative)


## Looks about, by pixels of mouse movement or what comes to the same, whatever is flying the camera.
func turn_view(by: Vector2) -> void:
	by *= look_sensitivity
	if _gliding:
		glider.look(by)
	elif autopilot != null and not _walking:
		autopilot.look(by)
	else:
		look(by)


## Holds the mouse for looking about, or lets go of it.
func set_looking(on: bool) -> void:
	_looking = on
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


## From flying to walking, and from walking or gliding to flying.
func change_walking() -> void:
	if _gliding:
		set_gliding(false)
	elif walker != null:
		set_walking(not _walking)


## Changes between walking and flying. Outside a wheel station there is nothing to walk on.
func set_walking(on: bool) -> void:
	if on and not way.has_ground(glider.global_position if _gliding else global_position):
		said.emit("There is nothing to walk on out here")
		return
	if on and _gliding:
		var up: Vector3 = glider.global_basis.y
		set_gliding(false)
		global_position = glider.global_position + up # Down from the glider, not from behind it.
	_walking = on
	if on:
		walker.start()
	else:
		walker.stop()


func is_walking() -> bool:
	return _walking


## Launches the glider: from your feet when walking, otherwise from the city, or from the air where there is none. Off = flying freely
## from where the glider was.
func set_gliding(on: bool) -> void:
	if glider == null:
		return
	if on:
		var feet: Vector3 = walker.global_position if _walking else Vector3.ZERO
		var on_foot: bool = _walking
		if _walking:
			set_walking(false)
		_gliding = true
		if on_foot:
			glider.launch_from_feet(feet)
		else:
			glider.launch_from_city()
	else:
		_gliding = false
		glider.stop()


## Goes on as after a trip through a gate: walking with the feet here, or gliding from here. Set the way you look first. up = the glider's own.
func go_on_walking(feet: Vector3, velocity: Vector3) -> void:
	global_position = feet
	_walking = true
	walker.start()
	walker.velocity = velocity


func go_on_gliding(p: Vector3, velocity: Vector3, up: Vector3, bank: float) -> void:
	_gliding = true
	glider.launch(p, velocity, up, velocity.length())
	glider.bank = bank


func is_gliding() -> bool:
	return _gliding


## Whether the mouse is held for looking about.
func is_looking() -> bool:
	return _looking


## The same, or a finger or a gamepad's stick is.
func is_looking_about() -> bool:
	return _looking or WayControls.touch_looking or WayControls.look() != Vector2.ZERO


## How strongly the feet are held towards the wall here: 0 near the centre line and out in space, 1 well away.
func hold() -> float:
	if _walking:
		return 1.0
	if not feet_to_wall:
		return 0.0
	var share: float = way.get_pull_share(global_position) if way != null else 1.0
	return smoothstep(calm_radius, calm_radius * 3.0, WayFrame.radius_of(global_position, _centre())) * share


## Where the centre line is in the scene: its x and y.
func _centre() -> Vector2:
	return way.get_centre() if way != null else Vector2.ZERO


## Up here for levelling: the walker's, which turns over in the city, or towards the centre line.
func _up_at(p: Vector3) -> Vector3:
	return walker.up_direction if _walking else WayFrame.up_at(p, global_basis.y, _centre())


## Turns the view by a mouse movement.
func look(by: Vector2) -> void:
	var held: float = hold()
	var up: Vector3 = _up_at(global_position)
	# Turn about the ground's up where the feet are held, and about the camera's own where not.
	# Hanging upside down, its own counts the other way.
	var axis: Vector3 = global_basis.y.lerp(up * (1.0 if global_basis.y.dot(up) >= 0.0 else -1.0), held).normalized()
	global_basis = Basis(axis, -by.x * _LOOK) * global_basis
	var tilt: float = -by.y * _LOOK
	if held > 0.5 and global_basis.y.dot(up) > 0.0:
		var pitch: float = (-global_basis.z).angle_to(up) # 0 = looking straight up.
		tilt = clampf(tilt, minf(pitch - PI + _STEEPEST, 0.0), maxf(pitch - _STEEPEST, 0.0))
	global_basis = (Basis(global_basis.x, tilt) * global_basis).orthonormalized()


## Moves by an offset in scene space, turning with the land where the feet are held.
func fly(offset: Vector3, delta: float) -> void:
	var before: Vector3 = global_position
	var held: float = hold()
	var after: Vector3 = before + offset
	if held > 0.0:
		# The part of the move that goes around the tube follows the curve, so level flight keeps
		# its height instead of running into the rising land.
		var above: Vector3 = WayFrame.up_at(before, Vector3.UP, _centre())
		var r: float = WayFrame.radius_of(before, _centre())
		var around: float = offset.dot(Vector3(above.y, -above.x, 0.0))
		after = after.lerp(WayFrame.point(WayFrame.angle_of(before, _centre()) + around / r, r - offset.dot(above), after.z, _centre()), held)
	if way != null:
		after = way.keep_inside(way.ease_move(before, after, min_clearance), min_clearance)
		if way.gates != null:
			after = way.gates.stop_move(before, after, min_clearance)
	move_to(after, delta)


## Puts the camera somewhere near, turning it with the land and levelling it where the feet are held.
func move_to(p: Vector3, delta: float) -> void:
	var before: Vector3 = global_position
	global_position = p
	var held: float = hold()
	if held <= 0.0:
		return
	var turned: float = angle_difference(WayFrame.angle_of(before, _centre()), WayFrame.angle_of(global_position, _centre()))
	global_basis = Basis(Vector3.BACK, turned * held) * global_basis
	# Level out: roll about the view until the camera's right-hand side is level with the ground.
	# Looking straight up or down there is no level, so it eases off.
	var up: Vector3 = _up_at(global_position)
	var ahead: Vector3 = -global_basis.z
	var wanted: Vector3 = up - ahead * up.dot(ahead)
	var clear: float = wanted.length()
	if clear > 0.001:
		var roll: float = global_basis.y.signed_angle_to(wanted / clear, ahead)
		global_basis = Basis(ahead, roll * (1.0 - exp(-level_rate * held * clear * delta))) * global_basis
	global_basis = global_basis.orthonormalized()


## Sets how near things are drawn, from near_share.
func fit_near() -> void:
	if near_share > 0.0 and way != null:
		var most: float = INF # Nothing of what you see close up may be cut away: your feet, or the glider.
		if _walking:
			most = walker.walk_near
		elif _gliding:
			most = maxf(glider.view_distance * 0.25, _near)
		near = minf(maxf(way.get_room(global_position) * near_share, _near), most)


func _process(delta: float) -> void:
	fit_near()
	var stick: Vector2 = WayControls.look()
	if stick != Vector2.ZERO:
		turn_view(stick * _STICK_LOOK * delta)
	if _walking or _gliding or autopilot != null:
		return
	var push: Vector2 = WayControls.move()
	var move: Vector3 = Vector3(push.x, WayControls.lift(), -push.y)
	var roll: float = 0.0
	if Input.is_key_pressed(KEY_Z): roll -= 1.0
	if Input.is_key_pressed(KEY_C): roll += 1.0
	if roll != 0.0:
		global_basis = (Basis(-global_basis.z, roll * delta) * global_basis).orthonormalized()
	var rate: float = speed * (boost if WayControls.is_fast() else 1.0)
	fly(global_basis * move.limit_length() * rate * delta, delta)
