## The Tower as a building one climbs: thirty floors above each other behind lit windows, the finger drags it up and down,
## the hunter stands at the floor to be won next. Rules and rewards of the floors: src/arena.gd, assets/data/arena.json.
extends RefCounted

const Words := preload("res://src/words.gd")
const GOLD := Color(1.0, 0.82, 0.23)
const DIM := Color(0.72, 0.72, 0.86)
const BLUE := Color(0.45, 0.8, 1.0)
const TALL := 142.0             # a floor from ledge to ledge
const MID := 488.0              # the axis of the tower
const FOOT := 612.0             # where the street is when nothing is scrolled
const RAIL := Vector2(136, 604) # the thin line on the left: x, and y of the street
const RAIL_TALL := 452.0

var screens: RefCounted
var sel := 1                    # the floor looked at
var scroll := 0.0               # px the tower has gone down
var speed := 0.0
var held := false
var aim := -1.0                 # where it slides to by itself, below 0 nowhere
var _seen := 0                  # the floor the hunter stood at when the screen was last left
var _from := 1                  # and the one it climbs from
var _hop := 1.0                 # 0 to 1: the way to the new floor


func _arena() -> RefCounted:
	return screens.main.arena


## Opens the Tower at the floor to be won next; after a victory the hunter climbs there before the eyes.
func open() -> void:
	var now: int = _arena().next_floor()
	sel = now
	var from := _seen if _seen > 0 and _seen < now else now
	_hop = 0.0 if from < now else 1.0
	_from = from
	_seen = now
	scroll = _to(from)
	aim = _to(now)
	speed = 0.0
	screens.main.mode = "spire"


## How far the tower can go down.
func reach() -> float:
	return _arena().top() * TALL - 330.0


## The scroll that brings a floor to the middle of the screen.
func _to(n: int) -> float:
	return clampf((n - 1) * TALL - 190.0, 0.0, reach())


## The middle of a floor on the screen (n may lie between two).
func _at(n: float) -> Vector2:
	return Vector2(MID, FOOT + scroll - (n - 0.5) * TALL)


## Half the width of the tower at floor n: it narrows towards the sky.
func _half(n: int) -> float:
	return 212.0 - 46.0 * n / _arena().top()


## May the finger drag the tower from here?
func grabs(p: Vector2) -> bool:
	return screens.main.mode == "spire" and p.x > 90.0 and p.x < 712.0 and p.y > 72.0 and p.y < 640.0


## The finger moved by `by`.
func drag(by: Vector2, dt: float) -> void:
	scroll = clampf(scroll + by.y, -70.0, reach() + 70.0)
	speed = lerpf(speed, by.y / maxf(dt, 0.004), 0.4)
	held = true
	aim = -1.0


## Lets the tower glide on.
func tick(dt: float) -> void:
	if _hop < 1.0:
		_hop = minf(1.0, _hop + dt / 1.1)
	if held:
		return
	if aim >= 0.0:
		scroll = lerpf(scroll, aim, minf(1.0, dt * 5.0))
		if absf(scroll - aim) < 0.5:
			aim = -1.0
	scroll += speed * dt
	speed *= exp(-dt * 3.6)
	var end := clampf(scroll, 0.0, reach())
	if end != scroll:
		scroll = lerpf(scroll, end, minf(1.0, dt * 12.0))
		speed *= exp(-dt * 14.0)


func _open(n: int) -> bool:
	return n <= _arena().next_floor()


func layout(L: Dictionary) -> void:
	for n in range(1, _arena().top() + 1):
		var c := _at(n)
		var r := Rect2(c.x - _half(n), c.y - TALL * 0.5, _half(n) * 2.0, TALL).intersection(Rect2(0, 72, 1280, 568))
		if r.size.y > 40.0:
			L["flr_%d" % n] = {"rect": r, "hidden": true}
	L["peak"] = {"rect": Rect2(RAIL.x - 56, 78, 112, 70), "hidden": true}
	if sel != _arena().next_floor():
		L["mine"] = screens._b(740, 636, 212, 74, Words.t("К МОЕМУ"), "grey", {"size": 22})
	if _open(sel):
		L["climb"] = screens._b(968, 622, 284, 92, Words.t("В БОЙ"), "gold", {"ic": "arms", "size": 38})


func act() -> void:
	var ui: Control = screens.ui
	for n in range(1, _arena().top() + 1):
		if ui.consume("flr_%d" % n):
			sel = n
			aim = _to(n)
			speed = 0.0
	if ui.consume("peak"):
		sel = _arena().top()
		aim = reach()
		speed = 0.0
	if ui.consume("mine"):
		sel = _arena().next_floor()
		aim = _to(sel)
		speed = 0.0
	if ui.consume("climb") and _open(sel):
		screens.main.floor_no = sel
		screens.main._set_mode("tower")
		screens.main.mode = "loadout"


# ---------------------------------------------------------------- drawing
func draw() -> void:
	var ui: Control = screens.ui
	_sky()
	for n in range(1, _arena().top() + 1):
		var y := _at(n).y
		if y > -TALL and y < 720.0 + TALL:
			_floor(n)
	_roof()
	_street()
	_hunter()
	# the top bar and the buttons stand on something dark
	var full: Rect2 = ui.whole()
	_fade(Rect2(full.position, Vector2(full.size.x, 104)), Color(0.05, 0.02, 0.12, 0.96), Color(0.05, 0.02, 0.12, 0.0))
	_rail()
	_card()


## From colour `a` at the upper edge to `b` at the lower.
func _fade(r: Rect2, a: Color, b: Color) -> void:
	screens.ui.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([a, a, b, b]))


## The street at dusk below, clouds in the middle, stars and the red moon at the top.
func _sky() -> void:
	var ui: Control = screens.ui
	var full: Rect2 = ui.whole()
	var u := clampf(scroll / reach(), 0.0, 1.0)
	var hi := Color(0.13, 0.05, 0.27).lerp(Color(0.02, 0.01, 0.07), u)
	var lo := Color(0.52, 0.17, 0.42).lerp(Color(0.12, 0.05, 0.28), u)
	_fade(full, hi, lo)
	for i in range(60):                              # stars: more of them the higher
		var a := fposmod(sin(i * 12.99) * 43758.5, 1.0)
		var b := fposmod(sin(i * 78.23) * 12345.7, 1.0)
		var y := full.position.y + fposmod(a * full.size.y + scroll * 0.06, full.size.y)
		ui.Living.spot(ui, Vector2(full.position.x + b * full.size.x, y), 1.4 + 1.8 * b, Color(1, 1, 1, (0.15 + 0.65 * u) * (0.6 + 0.4 * sin(ui._t * (1.0 + a) + i))))
	var moon := Vector2(700, 210 - (1.0 - u) * 420.0)
	for k in range(4):
		ui.draw_circle(moon, 96.0 + k * 22.0, Color(1.0, 0.25, 0.3, 0.07))
	ui.draw_circle(moon, 92.0, Color(0.86, 0.25, 0.3))
	ui.draw_circle(moon + Vector2(-26, -20), 17.0, Color(0.7, 0.16, 0.24))
	ui.draw_circle(moon + Vector2(30, 24), 24.0, Color(0.7, 0.16, 0.24))
	ui.draw_circle(moon + Vector2(26, -36), 10.0, Color(0.7, 0.16, 0.24))
	for i in range(14):                              # clouds hang at their own height and drift
		var h := 1700.0 + i * 170.0
		var y := 640.0 + scroll * 0.8 - h * 0.8
		if y < -60.0 or y > 780.0:
			continue
		var x := full.position.x + fposmod(i * 397.0 + ui._t * (6.0 + i % 3 * 4.0), full.size.x + 400.0) - 200.0
		ui._pill(Rect2(x - 150.0, y, 300, 34), Color(0.82, 0.72, 1.0, 0.13))
		ui._pill(Rect2(x - 80.0, y - 24.0, 130, 46), Color(0.82, 0.72, 1.0, 0.11))
		ui._pill(Rect2(x - 10.0, y - 14.0, 110, 40), Color(0.82, 0.72, 1.0, 0.11))


func _floor(n: int) -> void:
	var ui: Control = screens.ui
	var f: Dictionary = _arena().d.tower.floors[n - 1]
	var c := _at(n)
	var w := _half(n)
	var done: bool = n <= int(screens.main.meta.s.tower)
	var open := _open(n)
	var master: bool = _arena().master(n)
	var stone := Color(0.2, 0.13, 0.35) if n % 2 == 0 else Color(0.23, 0.15, 0.39)
	ui.draw_rect(Rect2(c.x - w, c.y - TALL * 0.5, w * 2.0, TALL + 1.0), stone)
	for k in range(4):                               # bricks at both edges
		var y := c.y - TALL * 0.5 + 22.0 + k * 30.0
		for side in [-1.0, 1.0]:
			ui._pill(Rect2(c.x + side * (w - 15.0 - (k % 2) * 6.0) - 10.0, y, 20, 12), stone.lightened(0.12), 4.0)
	_fade(Rect2(c.x + w * 0.55, c.y - TALL * 0.5, w * 0.45, TALL + 1.0), Color(0, 0, 0, 0.22), Color(0, 0, 0, 0.22))
	var glass := Rect2(c.x - w + 34.0, c.y - TALL * 0.5 + 12.0, w * 2.0 - 68.0, TALL - 32.0)
	var edge := GOLD if n == sel else Color(1.0, 0.45, 0.4) if master else Color(0.55, 0.43, 0.85)
	ui._pill(glass.grow(5.0), Color(0.06, 0.03, 0.13), 16.0, 4.0 if n == sel else 3.0, edge, 16.0 if n == sel else 0.0)
	ui._thumb(f.place, glass, n)
	if not open:
		ui._pill(glass, Color(0.05, 0.02, 0.14, 0.66), 8.0)
	elif done:
		ui._pill(glass, Color(0.05, 0.02, 0.14, 0.3), 8.0)
	var foot := glass.end.y - 4.0
	if master:
		var who: String = f.get("body", f.get("foe", "boss"))
		if not done and screens.main.Packs.has("".join(screens.main.Packs.of_foes([who]).slice(0, 1))):
			ui._walker(who, Vector2(c.x + 46.0, foot), 98.0, -1.0, Color.WHITE if open else Color(0.03, 0.01, 0.08), 170.0)
	ui._pill(Rect2(glass.position + Vector2(6, 6), Vector2(58, 34)), Color(0.05, 0.02, 0.12, 0.85), 10.0)
	ui._fit(str(n), glass.position + Vector2(35, 32), 25, 50, GOLD if open else DIM)
	if done:
		ui._icon("done", Vector2(glass.end.x - 28, glass.position.y + 26), 20)
	elif not open:
		ui._lock(Vector2(glass.end.x - 28, glass.position.y + 26), 15)
	# the ledge below; a floor with a master has a wide one with torches
	var ledge := Rect2(c.x - w - (18.0 if master else 7.0), c.y + TALL * 0.5 - 12.0, (w + (18.0 if master else 7.0)) * 2.0, 15.0)
	ui._pill(ledge, Color(0.44, 0.2, 0.34) if master else Color(0.34, 0.25, 0.55), 5.0)
	if master:
		for side in [-1.0, 1.0]:
			var at := Vector2(c.x + side * (w + 8.0), c.y + TALL * 0.5 - 32.0)
			var beat := 1.0 + 0.12 * sin(ui._t * 9.0 + n + side)
			ui.Living.spot(ui, at, 30.0 * beat, Color(1.0, 0.5, 0.15, 0.25))
			ui._icon("flame", at, 17.0 * beat)


## The roof and the great prize above the last floor.
func _roof() -> void:
	var ui: Control = screens.ui
	var n: int = _arena().top()
	var y := _at(n).y - TALL * 0.5
	if y < -40.0:
		return
	var w := _half(n)
	for k in range(6):
		ui._pill(Rect2(MID - w - 12.0 + k * ((w * 2.0 + 24.0 - 38.0) / 5.0), y - 26.0, 38, 34), Color(0.44, 0.2, 0.34), 5.0)
	ui._pill(Rect2(MID - w - 18.0, y - 6.0, w * 2.0 + 36.0, 16), Color(0.52, 0.25, 0.4), 5.0)
	if int(screens.main.meta.s.tower) >= n:
		ui._icon("king", Vector2(MID, y - 66.0 + 4.0 * sin(ui._t * 2.0)), 46)
		return
	for g in [[-58.0, -34.0, 24.0], [58.0, -34.0, 24.0], [-30.0, -52.0, 30.0], [32.0, -52.0, 30.0], [0.0, -74.0, 40.0]]:
		ui._gem(Vector2(MID + g[0], y + g[1] + 3.0 * sin(ui._t * 2.0 + g[0])), g[2] * 0.75)


func _street() -> void:
	var ui: Control = screens.ui
	var y := FOOT + scroll
	var full: Rect2 = ui.whole()
	if y > full.end.y:
		return
	ui.draw_rect(Rect2(full.position.x, y, full.size.x, full.end.y - y + 1.0), Color(0.1, 0.05, 0.18))
	ui.draw_rect(Rect2(full.position.x, y, full.size.x, 6), Color(0.3, 0.18, 0.42))


## The player's face beside the floor to be won next, on its way up after a victory.
func _hunter() -> void:
	var ui: Control = screens.ui
	var now: int = _arena().next_floor()
	var u := smoothstep(0.0, 1.0, _hop)
	var at := _at(lerpf(_from, now, u)) + Vector2(-_half(now) - 34.0, -14.0 + 3.0 * sin(ui._t * 2.6) - 26.0 * sin(u * PI))
	ui.draw_colored_polygon(PackedVector2Array([at + Vector2(30, -12), at + Vector2(30, 12), at + Vector2(47, 0)]), GOLD)
	ui.draw_circle(at, 37.0, GOLD)
	ui._face(ui.my_face(), at, 33.0)


## The whole climb at a glance: a thin line with the floors that pay most.
func _rail() -> void:
	var ui: Control = screens.ui
	var top: int = _arena().top()
	var step := RAIL_TALL / top
	ui._pill(Rect2(RAIL.x - 5, RAIL.y - RAIL_TALL, 10, RAIL_TALL), Color(0.05, 0.02, 0.12, 0.85), 5.0)
	var won := int(screens.main.meta.s.tower)
	if won > 0:
		ui._pill(Rect2(RAIL.x - 5, RAIL.y - step * won, 10, step * won), GOLD, 5.0)
	for n in range(1, top):
		if _arena().master(n):
			var c := Vector2(RAIL.x, RAIL.y - step * n)
			ui.draw_circle(c, 17.0, GOLD if n <= won else Color(0.42, 0.34, 0.72))
			ui.draw_circle(c, 14.0, Color(0.1, 0.06, 0.2))
			ui._fit(str(n), c + Vector2(0, 7), 18, 26, GOLD if n <= won else Color.WHITE)
	var here := Vector2(RAIL.x - 15.0, RAIL.y - step * (clampf((scroll + 190.0) / TALL + 1.0, 0.5, top) - 0.5))
	ui.draw_colored_polygon(PackedVector2Array([here, here + Vector2(-15, -9), here + Vector2(-15, 9)]), Color.WHITE)
	ui._gem(Vector2(RAIL.x, 104.0 + 2.0 * sin(ui._t * 2.2)), 17)
	ui._fit(str(int(_arena().tower_pay(top).gems)), Vector2(RAIL.x, 144), 22, 100, BLUE)


## What waits on the floor looked at and what it pays.
func _card() -> void:
	var ui: Control = screens.ui
	var f: Dictionary = _arena().d.tower.floors[sel - 1]
	var s: Dictionary = _arena().tower_floor(sel)
	var pay: Dictionary = _arena().tower_pay(sel)
	var master: bool = _arena().master(sel)
	var done: bool = sel <= int(screens.main.meta.s.tower)
	var r := Rect2(732, 84, 520, 530)
	ui._frame("panel", r)
	var mid := r.get_center().x
	ui._fit(Words.t("ВЕРШИНА") if sel == _arena().top() else Words.t("ЭТАЖ %d") % sel, Vector2(mid, 138), 22, 400, Color(1.0, 0.5, 0.45) if master else DIM)
	ui._fit(f.name, Vector2(mid, 178), 36, 430, GOLD)
	ui._para(f.about, Rect2(778, 192, 428, 62), 21, Color.WHITE, true)
	var y := 268.0
	for q in [["skull" if master else "target", screens.main.Stage.task(s), Color.WHITE], [screens.main.meta.d.mods[s.mod].icon if s.has("mod") else "", screens.main.meta.d.mods[s.mod].about if s.has("mod") else "", Color(0.85, 0.7, 1.0)]]:
		if q[0] == "":
			continue
		ui._pill(Rect2(782, y, 420, 50), Color(0.08, 0.04, 0.17, 0.9), 14.0)
		ui._icon(q[0], Vector2(812, y + 25), 18)
		ui._fit(q[1], Vector2(1014, y + 33), 21, 344, q[2])
		y += 58.0
	ui._fit(Words.t("НАГРАДА ПОЛУЧЕНА") if done else Words.t("НАГРАДА ЗА ПЕРВУЮ ПОБЕДУ"), Vector2(mid, 416), 19, 420, Color(0.6, 1.0, 0.7) if done else DIM)
	var list := [["coin", int(pay.coins), GOLD], ["gem", int(pay.gems), BLUE]]
	if int(pay.plans) > 0:
		list.append(["scroll", int(pay.plans), Color.WHITE])
	var wide := 420.0 / list.size()
	for i in range(list.size()):
		var c := Vector2(782 + wide * (i + 0.5), 476)
		var tone := Color(1, 1, 1, 0.4) if done else Color.WHITE
		ui._pill(Rect2(c.x - wide * 0.5 + 4, 432, wide - 8, 108), Color(0.08, 0.04, 0.17, 0.9), 16.0, 3.0, Color(list[i][2], 0.25 if done else 0.7))
		if list[i][0] == "gem" and not done:
			ui._gem(c + Vector2(0, -8), 24)
		else:
			ui._icon(list[i][0], c + Vector2(0, -8), 28, tone)
		ui._fit(str(list[i][1]), c + Vector2(0, 50), 27, wide - 24, Color(list[i][2], tone.a))
	if not _open(sel):
		ui._fit(Words.t("Сначала пройди этаж %d") % _arena().next_floor(), Vector2(1108, 674), 21, 280, Color(1.0, 0.6, 0.6))
