shader_type canvas_item;
// The way through a gate: a tunnel of light with the other world at its far end. WayLoadingScreen moves it.

#include "way_gate_views.gdshaderinc"
#include "way_gate_swirl.gdshaderinc"

uniform sampler2D view : source_color, filter_linear_mipmap, repeat_disable;
uniform bool has_view = false;
uniform mat3 look = mat3(1.0); // How the camera is turned, seen from the gate.
uniform vec2 screen = vec2(1.6, 0.9); // The view's size at 1 in front of the camera, halved.
uniform float hole = 0.12; // How much of the picture the far end takes up: its radius, as a share of the height.
uniform float open = 0.0; // 1 = the far end is a hole in the tunnel, with the scene behind it.
uniform float time = 0.0;
uniform vec3 from_color : source_color = vec3(0.55, 1.0, 0.6);
uniform vec3 to_color : source_color = vec3(0.35, 0.7, 1.0);

float random(float n) {
	return fract(sin(n * 91.345) * 47453.545);
}

// Streaks of light that come towards you, in one ring of so many lanes.
float streaks(float angle, float depth, float lanes, float speed, float shift) {
	float lane = (angle / TAU + 0.5) * lanes;
	float number = floor(lane) + shift;
	float side = abs(fract(lane) - 0.5);
	float along = fract(depth * 0.16 + time * speed * (0.6 + 0.8 * random(number)) + random(number + 7.0));
	float thin = 0.05 + 0.2 * random(number + 3.0);
	return smoothstep(thin, 0.0, side) * smoothstep(0.55, 1.0, along) * smoothstep(1.0, 0.97, along) * step(0.45, random(number + 11.0));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * vec2(screen.x / screen.y, 1.0) * 0.5; // The height is 1.
	float r = max(length(p), 0.0001);
	float angle = atan(p.y, p.x);
	float depth = 0.3 / max(r, 0.01);
	float turned = angle + 0.25 * log(depth + 0.3) + time * 0.05;
	turned = mod(turned + PI, TAU) - PI;
	vec3 colour = mix(from_color, to_color, smoothstep(0.35, 1.5, depth));
	float waves = sin(turned * 5.0 + depth * 2.0 + time * 1.7) + sin(turned * 9.0 - depth * 3.0 + time) + sin(turned * 2.0 + depth * 1.3 + time * 2.3);
	vec3 light = colour * colour * 0.1 + colour * clamp(0.22 + 0.07 * waves, 0.0, 1.0);
	float ring = fract(depth * 0.7 + time * 0.9) - 0.5;
	light += colour * exp(-ring * ring * 260.0) * exp(-depth * 0.3) * 0.7;
	float lines = streaks(turned, depth, 46.0, 0.7, 0.0) + streaks(turned, depth, 90.0, 0.45, 200.0);
	light += mix(colour, vec3(1.0), 0.65) * lines;
	float edge = max(hole * 0.12, 0.012);
	light += mix(to_color, vec3(1.0), 0.6) * exp(-max(r - hole, 0.0) / edge) * 1.3;
	// The far end.
	float inside = smoothstep(hole + 0.004, hole - 0.004, r);
	vec3 seen = gate_swirl(p / 0.5, to_color, time, 1.0);
	if (has_view) {
		vec2 at = (UV - 0.5) * vec2(2.0, -2.0) * screen;
		vec3 to = look * normalize(vec3(at, -1.0));
		seen = gate_view(view, to, length(fwidth(to)));
	}
	seen += to_color * smoothstep(hole * 0.7, hole, r) * 0.4;
	COLOR = vec4(mix(light, seen, inside), 1.0 - inside * open);
}
