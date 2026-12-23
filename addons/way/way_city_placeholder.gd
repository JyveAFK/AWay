@tool
class_name WayCityPlaceholder
extends Node3D
## A stand-in city made of boxes and rings: a hollow drum round the centre line, towers standing out
## from it all the way round, and rings joining them. A bigger city gets more towers, not bigger ones.
## Its boxes are solid, through get_solid_faces().
## Delete this node from city.tscn once there are real buildings beside it.

@warning_ignore("shadowed_global_identifier") @export var seed: int = 1
## Metres from one tower to the next. Smaller = more towers.
@export_range(20.0, 200.0) var tower_spacing: float = 45.0
## Replaces the built-in material. The instance colour's alpha is 0.5 where there are windows.
@export var city_material: Material

const _DRUM: float = 0.13 # Radius of the drum, as a share of the city's size.
const _BORE: float = 0.095 # Radius of the hole through it.
const _RINGS: Array[Vector2] = [Vector2(-0.3, 0.25), Vector2(0.0, 0.36), Vector2(0.3, 0.25)] # Place along, radius.
const _SPOKES: int = 6
const _SIDES: int = 96
const _MOST: int = 128 # Towers around or along.
const _WALLS: Array[Color] = [Color(0.72, 0.75, 0.78), Color(0.8, 0.74, 0.64), Color(0.5, 0.58, 0.66), Color(0.68, 0.55, 0.45), Color(0.42, 0.52, 0.56)]
const _HULL: Color = Color(0.5, 0.54, 0.58)
const _TRIM: Color = Color(0.85, 0.72, 0.48)

var _transforms: Array[Transform3D] = []
var _colours: Array[Color] = []
var _frame: ArrayMesh


## Builds the city this many metres across. WayCity calls it.
func fit_city(size: float) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	if city_material == null:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load("res://addons/way/shaders/way_city.gdshader")
		city_material = m
	_transforms.clear()
	_colours.clear()
	_add_towers(size)
	for ring: Vector2 in _RINGS:
		for k: int in _SPOKES:
			_add_box(TAU * float(k) / float(_SPOKES), ring.x * size, _DRUM * size, ring.y * size, Vector2(0.012, 0.012) * size, _HULL)
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = BoxMesh.new()
	multi.instance_count = _transforms.size()
	for i: int in _transforms.size():
		multi.set_instance_transform(i, _transforms[i])
		multi.set_instance_color(i, _colours[i])
	var towers: MultiMeshInstance3D = MultiMeshInstance3D.new()
	towers.multimesh = multi
	_add(towers)
	_frame = _make_frame(size)
	var frame: MeshInstance3D = MeshInstance3D.new()
	frame.mesh = _frame
	_add(frame)


## Everything here as triangles, for WayCity to make solid.
func get_solid_faces() -> PackedVector3Array:
	var out: PackedVector3Array = _frame.get_faces()
	var box: PackedVector3Array = BoxMesh.new().get_faces()
	for place: Transform3D in _transforms:
		out.append_array(place * box)
	return out


func _add(part: GeometryInstance3D) -> void:
	part.material_override = city_material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)


## Rows of towers round the drum, tallest in the middle, each of up to three blocks.
func _add_towers(size: float) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed
	var clusters: FastNoiseLite = FastNoiseLite.new() # Tall and low districts.
	clusters.seed = seed
	clusters.frequency = 1.0 / (size * 0.16)
	var drum: float = _DRUM * size
	var around: int = clampi(roundi(TAU * drum / tower_spacing), 12, _MOST)
	var rows: int = clampi(roundi(size * 0.94 / tower_spacing), 12, _MOST)
	var plot: Vector2 = Vector2(TAU * drum / float(around), size * 0.94 / float(rows))
	var most: float = size * 0.5 - drum
	@warning_ignore("integer_division")
	var tallest: int = around * (rows / 2) + rng.randi() % around # This one makes the full size.
	for i: int in around * rows:
		@warning_ignore("integer_division")
		var angle: float = TAU * (float(i % around) + 0.5 * float(i / around % 2)) / float(around) # Every other row half a plot over.
		@warning_ignore("integer_division")
		var z: float = (float(i / around) + 0.5) * plot.y - size * 0.47
		var share: float = 1.0 - pow(absf(z) / (size * 0.5), 1.5)
		var place: Vector3 = WayFrame.point(angle, drum, z)
		var district: float = smoothstep(-0.35, 0.5, clusters.get_noise_3dv(place))
		var tall: float = most * (0.06 + 0.86 * share * district * rng.randf_range(0.45, 1.0))
		if i == tallest:
			tall = most
		var foot: Vector2 = plot * Vector2(rng.randf_range(0.5, 0.8), rng.randf_range(0.5, 0.8))
		var colour: Color = _WALLS[rng.randi() % _WALLS.size()]
		colour.a = 0.5
		var blocks: int = 1 if tall < most * 0.2 else rng.randi_range(2, 3)
		var from: float = drum * 0.99
		for b: int in blocks:
			var to: float = drum + tall * (1.0 if b == blocks - 1 else float(b + 1) / float(blocks) * rng.randf_range(0.85, 1.05))
			_add_box(angle, z, from, to, foot, colour)
			from = to
			foot *= rng.randf_range(0.6, 0.8)


## A box standing out from the centre line between two distances from it; foot = metres around, along.
func _add_box(angle: float, z: float, from: float, to: float, foot: Vector2, colour: Color) -> void:
	var turned: Basis = WayFrame.basis_at(angle + PI) # Its up is away from the line.
	_transforms.append(Transform3D(turned * Basis.from_scale(Vector3(foot.x, to - from, foot.y)), WayFrame.point(angle, (from + to) * 0.5, z)))
	_colours.append(colour.srgb_to_linear())


## The drum and the rings, as one mesh.
func _make_frame(size: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Outlines as (along, distance from the line), going round so that the outside is on the left.
	_turn(st, [Vector2(-0.5, _DRUM * 1.12), Vector2(-0.47, _DRUM), Vector2(0.47, _DRUM), Vector2(0.5, _DRUM * 1.12), Vector2(0.5, _BORE), Vector2(-0.5, _BORE)], size, _HULL)
	for ring: Vector2 in _RINGS:
		var h: Vector2 = Vector2(0.014, 0.006)
		_turn(st, [ring + Vector2(-h.x, h.y), ring + h, ring + Vector2(h.x, -h.y), ring - h], size, _TRIM)
	return st.commit()


## Turns a closed outline round the centre line, flat-sided along and smooth around.
func _turn(st: SurfaceTool, outline: Array[Vector2], size: float, colour: Color) -> void:
	st.set_color(colour.srgb_to_linear())
	for i: int in outline.size():
		var a: Vector2 = outline[i] * size
		var b: Vector2 = outline[(i + 1) % outline.size()] * size
		var out: Vector2 = Vector2(a.y - b.y, b.x - a.x).normalized() # Along, away from the line.
		for k: int in _SIDES:
			var turn: Array[float] = [TAU * float(k) / float(_SIDES), TAU * float(k + 1) / float(_SIDES)]
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var p: Vector2 = b if corner.x == 1 else a
				st.set_normal(WayFrame.point(turn[corner.y], out.y, out.x))
				st.add_vertex(WayFrame.point(turn[corner.y], p.y, p.x))
