class_name WayTimings
extends Node
## Prints how long each step from Start to play takes, and then every long frame, with a summary after the first minute of play.
## Every line starts with "[Timing]": in a browser they are in the developer tools' console (type Timing in its filter box).
## On in browsers, or wherever `forced` is set. Trips through gates count as a start of their own. From BubbleCity.

const _LONG_MS: float = 100.0 ## A frame longer than this, and twice the usual one, is printed.
const _HIDDEN_MS: float = 2000.0 ## From here it may also be that the browser tab was hidden: it gets no frames then.
const _SUMMARY: float = 60.0 ## Seconds of play that the summary covers.
const _MOST_LINES: int = 40 ## Long frames printed, at most.

static var forced: bool = false
static var _started: int = -1 # When Start was pressed, in microseconds. Below 0 = not counting.
static var _watcher: WayTimings

var _since: int = 0
var _last: int = 0
var _usual: float = 0.0 # Milliseconds.
var _longest: float = 0.0
var _frames: int = 0
var _long: int = 0
var _summed: bool = false


static func is_on() -> bool:
	return forced or OS.has_feature("web")


## Start was pressed, or a gate entered.
static func start(what: String) -> void:
	if not is_on():
		return
	if is_instance_valid(_watcher):
		_watcher.queue_free()
	_watcher = null
	_started = Time.get_ticks_usec()
	note("%s, %.2f s after the game opened" % [what, float(Time.get_ticks_msec()) / 1000.0])


static func note(what: String) -> void:
	if is_on():
		print("[Timing] %6.2f s  %s" % [seconds_since(_started) if _started >= 0 else 0.0, what])


## The same for something that happens in play.
static func note_play(what: String) -> void:
	if is_on():
		print("[Timing] %s, %.0f s into play" % [what, seconds_since(_watcher._since) if is_instance_valid(_watcher) else 0.0])


## A step is done that began at this many microseconds.
static func note_step(what: String, began: int) -> void:
	note("%s: took %.2f s" % [what, seconds_since(began)])


static func seconds_since(began: int) -> float:
	return float(Time.get_ticks_usec() - began) / 1000000.0


## Everything is ready and the game goes on. Watches the frames from here.
static func play(tree: SceneTree) -> void:
	if not is_on():
		return
	if _started >= 0:
		note("PLAY STARTS: %.2f s in all" % seconds_since(_started))
	_started = -1
	_watcher = WayTimings.new()
	tree.root.add_child.call_deferred(_watcher)


func _ready() -> void:
	name = "Timings"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_since = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if _last > 0:
		_count(float(now - _last) / 1000.0)
	_last = now
	if not _summed and seconds_since(_since) >= _SUMMARY:
		_summed = true
		print("[Timing] First %.0f s of play: %.1f frames a second on average, long frames: %d, longest frame %.0f ms" % [
			_SUMMARY, float(_frames) / seconds_since(_since), _long, _longest])


func _count(ms: float) -> void:
	_frames += 1
	_longest = maxf(_longest, ms)
	if _usual <= 0.0:
		_usual = ms
	if ms > _LONG_MS and ms > _usual * 2.0:
		_long += 1
		if _long <= _MOST_LINES:
			print("[Timing] Long frame: %.0f ms, %.2f s into play (usual frame %.0f ms)%s" % [ms, seconds_since(_since), _usual,
				", or the tab was hidden" if ms > _HIDDEN_MS else ""])
	_usual = lerpf(_usual, minf(ms, _usual * 2.0), 0.05)
