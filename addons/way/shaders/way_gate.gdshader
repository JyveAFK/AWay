shader_type spatial;
render_mode cull_disabled;
// A gate's stone and metal, and the light in its rim where the vertex alpha is 0. Lit from the centre line, like the buildings.

#include "way_light.gdshaderinc"
#include "way_wheel_light.gdshaderinc"

uniform vec3 rim_color : source_color = vec3(0.35, 0.7, 1.0);
uniform float rim_glow : hint_range(0.0, 16.0) = 4.0;

uniform bool in_wheel = false; // Lit from the hub instead, like all else in a wheel station.

varying vec3 world_pos;
varying vec3 light_from; // View space.

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	light_from = (VIEW_MATRIX * vec4(in_wheel ? to_hub(world_pos) : way_light_from(world_pos), 0.0)).xyz;
}

void fragment() {
	float glow = 1.0 - step(0.5, COLOR.a);
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(COLOR.rgb * (1.0 - glow) * blob_shade(world_pos, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * (1.0 - haze));
	EMISSION = scene_colour(source_light(rim_color) * rim_glow * glow * (1.0 - haze) + haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = 0.8;
	SPECULAR = 0.1;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL && in_wheel) {
		DIFFUSE_LIGHT += hub_light(NORMAL, normalize(light_from)) * ATTENUATION * LIGHT_COLOR / PI;
	} else if (LIGHT_IS_DIRECTIONAL) {
		float full = length(light_from);
		float facing = dot(NORMAL, light_from) / full;
		DIFFUSE_LIGHT += (max(facing, 0.0) * 0.65 + (facing * 0.5 + 0.5) * 0.35) * full * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
