// The rest of what the two tree shaders share: late trees fading in, season, light and haze.
// Needs way_light.gdshaderinc and way_tree_fade.gdshaderinc first.

uniform float tree_clock = 0.0; // Seconds, from WayTrees.
uniform vec3 autumn_tint = vec3(2.7, 0.60, 0.30); // Multiplies a tree's own colour in full autumn.

// Set per cell when it first shows: trees ranked at or above fresh_rank are new compared with
// the cell it replaced, and fade in from fresh_time. This covers cells that arrive late
// (very fast flight, slow machines); on time, those trees are already faded out by distance.
instance uniform float fresh_rank = 2.0;
instance uniform float fresh_time = -100.0;

varying flat vec4 tree; // Tint, how much it has faded in, share drawn as a model, autumn.
varying flat float snowy;
varying vec3 world_pos;
varying vec3 light_from; // View space.

// The value for the varying `tree`, from the tree's place and INSTANCE_CUSTOM (rank, tint, autumn, snow).
vec4 tree_state(vec3 base, vec4 custom) {
	float m = tree_metric(base);
	float fresh = custom.x >= fresh_rank ? clamp((tree_clock - fresh_time) / 0.35, 0.0, 1.0) : 1.0;
	return vec4(0.75 + 0.5 * custom.y, tree_thin(m, custom.x) * fresh, tree_model_share(m), custom.z);
}

vec3 tree_colour(vec3 albedo, float facing_up) {
	float leaf = smoothstep(0.0, 0.3, (albedo.g - albedo.r) / max(albedo.g, 0.001)); // Not the bark.
	vec3 turned = mix(albedo, albedo * autumn_tint, tree.w * leaf);
	turned = mix(turned, vec3(0.55, 0.60, 0.68), snowy * smoothstep(0.1, 0.7, facing_up));
	return tree_fade_colour(turned * tree.x, tree.y);
}

// Leaves let light through and catch it from the ground, so shade is soft. A fading tree is lit more
// like the ground it fades into: dark undersides would show as black specks.
vec3 tree_light(vec3 normal, vec3 from, float attenuation, vec3 colour) {
	float full = length(from);
	float facing = dot(normal, from) / max(full, 0.001) * 0.5 + 0.5;
	facing = mix(0.7, mix(0.15, 0.8, facing * facing), smoothstep(0.0, 1.0, tree.y) * 0.8 + 0.2);
	return facing * full * attenuation * colour / PI;
}
