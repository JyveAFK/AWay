shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// The light of the chamber beyond the end cap, at the far end of the passage: bright round the
// centre line, hazy towards the edge.

#include "way_light.gdshaderinc"

uniform float opening_radius = 900.0;
uniform vec3 chamber_color : source_color = vec3(0.98, 0.93, 0.80);
uniform float brightness : hint_range(0.0, 8.0) = 1.1;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float out_from_middle = length(way_out(world_pos)) / opening_radius;
	vec3 colour = mix(source_light(chamber_color), source_light(haze_color), smoothstep(0.0, 1.0, out_from_middle)) * brightness;
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(colour * (1.0 - haze) + haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
}
