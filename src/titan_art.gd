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


## The body hangs on the head: whatever the head does, bite, dodge or fall, the whole body does with it, the neck never opens.
func chest(h: RefCounted, clock: float) -> Vector2:
	return Vector2(float(h.head.x), float(h.head.y) - float(h.d.titan.high) + 0.06 * sin(clock * 1.6))


## How much nearer to us he is when he leans over the platform: head, body and shoulders grow together.
func near(h: RefCounted) -> float:
	return 1.0 + 0.07 * clampf(float(h.d.titan.high) - float(h.head.y), 0.0, 2.0)


## The height of something of the body that is `up` over the floor while he stands straight.
func _up(h: RefCounted, clock: float, up: float) -> float:
	return chest(h, clock).y + float(h.d.titan.high) + (up - float(h.d.titan.high)) * near(h)


func body(c: CanvasItem, l: Node2D, U: float, clock: float, h: RefCounted) -> void:
	var at := chest(h, clock) + Vector2(_jolt(h, clock) / U, 0.0)
	var tone := Color(String(h.b.tone))
	var hurt: float = float(h.head.hurt)
	var shade := Color(0.6, 0.57, 0.68).lerp(Color(1.0, 0.5, 0.45), 0.35 if h.fin > 0.0 else 0.0)
	if tex.has("torso"):
		var q: Dictionary = cut.torso
		var w: float = float(q.wide) * U * near(h)
		var size: Vector2 = tex.torso.get_size() * (w / tex.torso.get_size().x)
		c.draw_texture_rect(tex.torso, Rect2(l.at(at.x, _up(h, clock, float(q.top))) - Vector2(w * 0.5, 0.0), size), false, shade)
	else:
		var pts := PackedVector2Array()
		for p in [[-6.6, -0.5], [-6.4, 2.2], [-4.6, 3.6], [-1.6, 3.7], [0, 3.3], [1.6, 3.7], [4.6, 3.6], [6.4, 2.2], [6.6, -0.5]]:
			pts.append(l.at(at.x + p[0], at.y + p[1]))
		c.draw_colored_polygon(pts, tone.darkened(0.72))
		c.draw_polyline(pts, DARK, 12.0)
	_head(c, l, U, clock, h, tone, shade.lerp(Color(1.6, 1.3, 1.3), hurt * 0.5))


## The shiver of a hit, px: the whole giant feels it.
func _jolt(h: RefCounted, clock: float) -> float:
	return float(h.head.hurt) * 6.0 * sin(clock * 90.0)


func _head(c: CanvasItem, l: Node2D, U: float, clock: float, h: RefCounted, tone: Color, shade: Color) -> void:
	var p: Vector2 = l.at(h.head.x, float(h.head.y) + 0.06 * sin(clock * 1.6))
	var jolt := _jolt(h, clock)
	if tex.has("head"):
		var q: Dictionary = cut.head
		var which: String = "open" if float(h.head.jaw) > 0.35 else "hurt" if h.change > 0.0 or h.fin > 0.0 else "calm"
		var r: Array = q[which]
		var k: float = float(q.tall) * U / float(q.calm[3])
		var size := Vector2(float(r[2]), float(r[3])) * k
		c.draw_set_transform(p + Vector2(jolt, 0.0), 0.0, Vector2.ONE * near(h) * (1.0 + 0.02 * float(h.head.jaw)))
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


## The arm is one painting for every pose, from the shoulder ring to the finger tips: it is turned and a little stretched so that
## the hand is where it has to be and the ring sits on the shoulder. The rest is done by the body, which comes along.
func _whole_arm(c: CanvasItem, l: Node2D, U: float, clock: float, h: RefCounted, q: Dictionary, s: float, t: Vector2, to: Vector2, shade: Color) -> void:
	var a: Dictionary = cut.arm
	var pose := String(q.pose)
	match pose:
		"open": pose = "hold"
		"fist": pose = "raised" if float(q.y) > 2.6 else "smash"
		"flat": pose = "palm" if float(q.lie) > 0.0 else "sweep"
		_: pose = "stump"
	var r: Array = a[pose]
	var k: float = float(h.d.titan.arm) / float(a.tall) * U
	var flip := Vector2(-s, 1.0)
	var at: Array = cut.torso.arm
	var ring: Vector2 = l.at(t.x + s * float(at[0]) * near(h), _up(h, clock, float(cut.torso.top) + float(at[1])))
	var ring_px := Vector2(r[4], r[5])
	var hand_px := Vector2(r[6], r[7])
	var turn := 0.05 * sin(clock * 1.7 + s)
	var long := 1.0
	var along := 0.0
	var pin: Vector2 = ring_px
	var where: Vector2 = ring
	if pose != "stump":
		var bone := (ring_px - hand_px) * flip * k
		var want := ring - to
		turn = clampf(wrapf(want.angle() - bone.angle(), -PI, PI), -1.6, 1.6)
		long = clampf(want.length() / bone.length(), 0.6, 1.35)
		pin = hand_px
		along = bone.angle()
		where = to
	# an arm that comes at us is shorter, not thinner: it is squeezed along the bone only
	var press := Transform2D(along, Vector2.ZERO) * Transform2D(0.0, Vector2(long, maxf(long, lerpf(long, 1.0, 0.6))), 0.0, Vector2.ZERO) * Transform2D(-along, Vector2.ZERO)
	c.draw_set_transform_matrix(Transform2D(turn, where) * press * Transform2D(0.0, flip * k, 0.0, Vector2.ZERO))
	c.draw_texture_rect_region(tex.arm, Rect2(-pin, Vector2(r[2], r[3])), Rect2(r[0], r[1], r[2], r[3]), shade)
	c.draw_set_transform(Vector2.ZERO)
	if tex.has("pad"):
		var size: Vector2 = tex.pad.get_size() * (float(cut.pad.wide) * near(h) * U / float(tex.pad.get_size().x))
		c.draw_set_transform(ring, turn * 0.25, Vector2(-s, 1.0))
		c.draw_texture_rect(tex.pad, Rect2(-size * 0.5, size), false, shade.lerp(Color.WHITE, 0.35))
		c.draw_set_transform(Vector2.ZERO)


## The depth under the arena: it hides the floor of the place, the platform hangs over it.
func deep(c: CanvasItem, l: Node2D, U: float, clock: float, h: RefCounted) -> void:
	var tone := Color(String(h.b.tone))
	var dark := tone.lerp(Color(0.1, 0.08, 0.16), 0.75).darkened(0.72)
	var a: Vector2 = l.at(-9.0, 1.5)
	var b: Vector2 = l.at(float(h.d.titan.wide) + 9.0, 0.1)
	var low: float = l.at(0.0, -4.0).y
	c.draw_polygon(PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]), PackedColorArray([Color(dark, 0.0), Color(dark, 0.0), dark, dark]))
	c.draw_rect(Rect2(a.x, b.y, b.x - a.x, low - b.y), dark)
	for i in range(9):
		var x := fposmod(i * 3.7 + clock * (0.16 + 0.05 * (i % 3)), float(h.d.titan.wide) + 8.0) - 4.0
		c.draw_set_transform(l.at(x, -0.5 - 0.35 * (i % 3)), 0.0, Vector2(1.0, 0.36))
		l.Living.spot(c, Vector2.ZERO, 2.6 * U, Color(tone.darkened(0.6), 0.22))
	c.draw_set_transform(Vector2.ZERO)


## The hanging platform the hero stands on, as long as the arena; its middle piece is repeated.
func stage(c: CanvasItem, l: Node2D, U: float, h: RefCounted) -> void:
	if not tex.has("platform"):
		return
	var q: Dictionary = cut.platform
	var w := float(q.all[2])
	var tall := float(q.all[3])
	var a := float(q.again[0])
	var b := float(q.again[1])
	var room := float(h.d.titan.wide) + 1.4
	var n := maxi(0, roundi((room / float(h.d.titan.plank) - w) / (b - a)))
	var k := room / (w + n * (b - a)) * U
	var p: Vector2 = l.at(-0.7, 0.0) - Vector2(0.0, float(q.top) * k)
	var parts: Array = [[0.0, b]]
	for i in range(n):
		parts.append([a, b])
	parts.append([b, w])
	for part in parts:
		var size := Vector2(part[1] - part[0], tall)
		if part[0] == 0.0 or part[1] == w:             # the chains go on out of the picture
			var up := float(q.top) * 0.6
			c.draw_texture_rect_region(tex.platform, Rect2(p - Vector2(0.0, up * k - 1.0), Vector2(size.x, up) * k), Rect2(part[0], 0.0, size.x, up))
		c.draw_texture_rect_region(tex.platform, Rect2(p, size * k + Vector2(1.0, 0.0)), Rect2(part[0], 0.0, size.x, tall))
		p.x += size.x * k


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
	var big: float = 1.0 + 0.16 * clampf(1.0 - float(q.y) / 3.0, 0.0, 1.0)      # a hand on the floor is nearer to us
	var shade := Color.WHITE.lerp(Color(1.7, 1.3, 1.3), float(q.hurt) * 0.5)
	if q.lie > 0.0:
		shade = shade.lerp(Color(1.25, 1.2, 1.1), 0.5 + 0.5 * sin(clock * 9.0))
	if tex.has("arm"):
		_whole_arm(c, l, U, clock, h, q, s, t, to, shade)
		return
	var tone := Color(String(h.b.tone)).darkened(0.5) * shade
	var side := way.normalized().orthogonal() * U
	var bone := PackedVector2Array([to + side * 0.55 * big, from + side * 0.75, from - side * 0.75, to - side * 0.55 * big])
	c.draw_colored_polygon(bone, tone)
	bone.append(bone[0])
	c.draw_polyline(bone, DARK, 9.0)
	if q.pose == "stump":
		c.draw_circle(to, 0.62 * U, DARK)
		c.draw_circle(to, 0.5 * U, Color(0.55, 0.05, 0.1))
		return
	c.draw_circle(to, 1.0 * U * big, DARK)
	c.draw_circle(to, 0.9 * U * big, tone)
	for i in range(4):
		var f := to + Vector2((i - 1.5) * 0.5, 0.5 + 0.12 * sin(i * 2.0)) * U * big
		c.draw_circle(f, 0.33 * U, DARK)
		c.draw_circle(f, 0.25 * U, tone.lightened(0.15))
