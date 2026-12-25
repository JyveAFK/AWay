class_name WayPlanetMaps
extends Node
## Makes the maps of land, clouds and finer detail for the planet of a wheel station in a low orbit, once, by drawing them on the graphics card. WayWheelSky adds it, takes the maps when they are done,
## and removes it. Each is made in a frame of its own. Without a display there are none.

## All are there.
signal finished(land: Texture2D, clouds: Texture2D, detail: Texture2D)

## Pixels round the planet, and half as many from pole to pole.
var size: int = 4096
var number: int = 1 ## Another one, another planet.
var sea_share: float = 0.62


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var made: Array[Texture2D] = []
	for part: int in 3:
		made.append(await _draw(part))
		if not is_inside_tree():
			return
	finished.emit(made[0], made[1], made[2])


func _draw(part: int) -> Texture2D:
	var view: SubViewport = SubViewport.new()
	@warning_ignore("integer_division")
	view.size = Vector2i(size if part < 2 else size / 2, size / 2)
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	var sheet: ColorRect = ColorRect.new()
	sheet.size = view.size
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = load("res://addons/way/shaders/way_planet_bake.gdshader")
	paint.set_shader_parameter("part", part)
	paint.set_shader_parameter("planet_seed", float(posmod(number, 1000)))
	paint.set_shader_parameter("sea_share", sea_share)
	sheet.material = paint
	view.add_child(sheet)
	add_child(view)
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return null
	var image: Image = view.get_texture().get_image()
	view.queue_free()
	image.convert(Image.FORMAT_RGB8)
	image.generate_mipmaps() # Or it would shimmer towards the horizon.
	return ImageTexture.create_from_image(image)
