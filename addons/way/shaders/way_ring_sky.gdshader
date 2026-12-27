shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Stars behind a Ringworld, and its air in front of them (see WayRingSky).

#include "way_light.gdshaderinc"

#include "way_stars.gdshaderinc"

varying vec3 ray_out;

void vertex() {
	ray_out = mat3(MODEL_MATRIX) * VERTEX;
}

void fragment() {
	vec3 ray = normalize(ray_out);
	float hidden = ring_sky(CAMERA_POSITION_WORLD, ray);
	// Of the ray, as the face jumps from one side of the stars' cube to the next.
	vec3 sky = starry_sky(ray, length(fwidth(ray)));
	ALBEDO = scene_colour(sky * (1.0 - hidden) + ring_haze(hidden));
}
