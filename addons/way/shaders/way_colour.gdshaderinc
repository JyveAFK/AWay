// Colours that come out the same in every renderer.
//
// Forward+ takes ALBEDO and EMISSION as light, and turns source_color uniforms and textures into it. Compatibility (web and
// phones) takes them as a screen shows them, and leaves source_color ones as they are. The shaders here do their sums in light,
// so there the colours have to be turned into it first and back at the end. Without that all is darker and harsher, with
// less haze: how it looks with WayWorld.match_desktop_light off. From BubbleCity.
//
// source_light(): around a source_color uniform or texture, before any sum with it.
// scene_colour(): around what goes into ALBEDO and EMISSION.
// as_source(): around light from elsewhere, before a sum with what source_light() gives.

#ifndef WAY_COLOUR
#define WAY_COLOUR

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
uniform bool match_desktop = false; // WayWorld.match_desktop_light.

vec3 screen_to_light(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

vec3 light_to_screen(vec3 light) {
	light = max(light, vec3(0.0));
	return mix(1.055 * pow(light, vec3(1.0 / 2.4)) - 0.055, light * 12.92, lessThan(light, vec3(0.0031308)));
}

// Only nearly right, but a lot quicker: some shaders do this for many colours.
vec3 source_light(vec3 c) {
	return match_desktop ? c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878) : c;
}

vec3 scene_colour(vec3 light) {
	return match_desktop ? light_to_screen(light) : light;
}

vec3 as_source(vec3 light) {
	return match_desktop ? light : light_to_screen(light);
}
#else
vec3 source_light(vec3 c) {
	return c;
}

vec3 scene_colour(vec3 light) {
	return light;
}

vec3 as_source(vec3 light) {
	return light;
}
#endif

#endif
