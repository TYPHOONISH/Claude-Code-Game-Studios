// The thick black outline of the look: the model drawn again, inflated along its normals, back faces only.
shader_type spatial;
render_mode cull_front, unshaded;

uniform float thickness : hint_range(0.0, 0.2) = 0.045;

void vertex() {
	VERTEX += NORMAL * thickness;
}

void fragment() {
	ALBEDO = vec3(0.04, 0.02, 0.03);
}
