class_name WayLight
extends Node3D
## The glowing centre line. Put it under a WayWorld.
##
## It draws the line itself, gives the haze its glow, and turns your DirectionalLight3D (sun) to
## point at the ground nearest the camera. The light's own colour and energy light the land: the
## ground shader takes them but works out the direction from the centre line, so the land is lit
## all the way round. Ordinary materials get the light as it is, which is right close by.

## The scene's light. Its direction is set here; colour, energy and shadows are yours to tune.
## The ground casts no shadow, so shadows only matter once there are other things in the scene.
@export var sun: DirectionalLight3D

@export_group("Line")
@export var line_color: Color = Color(1.0, 0.95, 0.84)
## Metres from the middle of the line to its edge.
@export_range(1.0, 1000.0) var line_radius: float = 70.0
## Above 1 it blooms, if the scene's Environment has glow on.
@export_range(0.0, 16.0) var line_brightness: float = 3.0
## The line fades out this close to the camera, so you can fly through it.
@export_range(0.0, 10000.0) var near_fade: float = 1500.0
## Replaces the built-in line material.
@export var line_material: Material

@export_group("Glow")
## Light caught by the haze around the line. 0 = none.
@export_range(0.0, 4.0) var glow_strength: float = 0.1

var _way: WayWorld
var _line: MeshInstance3D


func _ready() -> void:
	_way = get_parent() as WayWorld
	if _way == null:
		push_warning("WayLight: put this node under a WayWorld.")
		set_process(false)
		return
	if line_material == null:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load("res://addons/way/shaders/way_line.gdshader")
		line_material = m
	var tube: CylinderMesh = CylinderMesh.new() # One metre long; stretched in _process().
	tube.top_radius = line_radius
	tube.bottom_radius = line_radius
	tube.height = 1.0
	tube.radial_segments = 48
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	_line = MeshInstance3D.new()
	_line.mesh = tube
	_line.material_override = line_material
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	if line_material is ShaderMaterial:
		_way.add_material(line_material)
	push_look()


## Sends the line's settings to the shaders. Call it after changing them while running.
func push_look() -> void:
	if line_material is ShaderMaterial:
		line_material.set_shader_parameter("brightness", line_brightness)
		line_material.set_shader_parameter("near_fade", near_fade)
	_way.set_light_values({"line_color": line_color, "line_radius": line_radius, "glow_strength": glow_strength})


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var p: Vector3 = camera.global_position
	# From the start of the Way (or of the passage behind it) if it is closed, or as far back as the view goes, to as
	# far ahead.
	var from: float = p.z - _way.get_view_distance()
	if _way.end_cap:
		from = maxf(from, -_way.get_origin() - _way.get_passage_length())
	var to: float = p.z + _way.get_view_distance()
	var centre: Vector2 = _way.get_centre()
	_line.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(1.0, to - from, 1.0)), Vector3(centre.x, centre.y, (from + to) * 0.5))
	# On the line itself every way is down: keep the last direction there.
	if sun != null and _way.radius_of(p) > 1.0:
		sun.global_basis = Basis.looking_at(-_way.up_at(p), Vector3.BACK)
