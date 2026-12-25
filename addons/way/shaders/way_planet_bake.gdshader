shader_type canvas_item;
render_mode blend_disabled, unshaded;
// Draws the maps of the planet that a wheel station is in a low orbit of, once (see WayPlanetMaps). Longitude goes across and latitude up.
// Land: red = height, 0.5 at the coast. Green = how dry. Blue = how mountainous. Clouds: red = weather with its storms, green = scattered small ones, blue = thin high veils.
// Detail, a square that repeats: red = any roughness, green = ridges of mountains with valleys between them, blue = heaps of cloud.

#include "way_stars.gdshaderinc"

uniform int part = 0; // 0 = land, 1 = clouds, 2 = detail.
uniform float planet_seed = 1.0;
uniform float sea_share = 0.62;

const int STORMS = 9;

float layers(vec3 p, int count) {
	float sum = 0.0;
	float share = 0.5;
	for (int i = 0; i < count; i++) {
		sum += cloudy(p) * share;
		p = p.yzx * 2.03 + 11.3;
		share *= 0.5;
	}
	return sum / (1.0 - share * 2.0);
}

vec3 bend(vec3 p) {
	return vec3(layers(p, 4), layers(p + 17.0, 4), layers(p + 31.0, 4)) - 0.5;
}

vec3 find_land(vec3 n) {
	vec3 p = n * 1.7 + planet_seed * 7.31;
	float high = layers(p + bend(p * 1.4) * 1.1, 9);
	float coast = mix(0.42, 0.58, sea_share);
	// Where ranges of mountains run, in long belts. The mountains themselves are in the detail.
	float belts = 1.0 - abs(layers(n * 2.6 + 64.0 + bend(n * 2.0) * 0.7, 6) * 2.0 - 1.0) * 4.5;
	float mountains = clamp(belts, 0.0, 1.0) * smoothstep(coast, coast + 0.05, high);
	float north = abs(n.y);
	float dry = 0.36 + 0.34 * exp(-pow((north - 0.36) / 0.17, 2.0)) - 0.12 * smoothstep(0.55, 0.8, north) + (layers(n * 4.0 + 80.0 + bend(n * 5.0) * 0.8, 9) - 0.5) * 2.6;
	return vec3(0.5 + (high - coast) * 6.0, dry, mountains);
}

vec3 find_clouds(vec3 n) {
	float eye = 0.0;
	for (int i = 0; i < STORMS; i++) {
		vec3 h = hash3(vec3(float(i) * 3.7 + 5.0, planet_seed + 2.0, 9.0));
		float side = i % 2 == 0 ? 1.0 : -1.0;
		float up = side * mix(0.18, 0.75, h.y);
		float turn = TAU * (float(i) + h.x * 0.8) / float(STORMS);
		vec3 middle = vec3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up));
		float reach = mix(0.10, 0.24, h.z);
		float off = distance(n, middle) / reach;
		if (off < 1.0) { // Wound up round its middle.
			float a = side * 5.0 * pow(1.0 - off, 2.0);
			vec3 r = n - middle * dot(n, middle);
			n = normalize(middle * dot(n, middle) + r * cos(a) + cross(middle, r) * sin(a));
			eye = max(eye, (1.0 - off) * smoothstep(0.02, 0.14, off));
		}
	}
	vec3 p = n * vec3(3.2, 5.6, 3.2) + planet_seed * 3.17 + 20.0;
	float weather = layers(p + bend(p * 0.9) * 2.0, 8);
	float belt = 0.05 * exp(-pow(n.y / 0.16, 2.0)) + 0.06 * exp(-pow((abs(n.y) - 0.78) / 0.22, 2.0)) - 0.05 * exp(-pow((abs(n.y) - 0.38) / 0.15, 2.0));
	float small = layers(n * 9.0 + bend(n * 5.0) * 1.5 + 40.0, 7);
	vec3 veil = n * vec3(4.0, 16.0, 4.0) + bend(n * 3.0 + 5.0) * 4.0;
	return vec3((weather + belt + eye * 0.24 - 0.3) * 2.2, (small - 0.3) * 2.2, (layers(veil + 70.0, 7) - 0.3) * 2.2);
}

// Noise in a square that repeats after so many cells, from -1 to 1.
vec2 leaning(vec2 cell, float cells, float salt) {
	float turn = hash3(vec3(mod(cell, cells) + 3.0, salt)).x * TAU;
	return vec2(cos(turn), sin(turn));
}

float waves(vec2 at, float cells, float salt) {
	vec2 p = at * cells;
	vec2 cell = floor(p);
	vec2 f = p - cell;
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = dot(leaning(cell, cells, salt), f);
	float b = dot(leaning(cell + vec2(1.0, 0.0), cells, salt), f - vec2(1.0, 0.0));
	float c = dot(leaning(cell + vec2(0.0, 1.0), cells, salt), f - vec2(0.0, 1.0));
	float d = dot(leaning(cell + 1.0, cells, salt), f - 1.0);
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y) * 1.5;
}

float wave_layers(vec2 at, float cells, float salt, float keep) {
	float sum = 0.0;
	float share = 0.5;
	for (int i = 0; i < 7; i++) {
		sum += waves(at, cells, salt + float(i)) * share;
		cells *= 2.0;
		share *= keep;
	}
	return sum;
}

vec3 find_detail(vec2 at) {
	vec2 bent = at + 0.035 * vec2(wave_layers(at, 6.0, 1.0, 0.5), wave_layers(at, 6.0, 21.0, 0.5));
	float rough = wave_layers(bent, 7.0, 40.0, 0.58);
	float ridges = 0.0;
	float share = 0.55;
	float below = 1.0;
	float cells = 11.0;
	for (int i = 0; i < 7; i++) { // Each layer is strongest along the ridges of the one before.
		float line = 1.0 - abs(waves(bent, cells, 60.0 + float(i)) * 1.5);
		line = clamp(line * line, 0.0, 1.0);
		ridges += line * share * below;
		below = clamp(line * 1.6, 0.0, 1.0);
		cells *= 2.0;
		share *= 0.52;
	}
	float heaps = 0.0;
	share = 0.5;
	cells = 13.0;
	for (int i = 0; i < 7; i++) {
		heaps += abs(waves(bent, cells, 80.0 + float(i))) * share;
		cells *= 2.0;
		share *= 0.55;
	}
	return vec3(0.5 + rough * 0.75, ridges, 1.0 - heaps * 1.7);
}

void fragment() {
	if (part == 2) {
		COLOR = vec4(clamp(find_detail(UV), 0.0, 1.0), 1.0);
	} else {
		float turn = (UV.x - 0.5) * TAU;
		float up = (0.5 - UV.y) * PI;
		vec3 n = vec3(cos(up) * cos(turn), sin(up), cos(up) * sin(turn));
		vec3 found = part == 0 ? find_land(n) : find_clouds(n);
		found += (hash3(vec3(FRAGCOORD.xy, 3.0)) - 0.5) / 255.0; // Or the few steps of a colour would show along the coasts.
		COLOR = vec4(clamp(found, 0.0, 1.0), 1.0);
	}
}
