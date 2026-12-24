// Clouds painted on land and lakes too far away for real ones, as on the far arch of a Ringworld. They take over where
// way_cloud_march.gdshader lets its clouds fade out. WayClouds fills these in, when its paint_far is on.
// Needs way_light.gdshaderinc first.

#include "way_cloud_layer.gdshaderinc"

uniform float far_clouds = 0.0; // Metres away at which the real clouds have gone. 0 = none are painted.
uniform sampler2D far_cloud_map : filter_linear_mipmap, repeat_enable; // How much of the land is hidden, with four amounts of cloud:
const vec4 FAR_CLOUD_AMOUNTS = vec4(0.125, 0.25, 0.5, 1.0); // these. WayClouds has them too: keep in step.
const float BANK_SIZE = 7.0; // How many times larger the banks far away are.
uniform vec3 far_cloud_color : source_color = vec3(0.93, 0.94, 0.96);

// How much of the ground here is behind painted cloud, from 0 to 1. far = metres from the camera.
float far_cloud_cover(vec3 world, float far) {
	float texel = cloud_tile_length / float(textureSize(far_cloud_map, 0).x);
	float lod = log2(max(length(fwidth(world)) * 0.6 / texel, 1.0)); // Not from the coordinates, which jump where the ring meets itself.
	float share = far_clouds > 0.0 ? smoothstep(0.6, 0.95, far / far_clouds) : 0.0;
	if (share <= 0.0) {
		return 0.0;
	}
	vec2 place = cloud_place(world).xz;
	vec4 covers = textureLod(far_cloud_map, place, lod);
	// So far off that single clouds are dots, all alike: the same shapes many times larger, as banks and streets of cloud.
	float banks = smoothstep(80000.0, 250000.0, far);
	if (banks > 0.0) {
		float round_it = round(cloud_tiles / BANK_SIZE); // Whole, so that they meet.
		vec2 larger = vec2((cloud_region + cloud_round(way_out(world))) / TAU * round_it, (world.z - way_start) / cloud_tile_length / BANK_SIZE + 0.3);
		covers = mix(covers, textureLod(far_cloud_map, larger, max(lod - log2(BANK_SIZE), 0.0)), banks);
	}
	float amount = max(cloud_amount_at(world), 0.0);
	float cover = covers.x * min(amount / FAR_CLOUD_AMOUNTS.x, 1.0);
	cover = mix(cover, covers.y, clamp((amount - 0.125) / 0.125, 0.0, 1.0));
	cover = mix(cover, covers.z, clamp((amount - 0.25) / 0.25, 0.0, 1.0));
	cover = mix(cover, covers.w, clamp((amount - 0.5) / 0.5, 0.0, 1.0));
	return cover * share;
}
