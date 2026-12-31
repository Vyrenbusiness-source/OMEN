extends Control

## OMEN Hauptmenue: Logo-Buehne, links Spielen + Liste (Multiplayer, Daily
## Trace, Tutorial, Einstellungen, Beenden), rechts zwei animierte Modus-Szenen.
## Am Rand: Profil mit Online-Punkt, "Laeuft gerade", Update-Hinweis, Version.
## Das letzte Cover bleibt sichtbar. Nur die Bedienelemente reagieren auf den Beat.

const COL_ACCENT := UiTheme.ACCENT

var _pp_label: Label
var _name_label: Label
var _card_avatar: Control
# Interaktive Tutorial-Tour: Pfeil zeigt auf ECHTE Menue-Elemente.
var _profile_card: Control
var _btn_play: Button
var _btn_mp: Button
var _btn_mania: Button
var _btn_settings: Button
var _tour_step := -1
var _tour_steps: Array = []
var _tour_overlay: Control
# Leise Menue-Musik: der zuletzt gespielte Song ab seiner Preview-Stelle.
var _music: AudioStreamPlayer
var _viz: MusicMeter
var _beat_clock: BeatClock
# Bass-Reaktivitaet: Logo und Shader-Hintergrund bei leerer Bibliothek.
var _bg_mat: ShaderMaterial
var _bass_avg: float = 0.0
var _bass_smooth: float = 0.0
var _kick: float = 0.0
var _pulse: float = 0.0 ## einheitlicher Puls: BeatClock, sonst Spektrum-Kick
const MUSIC_DB := -14.0
# Now-Playing-Leiste.
var _np_bar: Control
var _np_progress: ColorRect
var _np_track: Control
var _np_title: Label
var _np_clip: Control
var _np_t: float = 0.0
# Menue-Musik wartet auf die Hintergrund-Vorbereitung dieser .osz.
var _music_wait := ""
var _music_wait_t := 0
# Shader-Warmup (einmal pro Prozess): Gameplay-Shader im Hintergrund laden,
# dann ein paar Frames unsichtbar in einem SubViewport rendern. Die geladenen
# Shader bleiben referenziert -> load() in der Gameplay-Szene ist sofort fertig,
# und beim ersten Song kommt kein Kompilier-Haenger.
const WARMUP_SPATIAL := [
	"aurora", "glow_dot", "god_rays", "hit_ring", "hold_beam", "note_disc",
	"note_square", "planet", "plasma_line", "rail_fire", "road_wave",
	"skill_stream", "slider_body", "space_bg", "spark", "spiral_galaxy", "tunnel",
]
const WARMUP_CANVAS := ["screen_fx", "screen_glow"]
const WARMUP_FRAMES := 3
static var _warm_shaders: Array[Shader] = []
const BROWSER_SCENE := "res://scenes/song_select.tscn"

## Logo (Quelle: docs/media/logo.svg, hier ohne Kachel und mit heller Schrift
## fuer den dunklen Menue-Hintergrund). Pfade gleich wie in logo.svg halten.
const LOGO_SIZE := Vector2(461, 88)
## Breite der viewBox von LOGO_SVG (inkl. 4 Einheiten Rand je Seite); Basis fuer Punkt und Einzug.
const LOGO_VB_W := 725.8
const LOGO_SVG := """<svg xmlns="http://www.w3.org/2000/svg" viewBox="-4 -4 725.8 139" width="461" height="88">
<g transform="translate(-8 -34.5)">
<path d="M97.82 73.82L126.98 115.94A28 28 0 1 0 126.98 84.06L97.82 126.18A46 46 0 1 1 97.82 73.82Z" fill="none" stroke="#ECE6DA" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="115.95" cy="100" r="13" fill="#F2A23A"/>
</g>
<g transform="translate(-50.1 -59.5)">
<path d="M278.6 99A33 33 0 0 1 344.6 99V151A33 33 0 0 1 278.6 151Z" fill="none" stroke="#ECE6DA" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M397.6 184V66L440.5 139.16L483.4 66V184" fill="none" stroke="#ECE6DA" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M602.4 66H536.4V184H602.4M536.4 125H592.5" fill="none" stroke="#ECE6DA" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
<path d="M655.4 184V66L721.4 184V66" fill="none" stroke="#ECE6DA" stroke-width="13" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="757.9" cy="176" r="10" fill="#F2A23A"/>
</g>
</svg>"""
static var _browser_scene: PackedScene = null
static var _browser_req := false
var _warm_pending: Array[String] = []
var _warm_vp: SubViewport = null
var _warm_frames := 0
var _warm_t := 0


func _begin_shader_warmup() -> void:
	# Song-Browser-Szene (song_select.gd ~2600 Zeilen) schon im Hintergrund
	# laden + kompilieren; die Referenz haelt sie im ResourceCache, sodass
	# SceneFader.go() -> change_scene_to_file() sie sofort bekommt.
	if _browser_scene == null and not _browser_req:
		_browser_req = AsyncLoad.request(BROWSER_SCENE, "PackedScene", true) == OK
	if not _warm_shaders.is_empty():
		return
	_warm_t = Time.get_ticks_usec()
	for n in WARMUP_SPATIAL + WARMUP_CANVAS:
		var path := "res://shaders/%s.gdshader" % n
		if ResourceLoader.exists(path):
			AsyncLoad.request(path, "Shader")
			_warm_pending.append(path)


func _shader_warmup_step() -> void:
	if _browser_req and ResourceLoader.load_threaded_get_status(BROWSER_SCENE) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_browser_req = false
		_browser_scene = AsyncLoad.fetch(BROWSER_SCENE) as PackedScene
	if _warm_vp != null:
		_warm_frames += 1
		if _warm_frames > WARMUP_FRAMES:
			_warm_vp.queue_free()
			_warm_vp = null
			GameSession.perf_since("Hauptmenue: Shader-Warmup fertig (seit _ready)", _warm_t)
		return
	if _warm_pending.is_empty():
		return
	for path in _warm_pending:
		var st := ResourceLoader.load_threaded_get_status(path)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	var shaders: Array[Shader] = []
	for path in _warm_pending:
		var sh := AsyncLoad.fetch(path) as Shader
		if sh != null:
			shaders.append(sh)
	_warm_pending.clear()
	_warm_shaders = shaders
	_build_warmup_viewport(shaders)


## Winziger, unsichtbarer SubViewport (nie auf dem Bildschirm): je Shader ein
## Quad vor der Kamera, Umgebung mit Glow wie im Gameplay.
func _build_warmup_viewport(shaders: Array[Shader]) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 4)
	vp.add_child(cam)
	var quad := QuadMesh.new()
	var i := 0
	for sh in shaders:
		var mat := ShaderMaterial.new()
		mat.shader = sh
		if sh.get_mode() == Shader.MODE_CANVAS_ITEM:
			var r := ColorRect.new()
			r.size = Vector2(8, 8)
			r.position = Vector2(i % 8, i / 8) * 8.0
			r.material = mat
			vp.add_child(r)
		else:
			var mi := MeshInstance3D.new()
			mi.mesh = quad
			mi.material_override = mat
			mi.position = Vector3(float(i % 6) - 2.5, float(i / 6) - 1.5, 0.0) * 0.6
			mi.scale = Vector3.ONE * 0.5
			vp.add_child(mi)
		i += 1
	add_child(vp)
	_warm_vp = vp
	_warm_frames = 0


## Menue-Musik vorbereiten: .osz im Hintergrund parsen (WorkerThreadPool), damit
## der erste Menue-Frame nicht auf Entpacken + Parsen wartet; _process startet
## die Musik, sobald das Fertige bereitliegt.
func _begin_menu_music() -> void:
	var last := GameSession.load_last_played()
	if last.is_empty():
		return
	_music_wait = str(last.osz_path)
	_music_wait_t = Time.get_ticks_usec()
	OszImporter.prepare(_music_wait, "", str(last.get("bg_file", "")), "")


## Leise Hintergrundmusik: zuletzt gespielter Song ab der Preview-Stelle,
## mit sanftem Fade-in, endlos geloopt. Kein letzter Song -> Stille.
func _start_menu_music() -> void:
	var last := GameSession.load_last_played()
	if last.is_empty():
		return
	var imp := OszImporter.import(str(last.osz_path))
	if not imp.ok or imp.difficulties.is_empty():
		return
	var idx := clampi(int(last.difficulty_index), 0, imp.difficulties.size() - 1)
	var bm: Beatmap = imp.difficulties[idx].beatmap
	var stream := OszImporter.load_audio_stream(str(last.osz_path), bm)
	if stream == null:
		return
	var from_sec := maxf(float(bm.general.get("PreviewTime", -1.0)), 0.0) / 1000.0
	_music = AudioStreamPlayer.new()
	_music.stream = stream
	_music.bus = "Music"
	_music.volume_db = -80.0
	add_child(_music)
	_music.finished.connect(func():
		if is_instance_valid(_music):
			_music.volume_db = -80.0
			_music.play(from_sec)
			_fade_music_in())
	_music.play(from_sec)
	var cover := _load_cover(str(last.osz_path), bm)
	if not bm.timing_points.is_empty():
		_beat_clock = BeatClock.new()
		_beat_clock.setup(bm.timing_points)
	_build_now_playing(bm, cover)
	_fade_music_in()


## Klickfrei: 250 ms Fade-in beim Start/Loop.
func _fade_music_in() -> void:
	var tw := create_tween()
	tw.tween_property(_music, "volume_db", MUSIC_DB, 0.25)


## Klickfrei: 120 ms Fade-out vor Szenenwechsel/Beenden.
func _fade_music_out() -> void:
	if _music != null and is_instance_valid(_music) and _music.playing:
		var tw := create_tween()
		tw.tween_property(_music, "volume_db", -80.0, 0.12)


## Geblurrtes Hintergrundbild der zuletzt gespielten Map. false wenn keins da.
func _build_blur_bg() -> bool:
	var last := GameSession.load_last_played()
	if last.is_empty():
		return false
	# Schnellpfad: Hintergrund-Dateiname liegt im last_played-Cache — kein Parse.
	var bg_file := str(last.get("bg_file", ""))
	if bg_file != "":
		var fast_tex := OszImporter.load_image_texture(str(last.osz_path), bg_file)
		if fast_tex != null:
			_add_blur_layers(fast_tex)
			return true
	var imp := OszImporter.import(last.osz_path)
	if not imp.ok or imp.difficulties.is_empty():
		return false
	var idx := clampi(int(last.difficulty_index), 0, imp.difficulties.size() - 1)
	var tex := OszImporter.load_background_texture(str(last.osz_path), imp.difficulties[idx].beatmap)
	if tex == null:
		return false
	_add_blur_layers(tex)
	return true


## Senkrechte Lage des Stapels (statisch, getestet): {logo_scale, logo_y, sub_y,
## buttons_y, buttons_h, top, bottom}. Die Wortmarke folgt der Breite der Navigation.
static func menu_stack(view_h: float, buttons_h: float) -> Dictionary:
	var sc := COL_W / LOGO_SIZE.x
	var total := LOGO_SIZE.y * sc + MENU_SUB_GAP + MENU_SUB_H + MENU_BTN_GAP + buttons_h
	var top := maxf(roundf((view_h - total) * 0.5), 0.0)
	var logo_y := top
	var sub_y := logo_y + LOGO_SIZE.y * sc + MENU_SUB_GAP
	var btn_y := sub_y + MENU_SUB_H + MENU_BTN_GAP
	return {"logo_scale": sc, "logo_y": logo_y, "sub_y": sub_y, "buttons_y": btn_y,
		"buttons_h": buttons_h, "top": top, "bottom": view_h - (btn_y + buttons_h)}


func _load_cover(osz_path: String, bm: Beatmap) -> Texture2D:
	return OszImporter.load_background_texture(osz_path, bm)


var _btn_daily: Button
var _daily_busy := false
const DAILY_TIMEOUT_S := 8.0


## Ergebnis des letzten Trace-Laufs der Tages-Map uebernehmen (ScoreStore.last_submit).
func _daily_adopt_result(state: Dictionary) -> void:
	var today := TraceDaily.today_key()
	if not TraceDaily.has_attempt(state, today):
		return
	var e: Dictionary = state.days[today]
	var ls := ScoreStore.last_submit
	if ls.is_empty() or str(ls.get("mode", "")) != ScoreStore.mode_name("trace") or str(e.get("osz", "")) == "":
		return
	if str(ls.get("key", "")) == ScoreStore._key(str(e.osz), str(e.get("version", ""))):
		if TraceDaily.set_score(state, today, int(ls.get("score", 0))):
			TraceDaily.save_state(state)


func _daily_start() -> void:
	if _daily_busy:
		return
	_daily_busy = true
	_daily_status(tr("Finding today's map …"), true)
	var state := TraceDaily.load_state()
	var today := TraceDaily.today_key()
	# Schon gespielt: dieselbe Map nochmal (zaehlt nicht), ohne neue Suche.
	if TraceDaily.has_attempt(state, today):
		var e: Dictionary = state.days[today]
		if FileAccess.file_exists(str(e.get("osz", ""))):
			_daily_launch(str(e.osz), -1, str(e.get("version", "")), state, today, "")
			return
	var lib := MapLibrary.new()
	lib.scan()
	var mirror := get_node_or_null("/root/Mirror") as BeatmapMirror
	var items: Array = []
	if mirror != null:
		items = await _daily_online_items(mirror)
	var pick := {}
	if not items.is_empty():
		pick = TraceDaily.pick(today, TraceDaily.online_pool(items))
	var ms: MapSet = null
	if not pick.is_empty():
		ms = _daily_find_set(lib, int(pick.set_id))
		if ms == null and mirror != null:
			ms = await _daily_download(mirror, int(pick.set_id))
	if ms == null:
		# Offline (oder Download fehlgeschlagen): nur lokale Maps.
		var lp := TraceDaily.pick(today, TraceDaily.local_pool(lib.mapsets))
		for cand in lib.mapsets:
			if not lp.is_empty() and cand.osz_path == lp.osz_path:
				ms = cand
	var idx := TraceDaily.pick_diff(ms) if ms != null else -1
	if ms == null or idx < 0:
		_daily_busy = false
		_daily_status(tr("No 4K map found"), false)
		return
	_daily_launch(ms.osz_path, idx, ms.version_name_at(idx), state, today, ms.osu_filename_at(idx), ms.stars_at(idx))


func _daily_launch(osz: String, idx: int, version: String, state: Dictionary, today: String,
		osu_file: String, stars: float = -1.0) -> void:
	if idx < 0:
		# Wiederholung: Index ueber die Bibliothek aufloesen.
		var lib := MapLibrary.new()
		lib.scan()
		for ms in lib.mapsets:
			if ms.osz_path == osz:
				for i in ms.difficulty_count():
					if ms.version_name_at(i) == version:
						idx = i
						osu_file = ms.osu_filename_at(i)
						stars = ms.stars_at(i)
	if idx < 0:
		_daily_busy = false
		_refresh_daily()
		if is_instance_valid(_btn_daily):
			_btn_daily.disabled = false
		return
	if TraceDaily.start_attempt(state, today, osz.get_file()):
		var e: Dictionary = state.days[today]
		e["osz"] = osz
		e["version"] = version
		TraceDaily.save_state(state)
	GameSession.mods = {}
	GameSession.is_replay = false
	GameSession.replay_events = []
	GameSession.replay_mode = "mania"
	GameSession.set_selection(osz, idx, version, osu_file, stars)
	_fade_music_out()
	SceneFader.go(ScoreStore.mode_scene("trace"))


func _daily_find_set(lib: MapLibrary, set_id: int) -> MapSet:
	var pre := "%012d" % set_id
	for ms in lib.mapsets:
		if TraceDaily._set_key(str(ms.osz_path).get_file()).begins_with(pre) and TraceDaily.pick_diff(ms) >= 0:
			return ms
	return null


## Erste Seite Ranked-4K (beliebteste) vom Map-Browser-Mirror; [] bei Fehler/Zeitueberschreitung.
func _daily_online_items(mirror: BeatmapMirror) -> Array:
	var box := { "items": [], "done": false }
	var ok := func(results: Array, _raw: int, _off: int): box.items = results; box.done = true
	var bad := func(_msg: String): box.done = true
	mirror.search_done.connect(ok, CONNECT_ONE_SHOT)
	mirror.search_failed.connect(bad, CONNECT_ONE_SHOT)
	mirror.search("", 0, BeatmapMirror.Sort.PLAYS, BeatmapMirror.STATUS_RANKED)
	var t0 := Time.get_ticks_msec()
	while not box.done and Time.get_ticks_msec() - t0 < int(DAILY_TIMEOUT_S * 1000.0):
		await get_tree().process_frame
	if mirror.search_done.is_connected(ok):
		mirror.search_done.disconnect(ok)
	if mirror.search_failed.is_connected(bad):
		mirror.search_failed.disconnect(bad)
	return box.items


## Set ueber den vorhandenen Mirror-Download holen; null bei Fehler.
func _daily_download(mirror: BeatmapMirror, set_id: int) -> MapSet:
	var box := { "path": "", "done": false }
	var ok := func(id: int, path: String): if id == set_id: box.path = path; box.done = true
	var bad := func(id: int, _m: String): if id == set_id: box.done = true
	mirror.download_done.connect(ok)
	mirror.download_failed.connect(bad)
	mirror.download(set_id, MapLibrary.default_maps_dir())
	var t0 := Time.get_ticks_msec()
	while not box.done and Time.get_ticks_msec() - t0 < 120000:
		await get_tree().process_frame
	mirror.download_done.disconnect(ok)
	mirror.download_failed.disconnect(bad)
	if str(box.path) == "":
		return null
	var lib := MapLibrary.new()
	lib.scan()
	return _daily_find_set(lib, set_id)


## Modus-Kacheln des Hauptmenues (Reihenfolge = ScoreStore.MODES).
const MENU_MODES := ["mania", "trace"]


## "MULTIPLAYER" -> "Multiplayer" (nur erster Buchstabe gross).
static func _sentence(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1).to_lower()


# ---------------------------------------------------------------------------
# Tutorial-Tour: fuehrt LIVE durchs echte Menue (Pfeil blinkt, User klickt).
# ---------------------------------------------------------------------------

func _start_tour() -> void:
	_tour_steps = [
		{ "target": _profile_card, "click": "profile",
			"text": "Das ist DEIN PROFIL: Name, pp, Profilbild.\nKlick die Karte an — und danach wieder zu!" },
		{ "target": _btn_settings, "click": "settings",
			"text": "Hier stellst du Tasten, Scroll-Speed, Offset und FPS ein.\nKlick auf EINSTELLUNGEN — schau dich um und schließe wieder!" },
		{ "target": _btn_play, "click": "",
			"text": "SPIELEN oeffnet den Song-Browser.\nDort findest du auch den Online-Tab (Maps laden), ★-Filter und Collections." },
		{ "target": _btn_mp, "click": "",
			"text": "MULTIPLAYER: Raum erstellen, Code an Freunde schicken,\ndie Krone 👑 wählt die Map — mit Live-Scoreboard!" },
	]
	_tour_step = -1
	_tour_next()


func _tour_finish() -> void:
	if _tour_overlay != null:
		_tour_overlay.queue_free()
		_tour_overlay = null
	_tour_step = -1
	Sfx.ui_open()
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.5)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	var sb := UiTheme.glass_box(16, 0.9)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	var t := Label.new()
	t.text = "Menü-Tour fertig!"
	t.add_theme_font_size_override("font_size", 24)
	t.add_theme_color_override("font_color", COL_ACCENT)
	vb.add_child(t)
	var b := Label.new()
	b.text = "Jetzt die Übungs-Map: sie hält an und zeigt dir\nNoten, Holds und Doppelnoten direkt im Spiel."
	b.add_theme_font_size_override("font_size", 15)
	vb.add_child(b)
	var go := Button.new()
	go.text = UiTheme.sentence(tr("🚀 ÜBUNGS-MAP STARTEN").trim_prefix("🚀 "))
	go.custom_minimum_size = Vector2(0, 48)
	UiTheme.style_button(go, true)
	go.pressed.connect(_start_practice)
	vb.add_child(go)
	var guide := Button.new()
	guide.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	guide.text = tr("📖 Wissens-Guide lesen (pp, Sterne, Acc …)").trim_prefix("📖 ")
	guide.custom_minimum_size = Vector2(0, 42)
	UiTheme.style_button(guide)
	guide.pressed.connect(_leave.bind("res://scenes/tutorial.tscn"))
	vb.add_child(guide)
	var close := Button.new()
	close.text = "Schließen"
	close.custom_minimum_size = Vector2(0, 38)
	UiTheme.style_button(close)
	close.pressed.connect(func():
		Sfx.ui_close()
		overlay.queue_free())
	vb.add_child(close)


## Uebungs-Map (Set 844183) im Tutorial-Modus starten.
func _start_practice() -> void:
	var lib := MapLibrary.new()
	lib.scan()
	for ms in lib.mapsets:
		if not ms.osz_path.get_file().begins_with("844183"):
			continue
		for i in ms.difficulty_count():
			var m := ms.meta_at(i)
			if not MapSet.mode_shows(m, "mania@4"):  # Tutorial: nur 4K (Set hat auch 5K-7K)
				continue
			GameSession.tutorial = true
			GameSession.mods = { "NF": true }
			GameSession.is_replay = false
			GameSession.replay_events = []
			GameSession.set_selection(ms.osz_path, i, ms.version_name_at(i),
				str(m.get("osu_filename", "")), ms.stars_at(i))
			_leave("res://scenes/mania_3d.tscn")
			return


func _play() -> void:
	_fade_music_out()
	SceneFader.go("res://scenes/song_select.tscn")


const BROWSER_STATE := "user://browser_state.cfg"


## Modus-Einstieg: Modus in browser_state.cfg vormerken (song_select liest
## "browser"/"play_mode" beim Start), restliche Browser-Werte bleiben.
func _play_mode_entry(mode: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(BROWSER_STATE)
	cfg.set_value("browser", "play_mode", mode)
	cfg.save(BROWSER_STATE)
	_play()


## Kachel-Titel: Mania ohne Tastenzahl (die Kachel fuehrt zu 4K bis 7K).
func _mode_title(mode: String) -> String:
	return "Mania" if mode == ScoreStore.MODE_MANIA else ScoreStore.mode_label(mode)


func _mode_sub_text(mode: String) -> String:
	if mode == ScoreStore.MODE_TRACE:
		return tr("Den Takt zeichnen")
	return tr("Vier bis sieben Spuren, 2D oder 3D")


## "?" auf einer Kachel: Tutorial des Modus (nur wenn scenes/<modus>_tutorial.tscn existiert).
func _start_mode_tutorial(mode: String) -> void:
	var path := ScoreStore.mode_tutorial(mode)
	if path == "":
		return
	_fade_music_out()
	SceneFader.go(path)


func _capture() -> void:
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var img := get_viewport().get_texture().get_image()
	var path := "C:/Users/Gexanx/AppData/Local/Temp/claude/c--Users-Gexanx-Desktop-rhyg/b9d5e593-aabc-4b4b-a882-a5835e187db3/scratchpad/main_menu.png"
	for a in OS.get_cmdline_args():
		if a.begins_with("--shot-out="):
			path = a.trim_prefix("--shot-out=")
	img.save_png(path)
	print("SHOT gespeichert: " + path)
	get_tree().quit(0)


## Ruhiger Hinweis nach hartem Absturz: sicherer Grafikmodus wurde aktiviert.
func _show_gpu_notice() -> void:
	var l := Label.new()
	l.text = tr("Das Spiel wurde zuletzt unerwartet beendet. Sicherer Grafikmodus ist an (Einstellungen > Grafik).")
	l.anchor_left = 0.5
	l.anchor_right = 0.5
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.offset_left = -250
	l.offset_right = 250
	l.offset_top = 26
	l.offset_bottom = 70
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 14)
	l.add_theme_color_override("font_color", Color(0.78, 0.9, 1.0, 0.95))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	add_child(l)
	var tw := create_tween()
	tw.tween_interval(12.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.5)
	tw.tween_callback(l.queue_free)


# ---------------------------------------------------------------------------
# Ansicht. Alles in Entwurfs-Einheiten (1 Einheit = 1 px bei 1280x720); _u
# rechnet auf die Fenstergroesse um. Schrift und Symbole werden in der
# Zielgroesse gerastert (nie skaliert), jede Kante liegt auf ganzen Pixeln.
# Gemeinsame Aussenkanten fuer Kopfzeile, Menue und Modi.
const GRID_W := 1120.0
const COL_W := 320.0
const COL_GAP := 76.0
const TILE_GAP := 20.0
const TILE_W := (GRID_W - COL_W - COL_GAP - TILE_GAP) * 0.5
const PLAY_H := 56.0
const ROW_H := 42.0
const EDGE := 32.0
const SECTION_GAP := 14.0
const BLOCK_H := PLAY_H + 12.0 + 7.0 * ROW_H + SECTION_GAP
const TILE_H := 276.0
const TILE_RADIUS := 12.0
const MUTED := Color("#c4c2c9")

var _left := 0.0
var _u := 1.0
var _ui: Control
var _built_for := Vector2.ZERO
var _dirty := false
var _intro: Array = []
var _markers: Array[ColorRect] = []
var _logo_stage: LogoStage
var _daily_detail: Label
var _status_dot: Panel
var _upd_label: Label
var _upd_text := ""
var _np_bm: Beatmap
var _np_cover: Texture2D
var _modal := 0
var _head_font: Font
var _body_font: Font
static var _tex_cache := {}


## Die Szene laeuft in den dunkleren Titelbereich hinein.
const PREVIEW_H := TILE_H - 51.0


## Vorschau eines Modus in der Kachel: eine kleine Spielszene mit den echten
## Objekten und Farben des Modus (gefuellte Formen mit Verlauf, Schatten und Kontur,
## kein Linien-Piktogramm). Gezeichnet in Szenen-Einheiten (BASE_W breit), skaliert
## scharf mit u * zoom. Steht still; bei Hover/Fokus laeuft die Szene ruhig in
## einer Schleife.
class ModePreview extends Control:
	const INK := UiTheme.TEXT
	const AMBER := UiTheme.ACCENT
	const DARK := Color(0.043, 0.041, 0.038)
	const BASE_W := 232.0   ## Szenenbreite in Einheiten
	const BASE_H := 82.0    ## Hoehe, fuer die die Trace-Linie entworfen ist
	var mode := "mania"
	var u := 1.0
	var zoom := 1.0
	var hover := 0.0
	var want := 0.0
	var ph := 0.226
	static var _bloom: GradientTexture2D

	func _ready() -> void:
		clip_contents = true
		if _bloom == null:
			var falloff := Gradient.new()
			falloff.offsets = PackedFloat32Array([0.0, 0.21, 0.52, 1.0])
			falloff.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.72),
					Color(Color.WHITE, 0.21), Color(Color.WHITE, 0.0)])
			falloff.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
			_bloom = GradientTexture2D.new()
			_bloom.width = 256
			_bloom.height = 256
			_bloom.gradient = falloff
			_bloom.fill = GradientTexture2D.FILL_RADIAL
			_bloom.fill_from = Vector2(0.5, 0.5)
			_bloom.fill_to = Vector2(1.0, 0.5)
		set_process(false)

	func set_hover(on: bool) -> void:
		want = 1.0 if on else 0.0
		set_process(true)

	func _process(delta: float) -> void:
		hover = move_toward(hover, want, delta * 7.0)
		if want > 0.0:
			ph = fposmod(ph + delta * 0.42, 1.0)
		elif hover <= 0.0:
			set_process(false)
		queue_redraw()

	func _poly(pts: PackedVector2Array, fill: Color, line: Color, w: float) -> void:
		draw_colored_polygon(pts, fill)
		var c := pts.duplicate()
		c.append(pts[0])
		c.append(pts[1])
		draw_polyline(c, line, w, true)

	func _dot(p: Vector2, r: float, fill: Color, line: Color, w: float = 1.4) -> void:
		draw_circle(p, r + 1.6, Color(DARK, fill.a), true, -1.0, true)
		draw_circle(p, r, fill, true, -1.0, true)
		draw_arc(p, r - 0.4, 0.0, TAU, 40, line, w, true)

	## Viereck mit senkrechtem Verlauf (oben/unten).
	func _quad(tl: Vector2, tr: Vector2, br: Vector2, bl: Vector2, top: Color, bot: Color) -> void:
		draw_polygon(PackedVector2Array([tl, tr, br, bl]), PackedColorArray([top, top, bot, bot]))

	func _draw() -> void:
		var s := size
		var z := u * zoom
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(z, z))
		var w := s.x / z
		var h := s.y / z
		var dim := 0.92 + 0.08 * hover
		if mode == ScoreStore.MODE_TRACE:
			_trace(w, h, dim)
		else:
			_mania(w, h, dim)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Keine Texturen pro Bild. Himmel, Silhouetten und die Lichtquellen folgen
	# demselben Fluchtpunkt wie die Spielvorschau.
	func _sky(w: float, h: float, warm: bool) -> void:
		var night := Color("181528") if warm else Color("0d192e")
		var horizon := Color("b9623e") if warm else Color("276084")
		var source := Vector2(w * 0.5, 31.0) if warm else Vector2(w * 0.71, 34.0)
		var hy := 53.0 if warm else h * 0.70
		_quad(Vector2.ZERO, Vector2(w, 0), Vector2(w, hy), Vector2(0, hy), night, horizon)
		_quad(Vector2(0, hy), Vector2(w, hy), Vector2(w, h), Vector2(0, h), horizon, Color("101220"))
		var sun := Color("ffd699") if warm else Color("86e6ff")
		# Ein Streiflicht am Horizont hebt den Fluchtpunkt vom Nachthimmel ab.
		draw_texture_rect(_bloom, Rect2(0.0, hy - 16.0, w, 32.0), false,
				Color(sun, 0.29 if warm else 0.13))
		for i in 58:
			var star := Vector2(fposmod(59.3 * i + sin(i) * 23.2, w), fposmod(37.72 * i, hy))
			draw_circle(star, 0.32 + (i % 5) * 0.094, Color(INK, 0.28 + 0.08 * (i % 7)), true, -1.0, true)
		draw_texture_rect(_bloom, Rect2(source - Vector2.ONE * 68.0, Vector2.ONE * 136.0), false,
				Color(sun, 0.66 + hover * 0.13))
		if warm:
			draw_texture_rect(_bloom, Rect2(source - Vector2.ONE * 35.0, Vector2.ONE * 70.0), false,
					Color("fff1c0", 0.54 + 0.14 * hover))
			draw_circle(source, 18.0, Color("fff3cf"), true, -1.0, true)
			draw_circle(source, 16.8, Color("29202d"), true, -1.0, true)
			draw_texture_rect(_bloom, Rect2(source + Vector2(6.7, -21.0), Vector2.ONE * 12.0), false, Color("ffedb9", 0.83))
			draw_arc(source, 22.0, -PI * 0.94, -PI * 0.06, 64, Color(sun, 0.48), 0.6, true)
			for i in 16:
				var p := Vector2(fposmod(23.74 * i, w), 34.0 + fposmod(i * 7.24, 21.0))
				if p.x + 9.0 + i < source.x - 19.0 or p.x > source.x + 19.0:
					draw_line(p, p + Vector2(9 + i, 0), Color(sun, 0.26), 0.5, true)
		else:
			draw_circle(source, 16.0, Color("b8f5ff"), true, -1.0, true)
			draw_circle(source + Vector2(-4, -4), 16.0, Color("366584"), true, -1.0, true)
			for i in 3:
				draw_arc(source, 22.0 + 8.0 * i, -0.5 + i * 0.35, 3.7, 64, Color(sun, 0.25 - i * 0.06), 0.6, true)
		for layer in 3:
			var ridge := PackedVector2Array()
			for i in 81:
				var u0 := float(i) / 80.0
				var rough := sin(u0 * 24.0 + layer * 3.7) * 4.5 + sin(i * 0.87 + layer) * 2.2 + sin(i * 9.0)
				var height := (18.0 + rough) * absf(2.0 * u0 - 1.0)
				ridge.append(Vector2(u0 * w, hy + 4.0 + layer * 9.0 - height * (1.0 if warm else 1.75)))
			var mountain := ridge.duplicate()
			mountain.append(Vector2(w, h))
			mountain.append(Vector2(0.0, h))
			draw_colored_polygon(mountain, night.lerp(horizon, 0.46 - 0.21 * layer))
			draw_polyline(ridge, Color(sun, 0.18), 0.6, true)

	func _disc(point: Vector2, radius: float, tint: Color, amount: float, pad: bool) -> void:
		var ellipse := PackedVector2Array()
		for i in 33:
			var ang := TAU * float(i) / 32.0
			ellipse.append(point + Vector2(cos(ang), sin(ang) * 0.44) * radius)
		var poly := ellipse.slice(0, 32)
		draw_colored_polygon(poly, Color(Color("201c28") if pad else tint.darkened(0.34), amount))
		draw_polyline(ellipse, Color(tint, amount * 0.18), radius * 0.50, true)
		draw_polyline(ellipse, Color(tint, amount), radius * 0.17, true)
		draw_polyline(ellipse.slice(17, 26), Color(INK, amount), 0.65, true)

	func _mania(w: float, h: float, a: float) -> void:
		_sky(w, h, true)
		var cx := w * 0.5
		var y0 := 56.0
		var ly := h - 30.0
		var at := func(l: float, y: float) -> Vector2:
			return Vector2(cx + (l - 2.0) * lerpf(6.5, 47.0, (y - y0) / (h - y0)), y)
		# Leuchtende Boegen wie in der Eclipse-Welt.
		for side in [-1.0, 1.0]:
			for i in 6:
				var k: float = pow(1.47, i) * 0.16
				var rib := PackedVector2Array()
				for j in 17:
					var f := float(j) / 16.0
					var dx: float = 14.5 + k * (85.0 + 18.0 * sin(f * PI) - 13.0 * f)
					rib.append(Vector2(cx + side * dx, y0 + k * (94.0 - f * 116.0)))
				var foot := rib[0]
				var seam: Vector2 = at.call(0.0 if side < 0 else 4.0, foot.y)
				draw_line(foot, seam, Color("59404a"), 4.0 * k, true)
				draw_line(foot, seam, Color("f0ae65"), 0.85 * k, true)
				draw_polyline(rib, Color("392839"), 7.0 * k, true)
				draw_polyline(rib, Color("ffac56"), 2.4 * k, true)
				draw_polyline(rib, Color("fff0cb"), 1.0 * k, true)
				var tip := rib[16]
				draw_line(tip - Vector2(2.4, 1.3) * k * Vector2(1, -side),
						tip + Vector2(2.4, 1.3) * k * Vector2(1, -side), Color("fff0cb"), 1.6 * k, true)
				draw_texture_rect(_bloom, Rect2(tip - Vector2.ONE * 9.0 * k, Vector2.ONE * 18.0 * k),
						false, Color(AMBER, 0.47))
		_quad(at.call(0.0, y0), at.call(4.0, y0), at.call(4.0, h), at.call(0.0, h),
			Color("563233"), Color("110f1d"))
		for i in 5:
			var side: bool = i == 0 or i == 4
			if side:
				draw_line(at.call(i, y0), at.call(i, h), Color(AMBER, 0.26), 5.2, true)
			draw_line(at.call(i, y0), at.call(i, h), Color(INK, 0.9 if side else 0.16), 1.0, true)
		var notes := [[0, 0.02], [2, 0.14], [1, 0.27], [3, 0.40], [1, 0.54], [0, 0.67], [2, 0.80], [3, 0.92]]
		var press := [0.0, 0.0, 0.0, 0.0]
		for i in notes.size():
			var n: Array = notes[i]
			var t := fposmod(float(n[1]) + ph, 1.0)
			var y := lerpf(y0, ly, t * t)
			var lane := int(n[0])
			var pos: Vector2 = at.call(lane + 0.5, y)
			var amount := smoothstep(0.0, 0.22, t) * a
			var rad := lerpf(2.0, 12.0, t * t)
			var hold := i == 4 or i == 1
			var color: Color = AMBER if hold else INK
			press[lane] = maxf(press[lane], smoothstep(0.90, 1.0, t))
			if t < 0.018:
				continue
			if hold:
				var tail: Vector2 = at.call(lane + 0.5, maxf(y0, y - rad * 3.0))
				var r := Vector2.RIGHT * rad * 0.6
				_quad(tail - r * 0.6, tail + r * 0.6, pos + r, pos - r, Color(color, 0.44 * amount), Color(color, amount))
				for side in [-1, 1]:
					draw_line(tail + r * 0.6 * side, pos + r * side, Color(INK, 0.76 * amount), 0.9, true)
			_disc(pos, rad, color, amount, false)
		for i in 4:
			var pos: Vector2 = at.call(i + 0.5, ly)
			# Kurzer Lichtsaum an der aktiven Spur beim Abspielen der Vorschau.
			var glow: float = hover * press[i]
			if glow > 0.01:
				draw_texture_rect(_bloom, Rect2(pos - Vector2(22, 28), Vector2(44, 44)), false, Color(AMBER, glow * 0.76))
			_disc(pos + Vector2(0, 2.2), 13.7, AMBER, 0.5, true)
			_disc(pos, 13.2, INK.lerp(AMBER, press[i]), 0.95, true)

	# Trace: farbiges Band je Richtung, Richtungspfeile ueber den Abschnitten, Kopf
	# mit Bernstein-Spur.
	func _trace(w: float, h: float, a: float) -> void:
		var cx := w * 0.5
		var oy := (h - BASE_H) * 0.5
		_sky(w, h, false)
		# Tiefenlinien wie Lichtspuren ueber dem Tal.
		for j in 9:
			var arc := PackedVector2Array()
			for i in 51:
				var x := w * i / 50.0
				arc.append(Vector2(x, h * 0.77 + 3.6 * j + sin(i * 0.142 + j * 0.28) * 13.0))
			draw_polyline(arc, Color(0.39, 0.88, 1.0, 0.22 - j * 0.018), 0.65, true)
		var seg_col := [Color(0.96, 0.76, 0.36), Color(0.36, 0.80, 0.95), Color(0.56, 0.93, 0.70), Color(0.95, 0.44, 0.80)]
		var seg_dir := [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]
		var n := 112
		var pts := PackedVector2Array()
		for i in n + 1:
			var f := float(i) / float(n)
			pts.append(Vector2(cx - 125.0 + 250.0 * f, oy + 43.0 + 25.0 * sin(f * 8.0 + 2.8) - 7.0 * sin(f * 13.0)))
		# Die gesamte Route bleibt beim Abfahren lesbar.
		draw_polyline(pts, Color(0.03, 0.06, 0.13, 0.32), 14.5, true)
		var g := (0.09 + 0.81 * ph) * float(n)
		var hi := clampi(int(g), 1, n - 2)
		var head := pts[hi].lerp(pts[hi + 1], clampf(g - float(hi), 0.0, 1.0))
		var parts := []
		for s4 in 4:
			var i0 := maxi(s4 * n / 4, hi + 1)
			var i1 := (s4 + 1) * n / 4
			if i1 - i0 < 1:
				parts.append(PackedVector2Array())
				continue
			var part := pts.slice(i0, i1 + 1)
			if i0 == hi + 1:
				part.insert(0, head)
			parts.append(part)
		for part: PackedVector2Array in parts:
			if part.size() > 1:
				draw_polyline(part, Color(DARK, 0.95), 9.4, true)
		for s4 in 4:
			var part: PackedVector2Array = parts[s4]
			if part.size() < 2:
				continue
			var c: Color = seg_col[s4]
			draw_polyline(part, Color(c, a * 0.12), 17.0, true)
			draw_polyline(part, Color(c, a * 0.18), 10.0, true)
			draw_polyline(part, Color(c.darkened(0.30), a), 6.4, true)
			draw_polyline(part, Color(c, a), 4.0, true)
			draw_polyline(part, Color(c.lightened(0.45), 0.55 * a), 1.2, true)
		# Abschnittsgrenzen: Querstrich, darueber der Richtungspfeil.
		for s4 in range(1, 4):
			var i := s4 * n / 4
			if i <= hi + 3:
				continue
			var c: Color = seg_col[s4]
			var q := pts[i]
			var tan := (pts[i + 1] - pts[i - 1]).normalized()
			var nrm := Vector2(-tan.y, tan.x)
			draw_line(q - nrm * 7.5, q + nrm * 7.5, Color(DARK, 0.9), 4.0, true)
			draw_line(q - nrm * 7.0, q + nrm * 7.0, Color(c.lightened(0.35), a), 1.8, true)
			var ap := q + Vector2(0.0, -19.0 if q.y > oy + 34.0 else 19.0)
			var d: Vector2 = seg_dir[s4]
			var sd := Vector2(-d.y, d.x)
			var arrow := PackedVector2Array([ap + d * 7.5, ap - d * 5.5 + sd * 6.6, ap - d * 2.0, ap - d * 5.5 - sd * 6.6])
			var out := PackedVector2Array()
			for v in arrow:
				out.append(ap + (v - ap) * 1.28)
			draw_colored_polygon(out, Color(DARK, 0.95))
			_poly(arrow, Color(c.darkened(0.05), a), Color(c.lightened(0.45), a), 1.0)
		# Gespielter Weg und Kopf.
		var done := pts.slice(0, hi + 1)
		done.append(head)
		draw_polyline(done, Color(DARK, 0.9), 4.6, true)
		draw_polyline(done, Color(AMBER, 0.9 * a), 2.2, true)
		draw_texture_rect(_bloom, Rect2(head - Vector2.ONE * 24.0, Vector2.ONE * 48.0), false,
				Color(AMBER, 0.67))
		draw_circle(head, 9.6, Color(INK, 0.12), true, -1.0, true)
		draw_arc(head, 9.6, 0.0, TAU, 40, Color(INK, 0.38 * a), 1.0, true)
		_dot(head, 4.4, Color(1, 1, 1, 1), Color(1, 1, 1, 0.0))


## Kleine Taktanzeige nur beim laufenden Titel. Das Menue selbst steht still.
class MusicMeter extends Control:
	const EDGES := [40.0, 130.0, 360.0, 1100.0, 3200.0, 9000.0]
	var levels := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
	var elapsed := 0.0

	func advance(delta: float, beat: float) -> void:
		elapsed += delta
		if elapsed < 1.0 / 30.0:
			return
		for i in levels.size():
			var energy := SyncClock.band_energy(EDGES[i], EDGES[i + 1])
			var target := clampf(energy * 1.28 + beat * (0.32 - 0.05 * i), 0.0, 1.0)
			levels[i] = maxf(target, levels[i] - elapsed * 2.8)
		elapsed = 0.0
		queue_redraw()

	func _draw() -> void:
		var stroke := maxf(1.0, roundf(size.x / 9.0))
		for i in levels.size():
			var x := roundf((size.x - stroke) * i * 0.25)
			var ht := roundf(size.y * (0.18 + 0.82 * levels[i]))
			draw_rect(Rect2(x, roundf((size.y - ht) * 0.5), stroke, ht), UiTheme.ACCENT)


## Logo-Buehne: Wortmarke als Textur, der Bernstein-Punkt der Spur-Marke atmet
## im Takt (kleiner Radius-Puls, kein Blitz).
class LogoStage extends Control:
	var tex: Texture2D
	var dot := Vector2.ZERO
	var dot_r := 0.0
	var env := 0.0

	func set_env(v: float) -> void:
		if absf(v - env) > 0.004:
			env = v
			queue_redraw()

	func _draw() -> void:
		if tex != null:
			draw_texture(tex, Vector2.ZERO)
		if env > 0.01 and dot_r > 0.0:
			var a := UiTheme.ACCENT
			draw_circle(dot, dot_r * (1.0 + 0.16 * env), a, true, -1.0, true)


func _ready() -> void:
	var t_ready := Time.get_ticks_usec()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Hintergrund: geblurrtes Cover der zuletzt gespielten Map. Noch nie
	# gespielt: ruhiger Shader-Hintergrund in Graphit/Bernstein.
	if not _build_blur_bg():
		var bg := ColorRect.new()
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/menu_bg.gdshader")
		mat.set_shader_parameter("base_color", Vector3(0.42, 0.29, 0.12))
		bg.material = mat
		_bg_mat = mat
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)

	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_rebuild_ui()
	resized.connect(func(): _dirty = true)
	Updater.state_changed.connect(func(text, _ratio):
		_upd_text = str(text)
		if is_instance_valid(_upd_label):
			_upd_label.text = _upd_text)
	if DisplayServer.get_name() != "headless":
		_begin_menu_music()
		_begin_shader_warmup()
	_play_intro()

	if GpuGuard.take_notice():
		_show_gpu_notice()
	# Absturzbericht nach hartem Ende (CrashGuard): Kopieren / Ordner oeffnen.
	CrashNotice.show_if_pending(self)
	GameSession.perf_since("Hauptmenue: _ready gesamt", t_ready)

	var args := OS.get_cmdline_args()
	if DisplayServer.get_name() == "headless":
		print("=== MainMenu Headless OK (pp=%.1f, plays=%d) ===" % [
			ScoreStore.profile_pp(), ScoreStore.total_plays()])
		get_tree().quit(0)
	elif args.has("--shot-menu"):
		# Harness: --shot-focus zeigt Tastatur-Fokus, --shot-tour die Menue-Tour.
		if args.has("--shot-focus") and _btn_mania != null:
			_btn_mania.grab_focus()
		if args.has("--shot-tour"):
			_start_tour.call_deferred()
		_capture()
	elif args.has("--shot-profile"):
		# Harness: Profil-Ansicht oeffnen und abfotografieren.
		add_child(ProfilePanel.new())
		_capture()
	elif args.has("--shot-settings"):
		add_child(SettingsPanel.new())
		_capture()
	elif args.has("--shot-login"):
		# Harness: Login-Dialog (Spielstart) erzwingen und abfotografieren.
		_open_login_dialog()
		_capture()
	elif GameSession.perf_enabled:
		# Lade-Messung: 1 s Menue zeigen, dann in den Song-Browser.
		await get_tree().create_timer(1.0).timeout
		GameSession.perf_request("Hauptmenue -> Song-Browser")
		_play()
	elif args.has("--autoplay"):
		# Test-Durchreiche in den Song-Browser.
		_play.call_deferred()
	elif LoginDialog.should_show(GameSession.online, args, false):
		# Nicht angemeldet: einmal pro Spielstart ruhig nach dem Login fragen.
		await get_tree().create_timer(0.6).timeout
		if is_inside_tree():
			_open_login_dialog()
	elif LoginDialog.should_resume_backfill(GameSession.online, args, false):
		# Angemeldet, Upload alter Scores steht noch aus (neue Merker-Version): nachholen.
		await get_tree().create_timer(2.0).timeout
		LoginDialog.after_login(GameSession.online, LoginDialog.scan_osz_files())


## Bass-Pegel und Beat-Puls; ruhig ohne Musik.
func _process(delta: float) -> void:
	_shader_warmup_step()
	if _dirty:
		_dirty = false
		if _view() != _built_for:
			_rebuild_ui()
	if _music_wait != "" and OszImporter.is_prepared(_music_wait):
		_music_wait = ""
		var t_music := Time.get_ticks_usec()
		_start_menu_music()
		GameSession.perf_since("Hauptmenue: Musik + Cover starten (Hauptthread)", t_music)
		GameSession.perf_since("Hauptmenue: Musik hoerbar (seit _ready)", _music_wait_t)
	var playing := _music != null and is_instance_valid(_music) and _music.playing
	var raw: float = SyncClock.band_energy(30.0, 120.0) if playing else 0.0
	_bass_avg = lerpf(_bass_avg, raw, clampf(delta * 1.5, 0.0, 1.0))
	_bass_smooth = lerpf(_bass_smooth, raw, clampf(delta * 8.0, 0.0, 1.0))
	var onset: float = raw - _bass_avg
	if onset > 0.08 and raw > 0.35:
		_kick = maxf(_kick, clampf(onset * 4.0, 0.0, 1.0))
	_kick = maxf(_kick - delta * 3.5, 0.0)
	var bass_lvl: float = clampf((_bass_smooth - 0.3) * 1.5, 0.0, 1.0) if playing else 0.0
	if is_instance_valid(_np_progress) and playing and _music.stream != null:
		var len_s: float = maxf(_music.stream.get_length(), 1.0)
		var frac: float = clampf(_music.get_playback_position() / len_s, 0.0, 1.0)
		_np_progress.size.x = roundf(_np_track.size.x * frac)
	if is_instance_valid(_np_title) and is_instance_valid(_np_clip):
		var over: float = _np_title.get_minimum_size().x - _np_clip.size.x
		if over > 1.0:
			_np_t += delta
			var travel: float = over / (32.0 * _u)
			var pause := 1.6
			var cyc: float = 2.0 * (travel + pause)
			var t: float = fposmod(_np_t, cyc)
			var k: float
			if t < pause:
				k = 0.0
			elif t < pause + travel:
				k = (t - pause) / travel
			elif t < 2.0 * pause + travel:
				k = 1.0
			else:
				k = 1.0 - (t - 2.0 * pause - travel) / travel
			_np_title.position.x = roundf(-over * k)
		else:
			_np_title.position.x = 0.0
	# Ein Puls fuer alles: exakt auf dem Beat (BeatClock). Ohne Taktdaten bleibt
	# der Bass-Onset als Ersatz.
	var pulse_k: float = _kick
	if _beat_clock != null and playing:
		# Position + Mix-Offset - Ausgabe-Latenz.
		var t_ms: float = _music.get_playback_position() * 1000.0 + AudioServer.get_time_since_last_mix() * 1000.0 - AudioServer.get_output_latency() * 1000.0
		_beat_clock.update(t_ms, delta)
		if _beat_clock.bpm > 0.0:
			pulse_k = _beat_clock.beat_env
	_pulse = pulse_k
	if is_instance_valid(_logo_stage):
		_logo_stage.set_env(_pulse)
	if is_instance_valid(_viz) and playing:
		_viz.advance(delta, _pulse)
	if _bg_mat != null:
		_bg_mat.set_shader_parameter("bass", bass_lvl)
		_bg_mat.set_shader_parameter("kick", _pulse)
	# Marke am aktiven Eintrag atmet im Takt (nur Deckkraft, nichts bewegt sich).
	for m in _markers:
		if m.visible:
			m.color.a = 0.82 + 0.18 * _pulse


func _add_blur_layers(tex: Texture2D) -> void:
	# Ein milder Weichzeichner erhaelt das Motiv, auch auf dunklen Covern.
	# Die Vignette ist rechts schwach, der Kontrast folgt dem Menue links.
	var bg := MapBackdrop.create(tex, 0.87, 19)
	bg.set_calm(0.0, 0.93, 0.24, 0.87, 19)
	add_child(bg)
	var ink := Color("#090a11")
	var side := _gradient(ink, [0.0, 0.24, 0.48, 0.85, 1.0], [0.89, 0.79, 0.22, 0.06, 0.16], false)
	add_child(side)
	var edge := _gradient(ink, [0.0, 0.10, 0.30, 0.60, 1.0], [0.80, 0.68, 0.06, 0.20, 0.84])
	add_child(edge)


## Einmal beim Aufbau erzeugen, die Textur skaliert mit ihrem Elternknoten.
func _gradient(ink: Color, stops: Array, alpha: Array, vertical := true) -> TextureRect:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array(stops)
	var colors := PackedColorArray()
	for a in alpha:
		colors.append(Color(ink, a))
	grad.colors = colors
	grad.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_to = Vector2.DOWN if vertical else Vector2.RIGHT
	tex.width = 2 if vertical else 512
	tex.height = 512 if vertical else 2
	var layer := TextureRect.new()
	layer.texture = tex
	layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	layer.stretch_mode = TextureRect.STRETCH_SCALE
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return layer


# --- Masse -----------------------------------------------------------------

func _view() -> Vector2:
	return size if size.x > 0.0 and size.y > 0.0 else get_viewport_rect().size


## Entwurfs-Einheiten -> ganze Pixel.
func _px(v: float) -> float:
	return roundf(v * _u)


func _fs(v: float) -> int:
	return maxi(roundi(v * _u), 8)


## Rechteck in Entwurfs-Einheiten setzen; beide Kanten einzeln gerundet, damit
## Nachbarn ohne Luecke und ohne halbe Pixel aneinander liegen.
func _place(c: Control, x: float, y: float, w: float, h: float) -> void:
	var p := Vector2(roundf(x * _u), roundf(y * _u))
	c.position = p
	c.size = Vector2(roundf((x + w) * _u) - p.x, roundf((y + h) * _u) - p.y)


func _label(text: String, fs: float, col: Color, heading: bool = false) -> Label:
	var l := Label.new()
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.text = text
	l.add_theme_font_override("font", _head_font if heading else _body_font)
	l.add_theme_font_size_override("font_size", _fs(fs))
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _flat(bg: Color, radius: float = 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(roundi(radius * _u))
	sb.anti_aliasing = radius > 0.0
	return sb


func _outline(col: Color, radius: float, width: float = 2.0, expand: float = 0.0) -> StyleBoxFlat:
	var sb := _flat(Color(0, 0, 0, 0), radius)
	sb.draw_center = false
	sb.set_border_width_all(maxi(roundi(width * _u), 1))
	sb.border_color = col
	sb.set_expand_margin_all(_px(expand))
	return sb


## SVG in genau der Zielbreite rastern (1 Texel = 1 Pixel), einmal je Groesse.
static func _svg_tex(key: String, svg: String, scale: float) -> Texture2D:
	var k := "%s@%.4f" % [key, scale]
	if _tex_cache.has(k):
		return _tex_cache[k]
	# Beim Ziehen des Fensters nur die letzten Rastergroessen behalten.
	if _tex_cache.size() >= 48:
		_tex_cache.erase(_tex_cache.keys()[0])
	var tex: Texture2D = null
	var img := Image.new()
	if img.load_svg_from_string(svg, scale) == OK:
		tex = ImageTexture.create_from_image(img)
	_tex_cache[k] = tex
	return tex


# --- Aufbau ----------------------------------------------------------------

## Baut die ganze Bedien-Ebene neu (Start, Fenstergroesse, Sprachwechsel).
func _rebuild_ui() -> void:
	if _ui == null:
		return
	var keep_focus := ""
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if fo != null and _ui.is_ancestor_of(fo):
		keep_focus = str(fo.name)
	if _tour_overlay != null:
		_tour_overlay.queue_free()
		_tour_overlay = null
		_tour_step = -1
	for c in _ui.get_children():
		_ui.remove_child(c)
		c.queue_free()
	_markers.clear()
	_intro.clear()
	_np_bar = null
	_np_progress = null
	_np_track = null
	_np_title = null
	_np_clip = null
	_viz = null
	_btn_daily = null
	_daily_detail = null
	var v := _view()
	_built_for = v
	_u = clampf(minf(v.x / 1280.0, v.y / 720.0), 0.60, 4.0)
	if _head_font == null:
		_head_font = UiTheme.grade_font()
		_body_font = UiTheme.body_font()
	var d := v / _u
	var x0 := floorf((d.x - GRID_W) * 0.5)
	_left = x0
	var st := menu_stack(d.y, BLOCK_H)
	_build_logo(x0, st)
	_build_buttons(x0, float(st.buttons_y))
	_build_modes(x0 + COL_W + COL_GAP, float(st.buttons_y) + BLOCK_H - TILE_H)
	_build_profile_card()
	_build_footer(d)
	if _np_bm != null:
		_build_now_playing(_np_bm, _np_cover)
	if keep_focus != "":
		var n := _ui.find_child(keep_focus, true, false) as Control
		if n != null:
			n.grab_focus()


func _build_logo(x0: float, st: Dictionary) -> void:
	# Wortmarke in Zielgroesse gerastert. Die Spur-Marke sitzt buendig an der
	# linken Rasterkante (viewBox hat 4 Einheiten Rand).
	var sc: float = float(st.logo_scale)
	var w := LOGO_SIZE.x * sc
	var h := LOGO_SIZE.y * sc
	var stage := LogoStage.new()
	stage.name = "Logo"
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.tex = _svg_tex("logo", LOGO_SVG, _px(w) / LOGO_SIZE.x)
	_ui.add_child(stage)
	var inset := 4.0 / LOGO_VB_W * w
	_place(stage, x0 - inset, float(st.logo_y), w, h)
	if stage.tex != null:
		var ts := stage.tex.get_size()
		stage.dot = Vector2((107.95 + 4.0) / LOGO_VB_W * ts.x, (65.5 + 4.0) / 139.0 * ts.y)
		stage.dot_r = 13.0 / LOGO_VB_W * ts.x
	_logo_stage = stage
	_intro.append(stage)

	var sub := _label("オーメン・リズムの彼方へ", 13.0, MUTED)
	var jp_font := SystemFont.new()
	jp_font.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "MS Gothic", "Noto Sans CJK JP"])
	sub.add_theme_font_override("font", jp_font)
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ui.add_child(sub)
	var sw := ceilf(sub.get_minimum_size().x / _u)
	_place(sub, x0, float(st.sub_y), sw, MENU_SUB_H)
	_intro.append(sub)


const MENU_SUB_H := 20.0
const MENU_SUB_GAP := 10.0
const MENU_BTN_GAP := 26.0


## Cover, Titel und Interpret sind getrennt. Nur lange Titel laufen durch.
func _build_now_playing(bm: Beatmap, cover: Texture2D) -> void:
	var first := _np_bm == null
	_np_bm = bm
	_np_cover = cover
	if is_instance_valid(_np_bar):
		_np_bar.queue_free()
	var d := _view() / _u
	var w := 350.0
	var bar := Control.new()
	bar.name = "NowPlaying"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(bar)
	_place(bar, d.x - _left - w, 22.0, w, 58.0)
	_np_bar = bar

	var thumb := TextureRect.new()
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.texture = cover
	thumb.clip_contents = true
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := Panel.new()
	art.add_theme_stylebox_override("panel", _flat(Color.WHITE, 6.0))
	art.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(art)
	_place(art, 0.0, 0.0, 50.0, 50.0)
	art.add_child(thumb)
	thumb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var start := 64.0 if cover != null else 0.0
	art.visible = cover != null
	_viz = MusicMeter.new()
	_viz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_viz)
	_place(_viz, start, 0, 18.0, 14.0)

	var cap := _label(tr("JETZT LÄUFT"), 11.0, COL_ACCENT, true)
	bar.add_child(cap)
	_place(cap, start + 24.0, 0, w - start - 24.0, 14.0)
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var clip := Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(clip)
	_place(clip, start, 15.0, w - start, 22.0)
	# Lauftext statt Ellipse: Label wird in _process im Clip verschoben.
	var title_size := 17
	while title_size > 15 and _head_font.get_string_size(bm.title(), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(title_size)).x > clip.size.x:
		title_size -= 1
	var title := _label(bm.title(), title_size, Color("#fff9f3"), true)
	clip.add_child(title)
	title.position = Vector2(0, _px((17 - title_size) * 0.5))
	_np_title = title
	_np_clip = clip
	_np_t = 0.0
	var artist := _label(bm.artist(), 13.0, Color("#dad8df"))
	artist.clip_text = true
	artist.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bar.add_child(artist)
	_place(artist, start, 34.0, w - start, 18.0)

	_np_track = Control.new()
	_np_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_np_track)
	_place(_np_track, 0.0, 59.0, w, 2.0)
	var back := ColorRect.new()
	back.color = UiTheme.LINE
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_np_track.add_child(back)
	_np_progress = ColorRect.new()
	_np_progress.color = COL_ACCENT
	_np_progress.size = Vector2(0, _np_track.size.y)
	_np_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_np_track.add_child(_np_progress)

	if first:
		bar.modulate.a = 0.0
		create_tween().tween_property(bar, "modulate:a", 1.0, 0.5).set_delay(0.2)


## Gestaffeltes Einblenden beim Start: jedes Teil kommt 10 Einheiten von unten
## und wird dabei sichtbar. Ruhig und kurz (unter 1 s insgesamt).
func _play_intro() -> void:
	var i := 0
	for c: Control in _intro:
		var to_y := c.position.y
		c.modulate.a = 0.0
		c.position.y = to_y + _px(10.0)
		var tw := c.create_tween().set_parallel(true)
		tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		var delay := 0.04 + 0.028 * i
		tw.tween_property(c, "modulate:a", 1.0, 0.36).set_delay(delay)
		tw.tween_property(c, "position:y", to_y, 0.42).set_delay(delay)
		i += 1


## Bedien-Ebene weich aus- und einblenden, solange ein Fenster (Einstellungen,
## Profil, Login) darueber liegt.
func _dim_ui(on: bool) -> void:
	_modal = maxi(_modal + (1 if on else -1), 0)
	if not is_inside_tree() or _ui == null:
		return
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_ui, "modulate:a", 0.0 if _modal > 0 else 1.0, 0.16 if _modal > 0 else 0.26)


func _open_modal(panel: Node) -> void:
	_dim_ui(true)
	panel.tree_exited.connect(_dim_ui.bind(false), CONNECT_ONE_SHOT)
	add_child(panel)


## Szene verlassen: Musik klickfrei aus, dann ueberblenden.
func _leave(path: String) -> void:
	_fade_music_out()
	SceneFader.go(path)


## Linke Spalte: Spielen (einzige Bernstein-Flaeche), darunter die Liste.
func _build_buttons(x0: float, y0: float) -> void:
	_btn_play = _menu_button("SPIELEN", true)
	_btn_play.name = "Play"
	_btn_play.pressed.connect(_play)
	_ui.add_child(_btn_play)
	_place(_btn_play, x0, y0, COL_W, PLAY_H)
	# Feiner Winkel rechts in der Flaeche: zeigt "weiter", in Schriftfarbe.
	var chev := Control.new()
	chev.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn_play.add_child(chev)
	_place(chev, COL_W - 20.0 - 9.0, (PLAY_H - 16.0) * 0.5, 9.0, 16.0)
	chev.draw.connect(func():
		var s := chev.size
		chev.draw_polyline(PackedVector2Array([Vector2(0.5, 0.5), Vector2(s.x - 0.5, s.y * 0.5), Vector2(0.5, s.y - 0.5)]),
			UiTheme.ON_ACCENT, maxf(2.0 * _u, 1.5), true))
	_intro.append(_btn_play)
	var y := y0 + PLAY_H + 12.0

	y = _build_campaign_row(x0, y)

	_btn_mp = _menu_button("MULTIPLAYER", false)
	_btn_mp.pressed.connect(_leave.bind("res://scenes/mp_lobby.tscn"))
	y = _add_row(_btn_mp, x0, y)

	y = _build_daily_row(x0, y)

	# Marathon: oeffnet den Song-Browser (Mania) mit der Marathon-Auswahl.
	var mara := _menu_button("MARATHON", false)
	mara.pressed.connect(func():
		GameSession.set_meta(&"open_marathon", true)
		_play_mode_entry("mania"))
	y = _add_row(mara, x0, y)

	# Ein Trenner zwischen Spielen und den allgemeinen Aktionen.
	var divider := ColorRect.new()
	divider.color = Color(UiTheme.TEXT, 0.13)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(divider)
	_place(divider, x0 + 14.0, y + SECTION_GAP * 0.5, COL_W - 28.0, 1)
	_intro.append(divider)
	y += SECTION_GAP
	var tut := _menu_button("TUTORIAL", false)
	tut.pressed.connect(_start_tour)
	y = _add_row(tut, x0, y)

	_btn_settings = _menu_button("EINSTELLUNGEN", false)
	_btn_settings.pressed.connect(_open_settings)
	y = _add_row(_btn_settings, x0, y)

	var quit := _menu_button("BEENDEN", false)
	quit.add_theme_color_override("font_color", MUTED)
	quit.pressed.connect(func(): _fade_music_out(); get_tree().quit())
	_add_row(quit, x0, y)


## Links markiert ein schmaler Strich die aktuelle Zeile bei Maus und Tastatur.
func _add_row(b: Button, x0: float, y: float) -> float:
	b.name = "Row" + str(b.get_meta("key", "")).capitalize().replace(" ", "")
	_ui.add_child(b)
	_place(b, x0, y, COL_W, ROW_H)
	var mark := ColorRect.new()
	mark.color = COL_ACCENT
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.visible = false
	b.add_child(mark)
	mark.position = Vector2(0, _px(9.0))
	mark.size = Vector2(_px(3.0), b.size.y - 2.0 * _px(9.0))
	_markers.append(mark)
	var upd := func(): mark.visible = b.is_hovered() or b.has_focus()
	b.mouse_entered.connect(upd)
	b.mouse_exited.connect(upd)
	b.focus_entered.connect(upd)
	b.focus_exited.connect(upd)
	_intro.append(b)
	return y + ROW_H


## --- Kampagne: Weg durch die Welten, feste Maps fuer alle (Campaign) ---
func _build_campaign_row(x0: float, y: float) -> float:
	var b := _menu_button("KAMPAGNE", false)
	b.pressed.connect(_leave.bind(Campaign.SCENE))
	var ny := _add_row(b, x0, y)
	b.name = "RowCampaign"
	var data := Campaign.load_data()
	var det := _label(tr("%d / %d Sterne") % [Campaign.total_stars_all(data, Campaign.load_state()),
		Campaign.max_stars_all(data)], 13.0, MUTED)
	det.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	det.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	det.clip_text = true
	b.add_child(det)
	_place(det, 149.0, 0.0, COL_W - 149.0 - 16.0, ROW_H)
	return ny


## --- Daily Trace: eine Map pro Tag fuer alle, Serie, Tages-Bild (TraceDaily) ---
func _build_daily_row(x0: float, y: float) -> float:
	var state := TraceDaily.load_state()
	_daily_adopt_result(state)
	_btn_daily = _menu_button("DAILY TRACE", false)
	_btn_daily.pressed.connect(_daily_start)
	var ny := _add_row(_btn_daily, x0, y)
	_btn_daily.name = "RowDaily"
	# Serie und Tages-Score ruhig rechts in der Zeile.
	_daily_detail = _label("", 13.0, MUTED)
	_daily_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_daily_detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_daily_detail.clip_text = true
	_daily_detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_btn_daily.add_child(_daily_detail)
	_place(_daily_detail, 149.0, 0.0, COL_W - 149.0 - 16.0, ROW_H)
	if _daily_busy:
		_daily_status(tr("Finding today's map …"), true)
	else:
		_refresh_daily(state)
	return ny


func _refresh_daily(state: Dictionary = {}) -> void:
	if not is_instance_valid(_btn_daily):
		return
	if state.is_empty():
		state = TraceDaily.load_state()
	var today := TraceDaily.today_key()
	var n := TraceDaily.streak(state, today)
	var done := TraceDaily.has_attempt(state, today)
	_btn_daily.text = tr("DAILY TRACE").capitalize()
	var parts := PackedStringArray()
	if done:
		var sc := int((state.days[today] as Dictionary).get("score", -1))
		parts.append((tr("Score %s") % UiTheme.fmt_score(sc)) if sc >= 0 else tr("played today"))
	if n > 0:
		parts.append(tr("Streak %d") % n)
	_btn_daily.tooltip_text = tr("Streak: %d days") % n if n > 0 else tr("Same map for everyone, every day. One try counts.")
	if is_instance_valid(_daily_detail):
		_daily_detail.text = "  ·  ".join(parts)
		_daily_detail.visible = true


## Zustandstext in der Daily-Zeile (Suche laeuft, nichts gefunden).
func _daily_status(text: String, busy: bool) -> void:
	if not is_instance_valid(_btn_daily):
		return
	_btn_daily.disabled = busy
	_btn_daily.text = text
	if is_instance_valid(_daily_detail):
		_daily_detail.visible = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _ui != null:
		_built_for = Vector2.ZERO
		_dirty = true


## Gleiche Strichstaerke und dieselbe optische Achse fuer alle Navigationszeichen.
## Die Symbole werden in der Zielaufloesung gerastert, ohne Abhaengigkeit von Emoji-Fonts.
const MENU_ICONS := {
	"SPIELEN": '<path fill="white" d="M5 4Q5 1.8 7 3L21 11Q23 12 21 13L7 21Q5 22.2 5 20Z" stroke="none"/>',
	"KAMPAGNE": '<path d="M5 21V4C10 0 14 7 20 3V14C14 18 10 11 5 15"/>',
	"MULTIPLAYER": '<circle cx="9" cy="8" r="3.5"/><path d="M2 20V18C2 13 16 13 16 18V20M16 5C20.5 5.3 20.5 11 16 11.5M18 15Q22 15.5 22 19"/>',
	"DAILY TRACE": '<rect x="3" y="5" width="18" height="16" rx="3"/><path d="M7.5 2V7M16.5 2V7M3 10H21M7 15.5H10L12 13L14 18L16 15.5H17.5"/>',
	"MARATHON": '<path d="M3 7H15C21 7 21 13 15 13H9C3 13 3 19 9 19H21M16 17L21 19L17 22M3 4H11"/>',
	"TUTORIAL": '<path d="M1.5 9L12 4L22.5 9L12 14Z M5 11V16Q12 22 19 16V11M22.5 9V16"/>',
	"EINSTELLUNGEN": '<path d="M3 7H6M11 7H21M3 17H13M18 17H21"/><circle cx="8.5" cy="7" r="2.5"/><circle cx="15.5" cy="17" r="2.5"/>',
	"BEENDEN": '<path d="M12 2V11M6 5.5A9 9 0 1 0 18 5.5"/>',
}


func _menu_icon(key: String) -> Texture2D:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><g fill="none" stroke="white" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round">%s</g></svg>'
	return _svg_tex("nav_" + key, svg % MENU_ICONS[key], _px(20) / 24.0)


func _menu_button(text: String, primary: bool) -> Button:
	var b := Button.new()
	# Satzschreibung statt Versalien: Schluessel bleiben ("SPIELEN"), Anzeige
	# "Spielen". Sprachwechsel baut die Ebene neu (_notification).
	b.set_meta("key", text)
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.text = _sentence(tr(text)) if text != "" else ""
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.icon = _menu_icon(text)
	b.add_theme_constant_override("h_separation", roundi(_px(15)))
	var pad := _px(17.0)
	var boxes := {}
	if primary:
		var fill := UiTheme.primary_fill().lightened(0.06)
		boxes = {"normal": _flat(fill, 9.0), "hover": _flat(fill.lightened(0.14), 9.0),
			"pressed": _flat(fill.darkened(0.12), 9.0), "focus": _outline(UiTheme.TEXT, 10.0, 2.0, 3.0)}
		b.add_theme_font_override("font", _head_font)
		b.add_theme_font_size_override("font_size", _fs(23.0))
		for k in ["color", "hover_color", "pressed_color", "focus_color", "hover_pressed_color"]:
			b.add_theme_color_override("font_" + k, UiTheme.ON_ACCENT)
			b.add_theme_color_override("icon_normal_color" if k == "color" else "icon_" + k, UiTheme.ON_ACCENT)
	else:
		var t := UiTheme.TEXT
		boxes = {"normal": _flat(Color.TRANSPARENT), "hover": _flat(Color(t, 0.08), 7.0),
			"pressed": _flat(Color(t, 0.14), 7.0), "focus": _flat(Color(t, 0.08), 7.0),
			"disabled": _flat(Color.TRANSPARENT)}
		b.add_theme_font_override("font", _body_font)
		b.add_theme_font_size_override("font_size", _fs(17.0))
		b.add_theme_color_override("font_color", Color("#f3f1ef"))
		b.add_theme_color_override("icon_normal_color", MUTED)
		b.add_theme_color_override("font_disabled_color", UiTheme.DIM)
		for k in ["hover_color", "pressed_color", "focus_color", "hover_pressed_color"]:
			b.add_theme_color_override("icon_" + k, COL_ACCENT)
			b.add_theme_color_override("font_" + k, Color.WHITE)
	for k in boxes:
		var sb2: StyleBoxFlat = boxes[k]
		if k != "focus" or not primary:
			sb2.content_margin_left = pad
			sb2.content_margin_right = pad
		b.add_theme_stylebox_override(k, sb2)
	UiTheme._attach_sounds(b)
	return b


## Rechte Flaeche: Mania und Trace als zwei gleich grosse Kacheln, so hoch wie
## die Spalte links. Jede oeffnet den Browser direkt im Modus (browser_state.cfg play_mode).
func _build_modes(x0: float, y0: float) -> void:
	for i in MENU_MODES.size():
		var m: String = MENU_MODES[i]
		var tile := _mode_tile(m)
		if m == ScoreStore.MODE_MANIA:
			_btn_mania = tile
		tile.pressed.connect(_play_mode_entry.bind(m))
		_ui.add_child(tile)
		_place(tile, x0 + i * (TILE_W + TILE_GAP), y0, TILE_W, TILE_H)
		_fill_tile(tile, m)
		_intro.append(tile)


## Die Kontur liegt ausserhalb der Vorschau, damit sie auch bei Fokus sichtbar bleibt.
func _mode_tile(mode: String) -> Button:
	var b := Button.new()
	b.name = "Mode" + mode.capitalize()
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var fill := _flat(Color("#11121b"), TILE_RADIUS)
	fill.shadow_color = Color(0, 0, 0, 0.27)
	fill.shadow_size = roundi(_px(14))
	fill.shadow_offset = Vector2(0, _px(6))
	var accent := COL_ACCENT if mode == "mania" else Color("#81dcff")
	for state in ["normal", "hover", "pressed"]:
		var sb: StyleBoxFlat = fill.duplicate()
		var active: bool = state != "normal"
		var bw := maxf(_px(1.5 if active else 1.0), 1.0)
		sb.set_border_width_all(roundi(bw))
		sb.set_expand_margin_all(bw)
		sb.border_color = Color(accent, 0.9) if active else Color(1, 1, 1, 0.18)
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", _outline(accent, TILE_RADIUS, 2.0, 2.0))
	UiTheme._attach_sounds(b)
	return b


func _fill_tile(b: Button, mode: String) -> void:
	var box := Panel.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", _flat(Color.WHITE, TILE_RADIUS))
	box.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	b.add_child(box)
	var pv := ModePreview.new()
	pv.mode = mode
	pv.u = _u
	pv.zoom = TILE_W / ModePreview.BASE_W
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(pv)
	_place(pv, 0, 0, TILE_W, PREVIEW_H)
	var ink := Color("#171420") if mode == "mania" else Color("#0c1726")
	box.add_child(_gradient(ink, [0.0, 0.45, 0.68, 0.81, 1.0], [0.0, 0.0, 0.21, 1.0, 1.0]))
	var title := _label(_mode_title(mode), 25.0, Color("#fff9f3"), true)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(title)
	_place(title, 21.0, TILE_H - 66.0, TILE_W - 62.0, 29.0)
	var sub := _label(_mode_sub_text(mode), 14.0, Color("#d0cfd6"))
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub.clip_text = true
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(sub)
	_place(sub, 21.0, TILE_H - 37.0, TILE_W - 44.0, 22.0)
	var arrow := Control.new()
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(arrow)
	_place(arrow, TILE_W - 38, TILE_H - 60, 16, 16)
	arrow.draw.connect(func():
		var m := arrow.size * 0.5
		var w := maxf(1.4 * _u, 1.0)
		arrow.draw_line(Vector2(0, m.y), Vector2(2 * m.x, m.y), Color.WHITE, w, true)
		arrow.draw_polyline(PackedVector2Array([Vector2(m.x, 0), Vector2(2 * m.x, m.y), Vector2(m.x, 2 * m.y)]), Color.WHITE, w, true))
	var upd := func():
		var active := b.is_hovered() or b.has_focus()
		pv.set_hover(active)
		var accent := COL_ACCENT if mode == "mania" else Color("#81dcff")
		arrow.modulate = accent if active else Color(1, 1, 1, 0.64)
	upd.call()
	b.mouse_entered.connect(upd)
	b.mouse_exited.connect(upd)
	b.focus_entered.connect(upd)
	b.focus_exited.connect(upd)
	if ScoreStore.mode_tutorial(mode) != "":
		var q := _tutorial_dot(mode)
		b.add_child(q)
		_place(q, TILE_W - 38.0, 14.0, 24.0, 24.0)


## Tutorial des jeweiligen Modus in der oberen Ecke.
func _tutorial_dot(mode: String) -> Button:
	var q := Button.new()
	q.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	q.text = "?"
	q.focus_mode = Control.FOCUS_NONE
	q.tooltip_text = tr("Tutorial: %s") % ScoreStore.mode_label(mode)
	q.add_theme_font_override("font", _head_font)
	q.add_theme_font_size_override("font_size", _fs(13.0))
	var a := COL_ACCENT
	var t := UiTheme.TEXT
	for st in ["normal", "hover", "pressed"]:
		var sb := _flat(Color("#0c111d", 0.64 if st == "normal" else 0.91), 12.0)
		sb.set_border_width_all(maxi(roundi(_u), 1))
		sb.border_color = Color(t.r, t.g, t.b, 0.16) if st == "normal" else Color(a.r, a.g, a.b, 0.95)
		q.add_theme_stylebox_override(st, sb)
	q.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	q.add_theme_color_override("font_color", UiTheme.TEXT)
	q.add_theme_color_override("font_hover_color", COL_ACCENT)
	q.add_theme_color_override("font_pressed_color", COL_ACCENT)
	q.pressed.connect(_start_mode_tutorial.bind(mode))
	return q


## Profil oben links, ohne Karte: Bild, Name mit Online-Punkt, pp und Spiele.
## Klick oeffnet die Profil-Ansicht (Bild hochladen, Name, Stats).
func _build_profile_card() -> void:
	var card := Button.new()
	card.name = "Profile"
	card.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var t := UiTheme.TEXT
	card.add_theme_stylebox_override("normal", _flat(Color(t.r, t.g, t.b, 0.0), 4.0))
	card.add_theme_stylebox_override("hover", _flat(Color(t.r, t.g, t.b, 0.06), 4.0))
	card.add_theme_stylebox_override("pressed", _flat(Color(t.r, t.g, t.b, 0.11), 4.0))
	card.add_theme_stylebox_override("focus", _outline(COL_ACCENT, 4.0, 2.0))
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.pressed.connect(_open_profile)
	UiTheme._attach_sounds(card)
	_ui.add_child(card)
	_place(card, _left - 8.0, 17.0, 256.0, 56.0)
	_profile_card = card
	_intro.append(card)

	_card_avatar = Control.new()
	_card_avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(_card_avatar)
	_place(_card_avatar, 8.0, 8.0, 40.0, 40.0)

	_name_label = _label("", 17.0, UiTheme.TEXT, true)
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(_name_label)
	_place(_name_label, 60.0, 7.0, 170.0, 22.0)

	_status_dot = Panel.new()
	_status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(_status_dot)

	_pp_label = _label("", 13.0, MUTED)
	_pp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(_pp_label)
	_place(_pp_label, 60.0, 29.0, 190.0, 20.0)

	_refresh_profile()
	if GameSession.online != null:
		if not GameSession.online.avatar_changed.is_connected(_refresh_profile):
			GameSession.online.avatar_changed.connect(_refresh_profile)
		if not GameSession.online.state_changed.is_connected(_refresh_profile):
			GameSession.online.state_changed.connect(_refresh_profile)


func _refresh_profile() -> void:
	if not is_instance_valid(_name_label) or not is_instance_valid(_card_avatar):
		return
	_name_label.text = Settings.profile_name
	_pp_label.text = "%s  ·  %s" % [UiTheme.fmt_pp(ScoreStore.profile_pp()),
		tr("%s Spiele") % UiTheme.fmt_score(ScoreStore.total_plays())]
	# Online-Punkt hinter dem Namen: gefuellt = angemeldet, Ring = offline.
	var online := GameSession.online != null and GameSession.online.logged_in()
	var dot := _flat(UiTheme.GOOD if online else Color(0, 0, 0, 0), 4.0)
	if not online:
		dot.set_border_width_all(maxi(roundi(_u), 1))
		dot.border_color = UiTheme.DIM
	_status_dot.add_theme_stylebox_override("panel", dot)
	var nw := minf(_head_font.get_string_size(_name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(17)).x, _name_label.size.x)
	_status_dot.position = Vector2(_name_label.position.x + nw + _px(8.0), _px(7.0 + 8.0))
	_status_dot.size = Vector2(_px(7.0), _px(7.0))
	# Avatar-Kreis: Website-Avatar (angemeldet), eigenes Bild oder Initial.
	for c in _card_avatar.get_children():
		c.queue_free()
	var tex := OnlineApi.display_avatar(GameSession.online, Settings.avatar_texture())
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/avatar_circle.gdshader")
	if tex != null:
		var rect := TextureRect.new()
		rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		rect.texture = tex
		rect.material = m
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card_avatar.add_child(rect)
	else:
		var circle := ColorRect.new()
		circle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		circle.color = UiTheme.RAISED
		circle.material = m
		circle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card_avatar.add_child(circle)
		var initial := _label(Settings.profile_name.substr(0, 1).to_upper(), 18.0, UiTheme.TEXT, true)
		initial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_card_avatar.add_child(initial)


## Unterer Rand: Update-Hinweis links, Version rechts. Beides leise.
func _build_footer(d: Vector2) -> void:
	_upd_label = _label(_upd_text, 13.0, UiTheme.TEXT)
	_upd_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ui.add_child(_upd_label)
	_place(_upd_label, _left, d.y - 24.0 - 20.0, 600.0, 20.0)
	var ver := _label("OMEN  ·  v" + Updater.CURRENT_VERSION, 13.0, UiTheme.DIM)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ver.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ui.add_child(ver)
	_place(ver, d.x - _left - 260.0, d.y - 24.0 - 20.0, 260.0, 20.0)
	_intro.append(ver)


func _open_profile() -> void:
	var panel := ProfilePanel.new()
	panel.closed.connect(_refresh_profile)
	_open_modal(panel)
	# Tour: nach dem Schliessen des Profils geht es weiter.
	if _tour_step >= 0 and _tour_step < _tour_steps.size() \
			and str(_tour_steps[_tour_step].get("click", "")) == "profile":
		panel.closed.connect(_tour_next, CONNECT_ONE_SHOT)


func _open_login_dialog() -> void:
	var dlg := LoginDialog.new()
	dlg.finished.connect(func(ok: bool):
		if ok:
			_refresh_profile())
	_open_modal(dlg)


func _open_settings() -> void:
	var panel := SettingsPanel.new()
	_open_modal(panel)
	if _tour_step >= 0 and _tour_step < _tour_steps.size() \
			and str(_tour_steps[_tour_step].get("click", "")) == "settings":
		panel.closed.connect(_tour_next, CONNECT_ONE_SHOT)


## Tastatur: erste Pfeil-/Tab-Taste setzt den Fokus auf "Spielen", danach
## wandert er ueber das Raster (Pfeile, Tab, Enter).
func _unhandled_input(event: InputEvent) -> void:
	if _modal > 0 or _tour_overlay != null or not event.is_pressed() or event.is_echo():
		return
	if get_viewport().gui_get_focus_owner() != null or not is_instance_valid(_btn_play):
		return
	for act in ["ui_down", "ui_up", "ui_left", "ui_right", "ui_focus_next", "ui_focus_prev"]:
		if event.is_action(act):
			_btn_play.grab_focus()
			get_viewport().set_input_as_handled()
			return


func _tour_next() -> void:
	if _tour_overlay != null:
		_tour_overlay.queue_free()
		_tour_overlay = null
	_tour_step += 1
	if _tour_step >= _tour_steps.size():
		_tour_finish()
		return
	var st: Dictionary = _tour_steps[_tour_step]
	var target := st.target as Control
	if not is_instance_valid(target):
		_tour_finish()
		return
	_tour_overlay = Control.new()
	_tour_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tour_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tour_overlay)
	var r := target.get_global_rect()
	# Ruhig atmender Bernstein-Rahmen um das echte Element (bleibt klickbar).
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", _outline(COL_ACCENT, 5.0, 2.0))
	frame.position = r.position - Vector2.ONE * _px(5.0)
	frame.size = r.size + Vector2.ONE * _px(10.0)
	_tour_overlay.add_child(frame)
	var ftw := frame.create_tween().set_loops()
	ftw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	ftw.tween_property(frame, "modulate:a", 0.45, 0.7)
	ftw.tween_property(frame, "modulate:a", 1.0, 0.7)
	# Kurzer Text daneben (klickt NICHT weg — das Ziel ist klickbar).
	var panel := PanelContainer.new()
	var sb := UiTheme.glass_box(12, 0.95)
	sb.set_content_margin_all(_px(18.0))
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_tour_overlay.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", int(_px(12.0)))
	panel.add_child(vb)
	var step := _label("%d / %d" % [_tour_step + 1, _tour_steps.size()], 13.0, COL_ACCENT, true)
	vb.add_child(step)
	var body := _label(tr(str(st.text)).replace(" 👑", ""), 15.0, UiTheme.TEXT)
	vb.add_child(body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(_px(8.0)))
	vb.add_child(row)
	if str(st.get("click", "")) == "":
		var next := Button.new()
		# "Weiter" heisst im Spiel (Pause) "Resume"; hier ist es "Next" -> eigener Text statt CSV-Schluessel.
		next.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		next.text = "Weiter" if UiTheme.is_german() else "Next"
		next.custom_minimum_size = Vector2(_px(110.0), _px(36.0))
		UiTheme.style_button(next, true)
		next.add_theme_font_size_override("font_size", _fs(15.0))
		next.pressed.connect(_tour_next)
		row.add_child(next)
	else:
		var hintl := _label(tr("→ klick das markierte Element"), 13.0, COL_ACCENT)
		hintl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(hintl)
	var skip := Button.new()
	skip.text = "Tour beenden"
	skip.custom_minimum_size = Vector2(0, _px(36.0))
	UiTheme.style_ghost_button(skip)
	skip.add_theme_font_size_override("font_size", _fs(15.0))
	skip.pressed.connect(_tour_finish)
	row.add_child(skip)
	# Rechts neben das Ziel, sonst darunter; immer ganz im Fenster.
	var ps := panel.get_combined_minimum_size()
	var v := _view()
	var pos := Vector2(r.end.x + _px(20.0), r.position.y)
	if pos.x + ps.x > v.x - _px(EDGE):
		pos = Vector2(r.position.x, r.end.y + _px(16.0))
	pos.x = clampf(pos.x, _px(EDGE), maxf(v.x - ps.x - _px(EDGE), _px(EDGE)))
	pos.y = clampf(pos.y, _px(EDGE), maxf(v.y - ps.y - _px(EDGE), _px(EDGE)))
	panel.position = pos.round()
