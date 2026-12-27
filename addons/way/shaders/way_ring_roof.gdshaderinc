// The clear roof of a Ringworld, seen from below (way_ring_roof) or from outside on the far side of the ring
// (way_ring_roof_outside). UV = metres round and metres across. The ribs are painted on it too, for where they are
// too far away to be drawn as solid things.

#include "way_ring_shell.gdshaderinc"

uniform vec3 sheen_color : source_color = vec3(0.80, 0.90, 1.0);
uniform float sheen : hint_range(0.0, 1.0) = 0.3; // How much the glass shows when seen at a slant.
uniform vec2 pane_size = vec2(3125.0, 3000.0); // Metres round and across. A whole number has to fit between two ribs.
uniform float pane_line = 30.0; // Width of the frames between panes, in metres.
uniform float pane_strength : hint_range(0.0, 1.0) = 0.5;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	shell_up = (VIEW_MATRIX * vec4(-normalize(way_out(world_pos)), 0.0, 0.0)).xyz;
}

void fragment() {
	float rib = lines(UV.x, rib_spacing, rib_width);
	float frame = max(lines(UV.x + pane_size.x * 0.5, pane_size.x, pane_line), lines(UV.y, pane_size.y, pane_line));
	float solid = max(rib, frame * pane_strength);
	float slant = 1.0 - abs(dot(normalize(world_normal), normalize(world_pos - CAMERA_POSITION_WORLD)));
	float glass = sheen * (0.04 + 0.96 * slant * slant * slant * slant);
	float alpha = 1.0 - (1.0 - solid) * (1.0 - glass);
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(mix(source_light(sheen_color), source_light(rib_color), solid / max(alpha, 1e-4)) * (1.0 - haze));
	EMISSION = scene_colour(haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ALPHA = alpha;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// From below the ribs show their dark side, from outside the lit one.
		float facing = dot(normalize(VIEW), normalize(shell_up)) > 0.0 ? 0.9 : bounce;
		DIFFUSE_LIGHT += facing * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += 0.3 * ATTENUATION * LIGHT_COLOR / PI;
	}
}
