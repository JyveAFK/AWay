class_name WayCloudData
extends Resource
## One block of cloud, made by tools/bake_clouds.gd: how far it is to the nearest cloud and how dense
## the cloud is, everywhere in a flat block that repeats sideways, plus the noise that roughens it.
## WayClouds rolls it round the tube and stretches it to fit. From WebSDFCloud's WebCloudData.
##
## The settings here only matter to the bake: change them, then bake again.

@warning_ignore("shadowed_global_identifier") @export var seed: int = 1

@export_group("Clouds")
## Big clouds in the block, each a heap of puffs.
@export var big_clouds: int = 460
## Small clouds in the block.
@export var small_clouds: int = 700
## Smallest and biggest radius of a big cloud, in metres.
@export var big_radius: Vector2 = Vector2(220.0, 620.0)
## Smallest and biggest radius of a small cloud, in metres.
@export var small_radius: Vector2 = Vector2(90.0, 230.0)
## Share of the big clouds that grow into towers.
@export_range(0.0, 1.0) var tower_chance: float = 0.12
## Metres by which the flat bases differ in height.
@export var base_variation: float = 160.0

@export_group("Block")
## Metres along each side of the block.
@export var tile_size: float = 18000.0
## Metres from the bottom of the block to the top.
@export var height: float = 1400.0
## Voxels: across, up, along.
@export var voxels: Vector3i = Vector3i(192, 28, 192)
## The furthest distance to cloud that is stored, in metres.
@export var reach: float = 2000.0
## Voxels along each side of the two noise cubes.
@export var noise_voxels: int = 64

@export_group("Baked")
@export_storage var shape_bytes: PackedByteArray # Distance, density; across fastest, then up, then along.
@export_storage var map_bytes: PackedByteArray # Cloud overhead, where clouds thin out last.
@export_storage var billow_bytes: PackedByteArray
@export_storage var wisp_bytes: PackedByteArray


func is_baked() -> bool:
	return shape_bytes.size() == voxels.x * voxels.y * voxels.z * 2 and map_bytes.size() == voxels.x * voxels.z * 2 \
		and billow_bytes.size() == noise_voxels * noise_voxels * noise_voxels and wisp_bytes.size() == billow_bytes.size()


func voxel_size() -> Vector3:
	return Vector3(tile_size / float(voxels.x), height / float(voxels.y), tile_size / float(voxels.z))


## How far a stored distance may be over the true one, in metres: reading between voxels spreads
## the cloud by up to one and a little over, and a byte only holds 256 steps.
func margin() -> float:
	return voxel_size().length() * 1.1 + reach / 127.0


func make_shape() -> ImageTexture3D:
	return _make_volume(shape_bytes, voxels, Image.FORMAT_RG8, 2)


func make_map() -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(voxels.x, voxels.z, false, Image.FORMAT_RG8, map_bytes))


func make_billows() -> ImageTexture3D:
	return _make_volume(billow_bytes, Vector3i.ONE * noise_voxels, Image.FORMAT_R8, 1)


func make_wisps() -> ImageTexture3D:
	return _make_volume(wisp_bytes, Vector3i.ONE * noise_voxels, Image.FORMAT_R8, 1)


func _make_volume(bytes: PackedByteArray, size: Vector3i, format: Image.Format, channels: int) -> ImageTexture3D:
	var slice: int = size.x * size.y * channels
	var images: Array[Image] = []
	for z: int in size.z:
		images.append(Image.create_from_data(size.x, size.y, false, format, bytes.slice(z * slice, (z + 1) * slice)))
	var texture: ImageTexture3D = ImageTexture3D.new()
	texture.create(format, size.x, size.y, size.z, false, images)
	return texture
