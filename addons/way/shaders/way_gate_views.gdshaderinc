// Reading the all-round picture of the world behind a gate: six square views in one, three across and two down, in the order right, left, up /
// down, back, ahead, as WayGateViews takes them. The picture is what a screen shows, so it is turned
// back into light first: the scene it is shown in makes it a screen's picture again.

// The view in a direction seen from the gate (-Z ahead). spread = how far apart directions are from one pixel to the next.
vec3 gate_view(sampler2D views, vec3 to, float spread) {
	vec3 size = abs(to);
	vec2 at; // Right and up in the view.
	float number;
	if (size.x >= size.y && size.x >= size.z) {
		number = to.x > 0.0 ? 0.0 : 1.0;
		at = vec2(to.x > 0.0 ? to.z : -to.z, to.y) / size.x;
	} else if (size.y >= size.z) {
		number = to.y > 0.0 ? 2.0 : 3.0;
		at = vec2(to.x, to.y > 0.0 ? to.z : -to.z) / size.y;
	} else {
		number = to.z > 0.0 ? 4.0 : 5.0;
		at = vec2(to.z > 0.0 ? -to.x : to.x, to.y) / size.z;
	}
	float pixels = float(textureSize(views, 0).x) / 3.0;
	float blur = clamp(log2(max(spread * pixels * 0.5, 1.0)), 0.0, 4.0);
	float inset = 0.5 * exp2(ceil(blur)) / pixels; // Never blends in the view beside it.
	vec2 uv = clamp(vec2(at.x, -at.y) * 0.5 + 0.5, inset, 1.0 - inset);
	return textureLod(views, (uv + vec2(mod(number, 3.0), floor(number / 3.0))) / vec2(3.0, 2.0), blur).rgb;
}

// Godot's filmic curve, backwards. white = tonemap_white of the scene's environment.
vec3 gate_light(vec3 shown, float white) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY // Its shaders read and write a screen's colours, and only the curve works in light.
	shown = mix(pow((shown + 0.055) / 1.055, vec3(2.4)), shown / 12.92, lessThan(shown, vec3(0.04045)));
#endif
	const float ka = 0.88;
	const float kb = 0.6;
	const float kc = 0.1;
	const float kd = 0.2;
	const float ke = 0.01;
	const float kf = 0.3;
	float full = (white * (ka * white + kc * kb) + kd * ke) / (white * (ka * white + kb) + kd * kf) - ke / kf;
	vec3 y = min(shown, vec3(0.98)) * full + ke / kf;
	vec3 a = ka * (1.0 - y);
	vec3 b = kb * (kc - y);
	vec3 c = kd * (ke - y * kf);
	vec3 light = max((-b + sqrt(max(b * b - 4.0 * a * c, 0.0))) / (2.0 * a), vec3(0.0));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	light = mix(1.055 * pow(light, vec3(1.0 / 2.4)) - 0.055, light * 12.92, lessThan(light, vec3(0.0031308)));
#endif
	return light;
}
