class_name WayLoadingScreen
extends CanvasLayer
## Covers the scene with a picture, a progress bar and what is being made, until everything around
## the camera is finished. Then it fades away and removes itself. Put it anywhere in a scene with a
## WayWorld; without it the scene shows at once and fills in as you watch.
##
## Meanwhile the game is paused, apart from the WayWorld and what is being made under it, and 3D is
## switched off to leave more time for the builders. Then the finished scene is drawn behind the cover,
## first one kind of thing at a time, because each brings shaders to compile and all at once would freeze
## a web page for seconds, and then whole for a moment, so trees fade in and the clouds settle out of sight.
##
## In the Compatibility renderer, which web pages use, one of everything is drawn there first, tiny, also what you only meet later (the glider,
## trees close by), so that their shaders don't hold up the game, and the cover stays until the frames are steady.
##
## To show it before there is a world (see demo/world_opener.gd), set `standby`, and call begin() later.
##
## With a `tunnel` it is the way through a gate instead: the light closes round the view of the other world, which then waits
## at the far end, a little nearer the further along everything is, and at last opens onto the finished scene.

## Sent when everything is ready, as the screen starts to fade and the game starts.
signal finished

@export var way: WayWorld
## Fitted to the window, with the background around it. Empty = only the bar.
@export var picture: Texture2D
@export var background: Color = Color.BLACK
@export var bar_color: Color = Color.WHITE
## Seconds the screen takes to fade away. 0 = at once.
@export_range(0.0, 5.0, 0.1) var fade_time: float = 0.8
## Frames of the finished scene drawn behind the screen before it goes.
@export_range(1, 300) var settle_frames: int = 40

## In the Compatibility renderer: seconds without a frame that stands out before the screen goes, and the most it waits for that.
@export_range(0.0, 5.0, 0.1) var steady_time: float = 1.0
@export_range(0.0, 20.0, 0.5) var steady_most: float = 5.0

## A material with way_tunnel.gdshader, to show that instead of the picture and the bar. Set it before adding this to the scene.
var tunnel: ShaderMaterial
## The fewest seconds it stays.
var least_time: float = 0.0
## Set before adding it to the scene: only the picture and "Getting ready" show, until begin().
var standby: bool = false

const _SETTLE_TIME: float = 0.6 # Seconds, at least: new trees take 0.35 to fade in.
const _SLOWEST: int = 8 # How many of the slowest to show are printed.
const _CATCH_UP: float = 8.0 # How quickly the bar moves to where it should be.
const CLOSE_TIME: float = 0.7 ## Seconds in which the tunnel closes round the view.
const OPEN_TIME: float = 1.1 ## And opens again.
const _HOLE: Vector2 = Vector2(0.1, 0.2) # The far end's radius as things start and when all is done, as a share of the height.

var _cover: Control
var _time: float = 0.0 # Seconds it has been there.
var _hole: float = 1.5 # The far end of the tunnel now.
var _bar: ColorRect
var _track: ColorRect
var _label: Label
var _trees: WayTrees
var _towns: Node3D # WayTowns or WayWheelHomes.
var _cap: WayEndCap
var _clouds: WayClouds
var _sky: WayWheelSky
var _progress: float = 0.0
var _shown: float = 0.0 # What the bar shows, on its way to _progress.
var _parts: Array = [] # What is left to show for the first time: [how to show it, ...] for each kind of thing.
var _part_count: int = -1 # Below 0 = not sorted out yet.
var _settled: int = 0 # Frames of the finished scene so far, and seconds.
var _settled_time: float = 0.0
var _steady: float = 0.0 # Seconds without a long frame, and seconds waited for that.
var _steady_waited: float = 0.0
var _usual: float = 0.0 # Seconds a frame takes.
var _careful: bool = false # The Compatibility renderer: shaders are only made when they are first drawn.
var _stand_ins: Array[Node3D] = [] # What is drawn tiny.
var _doing: String = "" # The step that is on, when it began, and how long each kind of thing took to show: [seconds, kind].
var _doing_since: int = 0
var _took: Array[Array] = []
var _painting: String = "" # The kind that was shown last, and since when.
var _painting_since: int = 0
var _part_names: Array[String] = [] # For each of _parts.
var _holding: bool = false # The game is held back.
var _was_paused: bool = false
var _was_3d_off: bool = false
var _was_fps: int = 0
var _was_modes: Dictionary = {} # Node -> its process_mode.


func _ready() -> void:
	if way == null and not standby:
		push_warning("WayLoadingScreen: set `way` to the WayWorld to wait for.")
		queue_free()
		return
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_cover()
	if not standby:
		begin(way)


## Starts waiting for a world that is in the scene.
func begin(world: WayWorld) -> void:
	way = world
	standby = false
	for child: Node in way.get_children():
		if child is WayTrees:
			_trees = child
		elif child is WayTowns or child is WayWheelHomes:
			_towns = child
		elif child is WayEndCap:
			_cap = child
		elif child is WayClouds:
			_clouds = child
		elif child is WayWheelSky:
			_sky = child
	_careful = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_hold()


func _exit_tree() -> void:
	_release()


## How far along everything is, from 0 to 1.
func get_progress() -> float:
	return _progress


# ---------------------------------------------------------------- holding the game back

func _hold() -> void:
	_holding = true
	_was_paused = get_tree().paused
	_was_3d_off = get_viewport().disable_3d
	_was_fps = way.target_fps
	_set_mode(way, Node.PROCESS_MODE_ALWAYS)
	# These have nothing to make that is worth waiting for, and would start the game early.
	for child: Node in way.get_children():
		if (child is WayPhysics or child is WaySound or child is WayCity) and child.process_mode == Node.PROCESS_MODE_INHERIT:
			_set_mode(child, Node.PROCESS_MODE_PAUSABLE)
	get_tree().paused = true
	get_viewport().disable_3d = true
	way.target_fps = 0 # No frame rate to protect: build at full speed.


func _release() -> void:
	if not _holding:
		return
	_holding = false
	while not _parts.is_empty():
		_show_part()
	_drop_stand_ins()
	get_tree().paused = _was_paused
	get_viewport().disable_3d = _was_3d_off
	if is_instance_valid(way):
		way.target_fps = _was_fps
	for node: Variant in _was_modes:
		if is_instance_valid(node):
			node.process_mode = _was_modes[node]
	_was_modes.clear()


func _set_mode(node: Node, mode: Node.ProcessMode) -> void:
	_was_modes[node] = node.process_mode
	node.process_mode = mode


# ---------------------------------------------------------------- showing things for the first time

## Hides everything, sorted by what draws it: things with the same shaders come back together.
func _sort_parts() -> void:
	var kinds: Dictionary = {}
	for node: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var thing: GeometryInstance3D = node
		if thing.layers == 0 or not thing.is_visible_in_tree() or (_clouds != null and _clouds.is_ancestor_of(thing)):
			continue
		var kind: String = _kind_of(thing)
		if not kinds.has(kind):
			kinds[kind] = []
		kinds[kind].append(thing.set.bind(&"layers", thing.layers))
		thing.layers = 0
	if _clouds != null and _clouds.enabled and _clouds.visible: # Last to come back: they are drawn over the rest.
		_clouds.visible = false
		_parts.append([_clouds.set.bind(&"visible", true)])
		_part_names.append("clouds")
	_parts.append_array(kinds.values())
	for kind: String in kinds:
		_part_names.append(_name_of(kind))
	if _careful:
		_add_stand_ins()
	_part_count = _parts.size()


## Adds a tiny one of everything that has a shader of its own: also what does not show from here. That is what is hidden, such as
## the glider, what is behind the camera, and materials that the world's own nodes have ready, such as those of trees close by.
func _add_stand_ins() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var seen: Dictionary[String, bool] = {}
	for node: Node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		if _clouds != null and _clouds.is_ancestor_of(node):
			continue
		var mesh: Mesh = null
		var many: MultiMesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh != null:
			many = node.multimesh
			mesh = many.mesh
		if node.material_override != null:
			_add_stand_in(camera, seen, node.material_override, node is MultiMeshInstance3D, many)
		elif mesh != null:
			for i: int in mesh.get_surface_count():
				var own: Material = node.get_active_material(i) if node is MeshInstance3D else null
				_add_stand_in(camera, seen, own if own != null else mesh.surface_get_material(i), many != null, many)
	if _towns is WayTowns: # There may be no town near yet.
		_add_stand_in(camera, seen, _towns.building_material, true)
		_add_stand_in(camera, seen, _towns.plinth_material, false)
	if _trees != null:
		for material: ShaderMaterial in _trees.get_materials():
			_add_stand_in(camera, seen, material, true)


## many = drawn by a MultiMesh, which needs shaders of its own, also for what it holds: as `like` does.
func _add_stand_in(camera: Camera3D, seen: Dictionary[String, bool], material: Material, many: bool, like: MultiMesh = null) -> void:
	if material == null:
		return
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3.ONE * 0.02
	var thing: GeometryInstance3D
	var says: String = "one"
	if many:
		var one: MultiMesh = MultiMesh.new()
		one.transform_format = MultiMesh.TRANSFORM_3D
		one.use_colors = like == null or like.use_colors
		one.use_custom_data = like == null or like.use_custom_data
		one.mesh = box
		one.instance_count = 1
		one.set_instance_transform(0, Transform3D.IDENTITY)
		if one.use_colors:
			one.set_instance_color(0, Color.WHITE)
		thing = MultiMeshInstance3D.new()
		(thing as MultiMeshInstance3D).multimesh = one
		says = "many %s %s" % [one.use_colors, one.use_custom_data]
	else:
		thing = MeshInstance3D.new()
		(thing as MeshInstance3D).mesh = box
	thing.material_override = material
	var kind: String = _kind_of(thing)
	if seen.has(kind + says):
		thing.free()
		return
	seen[kind + says] = true
	thing.position = Vector3(0.0, 0.0, -camera.near * 2.0 - 1.0)
	thing.custom_aabb = AABB(Vector3.ONE * -1.0, Vector3.ONE * 2.0) # The shader may move its points.
	_stand_ins.append(thing)
	_parts.append([camera.add_child.bind(thing)])
	_part_names.append(_name_of(kind))


func _drop_stand_ins() -> void:
	for thing: Node3D in _stand_ins:
		if is_instance_valid(thing):
			thing.free()
	_stand_ins.clear()


func _show_part() -> void:
	_note_painted()
	_painting = _part_names.pop_back()
	@warning_ignore("shadowed_variable_base_class")
	for show: Callable in _parts.pop_back():
		if show.is_valid():
			show.call()


## What a kind is called in the timings.
static func _name_of(kind: String) -> String:
	var says: PackedStringArray = []
	for part: String in kind.split(" ", false):
		var shader: Shader = instance_from_id(int(part)) as Shader if part.is_valid_int() else null
		says.append(shader.resource_path.get_file() if shader != null else ("a plain material" if part.contains("-") else part))
	return " ".join(says)


## Keeps how long the kind of thing that was shown last took, up to now.
func _note_painted() -> void:
	var now: int = Time.get_ticks_usec()
	if _painting != "":
		_took.append([float(now - _painting_since) / 1000.0, _painting])
	_painting = ""
	_painting_since = now


## Prints the step that has just ended.
func _note_step(doing: String) -> void:
	if doing == _doing:
		return
	if _doing != "":
		WayTimings.note_step(_doing, _doing_since)
	if _doing == "Painting the scene":
		_took.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for one: Array in _took.slice(0, _SLOWEST):
			WayTimings.note("  slow to show: %s, %.0f ms" % [one[1], one[0]])
	_doing = doing
	_doing_since = Time.get_ticks_usec()


## Whether no frame has stood out for a while, or that takes too long. Against the usual frame, so that a slow machine is not kept waiting.
func _is_steady(delta: float) -> bool:
	if not _careful or steady_time <= 0.0:
		return true
	_steady_waited += delta
	if _usual <= 0.0:
		_usual = delta
	_steady = 0.0 if delta > _usual * 2.0 + 0.02 else _steady + delta
	_usual = lerpf(_usual, delta, 0.1)
	return _steady >= steady_time or _steady_waited >= steady_most


static func _kind_of(thing: GeometryInstance3D) -> String:
	var materials: Array[Material] = [thing.material_override]
	if thing.material_override == null:
		var mesh: Mesh = null
		if thing is MeshInstance3D:
			mesh = thing.mesh
		elif thing is MultiMeshInstance3D and thing.multimesh != null:
			mesh = thing.multimesh.mesh
		if mesh != null:
			materials.clear()
			for i: int in mesh.get_surface_count():
				var own: Material = thing.get_active_material(i) if thing is MeshInstance3D else null
				materials.append(own if own != null else mesh.surface_get_material(i))
	var kind: String = thing.get_class()
	for m: Material in materials:
		if m is ShaderMaterial and m.shader != null:
			kind += " %d" % m.shader.get_instance_id()
		elif m is BaseMaterial3D:
			kind += " %d-%d-%d" % [m.transparency, m.shading_mode, m.cull_mode]
	return kind


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	_time += delta
	if tunnel != null:
		_move_tunnel(minf(delta, 0.05)) # A late frame must not make it jump.
	if standby:
		return
	if not _holding:
		_fade(delta)
		return
	if way.target == null and get_viewport().get_camera_3d() == null:
		push_warning("WayLoadingScreen: there is no camera, so nothing to build the land around.")
		_finish()
		return
	_progress = maxf(_progress, _measure(delta))
	_shown = lerpf(_shown, _progress, 1.0 - exp(-delta * _CATCH_UP))
	_bar.anchor_right = lerpf(_track.anchor_left, _track.anchor_right, _shown)
	if _settled >= settle_frames and _settled_time >= _SETTLE_TIME and _is_steady(delta) and _time >= least_time:
		_finish()


## Works out how far along everything is, and says what is being made.
func _measure(delta: float) -> float:
	var trees: float = _trees.get_load_progress() if _trees != null else 1.0
	var land: float = way.get_load_progress()
	var towns: float = _towns.get_load_progress() if _towns != null else 1.0
	var cap: bool = _cap == null or not _cap.is_loading()
	var sky: bool = _sky == null or not _sky.is_loading()
	var painted: float = 0.0
	var settled: float = 0.0
	if trees >= 1.0 and land >= 1.0 and towns >= 1.0 and cap and sky:
		if _part_count < 0:
			_sort_parts()
			get_viewport().disable_3d = _was_3d_off
		elif not _parts.is_empty():
			_show_part()
		else:
			if _settled == 0:
				_note_painted()
				_drop_stand_ins()
			_settled += 1
			_settled_time += delta
			settled = minf(float(_settled) / float(settle_frames), 1.0)
		painted = 1.0 - float(_parts.size()) / float(maxi(_part_count, 1))
	var doing: String = "Getting ready"
	if trees < 1.0:
		doing = "Preparing the trees"
	elif land < 1.0:
		doing = "Shaping the landscape"
	elif towns < 1.0:
		doing = "Building the towns"
	elif not cap:
		doing = "Carving the end cap"
	elif not sky:
		doing = "Painting the planet"
	elif painted < 1.0:
		doing = "Painting the scene"
	elif _clouds != null and _clouds.enabled:
		doing = "Gathering the clouds"
	_note_step(doing)
	# Shares of the bar, by roughly how long each takes. What is left out takes no share.
	var parts: Array[Vector2] = [Vector2(land, 0.4), Vector2(painted, 0.15), Vector2(settled, 0.05)]
	if _trees != null and _trees.get_placer() != null:
		parts.append(Vector2(trees, 0.3))
	if _towns != null:
		parts.append(Vector2(towns, 0.1))
	var done: float = 0.0
	var all: float = 0.0
	for part: Vector2 in parts:
		done += part.x * part.y
		all += part.y
	_label.text = "%s   %d%%" % [doing, roundi(maxf(done / all, _progress) * 100.0)]
	return done / all


func _finish() -> void:
	_note_step("")
	WayTimings.play(get_tree())
	_release()
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished.emit()
	if fade_time <= 0.0 and tunnel == null:
		queue_free()


## Takes the tunnel along by one frame.
func _move_tunnel(delta: float) -> void:
	var time: float = tunnel.get_shader_parameter("time")
	tunnel.set_shader_parameter("time", time + delta)
	var wide: float = _cover.size.x / maxf(_cover.size.y, 1.0)
	var most: float = Vector2(wide, 1.0).length() * 0.5 + 0.05 # Out of the picture.
	if not standby and not _holding: # Everything is ready: out into the open.
		tunnel.set_shader_parameter("open", 1.0)
		_hole = minf(_hole * exp(delta / OPEN_TIME * log(most / _HOLE.x)), most)
		if _hole >= most:
			queue_free()
	else:
		_hole = maxf(_hole * exp(-delta / CLOSE_TIME * log(most / _HOLE.x)), lerpf(_HOLE.x, _HOLE.y, _shown))
	tunnel.set_shader_parameter("hole", _hole)


func _fade(delta: float) -> void:
	if tunnel != null:
		return # _move_tunnel() does it.
	# A late frame must not skip the fade.
	_cover.modulate.a -= minf(delta, 0.05) / maxf(fade_time, 0.01)
	if _cover.modulate.a <= 0.0:
		queue_free()


# ---------------------------------------------------------------- one-off setup

func _make_cover() -> void:
	_cover = Control.new()
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_cover)
	var back: ColorRect = ColorRect.new()
	back.color = background
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.add_child(back)
	if tunnel != null:
		back.color = Color.WHITE
		back.material = tunnel
	elif picture != null:
		var image: TextureRect = TextureRect.new()
		image.texture = picture
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.set_anchors_preset(Control.PRESET_FULL_RECT)
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cover.add_child(image)
	_track = _make_strip(Color(bar_color, bar_color.a * 0.2))
	_bar = _make_strip(bar_color)
	_bar.anchor_right = _bar.anchor_left
	_label = Label.new()
	_label.text = "Getting ready"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.anchor_right = 1.0
	_label.anchor_top = 0.83
	_label.anchor_bottom = 0.83
	_label.add_theme_color_override("font_color", bar_color)
	_cover.add_child(_label)
	for part: Control in [_track, _bar, _label]:
		part.visible = tunnel == null
	_cover.resized.connect(_fit_label)
	_fit_label()


func _make_strip(color: Color) -> ColorRect:
	var strip: ColorRect = ColorRect.new()
	strip.color = color
	strip.anchor_left = 0.3
	strip.anchor_right = 0.7
	strip.anchor_top = 0.8
	strip.anchor_bottom = 0.808
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.add_child(strip)
	return strip


func _fit_label() -> void:
	_label.add_theme_font_size_override("font_size", maxi(roundi(_cover.size.y * 0.028), 12))
