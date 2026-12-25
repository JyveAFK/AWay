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
## To show it before there is a world (see demo/title.gd), set `standby`, and call begin() later.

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

## Set before adding it to the scene: only the picture and "Getting ready" show, until begin().
var standby: bool = false

const _SETTLE_TIME: float = 0.6 # Seconds, at least: new trees take 0.35 to fade in.
const _CATCH_UP: float = 8.0 # How quickly the bar moves to where it should be.

var _cover: Control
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
	_parts.append_array(kinds.values())
	_part_count = _parts.size()


func _show_part() -> void:
	@warning_ignore("shadowed_variable_base_class")
	for show: Callable in _parts.pop_back():
		if show.is_valid():
			show.call()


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
	if _settled >= settle_frames and _settled_time >= _SETTLE_TIME:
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
	_release()
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished.emit()
	if fade_time <= 0.0:
		queue_free()


func _fade(delta: float) -> void:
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
	if picture != null:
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
