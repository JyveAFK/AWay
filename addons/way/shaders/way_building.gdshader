shader_type spatial;
// Buildings: plain vertex colours, tinted per building, with glass where the vertex alpha is about
// 0.5, lit from the centre line. From TerrainTunnel's tunnel_props.gdshader.

#include "way_light.gdshaderinc"
#include "way_tree_fade.gdshaderinc"

uniform float town_fade_start = 4000.0; // Buildings dissolve between these two; WayTowns sets them.
uniform float town_fade_end = 4750.0;

varying vec3 world_pos;
varying vec3 light_from; // View space.
varying flat float shown;

void vertex() {
	shown = 1.0 - smoothstep(town_fade_start, town_fade_end, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	if (shown <= 0.0) {
		VERTEX = vec3(0.0);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	light_from = (VIEW_MATRIX * vec4(way_light_from(world_pos), 0.0)).xyz;
}

void fragment() {
	if (tree_dither(FRAGCOORD.xy) >= shown) {
		discard;
	}
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(COLOR.rgb * blob_shade(world_pos, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * (1.0 - haze));
	EMISSION = scene_colour(haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = COLOR.a < 0.75 ? 0.2 : 0.85;
	SPECULAR = COLOR.a < 0.75 ? 0.5 : 0.1;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// Light from overhead would leave every wall black: some comes up off the ground.
		float full = length(light_from);
		float facing = dot(NORMAL, light_from) / full;
		DIFFUSE_LIGHT += (max(facing, 0.0) * 0.65 + (facing * 0.5 + 0.5) * 0.35) * full * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
