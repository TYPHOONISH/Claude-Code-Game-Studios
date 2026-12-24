shader_type canvas_item;
// A painted picture that moves: wind, slime, clouds, smoke, lamps, breathing figures.
// Maps come from tools/make_living.py, numbers from src/living_picture.gd. All lengths are picture pixels.
uniform vec3 tint = vec3(1.0);          // light of the whole picture (the acts of the map)
uniform sampler2D map_a : filter_linear, repeat_disable;   // R sway, G slime, B light
uniform sampler2D map_b : filter_linear, repeat_disable;   // RG flow, B lamp number
uniform vec2 size = vec2(1280.0, 720.0);
uniform float t = 0.0;
uniform float gust = 0.0;
uniform float lamp[16];
uniform int movers = 0;
uniform vec4 mover_c[12];
uniform vec2 mover_o[12];
uniform vec4 spin = vec4(0.0);
uniform vec4 shine[2];
uniform float sides = 0.0;      // the quad is wider than the picture, mirror the rest; 1: darken it, 2: keep it lit

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	float dim = 1.0;
	if (sides > 0.5) {
		float over = max(-uv.x, uv.x - 1.0);
		dim = sides > 1.5 ? 1.0 : sides < 0.7 ? 1.0 : (over > 0.0 ? 0.42 * exp(-over * 16.0) + 0.03 : 0.45 + 0.55 * smoothstep(0.0, 0.05, -over));
		uv.x = 1.0 - abs(1.0 - mod(uv.x + 2.0, 2.0));
		if (uv.y < 0.0 || uv.y > 1.0) {          // a squarish screen: the sky and the ground go on, darker
			dim *= 1.0 - 8.0 * max(-uv.y, uv.y - 1.0);
			uv.y = 1.0 - abs(1.0 - mod(uv.y + 2.0, 2.0));
		}
	}
	vec2 px = uv * size;
	vec3 a = texture(map_a, uv).rgb;
	vec3 b = texture(map_b, uv).rgb;
	vec2 off = vec2(0.0);
	for (int i = 0; i < movers; i++) {
		vec2 d = (px - mover_c[i].xy) / mover_c[i].zw;
		float w = clamp(1.0 - dot(d, d), 0.0, 1.0);
		off += mover_o[i] * w * w * (3.0 - 2.0 * w);
	}
	float sway = sin(t * 1.3 + px.x * 0.011 + px.y * 0.006) * 0.55 + sin(t * 2.9 + px.x * 0.031) * 0.2 + gust * (0.8 + 0.3 * sin(t * 9.0 + px.y * 0.05));
	off += a.r * 8.0 * vec2(sway, 0.35 * sin(t * 1.9 + px.x * 0.02));
	off.x += a.g * 1.6 * sin(px.y * 0.09 - t * 3.0);
	off.y += a.g * 1.2 * sin(px.x * 0.07 + t * 2.1);
	vec2 q = px - off;
	if (spin.z > 0.0) {
		vec2 c = q - spin.xy;
		if (dot(c, c) < spin.z * spin.z) {
			float an = t * spin.w;
			q = spin.xy + mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an))) * c;
		}
	}
	vec2 flow = (b.rg - vec2(128.0 / 255.0)) * 2.0 * 40.0;
	vec3 col;
	if (dot(flow, flow) > 0.6) {
		float rate = abs(flow.x) >= abs(flow.y) ? 0.09 : 0.9;       // sideways: clouds; up and down: fire and slime
		float p1 = fract(t * rate);
		float p2 = fract(p1 + 0.5);
		vec3 c1 = texture(TEXTURE, (q - flow * (p1 - 0.5)) / size).rgb;
		vec3 c2 = texture(TEXTURE, (q - flow * (p2 - 0.5)) / size).rgb;
		col = mix(c1, c2, abs(p1 * 2.0 - 1.0));
	} else {
		col = texture(TEXTURE, q / size).rgb;
	}
	if (a.g > 0.02) {
		float n = noise(vec2(px.x * 0.10, px.y * 0.045 - t * 1.5)) * 0.6 + noise(vec2(px.x * 0.05 + t * 0.4, px.y * 0.12)) * 0.4;
		col += a.g * (vec3(0.30, 0.34, 0.10) * smoothstep(0.55, 0.85, n) + vec3(-0.05, -0.06, 0.0) * smoothstep(0.45, 0.2, n));
	}
	if (a.b > 0.01) {
		int id = clamp(int(b.b * 255.0 / 16.0), 0, 15);
		col *= 1.0 + a.b * (lamp[id] - 1.0);
	}
	for (int i = 0; i < 2; i++) {
		vec4 r = shine[i];
		if (r.z > r.x && px.x > r.x && px.x < r.z && px.y > r.y && px.y < r.w) {
			float run = fract(t * 0.22 + float(i) * 0.37) * 3.2;
			float x = (px.x - r.x + (px.y - r.y) * 0.5) / (r.z - r.x);
			float band = smoothstep(0.09, 0.0, abs(x - run));
			col += band * 0.55 * smoothstep(0.35, 0.8, max(col.r, max(col.g, col.b)));
		}
	}
	COLOR = vec4(col * dim, 1.0);
	COLOR.rgb *= tint;
}
