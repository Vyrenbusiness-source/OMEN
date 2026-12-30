shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Lokale Achsen: x nach aussen, y nach oben, z zum Spieler.
uniform vec3 line_color : source_color;
uniform vec3 accent_color : source_color;
uniform vec3 shadow_tint : source_color;
uniform vec3 shape;
// x Anlauf, y Oeffnung, z Lichtfront, w geglaettete Songenergie.
uniform vec4 phrase;
uniform float edge;
uniform float rows;
uniform int profile;
uniform float near_z;
uniform float spacing;
uniform float travel;
uniform float motion;
uniform float beat;
uniform float downbeat;
uniform float bass_push;
uniform float bass_attack;
uniform float bar_phase;
uniform float beat_phase;
uniform float drop;
uniform float strength;
uniform vec4 bands;
uniform vec2 hits;
uniform vec2 echo;

varying vec3 surface;
varying flat vec3 face;
varying flat float part;
varying flat float light_level;
varying flat float mist;
varying flat float pitch;
varying float distance_z;
varying flat float hit;
varying flat float crest;
varying flat float front;

float echo_light(float contact, float depth) {
	return contact * (1.0 - smoothstep(0.0, 5.2, abs(depth - (1.0 - contact) * 24.0)));
}

void vertex() {
	float index = INSTANCE_CUSTOM.r;
	float side = INSTANCE_CUSTOM.g;
	part = INSTANCE_CUSTOM.b;
	float z = near_z - mod(index - travel, rows) * spacing;
	float depth = max(-z, 0.0);
	float appear = 1.0 - smoothstep(33.0, 68.0, depth);
	mist = (1.0 - smoothstep(12.0, 58.0, depth)) * appear;
	// Ein grosses Paar pro Vierergruppe. Bass unten, Hoehen an der Spitze.
	float k = mod(index, 4.0);
	float major = 1.0 - step(0.5, k);
	pitch = bands[int(k)];
	float pulse = beat * 0.22 + downbeat * 0.18 + bass_attack * 0.92;
	float contact = side < 0.0 ? hits.x : hits.y;
	float previous = side < 0.0 ? echo.x : echo.y;
	hit = max(echo_light(contact, depth), echo_light(previous, depth) * 0.75);
	front = 1.0 - smoothstep(0.0, 0.19, abs(depth / 49.0 - 1.32 * phrase.z));
	float wave = 1.0 - smoothstep(0.0, 0.19, abs(depth / 49.0 - (1.0 - bar_phase)));
	// Gleichmaessig versetzte Lichtkaemme statt gleichzeitig aufblitzender Spitzen.
	// Der vorderste Kamm startet genau auf dem Schlag an der Trefferlinie.
	crest = fract(beat_phase + depth / (spacing * 6.0));
	float quiet = (0.32 + 0.68 * phrase.w) * (1.0 - 0.67 * phrase.x);
	light_level = strength * (0.12 + quiet * (0.19 + 0.5 * pitch + wave * 0.84 + drop * 0.23)
			+ pulse * (1.0 - 0.45 * phrase.x) + 1.4 * front + 0.26 * phrase.y);

	vec3 p = VERTEX + 0.5;
	// Schliff im echten Querschnitt. Breite Deckflaechen und zwei schmale
	// Facetten fangen den Horizont aus verschiedenen Blickwinkeln auf.
	if (part > 0.5 && part < 2.5) {
		vec2 q = p.xz - 0.5;
		vec2 corner = step(vec2(0.49), abs(q));
		p.xz = 0.5 + sign(q) * (step(vec2(0.01), abs(q)) * vec2(0.36, 0.42)
				+ corner * vec2(0.14, 0.08) - corner.x * corner.y * vec2(0.047, 0.026));
	}
	surface = p;
	face = NORMAL;
	// Nur ein gemeinsamer Basshub bewegt die Geometrie. Die vier
	// Frequenzbaender steuern das Licht, ohne die Kontur zu verziehen.
	float push = bass_push * strength * motion * (1.0 - 0.46 * phrase.x);
	float open = (phrase.y - 0.68 * phrase.x) * strength * motion;
	float lift = (0.12 + phrase.w * 0.86 + drop * 1.08) * strength * motion + 1.58 * push;
	float h = (1.28 + major * 2.60 + 0.40 * k + lift + 1.22 * open) * appear * shape.x;
	float start = edge + 0.36;
	float foot = start + 1.75;
	float width = (0.53 + 0.30 * major) * appear;
	float x;
	float y;
	if (part < 0.5) {
		// Traverse mit abgesenktem Gelenk.
		x = mix(start, foot + width * 0.5, p.x);
		y = -0.10 - p.x * 0.39 - (1.0 - p.y) * 0.26;
		z += (p.z - 0.5) * 0.78 - p.x * 0.38;
	} else if (part < 1.5) {
		float u = p.y;
		float sweep = u * (h * 0.46 + 0.7 * appear);
		float taper = 1.0 - 0.68 * u;
		if (profile == 1) {
			// Umlaufbahnen: ein grosser offener Bogen, drei kuerzere Segmente.
			h += (0.18 + 1.65 * major) * appear;
			sweep = h * 0.23 * (sin(u * PI) - 0.15 * u);
			taper = 0.68 - 0.33 * u;
		} else if (profile == 2) {
			// Geknickte Schotte mit breiter Krone.
			sweep = h * (min(u, 0.34) * 0.88 + max(u - 0.75, 0.0) * 0.66);
			taper = 1.0 - u * 0.24;
		} else if (profile == 3) {
			// Stroemung laeuft in die Spitzen, im Bass oeffnet sich der Bogen.
			sweep = h * (0.25 * u + 0.16 * sin(5.2 * u + 0.09 * depth) * u);
			taper = 0.85 - u * 0.60;
		}
		// Feste Gelenke, die Spitzen oeffnen sich gleichzeitig nach aussen.
		x = foot + sweep * shape.y + p.x * width * taper + u * u * (push + open * 1.12) * appear;
		y = -0.65 + h * u + width * (p.x - 0.5) * u * 0.92;
		z += (p.z - 0.5) * (1.12 - 0.72 * u) - 0.4 - u * h * shape.z;
	} else if (part < 2.5) {
		// Unter der Fahrbahn gespiegelte kurze Finne, nach aussen gezogen.
		float u = 1.0 - p.y;
		x = foot + u * h * 0.74 + p.x * width * (1.0 - u * 0.78);
		y = -0.57 - u * (h * 0.68 + 0.2);
		z += (p.z - 0.5) * (1.12 - 0.68 * u) - 0.4 - u * h * 0.42;
	} else {
		x = foot + 0.07 + 0.14 * p.x;
		y = -0.51 - 0.20 * p.y;
		z += (p.z - 0.5) * spacing - 0.40;
	}
	distance_z = -z;
	VERTEX = vec3(side * x, y, z);
}

float line(float pos, float center, float radius) {
	float aa = max(fwidth(pos), 0.001);
	return (1.0 - smoothstep(radius - aa, radius + aa, abs(pos - center)))
			* min(1.0, radius * 2.0 / aa);
}

void fragment() {
	vec3 p = surface;
	bool support = part < 0.5;
	float u = support ? p.x : (part > 1.5 ? 1.0 - p.y : p.y);
	float across = support ? p.y : p.x;
	float side_face = support ? abs(face.y) : abs(face.x);
	float v = mix(across, p.z, side_face);
	float seam = line(v, 0.10, 0.055);
	float strip = mix(seam, line(v, 0.81, 0.069), side_face);
	float top = line(u, 0.965, 0.018);
	float edge_highlight = line(v, 0.98, 0.013);
	float tip = smoothstep(0.78, 1.0, u);
	// Verlaeufe liegen auf den Flaechen selbst und behalten ihre Perspektive.
	vec3 tint = mix(line_color, accent_color, 0.07 + 0.39 * u + 0.22 * drop);
	tint = mix(tint, shadow_tint, (1.0 - u) * 0.42);
	vec3 lamp = mix(tint, vec3(1.0), 0.055 + 0.16 * tip);
	// Die Flaechennormale entsteht erst nach der Verformung. Das Spiegelbild
	// der Lichtleiste wandert beim Vorbeiflug ueber den Schliff.
	vec3 normal = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, normal);
	float softbox = 1.0 - smoothstep(0.015, 0.28, abs(reflected.y - 0.22));
	float glint = 1.0 - smoothstep(0.0, 0.085, abs(reflected.y - 0.29));
	float side = 1.0 - smoothstep(0.0, 0.18, abs(abs(reflected.x) - 0.89));
	float cut = 1.0 - smoothstep(0.015, 0.16, min(v, 1.0 - v));
	vec3 metal = mix(shadow_tint, lamp, smoothstep(-0.2, 0.42, reflected.y));
	vec3 base = vec3(0.003, 0.005, 0.012) + metal * (0.015 + 0.033 * side_face + 0.18 * cut);
	base += metal * (0.16 * softbox + 0.15 * side + 0.24 * glint) * (0.32 + cut);
	base *= (0.52 + 0.21 * min(light_level, 2.0)) * (0.55 + 0.45 * mist);
	base *= 0.48 + 0.52 * smoothstep(0.0, 0.22, u);
	float light = strip * (0.65 + 0.95 * u) + top * tip + edge_highlight * 0.32;
	if (support) {
		light = line(v, 0.73, 0.06) * 0.48;
	} else if (part > 1.5) {
		light *= 0.44 * (1.0 - u);
	}
	float meter = 1.0 - smoothstep(0.0, 0.16, u - (0.2 + 0.76 * pitch));
	// Ein Lichtkamm steigt pro Schlag aus dem Fuss auf, die Pegel folgen der Musik.
	float climb = 1.0 - smoothstep(0.0, 0.18, abs(u - (1.36 * crest - 0.18)));
	float flare = part == 1.0 ? climb * (0.18 + bands.w * 0.65) : 0.0;
	float core = light * (0.43 + meter * 1.12 + flare * 2.7);
	vec3 emission = lamp * core * light_level;
	emission += tint * (0.06 * tip + 0.018 * meter + 0.18 * flare) * light_level;
	if (part > 2.5) {
		// Die Aussenleiste verbindet die Gelenke und gibt den Lichtimpulsen Tiefe.
		float path = distance_z / (spacing * 4.0) + bar_phase;
		float rush = 1.0 - smoothstep(0.0, 0.18, abs(fract(path + 0.5) - 0.5));
		float rim = line(p.y, 0.29, 0.13) + 0.3 * abs(face.y);
		emission = lamp * (0.025 + rim * (0.18 + 1.55 * rush + beat)) * strength
				* (0.38 + 0.62 * phrase.w) + lamp * front * strength;
	}
	if (part < 2.5) {
		emission += lamp * hit * strength * (0.12 + light * 2.2);
		emission += tint * bass_attack * strength * (0.10 + light * 0.5) * (1.0 - u);
		emission += shadow_tint * front * strength * (0.16 + 0.30 * cut);
	}
	// Gemeinsame Schulter fuer alle RGB-Kanaele. Selbst bei ueberlagerten
	// Treffern und Downbeats bleibt die Farbe der Welt im Leuchtstreifen.
	float peak = max(emission.r, max(emission.g, emission.b));
	float shoulder = 1.0 + 0.56 * max(peak - 0.55, 0.0);
	// Zum Bildrand weich zuruecknehmen, wo die Zaehler stehen.
	float edge_x = smoothstep(0.35, 0.47, abs(SCREEN_UV.x - 0.5));
	float hud = edge_x * (1.0 - smoothstep(0.12, 0.27, abs(SCREEN_UV.y - 0.42)));
	ALBEDO = (base + emission * (mist / shoulder)) * (1.0 - hud * 0.76);
}
