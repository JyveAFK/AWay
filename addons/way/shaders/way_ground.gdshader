shader_type spatial;
// Colours the ground from height, slope and the values WayCellBuilder stores per vertex
// (COLOR = moisture, forest cover, farmland, temperature; CUSTOM1 = place in a town, shade under trees), lit from the centre line. From NoisyTerrain's
// terrain.gdshader. Up is towards the centre line, height is measured from the tube wall, and
// textures lie on (metres around, metres along).

#include "way_light.gdshaderinc"
#include "way_fields.gdshaderinc"
#include "way_tree_fade.gdshaderinc"
#include "way_cloud_far.gdshaderinc"

uniform sampler2D detail_noise : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_normal : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float around_fit = 1.0; // Makes a whole number of textures fit around the tube.
uniform float along_wrap = 0.0; // How far the world has been moved back, within one texture.
uniform float water_height = -10000.0; // Metres above the tube wall; far below it with lakes off.
uniform vec3 water_color : source_color = vec3(0.02, 0.11, 0.24); // Of far lakes, see water_painted(). WayWater sets it.
uniform vec3 town_grid = vec3(66.0, 46.0, 7.0); // Street to street, both ways, and street width.
// Above 1 makes slopes darker than they would really be, to bring out the shape of the land:
// light from straight overhead is flat.
uniform float relief : hint_range(1.0, 6.0) = 2.5;

uniform vec3 sand_color_a : source_color = vec3(0.70, 0.52, 0.34);
uniform vec3 sand_color_b : source_color = vec3(0.80, 0.66, 0.45);
uniform vec3 grass_dry_color : source_color = vec3(0.50, 0.47, 0.25);
uniform vec3 grass_lush_color : source_color = vec3(0.24, 0.40, 0.13);
uniform vec3 beach_color : source_color = vec3(0.74, 0.66, 0.48);
uniform vec3 lake_bed_color : source_color = vec3(0.30, 0.31, 0.24);
uniform vec3 snow_color : source_color = vec3(0.76, 0.80, 0.86);
uniform float snow = 0.0; // 1 = snow in the cold and on high ground, 0 = cool grass, and bare rock above the tree line.
uniform float tree_line = 480.0; // Metres above the tube wall.
uniform vec3 cool_grass_color : source_color = vec3(0.27, 0.37, 0.20); // Where it is cold, without snow.
uniform vec3 tundra_color : source_color = vec3(0.40, 0.38, 0.27); // And with it.
uniform vec3 jungle_color : source_color = vec3(0.20, 0.42, 0.10); // Grass where it is hot and wet.
// Canopy seen from afar, cold to hot. WayTrees reads the first three from its trees.
uniform vec3 conifer_color : source_color = vec3(0.10, 0.20, 0.09);
uniform vec3 broadleaf_color : source_color = vec3(0.13, 0.23, 0.07);
uniform vec3 palm_color : source_color = vec3(0.13, 0.27, 0.08);
uniform vec3 autumn_color : source_color = vec3(0.42, 0.22, 0.06);
uniform vec3 rock_color : source_color = vec3(0.36, 0.33, 0.30);
uniform vec3 rock_dry_color : source_color = vec3(0.55, 0.36, 0.25);
uniform vec3 street_color : source_color = vec3(0.52, 0.49, 0.45);
uniform vec3 garden_color : source_color = vec3(0.33, 0.47, 0.19);
uniform vec3 roofs_color : source_color = vec3(0.60, 0.38, 0.29); // Buildings too far away to be drawn.

// Shade under each tree; WayTrees sets how strong and how far.
uniform vec3 tree_shade_color : source_color = vec3(0.27, 0.23, 0.16); // Multiplies the ground's colour at full strength.
uniform float tree_shade_strength = 0.0;
uniform float tree_shade_distance = 400.0;

// The far arch of a Ringworld, painted from two pictures of the whole ring: see _paint_arch() in WayRing.
uniform sampler2D arch_land : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D arch_shape : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float arch_scale = 0.0; // Points per metre.
uniform float arch_height = 1500.0;
instance uniform float arch_from = -1.0; // Metres round the ring from which UV.y counts. Below 0: not the arch.

// The foot of a Ringworld's walls: metres from the wall to the edge of the walkway, and to the foot of the ridge. WayRing sets them.
uniform float walkway_width = 0.0;
uniform float ridge_width = 0.0;
uniform vec3 walkway_color : source_color = vec3(0.50, 0.51, 0.51);
uniform vec3 walkway_edge_color : source_color = vec3(0.66, 0.66, 0.63);

varying vec3 world_pos;
varying float tree_shade;
varying vec3 world_normal;
varying vec3 light_from; // View space.
varying vec3 town_spot; // Metres from the town's middle along its streets, and town or not: below 0 in a ringed village.

// How many levels coarser the shown cell across each edge is (start, far end, two sides); set per
// cell by WayWorld. Each edge has 8 numbers of 4 bits, one for every eighth of it. Edge points move onto the
// coarser cell's edge (CUSTOM0 holds the moves for 1 to 4 levels, CUSTOM2 for 5 to 8, UV.x which edge
// the point is on and how far along it, or which corner it is), so no crack or skirt shows.
instance uniform ivec4 edge_drop = ivec4(0);

// 1 = the buildings here are too far away to be drawn.
uniform float town_fade_start = 0.0;
uniform float town_fade_end = 1.0;

float town_far(vec3 world) {
	return smoothstep(town_fade_start, town_fade_end, distance(world, tree_eye));
}

void vertex() {
	int edge = int(UV.x);
	float move = 0.0;
	if (edge > 4) { // A corner, which has two edges.
		int row = (edge - 5) & 1;
		int column = (edge - 5) >> 1;
		int around = (edge_drop[row] >> (column * 28)) & 15;
		int along = (edge_drop[2 + column] >> (row * 28)) & 15;
		move = around > 4 ? CUSTOM0[around - 5] : (along > 4 ? CUSTOM2[along - 5] : 0.0);
	} else if (edge > 0) {
		int part = min(int(fract(UV.x) / 0.875 * 8.0 + 0.01), 7);
		int drop = (edge_drop[edge - 1] >> (part * 4)) & 15;
		move = drop > 4 ? CUSTOM2[drop - 5] : (drop > 0 ? CUSTOM0[drop - 1] : 0.0);
	}
	// The centre line is way_radius above the cell's own origin.
	VERTEX.xy += normalize(vec2(0.0, way_radius) - VERTEX.xy) * move;
	town_spot = CUSTOM1.xyz;
	tree_shade = CUSTOM1.w;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 up = vec3(-normalize(way_out(world_pos)), 0.0);
	vec3 across = vec3(-up.y, up.x, 0.0);
	vec3 n = normalize(world_normal);
	vec2 ground = vec2(UV.y * around_fit + around_from.y, world_pos.z + along_wrap);
	float dist = length(VERTEX);
	float n_fine = texture(detail_noise, ground / 16.0).r;
	float n_mid = texture(detail_noise, ground / 128.0).r;
	float n_big = texture(detail_noise, ground / 1024.0).r;

	// Fine bumps close to the camera.
	vec3 bump = texture(detail_normal, ground / 32.0).rgb * 2.0 - 1.0;
	n = normalize(n + (across * bump.x + vec3(0.0, 0.0, bump.y)) * 0.35 * smoothstep(500.0, 30.0, dist));

	vec4 land = COLOR; // Moisture, forest, farmland, temperature.
	float height = way_radius - length(way_out(world_pos));
	float above = height - water_height; // Metres above the water.
	float wet = step(above, 0.0);
	float beach_share = 1.0;
	if (arch_from >= 0.0) {
		vec2 points = vec2(textureSize(arch_land, 0));
		vec2 at = vec2(arch_from + UV.y, world_pos.z - ring_middle + ring_half) * arch_scale + 0.5;
		// Partly from further off, which takes the edge off the patches.
		land = mix(texture(arch_land, at / points), texture(arch_land, at / points, 2.5), 0.6);
		vec3 shape = texture(arch_shape, at / points).rgb;
		float soft = clamp(max(length(dFdx(at)), length(dFdy(at))) * 0.5, 0.05, 0.5);
		wet = smoothstep(0.5 - soft, 0.5 + soft, shape.r);
		height = shape.g * arch_height;
		n = normalize(up * shape.b + across * sqrt(max(1.0 - shape.b * shape.b, 0.0)));
		above = 100.0; // Beaches are too small to see.
	} else if (ring_half > 0.0) {
		// So far away, shores and beaches can be smaller than a pixel: they fade instead of breaking up into dots.
		float step_up = max(fwidth(above), 0.001);
		wet = smoothstep(step_up * 0.5, -step_up * 0.5, above);
		beach_share = clamp(4.0 / step_up, 0.0, 1.0);
	}

	float slope = 1.0 - dot(n, up);
	float moist = land.r + (n_big - 0.5) * 0.25 + (n_mid - 0.5) * 0.1;

	float warm = land.a + (n_big - 0.5) * 0.06 + (n_mid - 0.5) * 0.03;
	float hot = smoothstep(0.52, 0.64, warm);

	vec3 sand = mix(source_light(sand_color_a), source_light(sand_color_b), n_big);
	vec3 lush = mix(source_light(grass_lush_color), source_light(jungle_color), hot);
	vec3 grass = mix(source_light(grass_dry_color), lush, smoothstep(0.35, 0.65, moist));
	grass = mix(mix(source_light(cool_grass_color), source_light(tundra_color), snow), grass, smoothstep(0.30, 0.42, warm)) * (0.6 + 0.4 * n_mid + 0.4 * n_big);
	// Real desert only where it is hot: elsewhere dry land keeps some thin grass.
	float bare = 1.0 - smoothstep(0.17, 0.29, moist - hot * 0.12);
	vec3 colour = mix(grass, sand, bare * mix(0.55, 1.0, hot));

	// Forest: the floor under trees that are drawn, the canopy of those that are not.
	float tree_far = 1.0 - tree_drawn_share(tree_metric(world_pos));
	vec3 canopy = mix(source_light(conifer_color), source_light(broadleaf_color), smoothstep(0.36, 0.41, warm));
	canopy = mix(canopy, source_light(autumn_color), tree_autumn(land.a) * 0.75);
	canopy = mix(canopy, source_light(palm_color), smoothstep(0.58, 0.63, warm)) * (0.4 + 0.7 * n_mid + 0.5 * n_big);
	// Broken forest edges and clearings, rather than a smooth blend.
	float trees_here = smoothstep(0.35, 0.6, land.g + (n_big - 0.5) * 0.7 + (n_mid - 0.5) * 0.6);
	vec3 wood_floor = source_light(forest_floor_color) * (0.7 + 0.6 * n_mid);
	colour = mix(colour, mix(wood_floor, canopy, tree_far), trees_here * mix(0.75, 0.9, tree_far));

	float farm = smoothstep(0.42, 0.52, land.b + (n_mid - 0.5) * 0.12);
	if (farm > 0.0) {
		vec2 field_at = vec2(UV.y, world_pos.z - way_start);
		colour = mix(colour, farm_ground(field_at, ground, n_fine, n_mid, canopy, tree_far), farm);
	}

	vec3 rock = mix(source_light(rock_dry_color), source_light(rock_color), smoothstep(0.3, 0.5, moist)) * (0.65 + 0.7 * n_fine * n_mid * 2.0);
	colour = mix(colour, rock, smoothstep(0.14, 0.26, slope + (n_mid - 0.5) * 0.1));

	// Without snow, the heights are bare.
	float barren = (1.0 - snow) * smoothstep(0.9, 1.25, (height + (n_big - 0.5) * 160.0 + (n_mid - 0.5) * 60.0) / tree_line);
	colour = mix(colour, rock, barren * (1.0 - trees_here));

	// Snow in the cold, and lower down the colder it is. It slides off the steepest rock.
	float frost = snow * smoothstep(0.29, 0.22, warm - max(height - 150.0, 0.0) * 0.00035);
	colour = mix(colour, source_light(snow_color) * (0.88 + 0.2 * n_mid), frost * smoothstep(0.34, 0.2, slope) * (1.0 - trees_here * 0.75));

	// Shores: a strip of beach, then the lake bed.
	float shore = above + (n_mid - 0.5) * 2.5;
	colour = mix(source_light(beach_color) * (0.85 + 0.3 * n_fine), colour, max(smoothstep(1.2, 3.0, shore + slope * 20.0), 1.0 - beach_share));
	colour = mix(source_light(lake_bed_color), colour, smoothstep(-4.0, 0.0, shore));

	if (ring_half > 0.0 && ridge_width > 0.0 && arch_from < 0.0) {
		float off = ring_half - abs(world_pos.z - ring_middle); // Metres from the wall.
		float craggy = off / ridge_width + (n_big - 0.5) * 0.6 + (n_mid - 0.5) * 0.4;
		vec3 crag = source_light(rock_color) * (0.55 + 0.6 * n_fine + 0.5 * n_mid);
		colour = mix(colour, crag, smoothstep(1.25, 0.95, craggy) * (1.0 - trees_here * 0.5) * smoothstep(0.0, 4.0, above));
		float px = max(fwidth(off), 0.01);
		float walk = 1.0 - smoothstep(-0.5, 0.5, (off - walkway_width) / px);
		if (walk > 0.0) {
			// Slabs of 8 m with joints, which even out where they get too small to see.
			vec2 slab = vec2(ground.x, off) / 8.0;
			vec2 joint = abs(fract(slab + 0.5) - 0.5) * 8.0;
			float wide = max(fwidth(ground.x), px);
			float joints = (1.0 - smoothstep(0.06, 0.06 + wide, min(joint.x, joint.y))) * smoothstep(2.0, 0.3, wide);
			vec3 paving = source_light(walkway_color) * (0.8 + 0.25 * n_fine + 0.15 * n_mid) * (1.0 - 0.4 * joints);
			paving = mix(paving, source_light(walkway_edge_color), smoothstep(-0.5, 0.5, (off - walkway_width + 2.0) / px));
			colour = mix(colour, paving, walk);
			n = normalize(mix(n, normalize(world_normal), walk));
		}
	}

	if (town_spot.z > 0.01) {
		// Distance to the middle of the nearest street, both ways.
		vec2 cell = town_spot.xy / town_grid.xy;
		vec2 off = (0.5 - abs(fract(cell + 0.5) - 0.5)) * town_grid.xy;
		float px = max(fwidth(town_spot.x) + fwidth(town_spot.y), 0.05);
		float street = 1.0 - smoothstep(-px, px, min(off.x, off.y) - town_grid.z * 0.5);
		street = mix(street, 0.28, smoothstep(6.0, 25.0, px)); // Too small to see: their share of the ground.
		vec3 town = source_light(garden_color) * (0.75 + 0.5 * n_fine);
		town = mix(town, source_light(roofs_color) * (0.7 + 0.6 * n_fine), town_far(world_pos) * 0.5);
		if (max(abs(cell.x), abs(cell.y)) < 0.5) {
			street = 1.0; // The square in the middle.
		}
		town = mix(town, source_light(street_color) * (0.85 + 0.3 * n_fine), street);
		colour = mix(colour, town, smoothstep(0.35, 0.65, town_spot.z + (n_mid - 0.5) * 0.5 + (n_big - 0.5) * 0.6));
	}

	if (town_spot.z < -0.01) {
		// A ringed village: grass between the plinths, and from too far off to see those, some of their stone and roofs.
		vec3 village = mix(source_light(garden_color), grass, 0.5) * (0.75 + 0.5 * n_fine);
		village = mix(village, mix(source_light(street_color), source_light(roofs_color), 0.4) * (0.7 + 0.6 * n_fine), town_far(world_pos) * 0.6);
		colour = mix(colour, village, smoothstep(0.35, 0.65, -town_spot.z + (n_mid - 0.5) * 0.5 + (n_big - 0.5) * 0.6));
	}

	if (tree_shade > 0.0) {
		float eye = tree_metric(world_pos);
		float shade = tree_shade * tree_shade_strength * smoothstep(tree_shade_distance, tree_shade_distance * 0.6, eye);
		colour *= mix(vec3(1.0), source_light(tree_shade_color), shade);
	}

	vec3 mirror = vec3(0.0); // What a far lake reflects: much the same as in way_water.gdshader.
	float painted = water_painted(dist) * wet;
	if (painted > 0.0) {
		float shine = 0.02 + 0.98 * pow(1.0 - clamp(dot(normalize(CAMERA_POSITION_WORLD - world_pos), up), 0.0, 1.0), 5.0);
		colour = mix(colour, source_light(water_color) * (1.0 - shine), painted);
		mirror = mix(vec3(0.30, 0.36, 0.22), source_light(haze_color), 0.6);
		if (ring_half > 0.0) {
			mirror = ring_mirror(world_pos, reflect(normalize(world_pos - CAMERA_POSITION_WORLD), up));
		}
		mirror *= shine * painted;
		n = normalize(mix(n, up, painted));
	}
	float cloud = far_cloud_cover(world_pos, dist);
	colour = mix(colour, source_light(far_cloud_color), cloud);
	mirror *= 1.0 - cloud;
	n = normalize(mix(n, up, cloud));

	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(colour * blob_shade(world_pos, n) * (1.0 - haze));
	EMISSION = scene_colour(mirror * (1.0 - haze) + haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	light_from = (VIEW_MATRIX * vec4(way_light_from(world_pos), 0.0)).xyz;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// Takes the light's colour, energy and shadow, but not its direction.
		float full = length(light_from);
		float facing = clamp(dot(NORMAL, light_from) / full, 0.0, 1.0);
		DIFFUSE_LIGHT += pow(facing, relief) * full * ATTENUATION * LIGHT_COLOR / PI;
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
