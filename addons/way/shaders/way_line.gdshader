shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;
// The glowing centre line: a tube with soft edges that fades out around the camera.

#include "way_light.gdshaderinc"

uniform float brightness = 3.0;
uniform float near_fade = 1500.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// How far off the middle of the tube the view passes, 0 to 1: worked out rather than read from
	// the normal, which is no use on so long and thin a shape.
	vec3 ray = normalize(world_pos - CAMERA_POSITION_WORLD);
	float side = abs(CAMERA_POSITION_WORLD.x * ray.y - CAMERA_POSITION_WORLD.y * ray.x) / max(length(ray.xy), 1e-5);
	float soft = 1.0 - smoothstep(0.35, 1.0, side / line_radius);
	float d = distance(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = line_color * brightness;
	ALPHA = soft * line_lit(world_pos.z) * smoothstep(near_fade * 0.1, near_fade + 0.01, d) * (1.0 - haze_amount(world_pos, CAMERA_POSITION_WORLD));
}
