class_name WayFields
extends RefCounted
## The farmland's fields in GDScript, mirroring farm_field() in shaders/way_fields.gdshaderinc, so
## hedgerow trees and woods stand where the shader draws them. Keep the two in step.
## From TerrainTunnel's TunnelFields (itself from SolarPunkGlider). Here a whole number of
## columns fits around the tube, and their numbers wrap.

enum Kind { PASTURE, RAPESEED, HAY, PLOUGHED, YOUNG_CROP, MOWN, WOOD }
enum Edge { OPEN, HEDGE, TREES }

const SPLIT_SHARE: float = 0.35 ## Fields cut in two.
const TREE_EDGE_SHARE: float = 0.35 ## Field edges lined with trees.
const HEDGE_SHARE: float = 0.45
const WOOD_SHARE: float = 0.06
const TREE_STRIP: float = 7.0 ## Metres from the edge that tree lines reach.

const _MASK: int = 0xFFFFFFFF

var columns: int = 1
var column_width: float = 190.0
var row_min: float = 230.0
var row_max: float = 500.0
var field_seed: int = 0


func _init(s: WaySettings) -> void:
	columns = maxi(3, roundi(PI * s.width / s.field_width))
	column_width = PI * s.width / float(columns)
	row_min = s.field_length.x
	row_max = s.field_length.y
	field_seed = s.seed & 0xFFFF


## Gives the ground shader the same fields.
func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("field_seed", field_seed)
	material.set_shader_parameter("field_columns", columns)
	material.set_shader_parameter("field_grid", Vector4(column_width, row_min, row_max, SPLIT_SHARE))
	material.set_shader_parameter("field_shares", Vector4(TREE_EDGE_SHARE, HEDGE_SHARE, WOOD_SHARE, TREE_STRIP))


func h01(a: int, b: int, c: int) -> float:
	var h: int = (posmod(a, columns) * 374761393 + b * 668265263 + c * 1274126177 + field_seed * 2246822519) & _MASK
	h = ((h ^ (h >> 13)) * 1103515245) & _MASK
	h = ((h ^ (h >> 16)) * 1540483477) & _MASK
	h = h ^ (h >> 15)
	return float(h >> 8) / 16777216.0


func _column_edge(i: int) -> float:
	return (float(i) + (h01(i, 0, 1) - 0.5) * 0.5) * column_width


func _row_edge(i: int, j: int, row: float, off: float) -> float:
	return (float(j) + off + (h01(i, j, 4) - 0.5) * 0.5) * row


static func _edge_kind(r: float) -> int:
	if r < TREE_EDGE_SHARE:
		return Edge.TREES
	if r < TREE_EDGE_SHARE + HEDGE_SHARE:
		return Edge.HEDGE
	return Edge.OPEN


## What is at p = (metres around, metres along): field kind, metres to the nearest edge, that
## edge's kind, and the field's shade (0 to 1).
func sample(p: Vector2) -> Vector4:
	var i: int = floori(p.x / column_width)
	if p.x < _column_edge(i):
		i -= 1
	elif p.x >= _column_edge(i + 1):
		i += 1
	var left: float = _column_edge(i)
	var right: float = _column_edge(i + 1)
	var row: float = lerpf(row_min, row_max, h01(i, 0, 2))
	var off: float = h01(i, 0, 3)
	var j: int = floori(p.y / row - off)
	if p.y < _row_edge(i, j, row, off):
		j -= 1
	elif p.y >= _row_edge(i, j + 1, row, off):
		j += 1
	var bottom: float = _row_edge(i, j, row, off)
	var top: float = _row_edge(i, j + 1, row, off)
	var left_kind: int = _edge_kind(h01(i, 0, 7))
	var right_kind: int = _edge_kind(h01(i + 1, 0, 7))
	var half: int = 0
	if h01(i, j, 5) < SPLIT_SHARE:
		var mid: float = lerpf(left, right, 0.4 + 0.2 * h01(i, j, 6))
		var split_kind: int = _edge_kind(h01(i, j, 9))
		if p.x >= mid:
			half = 1
			left = mid
			left_kind = split_kind
		else:
			right = mid
			right_kind = split_kind
	var r: float = h01(i, j * 2 + half, 10)
	var kind: int = Kind.WOOD
	if r >= WOOD_SHARE:
		var t: float = (r - WOOD_SHARE) / (1.0 - WOOD_SHARE)
		if t < 0.36: kind = Kind.PASTURE
		elif t < 0.48: kind = Kind.RAPESEED
		elif t < 0.64: kind = Kind.HAY
		elif t < 0.76: kind = Kind.PLOUGHED
		elif t < 0.9: kind = Kind.YOUNG_CROP
		else: kind = Kind.MOWN
	var near: float = p.x - left
	var edge: int = left_kind
	if right - p.x < near:
		near = right - p.x
		edge = right_kind
	if p.y - bottom < near:
		near = p.y - bottom
		edge = _edge_kind(h01(i, j, 8))
	if top - p.y < near:
		near = top - p.y
		edge = _edge_kind(h01(i, j + 1, 8))
	return Vector4(float(kind), near, float(edge), h01(i, j * 2 + half, 11))


## Whether a tree can grow at a place in the fields: in a wood, or along a tree-lined edge.
func has_tree(p: Vector2) -> bool:
	var f: Vector4 = sample(p)
	return int(f.x) == Kind.WOOD or (int(f.z) == Edge.TREES and f.y < TREE_STRIP)
