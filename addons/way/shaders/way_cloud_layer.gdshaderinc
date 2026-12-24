// Where the clouds are: a flat, repeating block of cloud (WayCloudData) rolled into a shell round
// the centre line. Shared by the march and by what draws its image. WayClouds fills these in.
// Needs way_light.gdshaderinc first.

uniform sampler2D cloud_map : filter_linear, repeat_enable; // R = cloud overhead, G = where clouds thin out last.
uniform float cloud_base = 3600.0; // Distance from the centre line to the bottom of the clouds.
uniform float cloud_top = 2200.0; // And to their top, which is nearer the line.
uniform float cloud_tiles = 1.0; // Blocks round the tube.
uniform float cloud_tile_length = 18000.0; // Metres along the Way in one block.
uniform float cloud_along = 0.0; // Scene z to block z, within one block.
// Places round the tube are counted from below the camera, so that they stay exact in a Ringworld, far from its middle:
uniform vec2 cloud_from = vec2(0.0, 1.0); // the sine and cosine of the angle there,
uniform float cloud_turn = 0.0; // and where in a block that is, 0 to 1. It changes as the clouds turn round the centre line.
uniform float cloud_amount = 0.5;
uniform float cloud_variety = 0.0; // How much cloudier some regions are than others.
uniform float cloud_wall_gap = 0.0; // Metres from a Ringworld's walls without clouds. 0 = they go right up to them.
uniform float cloud_region = 0.0; // The angle of cloud_from in radians, less how far the clouds have turned.

// How far round the tube a place is from the camera, in radians. out_from_line = way_out(world).
float cloud_round(vec2 out_from_line) {
	return atan(out_from_line.x * cloud_from.y + out_from_line.y * cloud_from.x, out_from_line.x * cloud_from.x - out_from_line.y * cloud_from.y);
}

// How much cloud a Ringworld's walls keep away here: 1 near them and outside, 0 from twice cloud_wall_gap inwards.
float cloud_kept_off(vec3 world) {
	if (ring_half <= 0.0 || cloud_wall_gap <= 0.0) {
		return 0.0;
	}
	return 1.0 - smoothstep(cloud_wall_gap, cloud_wall_gap * 2.0, ring_half - abs(world.z - ring_middle));
}

// How cloudy it is at a place: the amount setting, more in some regions and less in others, and little near walls. Below 0
// for none at all, as 0 leaves a little of the thickest clouds.
float cloud_amount_at(vec3 world) {
	float kept_off = 2.0 * cloud_kept_off(world);
	if (cloud_variety <= 0.0) {
		return cloud_amount - kept_off;
	}
	// Whole numbers of waves round the ring, so that they meet.
	float turn = cloud_region + cloud_round(way_out(world));
	float along = (world.z - way_start) / 1000.0;
	float wave = 0.5 * sin(turn * 19.0 + along / 17.0 + 2.0 * sin(turn * 7.0)) + 0.3 * sin(turn * 47.0 - along / 9.0 + 1.0) + 0.2 * sin(turn * 101.0 + along / 5.0 + 4.0);
	return clamp(cloud_amount * (1.0 + 1.5 * cloud_variety * wave), 0.0, 1.0) - kept_off;
}

// Around the tube, height through the shell, along the Way: all 0 to 1 over one block.
vec3 cloud_place(vec3 world) {
	vec2 out_from_line = way_out(world);
	float r = length(out_from_line);
	return vec3(cloud_round(out_from_line) / TAU * cloud_tiles + cloud_turn, (cloud_base - r) / (cloud_base - cloud_top), (world.z + cloud_along) / cloud_tile_length);
}

// How much is taken away here with this amount of cloud: 0 nothing, 1 all.
float cloud_thinning(float keep, float amount) {
	return clamp((1.0 - keep - amount) * 5.0, 0.0, 1.0);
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
