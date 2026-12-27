shader_type spatial;
render_mode cull_back;
// The side walls of a wheel station and its ribs: white panels with warm seams, and a lit gallery near the top.
// UV = metres round and metres along the wall. UV2.x = metres up from the foot of the wall, below 0 on ribs and on top of the walls.

#include "way_light.gdshaderinc"
#include "way_wheel_light.gdshaderinc"

uniform vec3 panel_color : source_color = vec3(0.84, 0.82, 0.86);
uniform vec3 foot_color : source_color = vec3(0.25, 0.40, 0.17); // The land runs up onto the wall as grass.
uniform vec3 seam_color : source_color = vec3(0.62, 0.42, 0.24);
uniform vec3 rib_color : source_color = vec3(0.93, 0.91, 0.90);
uniform vec3 window_color : source_color = vec3(1.0, 0.74, 0.40);
uniform float window_brightness = 1.4;
uniform float wall_height = 200.0; // Metres from the foot of the wall to its top.

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 hub; // View space.

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 up = to_hub(world_pos);
	vec3 n = normalize(world_normal);
	vec3 colour = source_light(rib_color);
	vec3 glow = vec3(0.0);
	if (UV2.x >= 0.0) {
		vec2 panel = vec2(UV.x / 64.0, UV2.x / 16.0);
		float small = clamp(max(fwidth(panel.x), fwidth(panel.y)) * 2.0, 0.0, 1.0);
		colour = source_light(panel_color) * (1.0 + mix(random(floor(panel)) - 0.5, 0.0, small) * 0.12);
		colour = mix(colour, source_light(seam_color), 0.55 * max(stripes(UV.x, 64.0, 0.8), stripes(UV2.x, 16.0, 0.5)));
		colour = mix(source_light(foot_color) * 0.9, colour, smoothstep(0.02, 0.10, UV2.x / wall_height));
		float share = UV2.x / wall_height;
		float gallery = (1.0 - below(share, 0.72)) * below(share, 0.76);
		glow = source_light(window_color) * window_brightness * gallery * mix(0.15, 1.0, stripes(UV.x, 8.0, 5.0));
		colour = mix(colour, vec3(0.12), gallery);
	}
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(colour * (1.0 - haze));
	EMISSION = scene_colour(glow * (1.0 - haze) + haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	hub = (VIEW_MATRIX * vec4(up, 0.0)).xyz;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += hub_light(NORMAL, normalize(hub)) * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
