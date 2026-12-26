class_name CityGeometry
extends RefCounted
## Procedural meshes for the plinths and arched bridges.
## Faces get box-projected UVs (one texture repeat every `uv_size` metres) and tangents,
## so ordinary textured materials and normal maps work without triplanar mapping.


## Adds a flat quad (a-b-c-d around its edge). Winding is fixed automatically so the
## face points along `outward`.
static func add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, uv_size: float = 4.0) -> void:
	var n: Vector3 = (c - a).cross(b - a)
	if n.dot(outward) < 0.0:
		var tmp: Vector3 = b
		b = d
		d = tmp
		n = -n
	n = n.normalized()
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.set_uv(box_uv(v, n, uv_size))
		st.add_vertex(v)


## Adds a triangle, winding fixed so it faces along `outward`.
static func add_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3, uv_size: float = 4.0) -> void:
	var n: Vector3 = (c - a).cross(b - a)
	if n.dot(outward) < 0.0:
		var tmp: Vector3 = b
		b = c
		c = tmp
		n = -n
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	for v: Vector3 in [a, b, c]:
		st.set_normal(n)
		st.set_uv(box_uv(v, n, uv_size))
		st.add_vertex(v)


## Projects a vertex onto the plane its face mostly points along. Side faces keep +Y up.
static func box_uv(v: Vector3, n: Vector3, uv_size: float) -> Vector2:
	var an: Vector3 = n.abs()
	var uv: Vector2
	if an.y >= an.x and an.y >= an.z:
		uv = Vector2(v.x, v.z)
	elif an.x >= an.z:
		uv = Vector2(v.z * signf(n.x), -v.y)
	else:
		uv = Vector2(-v.x * signf(n.z), -v.y)
	return uv / maxf(uv_size, 0.01)


static func add_box(st: SurfaceTool, center: Vector3, size: Vector3, uv_size: float = 4.0) -> void:
	var h: Vector3 = size * 0.5
	var p := func(x: float, y: float, z: float) -> Vector3:
		return center + Vector3(x * h.x, y * h.y, z * h.z)
	add_quad(st, p.call(1, -1, -1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(1, 1, -1), Vector3.RIGHT, uv_size)
	add_quad(st, p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(-1, 1, 1), p.call(-1, -1, 1), Vector3.LEFT, uv_size)
	add_quad(st, p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(-1, 1, 1), Vector3.UP, uv_size)
	add_quad(st, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, -1, -1), Vector3.DOWN, uv_size)
	add_quad(st, p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, -1, 1), Vector3.BACK, uv_size)
	add_quad(st, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(-1, 1, -1), Vector3.FORWARD, uv_size)


## Box with any rotation: `xf` places the box centre, `size` is in the box's own axes.
static func add_box_xf(st: SurfaceTool, xf: Transform3D, size: Vector3, uv_size: float = 4.0) -> void:
	var h: Vector3 = size * 0.5
	var p := func(x: float, y: float, z: float) -> Vector3:
		return xf * Vector3(x * h.x, y * h.y, z * h.z)
	var b: Basis = xf.basis
	add_quad(st, p.call(1, -1, -1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(1, 1, -1), b.x, uv_size)
	add_quad(st, p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(-1, 1, 1), p.call(-1, -1, 1), -b.x, uv_size)
	add_quad(st, p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(-1, 1, 1), b.y, uv_size)
	add_quad(st, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, -1, -1), -b.y, uv_size)
	add_quad(st, p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, -1, 1), b.z, uv_size)
	add_quad(st, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(-1, 1, -1), -b.z, uv_size)


## Trapezoid prism: street surface at y = 0, stone base dropping to -plinth_height.
static func build_plinth_mesh(node: CityNodeData, uv_size: float = 4.0) -> ArrayMesh:
	var top: PackedVector3Array = node.top_corners()
	var drop := Vector3(0.0, -node.plinth_height, 0.0)
	var centroid := Vector3.ZERO
	for v in top:
		centroid += v
	centroid /= float(top.size())

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_quad(st, top[0], top[1], top[2], top[3], Vector3.UP, uv_size)
	add_quad(st, top[0] + drop, top[1] + drop, top[2] + drop, top[3] + drop, Vector3.DOWN, uv_size)
	for i in 4:
		var j: int = (i + 1) % 4
		var outward: Vector3 = (top[i] + top[j]) * 0.5 - centroid
		add_quad(st, top[i], top[j], top[j] + drop, top[i] + drop, outward, uv_size)
	st.generate_tangents()
	return st.commit()


static func plinth_collision_points(node: CityNodeData) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for v in node.top_corners():
		pts.append(v)
		pts.append(v + Vector3(0.0, -node.plinth_height, 0.0))
	return pts


## Bridge along local Z, deck top at y = 0, elliptical arch underneath and low parapets.
## `overlap` is how far each end tucks into the plinth (parapets stop at the plinth edge).
static func build_arch_bridge_mesh(length: float, width: float, deck_thickness: float, arch_drop: float,
		parapet_height: float, overlap: float, segments: int = 16, uv_size: float = 4.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = width * 0.5
	var hl: float = length * 0.5
	var springing: float = -deck_thickness - arch_drop

	var zs: Array[float] = []
	var ys: Array[float] = []
	for k in segments + 1:
		var z: float = -hl + length * float(k) / float(segments)
		var u: float = clampf(2.0 * z / length, -1.0, 1.0)
		zs.append(z)
		ys.append(-deck_thickness - arch_drop * (1.0 - sqrt(1.0 - u * u)))

	for k in segments:
		var z0: float = zs[k]
		var z1: float = zs[k + 1]
		var y0: float = ys[k]
		var y1: float = ys[k + 1]
		add_quad(st, Vector3(-hw, 0, z0), Vector3(hw, 0, z0), Vector3(hw, 0, z1), Vector3(-hw, 0, z1), Vector3.UP, uv_size)
		# Underside faces the opening of the arch.
		var under_out := Vector3(0.0, springing - (y0 + y1) * 0.5, -(z0 + z1) * 0.5)
		add_quad(st, Vector3(-hw, y0, z0), Vector3(hw, y0, z0), Vector3(hw, y1, z1), Vector3(-hw, y1, z1), under_out, uv_size)
		add_quad(st, Vector3(hw, 0, z0), Vector3(hw, 0, z1), Vector3(hw, y1, z1), Vector3(hw, y0, z0), Vector3.RIGHT, uv_size)
		add_quad(st, Vector3(-hw, 0, z0), Vector3(-hw, 0, z1), Vector3(-hw, y1, z1), Vector3(-hw, y0, z0), Vector3.LEFT, uv_size)

	add_quad(st, Vector3(-hw, 0, -hl), Vector3(hw, 0, -hl), Vector3(hw, ys[0], -hl), Vector3(-hw, ys[0], -hl), Vector3.FORWARD, uv_size)
	add_quad(st, Vector3(-hw, 0, hl), Vector3(hw, 0, hl), Vector3(hw, ys[segments], hl), Vector3(-hw, ys[segments], hl), Vector3.BACK, uv_size)

	if parapet_height > 0.0:
		var t: float = parapet_thickness()
		var p_len: float = maxf(length - overlap * 2.0, 0.1)
		for side: float in [-1.0, 1.0]:
			add_box(st, Vector3(side * (hw - t * 0.5), parapet_height * 0.5, 0.0), Vector3(t, parapet_height, p_len), uv_size)
	st.generate_tangents()
	return st.commit()


static func parapet_thickness() -> float:
	return 0.35
