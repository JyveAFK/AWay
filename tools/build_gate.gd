extends SceneTree
## Makes the built-in gate, addons/way/gate/way_gate.tscn, and its meshes from WayGateModel. It overwrites what you changed in them.
## Run: godot --headless --path . -s tools/build_gate.gd

const _FOLDER: String = "res://addons/way/gate/"
const _RADIUS: float = 15.0


func _init() -> void:
	var gate: Node3D = Node3D.new()
	gate.name = "Gate"
	gate.set_script(load(_FOLDER + "way_gate_scene.gd"))
	var material: ShaderMaterial = load(_FOLDER + "way_gate.tres")
	var meshes: Dictionary[String, ArrayMesh] = {
		"Ring": WayGateModel.make_ring(_RADIUS),
		"Plinth": WayGateModel.make_plinth(_RADIUS, Vector2.ZERO, 2.0),
		"Lights": WayGateModel.make_lights(_RADIUS, Vector2.ZERO)}
	for called: String in meshes:
		var part: MeshInstance3D = MeshInstance3D.new()
		part.name = called
		part.mesh = _save(meshes[called], called.to_lower() + ".res")
		part.material_override = material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if called == "Lights":
			part.add_to_group(&"not_solid", true)
		gate.add_child(part)
		part.owner = gate
	var scene: PackedScene = PackedScene.new()
	scene.pack(gate)
	_save(scene, "way_gate.tscn")
	gate.free()
	quit()


func _save(what: Resource, called: String) -> Resource:
	var error: Error = ResourceSaver.save(what, _FOLDER + called, ResourceSaver.FLAG_COMPRESS)
	if error != OK:
		push_error("%s: %s" % [called, error_string(error)])
	return load(_FOLDER + called)
