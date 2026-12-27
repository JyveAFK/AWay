class_name WayImpostor
extends Resource
## From NoisyTerrain (without its shading cost report). A baked octahedral tree impostor: an atlas of views (views x views directions over the upper
## hemisphere) and, for each card layout, the card's corners for every view. Made by
## WayImpostorBaker.bake(). Draw it with make_mesh() and a material using
## way_impostor.gdshaderinc (apply() fills in the uniforms).

enum Layout { FULL_QUAD, TIGHT_QUAD, BANDS, TRIANGLES }

@export var views: int = 8
@export var tile_size: int = 256
@export var center: Vector3 = Vector3(0.0, 0.5, 0.0)
@export var radius: float = 0.6
@export var height: float = 1.0
@export var slices: int = 8
@export var triangles: int = 4
@export var atlas: Texture2D
## The tree's surface normal for every view, packed to 0-1 (premultiplied like the atlas), or
## null if the bake skipped it. Lights the impostor leaf by leaf.
@export var normal_atlas: Texture2D
## Light with normal_atlas when there is one (else as one flat card). Read by apply().
var use_normals: bool = true
## One entry per Layout: name, slots, corners (4 = quad, 3 = triangle), texture (the layout
## texture the shader reads), frames (per view, a PackedVector2Array of slots x 4 corners in
## tile space, 0-1 with v up).
@export var layouts: Array[Dictionary] = []
## Share of each view's tile the tree covers (0-1).
@export var opaque: PackedFloat32Array
## Seconds the bake took.
@export var bake_seconds: float = 0.0


## What the shader reads the corners of every view from.
static func make_layout_texture(slots: int, frames: Array) -> ImageTexture:
	var img: Image = Image.create(slots * 2, frames.size(), false, Image.FORMAT_RGBAF)
	for f: int in frames.size():
		var cs: PackedVector2Array = frames[f]
		for s: int in slots:
			img.set_pixel(s * 2, f, Color(cs[s * 4].x, cs[s * 4].y, cs[s * 4 + 1].x, cs[s * 4 + 1].y))
			img.set_pixel(s * 2 + 1, f, Color(cs[s * 4 + 2].x, cs[s * 4 + 2].y, cs[s * 4 + 3].x, cs[s * 4 + 3].y))
	return ImageTexture.create_from_image(img)


func frame_count() -> int:
	return views * views


## Average angle between neighbouring views, in degrees (hemisphere area shared out evenly).
func view_step_degrees() -> float:
	return rad_to_deg(sqrt(TAU / float(frame_count())))


## Memory for the atlas and, if baked, the normal atlas, with mips.
func atlas_mb() -> float:
	var side: float = float(views * tile_size)
	return side * side * 4.0 * 1.333 / 1048576.0 * (2.0 if normal_atlas != null else 1.0)


func triangle_count(layout: int) -> int:
	var info: Dictionary = layouts[layout]
	return int(info.slots) * (2 if int(info.corners) == 4 else 1)


## Mesh for one layout: every vertex carries (slot, corner) in UV; the shader places it.
func make_mesh(layout: int) -> ArrayMesh:
	var info: Dictionary = layouts[layout]
	# Clockwise as seen from the camera: Godot's front faces, so the card is lit from the front.
	var order: Array = [0, 2, 1, 0, 3, 2] if int(info.corners) == 4 else [0, 2, 1]
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	for s: int in int(info.slots):
		for c: int in order:
			verts.append(center)
			normals.append(Vector3.UP)
			uvs.append(Vector2(s, c))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(center - Vector3.ONE * radius, Vector3.ONE * radius * 2.0)
	return mesh


func apply(material: ShaderMaterial, layout: int, blend: bool) -> void:
	material.set_shader_parameter("impostor_atlas", atlas)
	material.set_shader_parameter("impostor_layout", layouts[layout].texture)
	material.set_shader_parameter("impostor_views", float(views))
	material.set_shader_parameter("impostor_center", center)
	material.set_shader_parameter("impostor_radius", radius)
	material.set_shader_parameter("impostor_blend", blend)
	material.set_shader_parameter("impostor_normal_atlas", normal_atlas)
	material.set_shader_parameter("impostor_normals", normal_atlas != null and use_normals)
	material.set_shader_parameter("slot_count", int(layouts[layout].slots))
