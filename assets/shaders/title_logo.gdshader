shader_type canvas_item;
render_mode blend_add, unshaded;
// The light in the painted logo: embers crawl in the red of the letters, a shine runs over the white.
uniform float t = 0.0;
uniform float beat = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float red = clamp((c.r - max(c.g, c.b)) * 1.6, 0.0, 1.0);
	float white = smoothstep(0.55, 0.9, min(c.r, min(c.g, c.b)));
	vec2 p = UV * vec2(26.0, 9.0);
	float fire = noise(p + vec2(0.0, t * 1.7)) * 0.65 + noise(p * 2.3 + vec2(3.0, t * 3.1)) * 0.35;
	float hot = smoothstep(0.42, 0.8, fire);
	vec3 light = red * (vec3(0.9, 0.42, 0.08) * hot + vec3(0.35, 0.05, 0.06) * beat);
	float run = fract(t * 0.16) * 2.6 - 0.4;
	light += white * vec3(0.55, 0.5, 0.65) * smoothstep(0.10, 0.0, abs(UV.x + UV.y * 0.16 - run));
	float lamp = smoothstep(0.35, 0.6, min(c.r, c.g) - c.b);                       // the windows of the town
	light += lamp * vec3(0.5, 0.28, 0.05) * (0.35 + 0.4 * noise(vec2(floor(UV.x * 22.0) * 7.0, t * 2.6)) + 0.4 * beat);
	COLOR = vec4(light, c.a);
}
