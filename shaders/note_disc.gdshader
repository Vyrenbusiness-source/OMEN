shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Note als Kreis auf einem Quad oder einem flachen Zylinder, auf LESBARKEIT
// bei hoher Scroll-Geschwindigkeit ausgelegt:
//  - voll deckender, heller Kern (kaum Verlauf, Mitte nie dunkel)
//  - dicker, voll deckender Rim-Ring mit klarer AA-Kante (fwidth)
//  - feine dunkle Trennlinie Kern/Ring + dunkle Aussenkontur -> harte
//    Silhouette auch vor hellem Hintergrund, KEIN weicher Halo nach aussen
// fill_alpha 0.0 macht daraus einen reinen Ring (Lande-Socket).
// rim_boost: Lock-On-Aufhellung des Rings (gedeckelt, kein Bloom-Schleier).
// beat 0..1: Atmen max +2 % Helligkeit.
// approach 0..1: bewusst OHNE Wirkung auf Helligkeit/Schaerfe (ferne Noten
// bleiben gleich hell und scharf); Uniform bleibt fuer die Aufrufer erhalten.
// halo_strength: nur noch Staerke der dunklen Kontur (0 = keine).
// min_facing: Ferne Noten liegen sehr flach zur Kamera und kollabieren sonst
// zu duennen Strichen. Der Vertex-Shader kippt das Quad deshalb nur so weit
// zur Kamera, dass sein Blickwinkel-Sinus >= min_facing ist (max 35 Grad).
// An der Abfanglinie (steiler Blick) kippt nichts -> landet exakt aufs Pad.
// Kamera-zugewandte Quads (andere Modi) bleiben unveraendert.
uniform float min_facing: hint_range(0.0, 1.0) = 0.0;   // 0 = keine Kippung: Note bleibt flacher 2D-Ring wie das Pad (Nutzer-Vorgabe)

uniform vec4 base_color: source_color = vec4(0.15, 0.75, 1.0, 1.0);
uniform vec4 rim_color: source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float fill_alpha = 0.85;
uniform float rim_boost = 1.0;
uniform float halo_strength = 0.8;
uniform float master_alpha = 1.0;
uniform float beat: hint_range(0.0, 1.0) = 0.0;
uniform float approach: hint_range(0.0, 1.0) = 0.0;
// Nur Mania 3D: geschliffener Rand und eingelassene Tastenmitte.
uniform bool beveled = false;
uniform bool receptor = false;
uniform bool latched = false;
// Durchmesser und Staerke der 3D-Note. Quads und Pads bleiben unveraendert.
uniform vec2 disc_size = vec2(0.0);
varying vec3 disc;
varying flat float wall;

const float R_CORE = 0.70;   // Kern bis hier, danach Ring
const float R_RING = 0.93;   // Aussenkante Ring
const float R_EDGE = 0.995;  // Aussenkante dunkle Kontur

vec3 rotate_axis(vec3 v, vec3 k, float a) {
	return v * cos(a) + cross(k, v) * sin(a) + k * dot(k, v) * (1.0 - cos(a));
}

void vertex() {
	disc = vec3(UV * 2.0 - 1.0, 0.0);
	wall = 0.0;
	if (disc_size.x > 0.0) {
		disc = vec3(VERTEX.xz * (2.0 / disc_size.x), VERTEX.y / disc_size.y + 0.5);
		wall = 1.0 - step(0.5, NORMAL.y);
	}
	vec3 pivot = vec3(0.0, disc_size.y * 0.5, 0.0);
	vec3 center = (MODEL_MATRIX * vec4(pivot, 1.0)).xyz;
	vec3 n = normalize(disc_size.x > 0.0 ? MODEL_MATRIX[1].xyz : MODEL_MATRIX[2].xyz);
	vec3 v = normalize(CAMERA_POSITION_WORLD - center);
	float g = dot(n, v);
	if (g < 0.0) {
		n = -n;
		g = -g;
	}
	float tilt = clamp(asin(min_facing) - asin(clamp(g, 0.0, 1.0)), 0.0, radians(35.0));
	vec3 axis = cross(n, v);
	float al = length(axis);
	if (tilt > 0.0001 && al > 0.0001) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		wp = center + rotate_axis(wp - center, axis / al, tilt);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	}
}

void fragment() {
	vec2 p = disc.xy;
	float d = length(p);
	// Pixelbreite im Radialraum: Kante genau ~1 px weich, auch ganz in der Ferne.
	float aa = max(fwidth(d), 0.001);

	// Masken mit harten, AA-geglaetteten Kanten.
	float in_core = 1.0 - smoothstep(R_CORE - aa, R_CORE + aa, d);
	float in_ring = 1.0 - smoothstep(R_RING - aa, R_RING + aa, d);
	float in_all = 1.0 - smoothstep(R_EDGE - aa, R_EDGE, d);
	float ring = in_ring - in_core;
	float outline = in_all - in_ring;

	// Kern: satte Notenfarbe, nur leichter Verlauf (Mitte 88 %).
	float grad = mix(0.88, 1.0, smoothstep(0.0, R_CORE, d));
	vec3 core = base_color.rgb * grad * 0.92;
	// Feine dunkle Trennlinie direkt innen am Ring (klare Innenkante).
	float sep = 1.0 - smoothstep(0.0, 0.035 + aa, abs(d - (R_CORE - 0.03)));
	core *= 1.0 - 0.45 * sep;

	// Ring: hell, deckend; Lock-On hebt nur leicht an (max ~1.15).
	float boost = clamp(rim_boost, 0.0, 1.0);
	vec3 rim = rim_color.rgb * (1.0 + 0.15 * boost);

	// Dunkle Kontur: Notenfarbe stark abgedunkelt, nicht reines Schwarz.
	vec3 edge_col = base_color.rgb * 0.12;
	float edge_a = clamp(halo_strength, 0.0, 1.0) * 0.6 + 0.25;

	float fill = clamp(fill_alpha / 0.7, 0.0, 1.0);
	if (beveled) {
		// In der Ferne bleibt der Ring ohne feine Details vollstaendig lesbar.
		float detail = 1.0 - smoothstep(0.04, 0.17, aa);
		float face = smoothstep(0.71, 0.79, d) * (1.0 - smoothstep(0.85, 0.93, d));
		float glint = 1.0 - smoothstep(0.0, 0.048, abs(d - 0.87));
		float top = clamp(0.5 - p.y * 0.55 + p.x * 0.16, 0.0, 1.0);
		vec3 polished = rim * (0.50 + 0.41 * face + 0.17 * top);
		polished += mix(rim, vec3(1.0), 0.72) * glint * (0.20 + 0.52 * top);
		rim = mix(rim, polished, detail);
		if (receptor || latched) {
			// Rauchglas fuer den Tastenbuchstaben, schmale Indexstriche im Ring.
			float tick = 1.0 - smoothstep(0.016, 0.038, min(abs(p.x), abs(p.y)));
			rim = mix(rim, vec3(0.95), tick * face * 0.8);
			core = vec3(0.005, 0.008, 0.021) + base_color.rgb * (0.026 + 0.12 * d * d);
			core += base_color.rgb * (0.16 * smoothstep(0.58, 0.70, d));
			fill = 0.98;
			if (latched) {
				rim *= 0.84 + 0.16 * beat;
			}
		} else {
			// Getoentes Glas mit schmalem Reflex, klare Silhouette in der Ferne.
			float sheen = 1.0 - smoothstep(0.02, 0.24, abs(p.y + 0.36 - 0.19 * p.x + 0.22 * p.x * p.x));
			float lens = smoothstep(0.34, 0.69, d) * (1.0 - top);
			core *= 1.0 + detail * (0.65 * top - 0.56 + 0.62 * lens);
			core += detail * (0.21 * sheen + 0.075 * lens);
			fill = mix(0.79, 0.66, detail);
			rim += vec3(0.36) * face * detail * pow(abs(dot(p, vec2(0.88, 0.47))) / 0.94, 12.0);
		}
	}
	float ea = edge_a * max(fill, 0.4);
	// Vormultiplizierte Farbe / Deckung -> saubere AA-Kanten ohne Saum.
	vec3 pc = core * in_core * fill + rim * ring + edge_col * outline * ea;
	float a = in_core * fill + ring + outline * ea;
	// Atmen: max +2 % Helligkeit.
	pc *= 1.0 + 0.02 * clamp(beat, 0.0, 1.0);
	ALBEDO = pc / max(a, 0.001);
	ALPHA = clamp(a, 0.0, 1.0) * master_alpha;
	if (wall > 0.5) {
		// Nur die zum Spieler gerichtete Flanke, kein Durchscheinen hinten.
		float h = disc.z;
		float spec = pow(abs(dot(p, vec2(0.78, 0.625))), 12.0);
		float bevel = smoothstep(0.66, 0.96, h);
		float band = 1.0 - smoothstep(0.03, 0.19, abs(h - 0.28));
		ALBEDO = base_color.rgb * (0.058 + 0.31 * bevel + 0.37 * band)
				+ mix(base_color.rgb, vec3(1.0), 0.60) * spec * (0.18 + 0.61 * bevel);
		ALPHA = FRONT_FACING && !latched ? master_alpha : 0.0;
	}
}
