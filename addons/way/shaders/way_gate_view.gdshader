shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// What is seen in a gate's opening: a swirl of light, or if you have been through, the world behind it, with the rim's light gathering at the edge.

#include "way_light.gdshaderinc"
#include "way_gate_views.gdshaderinc"
#include "way_gate_swirl.gdshaderinc"

uniform sampler2D view : source_color, filter_linear_mipmap, repeat_disable;
uniform float known = 0.0; // 1 = show the view, 0 = the swirl.
uniform vec3 rim_color : source_color = vec3(0.35, 0.7, 1.0);
uniform float radius = 150.0;
uniform float view_from = 4500.0; // Metres away at which the view is all there,
uniform float view_to = 9000.0; // and at which there is only the swirl.
uniform float white = 4.0; // As tonemap_white in the scene's environment.

varying vec3 world_pos;
varying vec3 place;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place = VERTEX;
}

void fragment() {
	vec2 at = place.xy / radius;
	float out_there = length(at);
	float edge = pow(smoothstep(0.55, 1.0, out_there), 2.0);
	float fine = smoothstep(0.08, 0.02, fwidth(out_there));
	vec3 colour = gate_swirl(at, source_light(rim_color), TIME, fine) + source_light(rim_color) * edge * 0.6;
	vec3 to = normalize(transpose(mat3(MODEL_MATRIX)) * (world_pos - CAMERA_POSITION_WORLD));
	float spread = length(fwidth(to));
	if (known > 0.0) {
		vec3 seen = as_source(gate_light(gate_view(view, to, spread), white));
		float there = smoothstep(view_to, view_from, distance(world_pos, CAMERA_POSITION_WORLD)) * known;
		colour = mix(colour, seen * (1.0 - 0.45 * edge) + source_light(rim_color) * edge * 0.7, there);
	}
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(colour * (1.0 - haze) + haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
}
