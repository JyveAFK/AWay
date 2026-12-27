extends SceneTree
## Checks the sounds: the built-in loops are loud enough, don't clip and join up, the wind is only there
## while something glides, follows the speed (the flyer's, or with wind_only_gliding off the camera's too) and not the world moving back, the hum is by the centre line and
## fades in the city's gap, water is heard by a lake and from its side, and switching off is silent.
## Run: godot --headless --path . -s tools/sound_test.gd

const _STEP: float = 1.0 / 60.0

var _failed: bool = false
var _way: WayWorld
var _camera: Camera3D


class Flyer extends Node:
	func get_airspeed() -> float:
		return 18.0


func _init() -> void:
	_run()


func _check(what: String, passed: bool) -> void:
	print("%s: %s" % ["ok" if passed else "WRONG", what])
	_failed = _failed or not passed


func _check_loop(what: String, wav: AudioStreamWAV) -> void:
	@warning_ignore("integer_division")
	var n: int = wav.data.size() / 2
	var sum: float = 0.0
	var clipped: int = 0
	var steepest: float = 0.0
	var before: float = wav.data.decode_s16((n - 1) * 2) / 32768.0
	var join: float = absf(wav.data.decode_s16(0) / 32768.0 - before)
	for i: int in n:
		var s: float = wav.data.decode_s16(i * 2) / 32768.0
		sum += s * s
		clipped += 1 if absf(s) > 0.999 else 0
		if i > 0:
			steepest = maxf(steepest, absf(s - before))
		before = s
	var loud: float = linear_to_db(sqrt(sum / n))
	_check("%s: %.1f s, %.1f dB, %d clipped, step at the join %.3f (steepest inside %.3f)" % [what, wav.get_length(), loud, clipped, join, steepest],
		loud > -30.0 and loud < -6.0 and clipped == 0 and join <= steepest)


## Steps the sounds by hand for some seconds: the clock is not to be trusted here.
func _listen(at: Vector3, move: Vector3 = Vector3.ZERO, seconds: float = 4.0) -> void:
	_camera.global_position = at
	_way.sound._camera = null
	for i: int in int(seconds / _STEP):
		_camera.global_position += move * _STEP
		_way.sound._process(_STEP)


func _run() -> void:
	_check_loop("wind", WaySoundMaker.make_wind())
	_check_loop("hum", WaySoundMaker.make_hum())
	_check_loop("water", WaySoundMaker.make_water())
	_check_loop("gate", WaySoundMaker.make_gate())
	_check_loop("trip", WaySoundMaker.make_trip())

	_way = WayWorld.new()
	_way.max_lod = 0
	_way.view_distance = 8000.0
	_camera = Camera3D.new()
	_way.target = _camera
	var sound: WaySound = WaySound.new()
	_way.add_child(sound)
	_camera.position = Vector3(0.0, -3000.0, 2500.0)
	root.add_child(_camera)
	root.add_child(_way)
	await process_frame
	while not sound._tasks.is_empty():
		await process_frame
	_check("all three are playing", sound._wind.playing and sound._hum.playing and sound._water.playing)
	sound.set_process(false)

	var high: Vector3 = Vector3(0.0, -3000.0, 2500.0)
	_listen(high, Vector3(0.0, 0.0, 200.0))
	_check("no wind when flying freely (%.0f dB)" % sound._wind.volume_db, sound._wind.volume_db < -75.0)
	var glider: Flyer = Flyer.new()
	glider.add_to_group("way_flyer")
	root.add_child(glider)
	_listen(high)
	_check("wind while gliding (%.1f dB)" % sound._wind.volume_db, absf(sound._wind.volume_db - sound.wind_db) < 1.0)
	glider.free()
	_listen(high)
	_check("and none after landing (%.0f dB)" % sound._wind.volume_db, sound._wind.volume_db < -75.0)
	sound.wind_only_gliding = false
	_listen(high)
	var still: float = sound._wind.volume_db
	_listen(high, Vector3(0.0, 0.0, 18.0))
	var gliding: float = sound._wind.volume_db
	_listen(high, Vector3(0.0, 0.0, 2400.0))
	_check("wind %.1f dB still, %.1f at 18 m/s, %.1f at 2400 m/s" % [still, gliding, sound._wind.volume_db],
		still < gliding - 6.0 and absf(gliding - sound.wind_db) < 1.0 and sound._wind.volume_db > gliding + 2.0)
	_listen(Vector3(0.0, -4700.0, 2500.0))
	_check("wind %.1f dB still near the ground, less than higher up" % sound._wind.volume_db, sound._wind.volume_db < still - 3.0)
	var flyer: Flyer = Flyer.new()
	flyer.add_to_group("way_flyer")
	root.add_child(flyer)
	_listen(high)
	_check("wind %.1f dB with a flyer at 18 m/s and the camera still" % sound._wind.volume_db, absf(sound._wind.volume_db - gliding) < 1.0)
	flyer.free()

	_listen(high)
	_camera.global_position.z = 9000.0
	sound._camera = null
	sound._process(_STEP)
	await process_frame
	await process_frame
	for i: int in 3:
		sound._process(_STEP)
	_check("the world moved back %.0f m, and the speed is %.1f m/s" % [_way.get_origin(), sound.get_airspeed()],
		_way.get_origin() > 0.0 and sound.get_airspeed() < 1.0)

	var here: float = _camera.global_position.z
	_listen(Vector3(0.0, -10.0, here))
	var on_line: float = sound._hum.volume_db
	_listen(Vector3(0.0, -1000.0, here))
	var near_line: float = sound._hum.volume_db
	_listen(Vector3(0.0, -3000.0, here))
	_check("hum %.1f dB on the line, %.1f at 1 km, %.1f at 3 km" % [on_line, near_line, sound._hum.volume_db],
		absf(on_line - sound.hum_db) < 1.0 and near_line < on_line - 6.0 and near_line > -40.0 and sound._hum.volume_db < -75.0)
	_way.set_line_gap(_way.get_along(_camera.global_position), 500.0, 300.0, 1.0)
	_listen(Vector3(0.0, -10.0, here))
	_check("hum %.1f dB in the middle of the gap for the city" % sound._hum.volume_db, sound._hum.volume_db < on_line - 3.0 and sound._hum.volume_db > -40.0)

	_test_water(sound)

	sound.enabled = false
	_listen(_camera.global_position, Vector3.ZERO, 6.0)
	_check("switched off, everything is silent", maxf(sound._wind.volume_db, maxf(sound._hum.volume_db, sound._water.volume_db)) < -75.0)
	_way.free()
	await create_timer(0.3).timeout # The audio thread lets go of the loops in its own time.
	print("SOUND TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


## Finds a shore going round the tube, with wide water on its far side, and listens from the dry one.
func _test_water(sound: WaySound) -> void:
	var settings: WaySettings = _way.settings
	var level: float = _way.get_radius() - settings.water_level
	var step: float = 20.0 / level
	for row: int in 40:
		var z: float = 1000.0 + row * 200.0
		var dry: int = 0
		for k: int in int(TAU / step):
			if settings.height(k * step, z + _way.get_origin()) >= settings.water_level:
				dry += 1
				continue
			var wide: bool = dry > 60
			for m: int in 12:
				wide = wide and settings.height((k + m) * step, z + _way.get_origin()) < settings.water_level
			dry = 0
			if not wide:
				continue
			var shore: Vector3 = _way.keep_inside(_way.point((k - 1) * step, level, z), 2.0)
			_listen(shore)
			var by: float = sound._water.volume_db
			var side: float = sound._water_way.dot(WayFrame.basis_at(k * step).x)
			_check("water %.1f dB by a lake, from its side (%.2f)" % [by, side], by > sound.water_db - 6.0 and side > 0.2)
			_listen(shore + _way.up_at(shore) * 200.0)
			var over: float = sound._water.volume_db
			_listen(shore + _way.up_at(shore) * 600.0)
			_check("water %.1f dB from 200 m up, %.1f from 600 m" % [over, sound._water.volume_db], over < by - 4.0 and sound._water.volume_db < -75.0)
			_listen(_way.point((k + 5) * step, level + 1.0, z))
			_check("under water, the wind is silent", sound._wind.volume_db < -70.0)
			var from: int = Time.get_ticks_usec()
			for i: int in 1000:
				sound._look_for_water(shore)
			print("looking for water takes %.3f ms a frame" % ((Time.get_ticks_usec() - from) / 1000000.0))
			return
	_check("found a lake to listen to", false)
