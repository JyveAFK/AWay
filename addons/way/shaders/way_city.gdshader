shader_type spatial;
// The floating city: plain colours, with rows of windows where the colour's alpha is about 0.5.
// It floats in the gap in the line, so it is lit by the line beyond both its ends and by the bright
// land all round it, rather than from one side.

#include "way_light.gdshaderinc"

uniform vec2 window_size = vec2(6.0, 4.0); // Metres from one window to the next, across and up.
uniform float lit_share : hint_range(0.0, 1.0) = 0.4;
uniform vec3 window_color : source_color = vec3(1.0, 0.82, 0.55);
uniform vec3 glass_color : source_color = vec3(0.2, 0.28, 0.36);
uniform float window_glow : hint_range(0.0, 8.0) = 0.9;

varying vec3 world_pos;
varying vec2 on_wall; // Metres across and up the wall.
varying flat float windows;
varying flat float which;
varying vec3 inward; // View space: towards the centre line.

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 metres = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	on_wall = vec2(abs(NORMAL.x) > 0.5 ? metres.z : metres.x, metres.y);
	windows = COLOR.a < 0.75 && abs(NORMAL.y) < 0.5 ? 1.0 : 0.0;
	which = float(INSTANCE_ID % 1024) + NORMAL.x * 0.3 + NORMAL.z * 0.7;
	inward = (VIEW_MATRIX * vec4(-normalize(way_out(world_pos) + vec2(1e-4)), 0.0, 0.0)).xyz;
}

float random(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 p = on_wall / window_size;
	// Windows smaller than a pixel or so turn into their average, so they never shimmer.
	float blur = clamp(max(fwidth(p.x), fwidth(p.y)) * 1.5, 0.0, 1.0);
	vec2 inside = step(abs(fract(p) - 0.5), vec2(0.36, 0.3));
	float glass = mix(inside.x * inside.y, 0.43, blur) * windows;
	float lit = mix(step(random(floor(p) + which * 7.0), lit_share), lit_share, blur);

	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(mix(COLOR.rgb, source_light(glass_color), glass) * blob_shade(world_pos, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * (1.0 - haze));
	EMISSION = scene_colour(source_light(window_color) * window_glow * glass * lit * (1.0 - haze) + haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = 0.8;
	SPECULAR = 0.1;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float ends = abs(dot(NORMAL, (VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz));
		float facing = dot(NORMAL, inward);
		DIFFUSE_LIGHT += (0.4 + 0.45 * ends + 0.2 * facing * facing) * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
