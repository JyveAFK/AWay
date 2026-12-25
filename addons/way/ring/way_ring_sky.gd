class_name WayRingSky
extends Node3D
## The stars round a Ringworld, seen through its air: blue and hazy low down, black and full of stars higher up. Put it under
## a WayRing. It is a big ball round the camera, so your WorldEnvironment is left alone, and so is its background:
## without this node, that is what you see behind the ring.

## 0 = no stars.
@export_range(0.0, 8.0) var star_brightness: float = 1.6
## Share of the places for a star that have one.
@export_range(0.0, 1.0) var star_amount: float = 0.3
## The band of faint light across the sky. 0 = none.
@export_range(0.0, 4.0) var band_brightness: float = 0.6
@export var band_color: Color = Color(0.30, 0.36, 0.62)
## Another number, other stars.
@export var star_seed: int = 1

var _ring: WayWorld
var _ball: MeshInstance3D
var _material: ShaderMaterial = ShaderMaterial.new()


func _ready() -> void:
	_ring = get_parent() as WayWorld
	if _ring == null:
		push_warning("WayRingSky: put this node under a WayRing or a WayWheel.")
		set_process(false)
		return
	_material.shader = _find_shader()
	var ball: SphereMesh = SphereMesh.new()
	ball.radius = _find_reach()
	ball.height = ball.radius * 2.0
	_ball = MeshInstance3D.new()
	_ball.mesh = ball
	_ball.material_override = _material
	_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ball)
	_ring.add_material(_material)
	push_look()


## How far away it is drawn: beyond the far side of the ring.
func _find_reach() -> float:
	return _ring.get_radius() * 2.2


## The shader it is drawn with.
func _find_shader() -> Shader:
	return load("res://addons/way/shaders/way_ring_sky.gdshader")


## Sends the settings to the shader. Call it after changing them while running.
func push_look() -> void:
	_material.set_shader_parameter("star_brightness", star_brightness)
	_material.set_shader_parameter("star_amount", star_amount)
	_material.set_shader_parameter("band_brightness", band_brightness)
	_material.set_shader_parameter("band_color", band_color)
	_material.set_shader_parameter("star_seed", float(posmod(star_seed, 1000)))


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		_ball.global_position = camera.global_position
