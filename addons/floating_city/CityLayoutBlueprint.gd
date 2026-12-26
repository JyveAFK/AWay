class_name CityLayoutBlueprint
extends RefCounted
## Builds the ring/sector layout and the route graph (which blocks are bridged).
## Pure data: no nodes are created here.

class Settings:
	var ring_count: int = 5
	var inner_radius: float = 30.0
	var outer_radius: float = 220.0
	var target_block_width: float = 28.0
	var lateral_gap: float = 8.0
	var radial_gap: float = 8.0
	var plinth_height: float = 10.0
	var bridge_width: float = 4.0
	var lateral_loop_chance: float = 0.25
	var braid_chance: float = 0.85
	var landmark_chance: float = 0.15
	var inner_ring_landmarks: bool = true
	var city_seed: int = 1337
	## Arc the city covers, in radians. A span of TAU (or more) is a full circle.
	var fltArcStart: float = 0.0
	var fltArcSpan: float = TAU

var nodes: Dictionary = {}              ## Vector2i (ring, sector) -> CityNodeData
var links: Array = []                   ## Each entry: [Vector2i, Vector2i]
var sector_counts: PackedInt32Array = PackedInt32Array()
var warnings: PackedStringArray = PackedStringArray()
var stats: Dictionary = {}
var fltArcStart: float = 0.0
var fltArcSpan: float = TAU
var bolFullCircle: bool = true


static func generate(s: Settings) -> CityLayoutBlueprint:
	var bp := CityLayoutBlueprint.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = s.city_seed
	var ring_depth: float = (s.outer_radius - s.inner_radius) / float(maxi(1, s.ring_count))

	bp._build_nodes(s, ring_depth)
	bp._carve_maze(rng)
	var maze_links: int = bp.links.size()
	var dead_after_maze: int = bp.count_dead_ends()
	var loops: int = bp._add_lateral_loops(rng, s.lateral_loop_chance)
	var braids: int = bp._braid_dead_ends(rng, s.braid_chance)
	var landmarks: int = bp._assign_types(rng, s)
	bp._compute_attachments(s.bridge_width)

	bp.stats = {
		"blocks": bp.nodes.size(),
		"links": bp.links.size(),
		"maze_links": maze_links,
		"loops": loops,
		"braids": braids,
		"dead_ends_maze": dead_after_maze,
		"dead_ends_final": bp.count_dead_ends(),
		"landmarks": landmarks,
	}
	return bp


# --- Layout -----------------------------------------------------------------

func _build_nodes(s: Settings, ring_depth: float) -> void:
	var plinth_d: float = ring_depth - s.radial_gap
	if plinth_d < 8.0:
		warnings.append("Plinth radial depth is only %.1f m. Reduce ring_count or radial_gap." % plinth_d)
	fltArcStart = s.fltArcStart
	fltArcSpan = clampf(s.fltArcSpan, 0.0, TAU)
	bolFullCircle = fltArcSpan >= TAU - 0.0001

	for r in s.ring_count:
		var radius: float = s.inner_radius + (float(r) + 0.5) * ring_depth
		# Length of this ring's arc (the whole circumference for a full city).
		var circumference: float = fltArcSpan * radius
		var n: int
		if r == 0:
			n = maxi(4 if bolFullCircle else 1, roundi(circumference / s.target_block_width))
		else:
			# Keep the previous count or double it, so radial neighbours stay aligned.
			n = sector_counts[r - 1]
			if circumference / float(n) > s.target_block_width * sqrt(2.0):
				n *= 2
		sector_counts.append(n)
		if circumference / float(n) > s.target_block_width * 2.0:
			warnings.append("Ring %d blocks are %.0f m wide (target %.0f). Add rings or lower inner_radius." \
				% [r, circumference / float(n), s.target_block_width])

		var span: float = fltArcSpan / float(n)
		for sec in n:
			var node := CityNodeData.new()
			node.key = Vector2i(r, sec)
			node.ring = r
			node.sector = sec
			node.radius = radius
			node.angle = fltArcStart + (float(sec) + 0.5) * span
			# On a partial city, the first and last block of each ring face open sky.
			node.bolArcStartEdge = not bolFullCircle and sec == 0
			node.bolArcEndEdge = not bolFullCircle and sec == n - 1
			node.half_angle = span * 0.5
			node.lateral_gap = s.lateral_gap
			node.plinth_depth = plinth_d
			node.plinth_height = s.plinth_height
			node.world_position = Vector3(cos(node.angle) * radius, 0.0, sin(node.angle) * radius)
			node.facing_angle = PI * 0.5 - node.angle
			nodes[node.key] = node

		var sample: CityNodeData = nodes[Vector2i(r, 0)]
		var inner_w: float = 2.0 * sample.half_width_at(-plinth_d * 0.5)
		if inner_w < s.bridge_width + 2.0:
			warnings.append("Ring %d plinths are only %.1f m wide at their inner face. Raise inner_radius or lower lateral_gap." % [r, inner_w])


## Same-ring neighbours either side, plus the aligned blocks in the rings inside and outside.
func potential_neighbors(key: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var r: int = key.x
	var sec: int = key.y
	var n: int = sector_counts[r]
	# Same-ring neighbours wrap round only on a full circle.
	if bolFullCircle:
		result.append(Vector2i(r, (sec + 1) % n))
		result.append(Vector2i(r, (sec - 1 + n) % n))
	else:
		if sec + 1 < n:
			result.append(Vector2i(r, sec + 1))
		if sec > 0:
			result.append(Vector2i(r, sec - 1))
	if r + 1 < sector_counts.size():
		@warning_ignore("integer_division")
		var k_out: int = sector_counts[r + 1] / n
		for j in k_out:
			result.append(Vector2i(r + 1, sec * k_out + j))
	if r > 0:
		@warning_ignore("integer_division")
		var k_in: int = n / sector_counts[r - 1]
		@warning_ignore("integer_division")
		result.append(Vector2i(r - 1, sec / k_in))
	return result


# --- Route graph ------------------------------------------------------------

func link(a: Vector2i, b: Vector2i) -> bool:
	var na: CityNodeData = nodes[a]
	if a == b or na.neighbors.has(b):
		return false
	na.neighbors.append(b)
	(nodes[b] as CityNodeData).neighbors.append(a)
	links.append([a, b])
	return true


func count_dead_ends() -> int:
	var count: int = 0
	for node: CityNodeData in nodes.values():
		if node.neighbors.size() <= 1:
			count += 1
	return count


## Depth-first backtracker: every block reachable, one route between any two.
func _carve_maze(rng: RandomNumberGenerator) -> void:
	var start := Vector2i(0, 0)
	var visited: Dictionary = {start: true}
	var stack: Array[Vector2i] = [start]
	while not stack.is_empty():
		var current: Vector2i = stack.back()
		var options: Array[Vector2i] = potential_neighbors(current)
		shuffle(options, rng)
		var advanced: bool = false
		for candidate in options:
			if not visited.has(candidate):
				visited[candidate] = true
				link(current, candidate)
				stack.append(candidate)
				advanced = true
				break
		if not advanced:
			stack.pop_back()


## Extra bridges to the next block round the same ring, creating loops.
func _add_lateral_loops(rng: RandomNumberGenerator, chance: float) -> int:
	var added: int = 0
	for key: Vector2i in nodes.keys():
		var n: int = sector_counts[key.x]
		var intNext: int = (key.y + 1) % n
		var bolHasNext: bool = bolFullCircle or key.y + 1 < n
		if rng.randf() < chance and bolHasNext and intNext != key.y and link(key, Vector2i(key.x, intNext)):
			added += 1
	return added


## Gives dead ends a second bridge, preferring to join two dead ends at once.
func _braid_dead_ends(rng: RandomNumberGenerator, chance: float) -> int:
	var added: int = 0
	for key: Vector2i in nodes.keys():
		var node: CityNodeData = nodes[key]
		if node.neighbors.size() != 1 or rng.randf() >= chance:
			continue
		var candidates: Array[Vector2i] = []
		var dead: Array[Vector2i] = []
		for c in potential_neighbors(key):
			if node.neighbors.has(c):
				continue
			candidates.append(c)
			if (nodes[c] as CityNodeData).neighbors.size() == 1:
				dead.append(c)
		var pool: Array[Vector2i] = dead if not dead.is_empty() else candidates
		if pool.is_empty():
			continue
		if link(key, pool[rng.randi_range(0, pool.size() - 1)]):
			added += 1
	return added


func _assign_types(rng: RandomNumberGenerator, s: Settings) -> int:
	var count: int = 0
	for key: Vector2i in nodes.keys():
		var node: CityNodeData = nodes[key]
		var roll: float = rng.randf()
		if (s.inner_ring_landmarks and node.ring == 0) or roll < s.landmark_chance:
			node.node_type = CityNodeData.NodeType.LANDMARK
			count += 1
		else:
			node.node_type = CityNodeData.NodeType.HOUSES
	return count


# --- Bridge attachment points ----------------------------------------------

func _compute_attachments(bridge_width: float) -> void:
	for pair in links:
		var a: CityNodeData = nodes[pair[0]]
		var b: CityNodeData = nodes[pair[1]]
		if a.ring == b.ring:
			a.attachments[b.key] = _lateral_attachment(a, b)
			b.attachments[a.key] = _lateral_attachment(b, a)
		else:
			var inner: CityNodeData = a if a.ring < b.ring else b
			var outer: CityNodeData = b if a.ring < b.ring else a
			outer.attachments[inner.key] = Vector3(0.0, 0.0, -outer.plinth_depth * 0.5)
			inner.attachments[outer.key] = _radial_attachment(inner, outer, bridge_width)


## Midpoint of the slanted side facing the neighbour. The bridge crosses the gap at right angles.
func _lateral_attachment(src: CityNodeData, dst: CityNodeData) -> Vector3:
	var side: float = signf(src.to_local(dst.world_position).x)
	return Vector3(side * src.half_width_at(0.0), 0.0, 0.0)


## Where the outer block's radial axis meets the inner block's outer face.
func _radial_attachment(inner: CityNodeData, outer: CityNodeData, bridge_width: float) -> Vector3:
	var hd: float = inner.plinth_depth * 0.5
	var target: Vector3 = inner.to_local(outer.world_position)
	# Ray from the city centre (local (0, 0, -radius)) through the outer block's centre.
	var t: float = (hd + inner.radius) / (target.z + inner.radius)
	var x: float = target.x * t
	var limit: float = inner.half_width_at(hd) - bridge_width * 0.5 - 0.5
	if absf(x) > limit:
		warnings.append("Bridge %s -> %s clamped to fit the plinth face." % [inner.key, outer.key])
		x = clampf(x, -limit, limit)
	return Vector3(x, 0.0, hd)


static func shuffle(array: Array, rng: RandomNumberGenerator) -> void:
	for i in range(array.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp = array[i]
		array[i] = array[j]
		array[j] = tmp
