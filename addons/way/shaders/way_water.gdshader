shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never;
// The lakes: a curved sheet at one distance from the centre line (see WayWater). From
// NoisyTerrain's water.gdshader, with up towards the centre line. Shallow water is clear and
// turquoise, deep water dark blue, read from how far the ground is behind the surface. There is
// no sky to reflect, so the reflection is worked out: the far side of the tube through the haze,
// and the line itself.

#include "way_light.gdshaderinc"
#include "way_cloud_far.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D wave_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float along_wrap = 0.0; // How far the world has been moved back, within one texture.
uniform vec3 shallow_color : source_color = vec3(0.10, 0.46, 0.46);
uniform vec3 deep_color : source_color = vec3(0.02, 0.11, 0.24);
uniform vec3 land_color : source_color = vec3(0.30, 0.36, 0.22); // The far side, as reflected.
uniform float clear_depth = 30.0;
uniform float ripples = 0.25;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Nothing behind the start.
	VERTEX.z += max(way_begins - world_pos.z, 0.0);
	world_pos.z = max(world_pos.z, way_begins);
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	// The two renderers store depth differently, so each gets its own conversion.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 behind = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	behind.xyz /= behind.w;
	float through = max(VERTEX.z - behind.z, 0.0); // Metres of water the view passes through.
	float d = clamp(through / clear_depth, 0.0, 1.0);

	vec3 up = vec3(-normalize(way_out(world_pos)), 0.0);
	vec3 across = vec3(up.y, -up.x, 0.0);
	vec2 uv = vec2(UV.x, world_pos.z + along_wrap);
	vec3 w1 = texture(wave_normal, uv / 32.0 + TIME * vec2(0.012, 0.007)).rgb * 2.0 - 1.0;
	vec3 w2 = texture(wave_normal, uv / 128.0 - TIME * vec2(0.006, 0.009)).rgb * 2.0 - 1.0;
	float far = length(VERTEX);
	vec2 tilt = (w1.xy + w2.xy) * ripples * smoothstep(6000.0, 100.0, far);
	vec3 n = normalize(up + across * tilt.x + vec3(0.0, 0.0, tilt.y));

	vec3 view = normalize(world_pos - CAMERA_POSITION_WORLD);
	vec3 bounce = reflect(view, n);
	float flat_part = max(dot(bounce.xy, bounce.xy), 1e-4);
	vec2 from_line = way_out(world_pos);
	float to_line = max(-dot(from_line, bounce.xy) / flat_part, 0.0); // To where it passes nearest the line.
	float miss = abs(from_line.x * bounce.y - from_line.y * bounce.x) / sqrt(flat_part);
	// Ripples too small to see blur the line's reflection instead.
	float blur = line_radius * mix(1.5, 1.5 + ripples * 30.0, smoothstep(100.0, 6000.0, far));
	float line = exp(-miss * miss / (blur * blur)) * line_radius * 1.5 / blur * step(1.0, to_line);
	float murk = 1.0 - exp2(-pow(to_line * 2.0 / haze_distance, haze_curve));
	vec3 mirror = mix(source_light(land_color), source_light(haze_color), max(murk, 0.35)) + source_light(line_color) * line * 3.0 * (1.0 - murk);
	if (ring_half > 0.0) { // There is a sky, and the light is one point.
		bounce += up * 2.0 * max(-dot(bounce, up), 0.0); // Off the back of a ripple: it goes up after all.
		float off = distance(bounce, up);
		mirror = ring_mirror(world_pos, bounce) + source_light(line_color) * exp(-off * off / 0.003) * 2.0;
	}
	float shine = 0.02 + 0.98 * pow(1.0 - clamp(-dot(view, n), 0.0, 1.0), 5.0);

	float clear = mix(0.0, 0.97, smoothstep(0.0, 0.04, d) * 0.35 + smoothstep(0.0, 0.5, d) * 0.65);
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	float cloud = far_cloud_cover(world_pos, far);
	float alpha = mix(max(clear, shine), 1.0, cloud);
	ALPHA = alpha * (1.0 - water_painted(far));
	float shade = blob_shade(world_pos, up);
	ALBEDO = scene_colour(mix(mix(source_light(shallow_color), source_light(deep_color), sqrt(d)) * shade * (1.0 - shine), source_light(far_cloud_color), cloud) * (1.0 - haze));
	EMISSION = scene_colour(mirror * shine * shade / alpha * (1.0 - cloud) * (1.0 - haze) + haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// Water is lit from straight overhead everywhere, so only how much light matters.
		DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
