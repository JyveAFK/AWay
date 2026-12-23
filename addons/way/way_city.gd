@tool
class_name WayCity
extends Node3D
## The floating city on the centre line: where it is, how big, and whether it moves. Put its scene
## (city/city.tscn) under a WayWorld.
##
## Everything you see is under the Buildings node, so other buildings can replace the placeholder
## there. The city's origin is on the centre line at its middle, Z runs down the Way, 1 unit = 1 metre.
## A node directly under Buildings that has fit_city(size: float) is called with the size, and again
## whenever it changes. ShaderMaterials found under Buildings get the Way's light and haze.

## Metres across the city, from tip to tip. The placeholder is as long as it is wide.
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
## Metres per second while moving is on. Below 0 it goes back towards the start, and stops there.
@export_range(-1000.0, 1000.0, 1.0) var speed: float = 50.0

@export_group("Centre line")
## How much the centre line and its glow are dimmed around the city. 0 = not at all, 1 = a gap.
@export_range(0.0, 1.0) var line_dimming: float = 1.0
## Metres over which the line fades out at each end of the city.
@export_range(0.0, 5000.0, 10.0) var line_fade: float = 300.0
## Length of the dimmed part in metres, without the fades. 0 = as long as the city is wide.
@export_range(0.0, 20000.0, 10.0) var line_gap_length: float = 0.0

var _way: WayWorld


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
	set_process(_way != null)
	fit()
	if _way != null:
		_place()


func _exit_tree() -> void:
	if _way != null:
		_way.set_line_gap(0.0, 0.0, 0.0, 0.0)


func _enter_tree() -> void:
	if _way != null: # Back after being taken out.
		_place()


func _process(delta: float) -> void:
	if moving:
		along += speed * delta
	_place()


## Puts the city, and the gap in the line, where along says. The world moves back before this runs
## in each frame, so the city always follows it.
func _place() -> void:
	along = maxf(along, _way.start_margin + size * 0.5) # Not into the end cap.
	position = Vector3(0.0, 0.0, along - _way.get_origin())
	var gap: float = line_gap_length if line_gap_length > 0.0 else size
	_way.set_line_gap(along, gap * 0.5, line_fade, line_dimming if visible else 0.0)


## Tells the buildings how big the city is and gives their materials the Way's light and haze.
## Call it after putting other buildings under Buildings while running.
func fit() -> void:
	var buildings: Node = get_node_or_null("Buildings")
	if buildings == null:
		push_warning("WayCity: there is no Buildings node in the city.")
		return
	for child: Node in buildings.get_children():
		var script: Script = child.get_script()
		if child.has_method("fit_city") and (not Engine.is_editor_hint() or (script != null and script.is_tool())):
			child.call("fit_city", size)
	if _way != null:
		_light(buildings)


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
