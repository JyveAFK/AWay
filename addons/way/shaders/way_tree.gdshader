shader_type spatial;
render_mode cull_disabled;
// Close-up tree models. WayTrees gives each surface of the tree mesh its own copy of this
// material, filled in from that surface's StandardMaterial3D, so your mesh keeps its look and
// still fades by distance, dissolving into the impostor further out. From NoisyTerrain's
// tree.gdshader, lit from the centre line.

#include "way_light.gdshaderinc"
#include "way_tree_fade.gdshaderinc"
#include "way_tree_look.gdshaderinc"

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_vertex_color = true;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.9;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform float alpha_scissor = -1.0; // Below 0 = off.

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	tree = tree_state(base, INSTANCE_CUSTOM);
	snowy = INSTANCE_CUSTOM.w;
	if (tree.y <= 0.0 || tree.z <= 0.0) {
		VERTEX = vec3(0.0); // Hidden: collapse to a point so nothing is drawn.
	} else {
		VERTEX *= tree_grow(tree_metric(base)) * tree_fade_scale(tree.y);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	light_from = (VIEW_MATRIX * vec4(way_light_from(base), 0.0)).xyz;
}

void fragment() {
	if (tree_dither(FRAGCOORD.xy) >= tree.z || tree_dither(FRAGCOORD.yx + 7.0) >= tree_fade_cover(tree.y)) {
		discard;
	}
	vec4 tex = texture(albedo_texture, UV * uv_scale + uv_offset);
	if (alpha_scissor >= 0.0 && tex.a * albedo_color.a < alpha_scissor) {
		discard;
	}
	vec3 colour = source_light(albedo_color.rgb) * source_light(tex.rgb);
	if (use_vertex_color) {
		colour *= COLOR.rgb;
	}
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(tree_colour(colour, dot(NORMAL, normalize(light_from))) * (1.0 - haze));
	EMISSION = scene_colour(haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = roughness_value;
	SPECULAR = 0.1;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += tree_light(NORMAL, light_from, ATTENUATION, LIGHT_COLOR);
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
