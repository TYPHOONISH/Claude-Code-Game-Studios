## How a titan is put together: a torso behind the arena, a head that moves by itself, two arms reaching from the shoulders
## to wherever the hands are. Painted sheets (assets/sprites/titan/<id>_{torso,head,arm}.webp, cut by assets/data/titan.json)
## when they are there, plain shapes until then.
extends RefCounted

const DATA := "res://assets/data/titan.json"
const DARK := Color(0.05, 0.02, 0.07)

var id := ""
var cut := {}                   # the rectangles and anchors of this one's sheets
var tex := {}                   # part -> Texture2D


## Loads the pictures of titan `who`.
func take(who: String) -> void:
	if who == id:
		return
	id = who
	tex = {}
	cut = {}
	if FileAccess.file_exists(DATA):
		cut = JSON.parse_string(FileAccess.get_file_as_string(DATA)).get(who, {})
	for part in cut:
		var path := "res://assets/sprites/titan/%s_%s.webp" % [who, part]
		if ResourceLoader.exists(path):
			tex[part] = load(path)


## Forgets the pictures: they are big.
func drop() -> void:
	id = ""
	tex = {}


## Where the torso is now: it breathes, follows the head a little and bends down with it.
func chest(h: RefCounted, clock: float) -> Vector2:
	return Vector2(lerpf(h.mid(), float(h.head.x), 0.35), minf(0.0, (float(h.head.y) - float(h.d.titan.high)) * 0.55) + 0.05 * sin(clock * 1.6))


func body(c: CanvasItem, l: Node2D, U: float, clock: float, h: RefCounted) -> void:
	var at := chest(h, clock)
	var tone := Color(String(h.b.tone))
	var hurt: float = float(h.head.hurt)
	var shade := Color(0.6, 0.57, 0.68).lerp(Color(1.0, 0.5, 0.45), 0.35 if h.fin > 0.0 else 0.0)
	if tex.has("torso"):
		var q: Dictionary = cut.torso
		var w: float = float(q.wide) * U
		var size: Vector2 = tex.torso.get_size() * (w / tex.torso.get_size().x)
		c.draw_texture_rect(tex.torso, Rect2(l.at(at.x, at.y + float(q.top)) - Vector2(w * 0.5, 0.0), size), false, shade)
	else:
		var pts := PackedVector2Array()
		for p in [[-6.6, -0.5], [-6.4, 2.2], [-4.6, 3.6], [-1.6, 3.7], [0, 3.3], [1.6, 3.7], [4.6, 3.6], [6.4, 2.2], [6.6, -0.5]]:
			pts.append(l.at(at.x + p[0], at.y + p[1]))
		c.draw_colored_polygon(pts, tone.darkened(0.72))
		c.draw_polyline(pts, DARK, 12.0)
	_head(c, l, U, clock, h, tone, shade.lerp(Color(1.6, 1.3, 1.3), hurt * 0.5))


func _head(c: CanvasItem, l: Node2D, U: float, clock: float, h: RefCounted, tone: Color, shade: Color) -> void:
	var p: Vector2 = l.at(h.head.x, float(h.head.y) + 0.06 * sin(clock * 1.6 + 0.6))
	var jolt: float = float(h.head.hurt) * 6.0 * sin(clock * 90.0)
	if tex.has("head"):
		var q: Dictionary = cut.head
		var which: String = "open" if float(h.head.jaw) > 0.35 else "hurt" if h.change > 0.0 or h.fin > 0.0 else "calm"
		var r: Array = q[which]
		var k: float = float(q.tall) * U / float(q.calm[3])
		var size := Vector2(float(r[2]), float(r[3])) * k
		c.draw_set_transform(p + Vector2(jolt, 0.0), 0.03 * sin(clock * 1.1), Vector2.ONE * (1.0 + 0.04 * float(h.head.jaw)))
		c.draw_texture_rect_region(tex.head, Rect2(-size * 0.5, size), Rect2(r[0], r[1], r[2], r[3]), shade)
		c.draw_set_transform(Vector2.ZERO)
		return
	c.draw_set_transform(p + Vector2(jolt, 0.0), 0.0, Vector2(1.0, 1.1))
	c.draw_circle(Vector2.ZERO, 1.75 * U, DARK)
	c.draw_circle(Vector2.ZERO, 1.65 * U, tone.darkened(0.55))
	for s in [-1.0, 1.0]:
		c.draw_circle(Vector2(s * 0.65, -0.3) * U, 0.36 * U, DARK)
		c.draw_circle(Vector2(s * 0.65, -0.3) * U, 0.22 * U, tone.lightened(0.3))
	c.draw_circle(Vector2(0.0, 0.75) * U, (0.35 + 0.5 * float(h.head.jaw)) * U, DARK)
	c.draw_circle(Vector2(0.0, 0.8) * U, (0.15 + 0.4 * float(h.head.jaw)) * U, tone)
	c.draw_set_transform(Vector2.ZERO)


## One arm: the hand keeps its shape, the elbow stands up and out, the bones stretch only when the hand is too far.
func arm(c: CanvasItem, l: Node2D, U: float, clock: float, h: RefCounted, which: String) -> void:
	var s: float = h.side(which)
	var q: Dictionary = h.hands[which]
	var t := chest(h, clock)
	var free: float = 1.0 if float(q.lie) <= 0.0 else 0.0
	var from: Vector2 = l.at(t.x + s * 4.9, t.y + 3.0)
	var to: Vector2 = l.at(float(q.x), float(q.y) + free * 0.12 * sin(clock * 2.0 + s)) + Vector2(float(q.hurt) * 5.0 * sin(clock * 80.0), 0.0)
	var way := from - to
	var far := maxf(way.length(), 0.6 * U)
	var turn := way.angle() + PI * 0.5
	var near: float = 1.0 + 0.16 * clampf(1.0 - float(q.y) / 3.0, 0.0, 1.0)      # a hand on the floor is nearer to us
	var shade := Color.WHITE.lerp(Color(1.7, 1.3, 1.3), float(q.hurt) * 0.5)
	if q.lie > 0.0:
		shade = shade.lerp(Color(1.25, 1.2, 1.1), 0.5 + 0.5 * sin(clock * 9.0))
	if tex.has("arm"):
		var a: Dictionary = cut.arm
		var r: Array = a[q.pose]
		var k: float = float(a.wide) * U / float(a.open[2]) * near
		var wrist: float = float(r[4])                 # above it the picture may be stretched, below it is the hand
		var hand := Rect2(r[0], r[1] + wrist, r[2], r[3] - wrist)
		var bone := Rect2(r[0], r[1], r[2], wrist)
		var w: float = float(r[2]) * k
		var tall: float = hand.size.y * k
		var fore := bone.size.y * k + tall * 0.75     # from the elbow to the middle of the hand
		var upper := bone.size.y * k * 0.85
		from = l.at(t.x + s * float(cut.torso.get("arm", [5.6, 2.3])[0]), t.y + float(cut.torso.get("arm", [5.6, 2.3])[1]))
		var span := clampf(from.distance_to(to), 1.0, 9999.0)
		var over := maxf(1.0, span / (fore + upper) * 1.02)
		fore *= over
		upper *= over
		var on := clampf((span * span + upper * upper - fore * fore) / (2.0 * span), -upper, upper)
		var dir := (to - from) / span
		var out := Vector2(-dir.y, dir.x)
		if out.y > 0.0:
			out = -out
		var elbow := from + dir * on + out * sqrt(maxf(0.0, upper * upper - on * on))
		var up := from - elbow
		c.draw_set_transform(elbow, up.angle() - PI * 0.5, Vector2(-s, 1.0))
		var full: Array = a.open                       # the upper arm wears the sleeve of the forearm, darker
		var wide_up: float = float(full[2]) * k * 1.05
		c.draw_texture_rect_region(tex.arm, Rect2(-wide_up * 0.5, -wide_up * 0.12, wide_up, up.length() + wide_up * 0.2), Rect2(full[0], full[1], full[2], full[4]), Color(shade.r * 0.62, shade.g * 0.58, shade.b * 0.66))
		way = elbow - to
		far = way.length()
		turn = way.angle() + PI * 0.5
		c.draw_set_transform(to, turn, Vector2(-s, 1.0))
		c.draw_texture_rect_region(tex.arm, Rect2(-w * 0.5, -far, w, maxf(4.0, far - tall * 0.75 + 1.0)), bone, shade)
		c.draw_texture_rect_region(tex.arm, Rect2(-w * 0.5, -tall * 0.75, w, tall), hand, shade)
		c.draw_set_transform(Vector2.ZERO)
		return
	var tone := Color(String(h.b.tone)).darkened(0.5) * shade
	var side := way.normalized().orthogonal() * U
	var bone := PackedVector2Array([to + side * 0.55 * near, from + side * 0.75, from - side * 0.75, to - side * 0.55 * near])
	c.draw_colored_polygon(bone, tone)
	bone.append(bone[0])
	c.draw_polyline(bone, DARK, 9.0)
	if q.pose == "stump":
		c.draw_circle(to, 0.62 * U, DARK)
		c.draw_circle(to, 0.5 * U, Color(0.55, 0.05, 0.1))
		return
	c.draw_circle(to, 1.0 * U * near, DARK)
	c.draw_circle(to, 0.9 * U * near, tone)
	for i in range(4):
		var f := to + Vector2((i - 1.5) * 0.5, 0.5 + 0.12 * sin(i * 2.0)) * U * near
		c.draw_circle(f, 0.33 * U, DARK)
		c.draw_circle(f, 0.25 * U, tone.lightened(0.15))
