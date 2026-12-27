class_name WayGateTravel
extends Node
## Takes you through a gate: puts up the tunnel of light, and has WayOpener open the world on the other side behind it, with the
## same seed and choices. You come out of the gate there as you went into this one: the same way, just as fast. Going back
## brings you to the gate you left from, and until then that gate shows the world as it was when you left it.
##
## Walking you arrive on foot, and gliding in the glider.

@export var way: WayWorld
@export var camera: Camera3D
@export var loading_scene: PackedScene
@export_file("*.tscn") var way_scene: String = "res://demo/demo.tscn"
@export_file("*.tscn") var ring_scene: String = "res://demo/ring.tscn"
@export_file("*.tscn") var wheel_scene: String = "res://demo/wheel.tscn"

enum Going { FLYING, WALKING, GLIDING }

const _WORLDS: Dictionary[StringName, WayOptions.World] = {&"way": WayOptions.World.WAY, &"ring": WayOptions.World.RING, &"wheel": WayOptions.World.WHEEL}
const _OUT: float = 40.0 # Metres past the gate at which you come out, at least: clear of its ring, with the glider's view behind it.
const _OUT_WALKING: float = 20.0
const _USUAL_WIDTHS: Dictionary[StringName, String] = {&"way": "res://demo/way_settings.tres", &"wheel": "res://demo/wheel_settings.tres"}
const _TUNNEL: Shader = preload("res://addons/way/shaders/way_tunnel.gdshader")

static var _widths: Dictionary[StringName, float] = {} # How wide the Way and Halcyon were when you left them.


## How someone goes through, all as seen from the gate.
class Trip:
	var from: StringName
	var to: StringName
	var number: int # Of the gate you go into,
	var turn: int # and among those to the same world.
	var opening: float
	var going: Going = Going.FLYING
	var view: Transform3D # The camera,
	var at: Vector3 # and what goes through: the camera, the glider or your feet.
	var velocity: Vector3 = Vector3.ZERO
	var up: Vector3 = Vector3.UP # The glider's.
	var bank: float = 0.0
	var arrived: int = -1 # The gate you come out of. Below 0 = not known yet.
	var picture: Image # The world you leave.
	var speed: float
	var levelled: bool


func _ready() -> void:
	if way != null and way.gates != null:
		way.gates.views = _make_views()
		way.gates.entered.connect(_go)
	else:
		set_process(false)


func _exit_tree() -> void:
	WayGateViews.finish_saving() # Perhaps the game is closing.


## The glider flies ahead of the camera.
func _process(_delta: float) -> void:
	way.gates.traveller = camera.glider if camera.is_gliding() else null


## The pictures belong to the seed, sizes and choices of the two worlds.
func _make_views() -> WayGateViews:
	var gates: WayGates = way.gates
	var here: Dictionary[StringName, Variant] = WayOpener.read_choices(way, _WORLDS[gates.world])
	here[&"width"] = way.settings.width
	var about: Dictionary[StringName, String] = {}
	for there: StringName in gates.leads_to:
		var both: Array[String] = [_describe(gates.world, here), _describe(there, _find_choices(there))]
		both.sort() # The same from either side.
		about[there] = "%s %s %s %s" % [both[0], both[1], gates.settings.opening, gates.settings.spacing]
	return WayGateViews.new(gates.world, about)


static func _describe(world: StringName, choices: Dictionary[StringName, Variant]) -> String:
	var parts: Array[StringName] = [&"seed", &"clouds", &"trees"]
	if world == &"way":
		parts.append_array([&"width", &"end_cap"] as Array[StringName])
	elif world == &"wheel":
		parts.append_array([&"width", &"roof", &"low_orbit"] as Array[StringName])
	var says: String = world
	for part: StringName in parts:
		says += " %s=%s" % [part, float(choices[part])]
	return says


## What another world is opened with from here.
func _find_choices(there: StringName) -> Dictionary[StringName, Variant]:
	var from: StringName = way.gates.world
	var choices: Dictionary[StringName, Variant] = WayOpener.read_choices(way, _WORLDS[from])
	if there != &"ring": # Each has sizes of its own: as you left it, or as last picked on the title page, or as its scene has it.
		choices[&"width"] = _find_width(there)
	elif from == &"wheel": # So that the title page does not take the wheel's for the tube's.
		choices[&"width"] = _find_width(&"way")
	choices[&"world"] = _WORLDS[there]
	return choices


static func _find_width(world: StringName) -> float:
	var picked: float = WayOptions.read_wheel_width() if world == &"wheel" else WayOptions.read_width()
	if _widths.has(world):
		return _widths[world]
	return picked if picked > 0.0 else (load(_USUAL_WIDTHS[world]) as WaySettings).width


func _go(number: int, ahead: bool) -> void:
	var gates: WayGates = way.gates
	var trip: Trip = _find_trip(number, ahead)
	var looking: bool = camera.is_looking()
	var by_button: bool = looking and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)

	var tunnel: ShaderMaterial = ShaderMaterial.new()
	tunnel.shader = _TUNNEL
	tunnel.set_shader_parameter("time", 0.0)
	tunnel.set_shader_parameter("hole", 1.5)
	tunnel.set_shader_parameter("open", 0.0)
	tunnel.set_shader_parameter("view", gates.get_view(number))
	tunnel.set_shader_parameter("has_view", gates.get_view(number) != null)
	tunnel.set_shader_parameter("look", trip.view.basis)
	tunnel.set_shader_parameter("from_color", gates.settings.color_of(trip.from))
	tunnel.set_shader_parameter("to_color", gates.settings.color_of(trip.to))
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

	if trip.from != &"ring":
		_widths[trip.from] = way.settings.width
	var choices: Dictionary[StringName, Variant] = _find_choices(trip.to)
	WayOptions.last_start = choices
	var arrive: Callable = func(scene: Node) -> void: _arrive(scene, trip)
	var settle: Callable = func() -> void:
		var there: Camera3D = tree.current_scene.get_node_or_null("FlyCamera") if tree.current_scene != null else null
		if there != null: # If the button was let go of on the way, nobody has told the camera.
			there.set_looking(looking and (not by_button or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)))
	loading.finished.connect(settle)
	var ahead_there: bool = trip.at.z < 0.0
	loading.finished.connect(func() -> void:
		var there: WayWorld = tree.current_scene.get_node_or_null("Way") as WayWorld if tree.current_scene != null else null
		if there != null and there.gates != null:
			there.gates.tell(trip.arrived, &"coming_out", ahead_there))
	gates.tell(number, &"going_in", ahead)
	_add_sound(loading)
	_leave(way, camera, trip, opener, {&"way": way_scene, &"ring": ring_scene, &"wheel": wheel_scene}[trip.to], choices, arrive)


## The rush in the tunnel: it swells as the light closes, and dies away as it opens.
func _add_sound(loading: WayLoadingScreen) -> void:
	var player: AudioStreamPlayer = way.sound.make_trip_player() if way.sound != null else null
	if player == null:
		return
	loading.add_child(player)
	player.play()
	var loud: float = way.sound.trip_db
	player.create_tween().tween_property(player, ^"volume_db", loud, WayLoadingScreen.CLOSE_TIME).from(loud - 40.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	loading.finished.connect(func() -> void:
		var out: Tween = player.create_tween().set_parallel()
		out.tween_property(player, ^"volume_db", loud - 40.0, WayLoadingScreen.OPEN_TIME)
		out.tween_property(player, ^"pitch_scale", 1.5, WayLoadingScreen.OPEN_TIME))


func _find_trip(number: int, ahead: bool) -> Trip:
	var gates: WayGates = way.gates
	var trip: Trip = Trip.new()
	trip.from = gates.world
	trip.to = gates.where_to(number)
	trip.number = number
	trip.turn = gates.find_turn(number)
	trip.arrived = gates.views.find_link(number, trip.to)
	trip.opening = gates.get_opening()
	trip.speed = camera.speed
	trip.levelled = camera.feet_to_wall
	var seen: Transform3D = gates.get_gate_transform(number).affine_inverse()
	trip.view = seen * camera.global_transform
	trip.at = trip.view.origin
	var out: float = _OUT
	if camera.is_walking():
		trip.going = Going.WALKING
		trip.at = seen * camera.walker.global_position
		trip.velocity = seen.basis * camera.walker.velocity
		out = _OUT_WALKING
	elif camera.is_gliding():
		trip.going = Going.GLIDING
		trip.at = seen * camera.glider.global_position
		trip.velocity = seen.basis * camera.glider.velocity
		trip.up = seen.basis * camera.glider.get_own_up()
		trip.bank = camera.glider.bank
	trip.at.z = minf(trip.at.z, -out) if ahead else maxf(trip.at.z, out)
	return trip


## Static, as this node goes away with its world.
static func _leave(world: WayWorld, eye: Camera3D, trip: Trip, opener: WayOpener, path: String, choices: Dictionary[StringName, Variant], arrive: Callable) -> void:
	var tree: SceneTree = opener.get_tree()
	var scene: Node = world.owner
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	var closing: float = 0.0
	while closing < WayLoadingScreen.CLOSE_TIME: # Let the tunnel close before the work starts.
		await tree.process_frame
		closing += minf(opener.get_process_delta_time(), 0.05)
	# What is left standing there shows the land around the gate for the picture.
	world.process_mode = Node.PROCESS_MODE_ALWAYS
	for child: Node in world.get_children():
		if child is WayPhysics or child is WaySound:
			child.process_mode = Node.PROCESS_MODE_DISABLED
	if eye.glider != null:
		eye.glider.hide()
	trip.picture = await world.gates.take_picture(trip.number)
	if not await opener.open(path, choices, scene, arrive):
		opener.get_parent().queue_free()
		tree.change_scene_to_file("res://demo/title.tscn")


static func _arrive(scene: Node, trip: Trip) -> void:
	var there: WayWorld = scene.get_node("Way")
	var gates: WayGates = there.gates
	var eye: Camera3D = scene.get_node("FlyCamera")
	if gates == null:
		push_warning("WayGateTravel: there are no gates on the other side.")
		return
	var number: int = gates.fit_number(trip.arrived) if trip.arrived >= 0 else gates.find_number(trip.from, trip.turn)
	gates.views.keep(number, trip.from, trip.number, trip.picture)
	trip.arrived = number
	# The opening may be smaller there. You come out above the plinth, which is not under water or ground as other places may be.
	var smaller: float = minf(gates.get_opening() / trip.opening, 1.0)
	var at: Vector3 = Vector3(trip.at.x * smaller, trip.at.y * smaller, trip.at.z)
	var deck: float = -gates.get_opening() * 0.5 * WayGates.SUNK + WayGateModel.DECK
	var place: Transform3D = gates.get_gate_transform(number)
	eye.global_transform = (place * Transform3D(trip.view.basis, Vector3(at.x, maxf(at.y, deck + 5.0), at.z))).orthonormalized()
	eye.speed = trip.speed
	eye.feet_to_wall = trip.levelled
	match trip.going:
		Going.WALKING:
			var up: float = trip.at.y + trip.opening * 0.5 * WayGates.SUNK - WayGateModel.DECK # In the middle of a jump, perhaps.
			at.y = deck + maxf(up, 0.05) + at.z * at.z * 0.5 / there.get_radius() # (In Halcyon the plinth rises.)
			eye.go_on_walking(place * at, place.basis * trip.velocity)
		Going.GLIDING:
			at.y = maxf(at.y, deck + 2.0)
			eye.go_on_gliding(place * at, place.basis * trip.velocity, place.basis * trip.up, trip.bank)
		_:
			eye.global_position = there.keep_inside(eye.global_position, 10.0)
	if scene.has_node("Autoplay"):
		scene.get_node("Autoplay").stop()
