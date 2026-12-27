shader_type spatial;
render_mode cull_disabled;
// Distant trees as octahedral impostors baked from the tree model (see WayImpostorBaker and
// impostor/way_impostor.gdshaderinc): a card cut to the tree's outline for the view nearest the
// camera, which turns with the tree and shows it from above as well as from the side. From
// NoisyTerrain's tree_impostor.gdshader, lit from the centre line.

#include "way_light.gdshaderinc"
#include "way_tree_fade.gdshaderinc"
#include "way_tree_look.gdshaderinc"
#include "res://addons/way/impostor/way_impostor.gdshaderinc"

varying flat vec4 cells;
varying flat vec2 cell2;
varying flat vec3 weights;
varying vec3 local;
varying flat vec3 axis_x; // The tree's own axes; see imp_view_normal().
varying flat vec3 axis_y;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	tree = tree_state(base, INSTANCE_CUSTOM);
	snowy = INSTANCE_CUSTOM.w;
	axis_x = MODEL_MATRIX[0].xyz;
	axis_y = MODEL_MATRIX[1].xyz;
	if (tree.y <= 0.0 || tree.z >= 1.0) {
		VERTEX = vec3(0.0); // Hidden: collapse to a point so nothing is drawn.
	} else {
		vec3 centre = (MODEL_MATRIX * vec4(impostor_center, 1.0)).xyz;
		vec3 d = imp_view_dir(transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - centre));
		vec4 fc;
		vec2 fc2;
		vec3 fw;
		imp_frames(d, fc, fc2, fw);
		cells = fc;
		cell2 = fc2;
		weights = fw;
		local = imp_card_point(d, imp_corner(UV, imp_layout_frame(d)));
		VERTEX = (impostor_center + local * impostor_radius) * tree_grow(tree_metric(base)) * tree_fade_scale(tree.y);
		NORMAL = normalize(d * 0.5 + vec3(0.0, 1.0, 0.0));
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	light_from = (VIEW_MATRIX * vec4(way_light_from(base), 0.0)).xyz;
}

void fragment() {
	// The card takes exactly the pixels the model gives up, so the swap is a dissolve.
	if (tree_dither(FRAGCOORD.xy) < tree.z || tree_dither(FRAGCOORD.yx + 7.0) >= tree_fade_cover(tree.y)) {
		discard;
	}
	vec4 t = imp_sample(local, cells, cell2, weights);
	// Sharpen the alpha edge so distant (mipmapped) impostors keep their shape.
	float a = (t.a - 0.5) / max(fwidth(t.a), 0.0001) + 0.5;
	if (a < 0.5) {
		discard;
	}
	if (impostor_normals) {
		NORMAL = imp_view_normal(imp_normal(local, cells, cell2, weights), axis_x, axis_y, VIEW_MATRIX);
	}
	float haze = haze_amount(world_pos, CAMERA_POSITION_WORLD);
	ALBEDO = scene_colour(tree_colour(source_light(t.rgb / max(t.a, 0.001)), dot(NORMAL, normalize(light_from))) * (1.0 - haze));
	EMISSION = scene_colour(haze_light(world_pos, CAMERA_POSITION_WORLD, haze));
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += tree_light(NORMAL, light_from, ATTENUATION, LIGHT_COLOR);
	} else {
		DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
