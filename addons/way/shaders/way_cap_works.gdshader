shader_type spatial;
// The stonework of the end cap: pale panels, rows of windows and strips of light. Vertex colours
// from WayCapBuilder: red = a light, green = has windows, blue = in the passage,
// alpha = how much daylight gets there. UVs are metres.

#include "way_light.gdshaderinc"

uniform vec3 stone_color : source_color = vec3(0.54, 0.51, 0.47);
uniform vec3 passage_color : source_color = vec3(0.46, 0.47, 0.48);
uniform vec2 panel_size = vec2(120.0, 60.0); // Metres. The builder fits a whole number of 120 round every ring.
uniform vec2 window_size = vec2(15.0, 12.0);
uniform float lit_share : hint_range(0.0, 1.0) = 0.45;
uniform vec3 window_color : source_color = vec3(1.0, 0.82, 0.55);
uniform float window_glow : hint_range(0.0, 8.0) = 0.9;
uniform vec3 strip_color : source_color = vec3(1.0, 0.86, 0.62);
uniform float strip_glow : hint_range(0.0, 16.0) = 2.0;

varying vec3 world_pos;
varying vec3 light_from; // View space.

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float random(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	// Panels and windows smaller than a pixel or so turn into their average, so they never shimmer.
	vec2 panel = UV / panel_size;
	vec2 wide = fwidth(panel);
	float panel_blur = clamp(max(wide.x, wide.y) * 1.5, 0.0, 1.0);
	vec2 to_joint = (0.5 - abs(fract(panel) - 0.5)) * panel_size;
	float joint = 1.0 - smoothstep(0.6, 1.6, min(to_joint.x, to_joint.y));
	float shade = mix(0.86 + 0.24 * random(floor(panel)), 0.98, panel_blur) * (1.0 - 0.45 * joint * (1.0 - panel_blur));
	vec2 pane = UV / window_size;
	vec2 pane_wide = fwidth(pane);
	float blur = clamp(max(pane_wide.x, pane_wide.y) * 1.5, 0.0, 1.0);
	vec2 inside = step(abs(fract(pane) - 0.5), vec2(0.3, 0.2));
	float glass = mix(inside.x * inside.y, 0.24, blur) * step(0.5, COLOR.g);
	float lit = mix(step(random(floor(pane) + 7.0), lit_share), lit_share, blur);
	float strip = step(0.5, COLOR.r);
	float in_passage = step(0.5, COLOR.b);

	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	vec3 colour = mix(source_light(stone_color), source_light(passage_color), in_passage) * shade * COLOR.a;
	ALBEDO = scene_colour(mix(colour, vec3(0.08, 0.1, 0.12), glass) * (1.0 - strip) * (1.0 - haze));
	EMISSION = scene_colour((source_light(window_color) * window_glow * glass * lit + source_light(strip_color) * strip_glow * strip) * (1.0 - haze)
			+ haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = 0.9;
	SPECULAR = 0.0;
	// The line runs down the passage too, so it is lit from the middle all the way along.
	float nearer = min(way_radius / max(length(way_out(world_pos)), 1.0), 3.0);
	vec3 inward = vec3(-normalize(way_out(world_pos) + vec2(1e-4)), 0.0);
	light_from = (VIEW_MATRIX * vec4(mix(way_light_from(world_pos) * nearer, inward, in_passage), 0.0)).xyz;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float full = length(light_from);
		float facing = clamp(dot(NORMAL, light_from) / full, 0.0, 1.0);
		DIFFUSE_LIGHT += (0.15 + 0.85 * facing) * full * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
