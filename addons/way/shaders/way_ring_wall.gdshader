shader_type spatial;
render_mode cull_back;
// The side walls of a Ringworld and its ribs (see WayRingWalls). UV = metres round and metres up, on ribs metres along them. CUSTOM0 = the way
// back onto the wall or roof behind: ribs sink into it with distance, where the roof's own shader paints them.

#include "way_ring_shell.gdshaderinc"

uniform vec3 wall_color : source_color = vec3(0.46, 0.49, 0.53);
uniform vec2 panel_size = vec2(781.25, 500.0); // Metres round and up. A whole number has to fit between two ribs.
uniform float rib_reach = 90000.0; // Metres away at which ribs have sunk in.

varying flat float is_rib;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	is_rib = COLOR.r;
	float sunk = smoothstep(0.6, 1.0, distance(world_pos, CAMERA_POSITION_WORLD) / rib_reach);
	VERTEX += CUSTOM0.xyz * sunk;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	shell_up = (VIEW_MATRIX * vec4(-normalize(way_out(world_pos)), 0.0, 0.0)).xyz;
}

float random(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// How much lighter or darker each panel is, evening out where panels get smaller than a few pixels.
float tone(vec2 at, vec2 size) {
	vec2 p = at / size;
	float small = clamp(max(fwidth(p.x), fwidth(p.y)) * 2.0, 0.0, 1.0);
	return mix(random(floor(p)) - 0.5, 0.0, small);
}

void fragment() {
	vec3 colour = source_light(rib_color);
	if (is_rib < 0.5) {
		vec2 at = UV;
		colour = source_light(wall_color) * (1.0 + tone(at, panel_size) * 0.22 + tone(at, panel_size / 8.0) * 0.14);
		float seams = max(lines(at.x, panel_size.x, 14.0), lines(at.y, panel_size.y, 14.0));
		seams = max(seams, 0.5 * max(lines(at.x, panel_size.x / 8.0, 2.0), lines(at.y, panel_size.y / 8.0, 2.0)));
		colour *= 1.0 - 0.45 * seams;
		colour = mix(colour, source_light(rib_color), lines(at.x, rib_spacing, rib_width));
	} else {
		colour *= 1.0 - 0.3 * lines(UV.y, 1000.0, 15.0); // Joints.
	}
	// On the far arch the walls are thinner than a pixel: bright, they would sparkle.
	colour *= mix(1.0, 0.45, smoothstep(150000.0, 500000.0, distance(world_pos, CAMERA_POSITION_WORLD)));
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(colour * (1.0 - haze));
	EMISSION = scene_colour(haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += shell_light(NORMAL, normalize(shell_up)) * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
