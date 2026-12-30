shader_type canvas_item;

// Ohne gespielte Map dieselbe ruhige Tiefenstaffelung wie beim Cover.
uniform vec3 base_color: source_color = vec3(0.42, 0.29, 0.12);
uniform float bass = 0.0;
uniform float kick = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 p = (UV - vec2(0.5, 0.44)) * vec2(aspect, 1.0);
	vec2 amber = p + vec2(0.11, 0.09);
	vec2 blue = p - vec2(0.56, 0.09);
	float glow = exp(-dot(amber, amber) * 3.1);
	vec3 graph = vec3(0.052, 0.047, 0.063);
	graph += base_color * glow * (0.25 + bass * 0.025 + kick * 0.018);
	graph += vec3(0.019, 0.044, 0.073) * exp(-dot(blue, blue) * 4.0);
	// Ein Pixel feines, unbewegtes Korn gegen Banding.
	float grain = (hash12(floor(FRAGCOORD.xy)) - 0.5) * 0.012;
	COLOR = vec4(graph * (1.0 - 0.40 * smoothstep(0.45, 1.18, length(p))) + grain, 1.0);
}
