shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// What is seen in a gate's opening: the world behind it, with the rim's light gathering at the edge. From far away, only light.

#include "way_light.gdshaderinc"
#include "way_gate_views.gdshaderinc"

uniform sampler2D view : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_view = false;
uniform vec3 rim_color : source_color = vec3(0.35, 0.7, 1.0);
uniform float radius = 150.0;
uniform float view_from = 4500.0; // Metres away at which the view is all there,
uniform float view_to = 9000.0; // and at which there is only light.
uniform float white = 4.0; // As tonemap_white in the scene's environment.

varying vec3 world_pos;
varying vec3 place;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place = VERTEX;
}

void fragment() {
	float out_there = length(place.xy) / radius;
	float edge = pow(smoothstep(0.55, 1.0, out_there), 2.0);
	vec3 colour = rim_color * mix(0.35, 0.9, out_there * out_there);
	if (has_view) {
		vec3 to = normalize(transpose(mat3(MODEL_MATRIX)) * (world_pos - CAMERA_POSITION_WORLD));
		vec3 seen = gate_light(gate_view(view, to, length(fwidth(to))), white);
		float there = smoothstep(view_to, view_from, distance(world_pos, CAMERA_POSITION_WORLD));
		colour = mix(colour, seen * (1.0 - 0.45 * edge) + rim_color * edge * 0.7, there);
	}
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = colour * (1.0 - haze) + haze_light(world_pos, CAMERA_POSITION_WORLD, haze);
}
