// Shared by the tree model and distant tree shaders, so both agree exactly on which trees show,
// and by the ground shader, so the ground takes over the forest colour as trees thin out.
// From NoisyTerrain's tree_fade.gdshaderinc, with distance measured round the tube.
//
// Every tree is a fixed thing in the world: coarser cells hold a subset of the same trees.
// Each tree carries a rank (0 to 1) in INSTANCE_CUSTOM.x. The further away, the fewer ranks
// are kept, so trees thin out gradually by distance instead of per cell, and the trees a
// coarse cell drops are already faded out before that cell swaps in.
//
// Needs way_light.gdshaderinc first. WayTrees fills these in. Left as they are, no trees are drawn and the ground paints all forest.

uniform vec3 tree_eye = vec3(0.0); // The point the ground's detail follows (scene space).
uniform float tree_eye_ground = 5000.0; // Distance from the centre line to the ground there.
uniform float density_distance = 200.0; // All trees show inside this; see tree_keep().
uniform float model_fade_start = 500.0; // Models dissolve into impostors between these two.
uniform float model_fade_end = 700.0;
uniform float far_fade_start = -2.0; // All trees fade out between these two.
uniform float far_fade_end = -1.0;
uniform float grow_rate = 0.25; // Distant trees grow a little to make up for being fewer.
uniform vec3 forest_floor_color : source_color = vec3(0.18, 0.23, 0.11); // Ground under trees; fading trees start this colour.

// Distance to a tree as WayWorld._cell_distance() measures it: to the ground at the height it has
// under the camera, whatever the height here. So the fades always match the cells.
float tree_metric(vec3 world) {
	vec2 eye = way_out(tree_eye);
	float r = max(length(eye), 0.001);
	vec2 turn = normalize(way_out(world)) - eye / r;
	float dz = world.z - tree_eye.z;
	return sqrt((tree_eye_ground - r) * (tree_eye_ground - r) + tree_eye_ground * r * dot(turn, turn) + dz * dz);
}

// Share of trees kept at this distance. It follows the cells: inside density_distance all
// trees; each doubling of distance keeps a quarter as many. Evenly, so that there are as many trees to a
// piece of the screen all the way out, without rings where they thin faster. A quarter is reached before
// the coarser cell that holds only that quarter can swap in, so the trees it lacks are already gone.
float tree_keep(float m) {
	float near = density_distance / max(m, 1.0);
	return min(near * near, 1.0);
}

// 1 = fully shown, 0 = gone. Each tree fades while the kept share drops from 4x its rank
// to its rank. The finest level's trees (rank 0.25 to 1) fade from 1 instead, with their ranks
// squeezed into 0.25-0.6 and each fading over its own part of the ramp, so the woods thin out tree
// by tree, without a line where they all go at once (all are gone by 0.25).
float tree_thin(float m, float rank) {
	float near_far = 1.0 - smoothstep(far_fade_start, far_fade_end, m);
	bool finest = rank > 0.25;
	float r = finest ? mix(0.25, 0.6, (rank - 0.25) / 0.75) : rank;
	return (1.0 - smoothstep(finest ? 0.6 : 0.25, 1.0, r / tree_keep(m))) * near_far;
}

// Share of the forest still drawn as trees at this distance. The ground paints the rest.
float tree_drawn_share(float m) {
	return tree_keep(m) * (1.0 - smoothstep(far_fade_start, far_fade_end, m));
}

// 1 = draw as a model, 0 = draw as an impostor, in between = dissolving from one to the other.
float tree_model_share(float m) {
	return 1.0 - smoothstep(model_fade_start, model_fade_end, m);
}

// A tree fades in a little short and the colour of the forest floor, then darkens to its own
// colour as it reaches full height. The screen-door dissolve covers the first part.
float tree_fade_scale(float thin) {
	return mix(0.7, 1.0, thin);
}

float tree_fade_cover(float thin) {
	return smoothstep(0.0, 0.6, thin);
}

vec3 tree_fade_colour(vec3 albedo, float thin) {
	return mix(source_light(forest_floor_color), albedo, smoothstep(0.0, 0.85, thin));
}

float tree_grow(float m) {
	return 1.0 + grow_rate * log2(max(m / density_distance, 1.0));
}

// A fixed screen-space pattern for dissolving (interleaved gradient noise).
float tree_dither(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

// How autumnal broadleaf trees are at a temperature: a band between the cold and the mild land.
// WayTreePlacer.autumn() mirrors this.
float tree_autumn(float warm) {
	return smoothstep(0.36, 0.40, warm) * smoothstep(0.47, 0.43, warm);
}
