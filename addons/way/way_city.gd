@tool
class_name WayCity
extends Node3D
## The floating city on the centre line: where it is, how big, whether it moves, and its gravity. Put its scene
## (city/city.tscn) under a WayWorld.
##
## Everything you see is under the Buildings node, so other buildings can replace the built-in towers
## there. The city's origin is on the centre line at its middle, Z runs down the Way, 1 unit = 1 metre.
## A node directly under Buildings that has fit_city(size: float) is called with the size, and again
## whenever it changes. ShaderMaterials found under Buildings get the Way's light and haze.
##
## With a WayPhysics in the Way, the city is solid and has gravity of its own, and everything in that is carried along when
## the city moves. A node directly under Buildings, or in CityModel, that has get_city_ends() -> Vector4 (see WayCityTowers) makes
## it a city of two ends: down is along the Way, towards the plinths, from either end. Any other city pulls towards the hub in its middle.
## Your ModelOverride model (id city) takes the place of what is under Buildings/CityModel. Without a
## fit_city() of its own it is scaled to the size.
##
## What is solid is every mesh under Buildings, except in a node directly under it that has collision
## objects of its own, or a method get_solid_faces() -> PackedVector3Array (triangles, in its own space).

## Metres across the city. The built-in one is longer than that, and all of it grows with this.
@export_range(100.0, 6000.0, 10.0) var size: float = 1000.0:
	set(value):
		size = value
		if is_node_ready():
			fit()

@export_group("Place")
## How far along the Way the middle of the city is, in metres. While it moves, this changes.
@export var along: float = 10000.0
## Off = parked.
@export var moving: bool = false
## Metres per second while moving is on. Below 0 it goes back towards the start, and stops at the end cap.
@export_range(-1000.0, 1000.0, 1.0) var speed: float = 50.0

@export_group("Gravity and solid")
## Off = you can fly through it. Set it before the start, or call fit() after.
@export var solid: bool = true
## The city's own pull, towards its plinths or its hub, in metres per second, per second. 9.8 = Earth. 0 = none: only
## the Way's own, very weak here, which pulls outwards.
@export_range(0.0, 50.0, 0.1) var gravity_strength: float = 9.8
## Metres past the tallest tower, and past each end, over which the city's gravity gives way to the Way's.
@export_range(1.0, 2000.0, 1.0) var gravity_reach: float = 100.0
## Radius of the hub you stand on, as a share of the city's size, for a city that pulls towards its middle. Inside it there is no city gravity.
@export_range(0.0, 0.5, 0.005) var hub_radius: float = 0.13

@export_group("Centre line")
## How much the centre line and its glow are dimmed around the city. 0 = not at all, 1 = a gap.
@export_range(0.0, 1.0) var line_dimming: float = 1.0
## Metres over which the line fades out at each end of the city.
@export_range(0.0, 5000.0, 10.0) var line_fade: float = 300.0
## Length of the dimmed part in metres, without the fades. 0 = as long as the city: the built-in one's giants aside.
@export_range(0.0, 20000.0, 10.0) var line_gap_length: float = 0.0

## Goes up each time the buildings change, so that WayPhysics makes them solid again.
var fitted: int = 0

const _TURN: float = 0.25 # From the ends of the plinths inwards, as a share of half their length: where the city's gravity ends.
const _HULL: float = 0.75 # The hub's gravity ends this far in, as a share of its radius.

var _way: WayWorld
var _ends: Vector4 = Vector4.ZERO # See WayCityTowers.get_city_ends(). 0 = a city with a hub.
var _before: float = 0.0 # Along, one physics frame ago.


func _ready() -> void:
	if not Engine.is_editor_hint():
		_way = get_parent() as WayWorld
		if _way == null:
			push_warning("WayCity: put this scene under a WayWorld.")
		else:
			var most: float = _way.get_radius() * 1.6
			if size > most:
				push_warning("WayCity: %.0f m is too big for this Way; using %.0f m." % [size, most])
				size = most
			_way.city = self
			process_physics_priority = -20 # Moves first, then WayPhysics, then everything else.
	set_process(_way != null)
	set_physics_process(_way != null)
	fit()
	if _way != null:
		_before = along
		_place()


func _exit_tree() -> void:
	if _way != null:
		_way.set_line_gap(0.0, 0.0, 0.0, 0.0)
		if _way.city == self:
			_way.city = null


func _enter_tree() -> void:
	if _way != null: # Back after being taken out.
		_way.city = self
		_place()


func _physics_process(delta: float) -> void:
	_keep_in()
	_before = along
	if moving:
		along += speed * delta
		_keep_in()


func _process(_delta: float) -> void:
	_place()


func _keep_in() -> void:
	along = maxf(along, _way.get_first_along(_ends.w if has_ends() else size * 0.5)) # Not into the end cap.


## Puts the city, and the gap in the line, where along says, smoothly between physics frames. The world moves back before this runs
## in each frame, so the city always follows it.
func _place() -> void:
	_keep_in()
	var shown: float = along
	if moving and absf(along - _before) < 100.0: # (Further is not moving but being put elsewhere.)
		shown = lerpf(_before, along, Engine.get_physics_interpolation_fraction())
	var centre: Vector2 = _way.get_centre()
	position = Vector3(centre.x, centre.y, shown - _way.get_origin())
	var gap: float = line_gap_length if line_gap_length > 0.0 else (_ends.y * 2.0 if has_ends() else size)
	_way.set_line_gap(shown, gap * 0.5, line_fade, line_dimming if visible else 0.0)


## Metres per second along the Way it is really moving at now.
func get_velocity() -> float:
	return (along - _before) * float(Engine.physics_ticks_per_second)


## How much of the gravity at a scene position is the city's: 1 among the towers, 0 far away and in
## the hole through the hub, or beside the plinths. The rest is the Way's.
func gravity_share(p: Vector3) -> float:
	if has_ends(): # None in the middle of the plinths, all of it from just under the streets on.
		return field_at(p) * smoothstep(_ends.x * (1.0 - _TURN), _ends.x * (1.0 - _TURN * 0.3), absf(_way.get_along(p) - along))
	var hub: float = hub_radius * size
	return field_at(p) * (smoothstep(hub * _HULL, hub * (_HULL + 1.0) * 0.5, _way.radius_of(p)) if hub > 0.0 else 1.0)


## True for a city with streets on two ends, false for one round a hub.
func has_ends() -> bool:
	return _ends.x > 0.0


## Which way the city's gravity pulls at a scene position.
func down_at(p: Vector3) -> Vector3:
	return Vector3(0.0, 0.0, -1.0 if _way.get_along(p) > along else 1.0) if has_ends() else _way.up_at(p, Vector3.ZERO)


## Metres from the city's middle to the furthest tip.
func get_longest() -> float:
	return maxf(_ends.z, _ends.w) if has_ends() else size * 0.5


## How far a scene position is into the city's surroundings: 1 anywhere in the city, 0 outside.
func field_at(p: Vector3) -> float:
	var ahead: float = _way.get_along(p) - along
	var long: float = size * 0.5 if not has_ends() else (_ends.z if ahead > 0.0 else _ends.w)
	var out: Vector2 = Vector2(_way.radius_of(p) - size * 0.5, absf(ahead) - long)
	return 1.0 - smoothstep(0.0, gravity_reach, out.max(Vector2.ZERO).length())


## Everything solid under Buildings, as triangles around the city's middle.
func get_solid_faces() -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var buildings: Node = get_node_or_null("Buildings")
	if not solid or buildings == null:
		return out
	for child: Node in _parts(buildings):
		if child.has_method("get_solid_faces"):
			out.append_array(_transform_to(child) * (child.call("get_solid_faces") as PackedVector3Array))
		elif not child is CollisionObject3D and child.find_children("*", "CollisionObject3D", true, false).is_empty():
			_add_faces(child, out)
	return out


## What is directly under Buildings, and in a ModelSlot there.
func _parts(buildings: Node) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in buildings.get_children():
		if child is ModelSlot:
			out.append_array(child.get_children())
		else:
			out.append(child)
	return out


func _add_faces(node: Node, out: PackedVector3Array) -> void:
	if node is MeshInstance3D and node.mesh != null:
		out.append_array(_transform_to(node) * node.mesh.get_faces())
	elif node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh != null and node.multimesh.transform_format == MultiMesh.TRANSFORM_3D:
		var faces: PackedVector3Array = node.multimesh.mesh.get_faces()
		var place: Transform3D = _transform_to(node)
		var shown: int = node.multimesh.visible_instance_count
		for i: int in (shown if shown >= 0 else node.multimesh.instance_count):
			out.append_array(place * node.multimesh.get_instance_transform(i) * faces)
	for child: Node in node.get_children():
		_add_faces(child, out)


func _transform_to(node: Node) -> Transform3D:
	return global_transform.affine_inverse() * (node as Node3D).global_transform if node is Node3D else Transform3D.IDENTITY


## Tells the buildings how big the city is, gives their materials the Way's light and haze, and has
## them made solid.
## Call it after putting other buildings under Buildings while running.
func fit() -> void:
	var buildings: Node = get_node_or_null("Buildings")
	if buildings == null:
		push_warning("WayCity: there is no Buildings node in the city.")
		return
	_ends = Vector4.ZERO
	for child: Node in _parts(buildings):
		var script: Script = child.get_script()
		if child.has_method("fit_city") and (not Engine.is_editor_hint() or (script != null and script.is_tool())):
			child.call("fit_city", size)
			if child.has_method("get_city_ends"):
				_ends = child.call("get_city_ends")
	if _way != null:
		for child: Node in buildings.get_children():
			if child is ModelSlot and child.bolIsOverride:
				_fit_model(child)
	fitted += 1
	if _way != null:
		_light(buildings)


## Makes your own model as wide as the city's size, and gives it the Way's materials.
func _fit_model(slot: ModelSlot) -> void:
	if fitted == 0:
		WayModels.new().dress(slot.nodModel, true) # _light() hands the materials to the world.
	if not slot.nodModel.has_method("fit_city"):
		var widest: float = WayModels.reach(slot.nodModel) * 2.0
		if widest > 0.0:
			slot.scale = Vector3.ONE * (size / widest)


func _light(node: Node) -> void:
	if node is GeometryInstance3D:
		_way.add_material(node.material_override as ShaderMaterial)
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = node.mesh
		for i: int in node.get_surface_override_material_count():
			_way.add_material(node.get_surface_override_material(i) as ShaderMaterial)
	elif node is MultiMeshInstance3D and node.multimesh != null:
		mesh = node.multimesh.mesh
	if mesh != null:
		for i: int in mesh.get_surface_count():
			_way.add_material(mesh.surface_get_material(i) as ShaderMaterial)
	for child: Node in node.get_children():
		_light(child)
