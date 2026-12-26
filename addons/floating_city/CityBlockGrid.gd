class_name CityBlockGrid
extends RefCounted
## Grid of cells on top of one plinth. Streets (one cell wide) are carved from the
## block's hub to every bridge, and buildings fill whatever is left.
## Cell (ix, jz) is centred at local (ix * cell_size, 0, jz * cell_size).

enum Cell {
	FREE,          ## Available for buildings
	STREET,        ## Walkable street
	TAKEN,         ## Occupied by a building
	PLAZA,         ## Open area (set-back or bridge-head square). Walkable.
	GATE,          ## Reserved for a gatehouse's solid parts
	GATE_PASSAGE,  ## The street running through a gatehouse. Walkable.
}

var node: CityNodeData
var cell_size: float
var half_x: int = 0
var half_z: int = 0
var cells: Dictionary = {}   ## Vector2i -> Cell
var tops: Dictionary = {}    ## Vector2i -> roof height of whatever occupies the cell


func _init(p_node: CityNodeData, p_cell_size: float, overhang: float) -> void:
	node = p_node
	cell_size = p_cell_size
	var hd: float = node.plinth_depth * 0.5
	half_z = floori(hd / cell_size - 0.5)
	half_x = floori((node.half_width_at(hd) + overhang) / cell_size - 0.5)
	for jz in range(-half_z, half_z + 1):
		# The trapezoid is narrowest at a cell's inner edge, so test that edge.
		var allowed: float = node.half_width_at((float(jz) - 0.5) * cell_size) + overhang
		for ix in range(-half_x, half_x + 1):
			if (float(absi(ix)) + 0.5) * cell_size <= allowed:
				cells[Vector2i(ix, jz)] = Cell.FREE


func cell_count() -> int:
	return cells.size()


func has(c: Vector2i) -> bool:
	return cells.has(c)


func state(c: Vector2i) -> int:
	return cells.get(c, -1)


func is_free(c: Vector2i) -> bool:
	return cells.get(c, -1) == Cell.FREE


func is_street(c: Vector2i) -> bool:
	return cells.get(c, -1) == Cell.STREET


## Walkable open ground: streets, plazas and gate passages.
func is_open(c: Vector2i) -> bool:
	var s: int = cells.get(c, -1)
	return s == Cell.STREET or s == Cell.PLAZA or s == Cell.GATE_PASSAGE


func set_state(c: Vector2i, s: Cell) -> void:
	if cells.has(c):
		cells[c] = s


func count_state(s: Cell) -> int:
	var n: int = 0
	for v in cells.values():
		if v == s:
			n += 1
	return n


func cell_at(local_pos: Vector3) -> Vector2i:
	return Vector2i(roundi(local_pos.x / cell_size), roundi(local_pos.z / cell_size))


func cell_center(c: Vector2i) -> Vector3:
	return Vector3(c.x * cell_size, 0.0, c.y * cell_size)


func top_of(c: Vector2i) -> float:
	return tops.get(c, 0.0)


func mark_hub() -> void:
	set_state(Vector2i.ZERO, Cell.STREET)


## Carves a street from the hub to a bridge attachment point (local space).
func mark_street_to(attach: Vector3) -> void:
	var hd: float = node.plinth_depth * 0.5
	if absf(attach.z) >= hd - 0.01:
		# Inner or outer face: run along the bridge's column, then along the hub row.
		var col: int = clampi(roundi(attach.x / cell_size), -half_x, half_x)
		var dir: int = 1 if attach.z > 0.0 else -1
		for j in range(0, half_z + 1):
			set_state(Vector2i(col, j * dir), Cell.STREET)
		_mark_row(0, col)
	else:
		# Slanted side: straight along the hub row.
		_mark_row(0, half_x if attach.x > 0.0 else -half_x)


## Outermost existing cell of row `jz` on the given side (+1 or -1). Returns false in .x == INT_MAX if none.
func row_edge(jz: int, side: int) -> int:
	var ix: int = half_x * side
	while ix != 0 and not cells.has(Vector2i(ix, jz)):
		ix -= side
	return ix


## Carves a street from `start` to the nearest walkable cell through free cells.
## Returns false (and changes nothing) if no route exists.
func carve_path_to_network(start: Vector2i) -> bool:
	if not cells.has(start):
		return false
	if is_open(start):
		return true
	if not is_free(start):
		return false
	var came_from: Dictionary = {start: start}
	var queue: Array[Vector2i] = [start]
	var goal := Vector2i(1 << 30, 0)
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if is_open(c):
			goal = c
			break
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if came_from.has(n) or not cells.has(n):
				continue
			if is_free(n) or is_open(n):
				came_from[n] = c
				queue.append(n)
	if goal.x == 1 << 30:
		return false
	var c2: Vector2i = came_from[goal]
	while true:
		if is_free(c2):
			cells[c2] = Cell.STREET
		if c2 == start:
			break
		c2 = came_from[c2]
	return true


func can_place(origin: Vector2i, size: Vector2i) -> bool:
	for dx in size.x:
		for dz in size.y:
			if not is_free(origin + Vector2i(dx, dz)):
				return false
	return true


func occupy(origin: Vector2i, size: Vector2i, top: float = 0.0) -> void:
	for dx in size.x:
		for dz in size.y:
			var c: Vector2i = origin + Vector2i(dx, dz)
			cells[c] = Cell.TAKEN
			tops[c] = top


func rect_center(origin: Vector2i, size: Vector2i) -> Vector3:
	return Vector3((float(origin.x) + float(size.x - 1) * 0.5) * cell_size, 0.0,
			(float(origin.y) + float(size.y - 1) * 0.5) * cell_size)


## Sides of a rectangle that touch open ground: (0,-1) is -Z, (0,1) +Z, (-1,0) -X, (1,0) +X.
func street_directions(origin: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var dirs: Array[Vector2i] = []
	for dx in size.x:
		if is_open(origin + Vector2i(dx, -1)):
			dirs.append(Vector2i(0, -1))
			break
	for dx in size.x:
		if is_open(origin + Vector2i(dx, size.y)):
			dirs.append(Vector2i(0, 1))
			break
	for dz in size.y:
		if is_open(origin + Vector2i(-1, dz)):
			dirs.append(Vector2i(-1, 0))
			break
	for dz in size.y:
		if is_open(origin + Vector2i(size.x, dz)):
			dirs.append(Vector2i(1, 0))
			break
	return dirs


func free_cells() -> Array[Vector2i]:
	return cells_in_state(Cell.FREE)


func street_cells() -> Array[Vector2i]:
	return cells_in_state(Cell.STREET)


## All walkable cells (streets, plazas, gate passages), for the debug overlay.
func open_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for c: Vector2i in cells.keys():
		if is_open(c):
			result.append(c)
	result.sort()
	return result


func cells_in_state(s: Cell) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for c: Vector2i in cells.keys():
		if cells[c] == s:
			result.append(c)
	result.sort()
	return result


func _mark_row(from_x: int, to_x: int) -> void:
	var step: int = 1 if to_x >= from_x else -1
	var ix: int = from_x
	while true:
		set_state(Vector2i(ix, 0), Cell.STREET)
		if ix == to_x:
			break
		ix += step
