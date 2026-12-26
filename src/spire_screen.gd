## The Tower as a building one climbs: thirty floors above each other behind painted windows, the finger drags it up and down,
## the hunter stands at the floor to be won next. Rules and rewards of the floors: src/arena.gd, assets/data/arena.json.
extends RefCounted

const Words := preload("res://src/words.gd")
const GOLD := Color(1.0, 0.82, 0.23)
const DIM := Color(0.72, 0.72, 0.86)
const BLUE := Color(0.45, 0.8, 1.0)
const TALL := 142.0             # a floor from ledge to ledge
const MID := 488.0              # the axis of the tower
const FOOT := 520.0             # where the gate begins when nothing is scrolled
const EYE := 98.0               # px the floor looked at stands above that: in the middle of the screen
const ART := "res://assets/ui/spire/"   # painted parts, tools/import_spire.py
const HOLE := Rect2(0.193, 0.27, 0.614, 0.55)   # the empty window in the picture of a storey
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
	return _arena().top() * TALL - 232.0


## The scroll that brings a floor to the middle of the screen.
func _to(n: int) -> float:
	return clampf((n - 1) * TALL - EYE, 0.0, reach())


## The middle of a floor on the screen (n may lie between two).
func _at(n: float) -> Vector2:
	return Vector2(MID, FOOT + scroll - (n - 0.5) * TALL)


## Half the width of the tower at floor n: every fifth floor it narrows a little.
func _half(n: int) -> float:
	return 218.0 - 6.0 * _band(n)


## Which of the six painted storeys floor n has: 0 to 5.
func _band(n: int) -> int:
	return clampi((n - 1) / 5, 0, 5)


## A painted part, `w` wide around x, its lower edge at y; `h` 0 keeps the picture's own shape.
func _part(id: String, x: float, y: float, w: float, h := 0.0, tone := Color.WHITE) -> Rect2:
	var tex: Texture2D = screens.ui._bg_tex(ART + id + ".webp")
	var tall := h if h > 0.0 else w * tex.get_height() / tex.get_width()
	var r := Rect2(x - w * 0.5, y - tall, w, tall)
	screens.ui.draw_texture_rect(tex, r, false, tone)
	return r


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


## The dead city below, stars and the red moon at the top: one tall picture that goes by slower than the tower.
func _sky() -> void:
	var ui: Control = screens.ui
	var full: Rect2 = ui.whole()
	var tex: Texture2D = ui._bg_tex(ART + "sky.webp")
	var size := Vector2(full.size.x, full.size.x * tex.get_height() / tex.get_width())
	var way := maxf(1.0, size.y - full.size.y)
	var u := (1.0 - exp(-0.5 * scroll / way)) / (1.0 - exp(-0.5 * reach() / way))
	ui.draw_texture_rect(tex, Rect2(full.position.x, full.end.y - size.y + way * clampf(u, 0.0, 1.0), size.x, size.y), false)
	for i in range(40):                              # stars that twinkle: more of them the higher
		var a := fposmod(sin(i * 12.99) * 43758.5, 1.0)
		var b := fposmod(sin(i * 78.23) * 12345.7, 1.0)
		var y := full.position.y + fposmod(a * full.size.y + scroll * 0.06, full.size.y * 0.8)
		ui.Living.spot(ui, Vector2(full.position.x + b * full.size.x, y), 1.4 + 1.6 * b, Color(1, 1, 1, 0.7 * clampf(u, 0.0, 1.0) * (0.5 + 0.5 * sin(ui._t * (1.0 + a) + i))))


## A soft light around c.
func _glow(on: Control, c: Vector2, r: float, col: Color) -> void:
	on.draw_texture_rect(on.Living.soft_dot(), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


func _floor(n: int) -> void:
	var ui: Control = screens.ui
	var f: Dictionary = _arena().d.tower.floors[n - 1]
	var c := _at(n)
	var w := _half(n)
	var done: bool = n <= int(screens.main.meta.s.tower)
	var open := _open(n)
	var master: bool = _arena().master(n)
	var low := c.y + TALL * 0.5
	var wall := Rect2(c.x - w, low - TALL - 7.0, w * 2.0, TALL + 7.0)
	var glass := Rect2(wall.position + HOLE.position * wall.size, HOLE.size * wall.size)
	ui.draw_rect(Rect2(c.x - w * 0.95, wall.position.y + 8.0, w * 1.9, TALL), Color(0.07, 0.04, 0.13))
	ui._thumb(f.place, glass.grow(4.0), n)
	if not open:
		ui.draw_rect(glass.grow(4.0), Color(0.05, 0.02, 0.14, 0.45))
	elif done:
		ui.draw_rect(glass.grow(4.0), Color(0.05, 0.02, 0.14, 0.25))
	if master:
		var who: String = f.get("body", f.get("foe", "boss"))
		if not done and screens.main.Packs.has("".join(screens.main.Packs.of_foes([who]).slice(0, 1))):
			ui._walker(who, Vector2(c.x + 46.0, glass.end.y + 3.0), 82.0, -1.0, Color.WHITE if open else Color(0.03, 0.01, 0.08), 150.0)
	# behind a locked floor the lamps are out
	_part("wall%d" % (_band(n) + 1), c.x, low, w * 2.0, TALL + 7.0, Color.WHITE if open else Color(0.62, 0.58, 0.74))
	if n == sel:
		ui._pill(glass.grow(3.0), Color(0, 0, 0, 0), 14.0, 4.0, GOLD)
	if master:                                       # a master's floor stands on a balcony with fires
		var b := _part("balcony", c.x, low + 26.0, w * 2.0 + 44.0)
		for side in [-1.0, 1.0]:
			_glow(ui, Vector2(c.x + side * b.size.x * 0.455, b.position.y + 14.0), 48.0 + 6.0 * sin(ui._t * 9.0 + n + side), Color(1.0, 0.55, 0.2, 0.6))
	ui._pill(Rect2(glass.position + Vector2(5, 5), Vector2(50, 30)), Color(0.05, 0.02, 0.12, 0.88), 9.0)
	ui._fit(str(n), glass.position + Vector2(30, 28), 23, 44, GOLD if open else Color.WHITE)
	if done:
		ui._icon("done", Vector2(glass.end.x - 22, glass.position.y + 21), 17)
	elif not open:
		ui._lock(Vector2(glass.end.x - 22, glass.position.y + 22), 13)


## The roof with the throne and the great prize on it.
func _roof() -> void:
	var ui: Control = screens.ui
	var n: int = _arena().top()
	var y := _at(n).y - TALL * 0.5
	if y < -40.0:
		return
	var r := _part("roof", MID, y + 6.0, _half(n) * 2.0 + 20.0)
	for side in [-1.0, 1.0]:
		_glow(ui, r.get_center() + Vector2(side * r.size.x * 0.3, r.size.y * 0.2), 62.0 + 8.0 * sin(ui._t * 8.0 + side), Color(1.0, 0.5, 0.15, 0.5))
	var seat := Vector2(MID, r.position.y + r.size.y * 0.55)
	if int(screens.main.meta.s.tower) >= n:
		ui._icon("king", seat + Vector2(0, 4.0 * sin(ui._t * 2.0)), 34)
		return
	_glow(ui, seat, 70.0, Color(0.4, 0.8, 1.0, 0.5))
	for g in [[-27.0, 14.0, 20.0], [27.0, 14.0, 20.0], [0.0, -4.0, 32.0]]:
		ui._gem(seat + Vector2(g[0], g[1] + 3.0 * sin(ui._t * 2.0 + g[0])), g[2] * 0.75)


## The gate at the foot, on the street.
func _street() -> void:
	var y := FOOT + scroll
	if y < screens.ui.whole().end.y:
		_part("gate", MID, y + 134.0, _half(1) * 2.0 + 24.0)


## The player's face beside the floor to be won next, on its way up after a victory.
func _hunter() -> void:
	var ui: Control = screens.ui
	var now: int = _arena().next_floor()
	var u := smoothstep(0.0, 1.0, _hop)
	var at := _at(lerpf(_from, now, u)) + Vector2(-_half(now) - 34.0, -14.0 + 3.0 * sin(ui._t * 2.6) - 26.0 * sin(u * PI))
	ui._face(ui.my_face(), at, 29.0)
	_part("ring", at.x + 11.1, at.y + 38.5, 101.0)   # its arrow points at the floor


## The whole climb at a glance: a thin line with the floors that pay most.
func _rail() -> void:
	var ui: Control = screens.ui
	var top: int = _arena().top()
	var step := RAIL_TALL / top
	_part("pole", RAIL.x, RAIL.y + 16.0, 24.0, RAIL_TALL + 22.0)
	var won := int(screens.main.meta.s.tower)
	if won > 0:
		ui._pill(Rect2(RAIL.x - 5, RAIL.y - step * won, 10, step * won), Color(GOLD, 0.75), 5.0)
	for n in range(1, top):
		if _arena().master(n):
			var c := Vector2(RAIL.x, RAIL.y - step * n)
			_part("stop_won" if n <= won else "stop", c.x, c.y + 20.0, 40.0)
			ui._fit(str(n), c + Vector2(0, 7), 18, 26, GOLD if n <= won else Color.WHITE)
	var here := Vector2(RAIL.x - 15.0, RAIL.y - step * (clampf((scroll + EYE) / TALL + 1.0, 0.5, top) - 0.5))
	_part("arrow", here.x - 18.0, here.y + 12.0, 34.0)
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
