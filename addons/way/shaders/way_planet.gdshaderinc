// A planet from close by, for a station in a low orbit: the curve of its horizon, land and sea with the sun's glint, mountains, deserts and ice, clouds with
// their shadows, and a thin bright line of air. Where things are comes from two maps (way_planet_bake), and finer detail from a small one that repeats. Distances are in radii of the
// planet. WayWheelSky sets all of this.

#include "way_colour.gdshaderinc"

uniform sampler2D planet_land_map : filter_linear_mipmap, repeat_enable, hint_default_black; // As way_planet_bake makes it,
uniform sampler2D planet_cloud_map : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform sampler2D planet_detail : filter_linear_mipmap, repeat_enable, hint_default_black; // for all, and for what is finer.
uniform sampler2D planet_picture : source_color, filter_linear_mipmap, repeat_enable; // or pictures of your own.
uniform sampler2D planet_cloud_picture : filter_linear_mipmap, repeat_enable; // Grey, white = cloud.
uniform bool has_planet_picture = false;
uniform bool has_cloud_picture = false;
uniform float orbit_distance = 0.0; // From the middle of the planet. 0 = not in a low orbit.
uniform mat3 planet_turned = mat3(1.0); // From the scene to the planet, which turns under you.
uniform float planet_sunlight = 2.6;
uniform float planet_cloudiness = 0.5;
uniform vec3 planet_water : source_color = vec3(0.02, 0.10, 0.24);
uniform vec3 planet_shallows : source_color = vec3(0.10, 0.48, 0.55);
uniform vec3 planet_green : source_color = vec3(0.23, 0.34, 0.09);
uniform vec3 planet_dry : source_color = vec3(0.50, 0.44, 0.27);
uniform vec3 planet_desert : source_color = vec3(0.78, 0.58, 0.38);
uniform vec3 planet_rock : source_color = vec3(0.45, 0.38, 0.33);
uniform vec3 planet_blue : source_color = vec3(0.30, 0.56, 1.0); // The air.
uniform float planet_air_height = 0.0035;

const vec2 PLANET_TILES = vec2(8.0, 4.0); // How often the detail repeats round the planet, and from pole to pole.

struct PlanetSpot {
	vec2 uv;
	vec2 dx;
	vec2 dy;
};

vec2 planet_uv(vec3 m) {
	return vec2(atan(m.z, m.x) / TAU + 0.5, 0.5 - asin(clamp(m.y, -1.0, 1.0)) / PI);
}

vec3 planet_fine(PlanetSpot at, vec2 more, float times) {
	return textureGrad(planet_detail, (at.uv + more) * PLANET_TILES * times, at.dx * PLANET_TILES * times, at.dy * PLANET_TILES * times).rgb - 0.5;
}

// How thick the clouds are, from 0 to 1. fine = not for their shadows.
float planet_clouds(PlanetSpot at, vec2 more, bool fine) {
	float detail = planet_fine(at, more, 1.0).b * 0.65;
	detail += (fine ? planet_fine(at, more, 7.0).b : 0.0) * 0.35;
	if (has_cloud_picture) {
		float seen = textureGrad(planet_cloud_picture, at.uv + more, at.dx, at.dy).r;
		return clamp(seen + detail * 0.6 * seen * (1.0 - seen) * 4.0, 0.0, 1.0);
	}
	vec3 kinds = textureGrad(planet_cloud_map, at.uv + more, at.dx, at.dy).rgb;
	float from = mix(0.95, 0.12, planet_cloudiness);
	float weather = smoothstep(from, from + 0.6, kinds.r + detail * 0.9);
	float small = smoothstep(from + 0.10, from + 0.45, kinds.g * 0.85 - detail * 1.1) * 0.85;
	return max(weather, small);
}

// Light that comes through this much air, lower sun = redder.
vec3 planet_dusk(float sun_up) {
	return mix(vec3(1.0, 0.36, 0.12), vec3(1.0), smoothstep(0.0, 0.32, sun_up)) * smoothstep(-0.10, 0.12, sun_up);
}

// Paints the planet over the sky behind it. towards = from the station to its middle.
vec3 paint_planet(vec3 sky, vec3 ray, vec3 towards, vec3 to_sun) {
	float middle = dot(ray, towards) * orbit_distance;
	vec3 off = ray * max(middle, 0.0) - towards * orbit_distance; // From the middle of the planet to where the ray gets nearest to it.
	float near = length(off);
	float pixel = max(fwidth(near), 1e-6);
	float inside = 1.0 - near * near;
	vec3 n = normalize(ray * (middle - sqrt(max(inside, 0.0))) - towards * orbit_distance);
	vec3 m = planet_turned * n;
	PlanetSpot at;
	at.uv = planet_uv(m);
	at.dx = dFdx(at.uv);
	at.dy = dFdy(at.uv);
	at.dx.x -= round(at.dx.x); // Where the map meets itself.
	at.dy.x -= round(at.dy.x);
	float sun_up = dot(n, to_sun);
	vec3 sunlight = planet_dusk(sun_up) * planet_sunlight;
	if (near < 1.0) {
		float facing = max(-dot(n, ray), 0.0);
		// Which way the sun is on the map, for relief and shadows.
		vec3 sun_side = planet_turned * (to_sun - n * sun_up);
		vec3 east = normalize(vec3(-m.z, 0.0, m.x));
		vec3 north = cross(east, m);
		vec2 to_light = vec2(dot(sun_side, east) / (TAU * max(length(m.xz), 0.2)), -dot(sun_side, north) / PI) / max(sun_up, 0.25);

		vec3 large = planet_fine(at, vec2(0.0), 1.0);
		vec3 finer = planet_fine(at, vec2(0.0), 7.0);
		float rough = large.r * 0.68 + finer.r * 0.32;
		float ridges = large.g * 0.7 + finer.g * 0.3 + 0.5;
		// Above 0 = in the shade of what is towards the sun.
		float leaning = (planet_fine(at, to_light * 0.0005, 1.0).g - large.g) * 0.7 + (planet_fine(at, to_light * 0.0002, 7.0).g - finer.g) * 0.4;
		vec3 ground;
		float wet;
		float relief;
		float cold = smoothstep(0.80, 0.95, abs(m.y) + rough * 0.12);
		if (has_planet_picture) {
			ground = source_light(textureGrad(planet_picture, at.uv, at.dx, at.dy).rgb);
			wet = smoothstep(0.0, 0.06, ground.b - max(ground.r, ground.g) * 0.98);
			ground *= 1.0 + rough * 0.5 * (1.0 - wet);
			relief = 0.8 * (1.0 - wet);
		} else {
			vec3 kinds = textureGrad(planet_land_map, at.uv, at.dx, at.dy).rgb;
			float high = (kinds.r - 0.5) * 0.42 + rough * 0.20 + (ridges - 0.4) * 0.03;
			float edge = max(fwidth(high), 0.002);
			wet = 1.0 - smoothstep(-edge, edge, high);
			float mountains = smoothstep(0.05, 0.8, kinds.b) * ridges;
			float dry = kinds.g + rough * 0.55 - ridges * 0.12;
			ground = mix(source_light(planet_green), source_light(planet_dry), smoothstep(0.40, 0.66, dry));
			ground = mix(ground, source_light(planet_desert), smoothstep(0.62, 0.90, dry));
			ground = mix(ground, source_light(planet_rock), smoothstep(0.10, 0.45, mountains) * 0.7);
			ground *= 0.92 + large.r * 0.35 + finer.r * 0.45;
			ground = mix(ground, vec3(0.92), max(cold, smoothstep(0.60, 0.80, mountains + finer.g * 0.25 + abs(m.y) * 0.12)));
			relief = 0.35 + 1.4 * smoothstep(0.05, 0.6, kinds.b);
			vec3 sea = mix(source_light(planet_water), source_light(planet_shallows), smoothstep(-0.045, 0.005, high) * 0.7);
			sea *= 1.0 + large.r * 0.2;
			ground = mix(ground, mix(sea, vec3(0.85, 0.90, 0.94), cold), wet);
			wet *= 1.0 - cold;
		}
		float light = max(sun_up, 0.0) * clamp(1.0 - leaning * relief * (1.0 - wet) * 2.6, 0.45, 1.6);
		float thick = planet_clouds(at, vec2(0.0), true);
		float shadow = planet_clouds(at, to_light * 0.0035, false);
		vec3 colour = ground * light * (1.0 - 0.62 * shadow) * sunlight;
		// The sun in the sea: a wide soft shine, with a bright middle.
		float glint = max(dot(reflect(ray, n), to_sun), 0.0);
		float ripples = 0.8 + large.r * 1.0 + finer.r * 0.9;
		colour += sunlight * wet * (1.0 - shadow * 0.8) * ripples * vec3(1.0, 0.88, 0.66) * (pow(glint, 30.0) * 0.35 + pow(glint, 300.0) * 2.2) * smoothstep(0.0, 0.2, sun_up);
		// Clouds, darker on the side away from the sun.
		float towards_sun = planet_clouds(at, to_light * 0.0016, true);
		vec3 beside = planet_fine(at, to_light * 0.0008, 1.0);
		float lit = 0.84 + (thick - towards_sun) * 0.9 + (large.b - beside.b) * 1.6 + large.b * 0.22 + finer.b * 0.22;
		lit = clamp(lit, 0.4, 1.15);
		vec3 white = vec3(0.93, 0.95, 1.0) * lit * (0.12 + 0.88 * smoothstep(-0.08, 0.7, sun_up)) * sunlight * 0.62;
		float veil = has_cloud_picture ? 0.0 : textureGrad(planet_cloud_map, at.uv, at.dx, at.dy).b;
		veil = smoothstep(0.55, 1.0, veil + rough * 0.35) * 0.35 * planet_cloudiness;
		colour = mix(colour, white, max(thick * 0.97, veil));
		// The air in front of it: blue, and nearly white where you look along the ground.
		float through = 1.0 - exp(-0.05 / max(facing, 0.02));
		vec3 air = mix(source_light(planet_blue), vec3(0.80, 0.91, 1.0), smoothstep(0.35, 0.03, facing)) * sunlight * 0.62;
		sky = mix(sky, mix(colour, air, through), clamp((1.0 - near) / pixel + 0.5, 0.0, 1.0));
	}
	// The line of air over the horizon.
	float over = max(near - 1.0, 0.0) / planet_air_height;
	float glow = exp(-over) * clamp((near - 1.0) / pixel + 0.5, 0.0, 1.0);
	float high_glow = exp(-over * 0.28 + min(middle, 0.0) * 8.0) * 0.22 * step(1.0, near);
	vec3 low_air = mix(source_light(planet_blue), vec3(0.80, 0.91, 1.0), exp(-over * 0.9));
	return sky * (1.0 - glow * 0.9) + (low_air * glow * 0.75 + source_light(planet_blue) * source_light(planet_blue) * high_glow) * sunlight;
}
