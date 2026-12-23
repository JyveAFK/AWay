@tool
extends EditorExportPlugin
## Puts res://model_placeholders.cfg into every exported game. Godot leaves .cfg files out of
## exports by default, and without it ModelOverride.instantiate("id") finds no placeholder, so
## everything made from code is missing in the exported game (it works in the editor).
##
## Drop it in: you don't; plugin.gd adds it while the plugin is enabled. If the export
## preset's own filter already takes the file in, this leaves it to that.


func _get_name() -> String:
	return "ModelOverride"


func _export_begin(_strFeatures: PackedStringArray, _bolDebug: bool, _strPath: String, _intFlags: int) -> void:
	var strFile := ModelOverride.STR_PLACEHOLDERS_PATH
	if not FileAccess.file_exists(strFile) or _in_preset_filter(strFile):
		return
	add_file(strFile, FileAccess.get_file_as_bytes(strFile), false)


## Does the preset's "Filters to export non-resource files/folders" already match the file?
func _in_preset_filter(strFile: String) -> bool:
	var objPreset := get_export_preset()
	if objPreset == null:
		return false
	for strPart: String in objPreset.get_include_filter().split(",", false):
		var strFilter := strPart.strip_edges()
		if strFile.matchn(strFilter) or strFile.trim_prefix("res://").matchn(strFilter):
			return true
	return false
