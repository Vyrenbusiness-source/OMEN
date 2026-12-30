shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 tint : source_color;
uniform float amount;
varying float strength;

void vertex() {
	// Virtuelles Spiegelbild unter der Glasplatte. Die Bahn schreibt keine
	// Tiefe, die Fassung schon. Daher verschwindet es beim Einrasten.
	vec3 center = MODEL_MATRIX[3].xyz;
	VERTEX.z -= 0.30 / max(length(MODEL_MATRIX[2].xyz), 0.001);
	strength = amount * smoothstep(0.55, 1.85, 3.0 - center.z)
			* (1.0 - smoothstep(9.0, 21.0, distance(CAMERA_POSITION_WORLD, center)));
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.72, 2.85);
	float r = length(p);
	float blur = 1.0 - smoothstep(0.1, 1.34, r);
	float streak = 1.0 - smoothstep(0.0, 0.49, abs(abs(p.x) - 0.64));
	ALBEDO = tint;
	ALPHA = strength * (0.044 + 0.092 * streak) * blur * (1.0 - 0.62 * p.y);
}
