shader_type canvas_item;
render_mode blend_disabled, unshaded;
// Works out the clouds, a pixel at a time, into a small image that way_clouds.gdshader puts in the
// scene. From WebSDFCloud's web_cloud_march.gdshader, with the flat layer rolled into a shell round
// the centre line and lit from there.
//
// The view goes through clear air in jumps as long as the stored distance to the nearest cloud, and
// takes small steps only in cloud. The image's layout is in way_cloud_layer.gdshaderinc.

#include "way_light.gdshaderinc"
#include "way_cloud_layer.gdshaderinc"

uniform sampler3D cloud_shape : filter_linear, repeat_enable; // R = distance to cloud, G = density.
uniform sampler3D billows : filter_linear, repeat_enable;
uniform sampler3D wisps : filter_linear, repeat_enable;
uniform sampler2D last_image : filter_linear, repeat_disable; // The frame before, laid out the same.

uniform float shape_layers = 28.0; // Voxels through the height of the block.
uniform float shape_reach = 2000.0; // The stored distances go from minus to plus this.
uniform float shape_margin = 150.0; // How wrong they may be.
uniform float cloud_size = 1.0; // How large clouds are in a wheel station, next to those elsewhere.
uniform float squeeze = 0.7; // Rolling the block up brings clouds closer together, to at least this.

uniform vec3 camera_position;
uniform mat3 camera_basis;
uniform mat4 inverse_projection;
uniform mat4 last_view_projection;
uniform float moved_along = 0.0; // Metres the clouds drifted since the last frame.
uniform vec2 moved_turn = vec2(1.0, 0.0); // And how far they turned: cosine and sine.

uniform vec3 light_color = vec3(1.5);
uniform vec3 shade_color = vec3(0.3); // Light from all round, at the tops.
uniform vec3 bounce_color = vec3(0.2); // And from the land, at the bases.
uniform float thickness = 0.05; // How much light a metre of the densest cloud stops.
uniform float erosion = 0.6;
uniform float edge_erosion = 0.35;
uniform float billow_size = 600.0;
uniform float wisp_size = 170.0;
uniform float billow_along = 0.0;
uniform float wisp_along = 0.0;
uniform vec2 billow_turn = vec2(1.0, 0.0); // Cosine and sine, like moved_turn.
uniform vec2 wisp_turn = vec2(1.0, 0.0);
uniform float draw_distance = 45000.0;

uniform int max_steps = 96;
uniform int light_steps = 4;
uniform float step_length = 50.0;
uniform float step_growth = 0.00012; // Steps get longer with distance.
uniform bool show_steps = false;

uniform ivec2 color_size = ivec2(8, 8);
uniform int frame = 0;
uniform bool last_image_valid = false;
uniform float smoothing = 0.9;

const float WISPS_UNTIL = 6000.0; // Metres: too small to see beyond twice this.

float dither(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

float above(float v, float low) {
	return clamp((v - low) / max(1.0 - low, 1e-4), 0.0, 1.0);
}

// x = metres that are surely clear of cloud all round, y = density before the noise eats into it.
vec2 read_shape(vec3 world) {
	vec3 place = cloud_place(world);
	float outside = max(-place.y, place.y - 1.0) * (cloud_base - cloud_top);
	float edge = 0.5 / shape_layers;
	place.y = clamp(place.y, edge, 1.0 - edge);
	vec2 raw = textureLod(cloud_shape, place, 0.0).rg;
	if (raw.g > 0.0) {
		raw.g = outside > 0.0 ? 0.0 : above(raw.g, cloud_thinning(textureLod(cloud_map, place.xz, 0.0).g, cloud_amount_at(world)));
	}
	return vec2((raw.r * 2.0 - 1.0) * shape_reach, raw.g);
}

// Where something turning with the clouds was before they turned this far (cosine and sine). Its x and y
// count from the centre line.
vec3 turned_back(vec3 world, vec2 turn) {
	vec2 p = way_out(world);
	return vec3(p.x * turn.x + p.y * turn.y, p.y * turn.x - p.x * turn.y, world.z);
}

float cloud_density(vec3 world, float base, float far, bool fine) {
	if (base <= 0.0) {
		return 0.0;
	}
	float low = textureLod(billows, (turned_back(world, billow_turn) + vec3(0.0, 0.0, billow_along)) / billow_size, 0.0).r;
	float d = above(base, (1.0 - low) * erosion);
	if (fine && d > 0.0 && far < WISPS_UNTIL * cloud_size * 2.0) {
		float high = textureLod(wisps, (turned_back(world, wisp_turn) + vec3(0.0, 0.0, wisp_along)) / wisp_size, 0.0).r;
		d = above(d, (1.0 - high) * edge_erosion * (1.0 - smoothstep(WISPS_UNTIL, WISPS_UNTIL * 2.0, far / cloud_size)) * (1.0 - d));
	}
	return d;
}

// How much light goes on in a direction: 1 all round would be even.
float scatter(float facing, float forward) {
	float g2 = forward * forward;
	return (1.0 - g2) / pow(max(1.0 + g2 - 2.0 * forward * facing, 1e-4), 1.5);
}

// Cloud between a point and the light, in steps that double.
float cloud_towards_light(vec3 world, vec3 to_light) {
	float sum = 0.0;
	float size = 45.0 * cloud_size;
	float t = 0.0;
	for (int i = 0; i < light_steps; i++) {
		vec3 p = world + to_light * (t + size * 0.5);
		if (length(way_out(p)) < cloud_top) {
			break;
		}
		sum += cloud_density(p, read_shape(p).y, 1e9, false) * size;
		t += size;
		size *= 2.0;
	}
	return sum * thickness;
}

// Where the view enters and leaves a tube round the centre line: x > y if it misses.
vec2 cross_tube(vec3 from, vec3 ray, float radius) {
	float a = dot(ray.xy, ray.xy);
	vec2 eye = way_out(from);
	float b = dot(eye, ray.xy);
	float off = length(eye);
	float c = (off - radius) * (off + radius); // Not the difference of two squares: too coarse in a Ringworld.
	if (a < 1e-9) {
		return c < 0.0 ? vec2(-1e9, 1e9) : vec2(1e9, -1e9);
	}
	float disc = b * b - a * c;
	if (disc <= 0.0) {
		return vec2(1e9, -1e9);
	}
	// Written so that nothing is lost when looking straight down the Way.
	float q = -(b + (b < 0.0 ? -1.0 : 1.0) * sqrt(disc));
	float t1 = q / a;
	float t2 = abs(q) > 1e-6 ? c / q : t1;
	return vec2(min(t1, t2), max(t1, t2));
}

// The part of the view through the shell, on the near or the far side of the centre line.
vec2 cross_clouds(vec3 from, vec3 ray, bool far_side) {
	vec2 outer = cross_tube(from, ray, cloud_base);
	if (outer.x > outer.y) {
		return vec2(1.0, 0.0);
	}
	vec2 inner = cross_tube(from, ray, cloud_top);
	if (inner.x > inner.y) {
		inner = vec2(-dot(way_out(from), ray.xy) / max(dot(ray.xy, ray.xy), 1e-9)); // Closest to the line.
	}
	float most = draw_distance;
	if (ray.z < -1e-5) {
		most = min(most, (way_begins - from.z) / ray.z);
	}
	if (ring_half > 0.0 && abs(ray.z) > 1e-5) { // They stop at a Ringworld's walls.
		most = min(most, max((sign(ray.z) * ring_half - from.z + ring_middle) / ray.z, 0.0));
	}
	float enter = 0.0;
	if (ring_half > 0.0 && abs(from.z - ring_middle) > ring_half) { // From outside a wheel, only what is between its walls.
		if ((from.z - ring_middle) * ray.z >= 0.0) {
			return vec2(1.0, 0.0);
		}
		enter = (abs(from.z - ring_middle) - ring_half) / abs(ray.z);
	}
	return max(vec2(enter, 0.0), clamp(far_side ? vec2(max(inner.y, outer.x), outer.y) : vec2(outer.x, min(inner.x, outer.y)), 0.0, most));
}

// Where on the screen (0 to 1) a place was last frame. Outside that if it was not in view.
vec2 last_place(vec3 world) {
	vec4 clip = last_view_projection * vec4(world, 1.0);
	return clip.w > 0.0 ? vec2(0.5 + 0.5 * clip.x / clip.w, 0.5 - 0.5 * clip.y / clip.w) : vec2(-1.0);
}

// The same for a piece of cloud, which has moved since.
vec2 last_cloud_place(vec3 world) {
	// Only the difference: the whole distance to the centre line would be too coarse in a Ringworld.
	vec2 p = way_out(world);
	vec2 moved = p * (moved_turn.x - 1.0) + vec2(p.y, -p.x) * moved_turn.y;
	return last_place(world + vec3(moved, -moved_along));
}

// False if any part of a colour is infinite or not a number. It looks at the bits, because a graphics
// card may skip a comparison that could only matter for broken values.
bool is_sound(vec4 color) {
	return all(notEqual(floatBitsToUint(color) & uvec4(0x7f800000u), uvec4(0x7f800000u)));
}

void fragment() {
	ivec2 depth_size = (color_size + 1) / 2;
	vec2 texel = UV * vec2(float(color_size.x * 2 + depth_size.x), float(color_size.y));
	bool depth_only = texel.x >= float(color_size.x * 2);
	bool far_side;
	vec2 uv;
	if (depth_only) {
		uv = (texel - vec2(float(color_size.x * 2), 0.0)) / vec2(depth_size);
		far_side = uv.y >= 1.0;
		uv.y -= far_side ? 1.0 : 0.0;
	} else {
		uv = texel / vec2(color_size);
		far_side = uv.x >= 1.0;
		uv.x -= far_side ? 1.0 : 0.0;
	}
	vec4 view = inverse_projection * vec4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.5, 1.0);
	vec3 ray = normalize(camera_basis * (view.xyz / view.w));
	vec2 range = cross_clouds(camera_position, ray, far_side);

	// Colour hides its steps with jitter that smoothing takes out again. Depth is not smoothed.
	float jitter = depth_only ? 0.5 : dither(floor(uv * vec2(color_size)) + float(frame % 64) * vec2(5.588238, 3.17));
	float t = range.x + jitter * step_length;
	float through = 1.0;
	vec3 light = vec3(0.0);
	float entry = NO_CLOUD;
	float half_opaque = NO_CLOUD;
	float mean = 0.0; // Distance to the cloud that is seen.
	int steps = 0;
	while (steps < max_steps && t < range.y && through > 0.02 && !(depth_only && half_opaque >= 0.0)) {
		steps++;
		vec3 p = camera_position + ray * t;
		float size = step_length * (1.0 + t * step_growth / cloud_size);
		vec2 shape = read_shape(p);
		float skip = (shape.x - shape_margin) * squeeze;
		if (skip > 0.0) {
			t += max(skip, size);
			continue;
		}
		float sigma = cloud_density(p, shape.y, t, !depth_only) * thickness;
		if (sigma * cloud_size > 0.00003) {
			if (entry < 0.0) {
				entry = max(t - size, range.x);
			}
			float stays = exp(-sigma * size);
			if (!depth_only) {
				vec3 to_light = way_light_from(p);
				float strength = length(to_light);
				to_light /= strength;
				float facing = dot(ray, to_light);
				float cover = cloud_towards_light(p, to_light);
				// Light that bounced once, a few times and many times.
				float lit = exp(-cover) * mix(scatter(facing, 0.6), scatter(facing, -0.2), 0.4)
					+ 0.5 * exp(-cover * 0.25) * scatter(facing, 0.3) + 0.25 * exp(-cover * 0.0625);
				lit *= mix(1.0, 1.0 - exp(-sigma * 250.0 * cloud_size), 0.5); // Thin edges glow less.
				float height = clamp((cloud_base - length(way_out(p))) / (cloud_base - cloud_top), 0.0, 1.0);
				float open = exp(min(shape.x, 0.0) / (400.0 * cloud_size)); // Dimmer deep inside.
				vec3 around = mix(bounce_color, shade_color, sqrt(height)) * mix(0.35, 1.0, open);
				float seen = through * (1.0 - stays);
				light += seen * (light_color * strength * lit + around);
				mean += seen * t;
			}
			float before = through;
			through *= stays;
			if (half_opaque < 0.0 && through < 0.5) {
				half_opaque = t - size * 0.5 + min(log(before * 2.0) / sigma, size);
			}
		}
		t += size;
	}
	if (half_opaque < 0.0 && entry >= 0.0) {
		half_opaque = t;
	}
	if (depth_only) {
		COLOR = vec4(pack_cloud_depth(entry), pack_cloud_depth(half_opaque));
	} else {
		float alpha = 1.0 - through;
		float distance_seen = alpha > 0.0 ? mean / alpha : draw_distance;
		if (alpha > 0.0) {
			// Too little left to follow counts as nothing, or the bright line would show through.
			float solid = min(alpha / 0.98, 1.0);
			light *= solid / alpha;
			alpha = solid;
			// The same haze as the land, and nothing drawn at the far limit.
			vec3 p = camera_position + ray * distance_seen;
			float haze = haze_amount(p, camera_position);
			light = light * (1.0 - haze) + haze_light(p, camera_position, haze) * alpha;
			float fade = 1.0 - smoothstep(0.6, 0.95, distance_seen / draw_distance);
			light *= fade;
			alpha *= fade;
		}
		vec4 now = vec4(light, alpha);
		// Each frame is mixed into the next, so one broken pixel would stay, and spread as you move.
		if (!is_sound(now)) {
			now = vec4(0.0);
		}
		if (show_steps) {
			// Blue = few, yellow = many, red = ran out.
			float heat = float(steps) / float(max_steps);
			now = vec4(steps >= max_steps ? vec3(1.0, 0.0, 0.0) : mix(vec3(0.02, 0.05, 0.3), vec3(1.0, 0.9, 0.1), heat), 1.0);
		} else if (last_image_valid) {
			// Where this piece of cloud was on the screen last frame.
			vec2 was = last_cloud_place(camera_position + ray * distance_seen);
			if (was == clamp(was, 0.0, 1.0)) {
				vec2 image = vec2(textureSize(last_image, 0));
				float width = float(color_size.x);
				float column = clamp(was.x * width, 0.5, width - 0.5) + (far_side ? width : 0.0);
				vec4 last = textureLod(last_image, vec2(column / image.x, was.y), 0.0);
				ivec2 texel_was = min(ivec2(was * vec2(depth_size)), depth_size - 1) + ivec2(color_size.x * 2, far_side ? depth_size.y : 0);
				float entry_was = unpack_cloud_depth(texelFetch(last_image, texel_was, 0).rg);
				float trust = smoothing;
				if ((entry_was < 0.0) != (entry < 0.0)) {
					// Cloud on one side only. Trust it less if it has slid across what is behind it, or
					// it would leave a trail. Otherwise it is thin cloud that some steps miss.
					vec2 slid = last_cloud_place(camera_position + ray * max(entry, entry_was)) - last_place(camera_position + ray * draw_distance);
					trust *= mix(1.0, 0.5, smoothstep(0.25, 1.5, length(slid * vec2(color_size))));
				}
				if (is_sound(last)) {
					now = mix(now, last, trust);
				}
			}
		}
		COLOR = now;
	}
}
