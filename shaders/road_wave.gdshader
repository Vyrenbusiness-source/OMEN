shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Beat-Wellen auf dem Highway: weiche Leuchtbaender rollen zur Abfanglinie
// und treffen sie auf dem Schlag. Alle Abstaende relativ zur Quad-Groesse.
//  bar_phase  0..1  -> eine Welle pro Takt
//  beat_flash       -> kurzer Akzent auf den Kanten

uniform float lane_count = 4.0;
uniform float lane_width = 0.20238;
uniform float rail_x = 0.42857;
uniform float line_y = 1.0;
uniform float flight = 0.0;
uniform vec2 row_uv = vec2(10.21, 1.04);
uniform vec3 base_color: source_color = vec3(0.15, 0.75, 1.0);
uniform vec3 shadow_tint : source_color;
uniform vec4 phrase = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec2 hits;
uniform vec2 road_size = vec2(8.4, 49.0);
uniform float pad_radius = 0.65;
uniform float bar_phase = 0.0;
uniform float energy = 1.0;
uniform float wave_amount = 1.0;
// NASSE BAHN: der Himmel spiegelt sich Richtung Horizont (Fresnel-artig).
uniform vec3 sky_color: source_color = vec3(0.2, 0.4, 0.8);
uniform float refl_amount = 0.0;

// Groove-Hooks (vom Aufrufer gesetzt, Default 0 = altes Aussehen):
//  beat_flash 0..1 Licht-Schlag auf dem Beat (schnell abklingend)
//  downbeat   0..1 Taktanfang · music_energy 0..1 Musik-Intensitaet
uniform float beat_flash : hint_range(0.0, 1.0) = 0.0;
uniform float downbeat : hint_range(0.0, 1.0) = 0.0;
uniform float music_energy : hint_range(0.0, 1.0) = 0.0;

float band(float x, float center, float width) {
	// Glockenform mit weichem Auslauf (kein harter Rand).
	float d = (x - center) / width;
	return exp(-d * d * 3.0);
}

// Feine Markierungen in der Ferne ausblenden, bevor sie flimmern.
float stripe(float d, float radius, float pixel) {
	return (1.0 - smoothstep(radius - pixel, radius + pixel, d))
			* min(1.0, 2.0 * radius / pixel);
}

void fragment() {
	float x = abs(UV.x - 0.5);
	float y = UV.y / line_y;
	float px = max(fwidth(UV.x), 0.00001);
	float py = max(fwidth(y), 0.00001);
	float near_fade = smoothstep(0.0, 0.48, y);
	float front = 1.0 - smoothstep(1.0, 1.034, y);
	float rail = x - rail_x;
	float deck = 1.0 - smoothstep(0.037, 0.067, rail);
	vec3 tint = mix(vec3(0.34, 0.44, 0.64), base_color, wave_amount);
	vec3 light = mix(tint, vec3(0.72, 0.84, 1.0), 0.28);

	// Rauchglas unter den Noten. Eine schmale Fuge statt heller Innenrails.
	float lane = (UV.x - 0.5) / lane_width + 0.5 * lane_count;
	float seam = abs(fract(lane + 0.5) - 0.5) * lane_width;
	float inner = 1.0 - smoothstep(0.5 * lane_count - 0.5, 0.5 * lane_count, x / lane_width);
	float joint = stripe(seam, 0.00115, px) * inner;
	vec3 shadow = mix(tint, shadow_tint, 0.83 * wave_amount);
	vec3 color = vec3(0.002, 0.003, 0.008) + shadow * 0.008;
	float depth = (1.0 - y) * road_size.y;
	float fresnel = pow(1.0 - abs(dot(VIEW, NORMAL)), 3.0);
	float glass = smoothstep(0.015, 0.28, seam / lane_width);
	color += light * glass * (0.006 + 0.014 * fresnel);
	color += shadow * fresnel * (0.026 + 0.035 * phrase.w) * wave_amount;
	// Ein schmaler Schliff links und rechts jeder versenkten Fuge.
	color += light * stripe(abs(seam - 0.0036), 0.0012, px) * inner * 0.023 * near_fade;
	// Hinter den Pads endet die Fuge vor der Timing-Leiste.
	float lane_end = 1.0 - smoothstep(0.998, 1.012, y);
	color += light * joint * lane_end * 0.042;
	color += sky_color * (0.18 * refl_amount * pow(max(1.0 - y, 0.0), 2.2));

	// Licht laeuft im Takt vor allem an den Raendern entlang. Die Mitte
	// bleibt auch bei hohen BPM und gleichzeitigem Downbeat ruhig.
	float wave = band(y, bar_phase, 0.14) * wave_amount * front;
	wave *= (0.35 + 0.65 * near_fade) * min(energy, 1.5);
	float spill = exp(-abs(rail) * 30.0);
	color += tint * spill * (0.07 + 0.18 * wave + 0.03 * music_energy + 0.15 * beat_flash);
	color += light * band(rail, 0.0, 0.017) * (0.12 + 0.20 * beat_flash);
	color += tint * band(y, 0.994, 0.043) * (0.014 + 0.015 * downbeat);

	// Beidseitige Lichtsegmente und eine feine aeussere Einfassung.
	// Gleiches Koordinatensystem wie die Streben ausserhalb der Fahrbahn.
	float row = (1.0 - y) * row_uv.x + row_uv.y + flight;
	float cell = row * 2.0;
	float d = abs(fract(cell + 0.5 + rail * 6.0) - 0.5);
	float segment = stripe(d, 0.315, py * row_uv.x * 2.0 + px * 6.0);
	float lamps = stripe(abs(rail - 0.025), 0.007, px) * segment;
	float trim = stripe(abs(rail - 0.043), 0.0013, px);
	color += light * (lamps * (0.20 + 0.68 * wave + 0.55 * beat_flash) + trim * 0.16) * near_fade;
	// Die Streben spiegeln sich perspektivisch am Rand. Die Zuordnung zur
	// Strebenreihe bleibt auch bei anderer Fahrbahnbreite erhalten.
	float ratio = (rail_x + 2.12 / road_size.x) / max(x, 0.26);
	float row_ref = row + ((ratio - 1.0) * (depth + CAMERA_POSITION_WORLD.z - 3.0) - 0.40)
			* row_uv.x / road_size.y;
	float blur = min(0.45, fwidth(row_ref) + 0.09 + max(-rail, 0.0) * 1.8);
	float glint = band(fract(row_ref + 0.5), 0.5, blur);
	float reflection = glint * (0.072 / blur) * smoothstep(0.28, rail_x, x) * smoothstep(0.12, 0.54, y);
	float front_light = 1.0 - smoothstep(0.0, 0.19, abs(1.0 - y - 1.32 * phrase.z));
	float hit = UV.x < 0.5 ? hits.x : hits.y;
	float echo = hit * (1.0 - smoothstep(0.0, 5.2, abs(depth - (1.0 - hit) * 24.0)));
	float rush = front_light * 0.65 + echo * 0.30;
	color += (shadow * (0.24 + 0.42 * phrase.w + rush) + light * beat_flash)
			* reflection * wave_amount * near_fade;
	color += (tint * spill + light * lamps) * rush * wave_amount * front;
	// Kontakt der Sockel zur Platte und schmale Spiegelkante darunter.
	vec2 foot = vec2((fract(lane) - 0.5) * lane_width * road_size.x, depth) / pad_radius;
	float r = length(foot);
	float socket = 1.0 - smoothstep(rail_x - 0.028, rail_x, x);
	color *= 1.0 - 0.82 * socket * (1.0 - smoothstep(0.96, 1.36, r));
	color += light * band(r, 1.07, 0.09) * socket * (0.037 + 0.033 * beat_flash);
	// Kurze Lichtmarken zwischen den Pads, keine durchgehende Querlinie.
	float mark = stripe(seam, 0.0024, px) * inner * stripe(abs(y - 0.992), 0.004, py);
	color += light * mark * (0.42 + 0.24 * beat_flash * wave_amount);
	ALBEDO = color * mix(0.55 + 0.45 * lane_end, 1.0, smoothstep(0.31, 0.43, x));
	ALPHA = deck * (0.82 + 0.12 * near_fade);
}
