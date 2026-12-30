shader_type spatial;
render_mode unshaded, shadows_disabled;

// Gedrehte Metallfassung mit eingelassenem Lichtring und Hold-Anzeige.
uniform float top_radius = 0.615;
uniform float height = 0.275;
uniform vec3 tint : source_color;
uniform float press = 0.0;
uniform float progress = -1.0;
uniform float release = 0.0;
varying vec3 local;
varying flat float cap;

void vertex() {
	local = vec3(VERTEX.xz / top_radius, VERTEX.y / height + 0.5);
	cap = NORMAL.y;
}

float strip(float x, float center, float width, float aa) {
	return 1.0 - smoothstep(width - aa, width + aa, abs(x - center));
}

void fragment() {
	vec2 p = local.xy;
	float r = length(p);
	float h = local.z;
	float aa = max(fwidth(r) * 0.65, 0.001);
	float ah = max(fwidth(h) * 0.65, 0.001);
	vec2 n = p / max(r, 0.001);
	float shine = pow(abs(dot(n, vec2(0.82, 0.572))), 16.0);
	vec3 steel = mix(vec3(0.32, 0.38, 0.50), tint, 0.33);
	vec3 lamp = mix(tint, vec3(1.0), 0.13);
	vec3 metal = vec3(0.003, 0.004, 0.010) + steel * (0.034 + 0.13 * shine);
	// Der Bogen fuellt sich symmetrisch von hinten bis zur Vorderkante.
	float arc = acos(clamp(-n.y, -1.0, 1.0)) / PI;
	float meter = 1.0 - smoothstep(progress - 0.014, progress + 0.014, arc);
	float close = max(release, 0.0);
	float broken = max(-release, 0.0);
	vec3 response = lamp * close * (0.50 + smoothstep(0.24, 0.92, arc));
	response += vec3(1.0, 0.19, 0.066) * broken * smoothstep(0.20, 0.68, abs(n.x));
	if (cap > 0.5) {
		metal *= smoothstep(0.86, 0.95, r);
		metal += steel * strip(r, 0.982, 0.011, aa) * (0.24 + 0.61 * shine);
		metal += lamp * strip(r, 0.934, 0.024, aa) * (0.05 + 0.39 * press + 1.35 * meter);
		metal += response * strip(r, 0.934, 0.033, aa);
	} else {
		// Drei gedrehte Facetten, schmaler Lichtspalt, dunkler Kontakt zur Bahn.
		metal *= 0.28 + 0.72 * smoothstep(0.16, 0.95, h);
		metal += steel * strip(h, 0.91, 0.045, ah) * (0.12 + 0.75 * shine);
		metal += steel * strip(h, 0.18, 0.04, ah) * (0.08 + 0.18 * shine);
		float window = smoothstep(0.018, 0.045, abs(n.x)) * (1.0 - smoothstep(0.90, 0.96, abs(n.x)));
		metal += tint * window * strip(h, 0.49, 0.092, ah) * (0.22 + 1.18 * press);
		metal += tint * window * strip(h, 0.49, 0.28, ah) * press * 0.085;
		metal += response * strip(h, 0.16 + 0.72 * abs(release), 0.08, ah);
	}
	ALBEDO = metal;
}
