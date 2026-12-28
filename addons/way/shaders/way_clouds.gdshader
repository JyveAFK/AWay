shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, blend_mix;
// Puts the cloud image from way_cloud_march.gdshader in the scene, over the whole screen: hides or
// thins the clouds where something solid is in front, and darkens the land under them. From
// WebSDFCloud's web_cloud_composite.gdshader.

#include "way_light.gdshaderinc"
#include "way_cloud_layer.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D cloud_image : filter_nearest, repeat_disable;
uniform ivec2 color_size = ivec2(8, 8);
uniform float shadows = 0.5;
uniform float shadows_down_to = -1.0e9; // Metres above the land. Below a wheel station's is its hull, and open space.
uniform float shadows_until = 1.0e9; // Metres away, where the clouds end. Further off there is no cloud to cast them, and on a Ringworld they would be specks, also on the sky.

// Metres above the tube wall between which shadows fade out. Higher than any land there is only the end cap,
// where the shadow of a cloud beside it runs all the way down: in a wide tube that is a streak many kilometres long.
const vec2 SHADOWS_UP_TO = vec2(1200.0, 2500.0);
const float SOFTEST = 60.0; // Metres over which even the thinnest cloud closes round something solid.

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// How much of the near (0) or far (1) clouds at this pixel is in front of what is solid there.
// Below 0 if there are none to go by.
float in_front(vec2 uv, float solid, int side) {
	ivec2 depth_size = (color_size + 1) / 2;
	vec2 at = uv * vec2(depth_size) - 0.5;
	ivec2 corner = ivec2(floor(at));
	vec2 part = fract(at);
	float sum = 0.0;
	float weights = 0.0;
	for (int i = 0; i < 4; i++) {
		ivec2 off = ivec2(i & 1, i >> 1);
		vec2 w = mix(1.0 - part, part, vec2(off));
		float weight = w.x * w.y + 0.001;
		vec4 depths = texelFetch(cloud_image, clamp(corner + off, ivec2(0), depth_size - 1) + ivec2(color_size.x * 2, side * depth_size.y), 0);
		float entry = unpack_cloud_depth(depths.rg);
		if (entry < 0.0) {
			continue; // No cloud here, so it says nothing about where cloud is.
		}
		float deep = max(2.0 * (unpack_cloud_depth(depths.ba) - entry), SOFTEST);
		sum += weight * clamp((solid - entry) / deep, 0.0, 1.0);
		weights += weight;
	}
	return weights > 0.0 ? sum / weights : -1.0;
}

// The clouds as far as they are in front of what is solid. Near and far are put together before
// blending pixels: a cloud can change from one to the other between two pixels, and blending each by
// itself would let light through there.
vec4 read_clouds(vec2 uv, float solid, bool past_line) {
	float near_shown = in_front(uv, solid, 0);
	float far_shown = in_front(uv, solid, 1);
	// Depth is coarser than colour. Where it misses one of the two, the other is the best guess.
	if (near_shown < 0.0) {
		near_shown = max(far_shown, 0.0);
	} else if (far_shown < 0.0) {
		far_shown = past_line ? near_shown : 0.0;
	}
	far_shown = max(far_shown, 0.0);
	vec2 at = uv * vec2(color_size) - 0.5;
	ivec2 corner = ivec2(floor(at));
	vec2 part = fract(at);
	vec4 sum = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		ivec2 off = ivec2(i & 1, i >> 1);
		vec2 w = mix(1.0 - part, part, vec2(off));
		ivec2 texel = clamp(corner + off, ivec2(0), color_size - 1);
		vec4 near = texelFetch(cloud_image, texel, 0) * near_shown;
		vec4 far = texelFetch(cloud_image, texel + ivec2(color_size.x, 0), 0) * far_shown;
		sum += w.x * w.y * (near + far * (1.0 - near.a));
	}
	return sum;
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	// The two renderers store depth differently, so each gets its own conversion.
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 behind = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	behind.xyz /= behind.w;
	float solid = length(behind.xyz);

	vec3 world = (INV_VIEW_MATRIX * vec4(behind.xyz, 1.0)).xyz;
	bool past_line = dot(way_out(world), world.xy - CAMERA_POSITION_WORLD.xy) > 0.0;
	vec4 clouds = read_clouds(SCREEN_UV, solid, past_line);

	// The light comes straight from the centre line, so one look at the map says how much cloud
	// is in its way.
	float shadow = 0.0;
	if (shadows > 0.0) {
		vec3 place = cloud_place(world);
		vec2 overhead = textureLod(cloud_map, place.xz, 0.0).rg;
		float cover = overhead.r * (1.0 - cloud_thinning(overhead.g, cloud_amount_at(world)));
		shadow = shadows * (1.0 - exp(-cover * 6.0)) * (1.0 - smoothstep(0.0, 0.6, place.y))
				* (1.0 - smoothstep(SHADOWS_UP_TO.x, SHADOWS_UP_TO.y, way_radius - length(way_out(world)))) * (1.0 - haze_amount(world, CAMERA_POSITION_WORLD))
				* (1.0 - smoothstep(0.6, 0.95, solid / shadows_until)) * step(shadows_down_to, way_radius - length(way_out(world)));
	}
	vec3 colour = clouds.rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	if (match_desktop) { // This renderer blends a screen's colours, not light, so each is turned into those by itself.
		colour = scene_colour(colour / max(clouds.a, 0.0001)) * clouds.a;
		shadow = 1.0 - pow(1.0 - shadow, 1.0 / 2.2);
	}
#endif
	float alpha = 1.0 - (1.0 - clouds.a) * (1.0 - shadow);
	ALBEDO = colour / max(alpha, 0.0001);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
