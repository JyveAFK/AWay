class_name WayPropSet
extends Resource
## Your own meshes for towns and farms. Any list left empty uses the built-in placeholders
## (WayPlaceholders). With several meshes in a list, each building picks one.
## Your ModelOverride models (README, "Your own models") come before these.
##
## Buildings are used at their real size in metres: origin at the middle of the footprint on the
## ground, front facing +Z (the street). A town plot is about 14 m along the street and 13 m deep.

@export_group("Towns")
## At the edge of town, further in, and in the middle.
@export var cottages: Array[Mesh] = []
@export var houses: Array[Mesh] = []
@export var blocks: Array[Mesh] = []
## Stand on the square in the middle of a town, one of them in each.
@export var landmarks: Array[Mesh] = []

@export_group("Farms")
@export var farmhouses: Array[Mesh] = []
@export var barns: Array[Mesh] = []
@export var silos: Array[Mesh] = []
@export var sheds: Array[Mesh] = []

@export_group("")
## Keep each mesh's own materials instead of the vertex-colour shader. Ordinary materials get no
## haze and are only lit correctly near the camera; include way_light.gdshaderinc for both.
@export var use_mesh_materials: bool = false


## The meshes for each WayTownPlan.Kind, in order: yours, or the placeholders.
func library() -> Array[Array]:
	var own: Array[Array] = [cottages, houses, blocks, landmarks, farmhouses, barns, silos, sheds]
	var out: Array[Array] = []
	for kind: int in own.size():
		var usable: Array = own[kind].filter(func(mesh: Mesh) -> bool: return mesh != null)
		out.append(usable if not usable.is_empty() else WayPlaceholders.make(kind))
	return out
