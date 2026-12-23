## A weapon as a real 3D body (made in Blender by tools/make_guns3d.py) under a studio light, drawn like a comic: three
## steps of shade, a glint, a black outline. It lives in its own small world and is shown as a texture.
extends SubViewport

const DIR := "res://assets/models/guns/"
const CODE := "
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D art : source_color, filter_linear_mipmap, repeat_disable;
uniform float tall;
varying vec3 n;
varying vec3 at;
varying vec3 own;
void vertex() {
	at = VERTEX;
	own = NORMAL;
	n = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
	vec3 v = normalize(n);
	vec3 o = normalize(own);
	vec2 uv = vec2(at.x + 0.5, 0.5 - at.y / tall);
	float side = smoothstep(0.75, 0.25, abs(o.z));            // walls take the colour a little inside the outline
	uv -= side * 0.016 * vec2(o.x, -o.y / tall);
	vec3 c = mix(texture(art, uv).rgb, textureLod(art, uv, 2.5).rgb, side);
	float key = dot(v, normalize(vec3(-0.35, 0.75, 0.6)));
	float lit = 0.50 + 0.28 * smoothstep(-0.20, -0.08, key) + 0.26 * smoothstep(0.34, 0.46, key) + 0.10 * smoothstep(0.80, 0.86, key);
	float open = smoothstep(0.25, 0.85, COLOR.r);
	vec3 col = c * lit * mix(vec3(0.42, 0.36, 0.55), vec3(1.0), open);
	float back = max(dot(v, normalize(vec3(0.75, -0.25, -0.2))), 0.0);
	col += vec3(0.45, 0.30, 0.95) * smoothstep(0.55, 0.75, back) * 0.35;   // violet light from behind
	vec3 h = normalize(normalize(vec3(-0.35, 0.75, 0.6)) + vec3(0.0, 0.0, 1.0));
	col += (c * 0.5 + 0.35) * smoothstep(0.965, 0.985, dot(v, h)) * 0.55 * open;
	ALBEDO = mix(col, vec3(0.03, 0.02, 0.05), COLOR.g);
}"
const EDGE := "
shader_type spatial;
render_mode unshaded, cull_front;
void vertex() { VERTEX += NORMAL * 0.0055; }
void fragment() { ALBEDO = vec3(0.045, 0.025, 0.08); }"

static var _ink: ShaderMaterial
static var _paint: Shader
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
	cam.position = Vector3(0, 0, 2.6)
	add_child(cam)
	body = Node3D.new()
	add_child(body)


## Is there a body for this weapon?
static func has(id: String) -> bool:
	return ResourceLoader.exists(DIR + id + ".glb")


## Puts the weapon on the stand, turned by yaw and tilt (radians); the picture is this viewport's texture.
func pose(id: String, yaw: float, tilt: float) -> void:
	if shown != id:
		shown = id
		for c in body.get_children():
			c.free()
		if has(id):
			_build(id)
	body.rotation = Vector3(tilt, yaw, 0.0)
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _build(id: String) -> void:
	if _paint == null:
		_paint = Shader.new()
		_paint.code = CODE
		_ink = ShaderMaterial.new()
		_ink.shader = Shader.new()
		_ink.shader.code = EDGE
	var art: Texture2D = load(DIR + id + ".png")
	var tall := float(art.get_height()) / art.get_width()
	var made: Node = load(DIR + id + ".glb").instantiate()
	var from: MeshInstance3D = made.find_children("*", "MeshInstance3D", true, false)[0]
	var mat := ShaderMaterial.new()
	mat.shader = _paint
	mat.next_pass = _ink
	mat.set_shader_parameter("art", art)
	mat.set_shader_parameter("tall", tall)
	var mi := MeshInstance3D.new()
	mi.mesh = from.mesh
	mi.material_override = mat
	mi.scale = Vector3.ONE * minf(1.66, 0.86 / tall)      # a short thick pistol is not larger than the picture
	made.free()
	body.add_child(mi)
