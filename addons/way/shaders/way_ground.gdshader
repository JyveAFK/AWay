shader_type spatial;
// Colours the ground from height, slope and the climate values stored per vertex
// (COLOR.r = moisture, COLOR.g = forest cover), lit from the centre line. From NoisyTerrain's
// terrain.gdshader. Up is towards the centre line, height is measured from the tube wall, and
// textures lie on (metres around, metres along).

#include "way_light.gdshaderinc"

uniform sampler2D detail_noise : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float around_fit = 1.0; // Makes a whole number of textures fit around the tube.
uniform float along_wrap = 0.0; // How far the world has been moved back, within one texture.
// Above 1 makes slopes darker than they would really be, to bring out the shape of the land:
// light from straight overhead is flat.
uniform float relief : hint_range(1.0, 6.0) = 2.5;

uniform vec3 sand_color_a : source_color = vec3(0.70, 0.52, 0.34);
uniform vec3 sand_color_b : source_color = vec3(0.80, 0.66, 0.45);
uniform vec3 grass_dry_color : source_color = vec3(0.50, 0.47, 0.25);
uniform vec3 grass_lush_color : source_color = vec3(0.24, 0.40, 0.13);
uniform vec3 forest_color : source_color = vec3(0.10, 0.20, 0.07); // Canopy seen from afar.
uniform vec3 rock_color : source_color = vec3(0.36, 0.33, 0.30);
uniform vec3 rock_dry_color : source_color = vec3(0.55, 0.36, 0.25);

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 light_from; // View space.

// How many levels coarser the shown cell across each edge is (start, far end, two sides); set per
// cell by WayWorld. Edge points move onto the coarser cell's edge (CUSTOM0 holds the moves for
// 1 to 4 levels, UV.x which edge the point is on), so no crack or skirt shows.
instance uniform vec4 edge_drop = vec4(0.0);

void vertex() {
	int edge = int(UV.x + 0.5);
	if (edge > 0) {
		int drop = int(edge_drop[edge - 1] + 0.5);
		if (drop > 0) {
			// The centre line is way_radius above the cell's own origin.
			VERTEX.xy += normalize(vec2(0.0, way_radius) - VERTEX.xy) * CUSTOM0[drop - 1];
		}
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 up = vec3(-normalize(world_pos.xy), 0.0);
	vec3 across = vec3(-up.y, up.x, 0.0);
	vec3 n = normalize(world_normal);
	vec2 ground = vec2(UV.y * around_fit, world_pos.z + along_wrap);
	float dist = length(VERTEX);
	float n_fine = texture(detail_noise, ground / 16.0).r;
	float n_mid = texture(detail_noise, ground / 128.0).r;
	float n_big = texture(detail_noise, ground / 1024.0).r;

	// Fine bumps close to the camera.
	vec3 bump = texture(detail_normal, ground / 32.0).rgb * 2.0 - 1.0;
	n = normalize(n + (across * bump.x + vec3(0.0, 0.0, bump.y)) * 0.35 * smoothstep(500.0, 30.0, dist));

	float slope = 1.0 - dot(n, up);
	float moist = COLOR.r + (n_big - 0.5) * 0.25 + (n_mid - 0.5) * 0.1;

	vec3 sand = mix(sand_color_a, sand_color_b, n_big);
	vec3 grass = mix(grass_dry_color, grass_lush_color, smoothstep(0.35, 0.65, moist)) * (0.6 + 0.4 * n_mid + 0.4 * n_big);
	vec3 colour = mix(sand, grass, smoothstep(0.17, 0.29, moist));
	// Broken forest edges and clearings, rather than a smooth blend.
	float trees_here = smoothstep(0.35, 0.6, COLOR.g + (n_big - 0.5) * 0.7 + (n_mid - 0.5) * 0.6);
	colour = mix(colour, forest_color * (0.4 + 0.7 * n_mid + 0.5 * n_big), trees_here * 0.9);
	vec3 rock = mix(rock_dry_color, rock_color, smoothstep(0.3, 0.5, moist)) * (0.65 + 0.7 * n_fine * n_mid * 2.0);
	colour = mix(colour, rock, smoothstep(0.14, 0.26, slope + (n_mid - 0.5) * 0.1));

	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = colour * (1.0 - haze);
	EMISSION = haze_light(world_pos, CAMERA_POSITION_WORLD, haze);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	light_from = (VIEW_MATRIX * vec4(way_light_from(world_pos), 0.0)).xyz;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// Takes the light's colour, energy and shadow, but not its direction.
		float full = length(light_from);
		float facing = clamp(dot(NORMAL, light_from) / full, 0.0, 1.0);
		DIFFUSE_LIGHT += pow(facing, relief) * full * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
