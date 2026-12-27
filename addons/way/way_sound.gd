class_name WaySound
extends Node3D
## What you hear: wind that rises with speed and height while you glide, a hum near the centre line (or a wheel station's hub), water
## lapping near the lakes and rivers, and the light in the gates if there are any. Put it under a WayWorld. Everything can be changed while running.
##
## The wind is that of something that flies by itself, such as the glider: while it flies, have it in the group
## "way_flyer", with a method
## get_airspeed() -> float (metres per second) and, if you like, get_turbulence() -> float (0 to 1).
## With wind_only_gliding off there is wind at other times too, by the camera's own movement.

## Off = everything fades to silence. The built-in sounds are only made once it is on.
@export var enabled: bool = true
## The audio bus they all play on. Read at the start.
@export var bus: StringName = &"Master"

@export_group("Wind")
## Silent unless something in the group "way_flyer" is flying. OFF = also when flying freely, walking or still.
@export var wind_only_gliding: bool = true
## Loudness at full_speed, in dB.
@export_range(-60.0, 12.0, 0.5) var wind_db: float = -3.0
## Metres per second at which the wind is rushing. Beyond that it still gets a little louder and
## higher, up to fastest_speed.
@export_range(1.0, 500.0) var full_speed: float = 18.0
@export_range(10.0, 10000.0) var fastest_speed: float = 2400.0
## The breeze you hear while still, in metres per second: on the ground, and at breeze_height.
@export var breeze: Vector2 = Vector2(2.0, 9.0)
@export_range(10.0, 10000.0, 10.0) var breeze_height: float = 1500.0
## Your own wind instead of the built-in one. It has to loop. Read at the start, like the other two.
@export var wind_stream: AudioStream

@export_group("Centre line hum")
## Loudness at the line, in dB.
@export_range(-60.0, 12.0, 0.5) var hum_db: float = -8.0
## Metres from the line at which it can no longer be heard. It is quieter where the line is dimmed
## for the city.
@export_range(10.0, 10000.0, 10.0) var hum_reach: float = 2000.0
@export var hum_stream: AudioStream

@export_group("Water")
## Loudness at the water's edge, in dB.
@export_range(-60.0, 12.0, 0.5) var water_db: float = -6.0
## Metres from the water at which it can no longer be heard.
@export_range(10.0, 2000.0, 10.0) var water_reach: float = 350.0
@export var water_stream: AudioStream

@export_group("Gates")
## Loudness in the middle of a gate's opening, in dB.
@export_range(-60.0, 12.0, 0.5) var gate_db: float = -5.0
## Metres from a gate at which it can no longer be heard.
@export_range(100.0, 5000.0, 50.0) var gate_reach: float = 300.0
@export var gate_stream: AudioStream
## Loudness of the way through, in dB.
@export_range(-60.0, 12.0, 0.5) var trip_db: float = -12.0
@export var trip_stream: AudioStream

const _SILENT: float = -80.0
const _RINGS: Array[float] = [0.0, 0.04, 0.12, 0.28, 0.55, 0.9] # Where to look for water, as shares of water_reach.
const _SPOKES: int = 8
const _LOOKS: int = 4 # Places looked at per frame.
const _MID_LAKE: float = 0.4 # How loud the water is with no shore about.

var _way: WayWorld
var _wind: AudioStreamPlayer
var _hum: AudioStreamPlayer
var _water: AudioStreamPlayer3D
var _gate: AudioStreamPlayer3D # Null = there are no gates.
var _made: Array[AudioStream] = [null, null, null, null, null] # The built-in loops, filled in by the tasks.
static var _kept: Dictionary[int, AudioStream] = {} # Those for the gates are made once for all the worlds.
var _unmade: Dictionary[int, Callable] = {} # Those still to be made -> what makes them.
var _tasks: Dictionary = {} # WorkerThreadPool id -> which loop it makes.
var _camera: Camera3D
var _camera_at: Vector3 = Vector3.ZERO
var _speed: float = 0.0
var _airspeed: float = 0.0
var _look: int = 0
var _nearest: float = 0.0 # So far in this round of looking for water: how near (1 = at the edge),
var _towards: Vector3 = Vector3.ZERO # the way to it,
var _weight: float = 0.0
var _shore: bool = false # and whether there was dry land as well.
var _water_near: float = 0.0 # The last full round's outcome: loudness and direction, up to 1 long.
var _water_way: Vector3 = Vector3.ZERO


func _enter_tree() -> void:
	_way = get_parent() as WayWorld
	if _way == null:
		push_warning("WaySound: put this node under a WayWorld.")
		set_process(false)
		return
	_way.sound = self
	_way.origin_shifted.connect(_on_origin_shifted)


func _ready() -> void:
	if _way == null:
		return
	_wind = AudioStreamPlayer.new()
	_hum = AudioStreamPlayer.new()
	_water = AudioStreamPlayer3D.new()
	# How loud it is gets worked out here: the player only has to say from which side.
	_water.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	_water.attenuation_filter_cutoff_hz = 20500.0
	var players: Array[Node] = [_wind, _hum, _water]
	if _way.settings.gates != null:
		_gate = AudioStreamPlayer3D.new()
		_gate.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
		_gate.attenuation_filter_cutoff_hz = 20500.0
		players.append(_gate)
	for player: Node in players:
		player.bus = bus
		player.volume_db = _SILENT
		add_child(player)
	var own: Array[AudioStream] = [wind_stream, hum_stream, water_stream]
	if _gate != null:
		own.append(gate_stream if gate_stream != null else _kept.get(3))
		own.append(trip_stream if trip_stream != null else _kept.get(4))
	var makers: Array[Callable] = [WaySoundMaker.make_wind, WaySoundMaker.make_hum, WaySoundMaker.make_water, WaySoundMaker.make_gate, WaySoundMaker.make_trip]
	for i: int in own.size():
		if own[i] != null:
			_start(i, own[i])
		else:
			_unmade[i] = makers[i]
	if enabled:
		_make_all()


## Without threads each takes its time here and now.
func _make_all() -> void:
	for i: int in _unmade:
		var maker: Callable = _unmade[i]
		_tasks[WorkerThreadPool.add_task(func() -> void: _made[i] = maker.call(), false, "Way sounds")] = i
	_unmade.clear()


func _exit_tree() -> void:
	for id: int in _tasks:
		WorkerThreadPool.wait_for_task_completion(id)
		_start(_tasks[id], _made[_tasks[id]])
	_tasks.clear()
	if _way != null:
		_way.origin_shifted.disconnect(_on_origin_shifted)
		_way.sound = null
		_way = null


## Metres per second of the air rushing past, without the breeze.
func get_airspeed() -> float:
	return _airspeed


## The sound of the way through a gate, on a player that is still silent, for whoever takes you there. Null = there is none, or it is switched off.
func make_trip_player() -> AudioStreamPlayer:
	if trip_stream == null and not _kept.has(4) or not enabled:
		return null
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = trip_stream if trip_stream != null else _kept[4]
	player.bus = bus
	player.volume_db = _SILENT
	return player


func _start(which: int, stream: AudioStream) -> void:
	if which >= 3 and stream == _made[which]:
		_kept[which] = stream
	if which == 4: # It plays only on the way.
		return
	var player: Node = [_wind, _hum, _water, _gate][which]
	player.stream = stream
	if player.is_inside_tree():
		player.play()


func _on_origin_shifted(offset: Vector3) -> void:
	_camera_at -= offset


func _process(delta: float) -> void:
	if enabled and not _unmade.is_empty():
		_make_all()
	for id: int in _tasks.keys():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_start(_tasks[id], _made[_tasks[id]])
			_tasks.erase(id)
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or delta <= 0.0:
		return
	var p: Vector3 = camera.global_position
	if camera == _camera: # Not when the view has just changed to another camera.
		var moved: Vector3 = p - _camera_at
		if _way.physics != null and _way.physics.is_aboard(p): # The air goes along with the city.
			moved.z -= _way.city.get_velocity() * delta
		_speed = lerpf(_speed, moved.length() / delta, 1.0 - exp(-delta * 6.0))
	_camera = camera
	_camera_at = p
	var height: float = _way.get_radius() - _way.radius_of(p)
	var sunk: bool = _way.settings.lakes and height < _way.settings.water_level
	var air: float = _way.get_pull_share(p) # Outside a wheel station there is none, and no sound.
	_blow(height, sunk, air, delta)
	_fade(_hum, hum_db + linear_to_db(_find_hum(p) * air), 3.0, delta)
	_look_for_water(p)
	_fade(_water, water_db + linear_to_db(_water_near * air), 3.0, delta)
	if _water_way != Vector3.ZERO:
		_water.global_position = p + _water_way.normalized() * 10.0
	_water.panning_strength = _water_way.length() # Water all round comes from no side.
	if _gate != null and _way.gates != null:
		_hear_gate(p, air, delta)


## The nearest gate, from its side. In the opening it is all round.
func _hear_gate(p: Vector3, air: float, delta: float) -> void:
	var number: int = _way.settings.gate_near(fposmod(_way.angle_of(p), TAU) * _way.get_radius(), _way.get_along(p))
	var to: Vector3 = _way.gates.get_gate_transform(number).origin - p
	var near: float = clampf(1.0 - to.length() / gate_reach, 0.0, 1.0)
	_fade(_gate, gate_db + linear_to_db(near * near * air), 3.0, delta)
	_gate.pitch_scale = 1.0 + 0.12 * near * near # It rises as you come up to it.
	_gate.panning_strength = clampf(to.length() / _way.gates.get_opening(), 0.0, 1.0)
	if to.length() > 1.0:
		_gate.global_position = p + to.normalized() * 10.0


func _fade(player: Node, to_db: float, rate: float, delta: float) -> void:
	var to: float = maxf(to_db, _SILENT) if enabled else _SILENT
	player.volume_db = lerpf(player.volume_db, to, 1.0 - exp(-delta * rate))


func _blow(height: float, sunk: bool, thick: float, delta: float) -> void:
	_airspeed = _speed
	var rough: float = 0.0
	var gliding: bool = false
	for flyer: Node in get_tree().get_nodes_in_group(&"way_flyer"):
		if flyer.has_method(&"get_airspeed"):
			gliding = true
			_airspeed = flyer.get_airspeed()
			if flyer.has_method(&"get_turbulence"):
				rough = clampf(flyer.get_turbulence(), 0.0, 1.0)
			break
	var still: float = lerpf(breeze.x, breeze.y, clampf(height / breeze_height, 0.0, 1.0))
	var air: float = Vector2(_airspeed, still).length()
	var t: float = clampf(air / full_speed, 0.0, 1.0)
	var over: float = 0.0
	if fastest_speed > full_speed:
		over = clampf(log(maxf(air / full_speed, 1.0)) / log(fastest_speed / full_speed), 0.0, 1.0)
	var gusts: float = rough * 5.0 * (0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.011))
	_fade(_wind, _SILENT if sunk or (wind_only_gliding and not gliding) else wind_db - 26.0 * (1.0 - t) + 3.0 * over + gusts + linear_to_db(thick), 2.0, delta)
	_wind.pitch_scale = lerpf(0.7, 1.4, t) + 0.6 * over + rough * 0.15


## How loud the hum is here, from 0 to 1: by the distance to the nearest stretch that is lit.
func _find_hum(p: Vector3) -> float:
	var near: float = clampf(1.0 - _way.get_light_distance(p) / hum_reach, 0.0, 1.0)
	return near * near


## Looks at a few places on the ground round about each frame, and sums up after the last.
func _look_for_water(p: Vector3) -> void:
	var found: Vector4 = _way.find_water(p)
	if found.w >= 0.0:
		var share: float = clampf(1.0 - found.w / water_reach, 0.0, 1.0)
		_water_near = share * share
		_water_way = Vector3(found.x, found.y, found.z)
		return
	var settings: WaySettings = _way.settings
	var level: float = _way.get_radius() - settings.water_level
	var above: float = level - _way.radius_of(p)
	if not settings.lakes or above > water_reach:
		_water_near = 0.0
		_look = 0
		return
	var places: int = 1 + (_RINGS.size() - 1) * _SPOKES
	for k: int in _LOOKS:
		if _look == 0:
			_nearest = 0.0
			_towards = Vector3.ZERO
			_weight = 0.0
			_shore = false
		@warning_ignore("integer_division")
		var out: float = _RINGS[0 if _look == 0 else 1 + (_look - 1) / _SPOKES] * water_reach
		var way_out: Vector2 = Vector2.from_angle(TAU * float(_look % _SPOKES) / _SPOKES) * out
		var angle: float = _way.angle_of(p) + way_out.x / level
		var along: float = _way.get_along(p) + way_out.y
		if along >= 0.0 or not _way.end_cap:
			if settings.height(angle, along) < settings.water_level:
				var to: Vector3 = _way.point(angle, level, along - _way.get_origin()) - p
				var near: float = clampf(1.0 - to.length() / water_reach, 0.0, 1.0)
				near *= near
				_nearest = maxf(_nearest, near)
				_towards += to.normalized() * near
				_weight += near
			else:
				_shore = true
		_look += 1
		if _look >= places:
			_look = 0
			_water_near = _nearest * (1.0 if _shore else _MID_LAKE)
			_water_way = _towards / _weight if _weight > 0.0 else Vector3.ZERO
			return
