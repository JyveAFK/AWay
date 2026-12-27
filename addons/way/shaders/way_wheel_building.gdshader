shader_type spatial;
// The buildings and bridges of a wheel station: vertex colours, tinted per building, with glass where the vertex alpha is about 0.5, lit from the hub like the
// land. WayWheelHomes uses it twice: for the houses near the camera, and for the boxes that stand in for them further away.

#include "way_light.gdshaderinc"
#include "way_wheel_light.gdshaderinc"

uniform vec2 shown_from = vec2(-2.0, -1.0); // Metres from the camera: a building appears between these two,
uniform vec2 shown_until = vec2(5000.0, 6000.0); // and dissolves between these.

varying vec3 world_pos;
varying vec3 hub; // View space.
varying flat float shown;

void vertex() {
	float far = distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD);
	shown = min(smoothstep(shown_from.x, shown_from.y, far), 1.0 - smoothstep(shown_until.x, shown_until.y, far));
	if (shown <= 0.0) {
		VERTEX = vec3(0.0);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	hub = (VIEW_MATRIX * vec4(to_hub(world_pos), 0.0)).xyz;
}

void fragment() {
	if (fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) >= shown) {
		discard;
	}
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	bool glass = COLOR.a < 0.75;
	ALBEDO = scene_colour(COLOR.rgb * blob_shade(world_pos, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * (1.0 - haze));
	EMISSION = scene_colour(haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	if (glass) { // The land across the wheel, seen in the windows.
		vec3 normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		vec3 view = normalize(world_pos - CAMERA_POSITION_WORLD);
		float shine = 0.12 + 0.6 * pow(1.0 - clamp(-dot(view, normal), 0.0, 1.0), 4.0);
		EMISSION += scene_colour(source_light(haze_color) * shine * 0.55 * (1.0 - haze));
	}
	ROUGHNESS = glass ? 0.25 : 0.85;
	SPECULAR = glass ? 0.5 : 0.1;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += hub_light(NORMAL, normalize(hub)) * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
