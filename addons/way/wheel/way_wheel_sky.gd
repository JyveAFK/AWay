class_name WayWheelSky
extends WayRingSky
## What is round a wheel station: the stars of the Ringworld, with a coloured nebula among them, and a planet, either some way off or right below, in a low orbit. Put it under a WayWheel.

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

@export_group("Low orbit")
## The station goes round close to the planet, whose horizon stands over the side wall. OFF = the planet above, some way off. Call rebuild() after changing it while running.
@export var low_orbit: bool = false
## Kilometres above the ground. Lower = a flatter horizon, and more of the sky filled. Real stations are at about 400.
@export_range(100.0, 40000.0, 10.0, "exp") var orbit_height: float = 420.0
## The planet's own size: kilometres from its middle to the ground.
@export_range(500.0, 70000.0, 10.0, "exp") var planet_radius: float = 6400.0
## Where down is, towards the planet: X and Y across the wheel, Z out of its side.
@export var orbit_direction: Vector3 = Vector3(0.12, -0.55, 0.82)
## Where the sun is that lights it, in place of planet_light.
@export var orbit_light: Vector3 = Vector3(-0.50, 0.75, 0.10)
## Minutes to go round it once, which moves the land by under you. 0 = it stands still. Real stations at 400 km take 92.
@export_range(0.0, 1440.0, 1.0) var orbit_minutes: float = 92.0
## Where over the planet you start: degrees round it, and north of its equator.
@export var orbit_start: Vector2 = Vector2(215.0, 18.0)
@export_range(0.0, 8.0, 0.05) var orbit_sunlight: float = 2.6
@export_range(0.0, 1.0, 0.01) var orbit_clouds: float = 0.45
## Another number, another planet.
@export var orbit_seed: int = 1
@export_range(0.0, 1.0, 0.01) var orbit_sea: float = 0.62
## Pixels round the planet of the maps of land and clouds, which are made once at the start.
@export_enum("1024:1024", "2048:2048", "4096:4096", "8192:8192") var map_size: int = 4096
## A picture of your own of the whole planet, twice as wide as it is high, with north at the top. Empty = the built-in land and sea.
@export var planet_picture: Texture2D
## And one of its clouds, in grey: white is cloud.
@export var cloud_picture: Texture2D

var _maps: WayPlanetMaps
var _gone_round: float = 0.0 # Of the planet, in radians.


func _ready() -> void:
	super()
	if _ring != null:
		rebuild()


## Makes the maps for a low orbit, if they are needed. Call it after changing what planet it is, or low_orbit, while running.
func rebuild() -> void:
	if _maps != null:
		_maps.queue_free()
		_maps = null
	if low_orbit:
		_maps = WayPlanetMaps.new()
		_maps.size = map_size
		_maps.number = orbit_seed
		_maps.sea_share = orbit_sea
		_maps.finished.connect(func(land: Texture2D, clouds: Texture2D, detail: Texture2D) -> void:
			_material.set_shader_parameter("planet_land_map", land)
			_material.set_shader_parameter("planet_cloud_map", clouds)
			_material.set_shader_parameter("planet_detail", detail)
			_maps.queue_free()
			_maps = null)
		add_child(_maps)
	push_look()
	if _ring is WayWheel:
		(_ring as WayWheel).push_hull_look()


## True while the maps are being made.
func is_loading() -> bool:
	return _maps != null and DisplayServer.get_name() != "headless"


## From the station to the planet that shows, one unit long.
func get_planet_way() -> Vector3:
	return (orbit_direction if low_orbit else planet_direction).normalized()


## The same to its sun.
func get_sun_way() -> Vector3:
	return (orbit_light if low_orbit else planet_light).normalized()


## How much light it throws on the station: 1 = a planet that fills a third of the sky.
func get_planet_glow() -> float:
	return 1.3 if low_orbit else planet_degrees / 68.0


func _process(delta: float) -> void:
	super(delta)
	if low_orbit and orbit_minutes > 0.0:
		_gone_round = fposmod(_gone_round + delta / (orbit_minutes * 60.0) * TAU, TAU)
		_push_turn()


## Turns the planet so that the station is over the right place, on its way along the wheel's length.
func _push_turn() -> void:
	var up: Vector3 = -get_planet_way()
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.UP).normalized()
	var north: float = deg_to_rad(orbit_start.y)
	var pole: Vector3 = (side * cos(north) + up * sin(north)).normalized()
	var out: Vector3 = up.slide(pole).normalized()
	var axes: Basis = Basis(pole, _gone_round - deg_to_rad(orbit_start.x)) * Basis(out, pole, out.cross(pole))
	_material.set_shader_parameter("planet_turned", axes.transposed())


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
	_material.set_shader_parameter("planet_size", 0.0 if low_orbit else sin(deg_to_rad(planet_degrees * 0.5)))
	_material.set_shader_parameter("planet_direction", get_planet_way())
	_material.set_shader_parameter("planet_light", get_sun_way())
	_material.set_shader_parameter("planet_sea", planet_sea)
	_material.set_shader_parameter("planet_land", planet_land)
	_material.set_shader_parameter("sun_size", sin(deg_to_rad(sun_degrees * 0.5)))
	_material.set_shader_parameter("orbit_distance", 1.0 + orbit_height / planet_radius if low_orbit else 0.0)
	_material.set_shader_parameter("planet_sunlight", orbit_sunlight)
	_material.set_shader_parameter("planet_cloudiness", orbit_clouds)
	_material.set_shader_parameter("planet_air_height", 22.0 / planet_radius)
	_material.set_shader_parameter("planet_picture", planet_picture)
	_material.set_shader_parameter("planet_cloud_picture", cloud_picture)
	_material.set_shader_parameter("has_planet_picture", planet_picture != null)
	_material.set_shader_parameter("has_cloud_picture", cloud_picture != null)
	_push_turn()
