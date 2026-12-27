extends Node3D
## The built-in gate between the worlds, to change as you like: add animations, particles, lights or parts of your own to this scene. Or save it
## under another name, change that and put it in `gate_scene` in the gates' settings (demo/gates.tres).
##
## Leave the opening empty: the swirl or the view of the other world is drawn there. Whatever has the material way_gate.tres gets the world's light and
## haze, and the lights the colour of where the gate leads. Meshes are solid, unless they are in the group "not_solid".

## Metres across the opening of the gate as it is in this scene. It is scaled for others.
@export var made_for: float = 30.0

const _PLINTH: String = "res://addons/way/gate/plinth.res"
const _LIGHTS: String = "res://addons/way/gate/lights.res"

static var _bent: Dictionary[String, ArrayMesh] = {} # The plinth and lights of large gates.


## Metres across the opening. Called once, first.
func fit_gate(opening: float) -> void:
	scale = Vector3.ONE * opening / made_for
	var gates: WayGates = get_parent().get_parent() as WayGates
	if gates != null and WayGateModel.find_rise(opening * 0.5, gates.get_bend()) > 0.5:
		_bend(gates.get_bend() * scale.x)


## Where it leads (&"way", &"ring" or &"wheel"), and that world's rim colour. Called once.
func set_destination(_world: StringName, _color: Color) -> void:
	pass


## Someone goes into this gate. The light closes round them in 0.7 seconds, and then this world is gone. ahead = towards its -Z.
func going_in(_ahead: bool) -> void:
	pass


## Someone comes out of this gate, as the light opens.
func coming_out(_ahead: bool) -> void:
	pass


## A gate so large that the land rises over the edge of a level plinth gets one that bends with the land. One of your own is left as it is.
func _bend(bend: Vector2) -> void:
	for part: Node in find_children("*", "MeshInstance3D", true, false):
		var from: String = (part as MeshInstance3D).mesh.resource_path if (part as MeshInstance3D).mesh != null else ""
		if from != _PLINTH and from != _LIGHTS:
			continue
		var name_of_it: String = "%s %s" % [from, bend]
		if not _bent.has(name_of_it):
			# In Halcyon the river goes on below it.
			_bent[name_of_it] = WayGateModel.make_plinth(made_for * 0.5, bend, 1.2 / scale.x if bend.y > 0.0 else 2.0) if from == _PLINTH else WayGateModel.make_lights(made_for * 0.5, bend)
		(part as MeshInstance3D).mesh = _bent[name_of_it]
