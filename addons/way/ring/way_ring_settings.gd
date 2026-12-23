class_name WayRingSettings
extends WaySettings
## The size of a Ringworld and the recipe for its land: a tube so wide and so short that it is a ring. `width` is
## metres across the ring. Everything else about the land is as in WaySettings, apart from wanted_cell_size, which is not used:
## the biggest cells are made to fit between the edges of the land.

## Metres from one edge of the land to the other, about: whole cells have to fit both ways.
@export_range(5000.0, 400000.0, 1000.0) var land_width: float = 50000.0

const _BIGGEST_CELL: float = 26000.0


## The big cells there are from the middle of the land to one edge.
func cells_to_edge() -> int:
	return maxi(1, ceili(land_width * 0.5 / _BIGGEST_CELL))


## Metres from the middle of the land to its edges.
func half_width() -> float:
	return cell_size() * float(cells_to_edge())


func cells_around() -> int:
	return maxi(8, roundi(PI * width * float(cells_to_edge()) * 2.0 / land_width))


func get_extra_levels() -> int:
	return maxi(roundi(log(cell_size() / 8000.0) / log(2.0)), 0)


func around_start(around: float) -> Vector2:
	var fields: WayFields = WayFields.new(self)
	var column: float = floorf(around / fields.column_width)
	return Vector2(column * fields.column_width, column)
