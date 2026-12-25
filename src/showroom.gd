## The season pass as a ribbon of big cards that follows the finger, and the showroom: any skin, weapon or hero in
## full size. A weapon turns under the finger; the hero runs, shoots and cuts in what is looked at.
## screens.gd asks it for buttons (layout_*), pictures (draw_*) and reactions (act_*).
extends RefCounted

const Words := preload("res://src/words.gd")

const HeroCast := preload("res://src/hero_cast.gd")
const Solid := preload("res://src/solid.gd")
const ART := "res://assets/ui/art/"
const GOLD := Color(1.0, 0.82, 0.23)
const DIM := Color(1, 1, 1, 0.72)
const CARD := Vector2(236, 204)
const STEP := 250.0
const FROM_X := 330.0           # the ribbon starts here; the main prize stands on the left
const ROW_Y := [96.0, 372.0]
## What the hero shows in the showroom.
const ACTS := [["idle", "СТОИТ"], ["run", "БЕЖИТ"], ["fire", "СТРЕЛЯЕТ"], ["blade", "РУБИТ"]]

var ui: Control
var main: Node3D
var screens: RefCounted
# the ribbon
var scroll := 0.0
var speed := 0.0
var held := false
var aim := -1.0                 # where the row slides to by itself, below 0 nowhere
# the showroom
var id := ""                    # a key of tuning.skins, a weapon or a hero of meta.json
var back := "pass"
var list: Array = []            # what the arrows leaf through
var on_hero := false
var doing := "idle"
var yaw := 0.0
var yaw_v := 0.0
var tilt := 0.0
var idle_t := 9.0               # s since the finger last turned it
var _cast: Node3D
var _cast_key := ""
var _shot := 0.0
var _burst := 0.0
var _count := 0                 # shots so far: the pieces take turns
var _fly: Array = []            # rounds in the air on the stage
var _solid: SubViewport         # the stand on which weapons turn


# ---------------------------------------------------------------- the finger
## What a finger put down at p drags: "scroll", "spin" or nothing.
func grabs(p: Vector2) -> String:
	if screens.spire.grabs(p):
		return "climb"
	if main.mode == "pass" and p.x > FROM_X - 10.0 and p.y > 84.0 and p.y < 632.0:
		return "scroll"
	if main.mode == "missions" and p.y > 116.0 and p.y < 478.0 and reach() > 0.0:
		return "scroll"
	if main.mode == "preview" and p.y > 90.0 and p.y < 560.0 and p.x < 900.0:
		return "spin"
	return ""


func drag(what: String, by: Vector2, dt: float) -> void:
	if what == "climb":
		screens.spire.drag(by, dt)
		return
	if what == "scroll":
		scroll -= by.x
		speed = lerpf(speed, -by.x / maxf(dt, 0.004), 0.4)
		held = true
		aim = -1.0
	else:
		yaw += by.x * 0.011
		yaw_v = lerpf(yaw_v, by.x * 0.011 / maxf(dt, 0.004), 0.4)
		tilt = clampf(tilt + by.y * 0.006, -0.9, 0.9)
		idle_t = 0.0
		held = true


func let_go() -> void:
	screens.spire.held = false
	held = false


## How far the ribbon can go.
func reach() -> float:
	if main.mode == "missions":                 # the modes all fit on the screen
		return _spare(screens.chapter().get("missions", []).size())
	return maxf(0.0, main.meta.d["pass"].tiers.size() * STEP + 30.0 - (1280.0 + ui._ox - FROM_X))


func _spare(n: int) -> float:
	return maxf(0.0, n * screens.CARD_STEP - 12.0 - (1232.0 + ui._ox * 2.0))


## Where the first of n cards of a location stands now.
func cards_from(n: int) -> float:
	return 24.0 - ui._ox - scroll if _spare(n) > 0.0 else 640.0 - (n * screens.CARD_STEP - 12.0) * 0.5


## Slides card i to the middle, at once or smoothly.
func centre_card(i: int, n: int, at_once := false) -> void:
	aim = clampf((i + 0.5) * screens.CARD_STEP - 640.0 - ui._ox + 18.0, 0.0, _spare(n))
	speed = 0.0
	if at_once:
		scroll = aim
		aim = -1.0


## Opens the ribbon at the level the player has now.
func open_pass() -> void:
	speed = 0.0
	scroll = clampf((main.meta.tier() - 1) * STEP, 0.0, reach())


func tick(dt: float) -> void:
	if not held:
		if aim >= 0.0:
			scroll = lerpf(scroll, aim, minf(1.0, dt * 9.0))
			if absf(scroll - aim) < 0.5:
				aim = -1.0
		scroll += speed * dt
		speed *= exp(-dt * 3.6)
		var end := clampf(scroll, 0.0, reach())
		if end != scroll:
			scroll = lerpf(scroll, end, minf(1.0, dt * 12.0))
			speed *= exp(-dt * 14.0)
		yaw += yaw_v * dt
		yaw_v *= exp(-dt * 2.2)
		idle_t += dt
		if idle_t > 2.5:                          # nobody turns it: it comes back and sways by itself
			var home: float = roundf(yaw / TAU) * TAU + 0.45 * sin(ui._t * 0.9)
			yaw = lerpf(yaw, home, minf(1.0, dt * 2.0))
			tilt = lerpf(tilt, 0.06 * sin(ui._t * 0.7), minf(1.0, dt * 2.0))
	else:
		scroll = clampf(scroll, -90.0, reach() + 90.0)


# ---------------------------------------------------------------- pictures
## The big picture of a skin or weapon; null when there is none.
func art(what: String) -> Texture2D:
	return ui._maybe(ART + what + ".webp")


## A weapon seen from the side with a real thickness: turn 0 = its face, PI = its back.
func _weapon(what: String, c: Vector2, box: Vector2, turn: float, lean: float, tint := Color.WHITE) -> void:
	var t := art(what)
	if t == null:
		ui._pic(what, c, box * 0.8, tint)
		return
	var k := minf(box.x / t.get_width(), box.y / t.get_height())
	var sx := cos(turn)
	var thick := 0.075 * box.x * sin(turn)
	var n := 1 if absf(sin(turn)) < 0.03 else 19
	for i in range(n):
		var z := 1.0 if n == 1 else lerpf(-1.0, 1.0, i / 18.0) * (1.0 if sx >= 0.0 else -1.0)
		var face := i == n - 1
		var col := tint if face else Color(tint.r * 0.5, tint.g * 0.44, tint.b * 0.58, tint.a)
		ui.draw_set_transform_matrix(ui._base() * Transform2D(0.0, c + Vector2(z * thick * 0.5 if n > 1 else 0.0, 0.0)) * Transform2D(lean, Vector2.ONE, 0.0, Vector2.ZERO) * Transform2D(0.0, Vector2(k * (sx if absf(sx) > 0.05 else 0.05), k), 0.0, Vector2.ZERO))
		ui.draw_texture(t, -t.get_size() * 0.5, col)
	ui._pop()


## The hero with this look, weapon and skin, drawn into the menu, feet at `foot`, h px tall.
func _hero(look: String, weapon: String, foot: Vector2, h: float, what: String, dt: float) -> void:
	var key := look + "/" + weapon
	if _cast_key != key:
		if _cast != null:
			_cast.free()
		_cast = HeroCast.new()
		_cast.setup(look, float(main.tuning.hero.height) * float(_wearer().tall))
		_cast_key = key
	if what == "blade" or weapon.begins_with("katana"):
		_cast.hold("")
		_cast.hold_blade(weapon if weapon.begins_with("katana") else "katana")
	else:
		_cast.hold_blade("")
		_cast.hold(weapon)
	_shot += dt
	_cast.aim = 1.0 if what == "fire" else 0.0
	var shine := 0.0
	if what in ["fire", "blade"] and weapon.begins_with("katana") or what == "blade":
		var u := fmod(_shot, 0.95) / 0.42
		if fmod(_shot, 0.95) < dt + 0.0001:
			main.shot_voice("katana", weapon if weapon.begins_with("katana") else "katana", 1.0, -3.0)
		_cast.blade_up = fmod(_shot, 1.9) > 0.95
		_cast.cut = clampf(u, 0.0, 1.0)
	elif what == "fire":
		var gun := weapon.get_slice("_", 0)
		var every := maxf(0.07, float(main.tuning[gun].rate))
		_burst += dt
		var pause := every < 0.2 and fmod(_burst, 2.1) > 1.2      # quick guns speak in bursts
		if _shot > every and not pause:
			_shot = 0.0
			_cast.fired()
			_cast.solve()
			main.shot_voice(gun, weapon, 1.0, -4.0)
			_let_fly(gun, weapon, foot, h / float(main.tuning.hero.height))
		shine = maxf(0.0, 1.0 - _shot / 0.07) if not gun in ["flamer", "tesla"] else 0.0
	else:
		_cast.cut = 1.0
	var half := int(_cast.phase * 2.0)
	_cast.tick(dt, what == "run", 3.75 * dt if what == "run" else 0.0)
	if what == "run" and int(_cast.phase * 2.0) != half:
		main.sfx.play("step", 1.0, -8.0)
	var s: float = h / float(main.tuning.hero.height)
	ui.draw_texture_rect(ui.Living.puff(), Rect2(foot + Vector2(-h * 0.34, -h * 0.05), Vector2(h * 0.68, h * 0.1)), false, Color(0, 0, 0, 0.7))
	for p in _cast.pictures():
		if p == null:
			continue
		var m: Transform3D = p[2]
		ui.draw_set_transform_matrix(ui._base() * Transform2D(Vector2(m.basis.x.x, -m.basis.x.y) * s, Vector2(-m.basis.y.x, m.basis.y.y) * s, foot + Vector2(m.origin.x, -m.origin.y) * s))
		if p.size() < 4:
			ui.draw_texture_rect_region(p[0], Rect2(0, 0, 1, 1), p[1])
			continue
		var part: Rect2 = p[1]
		var sheet: Vector2 = p[0].get_size()
		for piece: PackedVector2Array in p[3]:
			var uv := PackedVector2Array()
			for q in piece:
				uv.append((part.position + q * part.size) / sheet)
			ui.draw_colored_polygon(piece, Color.WHITE, uv, p[0])
	ui._pop()
	var st: Dictionary = main.Shots.style(weapon)
	var glow := Color(st.get("glow", "#ffbf45"))
	if shine > 0.0:
		var at: Vector2 = foot + Vector2(_cast.muzzle.x, -_cast.muzzle.y) * s
		ui.draw_texture_rect(ui.Living.soft_dot(), Rect2(at - Vector2(80, 60), Vector2(190, 120)), false, Color(glow, shine))
		var star := PackedVector2Array()              # a ragged flash in the colour of the weapon
		for i in range(10):
			star.append(at + Vector2(16, 0) + Vector2.from_angle(TAU * i / 10.0) * Vector2(1.7, 1.0) * ((34.0 if i % 2 == 0 else 12.0) * (0.6 + 0.4 * shine)))
		ui.draw_colored_polygon(star, Color(glow.lerp(Color.WHITE, 0.65), shine))
	var u2 := fmod(_shot, 0.95) / 0.42
	if (what == "blade" or what == "fire" and weapon.begins_with("katana")) and u2 > 0.2 and u2 < 1.1:
		_swish(foot + Vector2(h * 0.12, -h * 0.5), h * 0.62, (u2 - 0.2) / 0.9, _cast.blade_up, Color(st.get("glow", "#ff4a4a")))
	_fly_draw(dt)


## One pull of the trigger on the stage: what leaves the barrel looks like what this weapon shoots in a fight.
func _let_fly(gun: String, weapon: String, foot: Vector2, s: float) -> void:
	var st: Dictionary = main.Shots.style(weapon)
	var at: Vector2 = foot + Vector2(_cast.muzzle.x, -_cast.muzzle.y) * s
	var mist: Array = st.get("mist", ["#ff8a1a", "#ffd27a"])
	if gun == "tesla":
		_fly.append({"kind": "arc", "at": at, "t": 0.0, "life": 0.2, "seed": randi() % 1000, "col": Color(st.glow)})
		return
	var bits: Array = st.get("bits", [])
	var n := 5 if gun == "shotgun" else 1
	for i in range(n):
		var up := randf_range(-0.03, 0.03) + ((i - 2) * 0.09 if n > 1 else 0.0)
		var f := {"kind": "round", "at": at, "v": Vector2(1500.0, 1500.0 * up), "t": 0.0, "life": 0.5, "col": Color(st.get("glow", "#ffbf45")), "mist": Color(mist[i % mist.size()]), "bit": -1, "size": 26.0, "turn": randf() * TAU, "spin": 0.0}
		if gun == "flamer":
			f.merge({"kind": "puff", "v": Vector2(randf_range(520, 700), randf_range(-70, 50)), "life": 0.55, "size": 54.0}, true)
		elif gun == "plasma":
			f.merge({"kind": "orb", "v": Vector2(900, 0), "life": 0.7, "size": 30.0 if weapon == "plasma" else 44.0}, true)
		elif not bits.is_empty():
			f.merge({"v": Vector2(1000.0, 1000.0 * up), "life": 0.7, "bit": int(bits[(_count + i) % bits.size()]), "size": 46.0 if gun in ["pistol", "shotgun"] else 40.0, "spin": randf_range(6.0, 11.0)}, true)
		_fly.append(f)
	_count += 1


## Everything that is in the air on the stage; it is gone before it reaches the board on the right.
func _fly_draw(dt: float) -> void:
	var keep: Array = []
	for f in _fly:
		f.t += dt
		if f.t >= f.life or f.kind != "arc" and f.at.x > 880.0:
			continue
		keep.append(f)
		if f.kind == "arc":
			for k in range(3):
				var p := PackedVector2Array([f.at])
				for i in range(1, 9):
					p.append(f.at + Vector2(i * 34.0, sin(f.seed * 1.7 + i * 12.9 + k * 4.1 + int(f.t * 40.0) * 7.7) * 30.0 * minf(1.0, i * 0.5)))
				ui.draw_polyline(p, Color(f.col, 0.5 * (1.0 - f.t / f.life)), 12.0 - k * 3.0)
				ui.draw_polyline(p, Color(1, 1, 1, 1.0 - f.t / f.life), 3.0)
			continue
		f.at += f.v * dt
		var a: float = minf(1.0, (880.0 - f.at.x) / 90.0) * minf(1.0, (f.life - f.t) * 6.0)
		var z: float = f.size
		if f.kind == "puff":
			z *= 0.6 + 2.6 * f.t / f.life
			ui.draw_texture_rect(ui.Living.puff(), Rect2(f.at - Vector2(z, z) * 0.5, Vector2(z, z)), false, Color(f.mist.lerp(Color(0.25, 0.08, 0.08), f.t / f.life), a * 0.75))
			ui.draw_texture_rect(ui.Living.soft_dot(), Rect2(f.at - Vector2(z, z) * 0.35, Vector2(z, z) * 0.7), false, Color(1.0, 0.85, 0.45, a * (1.0 - f.t / f.life)))
			continue
		for i in range(5):                             # the trail
			var q := z * (0.95 - i * 0.13)
			ui.draw_texture_rect(ui.Living.soft_dot(), Rect2(f.at - f.v * 0.013 * i - Vector2(q, q) * 0.5, Vector2(q, q)), false, Color(f.mist, a * (0.55 - i * 0.1)))
		if f.bit >= 0:
			ui.draw_set_transform_matrix(ui._base() * Transform2D(f.turn + f.t * f.spin if not f.bit in [6, 14] else 0.0, f.at))
			ui.draw_texture_rect(main.Shots.bit(f.bit), Rect2(-Vector2(z, z) * 0.5, Vector2(z, z)), false, Color(1, 1, 1, a))
			ui._pop()
		elif f.kind == "orb":
			ui.draw_circle(f.at, z * 0.42, Color(f.col, a))
			ui.draw_circle(f.at, z * 0.24, Color(1, 1, 1, a))
		else:
			ui.draw_line(f.at - f.v * 0.035, f.at, Color(f.col, a), 7.0)
			ui.draw_line(f.at - f.v * 0.02, f.at, Color(1.0, 0.97, 0.85, a), 3.5)
	_fly = keep


## The wide bright trail of a sword.
func _swish(c: Vector2, r: float, u: float, up: bool, col: Color) -> void:
	var from := -1.9
	var to := 0.95
	if up:
		from = 1.0
		to = -1.9
	var head := lerpf(from, to, minf(1.0, u * 1.7))
	var tail := lerpf(from, to, clampf(u * 1.7 - 0.75, 0.0, 1.0))
	if absf(head - tail) < 0.05:
		return
	var a := clampf((1.0 - u) * 2.2, 0.0, 1.0)
	for i in range(14):
		var p := lerpf(tail, head, i / 14.0)
		var q := lerpf(tail, head, (i + 1) / 14.0)
		var w0 := i / 14.0
		var w1 := (i + 1) / 14.0
		for ring in [[0.34, col, 0.55], [0.09, Color.WHITE, 0.9]]:
			var pts := PackedVector2Array([c + Vector2.from_angle(p) * r, c + Vector2.from_angle(q) * r, c + Vector2.from_angle(q) * r * (1.0 - ring[0] * w1), c + Vector2.from_angle(p) * r * (1.0 - ring[0] * w0 - 0.002)])
			ui.draw_colored_polygon(pts, Color(ring[1], a * ring[2] * w1))


## A soft stage light in the colour of the thing shown.
func _stage(c: Vector2, r: float, col: Color) -> void:
	for i in range(9):
		var a: float = ui._t * 0.12 + i * TAU / 9.0
		var v := Vector2.from_angle(a)
		var w := v.orthogonal() * r * 0.16
		ui.draw_polygon(PackedVector2Array([c, c + v * r * 1.5 + w, c + v * r * 1.5 - w]), PackedColorArray([Color(col, 0.26), Color(col, 0.0), Color(col, 0.0)]))
	ui.draw_texture_rect(ui.Living.soft_dot(), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col, 0.42))


func glow_of(what: String) -> Color:
	return Color(String(main.tuning.skins.get(what, {}).get("glow", "#7a5cff")))


# ---------------------------------------------------------------- the pass
func _tier_of(what: String) -> int:
	var tiers: Array = main.meta.d["pass"].tiers
	for i in range(tiers.size()):
		if tiers[i].free.get("skin", "") == what or tiers[i].gold.get("skin", "") == what:
			return i + 1
	return 0


## Every skin and hero of the season, in the order of the levels.
func prizes() -> Array:
	var out: Array = []
	for t in main.meta.d["pass"].tiers:
		for r in [t.free, t.gold]:
			if r.has("skin"):
				out.append(r.skin)
			elif r.has("hero"):
				out.append(r.hero)
	return out


## The framed picture of the main prize, from the safe edge of the phone to the ribbon.
func _prize() -> Rect2:
	return Rect2(10.0 - ui._ox, 92, FROM_X - 28.0 + ui._ox, 540)


## Cards that leave to the left grow small at the edge of the ribbon instead of sliding under the picture.
func _shrunk(x: float) -> float:
	return clampf(1.0 - (FROM_X - x) / CARD.x, 0.0, 1.0)


func layout_pass(L: Dictionary) -> void:
	var p: Dictionary = main.meta.d["pass"]
	L["main_prize"] = screens._b(_prize().get_center().x - 135, 548, 270, 66, Words.t("СМОТРЕТЬ"), "violet", {"ic": "aim", "size": 24})
	if main.meta.pass_waiting():
		L["take_pass"] = screens._b(330, 640, 290, 74, Words.t("ЗАБРАТЬ ВСЁ"), "gold", {"size": 26})
	if not main.meta.s.gold:
		L["gold_usd"] = screens._b(890, 640, 360, 74, Words.t("ЗОЛОТОЙ  ") + screens.usd(p.usd), "gold", {"ic": "badge", "size": 27})
	for i in range(p.tiers.size()):
		var x := FROM_X + 10.0 + i * STEP - scroll
		var k := _shrunk(x)
		if k < 0.12 or x > 1290.0 + ui._ox:
			continue
		for row in range(2):
			L["tier_%d_%d" % [i, row]] = {"rect": Rect2(Vector2(x + CARD.x * (1.0 - k), ROW_Y[row] + CARD.y * (1.0 - k) * 0.5), CARD * k), "small": k, "label": "", "col": Color.WHITE, "tier": [i, row]}


func act_pass() -> void:
	if ui.consume("main_prize"):
		look(String(main.meta.d["pass"].main), "pass", prizes())
		return
	for i in range(main.meta.d["pass"].tiers.size()):
		for row in range(2):
			if ui.consume("tier_%d_%d" % [i, row]):
				var t: Dictionary = main.meta.d["pass"].tiers[i]
				var r: Dictionary = t.gold if row == 1 else t.free
				if r.has("skin") or r.has("hero"):
					look(r.get("skin", r.get("hero", "")), "pass", prizes())
				elif row == 1 and not main.meta.s.gold:
					screens.say(Words.t("Нужен золотой пропуск"), false)
				elif i >= main.meta.tier():
					screens.say(Words.t("Откроется на уровне %d") % (i + 1), false)
				elif main.meta.pass_waiting():
					screens.take_pass()
				return


func draw_pass() -> void:
	var p: Dictionary = main.meta.d["pass"]
	var s: Dictionary = main.meta.s
	var tier: int = main.meta.tier()
	var need := int(p.tier_xp)
	ui._veil(0.62)
	var y0 := 336.0                                  # the road between the two rows
	var n: int = p.tiers.size()
	var xa := FROM_X + 10.0 + CARD.x * 0.5 - scroll
	var x0 := maxf(xa, FROM_X + 6.0)
	ui._pill(Rect2(x0, y0 - 7, maxf(14.0, xa + STEP * (n - 1) - x0), 14), Color(0.08, 0.05, 0.17))
	var done := clampf(tier - 1 + float(int(s.pass_xp) % need) / need, 0.0, n - 1.0) if tier > 0 else 0.0
	if xa + STEP * done > x0:
		ui._pill(Rect2(x0, y0 - 5, maxf(10.0, xa + STEP * done - x0), 10), Color(0.35, 0.6, 1.0))
	var L: Dictionary = screens.layout()
	for k in L:
		if L[k].has("tier"):
			_card(k, L[k], tier)
	for i in range(n):
		var c := Vector2(xa + i * STEP, y0)
		var k := clampf((c.x - FROM_X) / 30.0, 0.0, 1.0)
		if k < 0.2 or c.x > 1330.0 + ui._ox:
			continue
		ui._disc("disc_gold" if i < tier else "ring", c, 25.0 * k)
		ui._text(str(i + 1), c + Vector2(0, 8 * k), int(22 * k), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var box := _prize()
	var mid := box.get_center().x
	ui._frame("slot_on", box, Color(1.0, 0.9, 0.55))
	var inner := box.grow(-13.0)
	var big: Texture2D = art(p.main)
	if big != null:
		ui._crop(big, inner, 0.5, 26.0, 0.12)
	_shade(inner, 26.0, 250.0)
	var whose: String = main.meta.hero(main.tuning.skins[p.main].get("who", "vesper")).name
	ui._fit(Words.t("ГЛАВНЫЙ ПРИЗ · СКИН ") + whose.to_upper(), Vector2(mid, 494), 19, inner.size.x - 64, GOLD)
	ui._fit(_name(p.main), Vector2(mid, 534), 36, 270, Color.WHITE)
	ui._frame("violet", Rect2(346, 10, 240, 64))
	ui._fit(Words.t("ПРОПУСК"), Vector2(466, 52), 32, 172, Color.WHITE)
	ui._gauge(Rect2(mid - 150, 14, 300, 50), 1.0 if tier >= n else float(int(s.pass_xp) % need) / need, Color(0.35, 0.6, 1.0))
	ui._text(Words.t("Уровень %d  ·  %s") % [tier, Words.t("МАКС") if tier >= n else "%d/%d" % [int(s.pass_xp) % need, need]], Vector2(mid, 47), 19, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	if s.gold:
		ui._text(Words.t("Золотой пропуск открыт"), Vector2(1240, 686), 24, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	ui._text(Words.t("Сезон %d") % main.meta.season_of(main.day), Vector2(777, 672), 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	ui._text(Words.t("осталось дней: %d") % main.meta.season_left(main.day), Vector2(777, 698), 18, DIM, HORIZONTAL_ALIGNMENT_CENTER)


## Darkens the lower `h` px of a rounded picture, for the words on it.
func _shade(r: Rect2, rad: float, h: float) -> void:
	var pts := PackedVector2Array([Vector2(r.position.x, r.end.y - h), Vector2(r.end.x, r.end.y - h)])
	for q in range(2):
		for i in range(7):
			var c := Vector2(r.end.x - rad if q == 0 else r.position.x + rad, r.end.y - rad)
			pts.append(c + Vector2.from_angle((q + i / 6.0) * PI * 0.5) * rad)
	var cols := PackedColorArray()
	for v in pts:
		cols.append(Color(0.05, 0.025, 0.11, clampf((v.y - r.end.y + h) / (h * 0.7), 0.0, 1.0) * 0.92))
	ui.draw_polygon(pts, cols)


func _card(k: String, b: Dictionary, tier: int) -> void:
	var small: float = b.small
	var r := Rect2(b.rect.get_center() - CARD * 0.5, CARD)      # drawn full size, scaled as a whole
	var i: int = b.tier[0]
	var gold: bool = b.tier[1] == 1
	var s: Dictionary = main.meta.s
	var t: Dictionary = main.meta.d["pass"].tiers[i]
	var rw: Dictionary = t.gold if gold else t.free
	var got: bool = (s.pass_gold if gold else s.pass_free).get(i, false)
	var locked: bool = gold and not s.gold
	var ready: bool = i < tier and not got and not locked
	ui._push(r.get_center(), small * ui._btn_scale(k) * (1.0 + (0.012 * sin(ui._t * 5.0) if ready else 0.0)))
	var what: String = rw.get("skin", rw.get("hero", ""))
	var inner := r.grow(-13.0)
	if ready:
		ui._pill(r.grow(-6.0), Color(0, 0, 0, 0.01), 30.0, 0.0, GOLD, 22.0)
	ui._frame("slot_on" if ready else "slot", r, Color(1.0, 0.9, 0.55) if gold and not ready else Color.WHITE)
	var c := Vector2(r.get_center().x, r.position.y + 88)
	if what != "":
		var big := art(what)
		var worn: bool = main.tuning.skins.get(what, {}).get("item", "hero") == "hero"
		if big != null and worn:
			ui._crop(big, inner, 0.5, 24.0, 0.12)
		else:
			var g := glow_of(what)
			ui._pill(inner, g.darkened(0.62), 24.0)
			ui.draw_texture_rect(ui.Living.soft_dot(), Rect2(c - Vector2(105, 82), Vector2(210, 164)), false, Color(g, 0.75))
			_weapon(what, c, Vector2(204, 110), 0.0, -0.16 + 0.03 * sin(ui._t * 1.5 + i))
			ui._push(r.get_center(), small * ui._btn_scale(k))
		ui._pill(Rect2(inner.position.x, r.end.y - 58, inner.size.x, 45), Color(0.05, 0.02, 0.12, 0.8), 20.0)
		ui._fit(_name(what), Vector2(c.x, r.end.y - 28), 23, inner.size.x - 24, Color.WHITE)
		if not got:
			ui._icon("aim", r.position + Vector2(36, 36), 15)
	else:
		var sort := "gems"
		for q in ["coins", "plans", "boost"]:
			if rw.has(q):
				sort = q
		var col: Color = {"gems": Color(0.2, 0.45, 1.0), "coins": Color(1.0, 0.62, 0.12), "plans": Color(0.1, 0.7, 0.75), "boost": Color(1.0, 0.35, 0.15)}[sort]
		ui._pill(inner, col.darkened(0.72), 24.0)
		ui.draw_texture_rect(ui.Living.soft_dot(), Rect2(c - Vector2(100, 82), Vector2(200, 164)), false, Color(col, 0.6))
		var pic := art(sort)
		if pic != null:
			var q := minf(170.0 / pic.get_width(), 124.0 / pic.get_height())
			ui._note_in("pic", pic, Rect2(c - pic.get_size() * q * 0.5, pic.get_size() * q))
			ui.draw_texture_rect(pic, Rect2(c - pic.get_size() * q * 0.5, pic.get_size() * q), false)
		else:
			ui._icon({"gems": "gem", "coins": "coins", "plans": "wrench", "boost": "rate"}[sort], c, 46)
		ui._fit(ui.sum(int(rw[sort])) if sort in ["gems", "coins"] else {"plans": Words.t("ЧЕРТЁЖ x%d"), "boost": Words.t("x2 НА %d БОЯ")}[sort] % int(rw[sort]), Vector2(c.x, r.end.y - 26), 32 if sort in ["gems", "coins"] else 23, inner.size.x - 20, Color(0.6, 0.86, 1.0) if sort == "gems" else GOLD)
	if got:
		ui._pill(inner, Color(0.04, 0.02, 0.1, 0.62), 24.0)
		ui._icon("done", c, 34)
	elif locked:
		ui._lock(r.position + Vector2(r.size.x - 38, 38), 15)
	elif i >= tier:
		ui._pill(inner, Color(0.04, 0.02, 0.1, 0.28), 24.0)
	ui._pop()


func _name(what: String) -> String:
	if main.tuning.skins.has(what):
		return main.tuning.skins[what].name
	for h in main.meta.d.heroes:
		if h.id == what:
			return h.name
	return Words.t(main.ITEM_NAMES.get(what, what))


# ---------------------------------------------------------------- the showroom
## Shows one thing in full size; `among` = what the arrows leaf through.
func look(what: String, from: String, among: Array = []) -> void:
	id = what
	back = from
	list = among if among.has(what) else [what]
	on_hero = false
	doing = "idle"
	yaw = -0.9
	yaw_v = 0.0
	tilt = 0.0
	idle_t = 9.0
	main.mode = "preview"


## What is looked at: "hero" for a costume or a hero, otherwise the weapon it belongs to.
func item() -> String:
	if main.tuning.skins.has(id):
		return main.tuning.skins[id].item
	return id if main.ITEM_NAMES.has(id) else "hero"


## Can the hero show this thing in the hands? Grenades and armour are only looked at.
func holdable() -> bool:
	return item().begins_with("katana") or HeroCast.spec().has(id) or HeroCast.spec().has(item())


func layout_show(L: Dictionary) -> void:
	var worn := item() == "hero"
	if worn or holdable():
		L["show_a"] = screens._b(330, 640, 230, 74, Words.t("АРТ") if worn else Words.t("ОРУЖИЕ"), "gold" if not on_hero else "grey", {"size": 25})
		L["show_b"] = screens._b(570, 640, 250, 74, Words.t("В ИГРЕ") if worn else Words.t("НА ГЕРОЕ"), "gold" if on_hero else "grey", {"size": 25})
	if list.size() > 1:
		L["show_prev"] = screens._b(34 - ui._ox * 0.6, 290, 84, 84, "", "grey", {"arrow": -1.0})
		L["show_next"] = screens._b(800, 290, 84, 84, "", "grey", {"arrow": 1.0})
	if on_hero:
		for i in range(ACTS.size()):
			if ACTS[i][0] == "blade" and not worn:
				continue
			L["do_" + ACTS[i][0]] = screens._b(940, 250 + i * 74, 280, 66, Words.t("РУБИТ" if ACTS[i][0] == "fire" and item().begins_with("katana") else ACTS[i][1]), "violet" if doing == ACTS[i][0] else "grey", {"size": 23})
	var st := _state()
	if st[0] != "":
		L["wear"] = screens._b(930, 634, 310, 80, (Words.t("КУПИТЬ  ") if st[0].begins_with("$") else "") + st[0], "gold" if st[2] else "grey", {"ic": st[1], "size": 26, "off": not st[2]})


## [label, icon, can be pressed] of the main button.
func _state() -> Array:
	if main.tuning.skins.has(id):
		if main.tuning.skins[id].has("pass") and not main.is_owned(id):
			return [Words.t("УРОВЕНЬ %d") % _tier_of(id) if back == "pass" else Words.t("В ПРОПУСКЕ"), "badge", false]
		return screens._skin_state(id)
	return ["", "", false]


func act_show() -> void:
	if ui.consume("show_a"):
		on_hero = false
	if ui.consume("show_b"):
		on_hero = true
		doing = "run" if item() == "hero" else "fire"
	for a in ACTS:
		if ui.consume("do_" + a[0]):
			doing = a[0]
			_shot = 0.0
	for d in [["show_prev", -1], ["show_next", 1]]:
		if ui.consume(d[0]):
			id = list[(list.find(id) + d[1] + list.size()) % list.size()]
			yaw = -0.9 * d[1]
			idle_t = 9.0
	if ui.consume("wear"):
		if not main.tuning.skins.has(id):
			return
		if not _state()[2]:
			screens.say(Words.t("Награда золотого пропуска") if main.tuning.skins[id].has("pass") else Words.t("Вернётся в магазин в другой день"), false)
		elif not main.is_owned(id):
			screens.buy_skin(id, screens.offer_price(id) if id == screens.offer() else float(main.tuning.skins[id].usd))
		elif main.armory_act(id):
			screens.say(Words.t("Надето") if main.skin.get(main.slot_of(id), "") == id else Words.t("Снято"))


func draw_show() -> void:
	var dt: float = ui.get_process_delta_time()
	var worn := item() == "hero"
	var g := glow_of(id)
	ui._veil(0.8)
	var mid := Vector2(459, 330)
	_stage(mid, 330.0, g)
	if not on_hero:
		var come := clampf(ui._enter(0.0, 0.4), 0.0, 1.1)
		if worn:
			var big := art(id)
			var h := 540.0 * come
			if big != null:
				var w := minf(560.0, h * big.get_width() / big.get_height())
				var shift := sin(yaw) * 14.0
				ui._crop(big, Rect2(mid.x - w * 0.5 + shift, 356 - h * 0.5, w * lerpf(1.0, absf(cos(yaw)), 0.15), h), 0.5, 34.0)
				ui._pill(Rect2(mid.x - w * 0.5 + shift, 356 - h * 0.5, w * lerpf(1.0, absf(cos(yaw)), 0.15), h), Color(0, 0, 0, 0), 34.0, 5.0, g.lightened(0.3), 18.0)
			else:
				screens._portrait(_face(), Rect2(mid.x - 230, 110, 460, 460))
		else:
			var at := mid + Vector2(0, 8.0 * sin(ui._t * 1.6))
			if art(id) != null and Solid.has(id):
				if _solid == null:
					_solid = Solid.new()
					main.add_child(_solid)
				_solid.pose(id, yaw, tilt)
				var box := Vector2(1120, 640) * 0.72 * come
				ui.draw_texture_rect(_solid.get_texture(), Rect2(at - box * 0.5, box), false)
			else:
				_weapon(id, at, Vector2(700, 400) * come, yaw, -0.1 + tilt)
			ui._text(Words.t("Поверни пальцем"), Vector2(mid.x, 606), 19, Color(1, 1, 1, clampf(sin(ui._t * 2.0) * 0.3 + 0.5, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER)
	else:
		ui._oval(Vector2(mid.x, 580), Vector2(230, 34), Color(g, 0.8))
		var weapon: String = main.tuning.skins.get(id, main.meta.hero(id) if worn else {}).get("holds", "rifle")
		if not worn:
			weapon = screens.held_art(id)
		_hero(_look(), weapon, Vector2(mid.x, 582), 410.0, doing, dt)
	# what it is
	ui._frame("panel", Rect2(912, 92, 348, 140 if on_hero else 380))
	ui._fit(Words.t("«%s»") % _name(id) if main.tuning.skins.has(id) else _name(id), Vector2(1086, 150), 36, 300, Color.WHITE)
	ui._fit(_kind(), Vector2(1086, 184), 21, 300, g.lightened(0.45))
	if not on_hero:
		var h: Dictionary = {} if main.tuning.skins.has(id) or not worn else main.meta.hero(id)
		ui._para(main.tuning.skins.get(id, h).get("about", ""), Rect2(942, 206, 288, 100), 21, Color.WHITE, true)
		if h.has("perk"):
			ui._para(h.perk, Rect2(942, 306, 288, 64), 20, Color(0.5, 0.95, 0.9), true)
		var lv := _tier_of(id)
		if lv > 0:
			ui._para(Words.t("Награда сезона, уровень %d") % lv, Rect2(942, 372, 288, 60), 20, GOLD, true)


## What it is, in words: a costume of a hero, a skin of a weapon, or a hero with a trade of their own.
func _kind() -> String:
	if main.tuning.skins.has(id):
		return Words.t("Скин · ") + String(_wearer().name) if item() == "hero" else Words.t("Скин: ") + String(Words.t(main.ITEM_NAMES[item()]))
	return Words.t("Герой · ") + String(main.meta.hero(id).role) if item() == "hero" else Words.t("Оружие")


## The hero on the stage: the one looked at, or the one the costume was sewn for.
func _wearer() -> Dictionary:
	if item() != "hero":
		return main.meta.hero()                     # a weapon is tried on by whoever plays now
	return main.meta.hero(main.tuning.skins.get(id, {}).get("who", "vesper" if main.tuning.skins.has(id) else id))


func _face() -> String:
	for h in main.meta.d.heroes:
		if h.id == id:
			return h.face
	return "vesper"


## The set of poses the showroom puts on.
func _look() -> String:
	if item() != "hero":
		var worn: String = main.tuning.skins.get(main.costume(), {}).get("look", "")
		return main.packs.look(worn, String(_wearer().look)) if worn != "" else String(_wearer().look)
	var want: String = main.tuning.skins.get(id, {}).get("look", "")
	for h in main.meta.d.heroes:
		if h.id == id:
			want = h.look
	return main.packs.look(want, "hunter")
