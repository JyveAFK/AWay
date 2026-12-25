class_name WayWheel
extends WayWorld
## Halcyon: a wheel-shaped station 4 to 32 km across, with a river and terraces all the way round the inside, and up towards the hub in its
## middle. It is a WayWorld, so the camera, the menus and the loading screen work with it as they do in the Way. What differs:
##
##  - The land goes round, and along (Z) is from one side wall to the other, 0 in the middle of the river.
##  - All of the wheel is always there. It is cut into pieces round the wheel, from wall to wall, and each splits in two as you get close,
##    again and again. A piece shows until both of its halves are ready, so there are no holes.
##  - The haze is air held between the walls, thinning out towards the hub. It is worked out from where it is, not from where you are, so
##    it is also right from outside (nothing takes you there yet: see keep_inside()).
##
## Give it WayWheelSettings. WayRingLight, WayWheelSky and WayWheelRoof go under it. The settings for trees, haze_curve, haze_scaling, view_distance and
## end_cap are not used.

@export_group("Wheel")
## Cuts across the land in each piece. More = rounder and finer land at every distance.
@export_range(8, 128) var piece_cuts: int = 32
## How far up the air reaches, as a share of the section's size: there it is 2.7 times thinner.
@export_range(0.05, 5.0, 0.01) var air_share: float = 0.6
## The haze where there is little of it is multiplied by this.
@export var thin_air_color: Color = Color(0.72, 0.74, 1.0)

@export_group("Wheel materials")
## Replaces the built-in side walls. See shaders/way_wheel_shell.gdshader.
@export var wall_material: Material
## Replaces the built-in water.
@export var water_material: Material

const _GAP: float = 1.0 # Metres kept from walls and roof, on top of the clearance asked for.

var _roof_rise: float = 0.0 # Metres from the top of the walls to the middle of the roof. 0 = there is none.


func _enter_tree() -> void:
	if _size > 0.0:
		return
	if not settings is WayWheelSettings:
		if settings != null:
			push_warning("WayWheel: needs WayWheelSettings. Using the built-in ones.")
		settings = make_settings()
	end_cap = false
	stand_in_levels = 0
	_centre = Vector2(0.0, roundf(settings.radius()))
	super()


static func make_settings() -> WayWheelSettings:
	var made: WayWheelSettings = WayWheelSettings.new()
	made.width = 8000.0
	made.water_level = -2.0
	return made


# ---------------------------------------------------------------- public helpers

func get_half_width() -> float:
	return settings.get_half_width()


## The far side is as hazy in a big wheel as in a small one.
func get_look_scale() -> float:
	return settings.width / 8000.0


## All of the wheel, from anywhere in it.
func get_view_distance() -> float:
	return settings.width * 1.5


## WayWheelRoof says here how far its middle is above the top of the walls. 0 = the wheel is open.
func set_roof(rise: float) -> void:
	_roof_rise = rise


## Height above the river banks of the roof at a scene position. INF = there is none.
func get_ceiling(p: Vector3) -> float:
	if _roof_rise <= 0.0:
		return INF
	var share: float = minf(absf(get_along(p)) / get_half_width(), 1.0)
	return settings.get_rim() + _roof_rise * sqrt(1.0 - share * share)


## Between the side walls, which curve in towards the land. Over an open wheel's walls it is the same as at their top. That is
## only because there is nothing to see outside yet; nothing else needs you to be inside.
func keep_off_start(p: Vector3, clearance: float) -> Vector3:
	var up: float = maxf(_radius - radius_of(p), settings.get_top_terrace() + clearance)
	var most: float = maxf(settings.wall_at(up) - clearance - _GAP, 0.0)
	p.z = clampf(p.z, -most - _origin, most - _origin)
	return p


func keep_inside(p: Vector3, clearance: float) -> Vector3:
	p = keep_off_start(p, clearance)
	var over: float = _radius - radius_of(p) - (get_ceiling(p) - clearance - _GAP)
	if over > 0.0:
		p -= up_at(p) * over
	return super(p, clearance)


func get_room(p: Vector3) -> float:
	var up: float = _radius - radius_of(p)
	var room: float = minf(super(p), settings.wall_at(up) - absf(get_along(p)))
	return maxf(minf(room, get_ceiling(p) - up), 0.0)


func push_look() -> void:
	super()
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("ring_half", get_half_width())
		m.set_shader_parameter("ring_middle", -_origin)
		m.set_shader_parameter("air_height", settings.get_section() * air_share)
		m.set_shader_parameter("thin_air_color", thin_air_color)


# ---------------------------------------------------------------- choosing pieces

func _find_roots() -> Array[Vector3i]:
	var roots: Array[Vector3i] = []
	for a: int in _around:
		roots.append(Vector3i(0, a, 0))
	return roots


func _visit(key: Vector3i, split_now: Dictionary) -> void:
	var distance: float = _cell_distance(key)
	var limit: float = _size / float(1 << key.x) * lod_distance * (merge_margin if _was_split.has(key) else 1.0)
	if key.x < _levels and distance < limit:
		split_now[key] = true
		_base[key] = true # What shows until both halves are there.
		_visit(Vector3i(key.x + 1, key.y * 2, 0), split_now)
		_visit(Vector3i(key.x + 1, key.y * 2 + 1, 0), split_now)
	else:
		_desired[key] = distance


## Metres from the target to the nearest part of a piece.
func _cell_distance(key: Vector3i) -> float:
	var size: float = _size / float(1 << key.x)
	var middle: float = (float(key.y) + 0.5) * size / _radius
	var turn: float = maxf(absf(angle_difference(middle, _eye.x)) - size / _radius * 0.5, 0.0)
	var off: float = maxf(absf(_eye.z) - get_half_width(), 0.0)
	return sqrt(maxf(_eye.y * _eye.y + _eye_ground * _eye_ground - 2.0 * _eye.y * _eye_ground * cos(turn), 0.0) + off * off)


func _cell_place(key: Vector3i) -> Vector3:
	return point((float(key.y) + 0.5) * _size / float(1 << key.x) / _radius, _radius, -_origin)


## Larger pieces first, as they show until the smaller ones are there; then the nearest in view.
func _sort_queue() -> void:
	_view_at = _view()
	var wait: Dictionary = {}
	for key: Vector3i in _queue:
		wait[key] = float(key.x) * 1.0e7 + _cell_distance(key) * _find_view_factor(key)
	_queue.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return wait[a] > wait[b])


func _find_view_factor(key: Vector3i) -> float:
	var to: Vector3 = (_cell_place(key) - _view_at[0]).normalized()
	return pow(view_priority, -to.dot(_view_at[1]))


## Shows each piece, or its two halves if they are wanted and there. Hides and keeps what is not wanted any more.
func _resolve() -> void:
	for key: Vector3i in _nodes.keys():
		if not (_desired.has(key) or _base.has(key)):
			_retire(key)
	var shown: Dictionary = {}
	for root: Vector3i in _find_roots():
		_show_piece(root, shown)
	for key: Vector3i in _nodes:
		_nodes[key].visible = shown.has(key)


func _show_piece(key: Vector3i, shown: Dictionary) -> void:
	var one: Vector3i = Vector3i(key.x + 1, key.y * 2, 0)
	var other: Vector3i = Vector3i(key.x + 1, key.y * 2 + 1, 0)
	if _was_split.has(key) and _nodes.has(one) and _nodes.has(other):
		_show_piece(one, shown)
		_show_piece(other, shown)
	else:
		shown[key] = true


# ---------------------------------------------------------------- building pieces

func _build_cell(key: Vector3i) -> Dictionary:
	var own: WayWheelSettings = settings.thread_copy()
	return {"key": key, "mesh": WayWheelBuilder.build(own, key, piece_cuts, _find_fit()), "trees": [] as Array[PackedFloat32Array]}


## Stretches textures a touch so that a whole number of them fits round the wheel.
func _find_fit() -> float:
	return maxf(roundf(TAU * _radius / TEXTURE_WRAP), 1.0) * TEXTURE_WRAP / (TAU * _radius)


func _add_cell(key: Vector3i, mesh: Mesh, planted: Array[PackedFloat32Array]) -> void:
	mesh.surface_set_material(0, ground_material)
	mesh.surface_set_material(1, wall_material)
	mesh.surface_set_material(2, water_material)
	super(key, mesh, planted)


## About what a piece takes. It has no triangles to share or to cut up.
func _make_pieces() -> void:
	pass


func _make_far_ends() -> void:
	pass


func _push_eye(_p: Vector3) -> void:
	pass


func _make_materials() -> void:
	var grey: NoiseTexture2D = NoiseTexture2D.new()
	grey.width = 256
	grey.height = 256
	grey.seamless = true
	grey.generate_mipmaps = true
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.03
	noise.fractal_octaves = 4
	grey.noise = noise
	if ground_material == null:
		var ground: ShaderMaterial = ShaderMaterial.new()
		ground.shader = load(_SHADERS + "way_wheel_ground.gdshader")
		ground.set_shader_parameter("detail_noise", grey)
		ground_material = ground
	if wall_material == null:
		var wall: ShaderMaterial = ShaderMaterial.new()
		wall.shader = load(_SHADERS + "way_wheel_shell.gdshader")
		wall_material = wall
	if water_material == null:
		var waves: NoiseTexture2D = grey.duplicate()
		waves.as_normal_map = true
		waves.bump_strength = 4.0
		var water: ShaderMaterial = ShaderMaterial.new()
		water.shader = load(_SHADERS + "way_water.gdshader")
		water.set_shader_parameter("wave_normal", waves)
		water.set_shader_parameter("clear_depth", settings.river_depth * 1.6)
		water_material = water
	for m: Material in [ground_material, wall_material, water_material]:
		add_material(m as ShaderMaterial)
	_push_origin()


func _push_origin() -> void:
	super()
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("ring_middle", -_origin)
