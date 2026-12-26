## The screens of DEAD ROYALE: the choice of the aim, the hall while the twelve gather, the panel over the fight with its
## buttons, and the table of the end. The match itself: src/royale.gd.
extends RefCounted

const Words := preload("res://src/words.gd")
const Look := preload("res://src/royale_look.gd")
const ACT := Vector2(1000, 384)      # the button of whatever can be done here, and the second one if there are two
const ACT2 := Vector2(884, 446)
const GOLD := Color(1.0, 0.82, 0.23)
const DIM := Color(0.75, 0.75, 0.88)
const BLUE := Color(0.45, 0.8, 1.0)
const INK := Color(0.04, 0.02, 0.09)
const GRID := Vector2(4, 3)
const SEAT := {"cemetery": Vector2(0, 0), "fair": Vector2(1, 0), "mall": Vector2(2, 0), "port": Vector2(3, 0),
	"hospital": Vector2(0, 1), "city": Vector2(1, 1), "metro": Vector2(2, 1), "factory": Vector2(3, 1),
	"lab": Vector2(0, 2), "base": Vector2(1, 2), "sewer": Vector2(2, 2), "gas": Vector2(3, 2)}
const SHOOTS := 0.62            # how far the thumb goes from the middle of the button before the gun fires

var screens: RefCounted
var _keys_slope := 0.0


func _r() -> Node:
	return screens.main.royale


func open() -> void:
	_r().leave()
	_r().note = ""
	screens.main.mode = "royale"


func _t(s: int) -> String:
	return "%d:%02d" % [s / 60, s % 60]


# ---------------------------------------------------------------- before and after the match
func layout(L: Dictionary) -> void:
	var r := _r()
	match r.state:
		r.OFF:
			L["ry_auto"] = screens._b(290, 604, 460, 100, Words.t("АВТОПРИЦЕЛ"), "gold", {"ic": "aim", "size": 34})
			L["ry_hand"] = screens._b(774, 604, 460, 100, Words.t("СВОЙ ПРИЦЕЛ"), "red", {"ic": "crit", "size": 34})
		r.DONE:
			L["ry_again"] = screens._b(908, 632, 340, 80, Words.t("ЕЩЁ РАЗ"), "gold", {"ic": "retry", "size": 30})


func act() -> void:
	var ui: Control = screens.ui
	var r := _r()
	if ui.consume("ry_auto"):
		r.seek(false)
	elif ui.consume("ry_hand"):
		r.seek(true)
	elif ui.consume("ry_again"):
		r.seek(r.hand)


func draw() -> void:
	var r := _r()
	var ui: Control = screens.ui
	ui.draw_rect(ui.whole(), Color(0.05, 0.02, 0.1))
	ui._thumb("royale", ui.whole(), 1)
	ui.draw_rect(ui.whole(), Color(0.07, 0.01, 0.14, 0.78))
	for i in range(9):                               # the fog that comes for all of them
		var x: float = fposmod(i * 211.0 + ui._t * (9.0 + i), 1700.0) - 210.0
		ui.draw_texture_rect(ui.Living.puff(), Rect2(x - 330, 470 + 40.0 * sin(ui._t * 0.5 + i), 660, 330), false, Color(0.6, 0.18, 0.8, 0.2))
	match r.state:
		r.OFF: _menu(r, ui)
		r.DONE: _end(r, ui)
		_: _hall(r, ui)


func _menu(r: Node, ui: Control) -> void:
	screens._title(Words.t("МЁРТВЫЙ ГОРОД"))
	ui._fit(Words.t("12 охотников. 12 мест. Выживет один."), Vector2(640, 122), 28, 1000, GOLD)
	_map(Rect2(70, 146, 700, 400), true)
	ui._frame("panel", Rect2(796, 138, 440, 416))
	var lines := [["skull", "Главный враг это другие охотники. Черепа на карте: логова заражённых, там лучшие сундуки."], ["arms", "Всё оружие лежит в городе. После матча оно остаётся там."], ["infection", "Фиолетовый туман забирает место за местом: уходи вовремя."], ["hide", "Пригнись за укрытием: не видно ни тебя, ни врага."], ["passage", "Проходы ведут в соседние места. Заражённое место запирает их."]]
	for i in range(lines.size()):
		ui._icon(lines[i][0], Vector2(850, 191 + i * 77), 23)
		ui._para(Words.t(lines[i][1]), Rect2(890, 157 + i * 77, 322, 70), 18, Color.WHITE)
	if r.note != "":
		ui._fit(r.note, Vector2(640, 586), 24, 1100, Color(1.0, 0.5, 0.45))
	else:
		ui._fit(Words.t("Выбери, кто целится: игра или ты сам"), Vector2(762, 586), 22, 900, DIM)


func _hall(r: Node, ui: Control) -> void:
	screens._title(Words.t("СБОР ОХОТНИКОВ"))
	var beat := 0.5 + 0.5 * sin(ui._t * 4.0)
	ui._fit(Words.t("Ищем матч…") if r.state == r.CALL else Words.t("Матч начинается…") if r.state == r.PLAY else Words.t("Начало через %d с") % maxi(0, r.left), Vector2(640, 190), 44, 900, Color.WHITE)
	var n := int(r.d.players)
	for i in range(n):
		var c := Vector2(640.0 + (i - (n - 1) * 0.5) * 86.0, 330.0)
		var inside: bool = i < maxi(r.here, 1 if r.state != r.CALL else 0) or r.state == r.PLAY
		ui._disc("ring", c, 38.0, Color.WHITE if inside else Color(1, 1, 1, 0.35 + 0.15 * beat))
		if i == 0:
			ui._face(ui.my_face(), c, 34.0)
		elif inside:
			ui._icon("skull", c, 20)
		else:
			ui._fit("?", c + Vector2(0, 12), 34, 40, Color(1, 1, 1, 0.4))
	ui._fit(Words.t("Собрано %d/%d") % [r.here, n], Vector2(640, 430), 30, 700, GOLD)
	ui._fit(Words.t("Свой прицел: тяни кнопку огня, до края - стреляет") if r.hand else Words.t("Автоприцел: держи огонь, цель найдёт игра"), Vector2(640, 560), 25, 1000, Color(0.7, 1.0, 0.8))


func _end(r: Node, ui: Control) -> void:
	var won: bool = r.rank == 1
	screens._title(Words.t("ПОБЕДА") if won else Words.t("МАТЧ ОКОНЧЕН"))
	if won:
		ui._confetti()
	ui._frame("panel", Rect2(40, 118, 430, 500))
	ui._fit("#%d" % r.rank, Vector2(255, 262), 130, 360, GOLD if r.rank <= 3 else Color.WHITE)
	ui._fit(Words.t("место из %d") % int(r.d.players), Vector2(255, 304), 26, 360, DIM)
	ui._icon("skull", Vector2(180, 366), 24)
	ui._fit("%d" % r.kills, Vector2(262, 380), 40, 200, Color.WHITE)
	ui._fit(Words.t("Продержался %s") % _t(int(r.clock)), Vector2(255, 432), 24, 370, Color.WHITE)
	ui._fit(Words.t("+%d монет") % int(r.pay.get("coins", 0)), Vector2(255, 492), 34, 370, GOLD)
	if int(r.pay.get("gems", 0)) > 0:
		ui._fit(screens.main.gems_text(int(r.pay.gems)), Vector2(255, 540), 28, 370, BLUE)
	ui._frame("panel", Rect2(490, 118, 750, 500))
	var rows: Array = r.table.duplicate()
	rows.sort_custom(func(a: Array, b: Array) -> bool: return (int(a[3]) if int(a[3]) > 0 else 0) < (int(b[3]) if int(b[3]) > 0 else 0))
	ui._fit(Words.t("Игроки"), Vector2(800, 172), 20, 200, DIM)
	ui._fit(Words.t("Заражённые"), Vector2(960, 172), 20, 150, DIM)
	ui._fit(Words.t("Урон"), Vector2(1120, 172), 20, 140, DIM)
	for i in range(mini(12, rows.size())):
		var q: Array = rows[i]
		var y := 206.0 + i * 32.0
		var mine: bool = int(q[0]) == r.me
		if mine:
			ui._pill(Rect2(524, y - 24, 682, 32), Color(1.0, 0.8, 0.2, 0.22), 8.0)
		var col := GOLD if mine else Color.WHITE
		ui._fit("%d" % int(q[3]) if int(q[3]) > 0 else Words.t("жив"), Vector2(556, y), 21, 56, GOLD if int(q[3]) == 1 else DIM)
		ui._fit_left(r.name_of(int(q[0])), Vector2(592, y), 22, 150, col)
		ui._fit("%d" % int(q[4]), Vector2(800, y), 22, 80, col)
		ui._fit("%d" % int(q[5]), Vector2(960, y), 22, 80, col)
		ui._fit("%d" % int(q[6]), Vector2(1120, y), 22, 100, col)


## The dead city: twelve places, the ways between them, their colour, and where I am.
func _map(rc: Rect2, big: bool) -> void:
	var ui: Control = screens.ui
	var r := _r()
	var cell := rc.size / GRID
	var spot := func(id: String) -> Vector2: return rc.position + (SEAT[id] + Vector2(0.5, 0.5)) * cell
	for id in r.d.places:
		for e in r.d.places[id].exits:
			ui.draw_line(spot.call(id), spot.call(e[0]), INK, 14.0 if big else 6.0)
	for id in r.d.places:
		for e in r.d.places[id].exits:
			var shut: bool = maxi(r.zones.get(id, 0), r.zones.get(e[0], 0)) > 2
			ui.draw_line(spot.call(id), spot.call(e[0]), Color(0.45, 0.2, 0.4) if shut else Color(0.75, 0.7, 0.9), 6.0 if big else 2.5)
	for id in r.d.places:
		var c: Vector2 = spot.call(id)
		var level: int = r.zones.get(id, 0)
		if big:
			var box := Rect2(c - Vector2(76, 55), Vector2(152, 110))
			ui._pill(box.grow(5.0), INK, 16.0)
			ui._thumb(r.d.places[id].world, box, 0)
			ui._pill(Rect2(box.position.x, box.end.y - 32, box.size.x, 32), Color(0.05, 0.01, 0.12, 0.85), 10.0)
			ui._fit(r.d.places[id].name, Vector2(c.x, box.end.y - 10), 19, 144, Color.WHITE)
			continue
		var col: Color = Look.zone_color(level)
		if level == 1 or level == 2:
			col = col.lerp(Color(col, 0.55), 0.5 + 0.5 * sin(ui._t * 5.0))
		ui._pill(Rect2(c - Vector2(21, 13), Vector2(42, 26)), INK, 7.0)
		ui._pill(Rect2(c - Vector2(18, 10), Vector2(36, 20)), col if level < 3 else Color(0.35, 0.05, 0.15), 6.0)
		if r.lairs.has(id) and not r.pings.has(id):
			ui._icon("skull", c, 11)
		if r.pings.has(id):
			var u := fposmod(ui._t * 0.9, 1.0)
			ui.draw_arc(c, 16.0 + 16.0 * u, 0.0, TAU, 26, Color(1.0, 0.9, 0.4, 1.0 - u), 3.0)
			ui._icon(r.pings[id][0], c, 13)
		if id == r.place:
			ui.draw_circle(c + Vector2(0, -20), 7.0, INK)
			ui.draw_circle(c + Vector2(0, -20), 5.0, Color.WHITE)
			ui.draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -17), c + Vector2(4, -17), c + Vector2(0, -9)]), Color.WHITE)


# ---------------------------------------------------------------- the fight
## My own aim under the thumb: [held, side, slope, fires].
func thumb() -> Array:
	var ui: Control = screens.ui
	var main: Node3D = screens.main
	var top := float(_r().d.aim.slope)
	if ui.held("fire"):
		var v: Vector2 = ui.thumb
		var side := int(signf(v.x)) if absf(v.x) > 0.12 else int(main.hero_face)
		return [true, side, clampf(-v.y / maxf(absf(v.x), 0.3), -top, top), v.length() > SHOOTS]
	var up := int(Input.is_physical_key_pressed(KEY_W)) - int(Input.is_physical_key_pressed(KEY_S))
	var fire: bool = Input.is_physical_key_pressed(KEY_J) or Input.is_physical_key_pressed(KEY_SPACE)
	if up != 0:
		_keys_slope = clampf(_keys_slope + up * 0.012, -top, top)
	if up == 0 and not fire:
		return [false, 0, 0.0, false]
	return [true, int(main.hero_face), _keys_slope, fire]


## The button of what can be done here: its picture, and beside it what it is.
func _act(b: Dictionary, what: Array, on: bool, i: int) -> void:
	var ui: Control = screens.ui
	var c: Vector2 = b.c
	var r: float = b.r
	var col: Color = what[3]
	var words: String = what[1]
	var u := fposmod(ui._t * 1.1, 1.0)
	ui._push(c, ui._btn_scale("ract%d" % i))
	ui.draw_arc(c, r + 3.0 + 9.0 * u, 0.0, TAU, 44, Color(col, 1.0 - u), 4.0)
	ui._disc("ring", c, r)
	ui.Living.spot(ui, c, r * 0.79, Color(col, 0.75 if on else 0.5))
	match str(what[0]):
		"take":
			if what[2] == "":
				ui._icon("hand", c, r * 0.5)
			else:
				ui._pic(what[2], c, Vector2(r * 1.45, r * 0.8), Color.WHITE, 0.0)
		"climb": ui._icon(what[2], c, r * 0.55)
		"hide": ui._icon("hide", c, r * 0.5)
		"radio": ui._icon("gramophone", c, r * 0.5)
		"go":
			words = Words.t("ПЕРЕЙТИ: %s") % words
			ui._arrow(c, r * 0.42, 1.0, 1.0)
	ui._pop()
	var w := 250.0 if i == 0 else 170.0            # over the button: beside it the words lay on the fighter's face
	var box := Rect2(c.x - w * 0.5 if i == 0 else c.x + r + 8.0 - w, c.y - r - 50.0, w, 34)
	ui._pill(box, Color(0.07, 0.04, 0.15, 0.88), 12.0, 3.0, col)
	ui._fit(words, box.get_center() + Vector2(0, 7), 20, w - 22.0, Color.WHITE)


## The buttons over the fight.
func pad(L: Dictionary, side: float, big: float) -> void:
	var r := _r()
	for k in ["rage", "dash", "ability", "say"]:
		L.erase(k)
	L["rlow1"] = {"c": Vector2(105 - side, 440), "r": 47 * big, "label": "", "hidden": true, "col": BLUE}
	L["rlow2"] = {"c": Vector2(226 - side, 440), "r": 47 * big, "label": "", "hidden": true, "col": BLUE}
	L["fire"] = {"c": Vector2(1150 + side, 570), "r": 90 * big, "label": Words.t("ОГОНЬ") if not r.hand else "", "icon": "rate", "col": Color(0.88, 0.14, 0.18), "hold": true}
	if r.hand:
		L.fire.hidden = true
	var need: String = r.asks()
	L["rdash"] = {"c": Vector2(988 + side, 622), "r": 48 * big, "label": Words.t("ПОДКАТ"), "icon": "slide", "col": r.look.MOVE_COLOR.slide, "wait": r._dash_cd / float(r.d.dash.every), "call": need == "slide"}
	L["rjump"] = {"c": Vector2(1000 + side, 502), "r": 48 * big, "label": Words.t("ПРЫЖОК"), "icon": "jump", "col": r.look.MOVE_COLOR.jump, "wait": r._jump_cd / float(r.d.jump.every), "call": need == "jump"}
	if r.nade > 0:
		L["rnade"] = {"c": Vector2(1106 + side, 420), "r": 43 * big, "label": "x%d" % r.nade, "icon": "flame", "col": Color(1.0, 0.5, 0.15)}
	if r.med > 0:
		L["rmed"] = {"c": Vector2(1216 + side, 420), "r": 43 * big, "label": "x%d" % r.med, "icon": "medkit", "col": Color(0.3, 0.9, 0.4)}
	for i in range(3):
		L["rslot%d" % i] = {"rect": Rect2(640.0 - 235.0 + i * 160.0, 636, 150, 76), "label": "", "hidden": true, "col": Color.WHITE}
	var can: Array = r.acts()
	for i in range(can.size()):                      # one place under the right thumb for everything that can be done here
		L["ract%d" % i] = {"c": (ACT if i == 0 else ACT2) + Vector2(side, 0), "r": (54.0 if i == 0 else 44.0) * big, "label": "", "hidden": true, "col": can[i][3]}


func hud() -> void:
	var ui: Control = screens.ui
	var main: Node3D = screens.main
	var r := _r()
	if r.place == "":
		return
	# left: health, armour, kills
	ui._sx = -ui._ox * 0.85
	ui._pop()
	var f := clampf(main.hp / main.hp_max, 0.0, 1.0)
	ui._gauge(Rect2(62, 8, 312, 60), f, Color(0.88, 0.14, 0.18), ui._lag_hp)
	ui._face(ui.my_face(), Vector2(50, 50) + Vector2(sin(ui._t * 70.0), cos(ui._t * 57.0)) * 5.0 * ui._hurt, 39.0, Color.WHITE.lerp(Color(1.0, 0.35, 0.35), ui._hurt))
	ui._text("HP %d" % ceili(maxf(main.hp, 0.0)), Vector2(100, 46), 22, Color.WHITE)
	if r.armor > 0.0:
		ui._pill(Rect2(100, 72, 250, 13), INK, 6.0)
		ui._pill(Rect2(102, 74, 246.0 * clampf(r.armor / float(r.d.armor), 0.0, 1.0), 9), BLUE, 4.0)
	ui._icon("skull", Vector2(38, 116), 20)
	ui._text("%d" % r.kills, Vector2(66, 126), 28, Color.WHITE)
	if r.unseen() and main.hp > 0.0:
		ui._pill(Rect2(128, 98, 150, 34), Color(0.05, 0.02, 0.12, 0.75), 12.0, 2.0, Color(0.5, 0.75, 1.0))
		ui._fit(Words.t("СКРЫТ"), Vector2(203, 122), 20, 134, Color(0.7, 0.85, 1.0))
	# right: the map
	ui._sx = ui._ox * 0.85
	ui._pop()
	ui._pill(Rect2(1048, 8, 220, 144), Color(0.05, 0.02, 0.12, 0.8), 14.0, 3.0, Look.zone_color(r.zones.get(r.place, 0)))
	_map(Rect2(1054, 18, 208, 102), false)
	ui._fit(r.d.places[r.place].name, Vector2(1158, 143), 19, 204, Color.WHITE)
	ui._sx = 0.0
	ui._pop()
	# the middle: who is left, when the infection moves
	ui._pill(Rect2(536, 8, 208, 74), Color(0.05, 0.02, 0.12, 0.72), 14.0)
	ui._face(ui.my_face(), Vector2(572, 34), 17.0)
	ui._fit("%d" % r.alive, Vector2(616, 47), 36, 60, GOLD if r.alive <= 3 else Color.WHITE)
	ui._fit(_t(int(r.clock)), Vector2(700, 44), 25, 80, Color.WHITE)
	var next := -1.0
	for t in r.d.zone.times:
		if float(t) > r.clock:
			next = float(t) - r.clock
			break
	var last: float = float(r.d.zone.final) - r.clock
	if next < 0.0 and last > 0.0:
		next = last
	var hot: bool = next >= 0.0 and next < 20.0
	ui._fit(Words.t("Заражение: %s") % _t(ceili(next)) if next >= 0.0 else Words.t("ФИНАЛ"), Vector2(640, 72), 18, 196, Color(1.0, 0.45, 0.9) if hot and fposmod(ui._t, 0.6) < 0.3 else Color(0.85, 0.6, 1.0))
	for i in range(r.feed.size()):
		var q: Array = r.feed[i]
		var size := 21 if i == 0 else 18
		var w: float = minf(560.0, ui.font.get_string_size(q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) + 36.0
		ui._pill(Rect2(640.0 - w * 0.5, 91 + i * 32, w, 30), Color(0.05, 0.02, 0.12, 0.72 * clampf(q[2], 0.0, 1.0)), 15.0)
		ui._fit(q[0], Vector2(640, 113 + i * 32), size, 560, Color(q[1], clampf(q[2], 0.0, 1.0) * (1.0 if i == 0 else 0.7)))
	_edges(ui, main, r)
	if r.state == r.PLAY and main.mode == "play" and main.hp > 0.0:
		_buttons(ui, main, r)
	if main.hp <= 0.0:
		ui._banner(Words.t("ТЫ ВЫБЫЛ"), Color(1.0, 0.3, 0.3), 72, 1.0, 1.0)
	elif r.rank == 1:
		ui._banner(Words.t("ПОБЕДА"), GOLD, 84, 1.0, 1.0)
	elif r.clock < 5.0:
		ui._banner(Words.t("ВЫЖИВИ ПОСЛЕДНИМ"), GOLD, 60, r.clock, 5.0 - r.clock)
	if r._ws == null and r.state == r.PLAY:
		ui._fit(Words.t("Связь прервалась, возвращаемся…"), Vector2(640, 300), 32, 900, Color(1.0, 0.7, 0.4))
	if r.veil > 0.01:
		ui.draw_rect(ui.whole(), Color(0.02, 0.0, 0.05, r.veil))
		if r.go != "" and r.veil > 0.5:
			ui._fit(r.d.places[r.go].name, Vector2(640, 370), 60, 1000, Color(1, 1, 1, (r.veil - 0.5) * 2.0))


## Where the ways out are, when they are beyond the picture.
func _edges(ui: Control, main: Node3D, r: Node) -> void:
	var rows := {-1.0: 0, 1.0: 0}
	for e in r.d.places[r.place].exits:
		var off: float = float(e[1]) - main.cam.position.x
		var half: float = main.cam_half_w()
		if absf(off) < half - 0.6:
			continue
		var s := signf(off)
		var y: float = 262.0 + rows[s] * 52.0
		rows[s] += 1
		var x: float = 640.0 + s * (640.0 + ui._ox * 0.85 - 112.0)
		var col: Color = Look.zone_color(r.zones.get(e[0], 0))
		ui._pill(Rect2(x - 96, y - 21, 192, 42), Color(0.05, 0.02, 0.12, 0.66), 12.0, 2.0, col)
		ui._arrow(Vector2(x + s * 78.0, y), 11.0, s)
		ui._fit(r.d.places[e[0]].name, Vector2(x - s * 14.0, y + 7), 19, 142 if not r.lairs.has(e[0]) else 104, Color.WHITE)
		if r.lairs.has(e[0]):
			ui._icon("skull", Vector2(x - s * 75.0, y), 12)


func _buttons(ui: Control, main: Node3D, r: Node) -> void:
	var L: Dictionary = ui._layout()
	for i in [1, 2]:
		var b: Dictionary = L["rlow%d" % i]
		var on: bool = r.low == i
		ui._disc("ring", b.c, b.r)
		ui.Living.spot(ui, b.c, b.r * 0.8, Color(BLUE, 0.75 if on else 0.25))
		ui._icon(["crouch", "lie"][i - 1], b.c, b.r * 0.78, Color.WHITE if on else Color(0.86, 0.86, 0.92))
	for i in range(3):
		var rc: Rect2 = L["rslot%d" % i].rect
		var g: Variant = r.guns[i]
		var held: bool = i == r.slot
		ui._pill(rc, Color(0.06, 0.03, 0.13, 0.85), 12.0, 4.0 if held else 2.0, r.rare(int(g[1])) if g != null else Color(1, 1, 1, 0.25))
		if g == null:
			continue
		ui._pic(g[0], rc.position + Vector2(75, 28), Vector2(118, 40), Color.WHITE if held else Color(0.75, 0.75, 0.8), i * 1.0)
		var plenty: bool = float(r.d.guns[g[0]].mag) <= 0.0
		var spare := "∞" if int(g[3]) < 0 or float(r.d.guns[g[0]].ammo) <= 0.0 else "%d" % int(g[3])
		if not plenty:
			var now: int = r._mag if held else int(g[2])
			ui._fit("%d / %s" % [now, spare], rc.position + Vector2(75, 68), 19, 130, Color(1.0, 0.4, 0.35) if now == 0 else Color.WHITE)
		if held and main.reload_t > 0.0:
			ui._pill(Rect2(rc.position.x + 8, rc.end.y - 7, (rc.size.x - 16.0) * (1.0 - main.reload_t / main.reload_d), 5), GOLD, 2.0)
	var can: Array = r.acts()
	for i in range(can.size()):
		if L.has("ract%d" % i):
			_act(L["ract%d" % i], can[i], ui._down.get("ract%d" % i, false), i)
	if can.is_empty() and main.hp > 0.0:             # its place stays in sight, so that the thumb knows it
		var big := 1.18 if main.meta.s.set.big else 1.0
		var c: Vector2 = ACT + Vector2(ui._ox * 0.85, 0)
		ui._disc("ring", c, 54.0 * big, Color(1, 1, 1, 0.3))
		ui._icon("hand", c, 24.0 * big, Color(1, 1, 1, 0.3))
	if r.heal > 0.0:
		var u: float = 1.0 - r.heal / float(r.d.medkit.time)
		ui._pill(Rect2(500, 524, 280, 16), INK, 8.0)
		ui._pill(Rect2(502, 526, 276.0 * clampf(u, 0.0, 1.0), 12), Color(0.35, 1.0, 0.5), 6.0)
	if r.hand:                                       # the stick of my own aim
		var b: Dictionary = L.fire
		var v: Vector2 = ui.thumb.limit_length(1.0) if ui.held("fire") else Vector2.ZERO
		var hot := v.length() > SHOOTS
		ui._disc("ring", b.c, b.r)
		ui.Living.spot(ui, b.c, b.r * 0.8, Color(0.88, 0.14, 0.18, 0.55 if hot else 0.3))
		ui.draw_arc(b.c, b.r * SHOOTS, 0.0, TAU, 48, Color(1, 1, 1, 0.3), 3.0)
		var k: Vector2 = b.c + v * b.r
		ui.draw_circle(k, b.r * 0.36, INK)
		ui.draw_circle(k, b.r * 0.32, Color(1.0, 0.3, 0.25) if hot else Color(0.75, 0.75, 0.85))
		ui._icon("aim", k, b.r * 0.2)
