shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// Stars, a coloured nebula, a sun and a planet round a wheel station, and its air in front of them (see WayWheelSky).

#include "way_light.gdshaderinc"
#include "way_stars.gdshaderinc"
#include "way_planet.gdshaderinc"

uniform vec3 nebula_warm : source_color = vec3(0.95, 0.38, 0.20);
uniform vec3 nebula_cool : source_color = vec3(0.28, 0.24, 0.78);
uniform float nebula_brightness = 0.5;
uniform vec3 planet_direction = vec3(0.0, 0.0, 1.0); // From the station.
uniform vec3 planet_light = vec3(1.0, 0.0, 0.0); // From the planet to its sun.
uniform float sun_size = 0.0; // The same for the sun.
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.88);
uniform float planet_size = 0.0; // Sine of half the angle it fills. 0 = no planet.
uniform vec3 planet_sea : source_color = vec3(0.05, 0.27, 0.38);
uniform vec3 planet_land : source_color = vec3(0.58, 0.36, 0.30);
uniform vec3 planet_cloud : source_color = vec3(0.95, 0.90, 0.88);
uniform vec3 planet_air : source_color = vec3(0.45, 0.75, 0.85);

varying vec3 ray_out;

void vertex() {
	ray_out = mat3(MODEL_MATRIX) * VERTEX;
}

float layered(vec3 p) {
	return cloudy(p) * 0.5 + cloudy(p * 2.1 + 3.0) * 0.27 + cloudy(p * 4.3 + 9.0) * 0.15 + cloudy(p * 8.9 + 1.0) * 0.08;
}

void fragment() {
	vec3 ray = normalize(ray_out);
	vec3 sky = starry_sky(ray, length(fwidth(ray)));
	if (nebula_brightness > 0.0) {
		vec3 bent = ray + 0.35 * vec3(cloudy(ray * 3.0), cloudy(ray * 3.0 + 7.0), cloudy(ray * 3.0 + 13.0));
		float veil = smoothstep(0.46, 0.82, layered(bent * 2.6 + 4.0));
		float hue = smoothstep(0.35, 0.65, cloudy(bent * 1.7 + 21.0));
		sky += mix(source_light(nebula_cool), source_light(nebula_warm), hue) * veil * nebula_brightness;
	}
	if (sun_size > 0.0) {
		float off = length(cross(ray, planet_light)) / sun_size;
		if (dot(ray, planet_light) > 0.0) {
			sky += source_light(sun_color) * (6.0 * smoothstep(1.1, 0.9, off) + 0.9 / (1.0 + off * off * 0.12) * smoothstep(40.0, 5.0, off));
		}
	}
	if (planet_size > 0.0) {
		float middle = dot(ray, planet_direction);
		vec3 side = ray - planet_direction * middle;
		float off = length(side) / planet_size; // 1 = its edge.
		float pixel = max(fwidth(off), 1e-4);
		if (middle > 0.0 && off < 1.3) {
			float disc = 1.0 - smoothstep(1.0 - pixel, 1.0 + pixel, off);
			vec3 n = normalize(side / planet_size - planet_direction * sqrt(max(1.0 - off * off, 0.0)));
			float lit = smoothstep(-0.12, 0.35, dot(n, planet_light));
			float ground = smoothstep(0.50, 0.55, layered(n * 2.3 + 30.0));
			vec3 colour = mix(source_light(planet_sea), source_light(planet_land), ground);
			colour = mix(colour, source_light(planet_cloud), smoothstep(0.50, 0.72, layered(n * vec3(3.0, 7.0, 3.0) + 60.0)));
			float rim = pow(clamp(off, 0.0, 1.0), 6.0);
			colour = mix(colour, source_light(planet_air), rim * 0.7) * lit;
			sky = mix(sky, colour, disc);
			sky += source_light(planet_air) * (1.0 - disc) * smoothstep(1.12, 1.0, off) * 0.35 * smoothstep(-0.4, 0.5, dot(side / max(length(side), 1e-4), planet_light));
		}
	}
	if (orbit_distance > 0.0) {
		sky = paint_planet(sky, ray, planet_direction, planet_light);
	}
	float hidden = ring_sky(CAMERA_POSITION_WORLD, ray);
	ALBEDO = scene_colour(sky * (1.0 - hidden) + ring_haze(hidden));
}
