## The screens for playing together: the lobby (src/coop.gd) with its three places and the mode all choose from, the sheet
## behind the plus signs, and the profile with the pictures to pick from and the list of friends (src/account.gd, pals).
extends RefCounted

const Words := preload("res://src/words.gd")
const GOLD := Color(1.0, 0.82, 0.23)
const DIM := Color(0.72, 0.72, 0.86)
const GREEN := Color(0.5, 1.0, 0.6)
const EDGE := Color(0.42, 0.34, 0.72)
const PLACES := [300.0, 640.0, 980.0]      # mate, me, mate
const ROWS := 5                             # friends on a page
const CALLS := 4                            # and on the sheet of the lobby
const OURS := ["hero", "lisa", "mefody", "grom", "yuki", "survivor", "boss", "digger", "builder", "spitter",
	"hero_blood", "hero_frost", "hero_gold", "hero_neon", "hero_night", "hero_toxic", "grom_bear", "yuki_kitsune"]      # portraits to pick from
const SHEET := Rect2(190, 96, 900, 520)

var screens: RefCounted
var sheet := ""                 # over the lobby: "" | plus | pals; over the profile: "" | faces
var page := 0
var _rows: Array = []


func _ui() -> Control:
	return screens.ui


func _c() -> Node:
	return screens.main.coop


func _b(x: float, y: float, w: float, h: float, label := "", kind := "grey", more := {}) -> Dictionary:
	return screens._b(x, y, w, h, label, kind, more)


## Opens the lobby; makes one when there is none yet.
func enter() -> void:
	sheet = ""
	screens._go("coop")
	screens.back_to = "map"
	if _c().state == _c().OFF:
		_c().open()


# ---------------------------------------------------------------- where things stand
func layout(L: Dictionary) -> void:
	var c := _c()
	match c.state:
		c.OFF:
			L["make"] = _b(430, 420, 420, 92, Words.t("ЕЩЁ РАЗ"), "gold", {"ic": "retry", "size": 30})
			return
		c.SEEK, c.AGAIN:
			L["quit_seek"] = _b(480, 480, 320, 84, Words.t("ОТМЕНА"), "grey", {"size": 28})
			return
		c.CALLING:
			return
	if c.state == c.WAITING and c._pair:
		return
	if sheet == "plus":
		L["shut"] = _b(918, 184, 62, 58, "", "red", {"ic": "back", "size": 22})
		L["pals"] = _b(360, 270, 560, 104, Words.t("ДРУЗЬЯ"), "gold", {"ic": "friends", "size": 36})
		L["seek"] = _b(360, 394, 560, 104, Words.t("НАЙТИ НАПАРНИКА"), "violet", {"ic": "seek", "size": 36})
		return
	if sheet == "pals":
		L["shut"] = _b(1010, 104, 62, 58, "", "red", {"ic": "back", "size": 22})
		if not screens.main.account.signed():
			L["name_door"] = _b(480, 470, 320, 84, Words.t("ВОЙТИ"), "gold", {"size": 30})
			return
		_rows = friends()
		page = clampi(page, 0, maxi(0, (_rows.size() - 1) / CALLS))
		for k in range(CALLS):
			var i := page * CALLS + k
			if i < _rows.size() and String(_rows[i].doing) != "":
				L["call%d" % k] = _b(876, 189 + k * 80, 170, 60, Words.t("ПОЗВАТЬ"), "gold", {"size": 22})
		L["add"] = _b(465, 512, 350, 74, Words.t("ДОБАВИТЬ ДРУГА"), "grey", {"ic": "friend_add", "size": 24})
		if _rows.size() > CALLS:
			L["fprev"] = _b(226, 516, 74, 66, "", "grey", {"arrow": -1.0})
			L["fnext"] = _b(980, 516, 74, 66, "", "grey", {"arrow": 1.0})
		return
	L["m_l"] = _b(420, 88, 54, 60, "", "violet", {"arrow": -1.0})
	L["what"] = _b(484, 82, 312, 72, _short(c.about().name if c.what != "story" else Words.t(c._d().modes.story.name)), "red", {"ic": c._d().modes[c.what].icon, "size": 25})
	L["m_r"] = _b(806, 88, 54, 60, "", "violet", {"arrow": 1.0})
	if c.what == "story":
		L["n_l"] = _b(330, 162, 50, 46, "", "grey", {"arrow": -1.0})
		L["n_r"] = _b(900, 162, 50, 46, "", "grey", {"arrow": 1.0})
	for i in [0, 2]:
		if place_of(i).is_empty():
			L["plus%d" % i] = {"rect": Rect2(PLACES[i] - 120, 262, 240, 274), "label": "", "hidden": true, "col": Color.WHITE}
	L["guns"] = _b(330, 612, 250, 84, Words.t("ОРУЖИЕ"), "violet", {"ic": "arms", "size": 28})
	L["ready"] = _b(600, 604, 330, 96, Words.t("НЕ ГОТОВ") if c.ready_me or c.fetching() else Words.t("ГОТОВ"), "grey" if c.ready_me or c.fetching() else "gold", {"ic": "back" if c.ready_me or c.fetching() else "play", "size": 36, "off": c.mates.is_empty()})
	L["quit_lobby"] = _b(1016, 644, 230, 70, Words.t("ВЫЙТИ"), "red", {"ic": "home", "size": 26})


func _short(s: String) -> String:
	return s.to_upper()


## Who stands on place `i` of the picture: {} when it is free, {"me": true} in the middle.
func place_of(i: int) -> Dictionary:
	if i == 1:
		return {"me": true}
	var list: Array = _c().mates.values()
	var k := 0 if i == 0 else 1
	return list[k] if k < list.size() else {}


# ---------------------------------------------------------------- what the buttons do
func act() -> void:
	var ui := _ui()
	var c := _c()
	if ui.consume("make"):
		c.open()
	if ui.consume("quit_seek"):
		c.open()
	if ui.consume("shut"):
		sheet = ""
		c.note = ""
	if ui.consume("plus0") or ui.consume("plus2"):
		if c.mates.is_empty():
			sheet = "plus"
		else:                                     # a stranger can be looked for only alone: the friends at once
			_open_pals()
		screens.main.account.look()
	if ui.consume("pals"):
		_open_pals()
	if ui.consume("seek"):
		sheet = ""
		c.seek()
	if sheet == "pals":
		_turn_page()
		if ui.consume("name_door"):
			screens.main.account.open()
		if ui.consume("add"):
			screens.main.account.add_pal()
		for k in range(CALLS):
			if ui.consume("call%d" % k) and page * CALLS + k < _rows.size():
				_call(_rows[page * CALLS + k].nick)
	if ui.consume("quit_lobby"):
		c.leave()
		c.note = ""
		screens.main.mode = "map"
		return
	if not c.on() or c._pair and c.state == c.WAITING:
		return
	for way in [["m_l", -1], ["m_r", 1], ["what", 1]]:
		if ui.consume(way[0]):
			var all: Array = c._d().modes.keys()
			c.pick(all[posmod(all.find(c.what) + int(way[1]), all.size())])
	if ui.consume("n_l"):
		c.step(-1)
	if ui.consume("n_r"):
		c.step(1)
	if ui.consume("guns"):
		screens.main._set_mode("coop")
		screens.main.mode = "loadout"
	if ui.consume("ready"):
		if c.ready_me or c.fetching():
			c.set_ready(false)
		else:
			ready()


## I am ready. A mission of the story is told first to whoever has not heard it.
func ready() -> void:
	var c := _c()
	if c.mates.is_empty():
		return
	var id: String = c.mission()
	if id != "" and screens.main.meta.scene_new(id):
		screens.main.play_scene(id, func() -> void:
			screens.main.mode = "coop"
			c.set_ready(true))
	else:
		c.set_ready(true)


func _open_pals() -> void:
	sheet = "pals"
	page = 0


func _turn_page() -> void:
	if _ui().consume("fprev"):
		page = maxi(0, page - 1)
	if _ui().consume("fnext"):
		page += 1


func _call(nick: String) -> void:
	screens.main.account.pal("call", nick, _c().code)


# ---------------------------------------------------------------- the lobby
func draw() -> void:
	var ui := _ui()
	var c := _c()
	var about: Dictionary = c.about()
	if not ui._scenery("res://assets/ui/lobby.webp"):
		ui._thumb(about.place, ui.whole())
		ui._pill(ui.whole(), Color(0.03, 0.01, 0.09, 0.45), 0.0)
	screens._title(Words.t("ЛОББИ"))
	match c.state:
		c.OFF:
			ui._frame("panel", Rect2(290, 200, 700, 350))
			ui._fit(c.note if c.note != "" else Words.t("Сервер не отвечает"), Vector2(640, 300), 34, 600, Color.WHITE)
			if c.note in [Words.t("Сервер не отвечает"), Words.t("Не получилось связаться с сервером")]:
				ui._fit(Words.t("Чтобы играть вместе, открой: ") + String(c._d().site), Vector2(640, 360), 23, 620, GOLD)
			return
		c.SEEK:
			_waits(Words.t("Ищу напарника"), Words.t("Пока никого нет. Можно подождать или позвать друга") if c.sought > 20.0 else Words.t("Подойдёт любой, кто тоже ищет напарника"))
			var spin := Vector2(640, 336)
			ui.draw_arc(spin, 40.0, 0.0, TAU, 48, Color(0.07, 0.04, 0.16), 12.0, true)
			ui.draw_arc(spin, 40.0, ui._t * 4.0, ui._t * 4.0 + 2.0, 24, GREEN, 8.0, true)
			ui._text("%d:%02d" % [int(c.sought) / 60, int(c.sought) % 60], spin + Vector2(0, 9), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			return
		c.AGAIN:
			_waits(Words.t("Связь прервалась"), Words.t("Возвращаюсь в лобби"))
			return
		c.CALLING:
			_waits(Words.t("Соединяюсь"), "")
			return
	if c.state == c.WAITING and c._pair:
		_waits(Words.t("Напарник найден"), "")
		return
	for i in [0, 2, 1]:
		_place(i)
	_task(about)
	match sheet:
		"plus": _d_plus()
		"pals": _d_pals()


func _waits(head: String, sub: String) -> void:
	var ui := _ui()
	ui._frame("panel", Rect2(290, 160, 700, 440))
	ui._fit(head + ".".repeat(int(ui._t * 2.0) % 4), Vector2(640, 250), 40, 600, GOLD)
	ui._fit(sub, Vector2(640, 430), 24, 620, DIM)


## What is to be done, under the name of the mode, and how the lobby stands above the buttons.
func _task(about: Dictionary) -> void:
	var ui := _ui()
	var c := _c()
	var line := String(about.sub)
	if c.what == "story":                      # his number, his name, and what to do unless the name says it
		line = "%d. %s" % [c.nth + 1, about.name] + ("" if String(about.name).to_upper() in line else ". " + line)
	ui._pill(Rect2(390, 162, 500, 46), Color(0.05, 0.02, 0.12, 0.82), 16.0)
	ui._fit(line, Vector2(640, 192), 21, 476, Color.WHITE)
	var say := ""
	if c.mates.is_empty():
		say = (c.note + ". " if c.note != "" else "") + Words.t("Нажми на плюс и позови друзей")
	elif c.fetching():
		say = Words.t("Загружаю место боя") + ".".repeat(int(ui._t * 2.0) % 4)
	elif c.mates.values().any(func(m: Dictionary) -> bool: return m.busy):
		say = Words.t("Идёт бой: подожди друзей здесь")
	elif c.ready_me:
		say = Words.t("Ждём остальных") + ".".repeat(int(ui._t * 2.0) % 4)
	else:
		say = Words.t("Бой начнётся, когда все нажмут «Готов»")
	ui._fit(say, Vector2(640, 580), 22, 820, GOLD if c.mates.is_empty() else Color.WHITE)


## One of the three places: a hero with his name, or a plus.
func _place(i: int) -> void:
	var ui := _ui()
	var c := _c()
	var mid: float = PLACES[i]
	var big := 1.06 if i == 1 else 1.0
	var who := place_of(i)
	for k in range(4):
		ui._oval(Vector2(mid, 478), Vector2(150 - k * 22, 30 - k * 5) * big, Color(1.0, 0.8, 0.3, 0.12) if i == 1 else Color(0.6, 0.45, 1.0, 0.1))
	var plate := Rect2(mid - 130, 484, 260, 66)
	if who.is_empty():
		var beat: float = 1.0 + 0.04 * sin(ui._t * 3.0 + i)
		var name := "plus%d" % i
		ui._push(Vector2(mid, 350), beat * (1.0 - 0.1 * float(ui._press_k.get(name, 0.0))))
		ui.draw_arc(Vector2(mid, 350), 66.0, 0.0, TAU, 48, Color(0.07, 0.04, 0.16, 0.9), 14.0, true)
		ui.draw_circle(Vector2(mid, 350), 62.0, Color(0.16, 0.1, 0.34, 0.85))
		ui.draw_arc(Vector2(mid, 350), 66.0, 0.0, TAU, 48, GOLD, 5.0, true)
		ui._pill(Rect2(mid - 34, 344, 68, 12), Color.WHITE, 6.0)
		ui._pill(Rect2(mid - 6, 316, 12, 68), Color.WHITE, 6.0)
		ui._pop()
		ui._pill(plate, Color(0.05, 0.02, 0.12, 0.85), 16.0, 3.0, EDGE)
		ui._fit(Words.t("Позвать друга"), plate.get_center() + Vector2(0, 8), 23, 236, Color.WHITE)
		return
	var me: bool = who.has("me")
	var hero: String = screens.main.meta.hero().id if me else c._hero(who.hero).id
	var ok: bool = c.ready_me if me else who.ready
	var t: Texture2D = ui._maybe(screens.FACE_DIR + "card_" + hero + ".webp")
	if t != null:
		var k := minf(254.0 * big / t.get_height(), 290.0 / t.get_width())
		var sz := t.get_size() * k
		var breath: float = 1.0 + 0.008 * sin(ui._t * 2.2 + i * 1.9)
		ui.draw_set_transform_matrix(ui._base() * Transform2D(0.0, Vector2(mid, 482)) * Transform2D(0.0, Vector2(-1.0 if i == 2 else 1.0, breath), 0.0, Vector2.ZERO))
		ui.draw_texture_rect(t, Rect2(-sz.x * 0.5, -sz.y, sz.x, sz.y), false, Color(0.45, 0.45, 0.55) if not me and who.away else Color.WHITE)
		ui._pop()
	ui._pill(plate, Color(0.05, 0.02, 0.12, 0.88), 16.0, 3.0, GREEN if ok else GOLD if me else EDGE)
	var nick: String = screens.main.account.nick
	ui._fit((nick if nick != "" else Words.t("Ты")) if me else c.name_of(who), plate.position + Vector2(130, 29), 25, 236, Color.WHITE)
	var level: int = screens.main.level() if me else int(who.level)
	var sub: String = Words.t("ГОТОВ") if ok else Words.t("уровень %d") % level
	if not me and who.away:
		sub = Words.t("НЕТ СВЯЗИ")
	elif not me and who.busy:
		sub = Words.t("в бою")
	ui._fit(sub, plate.position + Vector2(130, 55), 19, 236, GREEN if ok else DIM)
	if ok:
		ui._icon("done", Vector2(plate.end.x - 6, plate.position.y + 4), 20)


func _sheet(head: String, r := SHEET) -> void:
	var ui := _ui()
	ui._veil(0.55)
	ui._frame("panel", r)
	ui._fit(head, Vector2(640, r.position.y + 62), 32, 560, GOLD)


func _d_plus() -> void:
	_sheet(Words.t("ПОЗВАТЬ В ЛОББИ"), Rect2(280, 160, 720, 380))


func _d_pals() -> void:
	var ui := _ui()
	_sheet(Words.t("КОГО ПОЗВАТЬ?"))
	if not screens.main.account.signed():
		ui._para(Words.t("Войди в аккаунт, и здесь появятся твои друзья."), Rect2(360, 280, 560, 150), 28, Color.WHITE, true)
		return
	for k in range(CALLS):
		var i := page * CALLS + k
		if i < _rows.size():
			_row(_rows[i], Rect2(222, 182 + k * 80, 836, 74), 640.0)
	if _rows.is_empty():
		ui._para(Words.t("Здесь пока пусто. Нажми «Добавить друга» и впиши его ник: он появится, когда ответит «Принять»."), Rect2(320, 270, 640, 170), 27, Color.WHITE, true)


## Faces of those who wait in the lobby, over the button of the map.
func faces(r: Rect2) -> void:
	var c := _c()
	var k := 0
	for m in c.mates.values():
		_ui()._face(c.face_of(m), Vector2(r.end.x - 6 - k * 40, r.position.y + 4), 22.0, Color(0.55, 0.55, 0.6) if m.away else Color.WHITE)
		k += 1


# ---------------------------------------------------------------- the profile and the friends
func open_friends(from := "map") -> void:
	page = 0
	sheet = ""
	screens._go("friends")
	screens.back_to = from
	screens.main.account.look()


## Friends whose phone is awake.
func awake() -> Array:
	return screens.main.account.pals.get("list", []).filter(func(f: Dictionary) -> bool: return String(f.doing) != "")


## When a friend was last seen, in words.
static func seen(f: Dictionary) -> String:
	match String(f.get("doing", "")):
		"menu": return Words.t("в сети")
		"lobby": return Words.t("в лобби")
		"fight": return Words.t("в бою")
	var s := int(f.get("ago", 0))
	if s < 3600:
		return Words.t("в сети %d мин назад") % maxi(1, s / 60)
	if s < 86400:
		return Words.t("в сети %d ч назад") % (s / 3600)
	return Words.t("в сети %d дн. назад") % (s / 86400)


## The friends: those who are here first, then by the time they were seen.
func friends() -> Array:
	var list: Array = screens.main.account.pals.get("list", []).duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if (String(a.doing) != "") != (String(b.doing) != ""):
			return String(a.doing) != ""
		return int(a.ago) < int(b.ago))
	return list


## Who asks to be a friend first, then the friends, then those who have not answered me.
func rows() -> Array:
	var p: Dictionary = screens.main.account.pals
	return p.get("asks", []).map(func(f: Dictionary) -> Dictionary: return f.merged({"asks": true})) + friends() + p.get("sent", []).map(func(n: String) -> Dictionary: return {"nick": n, "sent": true, "face": "hero", "level": 0})


## May this portrait be worn: the heroes that have joined, the skins that are mine, the others always?
func face_open(id: String) -> bool:
	if screens.main.tuning.skins.has(id):
		return screens.main.is_owned(id)
	for h in screens.main.meta.d.heroes:
		if h.id == id:
			return screens.main.meta.s.heroes.get(id, false)
	return true


func layout_friends(L: Dictionary) -> void:
	var a: Node = screens.main.account
	if sheet == "faces":
		L["shut"] = _b(1010, 104, 62, 58, "", "red", {"ic": "back", "size": 22})
		for i in range(OURS.size()):
			L["face%d" % i] = {"rect": Rect2(238 + (i % 6) * 136, 180 + (i / 6) * 108, 124, 104), "label": "", "hidden": true, "col": Color.WHITE}
		if a.ranked:
			L["photo"] = _b(652, 514, 396, 78, Words.t("ЗАГРУЗИТЬ ФОТО"), "gold", {"ic": "photo", "size": 27})
		L["as_hero"] = _b(232, 514, 396, 78, Words.t("КАК У ГЕРОЯ"), "violet", {"ic": "skins", "size": 27})
		return
	L["mug"] = {"rect": Rect2(60, 118, 116, 120), "label": "", "hidden": true, "col": Color.WHITE}
	L["new_mug"] = _b(196, 190, 224, 50, Words.t("СМЕНИТЬ АВАТАР"), "gold", {"size": 18})
	L["name_door"] = _b(60, 556, 360, 66, Words.t("АККАУНТ"), "violet", {"ic": "card", "size": 24, "off": not a.ranked})
	if not a.signed():
		return
	_rows = rows()
	page = clampi(page, 0, maxi(0, (_rows.size() - 1) / ROWS))
	for k in range(ROWS):
		var i := page * ROWS + k
		if i >= _rows.size():
			break
		var y := 164.0 + k * 76.0
		if _rows[i].get("asks", false):
			L["yes%d" % k] = _b(936, y + 8, 160, 56, Words.t("ПРИНЯТЬ"), "gold", {"size": 19})
			L["nope%d" % k] = _b(1104, y + 8, 116, 56, Words.t("НЕТ"), "grey", {"size": 19})
		elif _rows[i].get("sent", false):
			L["drop%d" % k] = _b(1104, y + 8, 116, 56, Words.t("ОТМЕНА"), "grey", {"size": 17})
		else:
			if String(_rows[i].doing) != "":
				L["bid%d" % k] = _b(1000, y + 8, 154, 56, Words.t("В ЛОББИ"), "gold", {"size": 20})
			L["drop%d" % k] = _b(1164, y + 8, 56, 56, "", "grey", {"ic": "trash", "size": 20})
	L["add"] = _b(740, 556, 350, 66, Words.t("ДОБАВИТЬ ДРУГА"), "gold", {"ic": "friend_add", "size": 24})
	if _rows.size() > ROWS:
		L["fprev"] = _b(480, 556, 70, 62, "", "grey", {"arrow": -1.0})
		L["fnext"] = _b(1150, 556, 70, 62, "", "grey", {"arrow": 1.0})


func act_friends() -> void:
	var ui := _ui()
	var a: Node = screens.main.account
	if sheet == "faces":
		if ui.consume("shut"):
			sheet = ""
		if ui.consume("photo"):
			a.add_pic()
		if ui.consume("as_hero"):
			_wear("")
		for i in range(OURS.size()):
			if ui.consume("face%d" % i):
				if face_open(OURS[i]):
					_wear(OURS[i])
				else:
					screens.say(Words.t("Этот портрет откроется вместе со скином") if screens.main.tuning.skins.has(OURS[i]) else Words.t("Этот портрет откроется вместе с героем"), false)
		return
	if ui.consume("mug") or ui.consume("new_mug"):
		sheet = "faces"
		return
	if ui.consume("name_door"):
		a.open()
	if ui.consume("add"):
		a.add_pal()
	_turn_page()
	for k in range(ROWS):
		var i := page * ROWS + k
		if i >= _rows.size():
			break
		var nick: String = _rows[i].nick
		if ui.consume("yes%d" % k):
			a.pal("yes", nick)
		if ui.consume("nope%d" % k):
			a.pal("no", nick)
		if ui.consume("bid%d" % k):
			enter()
			a.bid = nick                       # as soon as the lobby has its number
		if ui.consume("drop%d" % k):
			if _rows[i].get("sent", false):
				a.pal("drop", nick)
			else:
				screens.ask = {"text": Words.t("Убрать из друзей: %s?") % nick, "ok": Words.t("УБРАТЬ"), "yes": func() -> void: a.pal("drop", nick)}


## Puts on a portrait ("" = the one of the hero I play); the friends see it with the next word to the server.
func _wear(id: String) -> void:
	screens.main.meta.s.avatar = id
	screens.main._write_save()
	screens.main.account.look()
	screens.main.sfx.play("level")
	sheet = ""


func _d_faces() -> void:
	var ui := _ui()
	_sheet(Words.t("АВАТАРКА"))
	var worn: String = screens.main.meta.s.avatar
	for i in range(OURS.size()):
		var c := Vector2(300 + (i % 6) * 136, 232 + (i / 6) * 108)
		var open := face_open(OURS[i])
		if OURS[i] == worn:
			ui.draw_circle(c, 53.0, GOLD)
		ui._face(OURS[i], c, 45.0 * (1.0 - 0.08 * float(ui._press_k.get("face%d" % i, 0.0))), Color.WHITE if open else Color(0.36, 0.34, 0.44))
		if not open:
			ui._lock(c, 17)


func draw_friends() -> void:
	_d_profile()
	if sheet == "faces":
		_d_faces()


func _d_profile() -> void:
	var ui := _ui()
	var main: Node3D = screens.main
	var a: Node = main.account
	screens._title(Words.t("ПРОФИЛЬ"))
	ui._frame("panel", Rect2(30, 92, 420, 546))
	ui._frame("panel", Rect2(462, 92, 788, 546))
	var hero: Dictionary = main.meta.hero()
	ui._face(ui.my_face(), Vector2(118, 178), 56.0)
	ui._fit(a.nick if a.nick != "" else String(hero.name), Vector2(308, 146), 30, 224, Color.WHITE)
	ui._fit(Words.t("уровень %d") % main.level(), Vector2(308, 176), 21, 224, GOLD)
	var stars := 0
	for k in main.stars_best:
		stars += int(main.stars_best[k])
	main.mission_unlocked(0)
	var facts := [["map", Words.t("Пройдено миссий"), "%d / %d" % [main._front, main.tuning.missions.size()]], ["star", Words.t("Звёзды"), str(stars)], ["skull", Words.t("Убито"), str(main.meta.stat("kills"))],
		["badge", Words.t("Башня, этаж"), str(int(main.meta.s.tower))], ["horde", Words.t("Рекорд вылазки"), str(main.rogue_best)]]
	for i in range(facts.size()):
		var y := 250.0 + i * 58.0
		ui._pill(Rect2(56, y, 368, 50), Color(0.07, 0.04, 0.16, 0.8), 14.0)
		ui._icon(facts[i][0], Vector2(84, y + 25), 17)
		ui._fit_left(facts[i][1], Vector2(112, y + 33), 21, 200, DIM)
		ui._text(facts[i][2], Vector2(410, y + 34), 23, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	ui._text(Words.t("ДРУЗЬЯ"), Vector2(500, 144), 28, GOLD)
	if not a.signed():
		ui._para(Words.t("Войди в аккаунт, и здесь появятся твои друзья: кто в сети, кто когда заходил. Их можно звать в лобби одной кнопкой.") if a.ranked else Words.t("Друзья есть в игре на сайте: ") + String(main.meta.d.coop.site), Rect2(560, 280, 590, 150), 26, Color.WHITE, true)
		return
	var here := awake().size()
	var all: int = a.pals.get("list", []).size()
	if all > 0:
		ui._text(Words.t("в сети %d из %d") % [here, all], Vector2(1214, 142), 21, GREEN if here > 0 else DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	for k in range(ROWS):
		var i := page * ROWS + k
		if i >= _rows.size():
			break
		_row(_rows[i], Rect2(486, 164 + k * 76.0, 742, 72), 440.0)
	if _rows.is_empty():
		ui._para(Words.t("Здесь пока пусто. Нажми «Добавить друга» и впиши его ник: он появится, когда ответит «Принять».") if a.pals.has("list") else Words.t("Загружаю") + ".".repeat(int(ui._t * 2.0) % 4), Rect2(560, 290, 590, 130), 26, Color.WHITE, true)


## A friend: face, name, level, and when he was seen; `room` is left for the words.
func _row(f: Dictionary, r: Rect2, room: float) -> void:
	var ui := _ui()
	var on: bool = String(f.get("doing", "")) != ""
	ui._pill(r, Color(0.07, 0.04, 0.16, 0.85), 16.0, 2.0, GREEN if on else GOLD if f.get("asks", false) else EDGE)
	var face := String(f.get("face", "hero"))
	var c := r.position + Vector2(38, r.size.y * 0.5)
	ui._face(face if ui._maybe(ui.FACES + face + ".png") != null else "hero", c, 25.0, Color.WHITE if on or f.get("asks", false) else Color(0.62, 0.62, 0.7))
	if on:
		ui.draw_circle(c + Vector2(19, 18), 8.0, Color(0.05, 0.02, 0.1))
		ui.draw_circle(c + Vector2(19, 18), 5.5, GREEN)
	ui._fit_left(String(f.nick), r.position + Vector2(76, 32), 24, room - 76.0, Color.WHITE)
	var line := Words.t("хочет дружить") if f.get("asks", false) else Words.t("ещё не ответил") if f.get("sent", false) else Words.t("ур. %d") % int(f.level) + " · " + seen(f)
	ui._fit_left(line, r.position + Vector2(76, 58), 18, room - 76.0, GREEN if on else DIM)
