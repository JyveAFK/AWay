shader_type spatial;
// The rock wall at the start of the Way: bands of strata, lit from the centre line.

#include "way_light.gdshaderinc"

uniform sampler2D detail_noise : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 rock_color : source_color = vec3(0.42, 0.38, 0.34);
uniform vec3 band_color : source_color = vec3(0.27, 0.24, 0.23);
uniform float band_width = 420.0; // Metres from one band to the next.
uniform float relief : hint_range(1.0, 6.0) = 2.0;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 light_from; // View space.

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 p = way_out(world_pos);
	float n_fine = texture(detail_noise, p / 220.0).r;
	float n_mid = texture(detail_noise, p / 1500.0).r;
	float n_big = texture(detail_noise, p / 7000.0).r;
	float band = 0.5 + 0.5 * sin((p.y + p.x * 0.18 + n_big * 700.0 + n_mid * 120.0) / band_width * TAU);
	vec3 colour = mix(source_light(rock_color), source_light(band_color), smoothstep(0.1, 0.9, band) * 0.6) * (0.5 + 0.6 * n_fine + 0.4 * n_mid);

	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(colour * (1.0 - haze));
	EMISSION = scene_colour(haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(world_normal), 0.0)).xyz);
	// Rock nearer the line gets more of its light.
	float nearer = min(way_radius / max(length(p), 1.0), 3.0);
	light_from = (VIEW_MATRIX * vec4(way_light_from(world_pos) * nearer, 0.0)).xyz;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float full = length(light_from);
		float facing = clamp(dot(NORMAL, light_from) / full, 0.0, 1.0);
		DIFFUSE_LIGHT += pow(facing, relief) * full * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
