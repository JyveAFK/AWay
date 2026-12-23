extends CharacterBody3D
## Walking on the land, for the demo. The fly camera starts and stops it (F) and does the looking
## about; this moves the body and carries the camera at eye height.
## WASD to walk, Shift to run, Space to jump. In water too deep to stand in, it swims.

@export var way: WayWorld
@export var camera: Camera3D
## Metres per second. A person really walks at about 1.5.
@export var walk_speed: float = 5.0
## Shift goes this many times faster.
@export var run_boost: float = 4.0
@export var jump_speed: float = 5.0
@export var eye_height: float = 1.7
## Metres above the land you drop from when you start walking higher up than that.
@export var drop_height: float = 30.0
## How much of you is under water when swimming, in metres. Keep it below eye_height.
@export var swim_depth: float = 1.3
## The camera's near plane while walking, so the ground at your feet is not cut away.
@export var walk_near: float = 0.2

const _GRIP: float = 10.0 # How quickly you reach the speed you want, per second: on your feet
const _AIR_GRIP: float = 0.6 # and in the air.
const _FASTEST_FALL: float = 90.0

var _swimming: bool = false
var _before: Vector3 = Vector3.ZERO # Where the feet were one physics frame ago.
var _fly_near: float = 1.0


func _ready() -> void:
	floor_max_angle = deg_to_rad(50.0)
	safe_margin = 0.02 # The usual 0.001 is too fine this far from the origin: you stick to the ground.
	process_mode = Node.PROCESS_MODE_DISABLED # Not there at all until it walks.
	if way != null:
		way.origin_shifted.connect(func(offset: Vector3) -> void: _before -= offset)


## Starts walking under the camera.
func start() -> void:
	var p: Vector3 = way.keep_inside(camera.global_position, 0.5)
	var up: Vector3 = WayFrame.up_at(p, camera.global_basis.y)
	var pull: Vector3 = _pull(p)
	# With no gravity there would be no coming down, so start on the ground.
	var highest: float = drop_height if pull != Vector3.ZERO or way.physics == null else 0.5
	var above: float = way.get_radius() - way.get_surface_height(p) - WayFrame.radius_of(p)
	# (Coming down from the opening in the end cap, you land in front of it.)
	global_position = way.keep_off_start(p - up * maxf(above - highest, 0.0), 0.5)
	velocity = -up * 2.0
	_swimming = false
	_before = global_position
	_fly_near = camera.near
	camera.near = walk_near
	process_mode = Node.PROCESS_MODE_INHERIT
	_face_up()


func stop() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	camera.near = _fly_near


func is_swimming() -> bool:
	return _swimming


func _pull(p: Vector3) -> Vector3:
	return way.physics.gravity_at(p) if way.physics != null else Vector3.ZERO


func _face_up() -> void:
	global_basis = WayFrame.basis_at(WayFrame.angle_of(global_position))
	up_direction = global_basis.y


func _physics_process(delta: float) -> void:
	var wish: Vector2 = Vector2.ZERO
	if Input.is_key_pressed(KEY_W): wish.y += 1.0
	if Input.is_key_pressed(KEY_S): wish.y -= 1.0
	if Input.is_key_pressed(KEY_A): wish.x -= 1.0
	if Input.is_key_pressed(KEY_D): wish.x += 1.0
	step(wish.normalized() * (run_boost if Input.is_key_pressed(KEY_SHIFT) else 1.0), Input.is_key_pressed(KEY_SPACE), delta)


## One physics frame of walking. wish = to the right and ahead, 1 = walking speed.
func step(wish: Vector2, jump: bool, delta: float) -> void:
	_before = global_position
	_face_up()
	if way.physics != null and way.physics.solid_ground and not way.physics.is_solid_at(global_position):
		return # The ground here is still on its way.
	var up: Vector3 = up_direction
	var standing: bool = is_on_floor()
	var rise: float = velocity.dot(up)
	var right: Vector3 = camera.global_basis.x.slide(up).normalized()
	var wanted: Vector3 = (right * wish.x + up.cross(right) * wish.y) * walk_speed * (0.5 if _swimming else 1.0)
	var level: Vector3 = velocity - up * rise
	if standing or _swimming or wish != Vector2.ZERO: # In the air you keep going by yourself.
		level = level.lerp(wanted, 1.0 - exp(-(_GRIP if standing or _swimming else _AIR_GRIP) * delta))
	if jump and standing:
		rise = jump_speed
	elif not standing:
		rise = maxf(rise + _pull(global_position).dot(up) * delta, -_FASTEST_FALL)
	velocity = level + up * rise
	floor_snap_length = 0.0 if _swimming else 0.3 + level.length() * delta # Stay on the ground when running downhill.
	move_and_slide()
	_stay_up()


## Floats at the surface of deep water, and stays out of the ground and the end cap whatever happens.
func _stay_up() -> void:
	var p: Vector3 = global_position
	var height: float = way.get_radius() - WayFrame.radius_of(p)
	var lowest: float = (way.physics.get_ground_height(p) if way.physics != null else way.get_height(p)) - 1.0
	var float_at: float = way.settings.water_level - swim_depth if way.settings.lakes else -INF
	_swimming = height < float_at or (height < float_at + 0.05 and not is_on_floor())
	var up: Vector3 = WayFrame.up_at(p)
	if _swimming or height < lowest:
		var to: float = float_at if _swimming else lowest + 1.0
		p += up * maxf(to - height, 0.0)
		velocity -= up * minf(velocity.dot(up), 0.0)
	p.z = maxf(p.z, way.start_margin - way.get_origin())
	global_position = p


## Carries the camera, smoothly between physics frames.
func _process(delta: float) -> void:
	var feet: Vector3 = _before.lerp(global_position, Engine.get_physics_interpolation_fraction())
	camera.move_to(feet + WayFrame.up_at(feet) * eye_height, delta)
