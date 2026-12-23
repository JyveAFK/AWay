extends Control
## The title page: the project's name, the seed, clouds and trees on or off, and Start. It is small, so it
## shows almost at once. Start puts the loading screen up, opens the main scene with these choices, and
## leaves the rest to the loading screen.

## The scene to open. It needs a WayWorld called Way.
@export_file("*.tscn") var main_scene: String = "res://demo/demo.tscn"
@export var loading_scene: PackedScene
## Where the seed shown at first comes from.
@export var settings: WaySettings

@onready var _name: Label = %Name
@onready var _seed: SpinBox = %Seed
@onready var _clouds: CheckBox = %Clouds
@onready var _trees: CheckBox = %Trees
@onready var _start: Button = %Start


func _ready() -> void:
	_name.text = ProjectSettings.get_setting("application/config/name")
	if settings != null:
		_seed.value = settings.seed
	_start.pressed.connect(start)
	resized.connect(_fit)
	_fit()
	_start.grab_focus()


## Opens the main scene. Done once the loading screen has taken over.
func start() -> void:
	if _start.disabled:
		return
	_start.disabled = true
	_seed.apply() # A number still being typed counts.
	var loading: WayLoadingScreen = loading_scene.instantiate()
	loading.standby = true
	get_tree().root.add_child(loading)
	for i: int in 2: # Let it show before the work starts.
		await get_tree().process_frame
	ResourceLoader.load_threaded_request(main_scene)
	while ResourceLoader.load_threaded_get_status(main_scene) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var packed: PackedScene = ResourceLoader.load_threaded_get(main_scene) as PackedScene
	if packed == null:
		push_error("Title: could not open %s." % main_scene)
		loading.queue_free()
		_start.disabled = false
		return
	await get_tree().process_frame
	var scene: Node = packed.instantiate()
	if scene.has_node("Loading"): # Its own, for when it is run by itself.
		scene.get_node("Loading").free()
	var way: WayWorld = scene.get_node("Way")
	_apply(way)
	await get_tree().process_frame
	var tree: SceneTree = get_tree()
	tree.root.add_child(scene)
	loading.begin(way)
	tree.current_scene = scene
	queue_free()


## What is off is never made, so it costs no loading time.
func _apply(way: WayWorld) -> void:
	way.settings = way.settings.duplicate() if way.settings != null else WaySettings.new()
	way.settings.seed = int(_seed.value)
	for child: Node in way.get_children():
		if child is WayClouds:
			child.enabled = _clouds.button_pressed
		elif child is WayTrees and not _trees.button_pressed:
			child.forests = false
			child.hedgerows = false


## Sizes the writing to the window.
func _fit() -> void:
	var size_now: int = maxi(roundi(size.y * 0.03), 12)
	theme.default_font_size = size_now
	_name.add_theme_font_size_override("font_size", size_now * 4)
