class_name WayWater
extends Node3D
## The lakes: one curved sheet at the same distance from the centre line all the way round,
## showing wherever the ground is lower. Put it under a WayWorld. How high the water is, whether
## there are lakes at all, and how they are dug are in the WaySettings (Lakes).

@export var shallow_color: Color = Color(0.10, 0.46, 0.46)
@export var deep_color: Color = Color(0.02, 0.11, 0.24)
## Metres of water the view passes through before the bottom can't be seen.
@export_range(1.0, 200.0) var clear_depth: float = 30.0
## How rough the surface is. 0 = a mirror.
@export_range(0.0, 1.0) var ripples: float = 0.25
## Replaces the built-in water material. A ShaderMaterial can include way_light.gdshaderinc.
@export var water_material: Material
## Flat pieces the sheet is made of around the tube. Wider tubes than 10 km get more, so that the flat
## pieces stay as close to the real curve.
@export_range(64, 2048) var segments: int = 512

const _ROWS: int = 12 # Each way along from the camera, every one twice as long as the last.

var _way: WayWorld
var _sheet: MeshInstance3D


func _ready() -> void:
	_way = get_parent() as WayWorld
	if _way == null or not _way.settings.lakes:
		if _way == null:
			push_warning("WayWater: put this node under a WayWorld.")
		set_process(false)
		return
	if water_material == null:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load("res://addons/way/shaders/way_water.gdshader")
		m.render_priority = -1 # Before the line: both are see-through, and lakes overhead are behind it.
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.frequency = 0.03
		noise.fractal_octaves = 4
		var waves: NoiseTexture2D = NoiseTexture2D.new()
		waves.width = 256
		waves.height = 256
		waves.seamless = true
		waves.generate_mipmaps = true
		waves.as_normal_map = true
		waves.bump_strength = 6.0
		waves.noise = noise
		m.set_shader_parameter("wave_normal", waves)
		water_material = m
	_sheet = MeshInstance3D.new()
	_sheet.mesh = _make_sheet(_way.get_radius() - _way.settings.water_level)
	_sheet.material_override = water_material
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sheet)
	if water_material is ShaderMaterial:
		_way.add_material(water_material)
	_way.origin_shifted.connect(func(_offset: Vector3) -> void: _push_origin())
	_push_origin()
	push_look()


## Sends the water's settings to the shader. Call it after changing them while running.
func push_look() -> void:
	if water_material is ShaderMaterial:
		water_material.set_shader_parameter("shallow_color", shallow_color)
		water_material.set_shader_parameter("deep_color", deep_color)
		water_material.set_shader_parameter("clear_depth", clear_depth)
		water_material.set_shader_parameter("ripples", ripples)
	if _way.ground_material is ShaderMaterial:
		_way.ground_material.set_shader_parameter("water_color", deep_color)


func _push_origin() -> void:
	if water_material is ShaderMaterial:
		water_material.set_shader_parameter("along_wrap", fposmod(_way.get_origin(), WayWorld.TEXTURE_WRAP))


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		var centre: Vector2 = _way.get_centre()
		_sheet.position = Vector3(centre.x, centre.y, camera.global_position.z)


## A tube seen from the inside, as long as the view both ways. UV.x = metres around, stretched so a
## whole number of wave textures fits.
func _make_sheet(radius: float) -> ArrayMesh:
	var rows: PackedFloat32Array = PackedFloat32Array([0.0])
	for k: int in _ROWS:
		var z: float = _way.get_view_distance() / float(1 << (_ROWS - 1 - k))
		rows.append(z)
		rows.insert(0, -z)
	var around: float = maxf(roundf(TAU * radius / WayWorld.TEXTURE_WRAP), 1.0) * WayWorld.TEXTURE_WRAP
	var pieces: int = ceili(float(segments) * sqrt(maxf(radius * 2.0 / WaySettings.USUAL_WIDTH, 1.0)))
	var vw: int = pieces + 1
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	for row: int in rows.size():
		for k: int in vw:
			var p: Vector3 = WayFrame.point(TAU * float(k % pieces) / float(pieces), radius, rows[row])
			vertices.append(p)
			normals.append(WayFrame.up_at(p))
			uvs.append(Vector2(around * float(k) / float(pieces), 0.0))
			if row > 0 and k > 0:
				var d: int = row * vw + k
				indices.append_array([d - vw - 1, d - vw, d - 1, d - vw, d, d - 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
