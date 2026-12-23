class_name WayTreeModels
extends RefCounted
## The built-in trees, one for each WayTreePlacer.Kind, 1 unit tall with the base at the origin.
## From NoisyTerrain's ImpostorTestTrees.


static func make(kind: int) -> Mesh:
	match kind:
		WayTreePlacer.Kind.BROADLEAF:
			return broadleaf()
		WayTreePlacer.Kind.PALM:
			return palm()
	return conifer()


static func _material(double_sided: bool) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	if double_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## A narrow pine with many thin tiers.
static func conifer() -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, 0.0, 0.2, 0.025, 0.02, 6, Color(0.25, 0.17, 0.1))
	for k: int in 7:
		var y0: float = 0.12 + k * 0.115
		var r0: float = 0.2 * (1.0 - k / 7.5)
		_cone(st, y0, y0 + 0.22, r0, 0.0, 9, Color(0.07 + 0.01 * k, 0.2 + 0.015 * k, 0.07))
	st.generate_normals()
	st.set_material(_material(false))
	return normalize(st.commit())


## A round broadleaf: trunk and fourteen low-poly leaf clumps (about 290 triangles).
static func broadleaf() -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, 0.0, 0.45, 0.05, 0.035, 6, Color(0.33, 0.24, 0.16))
	var t: float = (1.0 + sqrt(5.0)) * 0.5
	var ico: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	var faces: Array[int] = [
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1,
	]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	# Rings of clumps: (height, distance out, count, size).
	var rings: Array = [[0.55, 0.17, 5, 0.14], [0.72, 0.15, 5, 0.14], [0.87, 0.09, 3, 0.12], [0.97, 0.0, 1, 0.11]]
	for ring_i: int in rings.size():
		var ring: Array = rings[ring_i]
		for c: int in int(ring[2]):
			var a: float = TAU * (c + 0.5 * ring_i) / float(ring[2]) + rng.randf_range(-0.25, 0.25)
			var r: float = ring[1] * rng.randf_range(0.85, 1.15)
			var centre: Vector3 = Vector3(cos(a) * r, float(ring[0]) + rng.randf_range(-0.03, 0.03), sin(a) * r)
			var size: float = ring[3] * rng.randf_range(0.85, 1.15) / ico[0].length()
			var squash: Vector3 = Vector3(size, size * 0.8, size)
			var turn: Basis = Basis(Vector3.UP, rng.randf() * TAU)
			st.set_color(Color(0.12 + rng.randf() * 0.08, 0.3 + rng.randf() * 0.12, 0.08))
			# Each face reversed (the list winds anticlockwise from outside; Godot's front is clockwise).
			for f: int in range(0, faces.size(), 3):
				for k: int in [0, 2, 1]:
					st.add_vertex(centre + turn * (ico[faces[f + k]] * squash))
	st.generate_normals()
	st.set_material(_material(false))
	return normalize(st.commit())


## A palm: bent trunk and fourteen drooping fronds of leaflets.
static func palm() -> Mesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: Vector3 = Vector3(0.08, 0.72, 0.0)
	var sides: int = 6
	for k: int in 10:
		var t0: float = k / 10.0
		var t1: float = (k + 1) / 10.0
		var c0: Vector3 = Vector3(0.08 * t0 * t0, 0.72 * t0, 0.0)
		var c1: Vector3 = Vector3(0.08 * t1 * t1, 0.72 * t1, 0.0)
		var r0: float = lerpf(0.035, 0.022, t0)
		var r1: float = lerpf(0.035, 0.022, t1)
		st.set_color(Color(0.42, 0.36, 0.28))
		for i: int in sides:
			var a0: float = TAU * i / sides
			var a1: float = TAU * (i + 1) / sides
			var p00: Vector3 = c0 + Vector3(cos(a0), 0, sin(a0)) * r0
			var p01: Vector3 = c0 + Vector3(cos(a1), 0, sin(a1)) * r0
			var p10: Vector3 = c1 + Vector3(cos(a0), 0, sin(a0)) * r1
			var p11: Vector3 = c1 + Vector3(cos(a1), 0, sin(a1)) * r1
			st.add_vertex(p00)
			st.add_vertex(p01)
			st.add_vertex(p10)
			st.add_vertex(p01)
			st.add_vertex(p11)
			st.add_vertex(p10)
	var fronds: int = 14
	for f: int in fronds:
		var ang: float = TAU * f / fronds + 0.2 * sin(f * 2.3)
		var dir: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
		var side: Vector3 = Vector3(-dir.z, 0.0, dir.x)
		var length: float = 0.42 + 0.08 * sin(f * 1.7)
		var lift: float = 0.25 + 0.15 * cos(f * 2.9)
		var stations: int = 14
		for s: int in stations:
			var t: float = (s + 0.5) / stations
			var p: Vector3 = top + dir * t * length + Vector3.UP * (lift * t - 0.55 * t * t) * length
			var next: Vector3 = top + dir * (t + 0.05) * length + Vector3.UP * (lift * (t + 0.05) - 0.55 * (t + 0.05) * (t + 0.05)) * length
			var along: Vector3 = (next - p).normalized()
			var leaf: float = 0.11 * (1.0 - t * 0.55)
			var green: Color = Color(0.2 + 0.1 * t, 0.42 - 0.08 * t, 0.12)
			st.set_color(green)
			for sgn: float in [-1.0, 1.0]:
				var tip: Vector3 = p + side * sgn * leaf + Vector3.DOWN * leaf * 0.45 + along * leaf * 0.3
				st.add_vertex(p)
				st.add_vertex(p + along * 0.03)
				st.add_vertex(tip)
	st.generate_normals()
	st.set_material(_material(true))
	return normalize(st.commit())


static func _cone(st: SurfaceTool, y0: float, y1: float, r0: float, r1: float, sides: int, colour: Color) -> void:
	st.set_color(colour)
	for i: int in sides:
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var p0: Vector3 = Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var p1: Vector3 = Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var q0: Vector3 = Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		var q1: Vector3 = Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		# Clockwise seen from outside: Godot's front face, so the outside is drawn and lit.
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(q0)
		if r1 > 0.0:
			st.add_vertex(p1)
			st.add_vertex(q1)
			st.add_vertex(q0)


## Scales and moves a mesh to 1 unit tall, base at the origin, centred on x and z. Materials kept.
static func normalize(source: Mesh) -> ArrayMesh:
	var aabb: AABB = source.get_aabb()
	var scale: float = 1.0 / maxf(aabb.size.y, 0.0001)
	var shift: Vector3 = Vector3(-aabb.get_center().x, -aabb.position.y, -aabb.get_center().z)
	var out: ArrayMesh = ArrayMesh.new()
	for s: int in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i: int in verts.size():
			verts[i] = (verts[i] + shift) * scale
		arrays[Mesh.ARRAY_VERTEX] = verts
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var m: Material = source.surface_get_material(s)
		if m == null and source is PrimitiveMesh:
			m = (source as PrimitiveMesh).material
		out.surface_set_material(s, m)
	return out


## A tree's average colour (linear), weighted by surface area, as the tree shader draws it:
## material colour x texture x vertex colour. Alpha is 0 if it can't be read: no triangles, or
## a surface with your own tree shader, whose colours can't be known from here.
static func average_colour(mesh: Mesh) -> Color:
	var sum: Vector3 = Vector3.ZERO
	var total: float = 0.0
	for s: int in mesh.get_surface_count():
		var material: Material = mesh.surface_get_material(s)
		if material == null and mesh is PrimitiveMesh:
			material = (mesh as PrimitiveMesh).material
		if material is ShaderMaterial and material.shader != null and material.shader.code.contains("way_tree_fade.gdshaderinc"):
			return Color(0.0, 0.0, 0.0, 0.0)
		var base: Color = Color.WHITE
		var image: Image = null
		var use_vertex_colour: bool = true
		var uv_scale: Vector2 = Vector2.ONE
		var uv_offset: Vector2 = Vector2.ZERO
		if material is BaseMaterial3D:
			var b: BaseMaterial3D = material as BaseMaterial3D
			base = b.albedo_color.srgb_to_linear()
			use_vertex_colour = b.vertex_color_use_as_albedo
			uv_scale = Vector2(b.uv1_scale.x, b.uv1_scale.y)
			uv_offset = Vector2(b.uv1_offset.x, b.uv1_offset.y)
			if b.albedo_texture != null:
				image = b.albedo_texture.get_image()
				if image != null and image.is_compressed() and image.decompress() != OK:
					image = null
		var arrays: Array = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			index = arrays[Mesh.ARRAY_INDEX]
		var colours: PackedColorArray = PackedColorArray()
		if use_vertex_colour and arrays[Mesh.ARRAY_COLOR] != null:
			colours = arrays[Mesh.ARRAY_COLOR]
		var uvs: PackedVector2Array = PackedVector2Array()
		if image != null and not image.is_empty() and arrays[Mesh.ARRAY_TEX_UV] != null:
			uvs = arrays[Mesh.ARRAY_TEX_UV]
		@warning_ignore("integer_division")
		var count: int = (index.size() if not index.is_empty() else verts.size()) / 3
		@warning_ignore("integer_division")
		var step: int = maxi(1, count / 4000) # A few thousand triangles are plenty.
		for t: int in range(0, count, step):
			var i: Array = [t * 3, t * 3 + 1, t * 3 + 2]
			if not index.is_empty():
				i = [index[i[0]], index[i[1]], index[i[2]]]
			var area: float = (verts[i[1]] - verts[i[0]]).cross(verts[i[2]] - verts[i[0]]).length() * step
			var c: Color = base
			if not colours.is_empty():
				c *= (colours[i[0]] + colours[i[1]] + colours[i[2]]) / 3.0
			if uvs.is_empty():
				sum += Vector3(c.r, c.g, c.b) * area
				total += area
				continue
			# Four spots on the triangle, so leaf cards count their leaves and not the gaps.
			for w: Vector3 in [Vector3(1, 1, 1) / 3.0, Vector3(0.6, 0.2, 0.2), Vector3(0.2, 0.6, 0.2), Vector3(0.2, 0.2, 0.6)]:
				var uv: Vector2 = (uvs[i[0]] * w.x + uvs[i[1]] * w.y + uvs[i[2]] * w.z) * uv_scale + uv_offset
				var texel: Color = image.get_pixel(
						mini(int(fposmod(uv.x, 1.0) * image.get_width()), image.get_width() - 1),
						mini(int(fposmod(uv.y, 1.0) * image.get_height()), image.get_height() - 1))
				var weight: float = area * 0.25 * texel.a
				texel = texel.srgb_to_linear()
				sum += Vector3(c.r * texel.r, c.g * texel.g, c.b * texel.b) * weight
				total += weight
	if total <= 0.0:
		return Color(0.0, 0.0, 0.0, 0.0)
	sum /= total
	return Color(sum.x, sum.y, sum.z, 1.0)


# ---------------------------------------------------------------- solid shapes

const _SOLID_SIDES: int = 6
const _THICKEST: float = 0.06 # A trunk's radius at most, for trees with leaves down to the ground.
const _SLICE: float = 0.05 # Height between the slices looked at,
const _SLICE_START: float = 0.4 # and of the first, as a share of that.


## A tree mesh made simple enough to bump into, from slices through it: a trunk that carries on up
## into the leaves, and a rounded crown if wanted. Triangles face outwards.
static func solid(mesh: Mesh, crown: bool) -> PackedVector3Array:
	var slices: Array[Vector4] = _slices(mesh.get_faces())
	var out: PackedVector3Array = PackedVector3Array()
	if slices.is_empty():
		return out
	var foot: Vector4 = slices[0]
	var thick: float = minf(foot.w, _THICKEST)
	var trunk: Array[Vector4] = []
	var leaves: Array[Vector4] = []
	for slice: Vector4 in slices:
		if leaves.is_empty() and slice.w <= thick * 1.8:
			trunk.append(slice)
		else:
			leaves.append(slice)
	if trunk.is_empty():
		trunk.append(Vector4(foot.x, foot.y, foot.z, thick))
	trunk = _fewer(trunk, 2)
	trunk.push_front(Vector4(foot.x, -0.1, foot.z, thick)) # Down into the ground, for slopes.
	var last: Vector4 = trunk.back()
	if last.y < 0.6:
		trunk.append(Vector4(last.x, 0.6, last.z, last.w * 0.6))
	_add_rings(out, trunk)
	if crown and leaves.size() > 1:
		_add_rings(out, _fewer(leaves, 6))
	return out


## Cuts a mesh with level planes, lowest first: the middle of each cut (its height as y), and how
## far out it reaches. Planes that miss are left out.
static func _slices(faces: PackedVector3Array) -> Array[Vector4]:
	var count: int = roundi(1.0 / _SLICE)
	var low: PackedVector2Array = PackedVector2Array()
	var high: PackedVector2Array = PackedVector2Array()
	low.resize(count)
	high.resize(count)
	low.fill(Vector2(INF, INF))
	high.fill(Vector2(-INF, -INF))
	for f: int in range(0, faces.size(), 3):
		for e: int in 3:
			var a: Vector3 = faces[f + e]
			var b: Vector3 = faces[f + (e + 1) % 3]
			if a.y > b.y:
				var swap: Vector3 = a
				a = b
				b = swap
			for k: int in range(maxi(ceili(a.y / _SLICE - _SLICE_START), 0), mini(ceili(b.y / _SLICE - _SLICE_START), count)):
				var p: Vector3 = a.lerp(b, ((float(k) + _SLICE_START) * _SLICE - a.y) / (b.y - a.y))
				low[k] = low[k].min(Vector2(p.x, p.z))
				high[k] = high[k].max(Vector2(p.x, p.z))
	var out: Array[Vector4] = []
	for k: int in count:
		if low[k].x < INF:
			var middle: Vector2 = (low[k] + high[k]) * 0.5
			var wide: Vector2 = high[k] - low[k]
			out.append(Vector4(middle.x, (float(k) + _SLICE_START) * _SLICE, middle.y, maxf(wide.x, wide.y) * 0.5))
	return out


## At most this many of some rings, evenly picked, with the first and the last.
static func _fewer(rings: Array[Vector4], most: int) -> Array[Vector4]:
	if rings.size() <= most:
		return rings
	var out: Array[Vector4] = []
	for k: int in most:
		out.append(rings[roundi(float(k * (rings.size() - 1)) / float(most - 1))])
	return out


## A closed skin round a stack of rings, lowest first.
static func _add_rings(out: PackedVector3Array, rings: Array[Vector4]) -> void:
	for k: int in _SOLID_SIDES:
		var a: Vector3 = Vector3(cos(TAU * float(k) / float(_SOLID_SIDES)), 0.0, sin(TAU * float(k) / float(_SOLID_SIDES)))
		var b: Vector3 = Vector3(cos(TAU * float(k + 1) / float(_SOLID_SIDES)), 0.0, sin(TAU * float(k + 1) / float(_SOLID_SIDES)))
		for r: int in rings.size():
			var low: Vector3 = Vector3(rings[r].x, rings[r].y, rings[r].z)
			if r == 0:
				out.append_array([low, low + b * rings[r].w, low + a * rings[r].w])
			if r == rings.size() - 1:
				out.append_array([low, low + a * rings[r].w, low + b * rings[r].w])
				continue
			var high: Vector3 = Vector3(rings[r + 1].x, rings[r + 1].y, rings[r + 1].z)
			var p: Array[Vector3] = [low + a * rings[r].w, low + b * rings[r].w, high + a * rings[r + 1].w, high + b * rings[r + 1].w]
			out.append_array([p[0], p[1], p[2], p[1], p[3], p[2]])
