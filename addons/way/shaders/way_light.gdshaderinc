// Light from the centre line, and the haze, shared by everything drawn in the Way.
// WayWorld fills these in for every material given to WayWorld.add_material().

uniform float way_radius = 5000.0;
uniform float way_start = 0.0; // Scene z of the start of the Way.
uniform vec3 haze_color : source_color = vec3(0.62, 0.74, 0.86);
uniform float haze_distance = 24000.0;
uniform float haze_curve = 1.4;
uniform float view_distance = 60000.0;
uniform vec3 line_color : source_color = vec3(1.0, 0.95, 0.84);
uniform float line_radius = 70.0;
uniform float glow_strength = 0.1;

// Which way the light comes from at a point, and how much of it. This is the exact sum over a
// glowing line that starts at way_start and never ends: length 1, straight from the centre line
// far down the Way; half of that, and leaning, at the start.
vec3 way_light_from(vec3 world) {
	float r = max(length(world.xy), 1.0);
	float s = world.z - way_start;
	float h = sqrt(r * r + s * s);
	return 0.5 * vec3(-world.xy / r * (1.0 + s / h), r / h);
}

// How much haze there is between the camera and a point: 0 none, 1 hidden.
float haze_amount(vec3 world, vec3 camera) {
	float d = distance(world, camera);
	float clear = exp2(-pow(d / haze_distance, haze_curve));
	return 1.0 - clear * smoothstep(1.0, 0.8, abs(world.z - camera.z) / view_distance);
}

// Light from the line caught by the haze between the camera and a point: the sum of
// 1 / (distance to the line) squared along the view, which has an exact answer.
vec3 haze_glow(vec3 world, vec3 camera) {
	vec3 ray = world - camera;
	float reach = length(ray);
	ray /= reach;
	reach = min(reach, haze_distance * 2.0);
	float a = max(dot(ray.xy, ray.xy), 1e-6);
	float b = dot(camera.xy, ray.xy);
	float side = camera.x * ray.y - camera.y * ray.x;
	float q = sqrt(side * side + a * line_radius * line_radius * 16.0);
	float glow = atan(a * reach * q, q * q + b * (a * reach + b)) / q;
	return line_color * glow * glow_strength * way_radius * 0.05;
}

// The haze colour at a point with its glow, to add on top of a colour already dimmed by (1 - haze_amount).
vec3 haze_light(vec3 world, vec3 camera, float amount) {
	return haze_color * amount + haze_glow(world, camera);
}
