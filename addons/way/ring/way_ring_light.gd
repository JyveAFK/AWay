class_name WayRingLight
extends Node3D
## A Ringworld's light: one shining ball in the middle of the ring, straight overhead wherever you stand, so it is always
## noon. Put it under a WayRing. As with WayLight, the scene's DirectionalLight3D (sun) gives the light its colour
## and energy, and is turned here to point at the ground nearest the camera.

@export var sun: DirectionalLight3D

@export_group("Ball")
@export var ball_color: Color = Color(1.0, 0.95, 0.84)
## Metres across. At 10 km it looks about twice as wide as the Sun does from Earth.
@export_range(100.0, 100000.0) var ball_size: float = 10000.0
## Above 1 it blooms, if the scene's Environment has glow on.
@export_range(0.0, 32.0) var ball_brightness: float = 8.0
## How bright the soft light round it is, and how many times as wide as the ball. 0 = none.
@export_range(0.0, 4.0) var halo_brightness: float = 0.5
@export_range(1.0, 40.0) var halo_size: float = 12.0

var _ring: WayWorld
var _ball: MeshInstance3D
var _material: ShaderMaterial = ShaderMaterial.new()


func _ready() -> void:
	_ring = get_parent() as WayWorld
	if _ring == null:
		push_warning("WayRingLight: put this node under a WayRing or a WayWheel.")
		set_process(false)
		return
	_material.shader = load("res://addons/way/shaders/way_ring_light.gdshader")
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	_ball = MeshInstance3D.new()
	_ball.mesh = quad
	_ball.material_override = _material
	_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ball)
	_ring.add_material(_material)
	push_look()


## Sends the settings to the shaders. Call it after changing them while running.
func push_look() -> void:
	var across: float = ball_size * maxf(halo_size, 1.0)
	(_ball.mesh as QuadMesh).size = Vector2.ONE * across
	_material.set_shader_parameter("ball_share", ball_size / across)
	_material.set_shader_parameter("ball_brightness", ball_brightness)
	_material.set_shader_parameter("halo_brightness", halo_brightness)
	_ring.set_light_values({"line_color": ball_color, "glow_strength": 0.0}) # No line, so no glow round one.


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	_ball.position = _ring.get_hub()
	var to: Vector3 = camera.global_position - _ball.position
	if to.length() > 1.0: # The flat ball faces the camera.
		var side: Vector3 = Vector3.BACK if absf(to.normalized().z) < 0.9 else Vector3.RIGHT
		_ball.basis = Basis.looking_at(to, side, true)
	if sun != null and _ring.radius_of(camera.global_position) > 1.0:
		sun.global_basis = Basis.looking_at(-_ring.up_at(camera.global_position), Vector3.BACK)
