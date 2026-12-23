class_name WayModels
extends RefCounted
## Your own models, from the ModelOverride addon, made to fit in with the Way. The Way asks for them by
## id (README, "Your own models").
##
## Buildings and trees are drawn as many copies of one mesh, so a whole model is joined into one here:
## its animations, particles and scripts are left behind. Its materials are carried into the Way's own
## shader (shaders/way_model.gdshader), which gives them its light and haze.

const MOST: int = 9 ## Models for one kind of building: town/cottage, town/cottage_2 and so on up to this.
const TOWN_IDS: Array[String] = ["town/cottage", "town/house", "town/block", "town/landmark",
	"farm/house", "farm/barn", "farm/silo", "farm/shed"] ## For each WayTownPlan.Kind.
const TREE_IDS: Array[String] = ["tree/conifer", "tree/broadleaf", "tree/palm"] ## For each WayTreePlacer.Kind.

const _SHADERS: String = "res://addons/way/shaders/"
const _READY_MADE: String = "res://addons/way/materials/way_building.tres"
const _YOURS: String = "materials/building.tres" # In the models folder.

var materials: Array[ShaderMaterial] = [] ## Everything these models are drawn with, for WayWorld.add_material().

var _spare: Material # For surfaces without a texture. Null = they keep their own colour.
var _made: Dictionary = {} # Each material seen -> what it is drawn with.
var _white: ImageTexture


# ---------------------------------------------------------------- finding them

## Your models for one kind of building, ready to be drawn. Empty when there are none.
func buildings(id: String, lods: bool) -> Array[Mesh]:
	var out: Array[Mesh] = []
	for number: int in range(1, MOST + 1):
		var source: ArrayMesh = mesh(id if number == 1 else "%s_%d" % [id, number])
		if source == null:
			continue
		var made: ImporterMesh = ImporterMesh.new()
		for i: int in source.get_surface_count():
			made.add_surface(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(i), [], {}, drawn_with(source.surface_get_material(i), true))
		if lods:
			made.generate_lods(60.0, 25.0, [])
		out.append(made.get_mesh())
	return out


## Your model for an id joined into one mesh, with the materials it came with, or null when there is none.
static func mesh(id: String) -> ArrayMesh:
	var model: Node3D = ModelOverride.instantiate_override(id)
	if model == null:
		return null
	var out: ArrayMesh = join(model)
	model.free()
	if out.get_surface_count() == 0:
		push_warning("WayModels: there is no mesh in your model for %s, using the built-in one." % id)
		return null
	return out


## What building surfaces without a texture of their own are drawn with, once it has an albedo texture:
## this one, or else materials/building.tres in your models folder, or else the ready-made one.
func use_spare(material: Material) -> void:
	_spare = material
	if _spare == null:
		var yours: String = ModelOverride.get_folder().path_join(_YOURS)
		if ModelOverride.is_enabled() and (FileAccess.file_exists(yours) or ResourceLoader.exists(yours)):
			_spare = load(yours) as Material
		if _spare == null:
			_spare = load(_READY_MADE)
	var texture: Variant = null
	if _spare is ShaderMaterial:
		texture = _spare.get_shader_parameter("albedo_texture")
	elif _spare is BaseMaterial3D:
		texture = _spare.albedo_texture
	if texture == null:
		_spare = null


# ---------------------------------------------------------------- materials

## Gives every mesh of a model in the scene the Way's light and haze. floating = it is near the
## centre line, like the city.
func dress(model: Node, floating: bool) -> void:
	if model is MeshInstance3D and model.mesh != null:
		for i: int in model.mesh.get_surface_count():
			model.set_surface_override_material(i, drawn_with(_worn(model, model.mesh, i), false))
		model.material_override = null
		model.set_instance_shader_parameter("floating", 1.0 if floating else 0.0)
	elif model is MultiMeshInstance3D and model.multimesh != null and model.multimesh.mesh != null:
		model.material_override = drawn_with(_worn(model, model.multimesh.mesh, 0), false)
		model.set_instance_shader_parameter("floating", 1.0 if floating else 0.0)
	for child: Node in model.get_children():
		dress(child, floating)


## The Way's version of a material. Your own shaders are used as they are. joined = the mesh has been
## through join(), which has already sorted out its vertex colours.
func drawn_with(original: Material, joined: bool) -> Material:
	var source: Material = original
	if joined and _spare != null and not _has_look(original):
		source = _spare
	if not _made.has(source):
		var made: Material = source
		if source == null or source is BaseMaterial3D:
			made = _carry_over(source as BaseMaterial3D, joined)
		_made[source] = made
		if made is ShaderMaterial:
			materials.append(made)
	return _made[source]


static func _has_look(m: Material) -> bool:
	if m is BaseMaterial3D:
		return m.albedo_texture != null or m.emission_enabled
	return m != null


func _carry_over(b: BaseMaterial3D, joined: bool) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	var both: bool = b != null and b.cull_mode != BaseMaterial3D.CULL_BACK
	m.shader = load(_SHADERS + ("way_model_two_sided.gdshader" if both else "way_model.gdshader"))
	if b == null:
		return m
	m.set_shader_parameter("albedo_color", b.albedo_color)
	m.set_shader_parameter("albedo_texture", b.albedo_texture)
	if b.normal_enabled:
		m.set_shader_parameter("normal_texture", b.normal_texture)
		m.set_shader_parameter("normal_strength", b.normal_scale)
	m.set_shader_parameter("roughness_value", b.roughness)
	m.set_shader_parameter("roughness_texture", b.roughness_texture)
	var channels: Array[Vector4] = [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(1, 1, 1, 0) / 3.0]
	m.set_shader_parameter("roughness_channel", channels[b.roughness_texture_channel])
	if b is ORMMaterial3D:
		m.set_shader_parameter("roughness_texture", b.orm_texture)
		m.set_shader_parameter("roughness_channel", channels[1])
	m.set_shader_parameter("shine", b.metallic_specular)
	if b.emission_enabled:
		var colour: Color = b.emission
		if b.emission_texture != null and b.emission_operator == BaseMaterial3D.EMISSION_OP_ADD:
			colour = Color.WHITE # Added to black, which is what importers leave there.
		m.set_shader_parameter("emission_color", colour)
		m.set_shader_parameter("emission_texture", b.emission_texture if b.emission_texture != null else _plain_white())
		m.set_shader_parameter("emission_strength", b.emission_energy_multiplier)
	if not joined:
		m.set_shader_parameter("vertex_colors", 1.0 if b.vertex_color_use_as_albedo else 0.0)
	m.set_shader_parameter("uv_scale", Vector2(b.uv1_scale.x, b.uv1_scale.y))
	m.set_shader_parameter("uv_offset", Vector2(b.uv1_offset.x, b.uv1_offset.y))
	if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		m.set_shader_parameter("alpha_cutoff", b.alpha_scissor_threshold)
	elif b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		m.set_shader_parameter("alpha_cutoff", 0.5) # Nothing is see-through here: solid, or a hole.
	return m


func _plain_white() -> ImageTexture:
	if _white == null:
		var image: Image = Image.create_empty(4, 4, false, Image.FORMAT_RGB8)
		image.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(image)
	return _white


## The material a surface of something in the scene shows.
static func _worn(thing: GeometryInstance3D, shape: Mesh, surface: int) -> Material:
	if thing.material_override != null:
		return thing.material_override
	if thing is MeshInstance3D and thing.get_surface_override_material(surface) != null:
		return thing.get_surface_override_material(surface)
	var m: Material = shape.surface_get_material(surface)
	return (shape as PrimitiveMesh).material if m == null and shape is PrimitiveMesh else m


# ---------------------------------------------------------------- shapes

## How far a model reaches from the Z axis of the node it is under, across or up.
static func reach(model: Node3D) -> float:
	var most: float = 0.0
	for part: Array in _parts(model, Transform3D.IDENTITY):
		var room: AABB = (part[1] as Transform3D) * (part[2] as Mesh).get_aabb()
		for p: Vector3 in [room.position, room.end]:
			most = maxf(most, maxf(absf(p.x), absf(p.y)))
	return most


## Joins every visible mesh of a model into one, with one surface for each material. The model's own
## place, turn and scale count.
static func join(model: Node3D) -> ArrayMesh:
	var groups: Dictionary = {} # Material (or null) -> its surface so far, as mesh arrays.
	for part: Array in _parts(model, Transform3D.IDENTITY):
		var shape: Mesh = part[2]
		for i: int in shape.get_surface_count():
			if shape is ArrayMesh and shape.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var worn: Material = _worn(part[0], shape, i)
			if not groups.has(worn):
				groups[worn] = _empty()
			_add_surface(groups[worn], shape.surface_get_arrays(i), part[1], worn as BaseMaterial3D)
	var out: ArrayMesh = ArrayMesh.new()
	for worn: Variant in groups:
		var arrays: Array = groups[worn]
		if (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			continue
		# Worked out again for the joined mesh, as some parts may have come without. For normal maps.
		var st: SurfaceTool = SurfaceTool.new()
		st.create_from_arrays(arrays)
		st.generate_tangents()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
		out.surface_set_material(out.get_surface_count() - 1, worn)
	return out


## Every mesh drawn in a model: [node, its place from the model's parent, mesh] for each.
static func _parts(node: Node, place: Transform3D) -> Array[Array]:
	var out: Array[Array] = []
	if node is Node3D:
		if not node.visible:
			return out
		place = (node as Node3D).transform if node.top_level else place * (node as Node3D).transform
	if node is MeshInstance3D and node.mesh != null:
		out.append([node, place, node.mesh])
	elif node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh != null and node.multimesh.transform_format == MultiMesh.TRANSFORM_3D:
		for i: int in node.multimesh.instance_count:
			out.append([node, place * node.multimesh.get_instance_transform(i), node.multimesh.mesh])
	for child: Node in node.get_children():
		out.append_array(_parts(child, place))
	return out


static func _empty() -> Array:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	arrays[Mesh.ARRAY_COLOR] = PackedColorArray()
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return arrays


static func _add_surface(to: Array, from: Array, place: Transform3D, worn: BaseMaterial3D) -> void:
	if from[Mesh.ARRAY_NORMAL] == null:
		var st: SurfaceTool = SurfaceTool.new()
		st.create_from_arrays(from)
		st.generate_normals()
		from = st.commit_to_arrays()
	var points: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
	var first: int = (to[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	# Packed arrays inside an Array are changed in place only through the Array.
	to[Mesh.ARRAY_VERTEX] += place * points
	var turn: Basis = place.basis.inverse().transposed()
	var normals: PackedVector3Array = from[Mesh.ARRAY_NORMAL]
	for i: int in normals.size():
		normals[i] = (turn * normals[i]).normalized()
	to[Mesh.ARRAY_NORMAL] += normals
	var colours: PackedColorArray = PackedColorArray()
	if from[Mesh.ARRAY_COLOR] != null and (worn == null or worn.vertex_color_use_as_albedo):
		colours = from[Mesh.ARRAY_COLOR]
		if worn != null and worn.vertex_color_is_srgb:
			for i: int in colours.size():
				colours[i] = colours[i].srgb_to_linear()
	else:
		colours.resize(points.size())
		colours.fill(Color.WHITE)
	to[Mesh.ARRAY_COLOR] += colours
	var uvs: PackedVector2Array = PackedVector2Array()
	if from[Mesh.ARRAY_TEX_UV] != null:
		uvs = from[Mesh.ARRAY_TEX_UV]
	else:
		uvs.resize(points.size())
	to[Mesh.ARRAY_TEX_UV] += uvs
	var index: PackedInt32Array = PackedInt32Array()
	if from[Mesh.ARRAY_INDEX] != null:
		index = from[Mesh.ARRAY_INDEX]
	else:
		index = PackedInt32Array(range(points.size()))
	var mirrored: bool = place.basis.determinant() < 0.0 # Turns every triangle inside out.
	for i: int in range(0, index.size() - 2, 3):
		var a: int = index[i + 1]
		index[i] += first
		index[i + 1] = first + (index[i + 2] if mirrored else a)
		index[i + 2] = first + (a if mirrored else index[i + 2])
	to[Mesh.ARRAY_INDEX] += index
