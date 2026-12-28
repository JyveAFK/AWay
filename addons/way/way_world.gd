class_name WayWorld
extends Node3D
## The Way: an endless straight tube with land all round the inside, streamed in cells around a
## target (camera or player).
##
## Leave this node at the scene's origin, unturned. The centre line runs along Z, and the Way towards +Z
## from its start (see WayFrame). At first the line is the scene's Z axis, but the world is moved so that
## what the ground follows stays near the scene's origin, where numbers are finest: back along the Way,
## and in a wide tube sideways too. So ask here for anything about a scene position: up_at(), angle_of(),
## radius_of(), point(), get_along() and get_centre(). The ground is a grid of big cells wrapped round the
## tube. Each splits into four smaller cells as the target gets close, again and again up to
## max_lod, so detail arrives where you are and far land stays cheap. Cells are built on worker
## threads. A big cell gives way piece by piece as the smaller ones in it are ready, so there are no holes.
## The streaming comes from NoisyTerrain's NoiseTerrain.

## Sent after the world is moved: everything in it moved by -offset, along Z, sideways or both.
signal origin_shifted(offset: Vector3)
## Sent as cells finish building: done and total for the current batch.
signal progress(done: int, total: int)

@export var settings: WaySettings
## The node the ground follows. Leave empty to follow the current camera.
@export var target: Node3D
## Closes the start of the Way, with the WayEndCap under this node. OFF = no cap or passage: the land, towns, water,
## clouds and centre line go on behind the start as they do ahead, so you can fly either way for ever. That draws
## more near the start. Set it before the start.
@export var end_cap: bool = true

@export_group("Distance")
## How far along the Way the ground is drawn, in metres. Keep the camera's far plane beyond
## get_view_distance(), which is further in tubes wider than 10 km (see haze_scaling).
@export_range(5000.0, 200000.0, 1000.0) var view_distance: float = 60000.0
## The haze hides half of what is this many metres away. It is always complete at view_distance. Also further
## in wider tubes.
@export_range(1000.0, 200000.0, 500.0) var haze_distance: float = 24000.0
## 1 = haze builds up evenly from the camera, higher = clear nearby, then thicker.
@export_range(0.5, 4.0) var haze_curve: float = 1.4
@export var haze_color: Color = Color(0.62, 0.74, 0.86)
## Only in the Compatibility renderer, which web pages and phones use: ON = colours, light and haze as Forward+ has them on the
## desktop. OFF = darker and harsher, with less haze. The web build switches it on by itself (see demo/title.gd).
@export var match_desktop_light: bool = false:
	set(value):
		match_desktop_light = value
		push_look()
## How much further you see in tubes wider than 10 km: view_distance, haze_distance, the softness of the glow round
## the line and how far away clouds are drawn all grow with the width. 1 = as much as the width, so the far side
## looks as hazy as it does at 10 km. 0 = not at all: the same metres of haze in any tube. Distances up to it are
## the same in narrower tubes.
@export_range(0.0, 1.0, 0.01) var haze_scaling: float = 1.0

@export_group("Detail")
## How many times a cell can split. Smallest cell = biggest / 2^max_lod. Wide tubes have bigger cells to start
## with, and add to this by themselves (get_levels()).
@export_range(0, 8) var max_lod: int = 6
## A cell splits when the target is nearer than this many cell widths. Higher = more detail further out.
@export_range(0.8, 4.0) var lod_distance: float = 1.7
## Squares along one side of every cell. A multiple of 16 lets big cells give way in the smallest pieces.
@export_range(8, 128) var cell_resolution: int = 48

@export_group("Streaming")
## The frame rate to protect while cells build. When frames come late, fewer cells are built at
## once and finished ones are added less often. OFF = always build at full speed.
## This does not cap the frame rate: for a steady 30, also set Engine.max_fps to 30.
@export_enum("Off:0", "30 fps:30", "60 fps:60") var target_fps: int = 60
## Most cells built at the same time. 0 = pick from the processor count.
@export var max_jobs: int = 0
## Finished cells added to the scene per frame.
@export_range(1, 32) var cells_per_frame: int = 6
## A cell merges back into its bigger parent only once you are this many times further than
## the distance it split at, so hovering near the boundary does not flicker. 1 = no margin.
@export_range(1.0, 2.0) var merge_margin: float = 1.15
## Cells you move away from are kept, hidden, so coming back shows them at once. A cell is
## dropped once you are this many times further than where it stops being shown.
@export_range(1.0, 10.0) var keep_distance_factor: float = 3.0
## Upper limit on the kept (hidden) cells, in megabytes (an estimate). The furthest go first.
@export var cache_memory_mb: float = 100.0
## Move the world when the target is this far from the scene's origin, along the Way or sideways (0 = never).
## Sideways only happens in tubes wider than twice this.
@export var shift_distance: float = 8192.0
## Move the target back with the world.
@export var move_target_on_shift: bool = true
## Build cells in front of the camera first: straight ahead counts as this many times closer,
## behind as this many times further. 1 = distance only.
@export_range(1.0, 8.0) var view_priority: float = 3.0
## Re-order the waiting cells when the camera turns this many degrees, even standing still.
@export_range(5.0, 90.0) var view_resort_degrees: float = 15.0
## Where only much coarser land shows, cells this many levels above the finest are built first and shown
## until the finest are ready. 0 = no stand-ins.
@export_range(0, 4) var stand_in_levels: int = 1

@export_group("Materials")
## Replaces the built-in ground material. Any material works; see shaders/way_ground.gdshader for
## the vertex data, and shaders/way_light.gdshaderinc for light from the centre line and haze.
@export var ground_material: Material

## How far from the start keep_inside() stops things, in metres. The end cap sets it (set_start()).
var start_margin: float = 0.0
## Set by a WayTrees node under this one.
var trees: WayTrees
## Set by a WayPhysics node under this one.
var physics: WayPhysics
## Set by a WayTowns node under this one.
var towns: WayTowns
## Set by a WayCity under this one.
var city: WayCity
## The gates to other worlds. Set by a WayGates node under this one.
var gates: WayGates
## The sounds, if there are any. Set by WaySound.
var sound: WaySound

const _SHADERS: String = "res://addons/way/shaders/"
# Across each edge of a cell: the start, the far end, the two sides.
const _ACROSS: Array[Vector3i] = [Vector3i(0, 0, -1), Vector3i(0, 0, 1), Vector3i(0, -1, 0), Vector3i(0, 1, 0)]
const _HERE_MS: float = 4.0 # Milliseconds a frame for building cells where there are no threads, at the least,
const _HERE_MS_MOST: float = 10.0 # while frames come on time (see WayPacer),
const _HERE_MS_LOADING: float = 40.0 # and behind a loading screen.
const _MOST_CUTS: int = 4 # A piece is at least a sixteenth of its cell wide.
const _BARE_LATER: float = 2.0 # Cells too big to have trees wait as if they were this many times further away.
const _FINER_LATER: float = 2.0 # The same for cells that only add detail where there are trees, or soon will be.
const TEXTURE_WRAP: float = 1024.0 # Ground and water textures repeat within this many metres.

var _nodes: Dictionary = {} # Vector3i(level, around, along) -> MeshInstance3D, built and in the scene
var _desired: Dictionary = {} # Vector3i -> distance, the cells we want on screen
var _base: Dictionary = {} # Every big cell in range. These are always built and kept as a safety net.
var _stand_ins: Dictionary = {} # Vector3i -> distance: middle-sized cells covering a first build.
# What is drawn, as squares of the cells' grid that together cover the ground exactly once (see _resolve()).
var _cover: Dictionary = {} # Vector3i square -> Vector3i: the cell drawn there. The same, or a bigger one.
var _drawn: Dictionary = {} # Each cell drawn -> which of its pieces (_pieces) are.
var _mixed: Dictionary = {} # Squares only partly covered by a cell bigger than they are.
var _inner: Dictionary = {} # Squares outside _was_split with built cells somewhere inside them.
var _missing: Array[Vector3i] = [] # While planning: squares with nothing built yet to draw there.
var _planned: Array[Vector3i] = [] # While planning: square, cell, square, cell...
var _cache: Dictionary = {} # Vector3i -> MeshInstance3D: cells no longer wanted, kept hidden for reuse.
var _cache_bytes: int = 0
var _cell_bytes: int = 0 # One cell's ground, without its trees.
var _was_split: Dictionary = {} # Cells split on the last selection (for the merge margin).
var _build_count: int = 0
var _eye: Vector3 = Vector3.ZERO # At the last selection: angle, distance from the centre line, along.
var _eye_ground: float = 0.0 # Distance from the centre line to the ground there.
var _queue: Array[Vector3i] = []
var _view_at: Array = [Vector3.ZERO, Vector3.ZERO] # Camera position and direction at the last sort.
var _running: Dictionary = {} # Cells handed to the builders and not collected yet.
var _handoff: Array[Vector3i] = [] # The ones no builder has picked up yet, most urgent first (_mutex).
## Whether there are threads to build on. A web page has them only if the export has Thread Support on, and the site allows it.
static var has_threads: bool = OS.has_feature("threads")

var _placer: WayTreePlacer # Where trees go, for the builders. Null = no trees.
var _edition: int = 0 # Goes up with every replant(): cells made before the last one are old.
var _job: CellJob # The cell being made, where there are no threads.
var _tasks: Array[int] = [] # WorkerThreadPool ids of the builders at work.
var _builders: int = 0 # Builders at work and how many may be: the extra ones stop after their cell (_mutex).
var _builders_allowed: int = 1
var _pacer: WayPacer = WayPacer.new()
var _frame_at: int = 0 # When the last frame started, in microseconds.
var _was_building: bool = false
var _outline_built: bool = false # Every big cell of the first build is in: pacing starts.
var _display_fps: float = 0.0
var _round_wait: int = 0 # Frames until finished cells are added again.
var _results: Array[Dictionary] = []
var _mutex: Mutex = Mutex.new()
var _indices: PackedInt32Array = PackedInt32Array()
var _cuts: int = 0 # Times a cell can be cut in two both ways, to draw only some of its pieces.
var _pieces: Array[PackedByteArray] = [] # The triangles of each piece, as the mesh stores them.
var _all_pieces: PackedByteArray = PackedByteArray() # A one for each.
var _origin: float = 0.0 # How far along the Way the scene's origin is.
var _centre: Vector2 = Vector2.ZERO # Where the centre line is in the scene: its x and y, in whole metres.
var _last_select: Vector3 = Vector3(INF, INF, INF)
var _batch_total: int = 0
var _batch_done: int = 0
var _closing: bool = false
var _size: float = 0.0 # Biggest cell, metres.
var _around: int = 4 # Biggest cells around the tube.
var _levels: int = 6 # Times those can split.
var _radius: float = 0.0
var _materials: Array[ShaderMaterial] = [] # All get the light and haze values.
var _far_ends: Array[MeshInstance3D] = [] # Haze discs closing the view, behind and ahead.
var _light_values: Dictionary = {} # Set by WayLight.
var _opening: float = 0.0 # The opening in the end cap: its radius, how far back it goes,
var _passage: float = 0.0
var _mouth: float = 0.0 # where it begins, and how far out the cap has sloped up to start_margin.
var _brim: float = 0.0
var _gap: Vector4 = Vector4.ZERO # The gap in the line: how far along, half its length, fade, dimming.


# Set up on entering the tree, before the children's _ready(), so they can ask for sizes.
func _enter_tree() -> void:
	if _size > 0.0:
		return
	if settings == null:
		settings = WaySettings.new()
	settings.endless = not end_cap
	settings.gates = null
	for child: Node in get_children(): # They level the land, so it has to know them before it is made.
		if child is WayGates:
			settings.gates = child.make_plan()
	settings.prepare()
	_radius = settings.radius()
	_size = settings.cell_size()
	_around = settings.cells_around()
	_levels = max_lod + settings.get_extra_levels()
	_make_materials()


func _ready() -> void:
	_make_far_ends()
	_make_pieces()
	var vertex_count: int = (cell_resolution + 1) * (cell_resolution + 5)
	_cell_bytes = vertex_count * 76 + _indices.size() * 2
	print("[Way] %.1f km across, %d big cells of %.0f m around, smallest cell %.0f m, view %.0f km" % [
		settings.width / 1000.0, _around, _size, _size / float(1 << _levels), get_view_distance() / 1000.0])


func _exit_tree() -> void:
	_closing = true
	_queue.clear()
	_mutex.lock()
	_handoff.clear()
	_mutex.unlock()
	for task: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()
	_job = null
	_running.clear()


# ---------------------------------------------------------------- public helpers

## Where the centre line is in the scene: its x and y.
func get_centre() -> Vector2:
	return _centre


## The middle of the scene's stretch of the centre line. In a ring or a wheel, its hub, where the light is.
func get_hub() -> Vector3:
	return Vector3(_centre.x, _centre.y, -_origin)


## Up at a scene position: straight towards the centre line. On the line itself it gives the fallback.
func up_at(p: Vector3, fallback: Vector3 = Vector3.UP) -> Vector3:
	return WayFrame.up_at(p, fallback, _centre)


## Angle around the tube of a scene position, from -PI to PI. 0 is the bottom.
func angle_of(p: Vector3) -> float:
	return WayFrame.angle_of(p, _centre)


## Distance of a scene position from the centre line.
func radius_of(p: Vector3) -> float:
	return WayFrame.radius_of(p, _centre)


## The scene position at this angle, distance from the centre line, and scene z.
func point(angle: float, radius: float, z: float) -> Vector3:
	return WayFrame.point(angle, radius, z, _centre)


## The main way to go at this angle: down the Way, or round a ring.
func ahead_at(_angle: float) -> Vector3:
	return Vector3.BACK


## Ground height above the tube wall under a scene position.
func get_height(p: Vector3) -> float:
	return settings.height(angle_of(p), p.z + _origin)


## Metres from a scene position down to the ground.
func get_altitude(p: Vector3) -> float:
	return _radius - get_height(p) - radius_of(p)


## How far along the Way a scene position is.
func get_along(p: Vector3) -> float:
	return p.z + _origin


## How far along the Way the scene's origin is (grows as the world is moved back).
func get_origin() -> float:
	return _origin


## Distance from the centre line to the tube wall.
func get_radius() -> float:
	return _radius


## How many times further than usual you see, because the tube is wide (see haze_scaling).
func get_look_scale() -> float:
	return pow(maxf(_radius * 2.0 / WaySettings.USUAL_WIDTH, 1.0), haze_scaling)


## How far along the Way the ground is really drawn, in metres.
func get_view_distance() -> float:
	return view_distance * get_look_scale()


## How many times the biggest cells can split.
func get_levels() -> int:
	return _levels


## Height above the tube wall of whatever is on top under a scene position: ground or water.
func get_surface_height(p: Vector3) -> float:
	var h: float = get_height(p)
	return maxf(h, settings.water_level) if settings.lakes else h


## Says where the end cap is: how far it reaches into the Way, and the opening in it, if any: its
## radius, how far it goes back behind the start, how far down the Way its mouth is, and the distance
## from the centre line by which the cap has sloped up from there to its full reach.
func set_start(margin: float, opening: float = 0.0, passage: float = 0.0, mouth: float = 0.0, brim: float = 0.0) -> void:
	start_margin = margin
	_opening = opening
	_passage = passage if opening > 0.0 else 0.0
	_mouth = mouth
	_brim = brim


## How far the passage behind the end cap goes back from the start, in metres. 0 = there is none.
func get_passage_length() -> float:
	return _passage


## The least far along the Way that something can be that keeps this many metres off the end cap, if there is one.
func get_first_along(clearance: float = 0.0) -> float:
	return start_margin + clearance if end_cap else -INF


## Scene z where the light, the clouds and the water begin: at the start, or endlessly far back.
func _find_beginning() -> float:
	return -_origin if end_cap else -1.0e9


## Moves a scene position out of the end cap, whichever way is shorter: down the Way, or towards the
## middle of the opening. Anywhere else it stays as it is.
func keep_off_start(p: Vector3, clearance: float) -> Vector3:
	if not end_cap:
		return p
	var along: float = p.z + _origin
	if along >= start_margin + clearance:
		return p
	var r: float = radius_of(p)
	var limit: float = start_margin
	if _opening > 0.0:
		var most: float = maxf(_opening - clearance, 0.0)
		if r < _brim:
			limit = lerpf(_mouth, start_margin, clampf(inverse_lerp(_opening, _brim, r), 0.0, 1.0))
		if r <= most or (along < _mouth + clearance and r - most < limit + clearance - along):
			if r > most:
				p += up_at(p) * (r - most)
			p.z = maxf(p.z, clearance - _passage - _origin)
			return p
	p.z = maxf(p.z, limit + clearance - _origin)
	return p


## Moves a scene position back inside: at least clearance metres above the ground and the water,
## and not in or behind the end cap.
func keep_inside(p: Vector3, clearance: float) -> Vector3:
	p = keep_off_start(p, clearance)
	var most: float = _radius - get_surface_height(p) - clearance
	var r: float = radius_of(p)
	if r > most:
		p += up_at(p) * (r - most)
	return p


## Where something ends up that moved from one place to another in one go: like keep_off_start(), but it cannot get to the other side of something
## thin, which matters where there is glass. The ground does not count.
func stop_move(_from: Vector3, to: Vector3, clearance: float) -> Vector3:
	return keep_off_start(to, clearance)


## The same for someone on foot, by the place of their feet. tall = metres.
func stop_walk(_from: Vector3, to: Vector3, _tall: float) -> Vector3:
	return keep_off_start(to, 0.0)


## Whether there is land under a scene position. Outside a wheel station there is none.
func has_ground(_p: Vector3) -> bool:
	return true


## Slows a move that comes near a limit of the world, before keep_inside() stops it there. The Way has none.
func ease_move(_from: Vector3, to: Vector3, _clearance: float) -> Vector3:
	return to


## How much of the pull towards the ground there is at a scene position, from 0 to 1. In the Way it is all of it, everywhere;
## outside a wheel station there is none, so no way is up.
func get_pull_share(_p: Vector3) -> float:
	return 1.0


## How high above the tube wall you can get at a scene position. INF = no limit, as in the Way. A Ringworld has a roof.
func get_ceiling(_p: Vector3) -> float:
	return INF


## Metres of clear air round a scene position, at least: down to the ground, and in a Ringworld to its walls and roof.
func get_room(p: Vector3) -> float:
	return get_altitude(p)


## A square of solid ground for WayPhysics, not built yet.
func make_ground_tile() -> WayGroundTile:
	return WayGroundTile.new()


## What stands on such squares, for WayPhysics to fill in.
func make_solids() -> WaySolids:
	return WaySolids.new()


## Squares that such a square is cut into, for the smallest cell of land.
func get_ground_squares() -> int:
	return cell_resolution


## Metres to the light that hums, and in the Way to the nearest stretch of it that is lit.
func get_light_distance(p: Vector3) -> float:
	var gap: Vector4 = get_line_gap()
	var dark: float = maxf(gap.y + gap.z * 0.5 - absf(p.z - gap.x), 0.0) * gap.w
	if end_cap:
		dark = maxf(dark, -get_along(p)) # The line begins at the start.
	return Vector2(radius_of(p), dark).length()


## The nearest water, for a world that knows where it is: which way (x, y, z) and how many metres (w). Below 0 metres = WaySound has to look for it.
func find_water(_p: Vector3) -> Vector4:
	return Vector4(0.0, 0.0, 0.0, -1.0)


## What decides where trees go. For WayTrees, which fills it in.
func make_tree_placer() -> WayTreePlacer:
	return WayTreePlacer.new()


## How large clouds and their distances are here, next to those in the Way.
func get_cloud_size() -> float:
	return 1.0


## Metres from the land to the bottom of the clouds, for the height that was asked for.
func fit_cloud_height(height: float) -> float:
	return minf(height, _radius * WayClouds.HIGHEST)


## Gives a material the light and haze values now and whenever they change. Its shader should
## include way_light.gdshaderinc.
func add_material(material: ShaderMaterial) -> void:
	if material != null and not _materials.has(material):
		_materials.append(material)
		push_look()


## Everything given to add_material().
func get_materials() -> Array[ShaderMaterial]:
	return _materials


## WayLight hands over the light line's look here, for the glow in the haze.
func set_light_values(values: Dictionary) -> void:
	_light_values = values
	push_look()


## Dims the centre line, and its glow in the haze, around a place: metres along the Way, half the
## length of the gap, metres over which it fades at each end, and how much is taken away (0 = no gap,
## 1 = dark). There is one gap; WayCity sets it.
func set_line_gap(along: float, half_length: float, fade: float, dimming: float) -> void:
	var gap: Vector4 = Vector4(along, half_length, maxf(fade, 0.01), dimming)
	if gap == _gap:
		return
	_gap = gap
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("line_gap", get_line_gap())


## The gap in the line, placed in the scene: z of its middle, half its length, fade, dimming.
func get_line_gap() -> Vector4:
	return Vector4(_gap.x - _origin, _gap.y, _gap.z, _gap.w)


## Puts a soft round shadow on the land, water, buildings and city below a scene position. There is one,
## for whatever is flown. down = which way it falls, size = metres across at touchdown. It gets wider and
## fainter with height, and is gone at fade_height. Set it every frame while it shows; darkness 0 = none.
func set_blob_shadow(p: Vector3, down: Vector3, size: float, darkness: float, fade_height: float = 200.0, spread: float = 4.0) -> void:
	var at: Vector4 = Vector4(p.x, p.y, p.z, maxf(size * 0.5, 0.01))
	var way_down: Vector4 = Vector4(down.x, down.y, down.z, darkness)
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("blob_at", at)
		m.set_shader_parameter("blob_down", way_down)
		m.set_shader_parameter("blob_fade", Vector2(maxf(fade_height, 1.0), spread))


## Sends the light and haze settings to every material. Call it after changing them while running.
func push_look() -> void:
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("way_radius", _radius)
		m.set_shader_parameter("way_start", -_origin)
		m.set_shader_parameter("way_begins", _find_beginning())
		m.set_shader_parameter("way_centre", _centre)
		m.set_shader_parameter("haze_color", haze_color)
		m.set_shader_parameter("haze_distance", haze_distance * get_look_scale())
		m.set_shader_parameter("haze_curve", haze_curve)
		m.set_shader_parameter("match_desktop", match_desktop_light)
		m.set_shader_parameter("glow_softness", get_look_scale())
		m.set_shader_parameter("view_distance", get_view_distance())
		m.set_shader_parameter("line_gap", get_line_gap())
		for key: String in _light_values:
			m.set_shader_parameter(key, _light_values[key])


## True while cells are still being built.
func is_loading() -> bool:
	return _last_select.x == INF or not _queue.is_empty() or not _running.is_empty()


## How much of the current batch of cells is built, from 0 to 1.
func get_load_progress() -> float:
	if not is_loading():
		return 1.0
	return minf(float(_batch_done) / float(maxi(_batch_total, 1)), 0.99)


func get_cell_count() -> int:
	return _nodes.size()


## Built cells kept hidden for reuse.
func get_cached_count() -> int:
	return _cache.size()


## Estimated memory of the kept cells, in megabytes.
func get_cache_mb() -> float:
	return float(_cache_bytes) / 1048576.0


## How many cells have been built since start-up (reused cells do not count).
func get_build_count() -> int:
	return _build_count


## Makes every cell with trees again, after a change to where trees go or how they are drawn. The old ones stay
## until the new ones are there, so nothing is missing meanwhile.
func replant() -> void:
	_edition += 1
	for key: Vector3i in _cache.keys():
		if _is_old(_cache[key], key):
			_drop_cached(key)
	_last_select = Vector3(INF, INF, INF)


func get_pending_count() -> int:
	return _queue.size() + _running.size()


## How many cells may be built at the same time right now (see target_fps), and at most.
func get_builder_count() -> int:
	return _pacer.builders(get_max_builders())


func get_max_builders() -> int:
	if not has_threads:
		return 1
	return max_jobs if max_jobs > 0 else clampi(OS.get_processor_count() - 2, 1, 6)


## Frames that came late for target_fps while cells were building, since start-up.
func get_late_frame_count() -> int:
	return _pacer.late_frames


# ---------------------------------------------------------------- per frame

func _process(_delta: float) -> void:
	_pace()
	var follow: Node3D = target if target != null else get_viewport().get_camera_3d()
	if follow == null or (trees != null and not trees.is_ready):
		return
	if shift_distance > 0.0:
		_shift_origin(follow)
	var p: Vector3 = follow.global_position
	_push_eye(p)
	for i: int in _far_ends.size():
		var end: float = p.z + get_view_distance() * (1.0 if i == 1 else -1.0)
		_far_ends[i].position = Vector3(_centre.x, _centre.y, end)
		_far_ends[i].visible = not end_cap or end + _origin > 0.0
	if p.distance_to(_last_select) > _size / float(1 << _levels) * 0.35:
		_last_select = p
		# Add finished cells first: _select() then works out what to show once for both.
		_collect(false)
		_select(p)
		_start_jobs()
	else:
		if _queue.size() > 1 and _view_turned():
			_sort_queue()
		_start_jobs()
		_collect(true)


## Measures the last frame and sets how hard to work in this one (see WayPacer).
func _pace() -> void:
	# The real clock: delta is smoothed by Godot, which hides late frames.
	var now: int = Time.get_ticks_usec()
	var frame_ms: float = float(now - _frame_at) / 1000.0
	var first: bool = _frame_at == 0
	_frame_at = now
	_pacer.target_fps = target_fps
	if first or Engine.get_process_frames() % 120 == 0:
		_display_fps = _find_display_fps()
	# The first big cells go at full speed: there is nothing to look at until they are in.
	if not _outline_built:
		_outline_built = not _base.is_empty() and _nodes.has_all(_base.keys())
	elif not first:
		_pacer.update(frame_ms, _was_building, _display_fps)
	_was_building = is_loading()


## The most frames per second the frame cap and the screen allow (0 = no limit).
func _find_display_fps() -> float:
	var most: float = float(Engine.max_fps)
	if DisplayServer.get_name() != "headless" and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		var screen: float = DisplayServer.screen_get_refresh_rate()
		if screen > 0.0:
			most = minf(most, screen) if most > 0.0 else screen
	return most


## Tells the ground and the trees where the target is, for fades that match the choice of cells.
func _push_eye(p: Vector3) -> void:
	var ground: float = maxf(_radius - get_height(p), radius_of(p))
	var wanted: Array[ShaderMaterial] = trees.get_materials().duplicate() if trees != null else ([] as Array[ShaderMaterial])
	if ground_material is ShaderMaterial:
		wanted.append(ground_material)
	for m: ShaderMaterial in wanted:
		m.set_shader_parameter("tree_eye", p)
		m.set_shader_parameter("tree_eye_ground", ground)


## Moves the world so that the target is near the scene's origin again, if it got too far from it: along
## the Way by about 8 km at a time, sideways by whole metres.
func _shift_origin(follow: Node3D) -> void:
	var p: Vector3 = follow.global_position
	var offset: Vector3 = Vector3.ZERO
	if absf(p.z) > shift_distance:
		offset.z = snappedf(p.z, _size / float(1 << settings.get_extra_levels()))
	if Vector2(p.x, p.y).length() > shift_distance:
		offset.x = roundf(p.x)
		offset.y = roundf(p.y)
	if offset == Vector3.ZERO:
		return
	_origin += offset.z
	_centre -= Vector2(offset.x, offset.y)
	# Placed afresh rather than moved, so that nothing adds up over many moves.
	for key: Vector3i in _nodes:
		_nodes[key].position = _cell_place(key)
	for key: Vector3i in _cache:
		_cache[key].position = _cell_place(key)
	if move_target_on_shift:
		follow.global_position -= offset
	_last_select -= offset
	_push_origin()
	origin_shifted.emit(offset)


## Where a cell's node stands in the scene: on the tube wall, at its middle angle and its start.
func _cell_place(key: Vector3i) -> Vector3:
	var size: float = _size / float(1 << key.x)
	return point((float(key.y) + 0.5) * size / _radius, _radius, float(key.z) * size - _origin)


func _push_origin() -> void:
	for m: ShaderMaterial in _materials:
		m.set_shader_parameter("way_start", -_origin)
		m.set_shader_parameter("way_begins", _find_beginning())
		m.set_shader_parameter("way_centre", _centre)
		m.set_shader_parameter("line_gap", get_line_gap())
	if ground_material is ShaderMaterial:
		ground_material.set_shader_parameter("along_wrap", fposmod(_origin, TEXTURE_WRAP))


# ---------------------------------------------------------------- choosing cells

func _select(p: Vector3) -> void:
	_eye = Vector3(angle_of(p), radius_of(p), p.z + _origin)
	_eye_ground = maxf(_radius - get_height(p), _eye.y)
	_desired.clear()
	_base.clear()
	var split_now: Dictionary = {}
	for root: Vector3i in _find_roots():
		_base[root] = true
		_visit(root, split_now)
	_was_split = split_now
	_pick_stand_ins()
	_reuse_cached()
	_queue.clear()
	for wanted: Dictionary in [_desired, _stand_ins, _base]:
		for key: Vector3i in wanted:
			if (_nodes.has(key) and not _is_old(_nodes[key], key)) or _running.has(key) or (wanted != _desired and _desired.has(key)):
				continue
			_queue.append(key)
	_sort_queue()
	var waiting: int = _queue.size() + _running.size()
	if waiting > 0:
		if _batch_done >= _batch_total:
			_batch_done = 0
		_batch_total = _batch_done + waiting
	_resolve()
	_trim_cache()


## Every big cell around the tube, as far as the view goes, and nothing behind an end cap.
func _find_roots() -> Array[Vector3i]:
	var roots: Array[Vector3i] = []
	for l: int in range(settings.first_along(floori((_eye.z - get_view_distance()) / _size)), floori((_eye.z + get_view_distance()) / _size) + 1):
		for a: int in _around:
			roots.append(Vector3i(0, a, l))
	return roots


## Stand-ins for finer cells still to come where only something much coarser is shown: their ancestor at the
## stand-in level, which takes a quarter of the building or less.
func _pick_stand_ins() -> void:
	var old: Dictionary = _stand_ins
	_stand_ins = {}
	var level: int = _stand_in_level()
	if level <= 0:
		return
	for key: Vector3i in _desired:
		if key.x <= level or _nodes.has(key):
			continue
		var k: Vector3i = key
		while k.x > level:
			k = _parent(k)
		# Keep the stand-ins already chosen while their cells are still coming.
		if not _stand_ins.has(k) and (old.has(k) or _shown_level(key) < level - 1):
			_stand_ins[k] = _cell_distance(k)


func _visit(key: Vector3i, split_now: Dictionary) -> void:
	var distance: float = _cell_distance(key)
	# Split at the usual distance; once split, merge back only a little further out.
	var limit: float = _size / float(1 << key.x) * lod_distance * (merge_margin if _was_split.has(key) else 1.0)
	if key.x < _levels and distance < limit:
		split_now[key] = true
		for j: int in 2:
			for i: int in 2:
				_visit(Vector3i(key.x + 1, key.y * 2 + i, key.z * 2 + j), split_now)
	else:
		_desired[key] = distance


## Straight-line distance from the target to the nearest part of a cell.
func _cell_distance(key: Vector3i) -> float:
	var size: float = _size / float(1 << key.x)
	var half: float = size / _radius * 0.5
	var middle: float = (float(key.y) + 0.5) * size / _radius
	var turn: float = maxf(absf(angle_difference(middle, _eye.x)) - half, 0.0)
	var dz: float = _eye.z - clampf(_eye.z, float(key.z) * size, float(key.z + 1) * size)
	return sqrt(maxf(_eye.y * _eye.y + _eye_ground * _eye_ground - 2.0 * _eye.y * _eye_ground * cos(turn), 0.0) + dz * dz)


# ---------------------------------------------------------------- the cell cache

## Brings kept cells that are wanted again back into play (still hidden: _resolve shows them
## when it is their turn).
func _reuse_cached() -> void:
	if _cache.is_empty():
		return
	for wanted: Dictionary in [_desired, _base, _stand_ins]:
		for key: Vector3i in wanted:
			if _nodes.has(key) or not _cache.has(key):
				continue
			_nodes[key] = _cache[key]
			_cache.erase(key)
			_cache_bytes -= _nodes[key].get_meta("bytes")


## Hides a cell that is no longer wanted and keeps it for reuse.
func _retire(key: Vector3i) -> void:
	var cell: MeshInstance3D = _nodes[key]
	_nodes.erase(key)
	cell.visible = false
	if _is_old(cell, key):
		cell.queue_free()
		return
	_cache[key] = cell
	_cache_bytes += cell.get_meta("bytes")


## Drops kept cells once you are far enough away (keep_distance_factor times the distance at
## which each stops being shown), then the furthest ones while over the memory limit.
func _trim_cache() -> void:
	if _cache.is_empty():
		return
	var distances: Dictionary = {}
	for key: Vector3i in _cache.keys():
		var shown_until: float = 2.0 * _size / float(1 << key.x) * lod_distance * merge_margin
		var distance: float = _cell_distance(key)
		if distance > shown_until * maxf(keep_distance_factor, 1.0):
			_drop_cached(key)
		else:
			distances[key] = distance
	var limit: int = int(cache_memory_mb * 1048576.0)
	if _cache_bytes <= limit:
		return
	var order: Array = distances.keys()
	order.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return distances[a] > distances[b])
	for key: Vector3i in order:
		if _cache_bytes <= limit:
			break
		_drop_cached(key)


## Whether a cell was made before the last replant(), and has or should have trees.
func _is_old(cell: MeshInstance3D, key: Vector3i) -> bool:
	return cell.get_meta("edition") != _edition and (cell.has_meta("planted") or _has_trees(key.x))


func _drop_cached(key: Vector3i) -> void:
	var cell: MeshInstance3D = _cache[key]
	_cache.erase(key)
	_cache_bytes -= cell.get_meta("bytes")
	cell.queue_free()


# ---------------------------------------------------------------- build order

## Orders the waiting cells, most urgent last, so pop_back() hands it out. Big cells always
## go first (they are the safety net), then the rest by urgency: distance measured in cell widths,
## shortened for cells in front of the camera and lengthened for those behind it, for cells too big
## to have trees, and for finer cells where trees show already.
func _sort_queue() -> void:
	_view_at = _view()
	var urgency: Dictionary = {}
	var soonest: Dictionary = {} # Piece of a bare cell -> the most urgent cell in it.
	for key: Vector3i in _queue:
		urgency[key] = _urgency(key)
		var piece: Vector3i = _piece_of(key)
		if piece.x >= 0:
			soonest[piece] = minf(soonest.get(piece, INF), urgency[key])
	# A piece only gives way once all in it is built, what is beside and behind you too: one after the other.
	for key: Vector3i in _queue:
		var piece: Vector3i = _piece_of(key)
		if piece.x >= 0:
			urgency[key] = soonest[piece] + urgency[key] * 0.001
	_queue.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return urgency[a] > urgency[b])


## The smallest piece of the bare cell shown now that has to give way before a waiting cell can show. x = -1: none,
## or it is waiting only to add detail.
func _piece_of(key: Vector3i) -> Vector3i:
	var level: int = _shown_level(key)
	if level < 0 and not _nodes.has(_root_of(key)):
		level = 0 # Nothing there yet: its big cell comes first.
	if key.x == 0 or level < 0 or _has_trees(level) or (not _stand_ins.has(key) and _stand_ins.has(_parent(key))):
		return Vector3i(-1, 0, 0)
	var up: int = key.x - level - _cuts
	return Vector3i(key.x - up, key.y >> up, key.z >> up) if up > 0 else key


func _urgency(key: Vector3i) -> float:
	var distance: float = _desired.get(key, _stand_ins.get(key, 0.0))
	if key.x == 0:
		return -3000000.0 + _cell_distance(key) / _size # Nearest first, so the view fills outwards.
	var u: float = distance * float(1 << key.x) / _size * _view_factor(key)
	if trees == null or _stand_ins.has(key):
		return u
	if not _has_trees(key.x):
		return u * _BARE_LATER
	return u * _FINER_LATER if _stand_ins.has(_parent(key)) or _has_trees(_shown_level(key)) else u


## The level stand-ins are built at (0 when there are none).
func _stand_in_level() -> int:
	# At least level 2: a cell is only counted as covering a gap from level 2 down.
	var level: int = maxi(_levels - stand_in_levels, 2)
	return level if stand_in_levels > 0 and level < _levels else 0


## The camera's position (scene) and the way it looks, or a zero direction if there is none.
func _view() -> Array:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return [Vector3.ZERO, Vector3.ZERO]
	return [camera.global_position, -camera.global_transform.basis.z]


func _view_turned() -> bool:
	var now: Array = _view()
	var was: Vector3 = _view_at[1]
	var dir: Vector3 = now[1]
	if dir == Vector3.ZERO or was == Vector3.ZERO:
		return false
	return was.dot(dir) < cos(deg_to_rad(view_resort_degrees))


## 1 / view_priority straight ahead, 1 at the side, view_priority behind.
func _view_factor(key: Vector3i) -> float:
	var dir: Vector3 = _view_at[1]
	if dir == Vector3.ZERO or view_priority <= 1.0:
		return 1.0
	var size: float = _size / float(1 << key.x)
	var centre: Vector3 = point((float(key.y) + 0.5) * size / _radius, _eye_ground, (float(key.z) + 0.5) * size - _origin)
	var to: Vector3 = centre - (_view_at[0] as Vector3)
	if to.length() < size * 0.75:
		return 1.0 / view_priority # The camera is over this cell: it is in view whatever the angle.
	var facing: float = to.normalized().dot(dir)
	return pow(view_priority, -clampf(facing * 1.4, -1.0, 1.0))


static func _parent(key: Vector3i) -> Vector3i:
	return Vector3i(key.x - 1, key.y >> 1, key.z >> 1)


static func _root_of(key: Vector3i) -> Vector3i:
	return Vector3i(0, key.y >> key.x, key.z >> key.x)


# ---------------------------------------------------------------- what is shown

## Decides what is drawn, square by square: the wanted cell where it is built, or else the best there is. An old
## cell stays until everything replacing it is ready. A big, bare cell gives way piece by piece: it is drawn only
## where smaller ones are missing. A cell with trees goes all at once, as its trees cannot be cut. So the
## ground never has a hole and never draws twice, even if flying outruns the builders.
func _resolve() -> void:
	_inner.clear()
	for key: Vector3i in _nodes:
		if _desired.has(key): # What is round those is in _was_split.
			continue
		var k: Vector3i = key
		while k.x > 0:
			k = _parent(k)
			if _inner.has(k) or _was_split.has(k):
				break
			_inner[k] = true
	var before: Array[Vector3i] = _planned
	_planned = []
	for root: Vector3i in _base:
		if _nodes.has(root): # Until then there is nothing to fall back on.
			_plan(root, 0)
	_missing.clear()
	if _planned != before:
		_draw_planned()
	for key: Vector3i in _nodes.keys():
		if _drawn.has(key):
			if trees != null and _desired.has(key):
				trees.update_models(_nodes[key], _desired[key])
		elif not (_desired.has(key) or _base.has(key) or _stand_ins.has(key)):
			_retire(key)


## Switches cells and their pieces on and off as planned.
func _draw_planned() -> void:
	_cover.clear()
	_mixed.clear()
	var was_drawn: Dictionary = _drawn
	_drawn = {}
	for i: int in range(0, _planned.size(), 2):
		var square: Vector3i = _planned[i]
		var key: Vector3i = _planned[i + 1]
		_cover[square] = key
		if square == key:
			_drawn[key] = _all_pieces
			continue
		var k: Vector3i = _parent(square)
		while k.x > key.x and not _mixed.has(k):
			_mixed[k] = true
			k = _parent(k)
		if not _drawn.has(key):
			var none: PackedByteArray = PackedByteArray()
			none.resize(_pieces.size())
			_drawn[key] = none
		_mark_pieces(_drawn[key], key, square)

	for key: Vector3i in was_drawn:
		if not _drawn.has(key) and _nodes.has(key):
			_nodes[key].visible = false
	for key: Vector3i in _drawn:
		var cell: MeshInstance3D = _nodes[key]
		_draw_pieces(cell, _drawn[key])
		cell.visible = true
		if trees != null and cell.has_meta("fresh_rank"):
			trees.first_shown(cell)
	_update_edge_drops()


## Plans what is drawn in a square of the grid. What nothing can be drawn for goes to _missing, for a bigger cell
## to fill in. limit = the finest squares that bigger cell can be cut into.
func _plan(square: Vector3i, limit: int) -> void:
	var built: bool = _nodes.has(square)
	if (built and _desired.has(square)) or not (_was_split.has(square) or _inner.has(square)):
		if built:
			_planned.append(square)
			_planned.append(square)
		else:
			_missing.append(square)
		return
	var cuts: int = _cuts if built and not _has_trees(square.x) else 0
	var planned: int = _planned.size()
	var missing: int = _missing.size()
	for j: int in 2:
		for i: int in 2:
			_plan(Vector3i(square.x + 1, square.y * 2 + i, square.z * 2 + j), square.x + cuts if cuts > 0 else limit)
	if _missing.size() == missing:
		return
	var nothing: bool = planned == _planned.size()
	if built and cuts > 0 and not nothing:
		for i: int in range(missing, _missing.size()):
			_planned.append(_missing[i])
			_planned.append(square)
		_missing.resize(missing)
		return
	if built and not nothing and square.x <= limit and not _nodes[square].visible:
		# Not over smaller cells that show already, if something else can fill in beside them.
		for i: int in range(planned, _planned.size(), 2):
			if _nodes[_planned[i + 1]].visible:
				return
	if built or nothing or square.x >= limit: # The whole square, and nothing smaller in it.
		_planned.resize(planned)
		_missing.resize(missing)
		if built:
			_planned.append(square)
			_planned.append(square)
		else:
			_missing.append(square)


func _has_trees(level: int) -> bool:
	return trees != null and trees.get_placer() != null and trees.get_placer().plants(level)


## Marks the pieces of a cell that lie in a smaller square.
func _mark_pieces(part: PackedByteArray, key: Vector3i, square: Vector3i) -> void:
	var deeper: int = square.x - key.x
	var wide: int = 1 << (_cuts - deeper) # Of the square, in pieces.
	var column: int = (square.y - (key.y << deeper)) * wide
	var row: int = (square.z - (key.z << deeper)) * wide
	for j: int in range(row, row + wide):
		for i: int in range(column, column + wide):
			part[(j << _cuts) + i] = 1


## Leaves out the other pieces of a cell: their triangles become points, which are never drawn.
func _draw_pieces(cell: MeshInstance3D, part: PackedByteArray) -> void:
	if cell.get_meta("pieces", _all_pieces) == part:
		return
	cell.set_meta("pieces", part)
	var indices: PackedByteArray = PackedByteArray()
	for i: int in part.size():
		if part[i] == 1:
			indices.append_array(_pieces[i])
	indices.resize(_indices.size() * 2) # The rest is 0.
	RenderingServer.mesh_surface_update_index_region(cell.mesh.get_rid(), 0, 0, indices)


## The level of the cell shown in a square: the square's own or coarser. -1 = none, or finer ones.
func _shown_level(square: Vector3i) -> int:
	var k: Vector3i = square
	while not _cover.has(k):
		if k.x == 0:
			return -1
		k = _parent(k)
	return _cover[k].x


## Tells each shown cell how many levels coarser the shown cell across each of its edges is
## (0 when it is the same size or finer), so the ground shader can bend the edge onto it.
func _update_edge_drops() -> void:
	for key: Vector3i in _drawn:
		var cell: MeshInstance3D = _nodes[key]
		var drops: Vector4i = Vector4i(_edge_drops(key, 0), _edge_drops(key, 1), _edge_drops(key, 2), _edge_drops(key, 3))
		if cell.get_meta("edge_drop", Vector4i.ZERO) != drops:
			cell.set_meta("edge_drop", drops)
			cell.set_instance_shader_parameter("edge_drop", drops)


## For one edge (0: start, 1: far end, 2 and 3: the two sides): 8 numbers of 4 bits, one for each eighth of it.
func _edge_drops(key: Vector3i, e: int) -> int:
	var next: Vector3i = key + _ACROSS[e]
	next.y = posmod(next.y, _around << key.x) # The tube meets itself.
	if _cover.has(next):
		return 0x11111111 * mini(key.x - _cover[next].x, WayCellBuilder.MAX_EDGE_DROP)
	if not _mixed.has(next):
		return 0x11111111 * _drop(key.x, _shown_level(next))
	# Smaller cells there, and pieces of a bigger one.
	var drops: int = 0
	for part: int in WayCellBuilder.EDGE_PARTS:
		var in_y: int = part if e < 2 else (7 if e == 2 else 0)
		var in_z: int = part if e >= 2 else (7 if e == 0 else 0)
		drops |= _drop(key.x, _shown_level(Vector3i(key.x + 3, next.y * 8 + in_y, next.z * 8 + in_z))) << (part * 4)
	return drops


## How many levels coarser the cell across an edge is, where it is.
func _drop(level: int, across: int) -> int:
	return clampi(level - across, 0, WayCellBuilder.MAX_EDGE_DROP) if across >= 0 else 0


# ---------------------------------------------------------------- building cells

func _start_jobs() -> void:
	var limit: int = get_builder_count()
	_placer = trees.get_placer() if trees != null else null
	if not has_threads:
		_build_here()
		return
	for i: int in range(_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_tasks[i])
			_tasks.remove_at(i)
	# Keep one spare cell per builder, so a builder that finishes goes straight on to the next
	# instead of idling until the next frame. No more than that: the queue is re-sorted as you move.
	_mutex.lock()
	_builders_allowed = limit
	while _handoff.size() < limit and not _queue.is_empty():
		var key: Vector3i = _queue.pop_back()
		_running[key] = true
		_handoff.append(key)
	var wanted: int = mini(limit, _tasks.size() + _handoff.size())
	_builders += maxi(wanted - _tasks.size(), 0)
	_mutex.unlock()
	# High priority: Godot only lets low-priority tasks use 30% of its worker threads. The limit
	# above is what leaves processor time for the game.
	while _tasks.size() < wanted:
		_tasks.append(WorkerThreadPool.add_task(_build_waiting, true, "Way cells"))


## Without threads, as on most web pages: builds cells here, a few milliseconds a frame, so that flying stays smooth: more while frames
## come on time, or land would fall behind in fast flight. The first ones, and all of them behind a loading screen, get the most, as there is nothing to look at yet.
func _build_here() -> void:
	var most: float = lerpf(_HERE_MS, _HERE_MS_MOST, _pacer.effort) if target_fps > 0 and _outline_built else _HERE_MS_LOADING
	var until: int = Time.get_ticks_usec() + roundi(most * 1000.0)
	while Time.get_ticks_usec() < until:
		if _job == null:
			if _queue.is_empty():
				return
			var key: Vector3i = _queue.pop_back()
			_running[key] = true
			_job = _begin_cell(key)
			if _job == null: # Can't be done in steps.
				var made: Dictionary = _build_cell(key)
				made.edition = _edition
				_results.append(made)
			else:
				_job.edition = _edition
		elif _job.step():
			_job.result.edition = _job.edition
			_results.append(_job.result)
			_job = null


## Something that makes a cell in small steps, for _build_here(). null = _build_cell() makes it in one go.
func _begin_cell(key: Vector3i) -> CellJob:
	return _LandJob.new(WayCellBuilder.Job.new(settings, key, cell_resolution, _indices, ground_material, _placer))


## A cell being made bit by bit. step() does a little more, and says true once `result` is what _build_cell() gives.
class CellJob:
	var result: Dictionary = {}
	var edition: int = 0

	func step() -> bool:
		return true


class _LandJob extends CellJob:
	var _land: WayCellBuilder.Job

	func _init(land: WayCellBuilder.Job) -> void:
		_land = land

	func step() -> bool:
		if _land.step():
			result = _land.result
			return true
		return false


## One builder, on a worker thread: builds the handed-over cells until there are none left, or
## until there are more builders than allowed.
func _build_waiting() -> void:
	while true:
		_mutex.lock()
		var waiting: bool = not _closing and not _handoff.is_empty() and _builders <= _builders_allowed
		var key: Vector3i = _handoff.pop_front() if waiting else Vector3i.ZERO
		if not waiting:
			_builders -= 1
		_mutex.unlock()
		if not waiting:
			return
		var edition: int = _edition # Before it starts: if trees change meanwhile, the cell is old.
		var result: Dictionary = _build_cell(key)
		result.edition = edition
		_mutex.lock()
		_results.append(result)
		_mutex.unlock()


## Makes one cell, on a worker thread: its key, mesh and trees.
func _build_cell(key: Vector3i) -> Dictionary:
	return WayCellBuilder.build(settings, key, cell_resolution, _indices, ground_material, _placer)


## Adds finished cells to the scene. show_now = false leaves what is shown to a _select() that
## follows in the same frame.
func _collect(show_now: bool) -> void:
	if _round_wait > 0:
		_round_wait -= 1
		return
	_mutex.lock()
	var take: int = mini(cells_per_frame, _results.size())
	@warning_ignore("shadowed_variable_base_class")
	var ready: Array[Dictionary] = _results.slice(0, take)
	_results = _results.slice(take)
	_mutex.unlock()
	if ready.is_empty():
		return
	_round_wait = _pacer.frames_per_round() - 1
	var swapped: bool = false
	for r: Dictionary in ready:
		var key: Vector3i = r.key
		_running.erase(key)
		_batch_done += 1
		_build_count += 1
		var old: MeshInstance3D = _nodes.get(key)
		if _cache.has(key) or (old != null and not _is_old(old, key)):
			continue
		_add_cell(key, r.mesh, r.trees)
		_nodes[key].set_meta("edition", r.edition)
		if _is_old(_nodes[key], key):
			_last_select = Vector3(INF, INF, INF) # It has to be asked for again.
		if old != null:
			_take_over(key, old)
			swapped = true
		if not (_desired.has(key) or _base.has(key) or _stand_ins.has(key)):
			_retire(key) # Arrived after it stopped being wanted: keep it for later.
	if swapped:
		_update_edge_drops()
	if show_now:
		_resolve()
		_trim_cache()
	progress.emit(_batch_done, _batch_total)


## Puts a cell that was made again in the place of the old one, showing just as much of it.
func _take_over(key: Vector3i, old: MeshInstance3D) -> void:
	var cell: MeshInstance3D = _nodes[key]
	cell.visible = old.visible
	if old.visible and cell.has_meta("fresh_rank"):
		cell.remove_meta("fresh_rank") # Its trees were there already.
	if _drawn.has(key):
		_draw_pieces(cell, _drawn[key])
	old.visible = false
	old.queue_free()


func _add_cell(key: Vector3i, mesh: Mesh, planted: Array[PackedFloat32Array]) -> void:
	var angle: float = (float(key.y) + 0.5) * _size / float(1 << key.x) / _radius
	var cell: MeshInstance3D = MeshInstance3D.new()
	cell.mesh = mesh
	cell.transform = Transform3D(WayFrame.basis_at(angle), _cell_place(key))
	cell.visible = false
	# Light comes from straight overhead everywhere, so the ground never shades itself, and the
	# ground overhead must not shade the ground below.
	cell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bytes: int = _cell_bytes
	if trees != null and not planted.is_empty():
		bytes += trees.attach(cell, key.x, planted, _fresh_rank(key))
	cell.set_meta("bytes", bytes)
	add_child(cell)
	_nodes[key] = cell


## Which of a new cell's trees are new compared with what is on screen now: trees ranked at or
## above the returned value. Splitting from a bigger cell: the ones that cell lacked. Merging
## from smaller cells: none (2.0). Nothing there before: all of them (0.0).
func _fresh_rank(key: Vector3i) -> float:
	var level: int = _shown_level(key)
	if level >= 0:
		return trees.rank_missing_from(level)
	for other: Vector3i in _nodes:
		var finer: int = other.x - key.x
		if finer > 0 and trees.get_placer().plants(other.x) and _nodes[other].visible and Vector3i(key.x, other.y >> finer, other.z >> finer) == key:
			return 2.0
	return 0.0


# ---------------------------------------------------------------- one-off setup

## The triangles of a cell, in as many pieces as its squares allow.
func _make_pieces() -> void:
	while _cuts < _MOST_CUTS and cell_resolution % (2 << _cuts) == 0:
		_cuts += 1
	for piece: PackedInt32Array in WayCellBuilder.make_pieces(cell_resolution, _cuts):
		_indices.append_array(piece)
		var bytes: PackedByteArray = PackedByteArray() # A cell has few enough points for Godot to keep 16-bit numbers.
		bytes.resize(piece.size() * 2)
		for i: int in piece.size():
			bytes.encode_u16(i * 2, piece[i])
		_pieces.append(bytes)
	_all_pieces.resize(_pieces.size())
	_all_pieces.fill(1)


func _make_materials() -> void:
	if ground_material == null:
		var grey: NoiseTexture2D = NoiseTexture2D.new()
		grey.width = 256
		grey.height = 256
		grey.seamless = true
		grey.generate_mipmaps = true
		var grey_noise: FastNoiseLite = FastNoiseLite.new()
		grey_noise.frequency = 0.03
		grey_noise.fractal_octaves = 4
		grey.noise = grey_noise
		var bumps: NoiseTexture2D = grey.duplicate()
		bumps.as_normal_map = true
		bumps.bump_strength = 6.0
		var m: ShaderMaterial = ShaderMaterial.new()
		m.shader = load(_SHADERS + "way_ground.gdshader")
		m.set_shader_parameter("detail_noise", grey)
		m.set_shader_parameter("detail_normal", bumps)
		ground_material = m
	if ground_material is ShaderMaterial:
		# Stretch the textures a touch so a whole number of them fits around the tube.
		var fit: float = maxf(roundf(TAU * _radius / TEXTURE_WRAP), 1.0) * TEXTURE_WRAP / (TAU * _radius)
		ground_material.set_shader_parameter("around_fit", fit)
		add_material(ground_material)
		WayFields.new(settings).apply(ground_material)
		ground_material.set_shader_parameter("water_height", settings.water_level if settings.lakes else -10000.0)
		ground_material.set_shader_parameter("snow", 1.0 if settings.snow else 0.0)
		ground_material.set_shader_parameter("tree_line", settings.tree_line)
		ground_material.set_shader_parameter("town_grid", Vector3(settings.town_block.x, settings.town_block.y, settings.street_width))
	_push_origin()


## Two discs of plain haze at the end of the view, so the drawn ground never ends in a hole,
## whatever background the scene's WorldEnvironment has.
func _make_far_ends() -> void:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(_SHADERS + "way_far_end.gdshader")
	add_material(m)
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * _radius * 2.1
	quad.material = m
	for i: int in 2:
		var disc: MeshInstance3D = MeshInstance3D.new()
		disc.mesh = quad
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(disc)
		_far_ends.append(disc)
