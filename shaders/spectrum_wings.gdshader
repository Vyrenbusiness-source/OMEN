shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Lokale Achsen: x nach aussen, y nach oben, z zum Spieler.
uniform vec3 line_color : source_color;
uniform vec3 accent_color : source_color;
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

varying vec3 surface;
varying flat vec3 face;
varying flat float part;
varying flat float light_level;
varying flat float mist;
varying flat float pitch;
varying float distance_z;
varying flat float hit;
varying flat float crest;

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
	hit = contact * (1.0 - smoothstep(0.0, 5.2, abs(depth - (1.0 - contact) * 24.0)));
	float wave = 1.0 - smoothstep(0.0, 0.19, abs(depth / 49.0 - (1.0 - bar_phase)));
	// Gleichmaessig versetzte Lichtkaemme statt gleichzeitig aufblitzender Spitzen.
	// Der vorderste Kamm startet genau auf dem Schlag an der Trefferlinie.
	crest = fract(beat_phase + depth / (spacing * 6.0));
	light_level = strength * (0.25 + 0.58 * pitch + pulse + wave * 1.25 + drop * 0.35);

	vec3 p = VERTEX + 0.5;
	surface = p;
	face = NORMAL;
	// Nur ein gemeinsamer Basshub bewegt die Geometrie. Die vier
	// Frequenzbaender steuern das Licht, ohne die Kontur zu verziehen.
	float push = bass_push * strength * motion;
	float lift = (0.78 + drop * 1.55) * strength * motion + 1.20 * push;
	float h = (1.28 + major * 2.86 + 0.40 * k + lift) * appear;
	float start = edge + 0.36;
	float foot = start + 1.75;
	float width = (0.45 + 0.24 * major) * appear;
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
		x = foot + sweep + p.x * width * taper + u * u * push * 0.78 * appear;
		y = -0.65 + h * u + width * (p.x - 0.5) * u * 0.92;
		z += (p.z - 0.5) * (1.12 - 0.72 * u) - 0.4 - u * h * 0.32;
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
	vec3 tint = mix(line_color, accent_color, 0.12 + 0.44 * u + 0.2 * drop);
	vec3 lamp = mix(tint, vec3(1.0), 0.12 + 0.18 * tip);
	float metal = 0.007 + 0.022 * side_face + 0.075 * pow(max(1.0 - v, 0.0), 4.0);
	// Schmaler Gegenreflex auf der gefasten Flanke der Boegen.
	float bevel = smoothstep(0.74, 0.95, v) * (1.0 - smoothstep(0.95, 1.0, v));
	metal += bevel * (0.036 + 0.058 * tip);
	vec3 base = (vec3(0.003, 0.005, 0.012) + tint * metal) * (0.52 + light_level * 0.62);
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
	float core = light * (0.46 + meter * 1.40 + flare * 3.0);
	vec3 emission = lamp * core * light_level;
	emission += tint * (0.06 * tip + 0.018 * meter + 0.18 * flare) * light_level;
	if (part > 2.5) {
		// Die Aussenleiste verbindet die Gelenke und gibt den Lichtimpulsen Tiefe.
		float path = distance_z / (spacing * 4.0) + bar_phase;
		float rush = 1.0 - smoothstep(0.0, 0.18, abs(fract(path + 0.5) - 0.5));
		float rim = line(p.y, 0.29, 0.13) + 0.3 * abs(face.y);
		emission = lamp * (0.08 + rim * (0.38 + 2.2 * rush + beat)) * strength;
	}
	if (part < 2.5) {
		emission += lamp * hit * strength * (0.12 + light * 2.2);
		emission += tint * bass_attack * strength * (0.10 + light * 0.5) * (1.0 - u);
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
