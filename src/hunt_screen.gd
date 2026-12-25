## Everything of the boss hunt that is not the fight: the board with the wanted, the file of one of them, the way to the
## hunting ground while the pictures are unpacked, and what is written over the fight. Rules: src/hunt.gd.
extends RefCounted

const Words := preload("res://src/words.gd")
const GOLD := Color(1.0, 0.82, 0.23)
const DIM := Color(0.72, 0.72, 0.86)
const BLUE := Color(0.45, 0.8, 1.0)
const INK := Color(0.2, 0.1, 0.08)
const PAPER := Color(0.87, 0.78, 0.6)
const CLASS := {"C": Color(0.25, 0.5, 0.3), "B": Color(0.2, 0.4, 0.7), "A": Color(0.62, 0.25, 0.65), "S": Color(0.78, 0.12, 0.1)}
const ZONES := [["near", "ВПЛОТНУЮ"], ["mid", "СРЕДНЯЯ"], ["far", "ДАЛЕКО"]]

var screens: RefCounted
var file := ""                  # whose file is open, "" the board
var _lag := 1.0                 # the pale part of his bar that follows the red one


func _hunt() -> RefCounted:
	return screens.main.hunt


func open() -> void:
	file = ""
	screens.main.mode = "hunt"


func layout(L: Dictionary) -> void:
	if file == "":
		for i in range(_hunt().d.bosses.size()):
			L["wanted_%d" % i] = {"rect": _poster(i), "hidden": true}
	else:
		L["prepare"] = screens._b(908, 632, 340, 80, Words.t("ПОДГОТОВКА"), "gold", {"ic": "arms", "size": 30})


func act() -> void:
	var ui: Control = screens.ui
	if file == "":
		for i in range(_hunt().d.bosses.size()):
			if ui.consume("wanted_%d" % i):
				if _hunt().unlocked(i):
					file = _hunt().d.bosses[i].id
				else:
					screens.say(Words.t("Сначала уничтожь предыдущую цель"), false)
	elif ui.consume("prepare"):
		screens.main.hunt_id = file
		screens.main._set_mode("bosses")
		screens.main.mode = "loadout"


# ---------------------------------------------------------------- the board
func _poster(i: int) -> Rect2:
	return Rect2(46.0 + i * 302.0, 122.0 + 10.0 * (i % 2), 282, 484)


func draw() -> void:
	if file == "":
		_board()
	else:
		_dossier()


func _wood() -> void:
	var ui: Control = screens.ui
	var full: Rect2 = ui.whole()
	ui.draw_rect(full, Color(0.17, 0.1, 0.1))
	for k in range(int(full.size.y / 92.0) + 1):
		var y := full.position.y + k * 92.0
		ui.draw_rect(Rect2(full.position.x, y, full.size.x, 88), Color(0.25, 0.15, 0.13).lightened(0.03 * (k * 3 % 4)))
		for j in range(4):
			var x := full.position.x + fposmod(k * 397.0 + j * 451.0, full.size.x)
			ui._pill(Rect2(x, y + 16.0 + j * 17.0, 190, 3), Color(0.13, 0.07, 0.07, 0.6), 2.0)
	ui.draw_polygon(PackedVector2Array([full.position, Vector2(full.end.x, full.position.y), Vector2(full.end.x, full.position.y + 150.0), Vector2(full.position.x, full.position.y + 150.0)]),
		PackedColorArray([Color(0, 0, 0, 0.75), Color(0, 0, 0, 0.75), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))


## A still picture of a body: `share` of its height from the top, inside `rc`.
func _photo(kind: String, rc: Rect2, share: float, tone: Color, pose := 0) -> void:
	var ui: Control = screens.ui
	var main: Node3D = screens.main
	if not main.Packs.of_foes([kind]).all(func(k: String) -> bool: return main.Packs.has(k)):
		ui._fit("?", rc.get_center() + Vector2(0, 46), 130, rc.size.x, Color(tone, 0.6))
		return
	var f: Dictionary = main.EnemyCast.data()[kind].act[pose]
	var src := Rect2(f.rect[0], f.rect[1], f.rect[2], float(f.rect[3]) * share)
	var k := minf(rc.size.x / src.size.x, rc.size.y / src.size.y)
	var size := src.size * k
	ui.draw_texture_rect_region(ui._bg_tex(main.EnemyCast.file(kind, "act")), Rect2(rc.position.x + (rc.size.x - size.x) * 0.5, rc.end.y - size.y, size.x, size.y), src, tone)


func _pin(c: Vector2) -> void:
	var ui: Control = screens.ui
	ui.draw_circle(c + Vector2(3, 5), 12.0, Color(0, 0, 0, 0.4))
	ui.draw_circle(c, 12.0, Color(0.55, 0.05, 0.08))
	ui.draw_circle(c, 9.0, Color(0.88, 0.16, 0.18))
	ui.draw_circle(c + Vector2(-3, -3), 3.0, Color(1.0, 0.75, 0.7))


func _board() -> void:
	var ui: Control = screens.ui
	var h: RefCounted = _hunt()
	_wood()
	ui._fit(Words.t("ДОСКА ОХОТЫ"), Vector2(1068, 68), 40, 360, GOLD)
	var tr: int = h.trophies()
	ui._fit(Words.t("Трофеи: +%d%% урона в охоте") % tr if tr > 0 else Words.t("Выбери цель и изучи её дело"), Vector2(760, 688), 24, 940, Color.WHITE)
	for i in range(h.d.bosses.size() - 1):           # a red thread from one to the next
		var a := _poster(i)
		var z := _poster(i + 1)
		var from := Vector2(a.get_center().x, a.position.y + 16.0)
		var to := Vector2(z.get_center().x, z.position.y + 16.0)
		ui.draw_polyline(PackedVector2Array([from, from.lerp(to, 0.5) + Vector2(0, 26), to]), Color(0.75, 0.1, 0.14), 3.0)
	for i in range(h.d.bosses.size()):
		_wanted(i)


func _wanted(i: int) -> void:
	var ui: Control = screens.ui
	var h: RefCounted = _hunt()
	var q: Dictionary = h.d.bosses[i]
	var r := _poster(i)
	var known: bool = h.unlocked(i)
	var times: int = h.beaten(q.id)
	var mid := r.get_center().x
	ui._push(r.get_center(), 1.0, [-0.022, 0.016, -0.012, 0.024][i % 4])
	ui._pill(Rect2(r.position + Vector2(7, 10), r.size), Color(0, 0, 0, 0.4), 5.0)
	ui._pill(r, PAPER if known else PAPER.darkened(0.45), 5.0)
	for k in range(5):                               # old folds and stains
		ui.Living.spot(ui, r.position + Vector2(fposmod(k * 97.0 + i * 53.0, r.size.x), fposmod(k * 171.0 + i * 91.0, r.size.y)), 34.0 + 9.0 * k, Color(0.5, 0.33, 0.16, 0.1))
	ui._pill(Rect2(r.position.x + 12, r.position.y + 30, r.size.x - 24, 40), Color(0.45, 0.09, 0.08) if known else Color(0.22, 0.13, 0.11), 4.0)
	ui._fit(Words.t("РАЗЫСКИВАЕТСЯ"), Vector2(mid, r.position.y + 59), 25, r.size.x - 50, Color(1.0, 0.93, 0.8))
	var pic := Rect2(r.position.x + 20, r.position.y + 74, r.size.x - 40, 222)
	ui._pill(pic, Color(0.13, 0.08, 0.09), 4.0)
	ui._thumb(q.place, pic.grow(-4.0), i)
	ui._pill(pic.grow(-4.0), Color(0.24, 0.13, 0.08, 0.62), 4.0)
	_photo(q.body, pic.grow(-6.0), 0.62, Color(1.0, 0.9, 0.78) if known else Color(0.05, 0.02, 0.05))
	var badge := Vector2(pic.end.x - 26, pic.position.y + 28)
	ui.draw_circle(badge, 30.0, Color(0.06, 0.03, 0.05))
	ui.draw_circle(badge, 26.0, CLASS[q.cls])
	ui._fit(q.cls, badge + Vector2(0, 13), 36, 40, Color.WHITE)
	ui._pill(Rect2(r.position.x + 18, pic.end.y + 7, r.size.x - 36, 66), Color(0.26, 0.15, 0.1, 0.88), 6.0)
	ui._para(q.name if known else "???", Rect2(r.position.x + 26, pic.end.y + 9, r.size.x - 52, 62), 23, Color.WHITE, true)
	var pay: Dictionary = h.bounty(q.id)
	var y := r.position.y + 392.0
	ui._pill(Rect2(r.position.x + 18, y - 16, r.size.x - 36, 76), Color(0.2, 0.1, 0.08, 0.92), 8.0)
	ui._coin(Vector2(mid - 98, y + 22), 17)
	ui._fit(str(int(pay.coins)), Vector2(mid - 34, y + 31), 26, 88, GOLD)
	ui._gem(Vector2(mid + 40, y + 20), 14)
	ui._fit(str(int(pay.gems)), Vector2(mid + 86, y + 31), 26, 62, BLUE)
	if times > 0:
		ui._push(r.get_center(), 1.0, -0.2)
		var s := Rect2(mid - 126, pic.end.y - 66, 252, 50)
		ui._pill(s, Color(0.72, 0.06, 0.08, 0.92), 8.0, 4.0, Color(1.0, 0.85, 0.75))
		ui._fit(Words.t("УНИЧТОЖЕН x%d") % times, s.get_center() + Vector2(0, 10), 26, 232, Color.WHITE)
	elif not known:
		ui._lock(pic.get_center(), 34)
	ui._pop()
	_pin(Vector2(mid, r.position.y + 16))


# ---------------------------------------------------------------- the file
func _dossier() -> void:
	var ui: Control = screens.ui
	var h: RefCounted = _hunt()
	var q: Dictionary = h.boss(file)
	var pay: Dictionary = h.bounty(file)
	var times: int = h.beaten(file)
	_wood()
	ui._fit(Words.t("ДОСЬЕ ЗАРАЖЁННОГО"), Vector2(1068, 60), 34, 370, GOLD)
	# the photograph, with his weak places
	var left := Rect2(46, 86, 452, 534)
	ui._pill(Rect2(left.position + Vector2(8, 10), left.size), Color(0, 0, 0, 0.4), 6.0)
	ui._pill(left, PAPER, 6.0)
	var pic := left.grow(-16.0)
	ui._pill(pic, Color(0.13, 0.08, 0.09), 4.0)
	ui._thumb(q.place, pic.grow(-4.0), 1)
	ui._pill(pic.grow(-4.0), Color(0.12, 0.05, 0.1, 0.62), 4.0)
	var box := Rect2(pic.position.x + 14, pic.position.y + 64, pic.size.x - 28, pic.size.y - 84)
	_photo(q.body, box, 1.0, Color(0.92, 0.88, 0.9))
	var f: Dictionary = screens.main.EnemyCast.data()[q.body].act[0]
	var k := minf(box.size.x / float(f.rect[2]), box.size.y / float(f.rect[3]))
	var tall: float = float(screens.main.EnemyCast.data()[q.body].tall) * k
	var foot := Vector2(box.get_center().x - float(f.rect[2]) * k * 0.5 + float(f.at[0]) * k, box.end.y - (float(f.rect[3]) - float(f.at[1])) * k)
	for i in range(h.PARTS.size()):
		var at: Array = q.at[h.PARTS[i]][0]
		var c := foot + Vector2(float(at[0]), -float(at[1])) * tall
		var beat := 1.0 + 0.14 * sin(ui._t * 3.4 + i)
		ui.Living.spot(ui, c, 30.0 * beat, Color(Color(String(q.tone)), 0.75))
		ui.draw_circle(c, 15.0, Color(0.06, 0.02, 0.05))
		ui.draw_circle(c, 12.0, Color(0.85, 0.12, 0.12))
		ui._fit(str(i + 1), c + Vector2(0, 8), 21, 22, Color.WHITE)
	ui._pill(Rect2(pic.position.x + 10, pic.position.y + 10, pic.size.x - 20, 46), Color(0.06, 0.02, 0.05, 0.85), 8.0)
	ui._fit(Words.t("Класс опасности: %s") % q.cls, Vector2(pic.get_center().x, pic.position.y + 41), 23, pic.size.x - 40, CLASS[q.cls].lightened(0.5))
	_pin(Vector2(left.get_center().x, left.position.y + 2))
	# what is known of him
	var r := Rect2(520, 86, 728, 534)
	ui._pill(Rect2(r.position + Vector2(8, 10), r.size), Color(0, 0, 0, 0.4), 6.0)
	ui._pill(r, Color(0.1, 0.06, 0.11, 0.96), 10.0, 4.0, PAPER.darkened(0.25))
	ui._fit_left(q.name, Vector2(548, 132), 35, 670, GOLD)
	ui._para(q.about, Rect2(548, 142, 672, 56), 20, DIM)
	ui._pill(Rect2(540, 204, 688, 66), Color(0.38, 0.08, 0.1, 0.75), 10.0)
	ui._icon("skull", Vector2(570, 237), 19)
	ui._para(q.habit, Rect2(600, 210, 616, 56), 20, Color.WHITE)
	for i in range(h.PARTS.size()):
		var y := 278.0 + i * 47.0
		ui._pill(Rect2(540, y, 688, 42), Color(0.17, 0.1, 0.18), 9.0)
		ui.draw_circle(Vector2(564, y + 21), 15.0, Color(0.85, 0.12, 0.12))
		ui._fit(str(i + 1), Vector2(564, y + 29), 21, 22, Color.WHITE)
		ui._fit_left(h.d.hints[h.PARTS[i]], Vector2(592, y + 28), 20, 626, Color.WHITE)
	ui._fit_left(Words.t("НАГРАДА ЗА ГОЛОВУ"), Vector2(548, 544), 18, 250, DIM)
	var x := 562.0
	for it in [["coin", int(pay.coins), GOLD], ["gem", int(pay.gems), BLUE], ["scroll", int(pay.plans), Color.WHITE]]:
		if int(it[1]) <= 0:
			continue
		if it[0] == "gem":
			ui._gem(Vector2(x, 578), 14)
		else:
			ui._icon(it[0], Vector2(x, 580), 17)
		ui._fit_left(str(it[1]), Vector2(x + 24, 589), 25, 80, it[2])
		x += 116.0
	ui._fit_left(Words.t("+%d%% за каждую сломанную часть") % roundi(float(h.d.break_pay) * 100.0), Vector2(548, 612), 16, 380, DIM)
	ui._icon("king", Vector2(956, 566), 20, Color.WHITE if times > 0 else Color(0.4, 0.4, 0.5))
	ui._fit_left(Words.t("Трофей: %s") % q.trophy, Vector2(986, 566), 20, 236, Color.WHITE if times > 0 else DIM)
	ui._fit_left(Words.t("Урон в охоте +%d%%") % int(h.d.trophy), Vector2(986, 592), 18, 236, Color(0.6, 1.0, 0.7) if times > 0 else DIM)
	if times > 0:
		ui._fit(Words.t("Уничтожен раз: %d. Теперь он сильнее") % times, Vector2(590, 680), 21, 560, Color(1.0, 0.6, 0.5))


# ---------------------------------------------------------------- the way there
## Instead of a bare loading ring: the hunter walks up to the hunting ground, the metres run out.
func approach(a: float) -> void:
	var ui: Control = screens.ui
	var main: Node3D = screens.main
	var q: Dictionary = _hunt().boss(String(main.stage.m.hunt))
	var u: float = main.load_share()
	ui._fit(q.name, Vector2(640, 118), 50, 1050, Color(1, 1, 1, a))
	ui._fit(Words.t("Класс опасности: %s") % q.cls, Vector2(640, 158), 25, 700, Color(CLASS[q.cls].lightened(0.45), a))
	_photo(q.body, Rect2(760, 190, 420, 340), 1.0, Color(0.02, 0.0, 0.04, a * (0.45 + 0.5 * u)))
	var eye := 0.6 + 0.4 * sin(ui._t * 3.0)
	ui.draw_texture_rect(ui.Living.puff(), Rect2(760, 90, 420, 420), false, Color(Color(String(q.tone)), 0.3 * a * u * eye))
	var road := Rect2(150, 540, 860, 12)
	ui._pill(road, Color(0.03, 0.01, 0.05, a * 0.9))
	ui._pill(Rect2(road.position, Vector2(maxf(12.0, road.size.x * u), 12)), Color(0.8, 0.1, 0.14, a))
	for i in range(int(u * 22.0)):                 # his steps
		ui._pill(Rect2(150.0 + i * 39.0, 562 + 9 * (i % 2), 16, 7), Color(1, 1, 1, 0.35 * a))
	if a > 0.5:
		ui._face(ui.my_face(), Vector2(150.0 + road.size.x * u, 512 + 4.0 * sin(ui._t * 11.0)), 34.0)
	ui._fit(Words.t("Подход к месту охоты: %d м") % int(ceil(120.0 * (1.0 - u))), Vector2(640, 634), 30, 900, Color(1.0, 0.82, 0.23, a))
	ui._para(q.habit, Rect2(190, 646, 900, 62), 21, Color(1, 1, 1, 0.8 * a), true)


# ---------------------------------------------------------------- over the fight
## A tap on a part of his body sends the next rounds there.
func spots(L: Dictionary) -> void:
	var h: RefCounted = _hunt()
	if h.e.is_empty() or h.fin > 0.0:
		return
	var ui: Control = screens.ui
	for id in h.PARTS:
		if h.broken(id) or id == "back":
			continue
		var at: Vector2 = h.spot(id)
		var p: Vector2 = (screens.main.cam.unproject_position(Vector3(at.x, at.y, 0.0)) - ui._at) / ui._k
		if p.y > 80.0 and p.y < 560.0:
			L["aim_" + id] = {"rect": Rect2(p - Vector2(44, 44), Vector2(88, 88)), "hidden": true}


## Takes the taps; called every step of the fight.
func take() -> void:
	var h: RefCounted = _hunt()
	for id in h.PARTS:
		if screens.ui.consume("aim_" + id):
			h.want = id
			screens.main.sfx.play("tick", 1.4)


## The big red bar with the two marks where he changes, his parts, and how far away the hero stands.
func hud() -> void:
	var ui: Control = screens.ui
	var h: RefCounted = _hunt()
	if h.e.is_empty():
		return
	var f := clampf(float(h.e.hp) / float(h.e.hpmax), 0.0, 1.0) if h.fin <= 0.0 else 0.0
	_lag = f if f > _lag else move_toward(_lag, f, 0.004)
	var r := Rect2(462, 10, 520, 44)
	ui._pill(r.grow(4.0), Color(0.03, 0.0, 0.02, 0.9), 8.0)
	ui._pill(r, Color(0.2, 0.02, 0.04), 5.0)
	ui._pill(Rect2(r.position, Vector2(maxf(8.0, r.size.x * _lag), r.size.y)), Color(1.0, 0.75, 0.55), 5.0)
	if f > 0.0:
		ui._pill(Rect2(r.position, Vector2(maxf(8.0, r.size.x * f), r.size.y)), Color(0.78, 0.04, 0.08), 5.0)
		ui._pill(Rect2(r.position + Vector2(4, 5), Vector2(maxf(2.0, r.size.x * f - 8.0), 9)), Color(1.0, 0.45, 0.4, 0.55), 4.0)
	for m in h.d.phases:
		ui._pill(Rect2(r.position.x + r.size.x * float(m) - 2.0, r.position.y - 3.0, 4, r.size.y + 6.0), Color(0.03, 0.0, 0.02), 2.0)
	ui._fit(String(h.b.name).to_upper(), Vector2(r.get_center().x, 41), 22, r.size.x - 40, Color.WHITE)
	# the parts: whole, aimed at, gone
	var icons := {"head": "skull", "arm_l": "target", "arm_r": "hand", "back": "armor", "chest": "heart"}
	var now: String = h.aimed()
	for i in range(h.PARTS.size()):
		var id: String = h.PARTS[i]
		var p: Dictionary = h.parts[id]
		var c := Vector2(r.position.x + 22.0 + i * 44.0, 78.0)
		ui.draw_circle(c, 18.0, Color(0.05, 0.01, 0.04, 0.85))
		if not p.broken:
			ui.draw_arc(c, 16.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(p.hp / p.max, 0.0, 1.0), 28, GOLD if id == now else Color(0.85, 0.15, 0.18), 4.0)
		ui._icon(icons[id], c, 10.5, Color(0.35, 0.3, 0.35) if p.broken else Color.WHITE)
		if p.broken:
			for s in [-1.0, 1.0]:
				ui.draw_line(c + Vector2(-9, -9.0 * s), c + Vector2(9, 9.0 * s), Color(0.95, 0.1, 0.12), 4.0)
	# the distance
	var here: String = h.zone()
	var bar := Rect2(r.position.x + 246.0, 62, 274, 32)
	ui._pill(bar, Color(0.05, 0.01, 0.04, 0.8), 8.0)
	var way: float = h.advice()
	for i in range(3):
		var on: bool = ZONES[i][0] == here
		var cell := Rect2(bar.position.x + 3 + i * 90.0, 65, 88, 26)
		var tone: Color = [Color(0.8, 0.12, 0.1), Color(0.2, 0.62, 0.3), Color(0.2, 0.42, 0.72)][i]
		ui._pill(cell, tone if on else Color(tone.darkened(0.6), 0.8), 6.0)
		if on and way != 0.0:
			ui._pill(cell, Color(1.0, 0.85, 0.2, 0.35 + 0.35 * sin(ui._t * 16.0)), 6.0)
		ui._fit(Words.t(ZONES[i][1]), cell.get_center() + Vector2(0, 6), 14, 82, Color.WHITE if on else Color(1, 1, 1, 0.5))
	# at the start: what this is about
	if screens.main.play_time < 7.0 and h.beaten(h.b.id) == 0:
		ui._fit(Words.t("Дистанция решает всё. Нажми на светящуюся часть тела, чтобы бить в неё"), Vector2(640, 130), 22, 900, Color(1, 1, 1, clampf((7.0 - screens.main.play_time) * 2.0, 0.0, 1.0)))
