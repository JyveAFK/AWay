class_name WayClouds
extends Node3D
## Clouds all round the tube, between the land and the centre line. Put it under a WayWorld.
##
## One block of cloud (WayCloudData) is rolled into a shell, so it meets itself round the tube, and
## repeats along it. Two small images take turns: each frame a shader looks through the shell into one,
## smoothed with the other from the frame before, and a sheet over the whole screen puts it in the
## scene. From WebSDFCloud's WebCloudRenderer.

enum Quality { LOW, MEDIUM, HIGH }

## Off = no clouds, and no cost. Can be changed while running, like most of these.
@export var enabled: bool = true
## How cloudy it is. 0 = none, 1 = everything there is in the block, which covers over half of the land.
@export_range(0.0, 1.0) var amount: float = 0.22
## How much cloudier some regions are than others. 0 = the same everywhere. Regions are for a Ringworld: some 30 to 200 km long.
@export_range(0.0, 1.0) var variety: float = 0.0

@export_group("Quality")
## How finely the clouds are looked through. Lower is faster and grainier, and thins far clouds.
@export var quality: Quality = Quality.MEDIUM
## Size of the cloud image next to the 3D view (the screen, times the viewport's 3D scale if that is below 1). The main speed setting: 0.5 is a quarter of the pixels.
@export_range(0.2, 1.0, 0.05) var resolution_scale: float = 0.5
## How much of each frame is kept from the one before. Lower = grainier, but nothing smears.
@export_range(0.0, 0.97) var smoothing: float = 0.9
## Clouds fade out before this many metres, and further in tubes wider than 10 km (haze_scaling on WayWorld).
## Shorter is faster.
@export_range(5000.0, 80000.0, 1000.0) var draw_distance: float = 45000.0
## Beyond draw_distance, paint clouds on the land and lakes. For a Ringworld, whose land you see from very far away.
@export var paint_far: bool = false

@export_group("Place")
## Metres from the tube wall, where the land begins, up to the flat bases. The same in any tube, though never more than
## HIGHEST of the way to the centre line. In a wheel station it grows with the land, as do cloud_scale and wall_gap. Much lower than 1000, and hilltops reach into them.
@export_range(100.0, 20000.0, 50.0) var cloud_height: float = 1000.0:
	set(value):
		cloud_height = value
		if _sheet != null:
			_fit()
			_last_valid = false
## Size of the clouds. Only whole blocks fit round the tube, so it goes in jumps: about 1, 0.5, 0.33.
## Read at the start.
@export_range(0.05, 1.0) var cloud_scale: float = 1.0
## Metres per second the clouds drift along the Way. Below 0 = towards the start.
@export_range(-100.0, 100.0, 0.5) var drift: float = 8.0
## Metres per second the clouds turn round the centre line, measured at their flat bases. Above 0 =
## clockwise, looking down the Way. Together with drift they corkscrew.
@export_range(-100.0, 100.0, 0.5) var spin: float = 0.0

## Metres from a Ringworld's walls without clouds: they thin out from twice as far. Beside a wall, a cloud's shadow is a streak
## all the way down it. 0 = clouds right up to the walls. Not used in the Way.
@export_range(0.0, 10000.0, 100.0) var wall_gap: float = 1000.0

@export_group("Look")
## How quickly cloud stops light. Lower = mistier.
@export_range(0.0, 0.2, 0.001) var thickness: float = 0.05
## How much the noise eats into the clouds, and into their edges.
@export_range(0.0, 1.0) var erosion: float = 0.72
@export_range(0.0, 1.0) var edge_erosion: float = 0.55
## Brightness of the light from the centre line on the clouds. It takes the scene light's colour and energy.
@export_range(0.0, 4.0) var brightness: float = 0.75
## Light from all round, which fills the shaded sides.
@export_range(0.0, 2.0) var fill_light: float = 0.35
## How dark the land is under cloud. 0 = no shadows.
@export_range(0.0, 1.0) var shadows: float = 0.5

@export_group("Your own")
## A block of cloud from tools/bake_clouds.gd. Empty = the built-in one.
@export var data: WayCloudData

@export_group("Debug")
## Shows the work done for each pixel: blue little, yellow a lot, red ran out of steps.
@export var show_steps: bool = false

## The view they are drawn for, if that is not the scene's own: they can only be drawn for one at a time.
var drawn_for: Viewport:
	set(value):
		drawn_for = value
		_last_valid = false

const HIGHEST: float = 0.7 ## The most of the way from the tube wall to the centre line that the bases can be.

const _DATA: String = "res://addons/way/clouds/way_clouds.res"
const _STEPS: Array[int] = [64, 96, 144]
const _LIGHT_STEPS: Array[int] = [3, 4, 5]
const _STEP_LENGTHS: Array[float] = [80.0, 55.0, 38.0]
const _BOUNCE: Color = Color(0.62, 0.66, 0.55) # The colour of light coming back up from the land.
const _FAR_AMOUNTS: Array[float] = [0.125, 0.25, 0.5, 1.0] # As in way_cloud_far.gdshaderinc.
const _JUMP: float = 2000.0 # A camera that moves this far in a frame was put there: start afresh.

var _way: WayWorld
var _line: WayLight
var _sun: DirectionalLight3D # The one that WayLight or WayRingLight turns.
var _painted: Array[ShaderMaterial] = [] # Land and water that show far clouds.
var _views: Array[SubViewport] = []
var _marches: Array[ShaderMaterial] = [] # One for each view, each reading the other.
var _sheet: MeshInstance3D
var _sheet_material: ShaderMaterial
var _scale: float = 1.0 # Block metres to scene metres.
var _drifted: float = 0.0 # Metres since the start.
var _turned: float = 0.0 # Radians round the centre line since the start.
var _frame: int = 0
var _last_valid: bool = false
var _last_view: Projection = Projection.IDENTITY
var _last_eye: Vector3 = Vector3.ZERO
var _shown_steps: bool = false


func _ready() -> void:
	set_process(false)
	_way = get_parent() as WayWorld
	if _way == null:
		push_warning("WayClouds: put this node under a WayWorld.")
		return
	if data == null:
		data = load(_DATA) as WayCloudData
	if data == null or not data.is_baked():
		push_warning("WayClouds: the cloud data is not baked. Run tools/bake_clouds.gd.")
		return
	for child: Node in _way.get_children():
		if child is WayLight:
			_line = child
		if child is WayLight or child is WayRingLight:
			_sun = child.sun
	process_priority = 1000 # After whatever moves the camera, and the world.
	if enabled and amount > 0.0:
		_make()
	_way.origin_shifted.connect(_on_origin_shifted)
	set_process(true)


## Distance from the centre line to the bottom of the clouds, and to the top.
func get_base_radius() -> float:
	return _way.get_radius() - _way.fit_cloud_height(cloud_height)


func get_top_radius() -> float:
	return get_base_radius() - data.height * _find_scale()


## Whole blocks round the tube.
func get_tiles() -> int:
	return maxi(roundi(TAU * get_base_radius() / (data.tile_size * maxf(cloud_scale * _way.get_cloud_size(), 0.01))), 1)


## Everything that costs something, so it waits until clouds are first wanted.
func _make() -> void:
	_make_nodes()
	_fit()


func _make_nodes() -> void:
	var shape: ImageTexture3D = data.make_shape()
	var map: ImageTexture = data.make_map()
	var billows: ImageTexture3D = data.make_billows()
	var wisps: ImageTexture3D = data.make_wisps()
	for i: int in 2:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load("res://addons/way/shaders/way_cloud_march.gdshader")
		m.set_shader_parameter("cloud_shape", shape)
		m.set_shader_parameter("cloud_map", map)
		m.set_shader_parameter("billows", billows)
		m.set_shader_parameter("wisps", wisps)
		var rect: ColorRect = ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.material = m
		var view: SubViewport = SubViewport.new()
		view.transparent_bg = true
		view.use_hdr_2d = true
		view.disable_3d = true
		view.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.add_child(rect)
		add_child(view)
		_views.append(view)
		_marches.append(m)
		_way.add_material(m)
	for i: int in 2:
		_marches[i].set_shader_parameter("last_image", _views[1 - i].get_texture())
	_sheet_material = ShaderMaterial.new()
	_sheet_material.shader = load("res://addons/way/shaders/way_clouds.gdshader")
	_sheet_material.set_shader_parameter("cloud_map", map)
	# After the water and a Ringworld's roof, before the line, which works out for itself what is in front of it.
	_sheet_material.render_priority = 2
	_way.add_material(_sheet_material)
	if _line != null and _line.line_material is ShaderMaterial:
		_line.line_material.render_priority = 3
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_sheet = MeshInstance3D.new()
	_sheet.mesh = quad
	_sheet.material_override = _sheet_material
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.custom_aabb = AABB(Vector3.ONE * -1.0e6, Vector3.ONE * 2.0e6)
	add_child(_sheet)
	if paint_far:
		_prepare_far()


## Finds what shows painted clouds, and gives it a map of how much of the land they hide.
func _prepare_far() -> void:
	for m: ShaderMaterial in _way.get_materials():
		if m.shader != null and m.shader.code.contains("way_cloud_far.gdshaderinc"):
			_painted.append(m)
	var covers: PackedByteArray = PackedByteArray()
	covers.resize(data.map_bytes.size() * 2)
	for i: int in range(0, data.map_bytes.size(), 2):
		var overhead: float = float(data.map_bytes[i]) / 255.0
		var keep: float = float(data.map_bytes[i + 1]) / 255.0
		for k: int in 4: # As the shadows do it in way_clouds.gdshader.
			var left: float = 1.0 - clampf((1.0 - keep - _FAR_AMOUNTS[k]) * 5.0, 0.0, 1.0)
			covers[i * 2 + k] = roundi((1.0 - exp(-overhead * left * 6.0)) * 255.0)
	var image: Image = Image.create_from_data(data.voxels.x, data.voxels.z, false, Image.FORMAT_RGBA8, covers)
	image.generate_mipmaps()
	var map: ImageTexture = ImageTexture.create_from_image(image)
	for m: ShaderMaterial in _painted:
		m.set_shader_parameter("far_cloud_map", map)


## Stops painting far clouds, while there are none.
func _clear_far() -> void:
	for m: ShaderMaterial in _painted:
		m.set_shader_parameter("far_clouds", 0.0)


## How far away the last real clouds are, in metres.
func get_draw_distance() -> float:
	return minf(draw_distance * _way.get_look_scale(), _way.get_view_distance())


## Stretches the block so that a whole number of them goes round the middle of the shell.
func _find_scale() -> float:
	return TAU * get_base_radius() / (float(get_tiles()) * data.tile_size + PI * data.height)


func _fit() -> void:
	var tiles: int = get_tiles()
	_scale = _find_scale()
	var top: float = get_top_radius()
	var middle: float = (get_base_radius() + top) * 0.5
	for m: ShaderMaterial in ([_marches[0], _marches[1], _sheet_material] as Array[ShaderMaterial]) + _painted:
		m.set_shader_parameter("cloud_base", get_base_radius())
		m.set_shader_parameter("cloud_top", top)
		m.set_shader_parameter("cloud_tiles", float(tiles))
		m.set_shader_parameter("cloud_tile_length", data.tile_size * _scale)
	for m: ShaderMaterial in _marches:
		m.set_shader_parameter("shape_layers", float(data.voxels.y))
		m.set_shader_parameter("shape_reach", data.reach * _scale)
		m.set_shader_parameter("shape_margin", data.margin() * _scale)
		# Clouds are closest together at the top. The straight way between two places is also shorter
		# than the way round: by the most over the longest distance stored, in a shell close to the line.
		var bend: float = data.reach * _scale / (2.0 * top)
		m.set_shader_parameter("squeeze", top / middle * minf(sin(minf(bend, PI * 0.5)) / bend, 0.98))
		m.set_shader_parameter("billow_size", 600.0 * _scale)
		m.set_shader_parameter("wisp_size", 170.0 * _scale)
		m.set_shader_parameter("cloud_size", _scale if _way is WayWheel else 1.0)


func _on_origin_shifted(offset: Vector3) -> void:
	# The last frame's camera expects places as they were before the move.
	_last_view = _last_view * Projection(Transform3D(Basis.IDENTITY, offset))
	_last_eye -= offset


func _process(delta: float) -> void:
	if _sheet == null:
		if not enabled or amount <= 0.0:
			return
		_make()
	var turn_now: float = spin * delta / get_base_radius()
	_drifted += drift * delta
	_turned += turn_now
	var view: Viewport = drawn_for if drawn_for != null else get_viewport()
	var camera: Camera3D = view.get_camera_3d()
	var on: bool = enabled and amount > 0.0 and is_visible_in_tree() and camera != null and not view.disable_3d
	_sheet.visible = on
	if not on:
		if _last_valid:
			_show_line(null)
			_clear_far()
		_last_valid = false
		return
	var eye: Transform3D = camera.get_camera_transform().orthonormalized()
	var projection: Projection = camera.get_camera_projection()
	var screen: Vector2 = view.get_visible_rect().size
	screen *= minf(view.scaling_3d_scale, 1.0) # Drawn smaller, the rest needs no finer clouds.
	var color_size: Vector2i = Vector2i((screen * resolution_scale).ceil()).max(Vector2i(16, 16))
	color_size.y += color_size.y % 2 # So that the two halves of the depth column fit.
	@warning_ignore("integer_division")
	var image_size: Vector2i = Vector2i(color_size.x * 2 + (color_size.x + 1) / 2, color_size.y)
	if _views[0].size != image_size:
		for half: SubViewport in _views:
			half.size = image_size
		_last_valid = false
	if show_steps != _shown_steps or eye.origin.distance_to(_last_eye) > _JUMP:
		_shown_steps = show_steps
		_last_valid = false

	_frame += 1
	var turn: int = _frame % 2
	var m: ShaderMaterial = _marches[turn]
	var image: ViewportTexture = _views[turn].get_texture()
	var along: float = fposmod(_way.get_origin() - _drifted, data.tile_size * _scale)
	var angle: float = _way.angle_of(eye.origin)
	var place: Dictionary[String, Variant] = {
		"cloud_along": along,
		"cloud_from": Vector2(sin(angle), cos(angle)),
		"cloud_turn": fposmod((angle - _turned) / TAU * float(get_tiles()), 1.0),
		"cloud_region": wrapf(angle - _turned, -PI, PI),
		"cloud_amount": amount,
		"cloud_variety": variety,
		"cloud_wall_gap": wall_gap * _way.get_cloud_size(),
	}
	for shown: ShaderMaterial in ([m, _sheet_material] as Array[ShaderMaterial]) + _painted:
		for key: String in place:
			shown.set_shader_parameter(key, place[key])
	for painted: ShaderMaterial in _painted:
		painted.set_shader_parameter("far_clouds", get_draw_distance())
	m.set_shader_parameter("camera_position", eye.origin)
	m.set_shader_parameter("camera_basis", eye.basis)
	m.set_shader_parameter("inverse_projection", projection.inverse())
	m.set_shader_parameter("last_view_projection", _last_view)
	m.set_shader_parameter("last_image_valid", _last_valid)
	m.set_shader_parameter("moved_along", drift * delta)
	m.set_shader_parameter("moved_turn", Vector2.from_angle(turn_now))
	m.set_shader_parameter("frame", _frame)
	m.set_shader_parameter("color_size", color_size)
	# The noise slides through the clouds a little, so they change shape as they go.
	m.set_shader_parameter("billow_along", fposmod(_way.get_origin() - _drifted * 1.3, 600.0 * _scale))
	m.set_shader_parameter("wisp_along", fposmod(_way.get_origin() - _drifted * 1.6, 170.0 * _scale))
	m.set_shader_parameter("billow_turn", Vector2.from_angle(fposmod(_turned * 1.3, TAU)))
	m.set_shader_parameter("wisp_turn", Vector2.from_angle(fposmod(_turned * 1.6, TAU)))
	_push_look(m)
	_views[turn].render_target_update_mode = SubViewport.UPDATE_ONCE

	_sheet_material.set_shader_parameter("cloud_image", image)
	_sheet_material.set_shader_parameter("color_size", color_size)
	_sheet_material.set_shader_parameter("shadows_until", get_draw_distance() if paint_far or _way is WayRing or _way is WayWheel else 1.0e9)
	_sheet_material.set_shader_parameter("shadows_down_to", -15.0 if _way is WayWheel else -1.0e9)
	_sheet_material.set_shader_parameter("shadows", shadows)
	_show_line(image, float(color_size.x) / float(image_size.x))

	_last_view = projection * Projection(eye.affine_inverse())
	_last_eye = eye.origin
	_last_valid = true


func _push_look(m: ShaderMaterial) -> void:
	var light: Color = Color.WHITE
	if _sun != null:
		light = _sun.light_color.srgb_to_linear() * (_sun.light_energy if _sun.is_visible_in_tree() else 0.0)
	var haze: Color = _way.haze_color.srgb_to_linear()
	m.set_shader_parameter("light_color", _vector(light) * brightness)
	m.set_shader_parameter("shade_color", _vector(haze) * fill_light)
	m.set_shader_parameter("bounce_color", _vector(haze * _BOUNCE) * fill_light)
	m.set_shader_parameter("thickness", thickness / _scale)
	m.set_shader_parameter("erosion", erosion)
	m.set_shader_parameter("edge_erosion", edge_erosion)
	m.set_shader_parameter("draw_distance", get_draw_distance())
	m.set_shader_parameter("max_steps", _STEPS[quality])
	m.set_shader_parameter("light_steps", _LIGHT_STEPS[quality])
	m.set_shader_parameter("step_length", _STEP_LENGTHS[quality] * _scale)
	m.set_shader_parameter("smoothing", smoothing)
	m.set_shader_parameter("show_steps", show_steps)


func _vector(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


## The built-in line hides itself behind the clouds on this side of it.
func _show_line(image: Texture2D, share: float = 0.4) -> void:
	if _line != null and _line.line_material is ShaderMaterial:
		_line.line_material.set_shader_parameter("cloud_image", image)
		_line.line_material.set_shader_parameter("cloud_image_share", share)
