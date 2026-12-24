// What the walls, ribs and roof of a Ringworld share (see WayRingWalls).

#include "way_light.gdshaderinc"

uniform vec3 rib_color : source_color = vec3(0.60, 0.63, 0.66);
uniform float rib_spacing = 12500.0; // Metres from the middle of one rib to the next.
uniform float rib_width = 220.0;
uniform float bounce : hint_range(0.0, 1.0) = 0.45; // Light thrown back up by the land.

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 shell_up; // View space: towards the light.

// The share of a pixel covered by lines this wide, one in the middle of every `every` metres. It averages over the
// pixel, so lines far too thin to see fade into an even tone and never shimmer.
float lines(float at, float every, float wide) {
	float x = at / every;
	float share = min(wide / every, 1.0);
	float pixel = max(fwidth(x), 1e-6);
	vec2 ends = vec2(x - pixel * 0.5, x + pixel * 0.5) - 0.5 + share * 0.5;
	vec2 sum = floor(ends) * share + min(fract(ends), vec2(share));
	return clamp((sum.y - sum.x) / pixel, 0.0, 1.0);
}

// The light on something that stands here: from straight overhead, thrown back by the land, and scattered by the air.
float shell_light(vec3 normal, vec3 up) {
	float facing = dot(normal, up);
	return max(facing, 0.0) * 0.9 + bounce * (0.75 - 0.25 * facing);
}
