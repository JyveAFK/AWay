class_name WayWheel
extends WayWorld
## Halcyon: a wheel-shaped station 4 to 32 km across, with a river and terraces all the way round the inside, and up towards the hub in its
## middle. It is a WayWorld, so the camera, the menus and the loading screen work with it as they do in the Way. What differs:
##
##  - The land goes round, and along (Z) is from one side wall to the other, 0 in the middle of the river.
##  - All of the wheel is always there. It is cut into pieces round the wheel, from wall to wall, and each splits in two as you get close,
##    again and again. A piece shows until both of its halves are ready, so there are no holes.
##  - The haze is air held between the walls, thinning out towards the hub. It is worked out from where it is, not from where you are, so
##    it is also right from outside.
##  - You can go anywhere but through what is solid: see WayWheelShape. Open, the way out is over the walls; with the glass roof, through its hatches.
##    Outside there is no up: see get_pull_share().
##
## Give it WayWheelSettings. WayRingLight, WayWheelSky, WayWheelRoof, WayWheelHull and WayWheelHub go under it, in that order, then WayTrees, WayWheelHomes and WayClouds. The settings for haze_curve, haze_scaling, view_distance and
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
## Replaces the built-in metal of the hull, spokes and hub. See shaders/way_wheel_hull.gdshader.
@export var hull_material: Material

const FURTHEST: float = 2.0 ## How far from the hub you can get, in widths of the wheel.
const _OUTDOORS: float = 0.35 # Over this much of the section's size, up fades away as you leave.
const _BALL: float = 0.5 # Metres that WayPhysics keeps the middle of things off walls and glass, at least.
const _MOST_STEPS: int = 64 # In one move.
const _CLOSE: float = 30.0 # Metres above the top terrace, under which the land's exact height is looked up.

var _shape: WayWheelShape
var _fit: float = 1.0
var _plans: Dictionary[int, WayWheelPlan] = {} # By area. What is in them never changes.
var _begun_plans: Dictionary[int, WayWheelPlan] = {} # See find_plan_slowly().
var _plan_lock: Mutex = Mutex.new()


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
	_fit = _find_fit()
	_shape = WayWheelShape.new(settings)
	super()


static func make_settings() -> WayWheelSettings:
	var made: WayWheelSettings = WayWheelSettings.new()
	made.width = 8000.0
	made.water_level = -2.0
	return made


# ---------------------------------------------------------------- public helpers

func get_half_width() -> float:
	return settings.get_half_width()


## Round the wheel.
func ahead_at(angle: float) -> Vector3:
	return WayFrame.basis_at(angle).x


## The far side is as hazy in a big wheel as in a small one.
func get_look_scale() -> float:
	return settings.width / 8000.0


## All of the wheel, from anywhere in it.
func get_view_distance() -> float:
	return settings.width * 1.5


## What is solid. WayWheelRoof, WayWheelHull and WayWheelHub fill it in.
func get_shape() -> WayWheelShape:
	return _shape


## How many areas the land is cut into for what stands on it: see WayWheelPlan.
func count_areas() -> int:
	return WayWheelPlan.count_areas(settings, _fit)


## What stands in an area. Can be called on any thread.
func find_plan(area: int) -> WayWheelPlan:
	_plan_lock.lock()
	var plan: WayWheelPlan = _plans.get(area)
	_plan_lock.unlock()
	if plan == null: # Two threads may both make it, and get the same.
		plan = WayWheelPlan.build(settings.thread_copy(), area, _fit)
		_plan_lock.lock()
		_plans[area] = plan
		_plan_lock.unlock()
	return plan


## The same, a little at a time, on the main thread: null until it is done. For where there are no threads.
func find_plan_slowly(area: int) -> WayWheelPlan:
	if _plans.has(area):
		return _plans[area]
	if not _begun_plans.has(area):
		_begun_plans[area] = WayWheelPlan.begin(settings.thread_copy(), area, _fit)
	elif _begun_plans[area].fill_next():
		_plans[area] = _begun_plans[area]
		_begun_plans.erase(area)
	return _plans.get(area)


func make_ground_tile() -> WayGroundTile:
	return WayWheelGroundTile.new()


func make_solids() -> WaySolids:
	return WayWheelSolids.new(self)


func get_ground_squares() -> int:
	return piece_cuts


func make_tree_placer() -> WayTreePlacer:
	return WayWheelTreePlacer.new()


## Clouds grow with the land, and stay clear of the top of the walls and of the roof.
func get_cloud_size() -> float:
	return settings.get_section() / 440.0


func fit_cloud_height(height: float) -> float:
	return clampf(height * get_cloud_size(), settings.get_section() * 0.85, settings.get_section() * (0.95 if _shape.roof_rise > 0.0 else 1.3))


## Puts what is made once and shown all the way round (WayWheelShape.pieces times) in its places.
func place_pieces(shown: Array) -> void:
	for i: int in shown.size():
		var angle: float = _shape.piece_angle(i)
		shown[i].transform = Transform3D(WayFrame.basis_at(angle), point(angle, _radius, -_origin))


## Height above the river banks of the roof at a scene position. INF = there is none.
func get_ceiling(p: Vector3) -> float:
	if _shape.roof_rise <= 0.0:
		return INF
	var share: float = minf(absf(get_along(p)) / get_half_width(), 1.0)
	return settings.get_rim() + _shape.roof_rise * sqrt(1.0 - share * share)


## True between the walls: over the land, and under the roof if there is one. An open wheel has all of its middle in it.
func is_inside(p: Vector3) -> bool:
	var up: float = _radius - radius_of(p)
	return up > -settings.get_section() * 0.1 and absf(get_along(p)) < settings.wall_at(maxf(up, settings.get_top_terrace())) and up < get_ceiling(p)


## 1 inside, fading to 0 a little way over the walls, above the roof or below the hull.
func get_pull_share(p: Vector3) -> float:
	var up: float = _radius - radius_of(p)
	var out: float = maxf(absf(get_along(p)) - get_half_width(), -settings.get_section() * 0.14 - up)
	if _shape.roof_rise > 0.0:
		out = maxf(out, up - get_ceiling(p))
	return 1.0 - smoothstep(0.0, _OUTDOORS * settings.get_section(), out)


## Over the land and its walls' feet, and under the roof if there is one, also a little under the ground, for what slipped through.
func has_ground(p: Vector3) -> bool:
	var up: float = _radius - radius_of(p)
	return up > -settings.get_section() * 0.1 and absf(get_along(p)) < get_half_width() and up < get_ceiling(p)


## The light in the hub.
func get_light_distance(p: Vector3) -> float:
	return p.distance_to(get_hub())


## The river. Its surface is level with where you are along it.
func find_water(p: Vector3) -> Vector4:
	var angle: float = angle_of(p)
	var wide: float = WayWheelProfile.new(settings, settings.round_at(sin(angle), -cos(angle))).river
	var to: Vector3 = point(angle, _radius - settings.water_level, clampf(get_along(p), -wide, wide) - _origin) - p
	var gone: float = to.length()
	if gone < 1.0 or absf(get_along(p)) < wide: # All round you.
		return Vector4(0.0, 0.0, 0.0, gone)
	return Vector4(to.x / gone, to.y / gone, to.z / gone, gone)


## Metres to the nearest solid thing (w), and which way is away from it (x, y, z, in the scene).
func find_nearest(p: Vector3, with_land: bool = true) -> Vector4:
	var angle: float = angle_of(p)
	var at: Vector2 = Vector2(get_along(p), _radius - radius_of(p))
	var ground: float = -INF
	if with_land:
		ground = settings.get_top_terrace() # Never higher, and quicker to find.
		if at.y < ground + _CLOSE and absf(at.x) < settings.get_foot():
			ground = get_surface_height(p)
	var found: Vector4 = _shape.find_nearest(angle, at, ground)
	var away: Vector3 = WayFrame.basis_at(angle) * Vector3(found.x, found.y, found.z)
	return Vector4(away.x, away.y, away.z, found.w)


func _push_out(p: Vector3, clearance: float, with_land: bool = true) -> Vector3:
	for i: int in 6: # In a corner, moving away from one thing brings you nearer to another.
		var found: Vector4 = find_nearest(p, with_land)
		if found.w >= clearance - 0.001:
			break
		p += Vector3(found.x, found.y, found.z) * (clearance - found.w)
	return p


## Out of the walls, the hull, the roof, the spokes and the hub, by the shortest way.
func keep_off_start(p: Vector3, clearance: float) -> Vector3:
	return _push_out(p, clearance, false)


## The same, and out of the land and the river. It cannot know which side of a wall you came from: ease_move() can.
func keep_inside(p: Vector3, clearance: float) -> Vector3:
	var out: Vector3 = p - get_hub()
	var most: float = settings.width * FURTHEST
	if out.length() > most:
		p = get_hub() + out.normalized() * most
	return _push_out(p, clearance)


## As ease_move(), for what flies and falls by itself: the land does not count, as WayPhysics makes it solid.
func stop_move(from: Vector3, to: Vector3, clearance: float) -> Vector3:
	clearance = maxf(clearance, _BALL)
	if _is_low(from, clearance) and _is_low(to, clearance):
		return to
	var out: Vector3 = to - get_hub()
	if out.length() > settings.width * FURTHEST:
		to = get_hub() + out.limit_length(settings.width * FURTHEST)
	return _go(from, to, clearance, false)


## By the middle of the body, as the walls are curved at their feet.
func stop_walk(from: Vector3, to: Vector3, tall: float) -> Vector3:
	var middle: Vector3 = up_at(to) * tall * 0.5
	var clear: Vector3 = stop_move(from + middle, to + middle, _BALL)
	return clear - middle if clear != to + middle else to


## Between the top of the land and its lowest places, away from the walls: there is nothing but land there. Quicker than looking.
func _is_low(p: Vector3, clearance: float) -> bool:
	var up: float = _radius - radius_of(p)
	return up > -settings.get_section() * 0.05 and up < settings.get_top_terrace() - clearance \
			and absf(get_along(p)) < settings.get_foot() - _shape.rib_depth - clearance


## Goes there in steps as long as there is room, so that however fast you go you slide along things and never jump through them.
func ease_move(from: Vector3, to: Vector3, clearance: float) -> Vector3:
	return _go(from, to, clearance, true)


func _go(from: Vector3, to: Vector3, clearance: float, with_land: bool) -> Vector3:
	var left: float = from.distance_to(to)
	if left < 0.0001:
		return to
	var ahead: Vector3 = (to - from) / left
	var p: Vector3 = from
	for i: int in _MOST_STEPS: # Along a wall that may not be enough to get there, if you are very fast. Then you are slowed down.
		var free: float = find_nearest(p, with_land).w - clearance
		if free >= left:
			return p + ahead * left if i > 0 else to # Exactly, so that whoever asks sees that nothing was in the way.
		var step: float = minf(maxf(free, clearance * 0.5), left) # Never far enough to get to the other side of the glass.
		p = _push_out(p + ahead * step, clearance, with_land)
		left -= step
		if left <= 0.0001:
			break
	return p


func get_room(p: Vector3) -> float:
	return maxf(find_nearest(p).w, 0.0)


## Sends the hull's settings that depend on the wheel, and on the sky round it, to its material.
func push_hull_look() -> void:
	var hull: ShaderMaterial = hull_material as ShaderMaterial
	if hull == null:
		return
	var plate: float = _shape.spacing / maxf(roundf(_shape.spacing / 48.0), 1.0)
	hull.set_shader_parameter("plate_size", Vector2(plate, plate * 0.55))
	hull.set_shader_parameter("inner_radius", _radius - settings.get_rim())
	for child: Node in get_children():
		if child is WayWheelSky:
			hull.set_shader_parameter("sun_direction", child.get_sun_way())
			hull.set_shader_parameter("planet_direction", child.get_planet_way())
			hull.set_shader_parameter("planet_brightness", child.get_planet_glow())
			hull.set_shader_parameter("nebula_warm", child.nebula_warm)
			hull.set_shader_parameter("nebula_cool", child.nebula_cool)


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
		var cell: MeshInstance3D = _nodes[key]
		cell.visible = shown.has(key)
		if cell.visible and trees != null:
			trees.update_models(cell, _cell_distance(key))
			if cell.has_meta("fresh_rank"):
				trees.first_shown(cell)


func _show_piece(key: Vector3i, shown: Dictionary) -> void:
	var one: Vector3i = Vector3i(key.x + 1, key.y * 2, 0)
	var other: Vector3i = Vector3i(key.x + 1, key.y * 2 + 1, 0)
	if _was_split.has(key) and _nodes.has(one) and _nodes.has(other):
		_show_piece(one, shown)
		_show_piece(other, shown)
	else:
		shown[key] = true


## Which of a new piece's trees are not on screen yet: those that the piece around it lacks, if that is what shows.
func _fresh_rank(key: Vector3i) -> float:
	for level: int in range(key.x - 1, -1, -1):
		var around: Vector3i = Vector3i(level, key.y >> (key.x - level), 0)
		if _nodes.has(around) and _nodes[around].visible:
			return trees.rank_missing_from(level)
	for other: Vector3i in _nodes:
		if other.x > key.x and _nodes[other].visible and other.y >> (other.x - key.x) == key.y:
			return 2.0
	return 0.0


# ---------------------------------------------------------------- building pieces

func _build_cell(key: Vector3i) -> Dictionary:
	var own: WayWheelSettings = settings.thread_copy()
	return {"key": key, "mesh": WayWheelBuilder.build(own, key, piece_cuts, _fit), "trees": plant(own, key)}


## The trees of a piece, one list for each WayTreePlacer.Kind. Can be called on any thread, with settings of its own.
func plant(own: WayWheelSettings, key: Vector3i) -> Array[PackedFloat32Array]:
	var placer: WayWheelTreePlacer = _placer as WayWheelTreePlacer
	if placer == null or not placer.plants(key.x):
		return []
	var plans: Dictionary[int, WayWheelPlan] = {}
	for area: int in _find_areas(key):
		plans[area] = find_plan(area)
	return placer.plant(own, key, _fit, plans)


## The areas that a piece's trees lie in.
func _find_areas(key: Vector3i) -> PackedInt32Array:
	var areas: PackedInt32Array = PackedInt32Array()
	var share: float = float(count_areas()) / float(_around << key.x)
	for area: int in range(floori(float(key.y) * share), ceili(float(key.y + 1) * share) + 1):
		areas.append(posmod(area, count_areas()))
	return areas


func _begin_cell(key: Vector3i) -> CellJob:
	return _PieceJob.new(self, key)


## A piece made in small steps: its land first, then its trees.
class _PieceJob extends WayWorld.CellJob:
	const _ROWS: int = 2 # Of trees, in a step.
	var _wheel: WayWheel
	var _key: Vector3i
	var _own: WayWheelSettings
	var _land: WayWheelBuilder.Job
	var _land_done: bool = false
	var _trees: Array[PackedFloat32Array] = []
	var _areas: PackedInt32Array = PackedInt32Array()
	var _plans: Dictionary[int, WayWheelPlan] = {}
	var _rows: Vector2i = Vector2i.ZERO

	func _init(wheel: WayWheel, key: Vector3i) -> void:
		_wheel = wheel
		_key = key
		_own = wheel.settings.thread_copy()
		_land = WayWheelBuilder.Job.new(_own, key, wheel.piece_cuts, wheel._fit)
		var placer: WayWheelTreePlacer = wheel._placer as WayWheelTreePlacer
		if placer != null and placer.plants(key.x):
			_trees = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
			_areas = wheel._find_areas(key)
			_rows = placer.find_rows(_own, key, wheel._fit)

	func step() -> bool:
		if not _land_done:
			_land_done = _land.step()
		elif not _areas.is_empty():
			var plan: WayWheelPlan = _wheel.find_plan_slowly(_areas[-1])
			if plan != null:
				_plans[_areas[-1]] = plan
				_areas.resize(_areas.size() - 1)
		elif _rows.x < _rows.y:
			(_wheel._placer as WayWheelTreePlacer).plant_rows(_own, _key, _wheel._fit, _plans, _rows.x, mini(_rows.x + _ROWS, _rows.y), _trees)
			_rows.x += _ROWS
		else:
			result = {"key": _key, "mesh": _land.mesh, "trees": _trees}
			return true
		return false


## Stretches textures a touch so that a whole number of them fits round the wheel.
func _find_fit() -> float:
	return maxf(roundf(settings.get_length() / TEXTURE_WRAP), 1.0) * TEXTURE_WRAP / settings.get_length()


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
	if hull_material == null:
		var hull: ShaderMaterial = ShaderMaterial.new()
		hull.shader = load(_SHADERS + "way_wheel_hull.gdshader")
		hull_material = hull
	for m: Material in [ground_material, wall_material, water_material, hull_material]:
		add_material(m as ShaderMaterial)
	_push_origin()


func _push_origin() -> void:
	super()
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("ring_middle", -_origin)
