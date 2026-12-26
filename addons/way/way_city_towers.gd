@tool
class_name WayCityTowers
extends Node3D
## The giant city: a ring of long plinths round the centre line, with a city standing on each end of them. The one that looks into
## the Way (+Z) has many thin towers; the one at the rear, which you see first from the end cap, has fewer and thicker ones.
## The plinths, streets and bridges are planned by the FloatingCity generator (addons/floating_city), once for each end, turned to stand
## on its side. Noise makes the towers' heights. All of a city's towers are one MultiMesh.
## Every length here is for a city 1000 metres across, and grows and shrinks with WayCity's size.

@export var city_seed: int = 1337:
	set(value):
		city_seed = value
		_changed()

@export_group("Plinths")
## Rings of plinths, one round the other.
@export_range(1, 4) var rings: int = 1:
	set(value):
		rings = value
		_changed()
## Length down the Way.
@export_range(50.0, 3000.0, 5.0) var plinth_length: float = 560.0:
	set(value):
		plinth_length = value
		_changed()
## Radius of the hole that the centre line goes through.
@export_range(20.0, 400.0, 5.0) var hole_radius: float = 165.0:
	set(value):
		hole_radius = value
		_changed()
## About how wide a plinth is, going round.
@export_range(60.0, 800.0, 5.0) var plinth_width: float = 310.0:
	set(value):
		plinth_width = value
		_changed()
## Between one plinth and the next.
@export_range(5.0, 150.0, 1.0) var gap: float = 48.0:
	set(value):
		gap = value
		_changed()

@export_group("Front, into the Way")
## Thickness of a tower, and width of a street. Half of it makes four times as many towers.
@export_range(6.0, 80.0, 0.5) var front_tower_width: float = 11.0:
	set(value):
		front_tower_width = value
		_changed()
@export_range(10.0, 2000.0, 5.0) var front_height: float = 460.0:
	set(value):
		front_height = value
		_changed()
## Towers that stand out far above all the others.
@export_range(0, 50) var front_giants: int = 7:
	set(value):
		front_giants = value
		_changed()

@export_group("Rear, towards the end cap")
@export_range(6.0, 80.0, 0.5) var rear_tower_width: float = 24.0:
	set(value):
		rear_tower_width = value
		_changed()
@export_range(10.0, 2000.0, 5.0) var rear_height: float = 260.0:
	set(value):
		rear_height = value
		_changed()
@export_range(0, 50) var rear_giants: int = 3:
	set(value):
		rear_giants = value
		_changed()

@export_group("Heights")
## How large the tall and low districts are.
@export_range(20.0, 1000.0, 5.0) var district_size: float = 170.0:
	set(value):
		district_size = value
		_changed()
## The lowest towers, as a share of the tallest ordinary ones.
@export_range(0.0, 1.0) var lowest: float = 0.3:
	set(value):
		lowest = value
		_changed()
## How tall the giants are, in times the height of the others: at least and at most.
@export var giant_height: Vector2 = Vector2(1.6, 3.0):
	set(value):
		giant_height = value
		_changed()

@export_group("Look")
## Replaces the built-in material. The colour's alpha is 0.5 where there are windows.
@export var city_material: Material

const _WALLS: Array[Color] = [Color(0.84, 0.85, 0.86), Color(0.87, 0.83, 0.76), Color(0.74, 0.8, 0.86), Color(0.85, 0.77, 0.74), Color(0.76, 0.83, 0.79), Color(0.8, 0.77, 0.85)]
const _HULL: Color = Color(0.5, 0.54, 0.58)
const _DECK: Color = Color(0.62, 0.61, 0.58)
const _BRIDGE: Color = Color(0.85, 0.72, 0.48)
const _BANDS: int = 7 # Along a plinth, every other one with windows.
const _FILL: float = 0.94 # Of its cell that a tower fills.

var _size: float = 0.0
var _scale: float = 1.0
var _waiting: bool = false
var _reach: Array[float] = [0.0, 0.0] # Metres from the plinths' ends to the tallest tip, in front and at the rear.
var _transforms: Array[Transform3D] = []
var _colours: Array[Color] = []
var _places: Array[Transform3D] = [] # Of every box, both ends, for get_solid_faces().
var _frame: ArrayMesh # Plinths and bridges.
var _box: ArrayMesh


## Builds the city this many metres across. WayCity calls it.
func fit_city(size: float) -> void:
	_size = size
	_scale = size / 1000.0
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	if city_material == null:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load("res://addons/way/shaders/way_city.gdshader")
		city_material = m
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box = _make_box()
	for end: int in 2:
		_transforms.clear()
		_colours.clear()
		var plan: CityLayoutBlueprint = _plan(end)
		if end == 0:
			for node: CityNodeData in plan.nodes.values():
				_add_plinth(st, node)
		_add_bridges(st, plan, end)
		_reach[end] = _add_towers(plan, end)
		_show_towers("Rear" if end == 1 else "Front")
	_frame = st.commit()
	var frame: MeshInstance3D = MeshInstance3D.new()
	frame.name = "Plinths"
	frame.mesh = _frame
	frame.transform = _stand(0)
	_add(frame)


## For WayCity's gravity, and the gap in the line: metres from the city's middle to the ends of the plinths, to about where the
## ordinary towers end, to the furthest tip in front, and to the furthest at the rear.
func get_city_ends() -> Vector4:
	var half: float = plinth_length * _scale * 0.5
	return Vector4(half, half + maxf(front_height, rear_height) * _scale, half + _reach[0], half + _reach[1])


## Everything here as triangles, for WayCity to make solid.
func get_solid_faces() -> PackedVector3Array:
	var out: PackedVector3Array = _stand(0) * _frame.get_faces()
	var box: PackedVector3Array = _box.get_faces()
	for place: Transform3D in _places:
		out.append_array(place * box)
	return out


# ---------------------------------------------------------------- the plan

## Rings of plinths lying flat, as FloatingCity makes them: x and z across the city, y up from the street.
func _plan(end: int) -> CityLayoutBlueprint:
	var s: CityLayoutBlueprint.Settings = CityLayoutBlueprint.Settings.new()
	s.ring_count = rings
	s.lateral_gap = gap * _scale
	s.radial_gap = gap * _scale
	s.inner_radius = hole_radius * _scale - s.radial_gap * 0.5
	s.outer_radius = _size * 0.5 + s.radial_gap * 0.5
	s.target_block_width = plinth_width * _scale
	s.bridge_width = _cell(0)
	s.plinth_height = plinth_length * _scale
	s.landmark_chance = 0.0
	s.inner_ring_landmarks = false
	s.city_seed = city_seed + end * 7919
	# The outer radius is measured to the middle of a plinth's side: draw that in until the corners are at the city's size.
	for i: int in 4:
		var corner: float = 0.0
		for node: CityNodeData in CityLayoutBlueprint.generate(s).nodes.values():
			for p: Vector3 in node.top_corners():
				corner = maxf(corner, (node.block_transform() * p).length())
		s.outer_radius -= corner - _size * 0.5
	return CityLayoutBlueprint.generate(s)


func _cell(end: int) -> float:
	return (rear_tower_width if end == 1 else front_tower_width) * _scale


## Stands a flat city up on one end of the plinths. The rear one is the same turned half round, not mirrored, and
## as the rings are the same both ways round, its plinths are the front one's.
func _stand(end: int) -> Transform3D:
	var half: float = plinth_length * _scale * 0.5
	if end == 0:
		return Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(0.0, 0.0, half))
	return Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(0.0, 0.0, -half))


# ---------------------------------------------------------------- towers

## Returns how far the tallest reaches, from the end of the plinths.
func _add_towers(plan: CityLayoutBlueprint, end: int) -> float:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([city_seed, end, "towers"])
	var districts: FastNoiseLite = FastNoiseLite.new()
	districts.seed = city_seed + end
	districts.frequency = 1.0 / (district_size * _scale)
	var most: float = (rear_height if end == 1 else front_height) * _scale
	var cell: float = _cell(end)
	var stands: Transform3D = _stand(end)
	var feet: Array[Transform3D] = []
	for node: CityNodeData in plan.nodes.values():
		var grid: CityBlockGrid = CityBlockGrid.new(node, cell, 0.0)
		grid.mark_hub()
		for key: Vector2i in node.neighbors:
			grid.mark_street_to(node.attachments[key])
		var here: Transform3D = stands * node.block_transform()
		for at: Vector2i in grid.free_cells():
			feet.append(here * Transform3D(Basis.IDENTITY, grid.cell_center(at)))
	var giants: Dictionary[int, bool] = {}
	for i: int in mini(rear_giants if end == 1 else front_giants, feet.size()):
		giants[rng.randi() % feet.size()] = true
	var tallest: float = 0.0
	for i: int in feet.size():
		var foot: Vector3 = feet[i].origin
		var share: float = smoothstep(-0.45, 0.45, districts.get_noise_2d(foot.x, foot.y))
		var tall: float = most * lerpf(lowest, 1.0, share) * rng.randf_range(0.78, 1.0)
		if giants.has(i):
			tall = most * rng.randf_range(giant_height.x, giant_height.y)
		tallest = maxf(tallest, tall)
		_add_tower(feet[i], tall, cell * _FILL, rng)
	return tallest


## A tower of one to three blocks, each narrower than the one below.
func _add_tower(foot: Transform3D, tall: float, wide: float, rng: RandomNumberGenerator) -> void:
	var colour: Color = _WALLS[rng.randi() % _WALLS.size()]
	colour.a = 0.5
	var blocks: int = clampi(ceili(tall / (wide * 14.0)), 1, 3)
	var from: float = -0.01 * wide # Just into the plinth.
	for b: int in blocks:
		var to: float = tall if b == blocks - 1 else tall * (0.62 + 0.2 * float(b)) * rng.randf_range(0.85, 1.1)
		_transforms.append(foot * Transform3D(Basis.from_scale(Vector3(wide, to - from, wide)), Vector3(0.0, from, 0.0)))
		_colours.append(colour.srgb_to_linear())
		from = to
		wide *= rng.randf_range(0.6, 0.8)


func _show_towers(called: String) -> void:
	if called == "Front":
		_places.clear()
	_places.append_array(_transforms)
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = _box
	multi.instance_count = _transforms.size()
	for i: int in _transforms.size():
		multi.set_instance_transform(i, _transforms[i])
		multi.set_instance_color(i, _colours[i])
	var towers: MultiMeshInstance3D = MultiMeshInstance3D.new()
	towers.name = called
	towers.multimesh = multi
	_add(towers)


## A box 1 metre each way, standing on its place, with no underside.
func _make_box() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k: int in 4:
		var turn: Basis = Basis(Vector3.UP, PI * 0.5 * float(k))
		CityGeometry.add_quad(st, turn * Vector3(-0.5, 0.0, 0.5), turn * Vector3(0.5, 0.0, 0.5), turn * Vector3(0.5, 1.0, 0.5), turn * Vector3(-0.5, 1.0, 0.5), turn * Vector3.BACK)
	CityGeometry.add_quad(st, Vector3(-0.5, 1.0, -0.5), Vector3(0.5, 1.0, -0.5), Vector3(0.5, 1.0, 0.5), Vector3(-0.5, 1.0, 0.5), Vector3.UP)
	return st.commit()


# ---------------------------------------------------------------- plinths and bridges

## One long plinth, from the front to the rear. The shader takes y as up a wall, so this mesh lies as the plan does,
## and its node stands it up.
func _add_plinth(st: SurfaceTool, node: CityNodeData) -> void:
	var here: Transform3D = node.block_transform()
	var long: float = plinth_length * _scale
	var corners: PackedVector3Array = node.top_corners()
	var down: Vector3 = Vector3.DOWN * long
	_add_quad(st, here, [corners[0], corners[1], corners[2], corners[3]], Vector3.UP, _DECK, false)
	_add_quad(st, here, [corners[0] + down, corners[1] + down, corners[2] + down, corners[3] + down], Vector3.DOWN, _DECK, false)
	for face: Dictionary in node.faces():
		var a: Vector3 = face["a"]
		var b: Vector3 = face["b"]
		for k: int in _BANDS:
			var from: Vector3 = down * float(k) / float(_BANDS)
			var to: Vector3 = down * float(k + 1) / float(_BANDS)
			_add_quad(st, here, [a + from, b + from, b + to, a + to], face["normal"], _HULL if k % 2 == 1 else _HULL.lightened(0.12), k % 2 == 1)


func _add_quad(st: SurfaceTool, here: Transform3D, corners: Array[Vector3], out: Vector3, colour: Color, windows: bool) -> void:
	var paint: Color = colour.srgb_to_linear()
	paint.a = 0.5 if windows else 1.0
	st.set_color(paint)
	CityGeometry.add_quad(st, here * corners[0], here * corners[1], here * corners[2], here * corners[3], here.basis * out)


## From street to street across the gaps, a deck with a low wall along each side.
func _add_bridges(st: SurfaceTool, plan: CityLayoutBlueprint, end: int) -> void:
	var paint: Color = _BRIDGE.srgb_to_linear()
	paint.a = 1.0
	st.set_color(paint)
	var wide: float = front_tower_width * _scale * 0.8
	for pair: Array in plan.links:
		var a: CityNodeData = plan.nodes[pair[0]]
		var b: CityNodeData = plan.nodes[pair[1]]
		var from: Vector3 = a.to_world(a.attachments[b.key])
		var to: Vector3 = b.to_world(b.attachments[a.key])
		var ahead: Vector3 = (to - from).normalized()
		var here: Transform3D = _stand(0).affine_inverse() * _stand(end) * Transform3D(Basis(Vector3.UP.cross(ahead), Vector3.UP, ahead), (from + to) * 0.5)
		var long: float = from.distance_to(to)
		var deep: float = wide * 0.35
		CityGeometry.add_box_xf(st, here * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.05 - deep * 0.5, 0.0)), Vector3(wide, deep, long + wide * 0.5))
		for side: float in [-0.5, 0.5]:
			CityGeometry.add_box_xf(st, here * Transform3D(Basis.IDENTITY, Vector3(side * (wide - 0.6), 0.6, 0.0)), Vector3(0.6, 1.2, long))


func _add(part: GeometryInstance3D) -> void:
	part.material_override = city_material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)


## A setting changed in the inspector or while running: builds the city again, once, after all of them are set.
func _changed() -> void:
	if _size <= 0.0 or _waiting:
		return
	_waiting = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_waiting = false
	var node: Node = get_parent()
	while node != null and not node is WayCity:
		node = node.get_parent()
	if node is WayCity and not Engine.is_editor_hint():
		(node as WayCity).fit()
	else:
		fit_city(_size)
