class_name WayEndCap
extends Node3D
## The rock wall closing the start of the Way. Put it under a WayWorld.

## Replaces the rock wall with your own scene. It is placed with its origin on the centre line at
## the very start, +Z pointing down the Way (into the open), 1 unit = 1 metre. If its root has
## fit_way(radius: float) that is called with the distance from the centre line to the ground.
@export var cap_scene: PackedScene
## Replaces the built-in rock material.
@export var rock_material: Material
## How far the rock bulges out into the Way, in metres.
@export_range(0.0, 2000.0) var rock_depth: float = 700.0
## Metres across one buttress of rock.
@export_range(50.0, 5000.0) var rock_scale: float = 3600.0
## Rings of squares from the middle to the edge. Higher = finer rock, slower to build.
@export_range(16, 256) var rock_rings: int = 112

var _way: WayWorld
var _task: int = -1
var _mesh: ArrayMesh


func _ready() -> void:
	_way = get_parent() as WayWorld
	if _way == null:
		push_warning("WayEndCap: put this node under a WayWorld.")
		set_process(false)
		return
	_place()
	if cap_scene != null:
		set_process(false)
		var cap: Node = cap_scene.instantiate()
		add_child(cap)
		if cap.has_method("fit_way"):
			cap.call("fit_way", _way.get_radius())
	else:
		_way.start_margin = rock_depth # Keeps the camera out of the rock.
		_task = WorkerThreadPool.add_task(_build.bind(_way.get_radius(), _way.settings.seed), true, "Way end cap")
	_way.origin_shifted.connect(func(_offset: Vector3) -> void: _place())


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _place() -> void:
	position.z = -_way.get_origin()


## Waits for the rock to be built, then shows it.
func _process(_delta: float) -> void:
	if not WorkerThreadPool.is_task_completed(_task):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	set_process(false)
	if rock_material == null:
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load("res://addons/way/shaders/way_rock.gdshader")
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
	if rock_material is ShaderMaterial:
		_way.add_material(rock_material)
	var wall: MeshInstance3D = MeshInstance3D.new()
	wall.mesh = _mesh
	wall.material_override = rock_material
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall)


## Runs on a worker thread. A disc of rings, pushed out into the Way by noise. It reaches a little
## past the tube wall, and the ground runs into it.
func _build(radius: float, seed: int) -> void:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 3
	noise.frequency = 1.0 / rock_scale
	noise.seed = seed * 31 + 7
	var spokes: int = rock_rings * 4
	var vw: int = spokes + 1
	var vertices: PackedVector3Array = PackedVector3Array()
	vertices.resize((rock_rings + 1) * vw)
	for ring: int in rock_rings + 1:
		var r: float = radius * 1.02 * float(ring) / float(rock_rings)
		for k: int in vw:
			var p: Vector3 = WayFrame.point(TAU * float(k % spokes) / float(spokes), r, 0.0)
			p.z = rock_depth * (noise.get_noise_2d(p.x, p.y) * 0.5 + 0.5)
			vertices[ring * vw + k] = p
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(vertices.size())
	var reach: float = radius / float(rock_rings)
	for v: int in vertices.size():
		var p: Vector3 = vertices[v]
		var climb_x: float = noise.get_noise_2d(p.x + reach, p.y) - noise.get_noise_2d(p.x - reach, p.y)
		var climb_y: float = noise.get_noise_2d(p.x, p.y + reach) - noise.get_noise_2d(p.x, p.y - reach)
		normals[v] = Vector3(-climb_x * rock_depth * 0.5, -climb_y * rock_depth * 0.5, 2.0 * reach).normalized()
	var indices: PackedInt32Array = PackedInt32Array()
	for ring: int in rock_rings:
		for k: int in spokes:
			var a: int = ring * vw + k
			indices.append_array([a, a + 1, a + vw, a + 1, a + vw + 1, a + vw])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
