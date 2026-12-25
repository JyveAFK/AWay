extends Label
## On-screen read-out for debugging: frame rate, position, cells on screen, streaming progress and
## the keys. F3 shows and hides it.

@export var way: WayWorld
@export var camera: Camera3D
## Whether the read-out shows at the start. Hidden, there is only a line saying which keys bring up the menu and this.
@export var shown: bool = false

const _SAID_FOR: int = 3000 # Milliseconds.

var _done: int = 0
var _total: int = 0
var _said: String = ""
var _said_until: int = 0 # Milliseconds.


func _ready() -> void:
	if way != null:
		way.progress.connect(func(done: int, total: int) -> void:
			_done = done
			_total = total)
	if camera != null:
		camera.said.connect(func(what: String) -> void:
			_said = what
			_said_until = Time.get_ticks_msec() + _SAID_FOR)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		shown = not shown
	if way != null and way.sound != null and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		way.sound.enabled = not way.sound.enabled
	var clouds: WayClouds = _find_clouds()
	if clouds != null and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_K:
		# Off, low, medium, high, off: to compare the frame rate.
		if not clouds.enabled:
			clouds.enabled = true
			clouds.quality = WayClouds.Quality.LOW
		elif clouds.quality == WayClouds.Quality.HIGH:
			clouds.enabled = false
		else:
			clouds.quality = (clouds.quality + 1) as WayClouds.Quality


func _process(_delta: float) -> void:
	_write()
	if Time.get_ticks_msec() < _said_until:
		text = (text + "\n" + _said).strip_edges()


func _write() -> void:
	if not shown:
		match WayControls.device:
			WayControls.Device.TOUCH: text = "" # There is a button for it.
			WayControls.Device.GAMEPAD: text = "Start for the menu"
			_: text = "Esc for the menu, F3 for debug"
		if camera != null and camera.is_gliding():
			text = (text + "\n" + _find_movement()).strip_edges()
		return
	if way == null or camera == null:
		return
	var p: Vector3 = camera.global_position
	var state: String = "ready"
	if way.is_loading():
		state = "building cells %d / %d" % [_done, _total]
	text = "%d fps   %s\nalong %.2f km   around %.0f°   height %.0f m   from centre line %.0f m   %s\ncells %d   waiting %d   kept %d (%.0f MB)   built %d\nbuilding %d of %d at once (target %s)   late frames %d\nbuildings near %d   feet to wall: %s   clouds: %s   sound: %s%s\n%s\n%s" % [
		Engine.get_frames_per_second(), state,
		way.get_along(p) / 1000.0, rad_to_deg(way.angle_of(p)), way.get_altitude(p), way.radius_of(p), _find_movement(),
		way.get_cell_count(), way.get_pending_count(), way.get_cached_count(), way.get_cache_mb(), way.get_build_count(),
		way.get_builder_count(), way.get_max_builders(),
		"%d fps" % way.target_fps if way.target_fps > 0 else "off", way.get_late_frame_count(), _count_buildings(),
		"on" if camera.feet_to_wall else "off", _cloud_state(), _sound_state(), _find_city(p),
		_find_gravity(p),
		"Right mouse or Tab: look   WASD: walk   Shift: run   Space: jump   F: fly   L: glide from here   B: throw a ball   H: gravity   K: clouds   M: sound   F3: hide this   Esc: menu" if camera.is_walking()
		else "Right mouse or Tab: look   W S: nose down, up   A D: bank   Q E: turn flat   L: launch again   F: let go and fly   B: throw a ball   H: gravity   K: clouds   M: sound   F3: hide this   Esc: menu" if camera.is_gliding()
		else "Right mouse or Tab: look   WASD QE: fly   Z C: roll   Shift: fast   Wheel: speed   G: feet to wall   F: walk   L: glide from %s   B: throw a ball   H: gravity   K: clouds   M: sound   F3: hide this   Esc: menu" % ("the city" if way.city != null else "here")]


func _find_movement() -> String:
	if camera.is_gliding():
		return "gliding %.0f m/s   climb %+.1f m/s   height %.0f m" % [camera.glider.get_airspeed(), camera.glider.climb, way.get_altitude(camera.glider.global_position)]
	if not camera.is_walking():
		return "flying speed %.0f m/s" % camera.speed
	return "%s %.1f m/s" % ["swimming" if camera.walker.is_swimming() else "walking", camera.walker.velocity.length()]


func _find_gravity(p: Vector3) -> String:
	if way.physics == null:
		return "no gravity node"
	return "gravity %s, %.1f here%s   solid ground: %d squares" % ["on" if way.physics.gravity else "off (weightless)",
		way.physics.gravity_at(p).length(), " (the city's)" if way.physics.up_at(p).dot(way.up_at(p)) < 0.0 else "", way.physics.get_tile_count()]


func _find_city(p: Vector3) -> String:
	for child: Node in way.get_children():
		if child is WayCity:
			var ahead: float = child.along - way.get_along(p)
			return "   city %.1f km %s (%s)" % [absf(ahead) / 1000.0, "ahead" if ahead >= 0.0 else "back",
				"%.0f m/s" % child.speed if child.moving else "parked"]
	return ""


func _find_clouds() -> WayClouds:
	if way != null:
		for child: Node in way.get_children():
			if child is WayClouds:
				return child
	return null


func _cloud_state() -> String:
	var clouds: WayClouds = _find_clouds()
	return "off" if clouds == null or not clouds.enabled else ["low", "medium", "high"][clouds.quality]


func _sound_state() -> String:
	return "off" if way.sound == null or not way.sound.enabled else "on"


func _count_buildings() -> int:
	for child: Node in way.get_children():
		if child is WayTowns or child is WayWheelHomes:
			return child.get_building_count()
	return 0
