shader_type canvas_item;
render_mode blend_add, unshaded;
// Fire round a rounded box: tongues above, a glowing rim, two comets running along it. UV covers `size` px.
uniform vec2 size = vec2(660.0, 360.0);
uniform vec2 box = vec2(210.0, 61.0);     // half of the button
uniform float t = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * size;
	float n = noise(vec2(p.x * 0.030, p.y * 0.022 + t * 2.4)) * 0.6 + noise(vec2(p.x * 0.075 + 7.0, p.y * 0.05 + t * 4.3)) * 0.4;
	vec2 q = p;
	q.x += (n - 0.5) * 26.0 * smoothstep(0.0, -90.0, p.y + box.y);
	vec2 e = abs(q) - box + 22.0;
	float d = length(max(e, 0.0)) + min(max(e.x, e.y), 0.0) - 22.0;
	float up = smoothstep(0.35, -1.0, p.y / box.y);
	float reach = mix(16.0, 95.0 * smoothstep(0.18, 0.85, n) + 14.0, up);
	float fire = clamp(1.0 - max(d, 0.0) / reach, 0.0, 1.0);
	fire = fire * fire;
	vec3 col = fire * mix(vec3(0.95, 0.16, 0.03), vec3(1.0, 0.72, 0.25), smoothstep(0.25, 0.9, fire)) * (0.75 + 0.5 * n);
	col += vec3(0.55, 0.20, 0.04) * exp(-max(d, 0.0) / 46.0) * (0.45 + 0.2 * sin(t * 3.0));
	float along = atan(p.y / box.y, p.x / box.x) / 6.2832;
	float tail = fract(along * 2.0 - t * 0.55);
	float rim = exp(-pow(d / 6.5, 2.0));
	col += vec3(1.0, 0.86, 0.55) * rim * (pow(tail, 9.0) * 1.3 + 0.12);
	vec2 far = smoothstep(vec2(0.0), vec2(0.12), 0.5 - abs(UV - 0.5));
	COLOR = vec4(col * far.x * far.y, 1.0);
}
