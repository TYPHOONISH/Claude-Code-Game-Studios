## The screens of the expedition (src/trail.gd): the map with its ways, the choice of a trophy, the trader, the meetings
## and the crossroads after a circle.
extends RefCounted

const Words := preload("res://src/words.gd")
const GOLD := Color(1.0, 0.82, 0.23)
const DIM := Color(0.72, 0.72, 0.86)
const BONE := Color(0.93, 0.9, 0.8)
## [disc, icon, name, what waits there]
const KINDS := {
	"fight": ["disc_red", "t_fight", "Бой", "Две-три волны, потом трофей на выбор."],
	"elite": ["disc_violet", "t_elite", "Сильный враг", "Меченый с охраной. Больнее, зато трофей будет редким."],
	"shop": ["disc_gold", "t_shop", "Торговец", "Мефодий меняет вещи на черепа. Откуда вещи, не спрашивай."],
	"event": ["disc_blue", "t_event", "Неизвестность", "Там кто-то есть. Или что-то. Или никого, и это хуже."],
	"fire": ["disc_green", "t_fire", "Костёр", "Можно отдохнуть или наточить трофей."],
	"chest": ["disc_gold", "t_chest", "Тайник", "Редкий трофей, если повезёт."],
	"boss": ["disc_red", "t_boss", "Хозяин круга", "Пути назад нет. Победишь, получишь легенду."]}
const GRADES := {-1: Color(0.62, 0.7, 0.5), 0: Color(0.55, 0.85, 1.0), 1: Color(0.86, 0.5, 1.0), 2: Color(1.0, 0.72, 0.2)}

var screens: RefCounted
var sel := -1                    # the place looked at on the map
var _was := ""


func _ui() -> Control:
	return screens.ui


func _t() -> RefCounted:
	return screens.main.trail


func _view() -> String:
	return _t().run().get("view", "map") if _t().on() else ""


## Where a place of the map stands on the screen.
func at(row: int, col: int) -> Vector2:
	var rows: Array = _t().run().map
	var many: int = rows[row].size()
	var wide: float = 1280.0 + screens.ui._ox * 1.3
	var x: float = 640.0 + ((row + 0.5) / rows.size() - 0.5) * (wide - 150.0) + 34.0
	return Vector2(x, 336.0 + (col - (many - 1) * 0.5) * (98.0 if many > 3 else 120.0) + 13.0 * sin(row * 2.4 + col * 1.7))


func layout(L: Dictionary) -> void:
	var t: RefCounted = _t()
	match _view():
		"map":
			var ways: Array = t.ways()
			if not sel in ways:
				sel = ways[ways.size() / 2] if not ways.is_empty() else -1
			for col in ways:
				var c := at(int(t.run().row) + 1, col)
				L["way_%d" % col] = {"rect": Rect2(c - Vector2(58, 50), Vector2(116, 100)), "hidden": true}
			var k := 0
			for id in t.run().boons:
				if k < 14:
					L["boon_" + id] = {"rect": Rect2(498 + k * 54, 74, 50, 50), "hidden": true}
				k += 1
			L["walk"] = screens._b(1010, 610, 250, 94, Words.t("В ПУТЬ"), "gold", {"ic": "play", "size": 36})
			L["quit_run"] = screens._b(34, 560, 230, 70, Words.t("ОТСТУПИТЬ"), "red", {"size": 24})
		"trophy":
			for i in range(t.run().offer.size()):
				L["take_%d" % i] = {"rect": Rect2(106 + i * 364, 176, 340, 350), "hidden": true}
			L["skip_boon"] = screens._b(430, 560, 420, 70, Words.t("Не брать: +%d черепов") % int(t.d.skip), "grey", {"size": 24})
		"shop":
			for i in range(t.run().stock.size()):
				L["buy_%d" % i] = {"rect": Rect2(292 + i * 244, 176, 236, 330), "hidden": true}
			L["heal_run"] = screens._b(292, 530, 358, 70, Words.t("Бинты +30%%: %d") % int(t.d.heal[0]), "grey", {"size": 24})
			L["roll"] = screens._b(662, 530, 358, 70, Words.t("Новый товар: %d") % t.roll_cost(), "grey", {"size": 24})
			L["on_way"] = screens._b(1010, 620, 250, 90, Words.t("В ПУТЬ"), "gold", {"ic": "play", "size": 36})
		"event":
			if t.run().said != "":
				L["on_way"] = screens._b(790, 480, 330, 92, Words.t("ДАЛЬШЕ"), "gold", {"ic": "play", "size": 36})
			else:
				var many: int = t.event().options.size()
				for i in range(many):
					L["say_%d" % i] = {"rect": Rect2(650, 190 + i * 128 + (3 - many) * 50, 590, 116), "hidden": true}
		"clear":
			L["deeper"] = screens._b(660, 430, 380, 104, Words.t("ГЛУБЖЕ"), "gold", {"ic": "play", "size": 40})
			L["home_run"] = screens._b(240, 430, 380, 104, Words.t("УЙТИ С ДОБЫЧЕЙ"), "grey", {"size": 28})


func act() -> void:
	var ui: Control = _ui()
	var t: RefCounted = _t()
	if not t.on():
		screens.main.mode = "missions"
		return
	match _view():
		"map":
			for col in t.ways():
				if ui.consume("way_%d" % col):
					if sel == col:
						_go()
						return
					sel = col
			for id in t.run().boons:
				if ui.consume("boon_" + id):
					screens.say("%s: %s" % [t.d.boons[id].name, t.d.boons[id].about], true, "page")
			if ui.consume("walk"):
				_go()
			elif ui.consume("quit_run"):
				screens.ask = {"text": Words.t("Закончить вылазку и забрать добычу? Упадёшь дальше, останется только половина."), "ok": Words.t("ОТСТУПИТЬ"), "yes": t.leave}
		"trophy":
			for i in range(t.run().offer.size()):
				if ui.consume("take_%d" % i):
					screens.main.sfx.play("level")
					t.choose(i)
					return
			if ui.consume("skip_boon"):
				t.choose(-1)
		"shop":
			for i in range(t.run().stock.size()):
				if ui.consume("buy_%d" % i) and t.run().stock[i] != "":
					var name: String = t.d.boons[t.run().stock[i]].name
					if t.buy(i):
						screens.say(Words.t("Получено: %s") % name)
					else:
						_poor()
			if ui.consume("heal_run") and float(t.run().hp) < 1.0:
				if t.bandage():
					screens.main.sfx.play("buy")
				else:
					_poor()
			if ui.consume("roll"):
				if t.reroll():
					screens.main.sfx.play("page")
					ui._scr_t = 0.0
				else:
					_poor()
			if ui.consume("on_way"):
				t.move_on()
		"event":
			if ui.consume("on_way"):
				t.move_on()
				return
			for i in range(t.event().options.size()):
				if ui.consume("say_%d" % i):
					screens.main.sfx.play("page" if t.answer(i) else "deny")
					return
		"clear":
			if ui.consume("deeper"):
				t.deeper()
			elif ui.consume("home_run"):
				t.leave()


func _go() -> void:
	if sel >= 0 and _t().go(sel):
		screens.main.sfx.play("dash")
		sel = -1


func _poor() -> void:
	screens.say(Words.t("Не хватает черепов"), false)


# ---------------------------------------------------------------- drawing
func draw() -> void:
	if not _t().on():
		return
	var ui: Control = _ui()
	if _was != _view():                          # every page of the run comes in anew
		_was = _view()
		ui._scr_t = 0.0
	if ui._scenery("res://assets/ui/trail.webp"):
		ui._veil(0.2 if _was == "map" else 0.6)
	else:
		ui._veil(0.62 if _was == "map" else 0.8)
	match _was:
		"map": _d_map()
		"trophy": _d_trophy()
		"shop": _d_shop()
		"event": _d_event()
		"clear": _d_clear()


## A soft light behind something round.
func _glow(c: Vector2, r: float, col: Color, far: float) -> void:
	_ui()._pill(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), Color(col.darkened(0.5), 0.9), 999.0, 0.0, col, far)


## A few words in the middle of a box, however many lines they take.
func _words(s: String, r: Rect2, size: int, col: Color) -> void:
	var f := ThemeDB.fallback_font
	var tall := f.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, size).y
	var up := maxf(0.0, (r.size.y - tall) * 0.5)
	_ui()._para(s, Rect2(r.position + Vector2(0, up), Vector2(r.size.x, r.size.y - up)), size, col)


## Health and skulls of the run: they stand on every page.
func _purse(x := 34.0, y := 78.0) -> void:
	var ui: Control = _ui()
	var run: Dictionary = _t().run()
	ui._icon("heart", Vector2(x + 18, y + 22), 22.0 + 1.5 * sin(ui._t * 4.0))
	ui._gauge(Rect2(x + 40, y + 3, 196, 38), float(run.hp), Color(0.9, 0.2, 0.3))
	ui._text("%d%%" % int(round(float(run.hp) * 100.0)), Vector2(x + 138, y + 30), 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	ui._pill(Rect2(x + 252, y + 1, 124, 42), Color(0.1, 0.06, 0.2, 0.92), 999.0, 3.0, Color(0.42, 0.34, 0.72))
	ui._icon("skull", Vector2(x + 274, y + 22), 23)
	ui._text("%d" % int(run.skulls), Vector2(x + 330, y + 32), 25, BONE, HORIZONTAL_ALIGNMENT_CENTER)


func _d_map() -> void:
	var ui: Control = _ui()
	var t: RefCounted = _t()
	var run: Dictionary = t.run()
	var ways: Array = t.ways()
	ui._frame("violet", Rect2(346, 10, 240, 64))
	ui._fit(Words.t("Круг %d") % (int(run.circle) + 1), Vector2(466, 52), 32, 172, Color.WHITE)
	_purse()
	var k := 0
	for id in run.boons:
		if k < 14:
			_boon(id, Vector2(523 + k * 54, 99), 22.0)
			if t.have(id) > 1:
				ui._text("%d" % t.have(id), Vector2(541 + k * 54, 120), 17, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		k += 1
	# the ways: a dotted path, bright where the hunter may go
	for row in range(run.map.size() - 1):
		for col in range(run.map[row].size()):
			for to in run.map[row][col].to:
				var now: bool = row == int(run.row) and col == int(run.col)
				var gone := row < int(run.row)
				_path(at(row, col), at(row + 1, int(to)), Color(GOLD, 0.95) if now else Color(0.75, 0.7, 0.95, 0.16 if gone else 0.38), now)
	for row in range(run.map.size()):
		for col in range(run.map[row].size()):
			_place(row, col, ways)
	if int(run.row) >= 0:
		var me := at(int(run.row), int(run.col))
		ui._face(ui.my_face(), me + Vector2(0, -8.0 + 3.0 * sin(ui._t * 2.6)), 34.0)
	if sel < 0:
		return
	var n: Dictionary = run.map[int(run.row) + 1][sel]
	var kd: Array = KINDS[n.k]
	var r := Rect2(284, 560, 706, 146)
	ui._frame("slot", r)
	var shot := Rect2(r.position + Vector2(14, 14), Vector2(180, 118))
	if n.k in ["fight", "elite", "boss"]:
		ui._thumb(n.place, shot, sel)
	else:
		ui._disc(kd[0], shot.get_center(), 52.0)
		ui._icon(kd[1], shot.get_center(), 36)
	var name: String = Words.t(kd[2]) if n.k != "boss" else String(t.d.bosses[int(run.circle) % t.d.bosses.size()])
	ui._fit(name, Vector2(r.position.x + 445, r.position.y + 48), 32, 480, GOLD)
	ui._para(Words.t(kd[3]), Rect2(r.position + Vector2(206, 60), Vector2(480, 74)), 23, Color.WHITE, true)


func _path(a: Vector2, b: Vector2, col: Color, live: bool) -> void:
	var ui: Control = _ui()
	var far := a.distance_to(b)
	var way := (b - a) / far
	var s := 52.0 + (fposmod(ui._t * 26.0, 17.0) if live else 0.0)
	while s < far - 50.0:
		ui.draw_circle(a + way * s, 4.2 if live else 3.2, col)
		s += 17.0


func _place(row: int, col: int, ways: Array) -> void:
	var ui: Control = _ui()
	var run: Dictionary = _t().run()
	var n: Dictionary = run.map[row][col]
	var kd: Array = KINDS[n.k]
	var c := at(row, col)
	var open: bool = row == int(run.row) + 1 and col in ways
	var gone: bool = row <= int(run.row)
	var come: float = ui._enter(0.04 * row + 0.02 * col)
	if come < 0.01:
		return
	var rad := 52.0 if n.k == "boss" else 40.0
	if open:
		rad *= 1.0 + 0.05 * sin(ui._t * 4.0 + col)
		_glow(c, rad - 4.0, GOLD, 30.0 if sel == col else 14.0)
	if open and sel == col:
		ui.draw_arc(c, rad + 9.0, 0.0, TAU, 48, GOLD, 4.5, true)
	var tone := Color.WHITE if open else Color(0.34, 0.32, 0.45) if gone else Color(0.72, 0.7, 0.86)
	ui._push(c, come * (1.0 - 0.1 * float(ui._press_k.get("way_%d" % col, 0.0)) if open else come))
	ui._disc(kd[0], c, rad, tone)
	ui._icon(kd[1], c, rad * 0.66, tone)
	ui._pop()


## A trophy on a disc of the colour of its grade.
func _boon(id: String, c: Vector2, r: float) -> void:
	var ui: Control = _ui()
	var b: Dictionary = _t().d.boons[id]
	var col: Color = GRADES[int(b.rare)]
	ui.draw_circle(c, r + 2.0, Color(0.04, 0.02, 0.09))
	ui.draw_circle(c, r, Color(col.darkened(0.62), 0.96))
	ui.draw_arc(c, r - 1.0, 0.0, TAU, 40, col, maxf(2.0, r * 0.07), true)
	ui._icon(b.icon, c, r * 0.68)


## The card of a trophy: in the choice and on the shelf.
func _card(id: String, r: Rect2, name: String, delay: float) -> void:
	var ui: Control = _ui()
	var b: Dictionary = _t().d.boons[id]
	var col: Color = GRADES[int(b.rare)]
	var come: float = ui._enter(delay, 0.4)
	if come < 0.01:
		return
	ui._push(r.get_center(), come * (1.0 - 0.08 * float(ui._press_k.get(name, 0.0))))
	ui._frame("slot_on" if int(b.rare) > 0 else "slot", r)
	var mid := r.get_center().x
	var big := r.size.x > 300.0
	var c := Vector2(mid, r.position.y + (92.0 if big else 80.0) + 3.0 * sin(ui._t * 2.4 + delay * 20.0))
	_glow(c, 56.0 if big else 44.0, col, 26.0 + 5.0 * sin(ui._t * 2.0 + delay * 9.0))
	_boon(id, c, 58.0 if big else 46.0)
	ui._fit(Words.t({-1: "", 0: "ОБЫЧНЫЙ", 1: "РЕДКИЙ", 2: "ЛЕГЕНДА"}[int(b.rare)]), Vector2(mid, r.position.y + (176 if big else 152)), 17, r.size.x - 60, col)
	ui._fit(b.name, Vector2(mid, r.position.y + (212 if big else 184)), 32 if big else 25, r.size.x - 44, Color.WHITE)
	ui._para(b.about, Rect2(r.position + Vector2(26, 224 if big else 194), Vector2(r.size.x - 52, 78 if big else 74)), 22 if big else 19, Color(1, 1, 1, 0.85), true)
	if int(b.rare) > 0:
		ui._glint(r.grow(-15.0), delay * 4.0, 3.0)
	ui._pop()


func _d_trophy() -> void:
	var ui: Control = _ui()
	var run: Dictionary = _t().run()
	var L: Dictionary = screens.layout()
	_purse()
	ui._text(Words.t("ВЫБЕРИ ТРОФЕЙ"), Vector2(700, 142), 44, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	for i in range(run.offer.size()):
		var n := "take_%d" % i
		var r: Rect2 = L[n].rect
		_card(run.offer[i], r, n, 0.12 * i)
		var had: int = _t().have(run.offer[i])
		if had > 0 and ui._enter(0.12 * i + 0.3) > 0.9:
			ui._fit(Words.t("уже взято: %d") % had, Vector2(r.get_center().x, r.end.y - 22), 17, 260, GOLD)


func _d_shop() -> void:
	var ui: Control = _ui()
	var t: RefCounted = _t()
	var L: Dictionary = screens.layout()
	_purse()
	ui._fit(Words.t("Торговец"), Vector2(780, 126), 42, 480, GOLD)
	ui._face("mefody", Vector2(156, 272 + 3.0 * sin(ui._t * 1.8)), 100.0)
	ui._para(Words.t("«Подходи, не бойся. Кусаюсь только ценами»."), Rect2(38, 396, 238, 130), 22, Color.WHITE, true)
	for i in range(t.run().stock.size()):
		var n := "buy_%d" % i
		var r: Rect2 = L[n].rect
		var id: String = t.run().stock[i]
		if id == "":
			ui._frame("slot", r, Color(0.6, 0.6, 0.7))
			ui._fit(Words.t("ПРОДАНО"), r.get_center() + Vector2(0, 8), 26, r.size.x - 50, DIM)
			continue
		_card(id, r, n, 0.08 * i)
		if ui._enter(0.08 * i + 0.25) > 0.9:
			var price: int = t.cost(id)
			ui._icon("skull", Vector2(r.get_center().x - 32, r.end.y - 38), 21)
			ui._text("%d" % price, Vector2(r.get_center().x + 16, r.end.y - 28), 28, BONE if int(t.run().skulls) >= price else Color(1.0, 0.35, 0.35), HORIZONTAL_ALIGNMENT_CENTER)


func _d_event() -> void:
	var ui: Control = _ui()
	var t: RefCounted = _t()
	var e: Dictionary = t.event()
	var L: Dictionary = screens.layout()
	var kd: Array = KINDS[t.node().k]
	_purse()
	ui._frame("panel", Rect2(40, 140, 590, 480))
	var c := Vector2(335, 256 + 3.0 * sin(ui._t * 1.9))
	var pic: Texture2D = ui._maybe("res://assets/ui/events/%s.webp" % e.id)
	if pic != null:
		ui._crop(pic, Rect2(64, 160, 542, 192), 0.5 + 0.04 * sin(ui._t * 0.4), 18.0, 0.08)
	else:
		_event_disc(e, kd, c)
	ui._fit(e.name, Vector2(335, 384), 36, 480, GOLD)
	ui._para(e.text, Rect2(86, 402, 498, 176), 24, Color.WHITE, true)
	if t.run().said != "":
		ui._frame("slot_on", Rect2(650, 220, 590, 230))
		ui._para(t.run().said, Rect2(690, 262, 510, 160), 30, Color.WHITE, true)
		return
	for i in range(e.options.size()):
		var n := "say_%d" % i
		var o: Dictionary = e.options[i]
		var r: Rect2 = L[n].rect
		var ok: bool = t.can(o)
		ui._push(r.get_center(), ui._enter(0.08 * i) * (1.0 - 0.05 * float(ui._press_k.get(n, 0.0))))
		ui._frame("slot", r, Color.WHITE if ok else Color(0.5, 0.5, 0.6))
		ui._icon(o.icon, r.position + Vector2(66, 58), 32, Color.WHITE if ok else Color(0.4, 0.4, 0.5))
		_words(o.name, Rect2(r.position + Vector2(118, 22), Vector2(440, 72)), 25, Color.WHITE if ok else DIM)
		ui._pop()


## A meeting whose picture is not painted: the face of the one who waits there, or the sign of the place.
func _event_disc(e: Dictionary, kd: Array, c: Vector2) -> void:
	var ui: Control = _ui()
	_glow(c, 72.0, Color(1.0, 0.55, 0.2) if e.id == "fire" else Color(0.55, 0.45, 1.0), 40.0 + 4.0 * sin(ui._t * 2.0))
	if e.face != "":
		ui._face(e.face, c, 74.0)
	else:
		ui._disc(kd[0], c, 74.0)
		ui._icon(kd[1], c, 50)


func _d_clear() -> void:
	var ui: Control = _ui()
	var run: Dictionary = _t().run()
	ui._frame("panel", Rect2(180, 96, 920, 490))
	ui._confetti()
	ui._fit(Words.t("КРУГ %d ПРОЙДЕН") % (int(run.circle) + 1), Vector2(640, 196), 58, 780, GOLD)
	ui._para(Words.t("Дальше темнее, враги сильнее, а добыча больше. Или домой, пока цел."), Rect2(270, 222, 740, 90), 27, Color.WHITE, true)
	_purse(300.0, 336.0)
	ui._icon("gem", Vector2(764, 358), 23)
	ui._text("%d" % int(run.gems), Vector2(808, 368), 25, Color(0.45, 0.8, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	ui._coin(Vector2(872, 358), 19.0)
	ui._text("%d" % int(int(run.coins) * float(_t().d.pay)), Vector2(926, 368), 25, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
