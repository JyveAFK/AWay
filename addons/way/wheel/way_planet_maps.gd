class_name WayPlanetMaps
extends Node
## Makes the maps of land, clouds and finer detail for the planet of a wheel station in a low orbit, once, by drawing them on the graphics card. WayWheelSky adds it, takes the maps when they are done,
## and removes it. They take a few dozen frames. Without a display there are none.

const _STRIPS: int = 8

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
		var map: Texture2D = await _draw(part)
		if map == null: # Taken away meanwhile.
			return
		made.append(map)
	finished.emit(made[0], made[1], made[2])


## In strips, one a frame, as a whole map at once would freeze a web page for a moment.
func _draw(part: int) -> Texture2D:
	@warning_ignore("integer_division")
	var whole: Vector2i = Vector2i(size if part < 2 else size / 2, size / 2)
	@warning_ignore("integer_division")
	var strip: Vector2i = Vector2i(whole.x, whole.y / _STRIPS)
	var view: SubViewport = SubViewport.new()
	view.size = strip
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var sheet: ColorRect = ColorRect.new()
	sheet.size = whole
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = load("res://addons/way/shaders/way_planet_bake.gdshader")
	paint.set_shader_parameter("part", part)
	paint.set_shader_parameter("planet_seed", float(posmod(number, 1000)))
	paint.set_shader_parameter("sea_share", sea_share)
	sheet.material = paint
	view.add_child(sheet)
	add_child(view)
	var image: Image = Image.create_empty(whole.x, whole.y, false, Image.FORMAT_RGB8)
	for i: int in _STRIPS:
		sheet.position.y = -float(i * strip.y)
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return null
		var drawn: Image = view.get_texture().get_image()
		drawn.convert(Image.FORMAT_RGB8)
		image.blit_rect(drawn, Rect2i(Vector2i.ZERO, strip), Vector2i(0, i * strip.y))
	view.queue_free()
	image.generate_mipmaps() # Or it would shimmer towards the horizon.
	await get_tree().process_frame
	return ImageTexture.create_from_image(image)
