// The light in a wheel station, for its land, walls and ribs. It comes from the hub, whichever side of the wheel you are on, and is
// thrown back by the land. Needs way_light.gdshaderinc first.

uniform float bounce : hint_range(0.0, 1.0) = 0.5; // Light thrown back by the land and the air.

// From a point in the scene towards the hub.
vec3 to_hub(vec3 world) {
	return normalize(vec3(way_centre, ring_middle) - world);
}

// How much light falls on something facing this way. up = towards the hub.
float hub_light(vec3 normal, vec3 up) {
	float facing = dot(normal, up);
	return max(facing, 0.0) * 0.85 + bounce * (0.7 - 0.3 * facing);
}

// The share of a pixel that lies within lines this wide, one every `every` metres. Lines too thin to see even out.
float stripes(float at, float every, float wide) {
	float x = at / every;
	float share = min(wide / every, 1.0);
	float pixel = max(fwidth(x), 1e-6);
	vec2 ends = vec2(x - pixel * 0.5, x + pixel * 0.5) + share * 0.5;
	vec2 sum = floor(ends) * share + min(fract(ends), vec2(share));
	return clamp((sum.y - sum.x) / pixel, 0.0, 1.0);
}

// 1 where at is below edge, a pixel soft.
float below(float at, float edge) {
	float pixel = max(fwidth(at), 0.001);
	return 1.0 - smoothstep(-0.5, 0.5, (at - edge) / pixel);
}

float random(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
