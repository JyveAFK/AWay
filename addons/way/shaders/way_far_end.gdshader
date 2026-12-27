shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Plain haze closing the end of the view.

#include "way_light.gdshaderinc"

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = scene_colour(haze_light(world_pos, CAMERA_POSITION_WORLD, 1.0));
}
