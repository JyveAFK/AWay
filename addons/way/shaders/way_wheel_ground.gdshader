shader_type spatial;
render_mode cull_back;
// The land in a wheel station: the river bed, terraces and the white steps between them. WayWheelBuilder says what it stores in the points.
// Each region paints its terraces in its own way: gardens, town squares, farm strips, orchards and pools.

#include "way_light.gdshaderinc"
#include "way_wheel_light.gdshaderinc"

uniform sampler2D detail_noise : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float path_width = 5.0;
uniform vec2 roofs_from = vec2(1.0e9, 2.0e9); // Metres away: the roofs of the towns are painted from here on, where WayWheelHomes draws no houses any more.

uniform vec3 lawn_color : source_color = vec3(0.25, 0.40, 0.17);
uniform vec3 meadow_color : source_color = vec3(0.45, 0.48, 0.24);
uniform vec3 hedge_color : source_color = vec3(0.10, 0.24, 0.09);
uniform vec3 blossom_color : source_color = vec3(0.72, 0.50, 0.70);
uniform vec3 stone_color : source_color = vec3(0.86, 0.83, 0.78);
uniform vec3 paving_color : source_color = vec3(0.74, 0.67, 0.58);
uniform vec3 roof_color : source_color = vec3(0.50, 0.36, 0.26);
uniform vec3 path_color : source_color = vec3(0.66, 0.44, 0.31);
uniform vec3 soil_color : source_color = vec3(0.42, 0.29, 0.18);
uniform vec3 wheat_color : source_color = vec3(0.80, 0.63, 0.24);
uniform vec3 crop_color : source_color = vec3(0.36, 0.52, 0.14);
uniform vec3 sand_color : source_color = vec3(0.80, 0.70, 0.52);
uniform vec3 bed_color : source_color = vec3(0.36, 0.40, 0.32);
uniform vec3 water_color : source_color = vec3(0.03, 0.17, 0.27); // Of far water, see water_painted().

varying vec3 world_pos;
varying vec3 world_normal;
varying vec3 hub; // View space.
varying vec4 cut; // Strip, path, ramp, metres across.

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	cut = CUSTOM0;
}

vec3 paint_gardens(vec2 at, float fine, float mid, float big) {
	vec3 colour = mix(source_light(lawn_color), source_light(meadow_color), smoothstep(0.42, 0.62, big)) * (0.8 + 0.3 * mid + 0.15 * fine);
	float beds = smoothstep(0.63, 0.68, texture(detail_noise, at / 256.0 + 0.37).r);
	colour = mix(colour, mix(source_light(hedge_color), source_light(blossom_color), smoothstep(0.55, 0.65, fine)), beds * 0.85);
	// Paths wind through: where a slow noise crosses its middle.
	float winding = abs(texture(detail_noise, at / 512.0 + 0.71).r - 0.5) * 512.0 * 0.16;
	return mix(colour, source_light(path_color) * (0.85 + 0.3 * fine), below(winding, 1.5) * 0.9);
}

vec3 paint_town(vec2 at, vec2 shelf, float fine, float mid, float dist) {
	vec3 colour = source_light(paving_color) * (0.88 + 0.2 * mid);
	colour *= 1.0 - 0.16 * max(stripes(at.x, 4.0, 0.12), stripes(at.y, 4.0, 0.12));
	// Lawns in frames of hedge, with a street between every two.
	float along = abs(fract(at.x / 64.0) - 0.5) * 64.0;
	float inside = min(26.0 - along, min(shelf.x - path_width - 5.0, shelf.y - 6.0));
	colour = mix(colour, source_light(hedge_color) * (0.8 + 0.5 * fine), 1.0 - below(inside, 0.0));
	colour = mix(colour, source_light(lawn_color) * (0.85 + 0.35 * mid), 1.0 - below(inside, 1.4));
	// Rows as in WayWheelPlan, a little different in every frame.
	float row = floor((shelf.x - 12.0) / 30.0);
	float deep = shelf.x - 12.0 - row * 30.0;
	float half_long = 21.0 - 9.0 * random(vec2(floor(at.x / 64.0), row));
	float roof = (1.0 - below(half_long - along, 0.0)) * below(deep, 14.0) * step(0.0, row) * (1.0 - below(shelf.y, 5.0 + 14.0 - deep));
	return mix(colour, mix(source_light(roof_color), source_light(stone_color), below(deep, 4.0) * 0.6), roof * smoothstep(roofs_from.x, roofs_from.y, dist));
}

vec3 paint_farms(vec2 at, float fine, float mid) {
	// Long strips that run round the wheel, cut into plots 256 m long.
	float strip = floor(at.y / 24.0);
	float plot = floor(at.x / 256.0 + random(vec2(strip, 3.0)));
	float kind = random(vec2(strip + 500.0, plot));
	vec3 crop = kind < 0.3 ? source_light(wheat_color) : (kind < 0.62 ? source_light(crop_color) : (kind < 0.8 ? source_light(soil_color) : mix(source_light(crop_color), source_light(wheat_color), 0.45)));
	float rows = stripes(at.y, 1.5, 0.6);
	vec3 colour = mix(crop, mix(crop, source_light(soil_color), 0.55), rows) * (0.8 + 0.4 * mid);
	float edge = max(stripes(at.y, 24.0, 1.6), stripes(at.x + random(vec2(strip, 3.0)) * 256.0, 256.0, 3.0));
	return mix(colour, source_light(lawn_color) * (0.75 + 0.3 * fine), edge);
}

vec3 paint_orchards(vec2 at, float fine, float mid) {
	vec3 colour = mix(source_light(lawn_color), source_light(meadow_color), 0.4) * (0.8 + 0.35 * mid);
	// Rows of trees, seen from above. From afar, their share of the ground.
	vec2 spot = (fract(at / 8.0) - 0.5) * 8.0; // Where WayWheelTreePlacer plants them.
	float pixel = max(fwidth(at.x), fwidth(at.y));
	float crown = mix(1.0 - smoothstep(1.5, 2.6 + pixel, length(spot) + fine), 0.20, smoothstep(2.0, 5.0, pixel));
	vec3 tree = mix(source_light(hedge_color), source_light(blossom_color), 0.5 * step(0.7, random(floor(at / 128.0))));
	return mix(colour, tree * (0.8 + 0.5 * fine), crown);
}

void fragment() {
	vec3 up = to_hub(world_pos);
	vec3 n = normalize(world_normal);
	vec2 at = UV;
	float dist = length(VERTEX);
	float fine = texture(detail_noise, at / 8.0).r;
	float mid = texture(detail_noise, at / 64.0).r;
	float big = texture(detail_noise, at / 512.0).r;
	float shade = 1.0;
	vec3 mirror = vec3(0.0);
	vec3 colour;
	float height = way_radius - length(way_out(world_pos));

	if (cut.x < 0.5) { // The river bed, and the bank.
		colour = mix(source_light(bed_color), source_light(sand_color), smoothstep(-4.0, -1.0, height)) * (0.8 + 0.35 * fine);
		colour = mix(colour, source_light(stone_color) * (0.9 + 0.15 * fine), smoothstep(-0.25, -0.05, height));
		float painted = water_painted(dist) * (1.0 - smoothstep(-2.2, -1.8, height));
		if (painted > 0.0) {
			vec3 view = normalize(world_pos - CAMERA_POSITION_WORLD);
			float shine = 0.02 + 0.98 * pow(1.0 - clamp(-dot(view, up), 0.0, 1.0), 5.0);
			colour = mix(colour, source_light(water_color) * (1.0 - shine), painted);
			mirror = ring_mirror(world_pos, reflect(view, up)) * shine * painted;
			n = normalize(mix(n, up, painted));
		}
	} else if (cut.x < 1.5) { // A terrace.
		float gardens = max(1.0 - COLOR.r - COLOR.g - COLOR.b - COLOR.a, 0.0);
		vec2 shelf = UV2; // Metres from its front, and to its back.
		// One region gives way to the next in patches.
		vec4 lean = COLOR * (0.6 + 0.8 * vec4(big, 1.0 - big, mid, 1.0 - mid));
		float most = max(max(lean.r, lean.g), max(lean.b, max(lean.a, gardens)));
		vec3 pools = mix(source_light(sand_color), source_light(meadow_color), smoothstep(6.0, 30.0, abs(cut.w) * 0.2 + mid * 20.0)) * (0.8 + 0.35 * fine);
		if (most == lean.r) {
			colour = paint_town(at, shelf, fine, mid, dist);
		} else if (most == lean.g) {
			colour = paint_farms(at, fine, mid);
		} else if (most == lean.b) {
			colour = paint_orchards(at, fine, mid);
		} else if (most == lean.a) {
			colour = pools;
		} else {
			colour = paint_gardens(at, fine, mid, big);
		}
		// A white kerb along the front, and the path behind it.
		float walk = below(shelf.x, 1.0 + path_width) * cut.y;
		colour = mix(colour, source_light(path_color) * (0.85 + 0.25 * fine) * (1.0 - 0.12 * stripes(at.x, 2.0, 0.1)), walk);
		colour = mix(colour, source_light(stone_color) * (0.92 + 0.12 * fine), below(shelf.x, 1.0));
		// A hedge at the foot of the next step, and its shade.
		colour = mix(colour, source_light(hedge_color) * (0.7 + 0.7 * fine), below(shelf.y, 1.6 + mid) * smoothstep(0.8, 0.3, cut.z));
		shade = mix(0.72, 1.0, smoothstep(0.0, 7.0, shelf.y));
	} else { // A step: white stone with plants hanging over it, or a ramp.
		float down = UV2.y;
		colour = source_light(stone_color) * (0.84 + 0.18 * mid) * (1.0 - 0.14 * max(stripes(UV2.x, 2.0, 0.08), stripes(at.x, 4.0, 0.08)));
		// Thick at the top, breaking up into leaves further down.
		float clump = texture(detail_noise, vec2(at.x / 64.0, 0.3)).r * 0.6 + texture(detail_noise, vec2(at.x, UV2.x) / 16.0).r * 0.4;
		float hang = smoothstep(0.02, 0.10, clump - 0.40 - 0.22 * down / max(UV2.x + down, 1.0));
		colour = mix(colour, mix(source_light(hedge_color), source_light(lawn_color), fine) * (0.7 + 0.7 * fine), hang * 0.9);
		colour = mix(colour, source_light(stone_color), below(down, 0.35));
		shade = mix(0.8, 1.0, smoothstep(0.0, 5.0, UV2.x));
		// The ramp: grass with a path up the middle of it.
		vec3 slope = mix(source_light(lawn_color), source_light(meadow_color), mid) * (0.8 + 0.3 * fine);
		slope = mix(slope, source_light(path_color) * (0.85 + 0.25 * fine), below(abs(fract(at.x / 64.0) - 0.5) * 64.0, path_width * 0.5));
		float ramp = smoothstep(0.35, 0.6, cut.z);
		colour = mix(colour, slope, ramp);
		shade = mix(shade, 1.0, ramp);
	}

	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(colour * shade * blob_shade(world_pos, n) * (1.0 - haze));
	EMISSION = scene_colour(mirror * (1.0 - haze) + haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	hub = (VIEW_MATRIX * vec4(up, 0.0)).xyz;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += hub_light(NORMAL, normalize(hub)) * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
