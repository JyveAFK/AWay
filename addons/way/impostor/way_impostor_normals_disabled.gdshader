shader_type spatial;
render_mode unshaded, cull_disabled;
// WayImpostorBaker's normal pass: the surface normal in the tree's own space, packed to 0-1.
#include "res://addons/way/impostor/way_impostor_normals.gdshaderinc"
