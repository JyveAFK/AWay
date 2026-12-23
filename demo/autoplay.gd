extends Node
## Flies the camera by itself while nobody touches anything: a gentle swoop down from where the scene
## starts, then low along the Way, up and over the hills. Only moving yourself ends it: the movement keys, a
## gamepad's left stick or triggers, the onscreen stick, walking or gliding. That is for good, and leaves the camera
## where it is, flying as usual (see fly_camera.gd). You can look about meanwhile, and the menu only pauses it.
##
## The path is worked out from the land ahead, so it rises before a hill, not at it: a smooth line that is
## never lower than `height` over the ground or the water, and curves no harder than _PUSH allows.

@export var way: WayWorld
@export var camera: Camera3D
@export var enabled: bool = true
## Seconds without any input before it starts, counted from when the loading screen goes.
@export_range(0.0, 120.0, 0.5) var wait: float = 5.0
## Metres above the ground or the water. 46 is 150 feet. The tallest trees are about 18 m and the tallest built-in
## buildings about 34 m. Read as the flight starts, like the speed.
@export_range(5.0, 1000.0, 1.0) var height: float = 46.0
## Metres per second. It goes faster on the way down.
@export_range(10.0, 500.0, 5.0) var speed: float = 100.0

enum Phase { WAITING, FLYING, OFF }

const _PUSH: float = 5.0 # How hard the path may curve over a hilltop, in m/s². Lower = gentler, but further from the ground.
const _STEP: float = 20.0 # Metres between the places where the land is measured.
const _TALLEST: float = 1000.0 # Hills up to this much above the path are seen in time.
const _SMOOTH: float = 3.0 # Seconds of flight over which the path is evened out, each way.
const _SWOOP: float = 1.0 # Seconds the way down takes, times the square root of the metres.
const _DIVE: float = 1.0 # How much faster it starts out, as a share of the speed.
const _GET_GOING: float = 4.0 # Seconds from standing still to full speed.
const _LOOK_AHEAD: float = 1.5 # Seconds of flight ahead that the view points at,
const _LOOK_DOWN: float = 0.07 # and how far below that, in radians.
const _TURN: float = 1.5 # How quickly the view gets there.
const _LOOK: float = 0.0025 # Radians for each pixel of looking about,
const _LOOK_BACK: float = 1.0 # and how quickly the view goes back ahead when you let go.
const _STEEPEST: float = 1.5 # The furthest up or down you can look, in radians.
const _NUDGE: float = 6.0 # Pixels the mouse has to move, so a knock on the desk does not count.

var phase: Phase = Phase.WAITING

var _idle: float = 0.0
var _nudged: float = 0.0
var _time: float = 0.0 # Seconds since it set off.
var _swoop_time: float = 1.0
var _from: float = 0.0 # Height above the tube wall at which it set off.
var _angle: float = 0.0
var _facing: Basis = Basis.IDENTITY # Where the flight looks, before you look about.
var _look: Vector2 = Vector2.ZERO # To the left and up from there, in radians.
var _along: float = 0.0
var _curve: float = 0.0 # The path falls away from a hilltop by this times the metres squared.
var _land: Dictionary = {} # Step number along the Way -> height of the land or water there,
var _over: Dictionary = {} # and of the lowest path that clears everything around.


func _input(event: InputEvent) -> void:
	if phase == Phase.OFF:
		return
	if WayControls.is_move_press(event):
		stop()
	elif phase == Phase.WAITING and _is_input(event): # Someone is busy: wait again.
		_idle = 0.0


func _is_input(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		_nudged += event.relative.length()
		if _nudged < _NUDGE:
			return false
		_nudged = 0.0
		return true
	if event is InputEventJoypadMotion:
		return absf(event.axis_value) > 0.3
	return event is InputEventScreenDrag or event.is_pressed()


func _exit_tree() -> void:
	stop()


## Ends it for good. The camera stays where it is.
func stop() -> void:
	phase = Phase.OFF
	if camera != null and camera.autopilot == self:
		camera.autopilot = null
	_land.clear()
	_over.clear()
	set_process(false)


func is_flying() -> bool:
	return phase == Phase.FLYING


## Looks about by a mouse movement, while it flies on.
func look(by: Vector2) -> void:
	_look.x = wrapf(_look.x - by.x * _LOOK, -PI, PI)
	_look.y = clampf(_look.y - by.y * _LOOK, -_STEEPEST, _STEEPEST)


## Sets off from where the camera is.
func start() -> void:
	var p: Vector3 = camera.global_position
	_angle = way.angle_of(p)
	_along = way.get_along(p)
	_from = way.get_radius() - way.radius_of(p)
	_curve = _PUSH / (2.0 * speed * speed)
	_land.clear()
	_over.clear()
	_time = 0.0
	_swoop_time = maxf(sqrt(absf(_from - path_height(_along))) * _SWOOP, _GET_GOING)
	_facing = camera.global_basis.orthonormalized()
	_look = Vector2.ZERO
	camera.autopilot = self
	phase = Phase.FLYING
	set_process(true)


func _process(delta: float) -> void:
	if way == null or camera == null or not enabled or camera.is_walking() or camera.is_gliding() or WayControls.is_moving():
		stop()
		return
	_nudged = maxf(_nudged - delta * _NUDGE, 0.0)
	if phase == Phase.FLYING:
		step(minf(delta, 0.1)) # A late frame must not make it jump.
	elif not way.is_loading(): # Without the loading screen, the land comes first.
		_idle += delta
		if _idle >= wait:
			start()


## One frame of the flight.
func step(delta: float) -> void:
	_time += delta
	_along += speed * (1.0 + _DIVE * (1.0 - _down(_time))) * smoothstep(0.0, _GET_GOING, _time) * delta
	var now: float = _height_at(_time, _along)
	camera.global_position = way.keep_inside(way.point(_angle, way.get_radius() - now, _along - way.get_origin()), minf(height, 10.0))
	# Look along the path, down the Way.
	var ahead: float = speed * _LOOK_AHEAD
	var pitch: float = atan2(_height_at(_time + _LOOK_AHEAD, _along + ahead) - now, ahead) - _LOOK_DOWN
	var wanted: Basis = WayFrame.basis_at(_angle) * Basis.from_euler(Vector3(pitch, PI, 0.0))
	var rate: float = _TURN * smoothstep(0.0, _GET_GOING, _time)
	_facing = _facing.slerp(wanted, 1.0 - exp(-rate * delta)).orthonormalized()
	if not camera.is_looking_about():
		_look *= exp(-_LOOK_BACK * delta)
	var up: Vector3 = way.up_at(camera.global_position)
	var above: float = asin(clampf((-_facing.z).dot(up), -1.0, 1.0)) # How far the flight looks up already.
	_look.y = clampf(_look.y, minf(-_STEEPEST - above, 0.0), maxf(_STEEPEST - above, 0.0))
	camera.global_basis = (Basis(up, _look.x) * _facing * Basis(Vector3.RIGHT, _look.y)).orthonormalized()


## How much of the way down is done, from 0 to 1, eased at both ends.
func _down(time: float) -> float:
	var t: float = clampf(time / _swoop_time, 0.0, 1.0)
	return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


func _height_at(time: float, along: float) -> float:
	return lerpf(_from, path_height(along), _down(time))


# ---------------------------------------------------------------- the path

## Height of the path above the tube wall, this many metres along the Way: the heights that clear everything,
## evened out.
func path_height(along: float) -> float:
	var reach: float = maxf(speed * _SMOOTH, _STEP * 2.0)
	var total: float = 0.0
	var weights: float = 0.0
	for i: int in range(ceili((along - reach) / _STEP), floori((along + reach) / _STEP) + 1):
		var weight: float = 1.0 + cos(PI * (float(i) * _STEP - along) / reach)
		total += weight * _clear_at(i)
		weights += weight
	# Evening out takes this much off a hilltop.
	return total / weights + _curve * reach * reach * (1.0 / 3.0 - 2.0 / (PI * PI))


## The lowest height here on a path that clears all the land around and bends no more than _curve.
func _clear_at(i: int) -> float:
	if _over.has(i):
		return _over[i]
	var bend: float = _curve * _STEP * _STEP
	var most: int = ceili(sqrt(_TALLEST / _curve) / _STEP)
	var clear: float = -INF
	for k: int in range(-most, most + 1):
		clear = maxf(clear, _land_at(i + k) - bend * float(k * k))
	clear += height
	_over[i] = clear
	_over.erase(i - most * 2) # Long gone by.
	_land.erase(i - most * 2)
	return clear


func _land_at(i: int) -> float:
	if not _land.has(i):
		var h: float = way.settings.height(_angle, float(i) * _STEP)
		_land[i] = maxf(h, way.settings.water_level) if way.settings.lakes else h
	return _land[i]
