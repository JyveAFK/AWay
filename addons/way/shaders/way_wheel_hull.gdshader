shader_type spatial;
render_mode unshaded, cull_back;
// The outside of a wheel station, its spokes and its hub. There is no air out there, so light comes from a sun, from the planet, and from the hub, and metal
// mirrors them and the nebula. All of that is worked out here, and the scene's own lights are not used.
// UV = metres along and across the plates. UV2.x = what it is (WayWheelShape.Kind).

#include "way_light.gdshaderinc"
#include "way_wheel_light.gdshaderinc"

uniform vec3 metal_color : source_color = vec3(0.56, 0.58, 0.64);
uniform vec3 trim_color : source_color = vec3(0.62, 0.47, 0.36); // Some plates, and their seams.
uniform vec3 white_color : source_color = vec3(0.90, 0.89, 0.88);
uniform vec3 window_color : source_color = vec3(1.0, 0.76, 0.44);
uniform float window_brightness = 2.0;
uniform float lamp_brightness = 5.0;
uniform float trim_share : hint_range(0.0, 1.0) = 0.06; // How many of the large plates have the trim's colour.
uniform float shine : hint_range(0.0, 2.0) = 1.0; // How much metal mirrors.
uniform vec2 plate_size = vec2(48.0, 26.0); // Metres. WayWheel fits the first to the wheel.
uniform vec3 sun_direction = vec3(-0.75, 0.55, -0.45);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.88);
uniform float sun_brightness = 1.5;
uniform vec3 planet_direction = vec3(0.62, 0.50, 0.60);
uniform vec3 planet_color : source_color = vec3(0.36, 0.52, 0.62);
uniform float planet_brightness = 0.5; // 0 = there is none.
uniform vec3 nebula_warm : source_color = vec3(0.95, 0.38, 0.20);
uniform vec3 nebula_cool : source_color = vec3(0.28, 0.24, 0.78);
uniform float hub_brightness = 1.3;
uniform vec3 land_glow : source_color = vec3(0.92, 0.88, 0.84); // Light the land throws back at what is above it,
uniform float land_brightness = 0.55; // from the spokes to the hub.
uniform float inner_radius = 0.0; // Metres from the axis within which it does. WayWheel sets it to the top of the walls.

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

// What a rough mirror shows of the sky in a direction.
vec3 mirrored(vec3 ray, float rough) {
	vec3 sky = mix(source_light(nebula_cool), source_light(nebula_warm), smoothstep(-0.8, 0.8, dot(ray, vec3(0.6, -0.3, 0.74)))) * 0.10 + vec3(0.09, 0.09, 0.11);
	sky += source_light(planet_color) * planet_brightness * smoothstep(0.55 - rough, 0.97, dot(ray, planet_direction)) * 1.4;
	float to_sun = max(dot(ray, sun_direction), 0.0);
	sky += source_light(sun_color) * sun_brightness * (pow(to_sun, mix(220.0, 24.0, rough)) * mix(6.0, 2.2, rough) + pow(to_sun, 4.0) * 0.55);
	return sky;
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 ray = normalize(world_pos - CAMERA_POSITION_WORLD);
	int kind = int(UV2.x + 0.5);
	vec3 colour = source_light(white_color);
	float metal = 0.12;
	float rough = 0.7;
	vec3 glow = vec3(0.0);
	if (kind == 0) {
		vec2 large = UV / plate_size;
		vec2 fine = large * vec2(4.0, 3.0);
		vec2 grain = fwidth(large);
		float seen = 1.0 - clamp(max(grain.x, grain.y) * 1.5 - 0.25, 0.0, 1.0);
		float seen_fine = 1.0 - clamp(max(grain.x * 4.0, grain.y * 3.0) * 1.5 - 0.25, 0.0, 1.0);
		float which = random(floor(large) + 0.5);
		float which_fine = random(floor(fine) + 7.5);
		colour = source_light(metal_color) * (1.0 + (which - 0.5) * 0.22 * seen + (which_fine - 0.5) * 0.09 * seen_fine);
		colour = mix(colour, source_light(trim_color) * (0.8 + 0.4 * which_fine), mix(trim_share, step(1.0 - trim_share, random(floor(large) + 31.5)), seen) * 0.6);
		float seam = max(stripes(UV.x, plate_size.x, 0.7), stripes(UV.y, plate_size.y, 0.7));
		seam = max(seam, 0.45 * max(stripes(UV.x, plate_size.x / 4.0, 0.25), stripes(UV.y, plate_size.y / 3.0, 0.25)));
		colour *= 1.0 - 0.6 * seam;
		metal = 0.95 * (1.0 - 0.5 * seam);
		rough = 0.35 + 0.4 * which * seen;
		// No two plates lie quite the same.
		vec3 lean = vec3(which, which_fine, random(floor(fine) + 19.5)) - 0.5;
		n = normalize(n + lean * 0.05 * seen);
	} else if (kind == 1) {
		colour *= 1.0 - 0.25 * stripes(UV.x, plate_size.x, 0.5) * step(1e-4, abs(UV.x) + abs(UV.y));
	} else if (kind == 2) {
		glow = source_light(window_color) * lamp_brightness;
	} else {
		// Every so often a dark stretch, and not every room is lit.
		float room = mix(0.75, step(0.25, random(vec2(floor(UV.x / 6.0), 3.0))), 1.0 - clamp(fwidth(UV.x) / 6.0, 0.0, 1.0));
		glow = source_light(window_color) * window_brightness * stripes(UV.x, 6.0, 4.2) * room * (1.0 - 0.7 * stripes(UV.y, 5.0, 0.8));
		colour = vec3(0.10);
		metal = 0.5;
		rough = 0.2;
	}
	float sun = max(dot(n, sun_direction), 0.0) * sun_brightness;
	float planet = (0.5 + 0.5 * dot(n, planet_direction)) * planet_brightness;
	float hub = max(dot(n, to_hub(world_pos)), 0.0) * hub_brightness;
	float glowing = land_brightness * smoothstep(1.0, 0.97, length(way_out(world_pos)) / max(inner_radius, 1.0)) * (0.7 - 0.3 * dot(n, to_hub(world_pos)));
	vec3 light = source_light(land_glow) * glowing + source_light(sun_color) * sun + source_light(planet_color) * planet * 0.45 + source_light(line_color) * hub + mix(source_light(nebula_cool), source_light(nebula_warm), 0.5 + 0.5 * n.x) * 0.06 + vec3(0.07, 0.07, 0.09);
	float slant = pow(1.0 - clamp(-dot(n, ray), 0.0, 1.0), 5.0);
	vec3 mirror = mirrored(reflect(ray, n), rough) * shine;
	vec3 seen_colour = colour * light * (1.0 - metal * 0.75) + mirror * mix(colour * metal, vec3(1.0), slant * 0.4) + glow;
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(seen_colour * (1.0 - haze) + haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
}
