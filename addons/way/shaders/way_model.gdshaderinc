// Your own models: albedo, normal, roughness and emissive textures, with the Way's light, haze and
// glider shadow. way_model.gdshader and way_model_two_sided.gdshader are this with one side of each
// face drawn, or both.

#include "way_light.gdshaderinc"
#include "way_tree_fade.gdshaderinc" // For tree_dither() only.

group_uniforms textures;
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emission_texture : source_color, hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;

group_uniforms look;
uniform vec4 albedo_color : source_color = vec4(1.0); // Multiplies the texture.
uniform float normal_strength : hint_range(0.0, 4.0) = 1.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 1.0; // Multiplies the texture.
uniform vec4 emission_color : source_color = vec4(1.0); // Multiplies the texture.
uniform float emission_strength : hint_range(0.0, 16.0) = 1.0;
uniform float shine : hint_range(0.0, 1.0) = 0.5; // How strongly it reflects. 0.5 suits nearly everything.
uniform float vertex_colors : hint_range(0.0, 1.0) = 1.0; // Vertex colours, and the slight tint each town building has.
uniform float alpha_cutoff : hint_range(-0.01, 1.0) = -0.01; // Holes where the albedo texture's alpha is below this. Below 0 = off.

group_uniforms mapping;
uniform vec4 roughness_channel = vec4(1.0, 0.0, 0.0, 0.0); // Which channel roughness is in. Green for a packed glTF texture.
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);

group_uniforms;
// Set by the scripts for each thing drawn, so a material can be shared between them.
instance uniform vec2 fade_range = vec2(1e9, 2e9); // Metres between which it dissolves: buildings in towns.
instance uniform float floating = 0.0; // 1 = near the centre line, so lit from all round: the city.

varying vec3 world_pos;
varying vec3 light_from; // View space.
varying flat float shown;
varying float clear; // What the haze leaves. Set in fragment(), for light().

void vertex() {
	shown = 1.0 - smoothstep(fade_range.x, fade_range.y, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	if (shown <= 0.0) {
		VERTEX = vec3(0.0);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	light_from = (VIEW_MATRIX * vec4(way_light_from(world_pos), 0.0)).xyz;
	UV = UV * uv_scale + uv_offset;
}

void fragment() {
	vec4 colour = texture(albedo_texture, UV);
	if (tree_dither(FRAGCOORD.xy) >= shown || colour.a < alpha_cutoff) {
		discard;
	}
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	clear = 1.0 - haze;
	ALBEDO = scene_colour(source_light(colour.rgb) * source_light(albedo_color.rgb) * mix(vec3(1.0), COLOR.rgb, vertex_colors)
			* blob_shade(world_pos, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * clear);
	EMISSION = scene_colour(source_light(texture(emission_texture, UV).rgb) * source_light(emission_color.rgb) * emission_strength * clear
			+ haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	NORMAL_MAP = texture(normal_texture, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = dot(texture(roughness_texture, UV), roughness_channel) * roughness_value;
	SPECULAR = shine * clear;
}

// The highlight of a light on a surface, as Godot's own materials have it (GGX).
float highlight(vec3 normal, vec3 view, vec3 to_light, float roughness) {
	vec3 between = normalize(view + to_light);
	float a = max(roughness * roughness, 0.01);
	float a2 = a * a;
	float nl = max(dot(normal, to_light), 0.0);
	float nv = max(dot(normal, view), 1e-3);
	float nh = max(dot(normal, between), 0.0);
	float d = nh * nh * (a2 - 1.0) + 1.0;
	float bounce = 0.08 * shine;
	float edge = bounce + (1.0 - bounce) * pow(1.0 - max(dot(to_light, between), 0.0), 5.0) * step(0.001, shine);
	return a2 / (PI * d * d) * 0.5 / max(mix(2.0 * nl * nv, nl + nv, a), 1e-3) * edge * nl;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// As in way_building: some light comes up off the ground, or walls would be black.
		float full = length(light_from);
		vec3 from = light_from / full;
		float facing = dot(NORMAL, from);
		float lit = (max(facing, 0.0) * 0.65 + (facing * 0.5 + 0.5) * 0.35) * full;
		// As in way_city: lit by the line beyond both ends and by the land all round.
		float ends = dot(NORMAL, (VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz);
		lit = mix(lit, 0.4 + 0.45 * abs(ends) + 0.2 * facing * facing, floating);
		DIFFUSE_LIGHT += lit * ATTENUATION * LIGHT_COLOR / PI;
		SPECULAR_LIGHT += highlight(NORMAL, VIEW, from, ROUGHNESS) * full * (1.0 - floating) * clear * ATTENUATION * LIGHT_COLOR;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
		SPECULAR_LIGHT += highlight(NORMAL, VIEW, LIGHT, ROUGHNESS) * clear * ATTENUATION * LIGHT_COLOR;
	}
}
