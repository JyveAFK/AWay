extends Node3D
## Something for gravity to pull, for the demo: B throws a ball from the camera, H turns gravity on
## or off.

@export var way: WayWorld
@export var camera: Camera3D
## Metres per second.
@export var throw_speed: float = 25.0
## Metres from side to side.
@export var ball_size: float = 1.0
## The oldest ball goes when there are more than this.
@export var most_balls: int = 60

var _shape: SphereShape3D = SphereShape3D.new()
var _mesh: SphereMesh = SphereMesh.new()


func _ready() -> void:
	_shape.radius = ball_size * 0.5
	_mesh.radius = ball_size * 0.5
	_mesh.height = ball_size
	_mesh.radial_segments = 24
	_mesh.rings = 12


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_B:
			throw()
		elif event.keycode == KEY_H and way.physics != null:
			way.physics.gravity = not way.physics.gravity


## Throws one ball the way the camera looks.
func throw() -> RigidBody3D:
	if get_child_count() >= most_balls:
		get_child(0).free()
	var ball: RigidBody3D = RigidBody3D.new()
	ball.mass = 5.0
	ball.continuous_cd = true
	ball.angular_damp = 0.6
	ball.physics_material_override = PhysicsMaterial.new()
	ball.physics_material_override.bounce = 0.45
	var solid: CollisionShape3D = CollisionShape3D.new()
	solid.shape = _shape
	ball.add_child(solid)
	var look: MeshInstance3D = MeshInstance3D.new()
	look.mesh = _mesh
	var paint: StandardMaterial3D = StandardMaterial3D.new()
	paint.albedo_color = Color.from_hsv(randf(), 0.75, 0.95)
	look.material_override = paint
	ball.add_child(look)
	add_child(ball)
	var ahead: Vector3 = -camera.global_basis.z
	ball.global_position = camera.global_position + ahead * (ball_size + 1.0)
	ball.linear_velocity = ahead * throw_speed
	return ball
