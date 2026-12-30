extends MultiMeshInstance3D

## Ein einziges Mesh fuer beide Seiten. Nur der Shader versetzt die Rippen
## entlang der Strecke. Die vier Frequenzbaender kommen vom Music-Bus.
const ROWS := 16
const PARTS := 4  # Strebe, Fluegel, Kiel, Aussenleiste
const SPACING := 4.8
const NEAR_Z := 5.0
enum Profile { CRYSTAL, ORBIT, FIN, CURRENT }

var _mat := ShaderMaterial.new()
var _road: ShaderMaterial
var _mean := Vector4.ZERO
var _levels := Vector4.ZERO
var _low_floor := 0.0
var _low_peak := 0.0
var _armed := true
var _age := 1.0
var _impact := 0.0
var _duration := 0.24
var _push := 0.0
var _hits := Vector2.ZERO
var _travel := 0.0
var _speed := 0.0
var _comfort := true


func setup(edge_x: float, floor_y: float, line_z: float, far_z: float, road: ShaderMaterial,
		color: Color, accent: Color, comfort: bool, world: String) -> void:
	_road = road
	_comfort = comfort
	var profile := Profile.CRYSTAL
	match world:
		WorldTheme.GALAXY, WorldTheme.ECLIPSE, WorldTheme.SINGULARITY, WorldTheme.NEON:
			profile = Profile.ORBIT
		WorldTheme.STORM, WorldTheme.MONOLITH, WorldTheme.BOSS:
			profile = Profile.FIN
		WorldTheme.NERVE, WorldTheme.RIFT, WorldTheme.ABYSS:
			profile = Profile.CURRENT
	var box := BoxMesh.new()
	box.subdivide_height = 11
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = box
	mm.instance_count = ROWS * 2 * PARTS
	for i in mm.instance_count:
		var row := i / (2 * PARTS)
		var side := -1.0 if i / PARTS % 2 == 0 else 1.0
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(row, side, i % PARTS, 1.0))
	multimesh = mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position = Vector3(0, floor_y, line_z)
	var extent := edge_x + 10.0
	custom_aabb = AABB(Vector3(-extent, -8, -ROWS * SPACING - 5.0),
			Vector3(extent * 2.0, 20.0, ROWS * SPACING + 12.0))
	_mat.shader = preload("res://shaders/spectrum_wings.gdshader")
	_mat.set_shader_parameter(&"line_color", color)
	_mat.set_shader_parameter(&"accent_color", accent)
	_mat.set_shader_parameter(&"edge", edge_x)
	_mat.set_shader_parameter(&"spacing", SPACING)
	_mat.set_shader_parameter(&"rows", ROWS)
	_mat.set_shader_parameter(&"profile", profile)
	_mat.set_shader_parameter(&"near_z", NEAR_Z)
	_road.set_shader_parameter(&"row_uv", Vector2(line_z - far_z, NEAR_Z) / SPACING)
	_mat.set_shader_parameter(&"motion", 0.55 if comfort else 1.0)
	material_override = _mat
	visible = false


## Treffer laufen links und rechts unabhaengig nach hinten. Die mittlere
## Taste bei 5K und 7K spricht beide Seiten an.
func hit(lane_x: float) -> void:
	if lane_x <= 0.0:
		_hits.x = 1.0
	if lane_x >= 0.0:
		_hits.y = 1.0


## Ein Impuls pro Kick. Die Beatkante traegt durch dichten, gleichmaessigen
## Bass. Ein echter Anstieg dazwischen darf auch synkopiert ausloesen.
func _update_bass(dt: float, clock: BeatClock, low: float) -> void:
	_age += dt
	var beat_s := 60.0 / maxf(clock.bpm, 1.0)
	var rise := low - _low_floor
	_low_floor = lerpf(_low_floor, low, 1.0 - exp(-dt * 8.0))
	_low_peak = maxf(low, _low_peak - dt * 2.4)
	if rise < 0.025:
		_armed = true
	var onset := _armed and rise > 0.095
	if onset:
		_armed = false
	# Schlaege aus dem Analyzer und der BeatClock nicht doppelt spielen.
	var guard := clampf(beat_s * 0.40, 0.135, 0.19)
	var strength := smoothstep(0.27, 0.78, _low_peak)
	if (onset or clock.is_beat_edge) and _age >= guard and strength > 0.04:
		_impact = strength * (1.0 if onset or clock.is_downbeat_edge else 0.80)
		_duration = clampf(beat_s * 0.61, 0.16, 0.31)
		_age = 0.0
	# Licht sofort, Mechanik mit kurzer Anstiegszeit und ohne Nachschwingen.
	var envelope := _impact * (1.0 - smoothstep(0.018, _duration, _age))
	_push = lerpf(_push, envelope, 1.0 - exp(-dt * 68.0))
	_mat.set_shader_parameter(&"bass_push", _push)
	_mat.set_shader_parameter(&"bass_attack", _impact * exp(-_age * 15.0))


func advance(delta: float, clock: BeatClock, sub: float, bass: float, treble: float, energy: float,
		pulse: float, downbeat: float, fx: float) -> void:
	var dt := minf(delta, 0.05)
	_hits.x = maxf(0.0, _hits.x - dt * 3.2)
	_hits.y = maxf(0.0, _hits.y - dt * 3.2)
	visible = fx > 0.0
	if not visible:
		_road.set_shader_parameter(&"flight", 0.0)
		return
	_update_bass(dt, clock, sub * 0.8 + bass * 0.2)
	# Leise und laute Mixe: das Signal relativ zum lokalen Mittel auswerten.
	# Schneller Angriff, weicher Ausklang, bei Stille keine Bewegung im Pegel.
	var raw := Vector4(bass, SyncClock.band_energy(250.0, 800.0),
			SyncClock.band_energy(800.0, 2000.0), treble)
	_mean = _mean.lerp(raw, 1.0 - exp(-dt * 2.2))
	for i in 4:
		var target := clampf((raw[i] - 0.20) * 0.75 + (raw[i] - _mean[i]) * 3.2, 0.0, 1.0)
		var rate := 13.0 if target > _levels[i] else 5.5
		_levels[i] = lerpf(_levels[i], target, 1.0 - exp(-dt * rate))
	# Vorwaertsfluss auch zwischen Schlaegen. Kein Zucken bei Seek oder BPM-Wechsel.
	var tempo := clampf(clock.bpm / 60.0, 1.25, 3.6)
	var drive := 0.72 + 0.4 * energy + 0.28 * clock.kiai_mix
	var target_speed := tempo * drive * (0.52 if _comfort else 1.0) * lerpf(0.5, 1.0, fx)
	_speed = lerpf(_speed, target_speed, 1.0 - exp(-8.0 * dt))
	_travel = fposmod(_travel + dt * _speed, float(ROWS))
	_mat.set_shader_parameter(&"travel", _travel)
	_mat.set_shader_parameter(&"bands", _levels)
	_mat.set_shader_parameter(&"hits", _hits)
	_mat.set_shader_parameter(&"beat", pulse)
	_mat.set_shader_parameter(&"downbeat", downbeat)
	_mat.set_shader_parameter(&"bar_phase", clock.bar_phase)
	_mat.set_shader_parameter(&"beat_phase", clock.beat_phase)
	_mat.set_shader_parameter(&"drop", clock.kiai_mix)
	_mat.set_shader_parameter(&"strength", fx)
	_road.set_shader_parameter(&"flight", _travel)
