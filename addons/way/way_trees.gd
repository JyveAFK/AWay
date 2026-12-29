class_name WayTrees
extends Node3D
## Forests and hedgerow trees. Put it under a WayWorld; without it, or with `forests` and
## `hedgerows` off, the ground still shows forest as a colour.
##
## Trees belong to the ground's cells: WayTreePlacer picks their places on the worker threads and
## WayWorld hands each finished cell to attach(). Close up they are models, further out impostors
## (cards baked from the models at start-up), and beyond that only the ground's colour.
## From NoisyTerrain's trees.

## How trees are drawn. MODELS_THEN_IMPOSTORS: models close up, dissolving into impostors at model_distance.
## MODELS_ONLY: models at every distance, which is slow. IMPOSTORS_ONLY: impostors even close up.
enum TreeDraw { MODELS_THEN_IMPOSTORS, MODELS_ONLY, IMPOSTORS_ONLY }

@export var forests: bool = true
@export var hedgerows: bool = true

@export_group("Your own trees")
## Any of these replaces the built-in tree: about 1 unit tall, base at the origin. Its colours are
## also read for the distant forest. Your ModelOverride trees (ids tree/...) come before these.
@export var conifer_mesh: Mesh
@export var broadleaf_mesh: Mesh
@export var palm_mesh: Mesh

@export_group("Quality and speed")
## Metres, give or take.
@export_range(2.0, 100.0) var tree_height: float = 18.0
## Tree positions tried along one side of every cell. The main cost of forests, both to build and to draw.
@export_range(4, 48) var tree_grid: int = 20
## Cells this size or smaller get trees, so this sets how far away they are drawn: up to about 3
## times this. Beyond, the ground is painted as forest.
## This and the next five settings can be changed while running. Where that needs other trees, the land
## with trees is made again, bit by bit.
@export var tree_max_cell_size: float = 1000.0:
	set(value):
		tree_max_cell_size = value
		_change()
## How trees are drawn: models close up and impostors further out, or only one of them.
@export var tree_draw: TreeDraw = TreeDraw.MODELS_THEN_IMPOSTORS:
	set(value):
		tree_draw = value
		_change()
## Trees are models up to this many metres away, then dissolve into impostors, over the last quarter of
## it. Further costs frame rate, and memory.
@export_range(20.0, 3000.0, 1.0, "or_greater") var model_distance: float = 140.0:
	set(value):
		model_distance = value
		_change()
## Pushes the thinning of the trees out: 1 = twice as far, for about 4 times the trees in the
## middle distance.
@export_range(0, 4) var tree_detail_boost: int = 1:
	set(value):
		tree_detail_boost = value
		_change()
## How much distant trees grow to make up for being fewer (0 = all the same size).
@export_range(0.0, 1.0) var tree_grow_rate: float = 0.25:
	set(value):
		tree_grow_rate = value
		_change()
## How much trees differ in colour, near and far alike: 0 = only a little lighter or darker, 1 = from
## dark to light and from yellowish to bluish green. Can be changed while running.
@export_range(0.0, 1.0) var tree_variety: float = 1.0:
	set(value):
		tree_variety = value
		for m: ShaderMaterial in _materials:
			m.set_shader_parameter("tree_variety", tree_variety)
## Shadows from the tree models near the camera (the light has to have shadows on as well).
@export var tree_shadows: bool = false

@export_group("Ground under trees")
## How much the ground is darkened round each tree. 0 = off. It is part of the ground's own colour, so
## it adds no triangles and follows slopes; the cost is a little more time to build the nearest cells.
@export_range(0.0, 1.0) var ground_shade_strength: float = 0.8
## How wide the dark patch is: 1 = as wide as the tree's crown.
@export_range(0.25, 3.0) var ground_shade_size: float = 1.5
## Metres from the camera at which it has faded out. Further than about 400 (with the usual cell sizes)
## more cells have to work it out, on coarser ground, so patches get blurrier.
@export_range(50.0, 2000.0) var ground_shade_distance: float = 400.0

@export_group("Impostors")
## Bake impostors at start-up (needs a display). OFF = there are none, so trees are models at every distance, which is slower.
@export var impostors: bool = true
## Views along each side of the atlas. 8 = 64 views about 18 degrees apart.
@export_range(4, 16) var impostor_views: int = 8
## Pixels per view (the atlas is impostor_views x this, square, one for each kind of tree).
@export_range(32, 512) var impostor_tile_size: int = 128
## The shape of the card each impostor is drawn on, cut to the tree's outline.
@export var impostor_layout: WayImpostor.Layout = WayImpostor.Layout.BANDS
## Bands for the BANDS layout. More = less empty card to draw, but more triangles.
@export_range(1, 16) var impostor_slices: int = 8
## Triangles for the TRIANGLES layout (1 suits cone-shaped trees).
@export_range(1, 6) var impostor_triangles: int = 4
## Bands with nothing in them in a view take no space (zero-area triangles, never drawn).
@export var impostor_collapse_empty: bool = true
## Blend the three nearest views (smooth turning; 3 texture reads). Off = nearest view only.
@export var impostor_blend: bool = true
## Bake a normal map with the impostors so distant trees are lit leaf by leaf, like the models,
## instead of as one flat card. Doubles the atlas memory and adds up to three texture reads.
@export var impostor_normal_map: bool = true
## Keep the baked impostors on disk (user://way_cache) and load them at the next start when neither the
## trees nor the bake settings have changed. Off = bake at every start.
@export var cache_impostors: bool = true

## True once cells can be given trees.
var is_ready: bool = false

const _NEVER: float = 1e9 # Metres: further than any tree.
const _SETTLE: float = 0.25 # Seconds without another change before one is put to use.
const _SHADERS: String = "res://addons/way/shaders/"
const _CANOPY: Array[String] = ["conifer_color", "broadleaf_color", "palm_color"]

var _way: WayWorld
var _placer: WayTreePlacer
var _models: Array[Mesh] = [null, null, null] # One for each WayTreePlacer.Kind.
var _far: Array[Mesh] = [null, null, null] # Impostors, or null to use the model.
var _far_materials: Array[Material] = [null, null, null]
var _materials: Array[ShaderMaterial] = [] # Every tree material.
var _models_until: float = 0.0 # Metres from the camera.
var _model_lod: int = 0 # The coarsest cell level that gets models.
var _held: Array = [] # What the cells were last made for; see _what_cells_hold().
var _change_wait: float = 0.0 # Seconds until changed settings are put to use. 0 = none were.
var _clock: float = 0.0
var _cache: WayImpostorCache = WayImpostorCache.new()
var _baked: Array[float] = [0.0, 0.0, 0.0] # How much of each kind's impostors is done, from 0 to 1.


func _ready() -> void:
	_way = get_parent() as WayWorld
	if _way == null:
		push_warning("WayTrees: put this node under a WayWorld.")
		set_process(false)
		return
	_way.trees = self # The world waits for is_ready before it builds cells.
	_make_placer()
	if forests or hedgerows:
		await _prepare_trees()
	_set_levels() # Again, as settings may have changed meanwhile.
	_push_fades()
	is_ready = true


func _process(delta: float) -> void:
	_clock += delta
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("tree_clock", _clock)
	if _change_wait > 0.0:
		_change_wait -= delta
		if _change_wait <= 0.0:
			_change_wait = 0.0
			_apply_changes()


## How much of the start-up work is done, from 0 to 1.
func get_load_progress() -> float:
	return 1.0 if is_ready else minf((_baked[0] + _baked[1] + _baked[2]) / 3.0, 0.99)


## For the cell builders, or null when no trees are wanted.
func get_placer() -> WayTreePlacer:
	return _placer if forests or hedgerows else null


## A tree as solid triangles, 1 unit tall and simplified: its trunk, and its crown if wanted.
func get_solid(kind: int, crown: bool) -> PackedVector3Array:
	return WayTreeModels.solid(_models[kind], crown) if _models[kind] != null else PackedVector3Array()


## Every material that fades trees, for the eye position WayWorld sends each frame.
func get_materials() -> Array[ShaderMaterial]:
	return _materials


## Gives a finished cell its trees. fresh_rank = trees ranked at or above this are new here and fade in.
## Returns the memory they take, in bytes (an estimate).
func attach(cell: MeshInstance3D, level: int, planted: Array[PackedFloat32Array], fresh_rank: float) -> int:
	var bytes: int = 0
	for kind: int in planted.size():
		if planted[kind].is_empty():
			continue
		var has_far: bool = _far[kind] != null and tree_draw != TreeDraw.MODELS_ONLY
		if not has_far or (tree_draw != TreeDraw.IMPOSTORS_ONLY and level >= _model_lod):
			var models: MultiMeshInstance3D = _instance(planted[kind], _models[kind], null, cell, tree_shadows)
			cell.add_child(models)
			if has_far:
				cell.set_meta("near_only", (cell.get_meta("near_only", []) as Array) + [models])
			bytes += planted[kind].size() * 4
		if has_far:
			cell.add_child(_instance(planted[kind], _far[kind], _far_materials[kind], cell, false))
			bytes += planted[kind].size() * 4
	if bytes > 0:
		cell.set_meta("planted", true)
		cell.set_meta("fresh_rank", fresh_rank)
	return bytes


func _instance(buffer: PackedFloat32Array, mesh: Mesh, material: Material, cell: MeshInstance3D, shadows: bool) -> MultiMeshInstance3D:
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = _placer.stride == 20 # Set in _make_placer().
	multi.use_custom_data = true
	multi.mesh = mesh
	@warning_ignore("integer_division")
	multi.instance_count = buffer.size() / _placer.stride
	multi.buffer = buffer
	multi.custom_aabb = cell.mesh.get_aabb().grow(tree_height * 2.0)
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


## Hides a cell's models while the whole cell is too far away for them, so nothing works on
## trees that only show as impostors. distance = WayWorld's distance to the cell.
func update_models(cell: MeshInstance3D, distance: float) -> void:
	for models: MultiMeshInstance3D in cell.get_meta("near_only", []):
		models.visible = distance < _models_until


## Starts the fade-in of a cell's new trees the first time it is shown.
func first_shown(cell: MeshInstance3D) -> void:
	var rank: float = cell.get_meta("fresh_rank")
	cell.remove_meta("fresh_rank")
	for child: Node in cell.get_children():
		if child is MultiMeshInstance3D:
			child.set_instance_shader_parameter("fresh_rank", rank)
			child.set_instance_shader_parameter("fresh_time", _clock)


## The lowest rank among the trees a coarser cell lacks: everything from here up is missing in it.
func rank_missing_from(level: int) -> float:
	return pow(0.25, float(_placer.max_lod - _placer.tree_level(level))) if _placer.plants(level) else 0.0


# ---------------------------------------------------------------- one-off setup

func _make_placer() -> void:
	var s: WaySettings = _way.settings
	_placer = _way.make_tree_placer()
	_placer.grid = tree_grid
	_placer.max_lod = _way.get_levels()
	_placer.height = tree_height
	_placer.forests = forests
	_placer.hedgerows = hedgerows and s.farmland
	_placer.fields = WayFields.new(s)
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# Godot 4.8's Compatibility renderer leaves stray data in the instance colours of a MultiMesh
		# that has custom data but no colours, and multiplies vertex colours by it (rainbow trees).
		# So each tree gets a white colour there, between its transform and custom data.
		_placer.stride = 20
	_set_levels()
	if ground_shade_strength > 0.0:
		# A cell that can still split is never nearer than its size x lod_distance.
		_placer.shade_lod = _way.get_levels()
		while _placer.shade_lod > 0 and _way.settings.cell_size() / float(1 << (_placer.shade_lod - 1)) * _way.lod_distance < ground_shade_distance:
			_placer.shade_lod -= 1


## Which cells hold which trees, and which of them models. Builders may be reading this: what they are
## making then is made again (see WayWorld.replant()).
func _set_levels() -> void:
	_placer.boost = tree_detail_boost
	_placer.top_lod = _level_of(tree_max_cell_size)
	_placer.top_level = _placer.tree_level(_placer.top_lod)
	# A cell only shows further away than its size x lod_distance x 2, until it is split. Three quarters
	# of that leaves room for cells that come late.
	_model_lod = _way.get_levels()
	while _model_lod > _placer.top_lod and _way.settings.cell_size() / float(1 << _model_lod) * _way.lod_distance * 1.5 < model_distance:
		_model_lod -= 1
	_held = _what_cells_hold()


func _what_cells_hold() -> Array:
	return [_placer.boost, _placer.top_lod, tree_draw, _model_lod if tree_draw == TreeDraw.MODELS_THEN_IMPOSTORS else 0]


## Notes that a setting has changed. Waits a moment, as sliders send many values.
func _change() -> void:
	if is_ready:
		_change_wait = _SETTLE


func _apply_changes() -> void:
	var before: Array = _held
	_set_levels()
	_push_fades()
	if _held != before and get_placer() != null:
		_way.replant()


## The first cell level no bigger than this many metres (at most the finest).
func _level_of(size: float) -> int:
	var level: int = 0
	while level < _way.get_levels() and _way.settings.cell_size() / float(1 << level) > size:
		level += 1
	return level


func _prepare_trees() -> void:
	var sources: Array[Mesh] = [conifer_mesh, broadleaf_mesh, palm_mesh]
	var ground: ShaderMaterial = _way.ground_material as ShaderMaterial
	for kind: int in 3: # One after the other, so no frame has to do much.
		await get_tree().process_frame
		var source: Mesh = WayModels.mesh(WayModels.TREE_IDS[kind])
		if source != null:
			source = WayTreeModels.normalize(source)
		elif sources[kind] != null:
			source = sources[kind]
		else:
			source = WayTreeModels.make(kind)
		_models[kind] = _fading_copy(source)
		var room: AABB = source.get_aabb()
		_placer.crowns[kind] = (room.size.x + room.size.z) * 0.25 * ground_shade_size
		if ground != null and ground.get_shader_parameter(_CANOPY[kind]) == null:
			var colour: Color = WayTreeModels.average_colour(source)
			if colour.a > 0.0: # Seen from above there are gaps between crowns, and shade in them.
				ground.set_shader_parameter(_CANOPY[kind], (colour * 0.4).linear_to_srgb())
		if impostors and DisplayServer.get_name() != "headless":
			await _bake(kind, source)
		_baked[kind] = 1.0
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("tree_variety", tree_variety)
		_way.add_material(m)


## Gives a kind of tree its impostor: from the disk if it was baked before, else baked now.
func _bake(kind: int, source: Mesh) -> void:
	var cache_key: String = ""
	if cache_impostors:
		cache_key = _cache.key(source, {"views": impostor_views, "tile": impostor_tile_size, "layout": impostor_layout,
			"slices": impostor_slices, "triangles": impostor_triangles, "collapse": impostor_collapse_empty,
			"blend": impostor_blend, "normals": impostor_normal_map, "desktop_light": _bakes_as_light()})
		if cache_key.is_empty():
			print("[Way] tree cache: tree %d has a material that can't be checked for changes, so it is baked at every start" % kind)
	var baked: WayImpostor = _cache.load_impostor(cache_key)
	if baked == null:
		baked = await _render_impostor(kind, source)
		if baked == null:
			push_warning("WayTrees: baking impostors failed, so distant trees are models.")
			return
		_cache.save_impostor(cache_key, baked)
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(_SHADERS + "way_tree_far.gdshader")
	baked.apply(m, impostor_layout, impostor_blend)
	_materials.append(m)
	_far[kind] = baked.make_mesh(impostor_layout)
	_far_materials[kind] = m


func _render_impostor(kind: int, source: Mesh) -> WayImpostor:
	var baker: WayImpostorBaker = WayImpostorBaker.new()
	baker.views = impostor_views
	baker.tile_size = impostor_tile_size
	baker.slices = impostor_slices
	baker.triangles = impostor_triangles
	baker.collapse_empty = impostor_collapse_empty
	baker.blend_padding = impostor_blend
	baker.bake_normals = impostor_normal_map
	baker.only_layout = impostor_layout
	baker.progress.connect(func(stage: String, done: int, total: int) -> void:
		var stages: Array[String] = ["rendering views", "rendering normals", "fitting layouts", "done"]
		_baked[kind] = minf((float(stages.find(stage)) + float(done) / float(total)) / 3.0, 1.0))
	return await baker.bake(_bake_model(source) if _bakes_as_light() else source, self)


## With WayWorld.match_desktop_light the shaders in the Compatibility renderer take vertex colours as light, as Forward+ does.
func _bakes_as_light() -> bool:
	return _way != null and _way.match_desktop_light and RenderingServer.get_current_rendering_method() == "gl_compatibility"


## The tree to bake then. The renderer itself still takes vertex colours as a screen shows them, so they are turned into
## that first. Otherwise far trees would come out too dark.
static func _bake_model(source: Mesh) -> Mesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for i: int in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(i)
		var original: Material = source.surface_get_material(i)
		if original == null and source is PrimitiveMesh:
			original = (source as PrimitiveMesh).material
		var painted: BaseMaterial3D = original as BaseMaterial3D
		if painted != null and painted.vertex_color_use_as_albedo and not painted.vertex_color_is_srgb and arrays[Mesh.ARRAY_COLOR] != null:
			var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for v: int in colours.size():
				colours[v] = colours[v].linear_to_srgb()
			arrays[Mesh.ARRAY_COLOR] = colours
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(i, original)
	return mesh


## A copy of a tree mesh where every surface draws with the fading tree shader, filled in from
## that surface's own material.
func _fading_copy(source: Mesh) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for i: int in source.get_surface_count():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.surface_get_arrays(i))
		var original: Material = source.surface_get_material(i)
		if original == null and source is PrimitiveMesh:
			original = (source as PrimitiveMesh).material
		var m: ShaderMaterial = _surface_material(original, i)
		mesh.surface_set_material(i, m)
		if not _materials.has(m):
			_materials.append(m)
	return mesh


func _surface_material(original: Material, index: int) -> ShaderMaterial:
	# Your own shader can be used as it is if it includes way_tree_fade.gdshaderinc.
	if original is ShaderMaterial and original.shader != null and original.shader.code.contains("way_tree_fade.gdshaderinc"):
		return original
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(_SHADERS + "way_tree.gdshader")
	if original is BaseMaterial3D:
		var b: BaseMaterial3D = original as BaseMaterial3D
		m.set_shader_parameter("albedo_color", b.albedo_color)
		if b.albedo_texture != null:
			m.set_shader_parameter("albedo_texture", b.albedo_texture)
		m.set_shader_parameter("use_vertex_color", b.vertex_color_use_as_albedo)
		m.set_shader_parameter("roughness_value", b.roughness)
		m.set_shader_parameter("uv_scale", Vector2(b.uv1_scale.x, b.uv1_scale.y))
		m.set_shader_parameter("uv_offset", Vector2(b.uv1_offset.x, b.uv1_offset.y))
		if b.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
			m.set_shader_parameter("alpha_scissor", b.alpha_scissor_threshold)
		elif b.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			m.set_shader_parameter("alpha_scissor", 0.5) # Blended trees cannot dissolve; cut at half.
	elif original != null:
		push_warning("WayTrees: tree surface %d uses a %s without way_tree_fade.gdshaderinc; drawn with the tree shader using vertex colours instead." % [index, original.get_class()])
	return m


## Works out the distances the tree shaders fade over, from the cell sizes, so each change
## happens before the cell holding those trees can swap. A cell of size S only ever shows
## things at least S x lod_distance away, which gives safe limits.
func _push_fades() -> void:
	var smallest: float = _way.settings.cell_size() / float(1 << _way.get_levels())
	var reach: float = 2.0 * _way.lod_distance * _way.settings.cell_size()
	var model_start: float = model_distance * 0.75
	var model_end: float = model_distance
	if tree_draw == TreeDraw.MODELS_ONLY:
		model_start = _NEVER
		model_end = _NEVER * 2.0
	elif tree_draw == TreeDraw.IMPOSTORS_ONLY:
		model_start = -2.0
		model_end = -1.0
	# Room for the target to move before the cells are chosen again.
	_models_until = model_end + smallest * 0.5
	var far_limit: float = reach / float(1 << _placer.top_lod)
	var fades: Dictionary = {
		# 0.85 leaves room for the cells only being chosen again every so often, and for build time.
		"density_distance": smallest * _way.lod_distance * 0.85 * float(1 << tree_detail_boost),
		"model_fade_start": model_start,
		"model_fade_end": model_end,
		"far_fade_start": far_limit * 0.72,
		"far_fade_end": far_limit * 0.9,
		"grow_rate": tree_grow_rate,
	}
	var wanted: Array[ShaderMaterial] = _materials.duplicate()
	if forests and _way.ground_material is ShaderMaterial:
		wanted.append(_way.ground_material)
	for m: ShaderMaterial in wanted:
		for key: String in fades:
			m.set_shader_parameter(key, fades[key])
	for kind: int in 3:
		if _far[kind] == null and _models[kind] != null: # No impostor: the model never hands over to one.
			for i: int in _models[kind].get_surface_count():
				var m: ShaderMaterial = _models[kind].surface_get_material(i)
				m.set_shader_parameter("model_fade_start", _NEVER)
				m.set_shader_parameter("model_fade_end", _NEVER * 2.0)
	if _way.ground_material is ShaderMaterial:
		var ground: ShaderMaterial = _way.ground_material
		ground.set_shader_parameter("tree_shade_strength", ground_shade_strength if forests or hedgerows else 0.0)
		ground.set_shader_parameter("tree_shade_distance", ground_shade_distance)
	if forests or hedgerows:
		var drawn: String = ["models to impostors %.0f-%.0f m" % [model_start, model_end], "models only", "impostors only"][tree_draw]
		print("[Way] trees: all within %.0f m, %s, gone by %.0f m" % [fades.density_distance, drawn, fades.far_fade_end])
