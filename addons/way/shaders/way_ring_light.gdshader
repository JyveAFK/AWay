shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The light in the middle of a Ringworld: a bright disc with a soft glow round it (see WayRingLight).

#include "way_light.gdshaderinc"

uniform float ball_share = 0.1; // The ball's width as a share of the whole.
uniform float ball_brightness = 8.0;
uniform float halo_brightness = 0.5;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float out_from = length(UV - 0.5) * 2.0;
	float disc = 1.0 - smoothstep(ball_share * 0.9, ball_share, out_from);
	float halo = pow(max(1.0 - out_from, 0.0), 4.0) * halo_brightness;
	ALBEDO = scene_colour(source_light(line_color) * (disc * ball_brightness + halo) * (1.0 - haze_amount(world_pos, CAMERA_POSITION_WORLD)));
}
