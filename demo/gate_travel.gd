class_name WayGateTravel
extends Node
## Takes you through a gate: puts up the tunnel of light, and has WayOpener open the world on the other side behind it, with the
## same seed and choices. You come out of the gate there as you went into this one: the same way, just as fast. Going back
## brings you to the gate you left from.
##
## You arrive flying, whatever you were doing.

@export var way: WayWorld
@export var camera: Camera3D
@export var loading_scene: PackedScene
@export_file("*.tscn") var way_scene: String = "res://demo/demo.tscn"
@export_file("*.tscn") var ring_scene: String = "res://demo/ring.tscn"

const _OUT: float = 40.0 # Metres past the gate at which you come out, at least: clear of its ring.
const _TUNNEL: Shader = preload("res://addons/way/shaders/way_tunnel.gdshader")

## The gate that each gate you came out of leads back to: "world number" -> number.
static var _back: Dictionary[String, int] = {}


func _ready() -> void:
	if way != null and way.gates != null:
		way.gates.entered.connect(_go)


static func _name_of(world: StringName, number: int) -> String:
	return "%s %d" % [world, number]


func _go(number: int, ahead: bool) -> void:
	var gates: WayGates = way.gates
	var to: StringName = gates.leads_to
	var from: StringName = &"way" if to == &"ring" else &"ring"
	var place: Transform3D = gates.get_gate_transform(number).affine_inverse() * camera.global_transform
	place.origin.z = minf(place.origin.z, -_OUT) if ahead else maxf(place.origin.z, _OUT)
	var speed: float = camera.speed
	var levelled: bool = camera.feet_to_wall
	var looking: bool = camera.is_looking()
	var by_button: bool = looking and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)

	var tunnel: ShaderMaterial = ShaderMaterial.new()
	tunnel.shader = _TUNNEL
	tunnel.set_shader_parameter("time", 0.0)
	tunnel.set_shader_parameter("hole", 1.5)
	tunnel.set_shader_parameter("open", 0.0)
	tunnel.set_shader_parameter("view", gates.view)
	tunnel.set_shader_parameter("has_view", gates.view != null)
	tunnel.set_shader_parameter("look", place.basis)
	tunnel.set_shader_parameter("from_color", gates.settings.ring_color if to == &"way" else gates.settings.way_color)
	tunnel.set_shader_parameter("to_color", gates.get_color())
	var window: Vector2 = get_viewport().get_visible_rect().size
	var high: float = tan(deg_to_rad(camera.fov) * 0.5)
	tunnel.set_shader_parameter("screen", Vector2(high * window.x / maxf(window.y, 1.0), high))
	var loading: WayLoadingScreen = loading_scene.instantiate()
	loading.standby = true
	loading.tunnel = tunnel
	loading.least_time = gates.settings.trip_time
	var tree: SceneTree = get_tree()
	tree.root.add_child(loading)
	var opener: WayOpener = WayOpener.new()
	loading.add_child(opener)

	var choices: Dictionary[StringName, Variant] = WayOpener.read_choices(way, WayOptions.World.WAY if from == &"way" else WayOptions.World.RING)
	choices[&"world"] = WayOptions.World.WAY if to == &"way" else WayOptions.World.RING
	WayOptions.last_start = choices
	var came_from: String = _name_of(from, number)
	var known: int = _back.get(came_from, number)
	var arrive: Callable = func(scene: Node) -> void:
		_arrive(scene, place, known, from, number, speed, levelled)
	var settle: Callable = func() -> void:
		var there: Camera3D = tree.current_scene.get_node_or_null("FlyCamera") if tree.current_scene != null else null
		if there != null: # If the button was let go of on the way, nobody has told the camera.
			there.set_looking(looking and (not by_button or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)))
	loading.finished.connect(settle)
	_leave(owner, opener, way_scene if to == &"way" else ring_scene, choices, arrive)


## Static, as this node goes away with its world.
static func _leave(scene: Node, opener: WayOpener, path: String, choices: Dictionary[StringName, Variant], arrive: Callable) -> void:
	var tree: SceneTree = opener.get_tree()
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	var closing: float = 0.0
	while closing < WayLoadingScreen.CLOSE_TIME: # Let the tunnel close before the work starts.
		await tree.process_frame
		closing += minf(opener.get_process_delta_time(), 0.05)
	if not await opener.open(path, choices, scene, arrive):
		opener.get_parent().queue_free()
		tree.change_scene_to_file("res://demo/title.tscn")


static func _arrive(scene: Node, place: Transform3D, wanted: int, from: StringName, left: int, speed: float, levelled: bool) -> void:
	var there: WayWorld = scene.get_node("Way")
	var gates: WayGates = there.gates
	var eye: Camera3D = scene.get_node("FlyCamera")
	if gates == null:
		push_warning("WayGateTravel: there are no gates on the other side.")
		return
	var number: int = gates.fit_number(wanted)
	_back[_name_of(&"ring" if from == &"way" else &"way", number)] = left
	eye.global_transform = (gates.get_gate_transform(number) * place).orthonormalized()
	eye.global_position = there.keep_inside(eye.global_position, 10.0)
	eye.speed = speed
	eye.feet_to_wall = levelled
	if scene.has_node("Autoplay"):
		scene.get_node("Autoplay").stop()
