extends SceneTree
## Loads every script and lists the warnings Godot has about them, integer division included, so that they
## can be fixed before a pull request. Fails if there are any. Also looks in addons/way, whose warnings Godot
## normally hides. Leaves out addons/model_override, which is a copy: fix that in its own repository.
## Run: godot --headless -d --ignore-error-breaks --path . -s tools/warning_check.gd
## Without -d Godot doesn't give warnings at all.
## Options, after --: --all takes in addons/model_override too.

const _RULES: String = "debug/gdscript/warnings/directory_rules"
const _COPIED: String = "res://addons/model_override"


## Collects what Godot reports while the scripts load. Can be called from any thread.
class Listener extends Logger:
	var _lock: Mutex = Mutex.new()
	var _found: Dictionary[String, bool] = {}

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		var kind: String = "warning" if error_type == ERROR_TYPE_WARNING else "error"
		_lock.lock()
		_found["%s:%d: %s: %s" % [file, line, kind, rationale if rationale else code]] = true
		_lock.unlock()

	func get_found() -> Array[String]:
		_lock.lock()
		var found: Array[String] = _found.keys()
		_lock.unlock()
		found.sort()
		return found


func _init() -> void:
	_run()


func _run() -> void:
	if not EngineDebugger.is_active():
		print("WRONG: Godot only gives warnings with -d. See the top of tools/warning_check.gd.")
		quit(1)
		return
	var all: bool = OS.get_cmdline_user_args().has("--all")
	# Godot leaves out everything in addons, unless told otherwise. This is not saved, and Godot takes a frame to notice.
	ProjectSettings.set_setting(_RULES, {})
	await process_frame
	await process_frame
	var scripts: Array[String] = []
	_find("res://", all, scripts)
	var listener: Listener = Listener.new()
	OS.add_logger(listener)
	var broken: int = 0
	for path: String in scripts:
		if not _load(path):
			print("WRONG: %s doesn't load" % path)
			broken += 1
	OS.remove_logger(listener)

	var found: Array[String] = []
	for line: String in listener.get_found():
		if line.begins_with("gdscript://"):
			# The copy of this script, which has no name of its own.
			line = (get_script() as GDScript).resource_path + line.substr(line.find(".gd:") + 3)
		if all or not line.begins_with(_COPIED):
			found.append(line)
	print("\n%d scripts looked at" % scripts.size())
	for line: String in found:
		print("WRONG: %s" % line)
	if found.is_empty() and broken == 0:
		print("ok: no warnings")
	quit(0 if found.is_empty() and broken == 0 else 1)


func _load(path: String) -> bool:
	var own: GDScript = get_script()
	if path == own.resource_path:
		# This script is running, and loading it over itself would crash it. A copy will do.
		var copy: GDScript = GDScript.new()
		copy.source_code = own.source_code
		return copy.reload() == OK
	# Not from the cache, so that scripts already loaded by another one are looked at as well.
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) is GDScript


func _find(folder: String, all: bool, into: Array[String]) -> void:
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			into.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		var path: String = folder.path_join(sub)
		if not sub.begins_with(".") and (all or path != _COPIED):
			_find(path, all, into)
