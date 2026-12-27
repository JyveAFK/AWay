// Light from the centre line, and the haze, shared by everything drawn in the Way.
// WayWorld fills these in for every material given to WayWorld.add_material().

#include "way_colour.gdshaderinc"

uniform float way_radius = 5000.0;
uniform float way_start = 0.0; // Scene z of the start of the Way.
uniform float way_begins = 0.0; // Scene z where the light, clouds and water begin: the same, or endlessly far back without an end cap.
uniform vec2 way_centre = vec2(0.0); // Scene x and y of the centre line: it moves with the world.
uniform vec3 haze_color : source_color = vec3(0.62, 0.74, 0.86);
uniform float haze_distance = 24000.0;
uniform float haze_curve = 1.4;
uniform float view_distance = 60000.0;
uniform vec3 line_color : source_color = vec3(1.0, 0.95, 0.84);
uniform float line_radius = 70.0;
uniform float glow_strength = 0.1;
uniform float glow_softness = 1.0; // In a wide tube the glow has to spread out as much, or it is a glare near the line.
// Where the line is dimmed for the city: scene z of the middle, half the length, metres of fade at
// each end, and how much is taken away (0 = no gap).
uniform vec4 line_gap = vec4(0.0);
// One round shadow under something in the air, such as the glider: where that is and the shadow's
// radius when it touches down; which way is down for it and how dark; and the height at which the
// shadow is gone, with how many times wider it has become by then.
uniform vec4 blob_at = vec4(0.0);
uniform vec4 blob_down = vec4(0.0); // Darkness 0 = no shadow.
uniform vec2 blob_fade = vec2(200.0, 4.0);
// For a Ringworld, a tube cut very short; WayRing fills these in. ring_half = half the width of its land in metres, and
// 0 in the Way. Its air thins out with height, and is held between the edges of the land.
uniform float ring_half = 0.0;
uniform float ring_middle = 0.0; // Scene z of the middle of the land.
uniform float air_height = 6000.0; // Metres up at which the air is 2.7 times thinner.
uniform vec3 thin_air_color : source_color = vec3(0.42, 0.66, 1.0); // Multiplies haze_color where there is little haze.

// From the centre line straight out to a point. Its length is the distance to the line.
vec2 way_out(vec3 world) {
	return world.xy - way_centre;
}

// How far away the ground paints the lakes itself, from 0 (the water's own sheet shows) to 1. The Compatibility
// renderer cannot tell the sheet from the lake bed far away: they would show through each other in stripes. Round a
// Ringworld you see further than the sheet goes.
float water_painted(float far) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return smoothstep(12000.0, 20000.0, far);
#else
	return ring_half > 0.0 ? smoothstep(view_distance * 0.45, view_distance * 0.7, far) : 0.0;
#endif
}

// Dawson's integral, to within 0.1%.
float dawson(float x) {
	float y = x * x;
	return x * (1.0 + y * (0.156637 + y * (0.0315863 + y * 0.0173084)))
			/ (1.0 + y * (0.814591 + y * (0.348047 + y * (0.0441693 + y * 0.0346169))));
}

// How much of a ring's air a view goes through, up to this many metres or the edge of the land. 1 = hides 63% of what is
// behind it. Height along the view is a parabola, so the sum of exp(-height / air_height) has an exact answer.
float ring_air(vec3 from, vec3 ray, float reach) {
	// From outside, the air only begins where the view comes in: between the walls and inside the ring.
	float enter = 0.0;
	float off = from.z - ring_middle;
	if (abs(off) > ring_half) {
		if (off * ray.z >= 0.0) {
			return 0.0;
		}
		enter = (abs(off) - ring_half) / abs(ray.z);
	}
	vec2 out_there = way_out(from + ray * enter);
	float beyond = dot(out_there, out_there) - way_radius * way_radius * 1.0001;
	if (beyond > 0.0) {
		float along = dot(out_there, ray.xy);
		float flat_part = max(dot(ray.xy, ray.xy), 1e-6);
		float hit = along * along - flat_part * beyond;
		if (along >= 0.0 || hit < 0.0) {
			return 0.0;
		}
		enter += (-along - sqrt(hit)) / flat_part;
	}
	from += ray * enter;
	reach -= enter;
	if (reach <= 0.0) {
		return 0.0;
	}
	if (abs(ray.z) > 1e-6) {
		reach = min(reach, max((sign(ray.z) * ring_half - from.z + ring_middle) / ray.z, 0.0));
	}
	vec2 eye = way_out(from);
	float r = length(eye);
	float high = (way_radius - r) * (way_radius + r) / (2.0 * way_radius);
	float climb = -dot(eye, ray.xy) / way_radius;
	float bend = max(dot(ray.xy, ray.xy), 1e-3) / (2.0 * way_radius);
	float there = high + (climb - bend * reach) * reach;
	float scale = sqrt(bend / air_height);
	float top = climb / (2.0 * bend) * scale; // To the highest point of the view.
	float sum = exp(-high / air_height) * dawson(top) + exp(-there / air_height) * dawson(reach * scale - top);
	return max(sum, 0.0) / scale * 0.693147 / haze_distance;
}

// The colour of a ring's haze: blue where it is thin, haze_color where it is thick.
vec3 ring_haze(float amount) {
	return source_light(haze_color) * mix(source_light(thin_air_color), vec3(1.0), amount) * amount;
}

// How much of the stars the air hides, looking up at the sky from inside a ring.
float ring_sky(vec3 from, vec3 ray) {
	return 1.0 - exp(-ring_air(from, ray, way_radius * 2.0));
}

// The sky as water reflects it: only the air on this side of the ring, or the arch's own air would show as a band.
vec3 ring_mirror(vec3 from, vec3 ray) {
	// Never less than a good stretch of it: level with the water, the ray would meet the land at once and find none.
	float to_top = max(-dot(way_out(from), ray.xy) / max(dot(ray.xy, ray.xy), 1e-3), way_radius * 0.08);
	return ring_haze(1.0 - exp(-ring_air(from, ray, to_top)));
}

// Which way the light comes from at a point, and how much of it. This is the exact sum over a
// glowing line that starts at way_begins and never ends: length 1, straight from the centre line
// far down the Way; half of that, and leaning, at the start.
vec3 way_light_from(vec3 world) {
	vec2 out_from_line = way_out(world);
	float r = max(length(out_from_line), 1.0);
	float s = world.z - way_begins;
	float h = sqrt(r * r + s * s);
	return 0.5 * vec3(-out_from_line / r * (1.0 + s / h), r / h);
}

// How much haze there is between the camera and a point: 0 none, 1 hidden.
float haze_amount(vec3 world, vec3 camera) {
	float d = distance(world, camera);
	if (ring_half > 0.0) {
		return 1.0 - exp(-ring_air(camera, (world - camera) / max(d, 0.001), d));
	}
	float clear = exp2(-pow(d / haze_distance, haze_curve));
	return 1.0 - clear * smoothstep(1.0, 0.8, abs(world.z - camera.z) / view_distance);
}

// How brightly the line itself shines at a scene z: 1 everywhere but in the gap.
float line_lit(float z) {
	return 1.0 - line_gap.w * (1.0 - smoothstep(line_gap.y, line_gap.y + line_gap.z + 0.01, abs(z - line_gap.x)));
}

// Light from the line caught by the haze between the camera and a point: the sum of
// 1 / (distance to the line) squared along the view, which has an exact answer.
vec3 haze_glow(vec3 world, vec3 camera) {
	vec3 ray = world - camera;
	float reach = max(length(ray), 0.001); // A cloud can be right at the camera: never divide by 0.
	ray /= reach;
	reach = min(reach, haze_distance * 2.0);
	float a = max(dot(ray.xy, ray.xy), 1e-6);
	vec2 eye = way_out(camera);
	float b = dot(eye, ray.xy);
	float side = eye.x * ray.y - eye.y * ray.x;
	float soft = line_radius * glow_softness * 4.0;
	float q = sqrt(side * side + a * soft * soft);
	float glow = atan(a * reach * q, q * q + b * (a * reach + b)) / q;
	if (line_gap.w > 0.0) {
		// Take away the same sum over the part of the view beside the gap.
		float along = abs(ray.z) < 1e-5 ? 1e-5 : ray.z;
		float middle = (line_gap.x - camera.z) / along;
		float half_gap = (line_gap.y + line_gap.z * 0.5) / abs(along);
		float from = clamp(middle - half_gap, 0.0, reach);
		float to = clamp(middle + half_gap, 0.0, reach);
		float beside = atan(a * to * q, q * q + b * (a * to + b)) - atan(a * from * q, q * q + b * (a * from + b));
		glow -= line_gap.w * beside / q;
	}
	return source_light(line_color) * glow * glow_strength * way_radius * 0.05;
}

// The haze colour at a point with its glow, to add on top of a colour already dimmed by (1 - haze_amount).
vec3 haze_light(vec3 world, vec3 camera, float amount) {
	if (ring_half > 0.0) {
		return ring_haze(amount);
	}
	return source_light(haze_color) * amount + haze_glow(world, camera);
}

// What the round shadow leaves of the light at a point, on a surface facing this way in the scene:
// 1 outside it, and on walls.
float blob_shade(vec3 world, vec3 normal) {
	if (blob_down.w <= 0.0) {
		return 1.0;
	}
	vec3 to = world - blob_at.xyz;
	float below = dot(to, blob_down.xyz);
	float high = max(below, 0.0) / blob_fade.x;
	if (high >= 1.0 || below < -2.0 * blob_at.w) { // The land beside it can rise above it.
		return 1.0;
	}
	float off = length(to - blob_down.xyz * below) / (blob_at.w * mix(1.0, blob_fade.y, high));
	return 1.0 - blob_down.w * (1.0 - high) * smoothstep(1.0, 0.3, off) * smoothstep(0.0, 0.4, -dot(normal, blob_down.xyz));
}
