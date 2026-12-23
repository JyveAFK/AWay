shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Stars behind a Ringworld, and its air in front of them (see WayRingSky).

#include "way_light.gdshaderinc"

uniform float star_brightness = 1.6;
uniform float star_amount = 0.3;
uniform float star_seed = 1.0;
uniform float band_brightness = 0.6;
uniform vec3 band_color : source_color = vec3(0.30, 0.36, 0.62);

varying vec3 ray_out;

void vertex() {
	ray_out = mat3(MODEL_MATRIX) * VERTEX;
}

vec3 hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float cloudy(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	cell += 100.0;
	float low = mix(mix(hash3(cell).x, hash3(cell + vec3(1.0, 0.0, 0.0)).x, f.x), mix(hash3(cell + vec3(0.0, 1.0, 0.0)).x, hash3(cell + vec3(1.0, 1.0, 0.0)).x, f.x), f.y);
	cell.z += 1.0;
	float high = mix(mix(hash3(cell).x, hash3(cell + vec3(1.0, 0.0, 0.0)).x, f.x), mix(hash3(cell + vec3(0.0, 1.0, 0.0)).x, hash3(cell + vec3(1.0, 1.0, 0.0)).x, f.x), f.y);
	return mix(low, high, f.z);
}

// One star at most in each square of a grid on the faces of a cube round you. pixel = how wide a pixel is there.
vec3 stars(vec2 face, float side, float squares, float amount, float pixel) {
	vec2 p = (face * 0.5 + 0.5) * squares;
	vec2 square = floor(p);
	vec3 h = hash3(vec3(square + 7.0, side * 37.0 + squares + star_seed));
	if (h.z > amount) {
		return vec3(0.0);
	}
	float soft = clamp(pixel * squares * 0.5, 0.02, 0.12); // Never thinner than a pixel, or they would twinkle.
	float off = distance(p - square, 0.12 + 0.76 * h.xy);
	float kind = h.z / amount;
	vec3 tint = mix(vec3(1.0, 0.82, 0.66), vec3(0.72, 0.84, 1.0), fract(kind * 17.0));
	return tint * exp(-off * off / (soft * soft)) * (0.05 + 0.95 * pow(kind, 12.0));
}

void fragment() {
	vec3 ray = normalize(ray_out);
	float hidden = ring_sky(CAMERA_POSITION_WORLD, ray);
	vec3 a = abs(ray);
	float side = a.x > a.y && a.x > a.z ? (ray.x > 0.0 ? 0.0 : 1.0) : (a.y > a.z ? (ray.y > 0.0 ? 2.0 : 3.0) : (ray.z > 0.0 ? 4.0 : 5.0));
	vec2 face = side < 1.5 ? ray.yz / a.x : (side < 3.5 ? ray.xz / a.y : ray.xy / a.z);
	float pixel = length(fwidth(ray)); // Of the ray, as the face jumps from one side of the cube to the next.
	float across = dot(ray, normalize(vec3(0.35, 0.45, 0.82)));
	float band = exp(-across * across * 14.0);
	vec3 sky = stars(face, side, 17.0, star_amount * 0.5, pixel) * 2.5;
	sky += stars(face, side, 61.0, star_amount * 0.5, pixel);
	sky += stars(face, side, 170.0, star_amount * (0.3 + band), pixel) * 0.6;
	sky *= star_brightness;
	if (band_brightness > 0.0 && band > 0.02) {
		float dust = cloudy(ray * 5.0) * 0.55 + cloudy(ray * 13.0) * 0.3 + cloudy(ray * 31.0) * 0.15;
		sky += band_color * band * smoothstep(0.3, 0.8, dust) * band_brightness * 0.35;
	}
	ALBEDO = sky * (1.0 - hidden) + ring_haze(hidden);
}
