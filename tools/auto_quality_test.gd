extends SceneTree
## Checks how the web build adjusts its quality (demo/auto_quality.gd), on made-up machines: slow and fast ones, ones held back by something
## else than drawing, hitches, a player's own choices, and the switch on the options page. Takes a few seconds.
## Run: godot --headless --path . -s tools/auto_quality_test.gd

var _failed: bool = false
var _auto: WayAutoQuality
var _switches: Array[float] = [] # Seconds at which it changed something.
var _clock: float = 0.0


func _init() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


## The web build as it starts, in a new world, with nothing picked.
func _begin() -> void:
	if _auto != null:
		_auto.free()
	for key: StringName in WayAutoQuality.KEYS + ([&"auto_quality"] as Array[StringName]):
		WayOptions.forget(key)
	WayOptions.starting = {&"cloud_quality": WayClouds.Quality.LOW, &"render_scale": 0.8, &"smooth_edges": false, &"auto_quality": true}
	WayAutoQuality.set_up(60.0, 0.5)
	WayOptions.apply_view(root)
	_auto = WayAutoQuality.new()
	root.add_child(_auto)
	_auto.set_process(false) # Its frames come from _play().
	_clock = 0.0
	_switches.clear()


## Plays for some seconds on a machine that takes `fixed` milliseconds a frame, and `drawing` more for the whole picture at low
## clouds. The screen shows 60 frames a second at most.
func _play(seconds: float, fixed: float, drawing: float, hitch_every: int = 0) -> void:
	var until: float = _clock + seconds
	var frame: int = 0
	while _clock < until:
		var scale: float = root.scaling_3d_scale
		var ms: float = fixed + drawing * scale * scale * (1.0 + 0.5 * int(WayOptions.read(&"cloud_quality")) + (0.5 if WayOptions.read(&"smooth_edges") else 0.0))
		ms = maxf(ms, 1000.0 / 60.0)
		frame += 1
		if hitch_every > 0 and frame % hitch_every == 0:
			ms += 90.0
		var before: Dictionary[StringName, Variant] = WayOptions.starting.duplicate()
		_auto.count(ms)
		_clock += ms / 1000.0
		if WayOptions.starting != before:
			_switches.append(_clock)


func _scale() -> float:
	return root.scaling_3d_scale


func _run() -> void:
	await process_frame
	_begin()
	_play(120.0, 2.0, 5.0)
	_check(is_equal_approx(_scale(), 1.0) and WayOptions.read(&"cloud_quality") == WayClouds.Quality.MEDIUM and WayOptions.read(&"smooth_edges"), "a fast machine goes up to everything")
	var ups: int = _switches.size()
	_play(300.0, 2.0, 5.0)
	_check(ups == 4 and _switches.size() == ups, "one step at a time, and stays there")

	_begin()
	_play(15.0, 2.0, 40.0)
	_check(is_equal_approx(_scale(), 0.6) and _switches.size() == 2, "a slow machine goes down until it is fast enough, within seconds (at %s)" % str(_switches))
	_switches.clear()
	_play(1200.0, 2.0, 40.0)
	_check(is_equal_approx(_scale(), 0.6) and _switches.size() <= 12, "tries more less and less often (%d changes in 20 minutes)" % _switches.size())
	_play(60.0, 2.0, 8.0)
	_check(_scale() > 0.6, "and goes up again where there is less to draw")

	_begin()
	_play(20.0, 2.0, 400.0)
	_check(is_equal_approx(_scale(), 0.5), "a very slow machine stops at the lowest render scale")

	_begin()
	_play(30.0, 33.3, 0.5)
	_check(is_equal_approx(_scale(), 0.8) and _switches.size() == 4, "where drawing less does not help, it goes back (at %s)" % str(_switches))
	_switches.clear()
	_play(1200.0, 33.3, 0.5)
	_check(_switches.size() <= 24, "and rarely tries again (%d changes in 20 minutes)" % _switches.size())

	_begin()
	_play(60.0, 2.0, 24.0, 20)
	_check(_switches.all(func(at: float) -> bool: return at > 8.0) and _scale() >= 0.8, "hitches from new land do not count as slow")
	_begin()
	_auto.count(4000.0)
	_check(_switches.is_empty() and is_equal_approx(_scale(), 0.8), "nor does a hidden tab")

	_begin()
	WayOptions.choose(&"render_scale", 0.9)
	WayOptions.apply_view(root)
	_play(60.0, 2.0, 40.0)
	_check(is_equal_approx(_scale(), 0.9), "a render scale that a player picked stays")
	_play(60.0, 2.0, 3.0)
	_check(is_equal_approx(_scale(), 0.9) and WayOptions.read(&"smooth_edges"), "while the rest still changes")

	_begin()
	var clouds: WayClouds = WayClouds.new()
	_auto.clouds = clouds
	clouds.quality = WayClouds.Quality.HIGH # As K does.
	_play(20.0, 2.0, 40.0)
	_check(clouds.quality == WayClouds.Quality.HIGH and _scale() < 0.8, "clouds changed with K stay too")
	_auto.clouds = null
	clouds.free()

	_begin()
	var page: WayOptionsPage = WayOptionsPage.new()
	root.add_child(page)
	_play(20.0, 2.0, 400.0)
	page.open()
	var switch: Button = page.find_child("auto_quality", true, false)
	var slider: HSlider = page.find_child("render_scale", true, false)
	_check(switch.button_pressed and is_equal_approx(slider.value, 0.5), "the options page shows what it is now")
	switch.button_pressed = false
	_check(is_equal_approx(_scale(), 0.8) and is_equal_approx(slider.value, 0.8), "switched off, the web build's own settings are back")
	_play(20.0, 2.0, 400.0)
	_check(is_equal_approx(_scale(), 0.8), "and stay")
	slider.value = 0.9
	switch.button_pressed = true
	_check(not WayOptions.is_picked(&"render_scale") and is_equal_approx(_scale(), 0.8), "switched on again, it has all of them back")
	_play(20.0, 2.0, 400.0)
	_check(is_equal_approx(_scale(), 0.5), "and adjusts them")
	page.free()

	_auto.free()
	WayAutoQuality.clear()
	page = WayOptionsPage.new()
	root.add_child(page)
	_check(page.find_child("auto_quality", true, false) == null, "without the web build there is no such switch")
	page.free()
	WayOptions.starting.clear()
	print("AUTO QUALITY TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)
