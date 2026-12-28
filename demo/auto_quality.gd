class_name WayAutoQuality
extends Node
## Keeps the web build at `target_fps`: draws less when frames are slow, and more when there is room. title.gd sets it up, and the
## Escape menu puts one in each world. `[Timing]` lines in the browser's console say what it does.
##
## It goes up and down a list of steps, from the least to the most, and starts at the web build's own settings. Each step is
## a render scale, a cloud quality, and smooth edges or not. They go into WayOptions.starting, so what a player picks on the options
## page wins and stays, and steps that would change nothing are passed over.
##
## A browser never shows more frames than the screen does, so nothing says how much room there is. It tries a step up, and takes it
## back if frames then come late. If even the least does not make frames faster, the drawing is not what takes the time (or the browser
## holds the frame rate down), so it goes back to where it was.

## The options it changes.
const KEYS: Array[StringName] = [&"render_scale", &"cloud_quality", &"smooth_edges"]

const _LOOK: float = 1.0 ## Seconds of play that are looked at together.
const _LEAST_FRAMES: int = 8 ## Fewer than this say too little: then it looks for longer.
const _SPIKES: float = 0.1 ## This share of the frames, the longest, is left out: new land being built, not the drawing.
const _SLOW: float = 0.85 ## Below this share of the target it is slow,
const _GOOD: float = 0.95 ## and from this share there may be room. The gap keeps it from going to and fro.
const _VERY_SLOW: float = 0.4 ## Below this share a look counts twice.
const _SLOW_LOOKS: int = 3 ## Slow for this many looks in a row: a step down.
const _GOOD_LOOKS: int = 8 ## Good for this many: a step up.
const _TRIAL_LOOKS: int = 3 ## A step up is judged after this many.
const _HELPS: float = 0.9 ## Going down helped if frames take less than this share of the time they took.
const _SETTLE: float = 1.0 ## Seconds after a change that do not count.
const _SETTLE_FIRST: float = 3.0 ## The same when a world opens, for the loading screen to go.
const _WAIT: float = 30.0 ## Seconds until it tries again what did not work. Twice as long each time,
const _MOST_WAIT: float = 480.0 ## up to this.
const _PAUSE_MS: float = 500.0 ## One frame longer than this is a hidden tab or something loading, not slow drawing.

## The frame rate to hold.
static var target_fps: float = 60.0
static var _steps: Array[Dictionary] = [] # From the least to the most. Empty = there is no web build.
static var _home: int = 0 # The web build's own settings,
static var _at: int = 0 # and where it is now. Going through a gate keeps it.

## The clouds of this world, if it has any.
var clouds: WayClouds

var _last: int = 0 # When the last frame came, in microseconds. 0 = there was none, or the game was paused.
var _was_long: bool = false
var _was_on: bool = false
var _frames: PackedFloat32Array = [] # Milliseconds, of this look.
var _looked: float = 0.0 # Seconds of this look.
var _settle: float = _SETTLE_FIRST # Seconds, as are those below.
var _slow_looks: int = 0
var _good_looks: int = 0
var _tried_from: int = -1 # The step before the one being tried. -1 = not trying.
var _trial: PackedFloat32Array = [] # Milliseconds a frame, of each look at it.
var _no_more: float = 0.0 # No trying more for this long,
var _more_wait: float = _WAIT # and for this long the next time it does not work.
var _fell_from: int = -1 # The step it was at when frames got slow. -1 = they are not, or going down helped.
var _fell_ms: float = 0.0 # How long frames took there.
var _no_less: float = 0.0 # Going down did not help: not again for this long,
var _less_wait: float = _WAIT # and the next time.


# ---------------------------------------------------------------- the steps, shared by all worlds

## Makes the steps round what WayOptions.starting has now. It never draws at less than lowest_scale.
static func set_up(fps: float, lowest_scale: float) -> void:
	target_fps = fps
	var home: Dictionary[StringName, Variant] = {}
	for key: StringName in KEYS:
		home[key] = WayOptions.starting[key]
	_steps = [home]
	# Less: edges first, then the clouds, then the scale.
	var step: Dictionary[StringName, Variant] = home.duplicate()
	if step[&"smooth_edges"]:
		step[&"smooth_edges"] = false
		_steps.push_front(step.duplicate())
	while step[&"cloud_quality"] > WayClouds.Quality.LOW:
		step[&"cloud_quality"] -= 1
		_steps.push_front(step.duplicate())
	while step[&"render_scale"] > lowest_scale + 0.01:
		step[&"render_scale"] = maxf(snappedf(step[&"render_scale"] - 0.1, 0.01), lowest_scale)
		_steps.push_front(step.duplicate())
	_home = _steps.size() - 1
	_at = _home
	# More, the other way round, up to what the desktop starts with.
	step = home.duplicate()
	while step[&"render_scale"] < 0.99:
		step[&"render_scale"] = minf(snappedf(step[&"render_scale"] + 0.1, 0.01), 1.0)
		_steps.push_back(step.duplicate())
	while step[&"cloud_quality"] < WayClouds.Quality.MEDIUM:
		step[&"cloud_quality"] += 1
		_steps.push_back(step.duplicate())
	if not step[&"smooth_edges"]:
		step[&"smooth_edges"] = true
		_steps.push_back(step.duplicate())


static func clear() -> void:
	_steps.clear()
	_home = 0
	_at = 0


## Whether there is a web build to adjust.
static func is_offered() -> bool:
	return not _steps.is_empty()


## The player switched it on or off. Both start from the web build's own settings. On also takes back what was picked for
## the options it changes.
static func switch(on: bool) -> void:
	if not is_offered():
		return
	_go(_home)
	if on:
		for key: StringName in KEYS:
			WayOptions.forget(key)


static func _go(to: int) -> void:
	_at = to
	WayOptions.starting.merge(_steps[to], true)


## The nearest step up (1) or down (-1) that changes something the player has not picked. -1 = there is none.
static func _find_step(way: int) -> int:
	var to: int = _at + way
	while to >= 0 and to < _steps.size():
		for key: StringName in KEYS:
			if not WayOptions.is_picked(key) and _steps[to][key] != _steps[_at][key]:
				return to
		to += way
	return -1


# ---------------------------------------------------------------- watching the frames

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		_last = 0
		_start_look(_SETTLE)


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec() # _delta is cut short for long frames.
	if _last > 0:
		count(float(now - _last) / 1000.0)
	_last = now


## Takes the length of one frame.
func count(ms: float) -> void:
	var on: bool = is_offered() and WayOptions.read(&"auto_quality")
	if on and not _was_on:
		_forget_all()
	_was_on = on
	if not on:
		return
	var alone: bool = ms > _PAUSE_MS and not _was_long
	_was_long = ms > _PAUSE_MS
	if alone:
		return
	var seconds: float = ms / 1000.0
	_no_more = maxf(_no_more - seconds, 0.0)
	_no_less = maxf(_no_less - seconds, 0.0)
	if _settle > 0.0:
		_settle -= seconds
		return
	_frames.append(ms)
	_looked += seconds
	if _looked >= _LOOK and _frames.size() >= _LEAST_FRAMES:
		var usual: float = _find_usual()
		_start_look()
		_judge(usual)


## Milliseconds a frame, without the longest ones.
func _find_usual() -> float:
	_frames.sort()
	var counted: int = _frames.size() - ceili(float(_frames.size()) * _SPIKES)
	var sum: float = 0.0
	for i: int in counted:
		sum += _frames[i]
	return sum / float(counted)


func _start_look(settle: float = 0.0) -> void:
	_frames.clear()
	_looked = 0.0
	_settle = maxf(_settle, settle)


func _forget_all() -> void:
	_start_look(_SETTLE)
	_slow_looks = 0
	_good_looks = 0
	_tried_from = -1
	_fell_from = -1
	_no_more = 0.0
	_no_less = 0.0
	_more_wait = _WAIT
	_less_wait = _WAIT


func _judge(ms: float) -> void:
	var share: float = 1000.0 / ms / target_fps
	if _tried_from >= 0:
		_judge_trial(ms)
		return
	_slow_looks = _slow_looks + (2 if share < _VERY_SLOW else 1) if share < _SLOW else 0
	_good_looks = _good_looks + 1 if share >= _GOOD else 0
	if _slow_looks == 0:
		_fell_from = -1
	if _slow_looks >= _SLOW_LOOKS and _no_less == 0.0:
		_slow_looks = 0
		_draw_less(ms)
	elif _good_looks >= _GOOD_LOOKS and _no_more == 0.0:
		_good_looks = 0
		var to: int = _find_step(1)
		if to >= 0:
			_tried_from = _at
			_trial.clear()
			_change(to, ms, "trying more")


func _judge_trial(ms: float) -> void:
	_trial.append(ms)
	if _trial.size() < _TRIAL_LOOKS:
		return
	var sum: float = 0.0
	for each: float in _trial:
		sum += each
	var usual: float = sum / float(_trial.size())
	var back_to: int = _tried_from
	_tried_from = -1
	if 1000.0 / usual / target_fps < _GOOD:
		_no_more = _more_wait
		_more_wait = minf(_more_wait * 2.0, _MOST_WAIT)
		_change(back_to, usual, "too slow, back")


func _draw_less(ms: float) -> void:
	var to: int = _find_step(-1)
	if to >= 0:
		if _fell_from < 0:
			_fell_from = _at
			_fell_ms = ms
		_no_more = maxf(_no_more, _more_wait)
		_change(to, ms, "slow, drawing less")
	elif _fell_from >= 0: # Nothing left to take away.
		var back_to: int = _fell_from
		_fell_from = -1
		if ms > _fell_ms * _HELPS:
			_no_less = _less_wait
			_less_wait = minf(_less_wait * 2.0, _MOST_WAIT)
			_change(back_to, ms, "drawing less does not help, back")


func _change(to: int, ms: float, why: String) -> void:
	if clouds != null:
		WayOptions.notice_clouds(clouds)
	_go(to)
	WayOptions.apply_view(get_window())
	if clouds != null:
		clouds.quality = WayOptions.read(&"cloud_quality")
	_start_look(_SETTLE)
	WayTimings.note_play("Quality: %.0f frames a second, %s: render scale %d%%, clouds %s, smooth edges %s" % [1000.0 / ms, why,
		roundi(WayOptions.read(&"render_scale") * 100.0), ["low", "medium", "high"][WayOptions.read(&"cloud_quality")],
		"on" if WayOptions.read(&"smooth_edges") else "off"])
