class_name WayWheelSky
extends WayRingSky
## What is round a wheel station: the stars of the Ringworld, with a coloured nebula among them, and a planet. Put it under a WayWheel.

@export_group("Nebula")
## 0 = none.
@export_range(0.0, 4.0, 0.01) var nebula_brightness: float = 0.38
@export var nebula_warm: Color = Color(0.95, 0.38, 0.20)
@export var nebula_cool: Color = Color(0.28, 0.24, 0.78)

@export_group("Planet")
## How many degrees across it looks. 0 = no planet.
@export_range(0.0, 120.0, 0.5) var planet_degrees: float = 34.0
## Where it is, seen from the station: X and Y across the wheel, Z out of its side.
@export var planet_direction: Vector3 = Vector3(0.62, 0.50, 0.60)
## Where the sun is that lights the planet and the station's hull.
@export var planet_light: Vector3 = Vector3(-0.75, 0.55, -0.45)
## How many degrees across that sun looks. 0 = you can't see it. The land has its own light, from the hub.
@export_range(0.0, 10.0, 0.1) var sun_degrees: float = 0.7
@export var planet_sea: Color = Color(0.05, 0.27, 0.38)
@export var planet_land: Color = Color(0.58, 0.36, 0.30)


## Beyond all of the wheel, also from as far out as you can get.
func _find_reach() -> float:
	return _ring.settings.width * (WayWheel.FURTHEST + 0.7)


func _find_shader() -> Shader:
	return load("res://addons/way/shaders/way_wheel_sky.gdshader")


func push_look() -> void:
	super()
	_material.set_shader_parameter("nebula_brightness", nebula_brightness)
	_material.set_shader_parameter("nebula_warm", nebula_warm)
	_material.set_shader_parameter("nebula_cool", nebula_cool)
	_material.set_shader_parameter("planet_size", sin(deg_to_rad(planet_degrees * 0.5)))
	_material.set_shader_parameter("planet_direction", planet_direction.normalized())
	_material.set_shader_parameter("planet_light", planet_light.normalized())
	_material.set_shader_parameter("planet_sea", planet_sea)
	_material.set_shader_parameter("planet_land", planet_land)
	_material.set_shader_parameter("sun_size", sin(deg_to_rad(sun_degrees * 0.5)))
