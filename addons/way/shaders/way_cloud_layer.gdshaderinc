// Where the clouds are: a flat, repeating block of cloud (WayCloudData) rolled into a shell round
// the centre line. Shared by the march and by what draws its image. WayClouds fills these in.
// Needs way_light.gdshaderinc first.

uniform sampler2D cloud_map : filter_linear, repeat_enable; // R = cloud overhead, G = where clouds thin out last.
uniform float cloud_base = 3600.0; // Distance from the centre line to the bottom of the clouds.
uniform float cloud_top = 2200.0; // And to their top, which is nearer the line.
uniform float cloud_tiles = 1.0; // Blocks round the tube.
uniform float cloud_tile_length = 18000.0; // Metres along the Way in one block.
uniform float cloud_along = 0.0; // Scene z to block z, within one block.
uniform float cloud_turn = 0.0; // How far the clouds have turned round the centre line, in radians.
uniform float cloud_amount = 0.5;

// Around the tube, height through the shell, along the Way: all 0 to 1 over one block.
vec3 cloud_place(vec3 world) {
	vec2 out_from_line = way_out(world);
	float r = length(out_from_line);
	return vec3((atan(out_from_line.x, -out_from_line.y) - cloud_turn) / TAU * cloud_tiles, (cloud_base - r) / (cloud_base - cloud_top), (world.z + cloud_along) / cloud_tile_length);
}

// How much the amount setting takes away here: 0 nothing, 1 all.
float cloud_thinning(float keep) {
	return clamp((1.0 - keep - cloud_amount) * 5.0, 0.0, 1.0);
}

// The cloud image is three columns. Each pair is the near clouds, up to where the view passes
// closest to the centre line, and the far ones beyond it, so that the line and the city can be drawn
// between them. First near colour, then far colour; the third column is half as wide, with
// near depth at the top and far depth below: where the cloud starts and where it is half opaque.
const float CLOUD_DEPTH_MOST = 600000.0;
const float NO_CLOUD = -1.0;

vec2 pack_cloud_depth(float d) {
	float v = d < 0.0 ? 1.0 : min(log2(1.0 + d / 50.0) / log2(1.0 + CLOUD_DEPTH_MOST / 50.0), 0.995);
	v *= 255.0;
	return vec2(floor(v) / 255.0, fract(v));
}

float unpack_cloud_depth(vec2 v) {
	float d = (floor(v.x * 255.0 + 0.5) + v.y) / 255.0;
	return d > 0.997 ? NO_CLOUD : (exp2(d * log2(1.0 + CLOUD_DEPTH_MOST / 50.0)) - 1.0) * 50.0;
}
