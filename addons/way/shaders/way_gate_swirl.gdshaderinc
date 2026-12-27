// The light in a gate that you have not yet come out of: arms of light that turn round the middle, winding inwards.

float swirl_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 n = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)),
			dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(i + vec2(1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(n.x, n.y, f.x), mix(n.z, n.w, f.x), f.y);
}

// at = the place in the opening, 1 at its edge. fine = 0 when seen from so far away that the small shapes would flicker.
vec3 gate_swirl(vec2 at, vec3 colour, float time, float fine) {
	float r = max(length(at), 0.001);
	float wind = 2.6 * log(r + 0.12) + time * 0.35; // Turns faster towards the middle.
	vec2 turned = mat2(vec2(cos(wind), sin(wind)), vec2(-sin(wind), cos(wind))) * at;
	float cloud = swirl_noise(turned * 3.0 + time * 0.12) * 0.6 + swirl_noise(turned * 7.0 - time * 0.2) * 0.4 * fine;
	float angle = atan(turned.y, turned.x);
	float arms = 0.5 + 0.5 * sin(angle * 3.0 + cloud * 3.5);
	float threads = pow(0.5 + 0.5 * sin(angle * 11.0 + cloud * 9.0 - time * 0.8), 6.0) * fine;
	float middle = exp(-r * r * 14.0);
	vec3 light = colour * colour * 0.12 + colour * arms * arms * (0.25 + 0.55 * cloud);
	light += mix(colour, vec3(1.0), 0.45) * threads * arms * 0.5 * smoothstep(0.03, 0.25, r);
	light += mix(colour, vec3(1.0), 0.75) * middle * 1.1;
	return light;
}
