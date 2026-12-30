class_name HitSparks
extends Node3D
## Treffer-Funken an der Abfanglinie. Alles vorab gepoolt (MultiMesh + feste
## Mesh-Instanzen), keine Allokation pro Treffer. Additiv, Helligkeit gedeckelt.
## LESBARKEIT: Funken bleiben klein, kurz und flach an/unterhalb der Linie
## (nach aussen + zur Kamera, kaum nach oben, nie Richtung -z), der Ring-Puls
## zeichnet nur die kameraseitige Haelfte -> nie ueber anfliegenden Noten.

const SPARK_POOL := 96
const BRIGHT_CAP := 0.75     # Obergrenze Helligkeit (grell tut weh)
const CALM_CAP := 0.5        # Themen-Welten: nie heller als eine Note
const CALM_RING := 0.48      # Ring-Staerke MAX; 300 etc. kleiner
const RING_TIME := 0.235

const RING_CODE := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec3 col = vec3(0.6, 0.9, 1.0);
uniform float t = 1.0;
uniform float strength = 0.6;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float r = mix(0.57, 0.98, 1.0 - (1.0 - t) * (1.0 - t));
	float aa = max(fwidth(d), 0.001);
	float ring = 1.0 - smoothstep(0.008, 0.013 + aa, abs(d - r));
	float spill = 1.0 - smoothstep(0.0, 0.15, abs(d - r));
	float near_side = smoothstep(-0.15, 0.26, p.y);
	float fade = (1.0 - t) * (1.0 - t);
	ALBEDO = col * (ring * 1.8 + spill * 0.34) * near_side * strength * fade;
	ALPHA = 1.0;
}
"

var _rail_x: Array[float] = []
var _z_line := 0.0
var _road_y := 0.0
var _theme := Color(0.55, 0.85, 1.0)
## Themen-Welten (nicht galaxy/neon): ruhig, Farbe aus der Welt-Palette, kein Weiss.
var _calm := false
var _calm_col := Color(0.55, 0.85, 1.0)

var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _life := PackedFloat32Array()
var _life0 := PackedFloat32Array()
var _size := PackedFloat32Array()
var _tint := PackedColorArray()
var _cursor := 0

var _rings: Array[MeshInstance3D] = []
var _ring_mats: Array[ShaderMaterial] = []
var _ring_t := PackedFloat32Array()
var _scale := 1.0
var _rng := RandomNumberGenerator.new()
var _ready_ok := false


## world: Welt-Name (optional). Leer = aus der Linienfarbe der Palette erkannt.
func setup(rail_x: Array[float], z_line: float, road_y: float, theme: Color,
		world: String = "", note_scale: float = 1.0) -> void:
	_scale = note_scale
	_detect_calm(theme, world)
	_rail_x = rail_x
	_z_line = z_line
	_road_y = road_y
	_theme = theme
	_rng.seed = 7
	_build()
	_ready_ok = true


func _detect_calm(theme: Color, world: String) -> void:
	_calm = false
	var pals: Dictionary = WorldTheme.PALETTES
	var names: Array = [world] if world != "" else pals.keys()
	for n in names:
		var pal: Dictionary = pals.get(n, {})
		if not pal.has("note"):
			continue
		if world != "" or pal.line.is_equal_approx(theme):
			_calm = true
			_calm_col = pal.note
			return


func _lighten(c: Color, k: float) -> Color:
	if _calm:
		return _calm_col
	return c.lerp(Color(1, 1, 1), k)


func _vec(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)


func _hide_spark(i: int) -> void:
	_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_mm.set_instance_color(i, Color(0, 0, 0, 0))


func _build() -> void:
	for c in get_children():
		c.queue_free()
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/spark.gdshader")
	mat.set_shader_parameter("max_bright", CALM_CAP if _calm else BRIGHT_CAP)
	quad.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = quad
	_mm.instance_count = SPARK_POOL
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.extra_cull_margin = 10.0
	add_child(_mmi)
	_pos.resize(SPARK_POOL)
	_vel.resize(SPARK_POOL)
	_life.resize(SPARK_POOL)
	_life0.resize(SPARK_POOL)
	_size.resize(SPARK_POOL)
	_tint.resize(SPARK_POOL)
	for i in SPARK_POOL:
		_life[i] = 0.0
		_life0[i] = 1.0
		_hide_spark(i)

	var ring_shader := Shader.new()
	ring_shader.code = RING_CODE
	var n := _rail_x.size()
	_ring_t.resize(n)
	_rings.clear()
	_ring_mats.clear()
	for i in n:
		_ring_t[i] = 1.0
		var rm := ShaderMaterial.new()
		rm.shader = ring_shader
		var rq := QuadMesh.new()
		rq.size = Vector2.ONE * 2.08 * _scale
		var ri := MeshInstance3D.new()
		ri.mesh = rq
		ri.material_override = rm
		ri.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ri.position = Vector3(_rail_x[i], _road_y + 0.285, _z_line)
		ri.rotation_degrees = Vector3(-90, 0, 0)
		ri.visible = false
		add_child(ri)
		_rings.append(ri)
		_ring_mats.append(rm)

## quality: 0 MAX, 1 300, 2 200, 3 100, 4 50, 5 Miss.
func spark(column: int, quality: int, fx: float = 1.0) -> void:
	if not _ready_ok or column < 0 or column >= _rail_x.size() or quality >= 5 or fx <= 0.0:
		return
	var count := 0
	var ring := 0.0
	match quality:
		0:
			count = 8
			ring = 0.68
		1:
			count = 4
		2:
			count = 2
		_:
			ring = 0.18
	if _calm:
		# MAX: kleiner Ring + 4 Funken; 300: 2 Funken ohne Ring; Rest fast still.
		match quality:
			0:
				count = 4
				ring = CALM_RING
			1:
				count = 2
				ring = 0.0
			2:
				count = 1
				ring = 0.0
			_:
				count = 0
				ring = 0.0
	var origin := Vector3(_rail_x[column], _road_y + 0.28, _z_line)
	count = ceili(count * fx)
	var col := _lighten(_theme, 0.2 if quality == 0 else 0.1)
	for k in count:
		var i := _cursor
		_cursor = (_cursor + 1) % SPARK_POOL
		# Faecher am Vorderrand der Fassung, die Mitte bleibt lesbar.
		var angle := PI * (k + _rng.randf_range(0.18, 0.82)) / count
		var radial := Vector3(cos(angle), 0.0, sin(angle)) * _scale
		_vel[i] = radial * _rng.randf_range(1.3, 2.7) + Vector3.UP * _rng.randf_range(0.65, 1.7)
		_pos[i] = origin + radial * 0.60
		_life0[i] = _rng.randf_range(0.16, 0.29)
		_life[i] = _life0[i]
		_size[i] = _rng.randf_range(0.064, 0.102) * _scale * (1.0 if quality == 0 else 0.8)
		if _calm:
			_tint[i] = col * (0.55 if quality == 0 else 0.42)
		else:
			_tint[i] = col.lerp(Color(1.0, 0.85, 0.6), _rng.randf() * 0.35)
	if ring > 0.0:
		_ring_t[column] = 0.0
		_ring_mats[column].set_shader_parameter("col", _vec(_lighten(_theme, 0.25)))
		_ring_mats[column].set_shader_parameter("strength", minf(ring * fx, CALM_CAP if _calm else BRIGHT_CAP))
		_rings[column].visible = true


## Frueher ein Licht-Schuss die Spur hinauf. Der lief genau ueber die
## anfliegenden Noten und stoerte das Lesen -> bewusst ohne Wirkung (API bleibt).
func lane_shot(column: int) -> void:
	if not _ready_ok or column < 0 or column >= _rail_x.size():
		return


func update(delta: float) -> void:
	if not _ready_ok:
		return
	for i in SPARK_POOL:
		if _life[i] <= 0.0:
			continue
		_life[i] -= delta
		if _life[i] <= 0.0:
			_hide_spark(i)
			continue
		var v := _vel[i]
		v.y -= 9.0 * delta
		v *= maxf(0.0, 1.0 - 1.8 * delta)
		var p := _pos[i] + v * delta
		if p.y < _road_y + 0.03:
			p.y = _road_y + 0.03
			v.y = absf(v.y) * 0.25
		_vel[i] = v
		_pos[i] = p
		var k := _life[i] / _life0[i]
		var s := _size[i] * (0.4 + 0.6 * k)
		_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), p))
		var c := _tint[i]
		_mm.set_instance_color(i, Color(c.r, c.g, c.b, k * k))
	for i in _ring_t.size():
		if _ring_t[i] < 1.0:
			_ring_t[i] = minf(1.0, _ring_t[i] + delta / (RING_TIME * 0.75 if _calm else RING_TIME))
			_ring_mats[i].set_shader_parameter("t", _ring_t[i])
			if _ring_t[i] >= 1.0:
				_rings[i].visible = false
