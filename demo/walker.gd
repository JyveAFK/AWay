extends CharacterBody3D
## Walking on the land and in the city, for the demo. The fly camera starts and stops it (F) and does the looking
## about; this moves the body and carries the camera at eye height.
## WASD to walk, Shift to run, Space to jump (gamepads and touch: see way_controls.gd). In water too deep to stand in, it swims.

@export var way: WayWorld
@export var camera: Camera3D
## Metres per second. A person really walks at about 1.5.
@export var walk_speed: float = 5.0
## Shift goes this many times faster.
@export var run_boost: float = 4.0
@export var jump_speed: float = 5.0
@export var eye_height: float = 1.7
## Metres above what is below you that you drop from when you start walking higher up than that.
@export var drop_height: float = 30.0
## How much of you is under water when swimming, in metres. Keep it below eye_height.
@export var swim_depth: float = 1.3
## Kerbs and doorsteps up to this high don't stop you, in metres.
@export var step_height: float = 0.35
## The camera's near plane while walking, so the ground at your feet is not cut away.
@export var walk_near: float = 0.2

const _GRIP: float = 10.0 # How quickly you reach the speed you want, per second: on your feet
const _AIR_GRIP: float = 0.6 # and in the air.
const _FASTEST_FALL: float = 90.0

var _swimming: bool = false
const _TALL: float = 1.8 # Of the body, in metres.

var _before: Vector3 = Vector3.ZERO # Where the feet were one physics frame ago
var _now: Vector3 = Vector3.ZERO # and where that frame left them.
var _from: Vector3 = Vector3.ZERO # Where walking started.
var _arriving: bool = false # Waiting for what is below to be solid.
var _slack: Vector3 = Vector3.ZERO # How far the eyes still are from where they belong, after turning over.
var _fly_near: float = 1.0


func _ready() -> void:
	floor_max_angle = deg_to_rad(50.0)
	safe_margin = 0.02 # The usual 0.001 is too fine this far from the origin: you stick to the ground.
	process_mode = Node.PROCESS_MODE_DISABLED # Not there at all until it walks.
	if way != null:
		way.origin_shifted.connect(func(offset: Vector3) -> void:
			_before -= offset
			_now -= offset
			_from -= offset)


## Starts walking under the camera.
func start() -> void:
	var p: Vector3 = way.keep_inside(camera.global_position, 0.5)
	up_direction = _up(p)
	_from = p
	if not _in_city(p): # Down near the land, so that it becomes solid there.
		var above: float = way.get_radius() - way.get_surface_height(p) - way.radius_of(p)
		p -= up_direction * maxf(above - _highest(p), 0.0)
		p = way.keep_off_start(p, 0.5) # Down from the opening in the end cap, you land in front of it.
		_from.z = p.z
	global_position = p
	velocity = -up_direction * 2.0
	_swimming = false
	_arriving = way.physics != null and way.physics.solid_ground
	_slack = Vector3.ZERO
	_before = p
	_now = p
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


func _up(p: Vector3) -> Vector3:
	return way.physics.up_at(p, up_direction) if way.physics != null else way.up_at(p, up_direction)


func _in_city(p: Vector3) -> bool:
	return way.physics != null and way.physics.is_city_down(p)


## How far up walking may start. With no gravity there would be no coming down, so on the ground.
func _highest(p: Vector3) -> float:
	return drop_height if _pull(p) != Vector3.ZERO or way.physics == null else 0.5


## Once what is below is solid: starts above a roof or a street, not inside or under it.
func _arrive() -> void:
	_arriving = false
	var up: Vector3 = up_direction
	var far: float = 2.0 * (way.city.get_longest() if way.city.has_ends() else way.radius_of(_from)) if _in_city(_from) else (_from - global_position).length() + drop_height + 5.0
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(_from, _from - up * far, way.physics.ground_layer, [get_rid()])
	ray.hit_back_faces = false
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return
	var to: Vector3 = hit.position + up * minf((_from - (hit.position as Vector3)).length(), _highest(_from))
	if (to - global_position).dot(up) > 0.0 or _in_city(_from): # (On land it may have been above water.)
		global_position = to
		_now = to


## Stands the body up. Where the city's gravity and the Way's meet, up turns right over: the body
## stays where it is, with the feet at the other end, and the eyes follow gently.
func _face_up() -> void:
	var was: Vector3 = up_direction
	up_direction = _up(global_position)
	if was.dot(up_direction) < 0.0:
		global_position += was * _TALL
		_now += was * _TALL
		_slack += was * (2.0 * eye_height - _TALL)
	if absf(up_direction.z) > 0.001: # In a city whose streets face along the Way: turned no more than it takes.
		global_basis = (Basis(Quaternion(global_basis.y.normalized(), up_direction)) * global_basis).orthonormalized()
	else:
		global_basis = WayFrame.basis_at(way.angle_of(global_position) + (0.0 if up_direction.dot(way.up_at(global_position)) > 0.0 else PI))


func _physics_process(delta: float) -> void:
	step(WayControls.move().limit_length() * (run_boost if WayControls.is_fast() else 1.0), WayControls.is_jumping(), delta)


## One physics frame of walking. wish = to the right and ahead, 1 = walking speed.
func step(wish: Vector2, jump: bool, delta: float) -> void:
	_face_up()
	_before = _now
	_now = global_position
	if way.physics != null and way.physics.is_waiting_at(global_position):
		return # What is solid here is still on its way.
	if _arriving:
		_arrive()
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
	var from: Vector3 = global_position
	move_and_slide()
	if standing and is_on_wall() and wish != Vector2.ZERO:
		_step_up(wanted, up, delta)
	if not _in_city(global_position):
		_stay_up(from)
	_now = global_position


## Gets up a kerb that stopped the last move: up, a little further the way you want to go, and down on what is there, if you can stand on it.
func _step_up(wanted: Vector3, up: Vector3, delta: float) -> void:
	var ahead: Vector3 = wanted * delta
	ahead += wanted.normalized() * 0.1 # Far enough for the rounded end of the body to be over the edge.
	var at: Transform3D = global_transform
	if test_move(at, up * step_height):
		return
	at.origin += up * step_height
	if test_move(at, ahead):
		return
	at.origin += ahead
	var hit: KinematicCollision3D = KinematicCollision3D.new()
	if not test_move(at, -up * step_height, hit) or hit.get_normal().angle_to(up) > floor_max_angle:
		return
	at.origin += hit.get_travel()
	var rise: float = (at.origin - global_position).dot(up)
	if rise > 0.02:
		_slack -= up * rise # The eyes follow gently.
		global_position = at.origin
		velocity = wanted


## Floats at the surface of deep water, and stays out of the ground and the end cap whatever happens.
func _stay_up(from: Vector3) -> void:
	var p: Vector3 = global_position
	var height: float = way.get_radius() - way.radius_of(p)
	var lowest: float = (way.physics.get_ground_height(p) if way.physics != null else way.get_height(p)) - 1.0
	var float_at: float = way.settings.water_level - swim_depth if way.settings.lakes else -INF
	_swimming = height < float_at or (height < float_at + 0.05 and not is_on_floor())
	var up: Vector3 = way.up_at(p)
	if (_swimming or height < lowest) and way.has_ground(p):
		var to: float = float_at if _swimming else lowest + 1.0
		p += up * maxf(to - height, 0.0)
		velocity -= up * minf(velocity.dot(up), 0.0)
	p.z = maxf(p.z, way.get_first_along() - way.get_origin())
	var clear: Vector3 = way.stop_walk(from, p, _TALL) # In a Ringworld or a wheel station, off the walls.
	if clear != p:
		velocity = velocity.slide((clear - p).normalized())
		p = clear
	global_position = p


## Carries the camera, smoothly between physics frames.
func _process(delta: float) -> void:
	_slack *= exp(-4.0 * delta)
	var feet: Vector3 = _before.lerp(_now, Engine.get_physics_interpolation_fraction())
	camera.move_to(feet + up_direction * eye_height + _slack, delta)
