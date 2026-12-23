class_name WayEndCap
extends Node3D
## The end cap closing the start of the Way: a rock wall with an opening in the middle, where the
## centre line comes in from the earlier chambers. Put it under a WayWorld.
##
## It is not made at all if end_cap is off on the WayWorld.
##
## You can fly into the opening and down the passage behind it, as far as its end. The chambers
## themselves are not here: until you give it a chamber_scene, there is only their light.

## Replaces the whole cap with your own scene. It is placed with its origin on the centre line at
## the very start, +Z pointing down the Way (into the open), 1 unit = 1 metre. If its root has
## fit_way(radius: float) that is called with the distance from the centre line to the ground.
## Your ModelOverride model (id end_cap) comes before this.
## With your own scene the opening's radius and passage length only say where you can fly.
@export var cap_scene: PackedScene

@export_group("Opening")
## Metres from the centre line to the edge of the opening. 0 = closed: rock all the way across.
@export_range(0.0, 3000.0, 10.0) var opening_radius: float = 900.0
## How far the passage goes back behind the start, in metres.
@export_range(100.0, 20000.0, 100.0) var passage_length: float = 5000.0
## Your own scene at the far end of the passage, instead of the light there. It is placed with its
## origin on the centre line, +Z pointing back up the passage to the Way. If its root has
## fit_opening(radius: float) that is called with the opening's radius.
@export var chamber_scene: PackedScene
## Steps from the brim down to the opening.
@export_range(1, 20) var terraces: int = 5
## Buttresses from the brim to the land.
@export_range(0, 32) var buttresses: int = 8
## Replaces the built-in material of the stonework: brim, terraces, passage and buttresses.
@export var works_material: Material
## Replaces the built-in light at the end of the passage.
@export var chamber_light_material: Material

@export_group("Rock")
## Replaces the built-in rock material.
@export var rock_material: Material
## How far the rock bulges out into the Way, in metres.
@export_range(0.0, 2000.0) var rock_depth: float = 700.0
## Metres across one buttress of rock.
@export_range(50.0, 5000.0) var rock_scale: float = 3600.0
## Rings of squares from the middle to the edge. Higher = finer rock, slower to build.
@export_range(16, 256) var rock_rings: int = 112

const _SHADERS: String = "res://addons/way/shaders/"
const _MADE_FOR: float = 5000.0 # Metres from the centre line to the ground that a cap model is made for.

var _way: WayWorld
var _task: int = -1
var _builder: WayCapBuilder
var _cap: Node # Your own.


func _ready() -> void:
	_way = get_parent() as WayWorld
	if _way == null:
		push_warning("WayEndCap: put this node under a WayWorld.")
		set_process(false)
		return
	if not _way.end_cap:
		set_process(false)
		return
	_place()
	_way.origin_shifted.connect(func(_offset: Vector3) -> void: _place())
	var most: float = _way.get_radius() / 3.0 # Leaves some rock round the brim.
	if opening_radius > most:
		push_warning("WayEndCap: an opening of %.0f m is too big for this Way; using %.0f m." % [opening_radius, most])
		opening_radius = most
	_cap = _your_model()
	if _cap == null and cap_scene != null:
		_cap = cap_scene.instantiate()
	if _cap != null:
		set_process(false)
		add_child(_cap)
		if _cap.has_method("fit_way"):
			_cap.call("fit_way", _way.get_radius())
		_way.set_start(0.0, opening_radius, passage_length)
	else:
		# Keeps the camera out of the rock, and lets it into the opening.
		_way.set_start(rock_depth, WayCapBuilder.clear_radius(opening_radius), passage_length,
				WayCapBuilder.collar_height(rock_depth), opening_radius * WayCapBuilder.BRIM)
		_builder = WayCapBuilder.new()
		_builder.radius = _way.get_radius()
		_builder.seed = _way.settings.seed
		_builder.rock_depth = rock_depth
		_builder.rock_scale = rock_scale
		_builder.rock_rings = rock_rings
		_builder.opening = opening_radius
		_builder.passage = passage_length
		_builder.terraces = terraces
		_builder.buttresses = buttresses
		_task = WorkerThreadPool.add_task(_builder.build, true, "Way end cap")
	if opening_radius > 0.0:
		_add_chamber()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Your ModelOverride model, or null. Unless it fits itself with fit_way(), it is scaled with the Way, and
## the opening and passage with it.
func _your_model() -> Node3D:
	var model: Node3D = ModelOverride.instantiate_override("end_cap")
	if model == null:
		return null
	if not model.has_method("fit_way"):
		var bigger: float = _way.get_radius() / _MADE_FOR
		model.transform = Transform3D(Basis.from_scale(Vector3.ONE * bigger), Vector3.ZERO) * model.transform
		opening_radius *= bigger
		passage_length *= bigger
	var models: WayModels = WayModels.new()
	models.dress(model, false)
	for m: ShaderMaterial in models.materials:
		_way.add_material(m)
	return model


## True while the built-in cap is still being made.
func is_loading() -> bool:
	return _task >= 0


func _place() -> void:
	var centre: Vector2 = _way.get_centre()
	position = Vector3(centre.x, centre.y, -_way.get_origin())


## Waits for the meshes to be built, then shows them.
func _process(_delta: float) -> void:
	if not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	set_process(false)
	if rock_material == null:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load(_SHADERS + "way_rock.gdshader")
		var grain: NoiseTexture2D = NoiseTexture2D.new()
		grain.width = 256
		grain.height = 256
		grain.seamless = true
		grain.generate_mipmaps = true
		var noise: FastNoiseLite = FastNoiseLite.new()
		noise.frequency = 0.03
		noise.fractal_octaves = 4
		grain.noise = noise
		m.set_shader_parameter("detail_noise", grain)
		rock_material = m
	_show_mesh("Rock", _builder.rock, rock_material)
	if _builder.works != null:
		if works_material == null:
			var m: ShaderMaterial = ShaderMaterial.new()
			m.shader = load(_SHADERS + "way_cap_works.gdshader")
			works_material = m
		_show_mesh("Works", _builder.works, works_material)
	_builder = null


func _show_mesh(called: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	if material is ShaderMaterial:
		_way.add_material(material)
	var shown: MeshInstance3D = MeshInstance3D.new()
	shown.name = called
	shown.mesh = mesh
	shown.material_override = material
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)
	return shown


## What is at the far end of the passage: your scene, or a disc of light.
func _add_chamber() -> void:
	if chamber_scene != null:
		var chamber: Node = chamber_scene.instantiate()
		if chamber is Node3D:
			chamber.position.z = -passage_length
		add_child(chamber)
		if chamber.has_method("fit_opening"):
			chamber.call("fit_opening", opening_radius)
	elif _cap == null:
		if chamber_light_material == null:
			var m: ShaderMaterial = ShaderMaterial.new()
			m.shader = load(_SHADERS + "way_chamber_light.gdshader")
			m.set_shader_parameter("opening_radius", opening_radius)
			chamber_light_material = m
		var quad: QuadMesh = QuadMesh.new()
		quad.size = Vector2.ONE * opening_radius * 2.05
		_show_mesh("ChamberLight", quad, chamber_light_material).position.z = -passage_length
