## A weapon as a real 3D body made from its side picture: the same picture on both sides, a rounded volume between them
## and walls along the outline (tools/make_solids.py). It lives in its own small world and is shown as a texture.
extends SubViewport

const DIR := "res://assets/ui/solid/"
const DEEP := 0.062           # half thickness in the middle, parts of the length
const RIM := 0.017            # half thickness at the outline
const CODE := "
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform sampler2D art : source_color, filter_linear_mipmap, repeat_disable;
uniform float wall;
varying vec3 n;
uniform sampler2D skin : source_color, filter_linear, repeat_disable;
void vertex() { n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	vec4 c = texture(art, UV);
	if (c.a < 0.5 && wall < 0.5) discard;
	vec3 v = normalize(n);
	float key = max(dot(v, normalize(vec3(-0.45, 0.65, 0.62))), 0.0);
	float fill = max(dot(v, normalize(vec3(0.8, -0.1, 0.35))), 0.0);
	float edge = pow(1.0 - clamp(abs(v.z), 0.0, 1.0), 2.5);
	if (wall > 0.5) {                                    // painted sides: the colour of the part, a seam, two dark edges, screws
		float w = abs(UV2.x);
		c.rgb = max(texture(skin, UV).rgb, vec3(0.13, 0.11, 0.2));
		c.rgb *= mix(1.0, 0.84, smoothstep(0.30, 0.34, w));
		c.rgb *= 1.0 - 0.5 * (1.0 - smoothstep(0.02, 0.07, abs(w - 0.32)));
		c.rgb = mix(c.rgb, vec3(0.03, 0.02, 0.06), smoothstep(0.90, 1.0, w) * 0.6);
		float d = length(vec2((fract(UV2.y * 14.0) - 0.5) * 2.4, UV2.x * 2.0));
		c.rgb = mix(c.rgb, c.rgb * 0.35, smoothstep(0.30, 0.24, d));
		c.rgb = mix(c.rgb, vec3(0.80, 0.78, 0.86), smoothstep(0.20, 0.14, d) * 0.8);
	}
	vec3 col = c.rgb * (0.42 + 0.62 * wall + 0.72 * key + 0.16 * fill);
	col += vec3(0.75, 0.6, 1.0) * edge * 0.10 + vec3(1.0, 0.95, 0.85) * pow(key, 26.0) * 0.30;
	ALBEDO = col;
}"

static var _rims: Dictionary = {}
var body: Node3D
var shown := ""


func _init() -> void:
	size = Vector2i(1120, 640)
	transparent_bg = true
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var cam := Camera3D.new()
	cam.fov = 24.0
	cam.position = Vector3(0, 0, 1.72)
	add_child(cam)
	body = Node3D.new()
	add_child(body)


## Is there a body for this weapon?
static func has(id: String) -> bool:
	if _rims.is_empty():
		_rims = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/solids.json"))
	return _rims.has(id)


## Puts the weapon on the stand, turned by yaw and tilt (radians); the picture is this viewport's texture.
func pose(id: String, art: Texture2D, yaw: float, tilt: float) -> void:
	if shown != id:
		shown = id
		for c in body.get_children():
			c.free()
		_build(id, art)
	body.rotation = Vector3(tilt, yaw, 0.0)
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _build(id: String, art: Texture2D) -> void:
	if not has(id):
		return
	var im: Image = (load(DIR + id + ".png") as Texture2D).get_image()
	if im.is_compressed():
		im.decompress()
	var w := im.get_width()
	var h := im.get_height()
	var tall := float(art.get_height()) / art.get_width()
	var fit := minf(1.0, 0.56 / tall)              # a short thick pistol is not larger than the picture
	var z := PackedFloat32Array()
	z.resize(w * h)
	for y in range(h):
		for x in range(w):
			z[y * w + x] = RIM + (DEEP - RIM) * im.get_pixel(x, y).r
	for side in [1.0, -1.0]:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var uv := PackedVector2Array()
		var ix := PackedInt32Array()
		for y in range(h):
			for x in range(w):
				var u := Vector2(float(x) / (w - 1), float(y) / (h - 1))
				v.append(Vector3(u.x - 0.5, (0.5 - u.y) * tall, z[y * w + x] * side))
				uv.append(u)
				var dx := z[y * w + mini(x + 1, w - 1)] - z[y * w + maxi(x - 1, 0)]
				var dy := z[mini(y + 1, h - 1) * w + x] - z[maxi(y - 1, 0) * w + x]
				n.append(Vector3(-dx * 0.5 * (w - 1), dy * 0.5 * (w - 1), side).normalized() if side > 0.0 else Vector3(-dx * 0.5 * (w - 1), dy * 0.5 * (w - 1), -1.0).normalized())
		for y in range(h - 1):
			for x in range(w - 1):
				var i := y * w + x
				if maxf(maxf(z[i], z[i + 1]), maxf(z[i + w], z[i + w + 1])) <= RIM + 0.0002:
					continue
				ix.append_array(PackedInt32Array([i, i + 1, i + w, i + 1, i + w + 1, i + w]))
		_surface(v, n, uv, ix, art, 0.0, fit)
	var v := PackedVector3Array()                    # the walls
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var across := PackedVector2Array()
	var ix := PackedInt32Array()
	for rim in _rims[id]:
		var c: int = rim.size() / 2
		var run := 0.0
		for i in range(c):
			var a := Vector2(rim[i * 2], rim[i * 2 + 1])
			var j := (i + 1) % c
			var b := Vector2(rim[j * 2], rim[j * 2 + 1])
			var pa := Vector3(a.x - 0.5, (0.5 - a.y) * tall, 0.0)
			var pb := Vector3(b.x - 0.5, (0.5 - b.y) * tall, 0.0)
			var out := (pb - pa).cross(Vector3.BACK).normalized() * -1.0
			var k := v.size()
			var next := run + pa.distance_to(pb)
			for q in [[pa, a, 1.0, run], [pb, b, 1.0, next], [pb, b, -1.0, next], [pa, a, -1.0, run]]:
				v.append(q[0] + Vector3(0, 0, RIM * 1.25 * q[2]))
				n.append(out)
				uv.append(q[1])
				across.append(Vector2(q[2], q[3]))
			run = next
			ix.append_array(PackedInt32Array([k, k + 1, k + 2, k, k + 2, k + 3]))
	_surface(v, n, uv, ix, art, 1.0, fit, across, load(DIR + id + "_side.png"))


func _surface(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, ix: PackedInt32Array, art: Texture2D, wall: float, fit: float, uv2 := PackedVector2Array(), skin: Texture2D = null) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = ix
	if not uv2.is_empty():
		a[Mesh.ARRAY_TEX_UV2] = uv2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = CODE
	mat.set_shader_parameter("art", art)
	mat.set_shader_parameter("wall", wall)
	mat.set_shader_parameter("skin", skin)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.scale = Vector3.ONE * fit
	body.add_child(mi)
