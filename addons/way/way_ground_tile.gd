class_name WayGroundTile
extends RefCounted
## One square of solid ground, all or part of the smallest cell there: the same points and triangles
## as are drawn, so things rest on the ground you see, and the trees and buildings standing on it.
## WayPhysics makes these near physics objects.
## build() runs on a worker thread and only reads.

var key: Vector2i = Vector2i.ZERO ## Number around and along, counted in tiles.
var size: float = 0.0 ## Metres along one side.
var squares: int = 0 ## Along one side.
var faces: PackedVector3Array = PackedVector3Array() ## For the collision shape, around the tile's own place.
var body: StaticBody3D ## Once it is in the scene.
var last_needed: int = 0 ## Physics frame when something was last near it.

var _heights: PackedFloat32Array = PackedFloat32Array()


## solids = the trees and buildings, or null. finest = the finest cell level.
func build(shared: WaySettings, indices: PackedInt32Array, solids: WaySolids, finest: int) -> void:
	var s: WaySettings = shared.thread_copy()
	var radius: float = s.radius()
	var step: float = size / float(squares)
	var start_around: float = float(key.x) * size # (Not a Vector2: too coarse so far round a Ringworld.)
	var start_along: float = float(key.y) * size
	s.keep_towns_near(Rect2(start_around, start_along, size, size).grow(20.0))
	var vw: int = squares + 1
	_heights.resize(vw * vw)
	var points: PackedVector3Array = PackedVector3Array()
	points.resize(vw * vw)
	for i: int in vw:
		var wall: Vector2 = s.wall_point(start_around + float(i) * step)
		var turned: float = (float(i) * step - size * 0.5) / radius
		for j: int in vw:
			var h: float = s.height_at(wall.x, wall.y, start_along + float(j) * step)
			_heights[j * vw + i] = h
			points[j * vw + i] = WayFrame.point(turned, radius - h, float(j) * step, Vector2(0.0, radius))
	faces.resize(squares * squares * 6)
	for k: int in faces.size(): # The ground's triangles come first; the skirts after them are left out.
		faces[k] = points[indices[k]]
	if solids != null:
		faces.append_array(solids.gather(s, key, size, finest, shared))


## Height above the tube wall of the solid ground here, in metres around and along.
func height(around: float, along: float) -> float:
	var x: float = clampf((around / size - float(key.x)) * float(squares), 0.0, float(squares))
	var z: float = clampf((along / size - float(key.y)) * float(squares), 0.0, float(squares))
	var i: int = mini(int(x), squares - 1)
	var j: int = mini(int(z), squares - 1)
	x -= float(i)
	z -= float(j)
	var a: int = j * (squares + 1) + i
	var b: int = a + squares + 1
	if x + z < 1.0:
		return _heights[a] + (_heights[a + 1] - _heights[a]) * x + (_heights[b] - _heights[a]) * z
	return _heights[b + 1] + (_heights[b] - _heights[b + 1]) * (1.0 - x) + (_heights[a + 1] - _heights[b + 1]) * (1.0 - z)
