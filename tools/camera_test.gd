extends SceneTree
## Checks the fly camera: level flight follows the land right round the tube, crossing the centre
## line never spins the view, and with feet to wall off nothing turns it.
## Run: godot --headless --path . -s tools/camera_test.gd


func _init() -> void:
	_run()


func _run() -> void:
	var camera: Camera3D = Camera3D.new()
	camera.set_script(load("res://demo/fly_camera.gd"))
	root.add_child(camera)
	camera.set_process(false)
	await process_frame
	var delta: float = 1.0 / 60.0

	# Once round the tube, facing sideways: the height must hold and the feet stay down.
	camera.global_position = WayFrame.point(0.0, 4000.0, 0.0)
	camera.global_basis = Basis.looking_at(Vector3.RIGHT, Vector3.UP)
	var worst_tilt: float = 0.0
	for i: int in ceili(TAU * 4000.0 / 10.0):
		camera.fly(-camera.global_basis.z * 10.0, delta)
		worst_tilt = maxf(worst_tilt, camera.global_basis.y.angle_to(WayFrame.up_at(camera.global_position)))
	var drift: float = absf(WayFrame.radius_of(camera.global_position) - 4000.0)
	print("round the tube: height drift %.1f m, worst tilt %.2f degrees" % [drift, rad_to_deg(worst_tilt)])

	# Straight up through the centre line (just beside it) and down to the far side.
	camera.global_position = WayFrame.point(0.001, 4000.0, 0.0)
	camera.global_basis = Basis.looking_at(Vector3.BACK, Vector3.UP)
	var fastest: float = 0.0
	for i: int in 1600:
		var before: Quaternion = camera.global_basis.get_rotation_quaternion()
		camera.fly(Vector3.UP * 5.0, delta)
		fastest = maxf(fastest, before.angle_to(camera.global_basis.get_rotation_quaternion()) / delta)
	for i: int in 600:
		camera.fly(Vector3.ZERO, delta)
	var landed: float = camera.global_basis.y.angle_to(WayFrame.up_at(camera.global_position))
	print("through the centre: fastest turn %.0f degrees a second, tilt at the far side %.2f degrees" % [rad_to_deg(fastest), rad_to_deg(landed)])

	# Looking hard up and down stops short of straight up.
	var flips: int = 0
	for by: float in [-40.0, 40.0]:
		for i: int in 200:
			camera.look(Vector2(3.0, by))
			camera.fly(Vector3.ZERO, delta)
			if camera.global_basis.y.dot(WayFrame.up_at(camera.global_position)) < 0.0:
				flips += 1
	print("looking up and down: %d frames upside down" % flips)

	camera.feet_to_wall = false
	var still: Basis = camera.global_basis
	for i: int in 200:
		camera.fly(Vector3.RIGHT * 10.0, delta)
	var turned: float = still.get_rotation_quaternion().angle_to(camera.global_basis.get_rotation_quaternion())
	print("feet to wall off: turned %.3f degrees by itself" % rad_to_deg(turned))
	var passed: bool = drift < 20.0 and worst_tilt < 0.05 and rad_to_deg(fastest) < 120.0 and landed < 0.05 and flips == 0 and turned < 0.002
	print("CAMERA TEST %s" % ("PASSED" if passed else "FAILED"))
	quit(0 if passed else 1)
