extends CharacterBody3D
## A hang glider for the demo. The fly camera starts and stops it (L); this flies it and carries the
## camera along behind. W and S nose down and up, A and D bank, Q and E turn flat.
##
## The feel comes from SolarPunkGlider's glider.gd: the bank eases in and out, letting go brings the
## nose back to a steady glide, speed trades with height, and too slow a wing sinks. That one has a
## fixed up. Here up turns as you go round the tube, swaps over at the centre line, and fades with
## gravity, so the glider keeps a frame of its own (nose, wings, up) that is drawn level only as
## strongly as gravity pulls. With no gravity it flies where it points.
## While it flies it is in the group "way_flyer", for sounds and the like: see get_airspeed().

## In the air.
signal launched
## On the ground or the water, at this many metres per second towards it.
signal touched_down(impact: float)

enum Phase { AWAY, FLYING, LANDED }

@export var way: WayWorld
@export var camera: Camera3D
## Your own glider, facing -Z, with its origin under the pilot. Empty = the built-in one.
## Your ModelOverride model (id glider) comes before this.
@export var glider_scene: PackedScene

@export_group("Flying")
## The speed it settles to with the controls let go, in metres per second.
@export_range(5.0, 100.0, 0.5) var trim_speed: float = 24.0
## Slower than this the wing cannot hold you up at full gravity.
@export_range(2.0, 50.0, 0.5) var stall_speed: float = 11.0
## The most it reaches, diving straight down at full gravity.
@export_range(20.0, 400.0, 1.0) var max_speed: float = 120.0
## Metres forward for each metre down, hands off.
@export_range(3.0, 60.0, 0.5) var glide_ratio: float = 18.0
## Hardest it can pull, in multiples of Earth's gravity. Higher = tighter loops and pull-outs.
@export_range(1.0, 10.0, 0.1) var most_pull: float = 4.0

@export_group("Controls")
@export_range(10.0, 80.0, 1.0) var max_bank_degrees: float = 50.0
@export var bank_rate_degrees: float = 80.0
@export var pitch_rate_degrees: float = 45.0
## Steepest dive with the nose held down.
@export_range(10.0, 85.0, 1.0) var max_dive_degrees: float = 75.0
@export var yaw_rate_degrees: float = 15.0
## How gently a roll slows as it nears what you ask for. Lower = softer.
@export var settle: float = 2.0
## How quickly a roll or a pitch change builds up. Higher = snappier.
@export var build_up: float = 6.0
## Letting go: how quickly the nose goes back to a steady glide.
@export var trim_rate: float = 0.6
## How quickly it rolls upright when up changes.
@export var level_rate: float = 1.2
## S pulls the nose up and W pushes it down. On = the other way round.
@export var invert_pitch: bool = false

@export_group("Launching and landing")
## The push you get at the start, in metres per second.
@export var launch_speed: float = 28.0
## Starting from your feet, how steeply it takes you up.
@export var launch_climb_degrees: float = 20.0
## Launching from the city throws you clear of its own gravity: how fast, and how steeply.
@export var city_launch_speed: float = 45.0
@export var city_climb_degrees: float = 50.0
## From a city with towers at both ends you start beside its plinths, heading this far out from the line.
@export var city_side_degrees: float = 30.0
## For this many seconds after that the nose stays where it was thrown, so diving at once does not
## take you down into the towers.
@export var launch_grace: float = 2.0
## Where there is no city, as in the Ringworld and the wheel station, you start where you are, but at least this many metres above the ground.
@export_range(10.0, 5000.0, 10.0) var air_launch_height: float = 800.0
## Metres off the city's tallest tower at which you start.
@export var tower_clearance: float = 6.0
## How quickly it slows down on the ground.
@export var landing_drag: float = 8.0
## Touching down, you change to walking once it has nearly stopped.
@export var walk_after_landing: bool = true

@export_group("Shadow")
## How dark the round shadow below you is as you touch down. 0 = none.
@export_range(0.0, 1.0) var shadow_darkness: float = 0.65
## Metres across as you touch down.
@export_range(1.0, 50.0, 0.5) var shadow_size: float = 9.0
## It shows below this many metres, getting darker and smaller as you come down.
@export_range(10.0, 1000.0, 10.0) var shadow_height: float = 200.0
## How many times wider it is up there.
@export_range(1.0, 10.0, 0.1) var shadow_spread: float = 4.0

@export_group("View")
@export var view_distance: float = 13.0
@export var view_height: float = 3.2
## How quickly the view swings round behind you.
@export var follow_rate: float = 3.0
## How much the view leans in a turn.
@export_range(0.0, 1.0) var bank_follow: float = 0.35
## Close to the ground the view rises and looks down this much, so you see your shadow and where you
## will land. 0 = it stays behind you.
@export_range(0.0, 60.0, 1.0) var landing_view_degrees: float = 20.0

const _G: float = 9.8
const _FULL_HOLD: float = 3.0 # Gravity, in m/s², from which the glider is held level completely.
const _LOOK: float = 0.004
const _FLOOR: float = 0.55 # Steeper than this (the slope's normal against up) is a wall.
const _LANDING: Vector2 = Vector2(15.0, 70.0) # Metres up at which the view is all the way down, and starts to go.
const _BODY: float = 0.9 # Radius of the solid part, round the pilot.
const _FLYER: StringName = &"way_flyer"

var phase: Phase = Phase.AWAY
var bank: float = 0.0 # Radians, right is positive.
var climb: float = 0.0 # Metres per second away from the ground, smoothed.

var _frame: Basis = Basis.IDENTITY # -Z along the flight path, Y the glider's own up, without the bank.
var _roll_rate: float = 0.0
var _pitch_rate: float = 0.0
var _yaw_rate: float = 0.0
var _lean: float = 0.0 # How far the nose is above the flight path.
var _landed_for: float = 0.0
var _grace: float = 0.0 # Seconds left of launch_grace.
var _before: Vector3 = Vector3.ZERO # One physics frame ago, for smooth drawing.
var _after: Vector3 = Vector3.ZERO # Where the last physics frame ended. A moving city carries it on from there.
var _basis_before: Basis = Basis.IDENTITY
var _view: Basis = Basis.IDENTITY
var _look: Vector2 = Vector2.ZERO
var _look_down: float = 0.0 # For landing, in radians.
var _model: Node3D
var _looks: Node3D # What is seen of it.
var _shadow: float = 0.0 # How much of the shadow shows: it goes out for a moment when down turns over.
var _shadow_down: Vector3 = Vector3.ZERO


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	floor_max_angle = acos(_FLOOR)
	safe_margin = 0.02 # As for the walker: the usual one is too fine this far from the origin.
	var solid: CollisionShape3D = CollisionShape3D.new()
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = _BODY
	solid.shape = ball
	solid.position.y = _BODY
	add_child(solid)
	_looks = ModelOverride.instantiate_override("glider")
	if _looks == null and glider_scene != null:
		_looks = glider_scene.instantiate() as Node3D
	if _looks == null:
		_looks = Node3D.new()
		_looks.set_script(load("res://demo/glider_model.gd"))
	_model = Node3D.new() # A holder, so that the model can have a place and scale of its own in it.
	_model.add_child(_looks)
	_model.top_level = true # Placed by hand, between physics frames.
	add_child(_model)
	if way != null:
		way.origin_shifted.connect(func(offset: Vector3) -> void:
			_before -= offset
			_after -= offset)
	stop()


# ---------------------------------------------------------------- starting and stopping

## Launches off the side of the city, down the Way. With no city, from the air where the camera is.
func launch_from_city() -> void:
	var city: WayCity = way.city
	if city == null:
		launch_from_air()
		return
	# The side of the city nearest the camera. Out from the hub is up here.
	var out: Vector3 = -way.up_at(camera.global_position, Vector3.UP)
	var from: Vector3 = city.global_position + out * (city.size * 0.5 + tower_clearance)
	var along: Vector3 = Vector3(0.0, 0.0, -1.0 if city.get_velocity() < 0.0 else 1.0) # The way it is going.
	var steep: float = deg_to_rad(city_side_degrees if city.has_ends() else city_climb_degrees)
	launch(from, along * cos(steep) + out * sin(steep), find_up(from, out), city_launch_speed)
	_grace = launch_grace
	if not (way.physics != null and way.physics.is_aboard(from)):
		velocity.z += city.get_velocity() # Aboard, WayPhysics adds it on the way out.


## Launches level from where the camera is, the way it looks, or from higher up if that is too near the ground.
func launch_from_air() -> void:
	var p: Vector3 = camera.global_position
	var up: Vector3 = find_up(p, camera.global_basis.y)
	p += up * maxf(air_launch_height - _altitude(p), 0.0)
	launch(p, _look_ahead(up), up)


## The way the camera looks, level with the ground.
func _look_ahead(up: Vector3) -> Vector3:
	var ahead: Vector3 = (-camera.global_basis.z).slide(up)
	if ahead.length() < 0.01: # Looking straight up or down.
		ahead = camera.global_basis.y.slide(up)
	return ahead.normalized()


## Opens the glider where someone stands, facing where they look.
func launch_from_feet(feet: Vector3) -> void:
	var up: Vector3 = find_up(feet, camera.global_basis.y)
	var ahead: Vector3 = _look_ahead(up)
	launch(feet + up * 0.5, ahead.rotated(ahead.cross(up), deg_to_rad(launch_climb_degrees)), up)


## Starts flying from a scene position. push = metres per second, 0 = launch_speed.
func launch(p: Vector3, ahead: Vector3, up: Vector3 = Vector3.ZERO, push: float = 0.0) -> void:
	if up == Vector3.ZERO:
		up = find_up(p, camera.global_basis.y)
	if absf(ahead.normalized().dot(up)) > 0.999:
		up = camera.global_basis.y
	_frame = Basis.looking_at(ahead, up)
	velocity = ahead.normalized() * (push if push > 0.0 else launch_speed)
	_grace = 0.0
	bank = 0.0
	climb = 0.0
	_roll_rate = 0.0
	_pitch_rate = 0.0
	_yaw_rate = 0.0
	_lean = 0.0
	_look = Vector2.ZERO
	_look_down = 0.0
	global_position = way.keep_inside(p, 0.1)
	_pose()
	_before = global_position
	_after = global_position
	_basis_before = global_basis
	_view = _frame
	_model.visible = true
	_shadow = 0.0
	process_mode = Node.PROCESS_MODE_INHERIT
	phase = Phase.FLYING
	add_to_group(_FLYER)
	launched.emit()
	_process(0.0)


## Puts the glider away.
func stop() -> void:
	phase = Phase.AWAY
	velocity = Vector3.ZERO
	_model.visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	if is_in_group(_FLYER):
		remove_from_group(_FLYER)
	if way != null:
		way.set_blob_shadow(Vector3.ZERO, Vector3.ZERO, shadow_size, 0.0)


## Shows the shadow below the glider: always the wall's side, or the plinths' in the city.
func _cast_shadow(p: Vector3, delta: float) -> void:
	var down: Vector3 = -find_up(p, _frame.y)
	var over: bool = _shadow > 0.0 and down.dot(_shadow_down) < 0.0
	if not over:
		_shadow_down = down
	_shadow = move_toward(_shadow, 0.0 if over else 1.0, delta * 3.0)
	way.set_blob_shadow(p, _shadow_down, shadow_size, shadow_darkness * _shadow, shadow_height, shadow_spread)


## Which way is up for the glider itself, without its bank.
func get_own_up() -> Vector3:
	return _frame.y


## Metres per second through the air.
func get_airspeed() -> float:
	return velocity.length()


## Which way is up: towards the centre line, or away from the plinths in the city's own gravity.
func find_up(p: Vector3, fallback: Vector3 = Vector3.UP) -> Vector3:
	return way.physics.up_at(p, fallback) if way.physics != null else way.up_at(p, fallback)


func _pull(p: Vector3) -> Vector3:
	return way.physics.gravity_at(p) if way.physics != null else Vector3.ZERO


# ---------------------------------------------------------------- flying

func _physics_process(delta: float) -> void:
	var stick: Vector2 = WayControls.move() # Ahead is nose down.
	step(stick.x, stick.y if invert_pitch else -stick.y, WayControls.lift(), delta)


## One physics frame. steer and turn: -1 = left, 1 = right. nose: -1 = down, 1 = up.
func step(steer: float, nose: float, turn: float, delta: float) -> void:
	_before = _after
	_basis_before = global_basis
	if phase == Phase.FLYING:
		_fly(steer, nose, turn, delta)
	elif phase == Phase.LANDED:
		_slide(delta)
	_after = global_position


func _fly(steer: float, nose: float, turn: float, delta: float) -> void:
	if velocity.length() > 0.5:
		_turn_to(velocity.normalized()) # Something else may have changed it, such as leaving a moving city.
	var pull: Vector3 = _pull(global_position)
	var g: float = pull.length()
	var up: Vector3 = find_up(global_position, _frame.y)
	var hold: float = clampf(g / _FULL_HOLD, 0.0, 1.0) # How much there is an up to go by.
	var speed: float = velocity.length()
	var ahead: Vector3 = -_frame.z
	_grace = maxf(_grace - delta, 0.0)
	var climbing: float = asin(clampf(ahead.dot(up), -1.0, 1.0)) # The flight path, up from level.
	var upright: bool = _frame.y.dot(up) > 0.0

	# The bank follows the stick: it builds up, then slows as it nears what is asked for.
	var most_roll: float = deg_to_rad(bank_rate_degrees)
	var want_roll: float = clampf((deg_to_rad(max_bank_degrees) * steer - bank) * settle, -most_roll, most_roll)
	_roll_rate = lerpf(_roll_rate, want_roll, 1.0 - exp(-delta * build_up))
	bank += _roll_rate * delta

	# The nose: turned by the stick, or going back to a steady glide when let go.
	var drag: float = _drag(maxf(speed, 1.0), g)
	var most_pitch: float = deg_to_rad(pitch_rate_degrees)
	var want_pitch: float = nose * most_pitch
	if _grace > 0.0:
		want_pitch = maxf(want_pitch, 0.0)
	elif nose < 0.0 and upright and g > 0.0: # Ease into the steepest dive.
		want_pitch = maxf(want_pitch, minf(-(climbing + deg_to_rad(max_dive_degrees)) * settle, 0.0))
	elif nose == 0.0 and hold > 0.0:
		# Steep enough for gravity to make up for the drag, flatter when too fast, steeper when too slow.
		var glide: float = asin(clampf(_drag(trim_speed, g) / g, 0.0, 0.5))
		glide *= 1.0 - clampf((speed - trim_speed) / trim_speed * 3.0, 0.0, 1.0)
		glide += clampf((trim_speed - speed) / trim_speed, 0.0, 1.0) * 0.6
		var off: float = -glide - climbing
		want_pitch = clampf(off * trim_rate, -most_pitch, most_pitch) * hold * (1.0 if upright else -1.0)
	_pitch_rate = lerpf(_pitch_rate, want_pitch, 1.0 - exp(-delta * build_up))
	_yaw_rate = lerpf(_yaw_rate, deg_to_rad(yaw_rate_degrees) * turn, 1.0 - exp(-delta * 3.0))

	# What the wing has to do for that, against gravity, and how much it can do at this speed.
	var wanted: Vector3 = _frame.y * _pitch_rate * speed + _frame.x * (_G * tan(bank) + _yaw_rate * speed)
	var across: Vector3 = pull.slide(ahead)
	var most_lift: float = minf(_G * speed * speed / (stall_speed * stall_speed), _G * most_pull)
	var lift: Vector3 = (wanted - across).limit_length(most_lift)

	# Lift and gravity turn the flight path; gravity and drag change the speed along it.
	# Near the ground the wing floats on the air under it, so lift costs less.
	var height: float = _altitude(global_position)
	drag = _drag(maxf(speed, 1.0), lift.length() * lerpf(0.6, 1.0, clampf(height / 6.0, 0.0, 1.0)))
	var faster: float = maxf(speed + (pull.dot(ahead) - drag) * delta, 0.1)
	var path: Vector3 = (ahead * maxf(speed, 0.5) + (across + lift) * delta).normalized()
	_turn_to(path)
	_level(up, hold, nose, delta)
	velocity = path * faster
	climb = lerpf(climb, velocity.dot(up), 1.0 - exp(-delta * 3.0))

	# The nose rides above the path by as much as the wing is working for its speed.
	var work: float = lift.dot(_frame.y) / maxf(_G * speed * speed / (stall_speed * stall_speed), 0.5)
	_lean = lerpf(_lean, clampf(work, -0.5, 1.0) * 0.3 + nose * 0.08, 1.0 - exp(-delta * 5.0))
	_pose()
	_move(up, delta)


## How hard the air holds it back: the wing's own drag, growing with speed, and what lift costs,
## which shrinks with it. Together they give glide_ratio at trim_speed, and max_speed in a dive.
## Outside a wheel station there is no air, and it goes on for ever.
func _drag(speed: float, lift: float) -> float:
	var own: float = pow(trim_speed / max_speed, 2.0)
	var lifting: float = maxf(1.0 / glide_ratio - own, 0.0)
	var share: float = lift / _G
	return _G * way.get_pull_share(global_position) * (own * pow(speed / trim_speed, 2.0) + lifting * share * share * minf(pow(trim_speed / speed, 2.0), 10.0))


## Turns the frame, with the least twist, until its nose is along the path.
func _turn_to(path: Vector3) -> void:
	var from: Vector3 = -_frame.z
	var axis: Vector3 = from.cross(path)
	if axis.length() > 0.000001:
		_frame = Basis(axis.normalized(), from.angle_to(path)) * _frame
	_frame = _frame.orthonormalized()


## Rolls the frame upright. Not while pulling over the top of a loop, and gently when the
## nose points straight up or down, where there is no level.
func _level(up: Vector3, hold: float, nose: float, delta: float) -> void:
	var ahead: Vector3 = -_frame.z
	var level: Vector3 = up.slide(ahead)
	var clear: float = level.length()
	if clear < 0.001 or (nose > 0.0 and _frame.y.dot(up) < 0.0):
		return
	var roll: float = _frame.y.signed_angle_to(level / clear, ahead)
	_frame = Basis(ahead, roll * (1.0 - exp(-level_rate * hold * clear * delta))) * _frame


func _pose() -> void:
	global_basis = (_frame * Basis(Vector3.RIGHT, _lean) * Basis(Vector3.BACK, -bank)).orthonormalized()


## Metres above the land or the water. INF = there is none below.
func _altitude(p: Vector3) -> float:
	if not way.has_ground(p):
		return INF
	return way.get_radius() - way.radius_of(p) - way.get_surface_height(p)


# ---------------------------------------------------------------- touching things

func _move(up: Vector3, delta: float) -> void:
	var arriving: Vector3 = velocity
	var hit: KinematicCollision3D = move_and_collide(velocity * delta)
	if hit != null:
		_touch(hit.get_normal(), arriving, up)
	_stay_inside(arriving)


## Lands on what is level enough, and glances off the rest.
func _touch(normal: Vector3, arriving: Vector3, up: Vector3) -> void:
	var into: float = maxf(-arriving.dot(normal), 0.0)
	if normal.dot(up) > _FLOOR:
		_land(into)
	else:
		_glance(normal, arriving)


func _glance(normal: Vector3, arriving: Vector3) -> void:
	var into: float = maxf(-arriving.dot(normal), 0.0)
	velocity = (arriving + normal * into * 1.4) * 0.7
	if velocity.length() < 3.0: # Head on: drop away from it.
		velocity += normal * 3.0
	_turn_to(velocity.normalized())


## The land and water stop you even where the ground is not solid yet, and nothing gets into the
## end cap, except through its opening, or past a Ringworld's or a wheel station's walls and roof. There is nothing solid in there to land on, so you glance off.
func _stay_inside(arriving: Vector3) -> void:
	var p: Vector3 = global_position
	var clear: Vector3 = way.stop_move(_before, p, _BODY)
	if way.has_ground(clear): # Under a Ringworld's roof. A wheel station's has hatches, and stop_move() knows them.
		clear -= way.up_at(clear) * maxf(way.get_radius() - way.radius_of(clear) - way.get_ceiling(clear), 0.0)
	if clear != p:
		var out: Vector3 = (clear - p).normalized()
		p = clear
		global_position = p
		if phase == Phase.FLYING and velocity.dot(out) < 0.0:
			_glance(out, velocity)
	if not way.has_ground(p):
		return
	var wet: bool = is_on_water()
	var sunk: float = way.get_surface_height(p) if wet else _ground_height(p)
	sunk -= way.get_radius() - way.radius_of(p)
	if sunk > (0.0 if wet else 0.3): # The solid ground is a little off the exact height.
		var up: Vector3 = way.up_at(p)
		global_position = p + up * sunk
		if phase == Phase.FLYING:
			_land(maxf(-arriving.dot(up), 0.0))


func _ground_height(p: Vector3) -> float:
	return way.physics.get_ground_height(p) if way.physics != null else way.get_height(p)


func is_on_water() -> bool:
	return way.settings.lakes and way.get_height(global_position) < way.settings.water_level \
		and _altitude(global_position) < 0.5


func _land(impact: float) -> void:
	phase = Phase.LANDED
	_landed_for = 0.0
	remove_from_group(_FLYER)
	touched_down.emit(impact)


## Runs on along the ground, or the water, until it stops.
func _slide(delta: float) -> void:
	_landed_for += delta
	var up: Vector3 = find_up(global_position, _frame.y)
	var speed: float = velocity.slide(up).length()
	var wet: bool = is_on_water()
	speed = maxf(speed - (landing_drag + speed * (1.0 if wet else 0.25)) * delta, 0.0)
	var ahead: Vector3 = (-_frame.z).slide(up)
	ahead = ahead.normalized() if ahead.length() > 0.01 else _frame.y.slide(up).normalized()
	_frame = _frame.slerp(Basis.looking_at(ahead, up), 1.0 - exp(-delta * 6.0)).orthonormalized()
	bank = lerpf(bank, 0.0, 1.0 - exp(-delta * 4.0))
	_lean = lerpf(_lean, 0.0, 1.0 - exp(-delta * 4.0))
	climb = 0.0
	_pose()
	up_direction = up
	floor_snap_length = 0.5 + speed * delta
	velocity = ahead * speed
	if not wet and not is_on_floor():
		velocity -= up * 4.0 # Down onto whatever is there.
	move_and_slide()
	_stay_inside(velocity)
	if speed < 0.5 and _landed_for > 1.0 and walk_after_landing:
		camera.set_walking(true)


# ---------------------------------------------------------------- the view

## Looks about by a mouse movement. It goes back behind the glider when let go.
func look(by: Vector2) -> void:
	_look.x = wrapf(_look.x - by.x * _LOOK, -PI, PI)
	_look.y = clampf(_look.y - by.y * _LOOK, -1.2, 1.2)


## Draws the glider and places the camera, smoothly between physics frames.
func _process(delta: float) -> void:
	if phase == Phase.AWAY:
		return
	var between: float = Engine.get_physics_interpolation_fraction()
	var p: Vector3 = _before.lerp(global_position, between)
	_model.global_transform = Transform3D(_basis_before.slerp(global_basis, between), p)
	if _looks.has_method("pose"):
		_looks.call("pose", phase == Phase.LANDED, bank / deg_to_rad(max_bank_degrees), delta)
	_cast_shadow(p, delta)
	if not camera.is_looking_about():
		_look = _look.lerp(Vector2.ZERO, 1.0 - exp(-delta * 1.5))
	_view = _view.slerp(_frame, 1.0 - exp(-delta * follow_rate)).orthonormalized()
	var landing: float = 1.0 - smoothstep(_LANDING.x, _LANDING.y, _altitude(p))
	_look_down = lerpf(_look_down, landing * deg_to_rad(landing_view_degrees), 1.0 - exp(-delta * 1.5))
	var turned: Basis = _view * Basis.from_euler(Vector3(_look.y - _look_down, _look.x, 0.0))
	var pilot: Vector3 = p + _frame.y * 1.0
	var eye: Vector3 = pilot + turned.z * view_distance + turned.y * view_height
	camera.global_position = way.keep_inside(way.stop_move(p, _clear_view(pilot, eye), 0.8), 1.5) # On this side of any glass.
	var target: Vector3 = pilot - turned.z * 8.0 + turned.y * 0.5
	var up: Vector3 = turned.y.rotated(-turned.z, bank * bank_follow)
	camera.look_at(target, up)


## Brings the camera nearer when something solid is in the way.
func _clear_view(from: Vector3, to: Vector3) -> Vector3:
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, collision_mask, [get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	return to if hit.is_empty() else from.lerp(hit.position, 0.9)
