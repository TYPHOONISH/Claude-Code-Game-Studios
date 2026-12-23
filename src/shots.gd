## What the skins of the weapons shoot: small 3D bodies with painted materials (assets/fx) that turn in flight, the pieces
## the slain fall into, and the wide 3D trails of the swords. Which skin shoots what: assets/data/shots.json. Looks only.
extends Node3D

const DIR := "res://assets/fx/"
const Z := 0.7                 # nearer to the camera than every figure
const MAX_CHUNKS := 44
const PAINT := "
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 glow : source_color = vec4(1.0);
uniform float own = 0.25;          // light of its own
varying vec3 at;
varying vec3 flat_n;
varying vec3 n;
void vertex() {
	at = VERTEX;
	flat_n = NORMAL;
	n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 w = pow(abs(normalize(flat_n)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 c = texture(tex, at.zy * 1.5).rgb * w.x + texture(tex, at.xz * 1.5).rgb * w.y + texture(tex, at.xy * 1.5).rgb * w.z;
	vec3 v = normalize(n);
	float key = dot(v, normalize(vec3(-0.35, 0.75, 0.6)));
	float lit = 0.6 + 0.3 * smoothstep(-0.2, -0.08, key) + 0.3 * smoothstep(0.34, 0.46, key);
	float rim = pow(1.0 - clamp(v.z, 0.0, 1.0), 2.0);
	ALBEDO = c * lit + glow.rgb * (own + rim * 0.75) + vec3(0.7) * smoothstep(0.93, 0.97, key);
}"
const INK := "
shader_type spatial;
render_mode unshaded, cull_front;
void vertex() { VERTEX += normalize(VERTEX + NORMAL * 0.2) * 0.028; }
void fragment() { ALBEDO = vec3(0.045, 0.025, 0.08); }"
const ARC := "
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 glow : source_color = vec4(1.0);
uniform float gone = 0.0;          // 0..1: fades from the tail
uniform float run = 0.0;
void fragment() {
	vec3 c = texture(tex, vec2(UV.x * 2.6 - run, UV.y * 0.8)).rgb;
	float edge = smoothstep(0.80, 0.93, UV.y);                       // the cutting edge burns white
	float soft = smoothstep(0.0, 0.35, UV.y + (c.g - 0.5) * 0.25);
	float tail = smoothstep(gone * 1.25 - 0.25, gone * 1.25, UV.x);
	ALBEDO = mix(c * 1.15 + glow.rgb * 0.28, vec3(1.0), edge * 0.85);
	ALPHA = COLOR.a * soft * tail * (1.0 - gone * gone);
}"

static var _data := {}
static var _meshes := {}
static var _mats := {}
static var _paint: Shader
static var _ink: ShaderMaterial
static var _arc: Shader

var _pool: Array[MeshInstance3D] = []
var _chunks: Array = []        # [node, speed, turning, s left, scale]
var _spare: Array[MeshInstance3D] = []


## How the skin (or the bare weapon) `id` shoots; empty = plain rounds.
static func style(id: String) -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/shots.json"))
		_data.erase("_note")
	return _data.get(id, {})


static func texture(id: String) -> Texture2D:
	return load(DIR + id + ".webp")


## One of the sixteen little pictures.
static func bit(i: int) -> AtlasTexture:
	var key := "bit%d" % i
	if not _mats.has(key):
		var t := AtlasTexture.new()
		t.atlas = load(DIR + "bits.webp")
		t.region = Rect2(i % 4 * 128, i / 4 * 128, 128, 128)
		_mats[key] = t
	return _mats[key]


static func material(tex: String, glow: Color) -> ShaderMaterial:
	var key := tex + glow.to_html()
	if not _mats.has(key):
		if _paint == null:
			_paint = Shader.new()
			_paint.code = PAINT
			_ink = ShaderMaterial.new()
			_ink.shader = Shader.new()
			_ink.shader.code = INK
		var m := ShaderMaterial.new()
		m.shader = _paint
		m.set_shader_parameter("tex", texture(tex))
		m.set_shader_parameter("glow", glow)
		m.next_pass = _ink
		_mats[key] = m
	return _mats[key]


# ---------------------------------------------------------------- bodies, all about 1 unit long and turned to +x
static func mesh(shape: String) -> ArrayMesh:
	if not _meshes.has(shape):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		match shape:
			"shard": _lathe(st, [[-0.5, 0.0], [-0.18, 0.5], [0.5, 0.0]], 5, false)
			"chunk": _lathe(st, [[-0.5, 0.0], [-0.3, 0.42], [0.15, 0.5], [0.5, 0.12], [0.5, 0.0]], 4, false)
			"orb": _lathe(st, _ball(8), 12, true)
			"comet": _lathe(st, [[-0.5, 0.0], [-0.2, 0.22], [0.08, 0.44], [0.3, 0.46], [0.45, 0.28], [0.5, 0.0]], 10, true)
			"tentacle": _lathe(st, [[-0.5, 0.0], [-0.46, 0.4], [-0.3, 0.44], [-0.1, 0.38], [0.1, 0.3], [0.28, 0.2], [0.42, 0.11], [0.5, 0.0]], 8, true, 0.22)
			"shark":
				_lathe(st, [[-0.5, 0.0], [-0.42, 0.1], [-0.2, 0.36], [0.1, 0.46], [0.32, 0.34], [0.5, 0.0]], 10, true)
				_slab(st, [Vector2(-0.18, 0.3), Vector2(-0.24, 0.95), Vector2(0.14, 0.38)], 0.09)
				_slab(st, [Vector2(-0.42, 0.0), Vector2(-0.68, 0.72), Vector2(-0.56, 0.0), Vector2(-0.66, -0.55)], 0.08)
				_slab(st, [Vector2(-0.05, -0.32), Vector2(-0.22, -0.8), Vector2(0.14, -0.36)], 0.5)
			"heart":
				var p: Array = []
				for i in range(22):
					var a := TAU * i / 22.0
					p.append(Vector2(16.0 * pow(sin(a), 3.0), 13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a)) / 32.0)
				_slab(st, p, 0.3)
			"bolt": _slab(st, [Vector2(0.5, 0.02), Vector2(0.02, 0.5), Vector2(0.06, 0.14), Vector2(-0.5, 0.22), Vector2(-0.08, -0.42), Vector2(-0.06, -0.08)], 0.26)
			"leaf": _slab(st, [Vector2(-0.5, 0.0), Vector2(-0.26, 0.3), Vector2(0.04, 0.46), Vector2(0.3, 0.3), Vector2(0.5, 0.0), Vector2(0.3, -0.3), Vector2(0.04, -0.46), Vector2(-0.26, -0.3)], 0.12)
		_meshes[shape] = st.commit()
	return _meshes[shape]


static func _ball(n: int) -> Array:
	var p: Array = []
	for i in range(n + 1):
		var a := PI * i / n
		p.append([-0.5 * cos(a), 0.5 * sin(a)])
	return p


## A body turned round the x axis: [x, radius] from back to front; `wave` bends its axis into a corkscrew.
static func _lathe(st: SurfaceTool, line: Array, sides: int, smooth: bool, wave := 0.0) -> void:
	var rings: Array = []
	for q in line:
		var ring: Array = []
		var off := Vector2.from_angle(float(q[0]) * 9.0) * wave * (0.5 - float(q[0]))
		for s in range(sides):
			var a := TAU * s / sides
			ring.append(Vector3(q[0], sin(a) * q[1] + off.y, cos(a) * q[1] + off.x))
		rings.append([ring, Vector3(q[0], off.y, off.x)])
	for i in range(rings.size() - 1):
		for s in range(sides):
			var k := (s + 1) % sides
			for tri in [[[i, s], [i + 1, s], [i + 1, k]], [[i, s], [i + 1, k], [i, k]]]:
				var v: Array = tri.map(func(c: Array) -> Vector3: return rings[c[0]][0][c[1]])
				var n: Vector3 = (v[1] - v[0]).cross(v[2] - v[0])
				if n.length() < 0.000001:
					continue
				var mid: Vector3 = (v[0] + v[1] + v[2]) / 3.0
				var out: Vector3 = mid - (rings[tri[0][0]][1] + rings[tri[1][0]][1]) * 0.5
				if n.dot(out) > 0.0:                     # Godot's front faces go round clockwise
					v.reverse()
				for j in range(3):
					var c: Array = tri[j if n.dot(out) <= 0.0 else 2 - j]
					var own: Vector3 = v[j] - rings[c[0]][1]
					var nn: Vector3 = n.normalized() * signf(n.dot(out)) if not smooth or own.length() < 0.001 else (own.normalized() + Vector3(signf(rings[c[0]][1].x) * absf(rings[c[0]][1].x), 0, 0)).normalized()
					st.set_normal(nn)
					st.add_vertex(v[j])


## A flat outline given a thickness.
static func _slab(st: SurfaceTool, line: Array, deep: float) -> void:
	var p := PackedVector2Array(line)
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	var idx := Geometry2D.triangulate_polygon(p)
	for z in [0.5, -0.5]:
		for t in range(0, idx.size(), 3):
			var c: Array = [p[idx[t]], p[idx[t + 1]], p[idx[t + 2]]]
			if ((c[1] - c[0]) as Vector2).cross(c[2] - c[0]) * z > 0.0:
				c.reverse()
			for q in c:
				st.set_normal(Vector3(0, 0, signf(z)))
				st.add_vertex(Vector3(q.x, q.y, z * deep))
	for i in range(p.size()):
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var n := Vector3(b.y - a.y, a.x - b.x, 0).normalized()
		var h := deep * 0.5
		for q in [Vector3(a.x, a.y, h), Vector3(b.x, b.y, -h), Vector3(b.x, b.y, h), Vector3(a.x, a.y, h), Vector3(a.x, a.y, -h), Vector3(b.x, b.y, -h)]:
			st.set_normal(n)
			st.add_vertex(q)


# ---------------------------------------------------------------- in the fight
## Lays a body on every round that has one.
func show_rounds(bullets: Array, falls := []) -> void:
	var n := 0
	for f in falls:                               # crystals on their way down
		if f.t < 0.45:
			if n >= _pool.size():
				_pool.append(MeshInstance3D.new())
				add_child(_pool[n])
			var c := _pool[n]
			n += 1
			c.visible = true
			c.mesh = mesh("shard")
			c.material_override = material("crystal", Color("#c86aff"))
			c.position = Vector3(f.x, 0.5 + f.t * 16.0, Z)
			c.basis = Basis(Vector3.BACK, -PI / 2) * Basis.from_scale(Vector3(1.5, 0.5, 0.5))
	for b in bullets:
		var s := style(b.get("look", ""))
		var dir := signf(b.v)
		if not s.has("shape") or (b.x - b.x0) * dir < 0.0:
			continue
		if n >= _pool.size():
			_pool.append(MeshInstance3D.new())
			add_child(_pool[n])
		var m := _pool[n]
		n += 1
		m.visible = true
		m.mesh = mesh(s.shape)
		m.material_override = material(s.tex, Color(s.glow))
		m.position = Vector3(b.x, b.y, Z)
		pose(m, s, b.age, dir)
	for i in range(n, _pool.size()):
		_pool[i].visible = false


## Turns a flying body `t` seconds after its shot.
static func pose(m: Node3D, s: Dictionary, t: float, dir: float) -> void:
	var grow := minf(1.0, 0.45 + t * 9.0)
	m.basis = Basis(Vector3.UP, 0.0 if dir > 0.0 else PI) * Basis(Vector3.UP, 0.35 * sin(t * 11.0)) \
			* Basis(Vector3.BACK, 0.16 * sin(t * 17.0)) * Basis(Vector3.UP, t * float(s.get("tumble", 0.0))) * Basis(Vector3.RIGHT, t * float(s.get("spin", 0.0)) + 0.5) \
			* Basis.from_scale(Vector3(s.long, s.wide, s.wide) * grow)


## Pieces of the material fly apart from (x, y).
func burst(x: float, y: float, s: Dictionary, n: int, wide := 0.4, high := 0.6, force := 1.0) -> void:
	for i in range(n):
		if _chunks.size() >= MAX_CHUNKS:
			_spare.append(_chunks.pop_front()[0])
		var m: MeshInstance3D = _spare.pop_back() if not _spare.is_empty() else MeshInstance3D.new()
		if m.get_parent() == null:
			add_child(m)
		m.visible = true
		m.mesh = mesh("chunk" if s.get("shape", "") != "heart" else "heart")
		m.material_override = material(s.tex, Color(s.glow))
		m.position = Vector3(x + randf_range(-wide, wide), y + randf_range(-high, high), Z)
		var big := randf_range(0.16, 0.42) * (0.6 + 0.4 * force)
		_chunks.append([m, Vector3((m.position.x - x) * 4.0 + randf_range(-2, 2), randf_range(1.5, 6.5), 0) * force, Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9)), randf_range(0.7, 1.3), Vector3(big * 1.3, big, big)])


func _process(dt: float) -> void:
	var keep: Array = []
	for c in _chunks:
		var m: MeshInstance3D = c[0]
		c[3] -= dt
		if c[3] <= 0.0:
			m.visible = false
			_spare.append(m)
			continue
		c[1].y -= 15.0 * dt
		m.position += c[1] * dt
		if m.position.y < 0.12 and c[1].y < 0.0:
			m.position.y = 0.12
			c[1] = Vector3(c[1].x * 0.5, -c[1].y * 0.35, 0)
			c[2] *= 0.6
		m.basis = Basis.from_euler(c[2] * (2.0 - c[3])) * Basis.from_scale(c[4] * minf(1.0, c[3] * 4.0))
		keep.append(c)
	_chunks = keep


func clear() -> void:
	for c in _chunks:
		c[0].visible = false
		_spare.append(c[0])
	_chunks.clear()
	show_rounds([])


## The trail of a dressed sword: a wide painted crescent; its material's "gone" and "run" are moved by the game.
static func arc(s: Dictionary, radius: float, up: bool) -> MeshInstance3D:
	var key := "arc%s%s" % [up, s.arc]
	if not _meshes.has(key):
		var v := PackedVector3Array()
		var c := PackedColorArray()
		var uv := PackedVector2Array()
		var n := 40
		for i in range(n + 1):
			var u := float(i) / n
			var dir := Vector2.from_angle(lerpf(2.5, -0.42, 1.0 - u if up else u))
			var wide := sin(pow(u, 1.5) * PI) * 0.42 * radius
			var rough: float = {"crystal": 0.09 * absf(fposmod(u * 9.0, 2.0) - 1.0), "sea": 0.07 * sin(u * 24.0), "nebula": 0.06 * sin(u * 13.0)}.get(s.arc, 0.0)
			var far := radius * (1.06 + rough * sin(u * PI))
			v.append(Vector3(dir.x * far, dir.y * far, 0.0))
			v.append(Vector3(dir.x * (radius - wide), dir.y * (radius - wide), 0.0))
			uv.append(Vector2(u, 1.0))
			uv.append(Vector2(u, 0.0))
			for j in range(2):
				c.append(Color(1, 1, 1, minf(1.0, u * 2.0)))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		_meshes[key] = ArrayMesh.new()
		_meshes[key].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr)
	if _arc == null:
		_arc = Shader.new()
		_arc.code = ARC
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[key]
	var m := ShaderMaterial.new()
	m.shader = _arc
	m.set_shader_parameter("tex", texture(s.tex if s.arc != "nebula" else "nebula"))
	m.set_shader_parameter("glow", Color(s.glow))
	mi.material_override = m
	return mi
