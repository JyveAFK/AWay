class_name WayRingWater
extends WayWater
## A Ringworld's lakes: a piece of the curved sheet, from edge to edge of the land and as far round as the land is drawn,
## that follows the camera round the ring. Made near its own origin, because a sheet round the whole ring would be
## too coarse a shape to lie still. Further away the ground paints the lakes itself. Put it under a WayRing.

const _PIECE: float = 400.0 # Metres. Flat pieces this long stay within 4 cm of the curve.
const _ACROSS: int = 8

var _level: float = 0.0 # Distance from the ring's middle line to the water.
var _wraps: int = 1 # Wave textures that fit round the ring.


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	# In steps of one texture, so that the waves stay where they are.
	var angle: float = roundf(_way.angle_of(camera.global_position) / TAU * float(_wraps)) * TAU / float(_wraps)
	_sheet.transform = Transform3D(WayFrame.basis_at(angle), _way.point(angle, _level, -_way.get_origin()))


func _make_sheet(radius: float) -> ArrayMesh:
	_level = radius
	_wraps = maxi(roundi(TAU * radius / WayWorld.TEXTURE_WRAP), 1)
	var half: float = (_way as WayRing).get_half_width()
	var reach: float = minf(_way.get_view_distance() / radius, PI) # Angle, each way round.
	var pieces: int = ceili(2.0 * reach * radius / _PIECE)
	var around: float = float(_wraps) * WayWorld.TEXTURE_WRAP / TAU
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var vw: int = pieces + 1
	for row: int in _ACROSS + 1:
		for k: int in vw:
			var angle: float = lerpf(-reach, reach, float(k) / float(pieces))
			vertices.append(WayFrame.point(angle, radius, lerpf(-half, half, float(row) / float(_ACROSS)), Vector2(0.0, radius)))
			normals.append(Vector3(-sin(angle), cos(angle), 0.0))
			uvs.append(Vector2(around * angle, 0.0))
			if row > 0 and k > 0:
				var d: int = row * vw + k
				indices.append_array([d - vw - 1, d - vw, d - 1, d - vw, d, d - 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
