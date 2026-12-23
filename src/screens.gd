## Every menu screen around the fight: the world map, locations, arsenal details, heroes, skills, goals, bestiary,
## diary, season pass, shop, settings and cutscenes. ui_layer.gd asks this object for the buttons (layout), the
## picture (draw) and lets it react (act). Everything lives in the same 1280x720 space as the HUD.
extends RefCounted

const GOLD := Color(1.0, 0.82, 0.23)
const DIM := Color(1, 1, 1, 0.72)
const TABS := [["title", "ГЛАВНАЯ", "home"], ["map", "КАРТА", "map"], ["armory", "АРСЕНАЛ", "arms"], ["heroes", "ГЕРОИ", "skins"], ["skills", "НАВЫКИ", "skills"],
	["goals", "ЗАДАНИЯ", "done"], ["bestiary", "БЕСТИАРИЙ", "book"], ["pass", "ПРОПУСК", "badge"], ["shop", "МАГАЗИН", "coins"]]
const FACE_DIR := "res://assets/ui/story/"
const HEADS := "res://assets/ui/heads/"

var ui: Control
var main: Node3D
var back_to := "title"          # where the settings and the diary return
var item := "pistol"            # shown on the weapon screen
var hero_sel := "vesper"
var node_sel := "hp"
var goal_tab := 0
var goal_page := 0
var beast := 0
var diary_page := 0
var ask := {}                   # an open question {text, yes, ok}
var note := ""                  # a line about the last action
var note_t := 0.0
var how_back := false           # the how-to was opened from the settings
var _dots := {}
var _dots_at := -1.0


# ---------------------------------------------------------------- helpers
func say(s: String, ok := true) -> void:
	note = s
	note_t = 2.6
	main.sfx.play("buy" if ok else "deny")


func _b(x: float, y: float, w: float, h: float, label := "", kind := "grey", more := {}) -> Dictionary:
	var b := {"rect": Rect2(x, y, w, h), "label": label, "kind": kind, "col": Color.WHITE}
	b.merge(more, true)
	return b


func dots() -> Dictionary:
	if absf(ui._t - _dots_at) > 0.4 or _dots_at < 0.0:
		_dots_at = ui._t
		_dots = main.meta.dots(main.day, main.level())
	return _dots


## Can the location of the map be entered?
func chapter_open(c: Dictionary) -> bool:
	if c.has("missions"):
		return main.mission_unlocked(main.mission_index(c.missions[0]))
	return main.won(c.get("after", ""))


func chapter_stars(c: Dictionary) -> Array:
	var got := 0
	for id in c.get("missions", []):
		got += int(main.stars_best.get(id, 0))
	return [got, c.get("missions", []).size() * 3]


## What can be started in a location: its missions, its modes, and today's trial when it falls here.
func cards(c: Dictionary) -> Array:
	var out: Array = []
	for id in c.get("missions", []):
		var i: int = main.mission_index(id)
		var m: Dictionary = main.tuning.missions[i]
		out.append({"mission": i, "name": m.name, "sub": m.sub, "place": m.place, "about": m.brief, "open": main.mission_unlocked(i), "stars": int(main.stars_best.get(id, 0))})
	for id in c.get("modes", []):
		var m: Dictionary = main.meta.d.modes[id]
		out.append({"mode": id, "name": m.name, "sub": m.sub, "place": m.place, "about": m.about, "open": main.won(m.get("after", "")), "icon": m.icon})
	var t: Dictionary = main.trial()
	if t.chapter == c.id and main.won("metro_platform"):
		var md: Dictionary = main.meta.d.mods[t.mod]
		out.append({"mode": "daily", "name": "Испытание дня", "sub": "Награда получена" if int(main.meta.s.daily_day) >= main.day else "Награда: 150 монет, 2 кр.", "place": t.place, "icon": "calendar",
			"about": "Убей %d. Условие «%s»: %s." % [int(main.meta.d.daily.target), md.name, md.about], "open": true, "daily": true})
	return out


func chapter() -> Dictionary:
	return main.meta.d.chapters[main.chapter_sel]


# ---------------------------------------------------------------- layout
func layout() -> Dictionary:
	var L := {}
	if not ask.is_empty():
		L["yes"] = _b(400, 440, 230, 80, ask.ok, "gold")
		L["no"] = _b(650, 440, 230, 80, "ОТМЕНА")
		return L
	var m: String = main.mode
	match m:
		"scene":
			L["scene"] = {"rect": Rect2(-ui._ox, 0, 1280 + ui._ox * 2, 720), "label": "", "hidden": true, "col": Color.WHITE}
			L["skip"] = _b(1070 + ui._ox * 0.85, 40, 190, 60, "ПРОПУСТИТЬ", "grey", {"size": 20})
			return {"skip": L.skip, "scene": L.scene}
		"title": _l_title(L)
		"map": _l_map(L)
		"missions": _l_place(L)
		"armory": _l_armory(L)
		"weapon": _l_weapon(L)
		"heroes": _l_heroes(L)
		"skills": _l_skills(L)
		"goals": _l_goals(L)
		"bestiary": _l_bestiary(L)
		"diary": _l_diary(L)
		"pass": _l_pass(L)
		"shop": _l_shop(L)
		"settings": _l_settings(L)
	if m != "settings" or back_to != "pause":
		for i in range(TABS.size()):
			L["tab_" + TABS[i][0]] = {"rect": Rect2(10 + i * 140, 652, 140, 66), "label": TABS[i][1], "tab": TABS[i][0], "icon": TABS[i][2], "col": Color.WHITE}
		if m != "settings":
			L["gear"] = _b(968, 12, 74, 62, "", "grey", {"icon": "gear"})
	return L


func _l_title(L: Dictionary) -> void:
	# the picture has these three painted on it: invisible areas over them
	L["play"] = {"rect": Rect2(467, 329, 421, 107), "label": "", "hidden": true, "col": Color.WHITE}
	L["go_armory"] = {"rect": Rect2(478, 452, 406, 88), "label": "", "hidden": true, "col": Color.WHITE}
	L["go_settings"] = {"rect": Rect2(478, 559, 406, 88), "label": "", "hidden": true, "col": Color.WHITE}
	L["go_shop"] = _b(1044, 136, 224, 70, "МАГАЗИН", "gold", {"ic": "coins", "size": 25, "dot": "shop"})
	L["go_pass"] = _b(1044, 212, 224, 70, "ПРОПУСК", "violet", {"ic": "badge", "size": 25, "dot": "pass"})
	L["go_goals"] = _b(1044, 288, 224, 70, "ЗАДАНИЯ", "grey", {"ic": "done", "size": 25, "dot": "goals"})
	L["go_diary"] = _b(1044, 364, 224, 70, "СЮЖЕТ", "grey", {"ic": "scroll", "size": 25})


func _l_map(L: Dictionary) -> void:
	var list: Array = main.meta.d.chapters
	for i in range(list.size()):
		var at := Vector2(list[i].at[0], list[i].at[1])
		var w: float = 250.0 if list[i].id in ["cemetery", "city", "lab", "base"] else 190.0
		L["place_%d" % i] = {"rect": Rect2(at.x - w * 0.5, at.y - 32, w, 64), "label": "", "col": Color.WHITE, "chapter": i}
	L["go_shop"] = _b(1088, 130, 184, 62, "МАГАЗИН", "gold", {"ic": "coins", "size": 21, "dot": "shop"})
	L["go_armory"] = _b(1088, 198, 184, 62, "АРСЕНАЛ", "grey", {"ic": "arms", "size": 21})
	L["go_heroes"] = _b(1088, 266, 184, 62, "ГЕРОИ", "grey", {"ic": "skins", "size": 21})
	L["go_diary"] = _b(1088, 334, 184, 62, "СЮЖЕТ", "grey", {"ic": "scroll", "size": 21})
	if chapter_open(chapter()):
		L["enter"] = _b(1062, 556, 198, 78, "ИГРАТЬ", "gold", {"ic": "play", "size": 28})


func _l_place(L: Dictionary) -> void:
	var list := cards(chapter())
	var w := minf(290.0, (1240.0 - 12.0 * (list.size() - 1)) / list.size())
	var x := 640.0 - (w * list.size() + 12.0 * (list.size() - 1)) * 0.5
	for i in range(list.size()):
		L["card_%d" % i] = {"rect": Rect2(x + i * (w + 12.0), 134, w, 330), "label": "", "col": Color.WHITE, "card": list[i]}
	L["to_map"] = _b(40, 548, 240, 84, "КАРТА", "grey", {"ic": "back"})
	if main.card_sel < list.size() and list[main.card_sel].open:
		L["start"] = _b(960, 548, 280, 84, "НАЧАТЬ", "gold", {"ic": "play"})


func _l_armory(L: Dictionary) -> void:
	L["arm0"] = _b(330, 92, 300, 56, "ОРУЖИЕ", "gold" if main.armory_tab == 0 else "grey", {"ic": "arms", "size": 25})
	L["arm1"] = _b(650, 92, 300, 56, "СКИНЫ", "gold" if main.armory_tab == 1 else "grey", {"ic": "skins", "size": 25})
	var ids: Array = main.ARMORY_TABS[main.armory_tab]
	for k in range(ids.size()):
		L["up_" + ids[k]] = {"rect": Rect2(34 + (k % 5) * 244, 156 + (k / 5) * 246, 236, 238), "label": "", "col": Color.WHITE}


func _l_weapon(L: Dictionary) -> void:
	L["to_armory"] = _b(40, 566, 220, 74, "НАЗАД", "grey", {"ic": "back", "size": 26})
	if not main.is_owned(item):
		L["buy"] = _b(700, 380, 400, 90, "КУПИТЬ: %d" % int(main.tuning[item].cost), "gold", {"ic": "coin", "off": main.total_coins < int(main.tuning[item].cost)})
		return
	for n in range(3):
		var id: String = item + axes()[n].id
		var full: bool = main.upgrade_level(id) >= int(main.tuning.armory.max_level)
		L["axis%d" % n] = _b(1010, 156 + n * 122, 218, 78, "МАКС" if full else str(main.upgrade_cost(id)), "gold", {"off": full or main.total_coins < main.upgrade_cost(id), "ic": "" if full else "coin", "size": 28})


func axes() -> Array:
	return main.meta.d.axes.get(item, main.meta.d.axes.gun)


func _l_heroes(L: Dictionary) -> void:
	var list: Array = main.meta.d.heroes
	for i in range(list.size()):
		L["hero_" + list[i].id] = {"rect": Rect2(30 + i * 246, 92, 236, 246), "label": "", "col": Color.WHITE, "hero": list[i]}
	var h: Dictionary = main.meta.hero(hero_sel)
	var has: bool = main.meta.s.heroes.get(h.id, false)
	if not main.meta.drawn(h):
		pass
	elif has:
		if main.meta.s.hero != h.id:
			L["pick_hero"] = _b(980, 380, 260, 84, "ВЫБРАТЬ", "gold")
	elif h.has("coins"):
		L["buy_hero"] = _b(980, 380, 260, 84, str(int(h.coins)), "gold", {"ic": "coin", "off": main.total_coins < int(h.coins)})
	elif h.has("gems"):
		L["buy_hero"] = _b(980, 380, 260, 84, str(int(h.gems)), "gold", {"ic": "gem", "off": main.total_gems < int(h.gems)})
	if h.look == "hunter":
		var i := 0
		for id in main.tuning.skins:
			if main.tuning.skins[id].item == "hero":
				L["dress_" + id] = {"rect": Rect2(40 + i * 202, 506, 192, 132), "label": "", "col": Color.WHITE, "skin": id}
				i += 1


func _l_skills(L: Dictionary) -> void:
	var br: Array = main.meta.d.skills.branches
	for b in range(3):
		for n in range(4):
			var id: String = br[b].nodes[n]
			L["node_" + id] = {"rect": Rect2(230 + n * 158, 132 + b * 168, 112, 112), "label": "", "col": Color(br[b].color), "node": id}
	L["learn"] = _b(900, 450, 340, 84, "ИЗУЧИТЬ", "gold", {"off": main.meta.points_left(main.level()) <= 0 or not main.meta.skill_open(node_sel) or main.meta.rank(node_sel) >= int(main.meta.d.skills.nodes[node_sel].max)})
	L["respec"] = _b(900, 556, 340, 66, "СБРОСИТЬ: %d" % int(main.meta.d.skills.respec), "grey", {"ic": "retry", "size": 22, "off": main.total_coins < int(main.meta.d.skills.respec) or main.meta.s.skills.is_empty()})


func _l_goals(L: Dictionary) -> void:
	for i in range(3):
		L["gtab%d" % i] = _b(180 + i * 312, 92, 300, 56, ["ЗАДАНИЯ ДНЯ", "ДОСТИЖЕНИЯ", "ПОДАРКИ"][i], "gold" if goal_tab == i else "grey", {"size": 23})
	if goal_tab == 0:
		for i in range(main.meta.s.tasks.size()):
			if main.meta.task_done(i) and not main.meta.s.tasks[i].got:
				L["task%d" % i] = _b(960, 184 + i * 150, 240, 80, "ЗАБРАТЬ", "gold", {"size": 26})
	elif goal_tab == 1:
		var list: Array = main.meta.d.feats
		for k in range(6):
			var i := goal_page * 6 + k
			if i < list.size() and main.meta.feat_done(list[i]) and not main.meta.s.feats.get(list[i].id, false):
				L["feat%d" % i] = _b(474 + (k % 2) * 614, 192 + (k / 2) * 134, 150, 62, "ВЗЯТЬ", "gold", {"size": 22})
		L["gprev"] = _b(500, 580, 80, 62, "", "grey", {"arrow": -1.0})
		L["gnext"] = _b(700, 580, 80, 62, "", "grey", {"arrow": 1.0})
	elif main.meta.gift_ready(main.day):
		L["gift"] = _b(490, 540, 300, 88, "ЗАБРАТЬ", "gold", {"ic": "gift"})


func _l_bestiary(L: Dictionary) -> void:
	for i in range(main.meta.story.beasts.size()):
		L["beast%d" % i] = {"rect": Rect2(30 + (i % 4) * 132, 96 + (i / 4) * 184, 126, 176), "label": "", "col": Color.WHITE, "beast": i}


func _l_diary(L: Dictionary) -> void:
	var order: Array = main.meta.story.order
	for k in range(8):
		var i := diary_page * 8 + k
		if i < order.size():
			L["page_" + order[i]] = {"rect": Rect2(40 + (k % 4) * 304, 100 + (k / 4) * 232, 290, 220), "label": "", "col": Color.WHITE, "scene": order[i]}
	L["dprev"] = _b(500, 578, 80, 62, "", "grey", {"arrow": -1.0})
	L["dnext"] = _b(700, 578, 80, 62, "", "grey", {"arrow": 1.0})


func _l_pass(L: Dictionary) -> void:
	if main.meta.pass_waiting():
		L["take_pass"] = _b(490, 566, 300, 76, "ЗАБРАТЬ ВСЁ", "gold", {"size": 28})
	if not main.meta.s.gold:
		L["gold_gems"] = _b(830, 566, 210, 76, str(int(main.meta.d["pass"].gems)), "violet", {"ic": "gem", "size": 28, "off": main.total_gems < int(main.meta.d["pass"].gems)})
		L["gold_rub"] = _b(1050, 566, 190, 76, "399 ₽", "gold", {"size": 26})


func _l_shop(L: Dictionary) -> void:
	var list: Array = main.meta.d.shop.items
	for i in range(list.size()):
		L["shop%d" % i] = {"rect": Rect2(34 + (i % 5) * 244, 92 + (i / 5) * 276, 236, 268), "label": "", "col": Color.WHITE, "good": list[i]}


const ROWS := [["music", "Музыка", "music"], ["sound", "Звуки", "sound"], ["vibro", "Вибрация", "vibro"], ["shake", "Тряска экрана", "hard"], ["numbers", "Цифры урона", "crit"], ["blood", "Кровь", "blood"], ["big", "Крупные кнопки", "hand"]]

func _l_settings(L: Dictionary) -> void:
	for i in range(ROWS.size()):
		var x := 60.0 + (i % 2) * 600.0
		var y := 122.0 + (i / 2) * 92.0
		if i < 2:
			L["vol-" + ROWS[i][0]] = _b(x + 270, y, 74, 74, "", "grey", {"arrow": -1.0})
			L["vol+" + ROWS[i][0]] = _b(x + 480, y, 74, 74, "", "grey", {"arrow": 1.0})
		else:
			var on: bool = main.meta.s.set[ROWS[i][0]]
			L["set_" + ROWS[i][0]] = _b(x + 360, y, 194, 74, "ВКЛ" if on else "ВЫКЛ", "gold" if on else "grey", {"size": 26})
	L["full"] = _b(660, 398, 554, 74, "ВО ВЕСЬ ЭКРАН", "violet", {"ic": "aim", "size": 26})
	L["how"] = _b(76, 508, 280, 74, "КАК ИГРАТЬ", "grey", {"ic": "book", "size": 24})
	if back_to == "pause":
		L["to_pause"] = _b(924, 508, 280, 74, "НАЗАД", "red", {"ic": "back", "size": 26})
	else:
		L["wipe"] = _b(376, 508, 360, 74, "СБРОСИТЬ ВСЁ", "grey", {"ic": "trash", "size": 24})


# ---------------------------------------------------------------- actions
func _go(to: String) -> void:
	if to == "settings" or to == "diary":
		back_to = main.mode if main.mode in ["title", "map"] else "title"
	main.mode = to
	note_t = 0.0


func act() -> void:
	if not ask.is_empty():
		if ui.consume("yes"):
			var f: Callable = ask.yes
			ask = {}
			f.call()
		elif ui.consume("no"):
			ask = {}
		return
	for t in TABS:
		if ui.consume("tab_" + t[0]) or ui.consume("go_" + t[0]):
			_go(t[0])
			return
	if ui.consume("go_diary"):
		_go("diary")
		return
	if ui.consume("gear") or ui.consume("go_settings"):
		_go("settings")
		return
	match main.mode:
		"title":
			if ui.consume("play"):
				if main.meta.scene_new("intro"):
					main.play_scene("intro", func() -> void: main.mode = "map")
				else:
					_go("map")
		"map": _a_map()
		"missions": _a_place()
		"armory": _a_armory()
		"weapon": _a_weapon()
		"heroes": _a_heroes()
		"skills": _a_skills()
		"goals": _a_goals()
		"bestiary": _a_bestiary()
		"diary": _a_diary()
		"pass": _a_pass()
		"shop": _a_shop()
		"settings": _a_settings()
		"scene":
			if ui.consume("skip"):
				main.scene_next(true)
			elif ui.consume("scene"):
				if main.scene_t < _line_time() - 0.1:
					main.scene_t = 99.0
				else:
					main.scene_next()


func _a_map() -> void:
	for i in range(main.meta.d.chapters.size()):
		if ui.consume("place_%d" % i):
			if main.chapter_sel == i and chapter_open(chapter()):
				main.mode = "missions"
			main.chapter_sel = i
			main.card_sel = _first_card()
			return
	if ui.consume("enter"):
		main.card_sel = _first_card()
		main.mode = "missions"


## The card a player most likely wants: the first mission not won yet.
func _first_card() -> int:
	var list := cards(chapter())
	for i in range(list.size()):
		if list[i].open and int(list[i].get("stars", 1)) == 0:
			return i
	return 0


func _a_place() -> void:
	var list := cards(chapter())
	for i in range(list.size()):
		if ui.consume("card_%d" % i):
			if main.card_sel == i and list[i].open:
				_begin(list[i])
				return
			main.card_sel = i
	if ui.consume("to_map"):
		main.mode = "map"
	if ui.consume("start") and main.card_sel < list.size() and list[main.card_sel].open:
		_begin(list[main.card_sel])


func _begin(c: Dictionary) -> void:
	if c.has("mission"):
		main._set_mission(c.mission)
		main.mod = ""
	else:
		main._set_mode(c.mode)
	main.mode = "loadout"


func _a_armory() -> void:
	for i in range(2):
		if ui.consume("arm%d" % i):
			main.armory_tab = i
	for id in main.ARMORY_TABS[main.armory_tab]:
		if ui.consume("up_" + id):
			if main.tuning.skins.has(id):
				if main.armory_act(id):
					main.sfx.play("buy")
				else:
					say("Награда пропуска" if main.tuning.skins[id].has("pass") else "Не хватает монет", false)
			else:
				item = id
				main.mode = "weapon"


func _a_weapon() -> void:
	if ui.consume("to_armory"):
		main.mode = "armory"
	if ui.consume("buy"):
		if main.armory_act(item):
			say("Куплено!")
		else:
			say("Не хватает монет", false)
	for n in range(3):
		if ui.consume("axis%d" % n):
			if main.buy_upgrade(item + axes()[n].id):
				main.sfx.play("buy")
			else:
				say("Не хватает монет" if main.upgrade_level(item + axes()[n].id) < int(main.tuning.armory.max_level) else "Уже максимум", false)


func _a_heroes() -> void:
	for h in main.meta.d.heroes:
		if ui.consume("hero_" + h.id):
			hero_sel = h.id
	var h: Dictionary = main.meta.hero(hero_sel)
	if ui.consume("pick_hero"):
		main.meta.s.hero = h.id
		main._write_save()
		main._apply_hero_skin()
		say(h.name + " идёт в бой")
	if ui.consume("buy_hero"):
		var price := int(h.get("coins", h.get("gems", 0)))
		var purse: String = "total_coins" if h.has("coins") else "total_gems"
		if int(main.get(purse)) < price:
			say("Не хватает средств", false)
		else:
			main.set(purse, int(main.get(purse)) - price)
			main.grant({"hero": h.id})
			say(h.name + " в отряде!")
	for id in main.tuning.skins:
		if main.tuning.skins[id].item == "hero" and ui.consume("dress_" + id):
			if main.armory_act(id):
				main.sfx.play("buy")
			else:
				say("Награда пропуска" if main.tuning.skins[id].has("pass") else "Не хватает кристаллов", false)


func _a_skills() -> void:
	for id in main.meta.d.skills.nodes:
		if ui.consume("node_" + id):
			node_sel = id
	if ui.consume("learn"):
		if main.meta.learn(node_sel, main.level()):
			main._write_save()
			main.sfx.play("level")
		else:
			say("Нет очков навыков: повышай уровень" if main.meta.points_left(main.level()) <= 0 else "Сначала изучи предыдущий навык", false)
	if ui.consume("respec"):
		var c := int(main.meta.d.skills.respec)
		if main.total_coins >= c and not main.meta.s.skills.is_empty():
			main.total_coins -= c
			main.meta.s.skills = {}
			main._write_save()
			say("Очки возвращены")


func _a_goals() -> void:
	for i in range(3):
		if ui.consume("gtab%d" % i):
			goal_tab = i
	for i in range(3):
		if ui.consume("task%d" % i):
			var t: Dictionary = main.meta.take_task(i)
			if not t.is_empty():
				main.meta.s.pass_xp += 60
				say(main.grant(t))
	var list: Array = main.meta.d.feats
	for i in range(list.size()):
		if ui.consume("feat%d" % i):
			var f: Dictionary = main.meta.take_feat(i)
			if not f.is_empty():
				say(main.grant({"gems": f.gems}))
	var pages := (list.size() + 5) / 6
	if ui.consume("gprev"):
		goal_page = (goal_page + pages - 1) % pages
	if ui.consume("gnext"):
		goal_page = (goal_page + 1) % pages
	if ui.consume("gift"):
		var g: Dictionary = main.meta.take_gift(main.day)
		if not g.is_empty():
			say(main.grant(g))


func _a_bestiary() -> void:
	for i in range(main.meta.story.beasts.size()):
		if ui.consume("beast%d" % i):
			beast = i
			var got: int = main.meta.take_study(main.meta.story.beasts[i].id)
			if got > 0:
				say("Изучено! " + main.grant({"gems": got}))


func _a_diary() -> void:
	var order: Array = main.meta.story.order
	var pages := (order.size() + 7) / 8
	if ui.consume("dprev"):
		diary_page = (diary_page + pages - 1) % pages
	if ui.consume("dnext"):
		diary_page = (diary_page + 1) % pages
	for id in order:
		if ui.consume("page_" + id) and main.meta.s.scenes.get(id, false):
			var i: int = main.mission_index(id)
			if i >= 0:
				main._set_mission(i)
			main.play_scene(id, func() -> void: main.mode = "diary")
			return


func _a_pass() -> void:
	if ui.consume("take_pass"):
		var n := 0
		for r in main.meta.take_pass():
			main.grant(r)
			n += 1
		if n > 0:
			say("Наград получено: %d" % n)
	if ui.consume("gold_gems"):
		var c := int(main.meta.d["pass"].gems)
		if main.total_gems >= c:
			main.total_gems -= c
			main.meta.s.gold = true
			main._write_save()
			say("Золотой пропуск открыт!")
		else:
			say("Не хватает кристаллов", false)
	if ui.consume("gold_rub"):
		_pay({"id": "pass", "name": "Золотой пропуск"})


func _a_shop() -> void:
	var list: Array = main.meta.d.shop.items
	for i in range(list.size()):
		if ui.consume("shop%d" % i):
			_buy(list[i])


## The skin on offer today, or "" when everything is bought.
func offer() -> String:
	var left: Array = []
	for id in main.tuning.skins:
		if not main.is_owned(id) and not main.tuning.skins[id].has("pass"):
			left.append(id)
	return left[main.day % left.size()] if not left.is_empty() else ""


func offer_price(id: String) -> Dictionary:
	var sk: Dictionary = main.tuning.skins[id]
	var cut := float(main.meta.d.shop.offer_cut)
	return {"gems": int(ceil(int(sk.gems) * cut))} if sk.has("gems") else {"coins": int(ceil(int(sk.cost) * cut))}


func sold(g: Dictionary) -> bool:
	match String(g.id):
		"chest": return int(main.meta.s.chest_day) >= main.day
		"offer": return offer() == ""
		"vip": return main.meta.s.vip
		"pass": return main.meta.s.gold
	return main.meta.s.bought.get(g.id, false)


func _spend(cost: Dictionary) -> bool:
	if main.total_coins < int(cost.get("coins", 0)) or main.total_gems < int(cost.get("gems", 0)):
		return false
	main.total_coins -= int(cost.get("coins", 0))
	main.total_gems -= int(cost.get("gems", 0))
	return true


func _buy(g: Dictionary) -> void:
	if sold(g):
		say("Уже получено", false)
	elif g.id == "chest":
		main.meta.s.chest_day = main.day
		var c: Array = main.meta.d.shop.chest
		var n := randi_range(int(c[0]), int(c[1])) * (2 if main.meta.s.vip else 1)
		say("Сундук: " + main.grant({"coins": n, "gems": 1}))
	elif g.id == "offer":
		var id := offer()
		if _spend(offer_price(id)):
			say(main.grant({"skin": id}))
		else:
			say("Не хватает средств", false)
	elif g.has("rub"):
		_pay(g)
	elif _spend(g.cost):
		say(main.grant(g.give))
	else:
		say("Не хватает средств", false)


## Real money. This build has no payment service, so the goods are handed out as a test and the player is told so.
func _pay(g: Dictionary) -> void:
	ask = {"text": "«%s»\nЭто тестовая версия: деньги не списываются.\nНастоящая оплата появится вместе с выходом в магазине приложений." % g.name, "ok": "ПОЛУЧИТЬ",
		"yes": func() -> void:
			match String(g.id):
				"vip": main.meta.s.vip = true
				"pass": main.meta.s.gold = true
				_:
					if g.get("once", false):
						main.meta.s.bought[g.id] = true
			main.grant(g.get("give", {}))
			say("Тест: «%s» получено" % g.name)}


func _a_settings() -> void:
	var st: Dictionary = main.meta.s.set
	for r in ROWS:
		for way in ["-", "+"]:
			if ui.consume("vol" + way + r[0]):
				st[r[0]] = clampf(snappedf(float(st[r[0]]) + (0.2 if way == "+" else -0.2), 0.2), 0.0, 1.0)
				main.apply_settings()
				main._write_save()
				main.sfx.play("click")
		if ui.consume("set_" + r[0]):
			st[r[0]] = not st[r[0]]
			main._write_save()
			if r[0] == "vibro":
				main.buzz(80)
	if ui.consume("full"):
		ui.go_full()
	if ui.consume("how"):
		how_back = true
		main.mode = "howto"
	if ui.consume("to_pause"):
		main.mode = "pause"
	if ui.consume("wipe"):
		ask = {"text": "Стереть весь прогресс?\nМонеты, звёзды, герои и скины пропадут навсегда.", "ok": "СТЕРЕТЬ", "yes": func() -> void: main.wipe()}


# ---------------------------------------------------------------- drawing
func draw() -> void:
	var m: String = main.mode
	note_t = maxf(0.0, note_t - ui.get_process_delta_time())
	match m:
		"scene": _d_scene()
		"title": _d_title()
		"map": _d_map()
		"missions": _d_place()
		"armory": _d_armory()
		"weapon": _d_weapon()
		"heroes": _d_heroes()
		"skills": _d_skills()
		"goals": _d_goals()
		"bestiary": _d_bestiary()
		"diary": _d_diary()
		"pass": _d_pass()
		"shop": _d_shop()
		"settings": _d_settings()
	if m != "scene":
		_chrome()
	if note_t > 0.0 and note != "":
		var a := clampf(note_t * 3.0, 0.0, 1.0)
		var w: float = ui.font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x + 90.0
		ui._frame("slot_on", Rect2(640 - w * 0.5, 318, w, 74), Color(1, 1, 1, a))
		ui._text(note, Vector2(640, 366), 28, Color(GOLD, a), HORIZONTAL_ALIGNMENT_CENTER)
	if not ask.is_empty():
		ui._veil(0.75)
		ui._frame("panel", Rect2(300, 180, 680, 370))
		ui._para(ask.text, Rect2(350, 226, 580, 190), 27, Color.WHITE, true)
		_buttons(["yes", "no"])


## Draws the named buttons of the layout (or all that are not drawn by hand).
func _buttons(names: Array = []) -> void:
	var L := layout()
	for n in L:
		var b: Dictionary = L[n]
		if (not names.is_empty() and not n in names) or b.get("hidden", false) or not b.has("kind"):
			continue
		ui._draw_rect_button(n, b, ui._down.get(n, false))
		if b.has("dot") and dots().get(b.dot, false):
			_dot(b.rect.position + Vector2(b.rect.size.x - 14, 12))


func _dot(c: Vector2) -> void:
	var r := 11.0 + 1.5 * sin(ui._t * 5.0)
	ui.Living.spot(ui, c, r + 3.0, Color(0.05, 0.02, 0.03))
	ui.Living.spot(ui, c, r, Color(0.95, 0.15, 0.2))
	ui._text("!", c + Vector2(0, 7), 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)


## The bar of tabs, the wallet and the ordinary buttons.
func _chrome() -> void:
	var m: String = main.mode
	if m != "settings" or back_to != "pause":
		ui._top_bar(14.0, 610.0)
		ui.draw_rect(Rect2(-900, 650, 3080, 470), Color(0.02, 0.05, 0.07, 0.93))
		ui.draw_rect(Rect2(-900, 648, 3080, 3), Color(0.35, 0.45, 0.5, 0.8))
	if ask.is_empty():
		_buttons()
	var here: String = {"missions": "map", "weapon": "armory", "diary": back_to, "settings": back_to}.get(m, m)
	for i in range(TABS.size()):
		if m == "settings" and back_to == "pause":
			break
		var r := Rect2(10 + i * 140, 652, 140, 66)
		var on: bool = TABS[i][0] == here
		if on:
			ui.draw_rect(r, Color(1.0, 0.72, 0.15, 0.16))
			ui.draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), GOLD)
		var push: float = ui._press_k.get("tab_" + TABS[i][0], 0.0)
		ui._icon(TABS[i][2], r.position + Vector2(70, 23), (19.0 if not on else 22.0) * (1.0 - 0.15 * push))
		ui._text(TABS[i][1], r.position + Vector2(70, 60), 17, GOLD if on else Color(1, 1, 1, 0.82), HORIZONTAL_ALIGNMENT_CENTER)
		if dots().get(TABS[i][0], false):
			_dot(r.position + Vector2(100, 14))


func _title(s: String) -> void:
	ui._veil(0.62)
	ui._fit(s, Vector2(466, 60), 36, 240, Color.WHITE)


func _d_title() -> void:
	ui._text("v1.1", Vector2(1262, 638), 18, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_RIGHT)
	var L := layout()
	for n in ["play", "go_armory", "go_settings"]:
		if not L.has(n):
			continue
		var r: Rect2 = L[n].rect
		if n == "play":
			var g := 0.5 + 0.5 * sin(ui._t * 3.0)
			for i in range(3):
				ui.draw_rect(r.grow(2.0 + i * 5.0), Color(1.0, 0.75, 0.25, (0.5 - i * 0.15) * g), false, 5.0)
		ui._glint(r.grow(-8.0), {"play": 0.0, "go_armory": 2.4, "go_settings": 1.8}[n], 3.6)
		if ui._press_k.get(n, 0.0) > 0.0:
			ui.draw_rect(r.grow(-6.0), Color(0.0, 0.05, 0.06, 0.4 * ui._press_k[n]))


# ---------------------------------------------------------------- the world map
func _d_map() -> void:
	var list: Array = main.meta.d.chapters
	var day_at: String = main.trial().chapter if main.won("metro_platform") else ""
	var L := layout()
	for i in range(list.size()):
		var c: Dictionary = list[i]
		var open := chapter_open(c)
		var on: bool = main.chapter_sel == i
		var n := "place_%d" % i
		var r := Rect2(c.at[0] - 125, c.at[1] - 32, 250, 64)
		if L.has(n):
			r = L[n].rect
		var col := Color(c.color)
		var foot := Vector2(r.get_center().x, r.end.y + 18)
		var beat := 0.5 + 0.5 * sin(ui._t * 3.0 + i)
		if open:                                     # a beacon of light under the plate of an open place
			for k in range(3):
				ui._oval(foot, Vector2(20 + k * 12 + 8 * beat, 7 + k * 4 + 3 * beat), Color(col, 0.75 - k * 0.22))
			if on:
				ui.draw_colored_polygon(PackedVector2Array([foot + Vector2(-26, 0), foot + Vector2(26, 0), foot + Vector2(46, -150), foot + Vector2(-46, -150)]), Color(col, 0.10 + 0.06 * beat))
		ui._push(r.get_center(), ui._enter(0.04 * i) * (1.0 - 0.08 * float(ui._press_k.get(n, 0.0))) * (1.0 + (0.02 * beat if on else 0.0)))
		ui._plate(r, col if open else Color(0.45, 0.45, 0.5), on)
		var mid := r.get_center()
		var st := chapter_stars(c)
		if not open:
			ui._text(c.name, Vector2(mid.x - 14, mid.y + 8), 21, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER)
			ui._lock(Vector2(r.end.x - 24, mid.y), 14)
		elif st[1] > 0:
			ui._text(c.name, Vector2(mid.x, mid.y - 2), 21, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			ui._star(Vector2(mid.x - 32, mid.y + 17), 10, true)
			ui._text("%d/%d" % st, Vector2(mid.x - 14, mid.y + 24), 19, GOLD)
		else:
			ui._text(c.name, Vector2(mid.x, mid.y - 2), 21, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			ui._text({"base": "особые бои", "drain": "волны без конца"}.get(c.id, ""), Vector2(mid.x, mid.y + 21), 16, Color(col, 0.95), HORIZONTAL_ALIGNMENT_CENTER)
		ui._pop()
		if c.id == day_at and open:                  # today's trial shines over its place
			var at := Vector2(mid.x, r.position.y - 24 - 5.0 * beat)
			var done: bool = int(main.meta.s.daily_day) >= main.day
			ui._plate(Rect2(at.x - 112, at.y - 19, 224, 38), Color(0.3, 1.0, 0.5) if not done else Color(0.5, 0.5, 0.55), not done)
			ui._icon("done" if done else "calendar", at + Vector2(-90, 0), 14)
			ui._text("ЕЖЕДНЕВНАЯ", at + Vector2(14, 7), 19, Color(0.7, 1.0, 0.75) if not done else DIM, HORIZONTAL_ALIGNMENT_CENTER)
	# what is chosen
	var c := chapter()
	ui._frame("slot", Rect2(850, 544, 422, 102))
	ui._fit(c.name, Vector2(962, 588), 26, 180, Color.WHITE)
	if not chapter_open(c):
		ui._fit("Пройди предыдущую локацию", Vector2(1061, 622), 19, 380, Color(1.0, 0.6, 0.6))
	elif c.has("missions"):
		var st := chapter_stars(c)
		ui._text("%d / %d" % st, Vector2(980, 622), 23, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
		ui._star(Vector2(918, 614), 13, true)
	else:
		ui._text("Режимы: %d" % c.modes.size(), Vector2(962, 622), 20, DIM, HORIZONTAL_ALIGNMENT_CENTER)


func _d_place() -> void:
	var c := chapter()
	_title(c.name)
	var L := layout()
	var list := cards(c)
	for i in range(list.size()):
		var n := "card_%d" % i
		if not L.has(n):
			continue
		var k: Dictionary = list[i]
		var r: Rect2 = L[n].rect
		var on: bool = main.card_sel == i
		var come: float = ui._enter(0.05 * i)
		if come < 0.01:
			continue
		ui._push(r.get_center(), come * ui._btn_scale(n) * (1.0 + (0.012 * sin(ui._t * 3.6) if on else 0.0)))
		ui._frame("slot_on" if on else "slot", r)
		var th := Rect2(r.position + Vector2(17, 66), Vector2(r.size.x - 34, r.size.y - 118))
		ui._thumb(k.place, th, i)
		if not k.open:
			ui.draw_rect(th, Color(0.0, 0.03, 0.04, 0.62))
			ui._lock(th.get_center(), 34)
		elif k.has("mission"):
			ui.draw_rect(Rect2(th.position.x, th.end.y - 34, th.size.x, 34), Color(0, 0, 0, 0.55))
			for q in range(3):
				ui._star(Vector2(th.get_center().x - 44 + q * 44, th.end.y - 17), 13, q < k.stars)
		else:
			ui.draw_rect(th, Color(0.0, 0.03, 0.04, 0.35))
			ui._icon(k.icon, th.get_center(), 52)
		ui._fit(k.name, Vector2(r.get_center().x, r.position.y + 48), 25, r.size.x - 34, Color(0.6, 1.0, 0.7) if k.get("daily", false) else (Color.WHITE if k.open else Color(1, 1, 1, 0.55)))
		ui._fit(k.sub, Vector2(r.get_center().x, r.end.y - 24), 17, r.size.x - 34, DIM)
		if on and k.open:
			ui._glint(th, 1.0)
		ui._pop()
	if main.card_sel < list.size():
		var k: Dictionary = list[main.card_sel]
		ui._para(k.about if k.open else "Сначала пройди предыдущую миссию.", Rect2(180, 484, 920, 60), 23, Color.WHITE, true)
	var got := chapter_stars(c)
	if got[1] > 0:
		ui._star(Vector2(585, 594), 18, true)
		ui._text("%d / %d" % got, Vector2(612, 603), 28, GOLD)


# ---------------------------------------------------------------- arsenal
func _skin_state(id: String) -> Array:
	var sd: Dictionary = main.tuning.skins[id]
	if main.is_owned(id):
		return ["СНЯТЬ" if main.skin.get(sd.item, "") == id else "НАДЕТЬ", "", true]
	if sd.has("pass"):
		return ["В ПРОПУСКЕ", "badge", false]
	if sd.has("gems"):
		return [str(int(sd.gems)), "gem", main.total_gems >= int(sd.gems)]
	return [str(int(sd.cost)), "coin", main.total_coins >= int(sd.cost)]


## A line with an optional small icon before it, centred at c.
func _price(s: String, icon: String, c: Vector2, size: int, col: Color) -> void:
	if icon != "":
		var w: float = ui.font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		ui._icon(icon, c + Vector2(-w * 0.5 - 4, -size * 0.36), size * 0.62)
		c.x += size * 0.55
	ui._text(s, c, size, col, HORIZONTAL_ALIGNMENT_CENTER)


func _d_armory() -> void:
	_title("АРСЕНАЛ")
	var L := layout()
	var k := 0
	for id in main.ARMORY_TABS[main.armory_tab]:
		var n: String = "up_" + id
		if not L.has(n):
			continue
		var r: Rect2 = L[n].rect
		var mid := r.get_center().x
		var is_skin: bool = main.tuning.skins.has(id)
		var have: bool = main.is_owned(id)
		var come: float = ui._enter(0.02 * k)
		k += 1
		if come < 0.01:
			continue
		var zoom: float = come * ui._btn_scale(n)
		ui._push(r.get_center(), zoom)
		ui._frame("slot_on" if is_skin and main.skin.get(main.tuning.skins[id].item, "") == id else "slot", r)
		ui._pic(id, r.position + Vector2(r.size.x * 0.5, 66), Vector2(188, 78), Color.WHITE if have else Color(0.55, 0.64, 0.66), k * 1.3)
		ui._push(r.get_center(), zoom)
		if not have:
			ui._lock(r.position + Vector2(r.size.x - 34, 34), 13)
		if is_skin:
			var sd: Dictionary = main.tuning.skins[id]
			var st := _skin_state(id)
			ui._fit("«%s»" % sd.name, Vector2(mid, r.position.y + 142), 25, r.size.x - 30, Color.WHITE)
			ui._text(main.ITEM_NAMES[sd.item], Vector2(mid, r.position.y + 168), 18, DIM, HORIZONTAL_ALIGNMENT_CENTER)
			_price(st[0], st[1], Vector2(mid, r.position.y + 208), 23, GOLD if st[2] else Color(1, 1, 1, 0.5))
		else:
			ui._text("Броня" if id == "armor" else main.ITEM_NAMES[id], Vector2(mid, r.position.y + 142), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			if not have:
				_price(str(int(main.tuning[id].cost)), "coin", Vector2(mid, r.position.y + 198), 25, GOLD if main.total_coins >= int(main.tuning[id].cost) else Color(1, 1, 1, 0.5))
			else:
				item = id if main.mode == "armory" else item
				for q in range(3):                   # the three upgrades at a glance
					var y := r.position.y + 164 + q * 20
					ui._icon(axes()[q].icon, Vector2(mid - 82, y + 6), 10)
					for z in range(5):
						ui.draw_rect(Rect2(mid - 62 + z * 30, y, 26, 11), GOLD if z < main.upgrade_level(id + axes()[q].id) else Color(0.18, 0.22, 0.25))
		ui._pop()


func _d_weapon() -> void:
	_title("БРОНЯ" if item == "armor" else String(main.ITEM_NAMES[item]).to_upper())
	ui._frame("panel", Rect2(34, 100, 470, 440))
	ui.Living.spot(ui, Vector2(269, 260), 150, Color(0.2, 0.7, 0.75, 0.16))
	ui._pic(item, Vector2(269, 250), Vector2(390, 210))
	var line := {"armor": "Держит удар"}.get(item, ui.ITEM_SUB.get(item, "")) as String
	ui._text(line, Vector2(269, 420), 23, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	if item != "armor" and main.is_owned(item):
		var t := "Урон %d" % int(round(float(main.tuning[item].dmg) * (1.0 + 0.2 * main.upgrade_level(item))))
		if item in main.GUNS:
			t += "  ·  Магазин %d  ·  %.1f в сек" % [main.gun_mag(item), 1.0 / main.gun_rate(item)]
		ui._text(t, Vector2(269, 462), 21, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if not main.is_owned(item):
		ui._text("Закрыто", Vector2(900, 320), 40, DIM, HORIZONTAL_ALIGNMENT_CENTER)
		return
	for n in range(3):
		var a: Dictionary = axes()[n]
		var lv: int = main.upgrade_level(item + a.id)
		var r := Rect2(524, 140 + n * 122, 722, 112)
		ui._frame("slot", r)
		ui._icon(a.icon, r.position + Vector2(56, 56), 32)
		ui._text(a.name, r.position + Vector2(104, 44), 25, Color.WHITE)
		ui._text(String(a.text) % int(lv * float(a.step)), r.position + Vector2(456, 82), 23, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		for z in range(5):
			ui.draw_rect(Rect2(r.position.x + 104 + z * 48, r.position.y + 64, 42, 16), GOLD if z < lv else Color(0.18, 0.22, 0.25))


# ---------------------------------------------------------------- heroes
func _portrait(face: String, r: Rect2, col := Color.WHITE) -> void:
	var t: Texture2D = ui._maybe(FACE_DIR + face + ".webp")
	if t == null:
		ui._icon("lock", r.get_center(), 50, Color(1, 1, 1, 0.5))
		return
	var k := minf(r.size.x / t.get_width(), r.size.y / t.get_height())
	var sz := t.get_size() * k
	ui.draw_texture_rect(t, Rect2(r.position.x + (r.size.x - sz.x) * 0.5, r.end.y - sz.y, sz.x, sz.y), false, col)


func _d_heroes() -> void:
	_title("ГЕРОИ")
	var L := layout()
	var k := 0
	for h in main.meta.d.heroes:
		var n: String = "hero_" + h.id
		if not L.has(n):
			continue
		var r: Rect2 = L[n].rect
		var has: bool = main.meta.s.heroes.get(h.id, false)
		var ready: bool = main.meta.drawn(h)
		ui._push(r.get_center(), maxf(0.01, ui._enter(0.04 * k)) * ui._btn_scale(n))
		k += 1
		ui._frame("slot_on" if hero_sel == h.id else "slot", r)
		_portrait(h.face, Rect2(r.position + Vector2(20, 18), Vector2(r.size.x - 40, 166)), Color.WHITE if has and ready else Color(0.25, 0.32, 0.36))
		ui.draw_rect(Rect2(r.position.x + 14, r.position.y + 184, r.size.x - 28, 46), Color(0, 0, 0, 0.55))
		ui._fit(h.name, Vector2(r.get_center().x, r.position.y + 215), 24, r.size.x - 40, Color.WHITE)
		if main.meta.s.hero == h.id:
			ui._icon("done", r.position + Vector2(r.size.x - 34, 34), 20)
		elif not has or not ready:
			ui._lock(r.position + Vector2(r.size.x - 34, 34), 15)
		ui._pop()
	var h: Dictionary = main.meta.hero(hero_sel)
	ui._frame("slot", Rect2(30, 346, 1220, 150))
	ui._text(h.name, Vector2(66, 396), 30, GOLD)
	ui._text(h.role, Vector2(82 + ui.font.get_string_size(h.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x, 396), 21, DIM)
	ui._para(h.about, Rect2(66, 404, 880, 34), 21, Color.WHITE)
	ui._text(h.perk, Vector2(66, 466), 21, Color(0.5, 0.95, 0.9))
	if not main.meta.drawn(h):
		ui._text("СКОРО", Vector2(1110, 434), 34, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	elif main.meta.s.hero == h.id:
		ui._text("В БОЮ", Vector2(1110, 434), 34, Color(0.5, 1.0, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
	elif h.has("after") and not main.meta.s.heroes.get(h.id, false):
		ui._para("Откроется по сюжету", Rect2(980, 386, 250, 80), 23, DIM, true)
	if h.look != "hunter":
		ui._text("Наряды для этого героя появятся позже", Vector2(640, 578), 22, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	for n in L:
		if not L[n].has("skin"):
			continue
		var id: String = L[n].skin
		var r: Rect2 = L[n].rect
		var sd: Dictionary = main.tuning.skins[id]
		var st := _skin_state(id)
		ui._push(r.get_center(), ui._btn_scale(n))
		ui._frame("slot_on" if main.skin.get("hero", "") == id else "slot", r)
		ui._dye_face(id, r.position + Vector2(50, 62), 32)
		ui._fit(sd.name, Vector2(r.position.x + 134, r.position.y + 54), 20, 98, Color.WHITE)
		_price(st[0] if st[0] != "В ПРОПУСКЕ" else "ПРОПУСК", st[1], Vector2(r.position.x + 132, r.position.y + 88), 16 if st[1] in ["", "badge"] else 21, GOLD if st[2] else Color(1, 1, 1, 0.55))
		ui._pop()


# ---------------------------------------------------------------- skills
func _d_skills() -> void:
	_title("НАВЫКИ")
	var meta: RefCounted = main.meta
	var br: Array = meta.d.skills.branches
	var L := layout()
	ui._frame("panel", Rect2(24, 96, 830, 546))
	for b in range(3):
		var col := Color(br[b].color)
		var y := 188.0 + b * 168.0
		ui._fit(br[b].name, Vector2(144, y + 7), 22, 146, col)
		for n in range(4):
			var id: String = br[b].nodes[n]
			var nd: Dictionary = meta.d.skills.nodes[id]
			var c := Vector2(286 + n * 158, y)
			var have: int = meta.rank(id)
			var open: bool = meta.skill_open(id)
			if n > 0:
				ui.draw_line(c - Vector2(110, 0), c - Vector2(48, 0), col if open else Color(0.25, 0.3, 0.33), 7.0)
			ui._push(c, ui._btn_scale("node_" + id) * (1.08 if node_sel == id else 1.0))
			if node_sel == id:
				ui.Living.spot(ui, c, 58 + 3 * sin(ui._t * 4.0), Color(col, 0.35))
			ui.draw_texture_rect(ui._bg_tex(ui.FRAMES + "ring.png"), Rect2(c - Vector2(50, 50), Vector2(100, 100)), false, Color.WHITE if open else Color(0.45, 0.5, 0.55))
			ui._icon(nd.icon, c, 28, Color.WHITE if open else Color(0.4, 0.45, 0.5))
			for q in range(int(nd.max)):
				ui.Living.spot(ui, c + Vector2((q - (int(nd.max) - 1) * 0.5) * 20.0, 54), 8.0, Color(0.03, 0.05, 0.06))
				ui.Living.spot(ui, c + Vector2((q - (int(nd.max) - 1) * 0.5) * 20.0, 54), 5.5, col if q < have else Color(0.25, 0.3, 0.33))
			ui._pop()
	ui._frame("panel", Rect2(872, 96, 390, 546))
	var nd: Dictionary = meta.d.skills.nodes[node_sel]
	ui._icon(nd.icon, Vector2(1067, 176), 46)
	ui._fit(nd.name, Vector2(1067, 264), 30, 330, Color.WHITE)
	var now: int = meta.rank(node_sel)
	if now > 0:
		ui._para("Сейчас: " + String(nd.text) % int(now * float(nd.step)), Rect2(900, 280, 334, 62), 20, Color(0.5, 0.95, 0.9), true)
	if now < int(nd.max):
		ui._para("Дальше: " + String(nd.text) % int((now + 1) * float(nd.step)), Rect2(900, 338, 334, 62), 20, DIM, true)
	else:
		ui._text("Изучено полностью", Vector2(1067, 366), 21, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	ui._text("Очков: %d" % meta.points_left(main.level()), Vector2(1067, 430), 26, GOLD, HORIZONTAL_ALIGNMENT_CENTER)


# ---------------------------------------------------------------- goals
func _reward(r: Dictionary, c: Vector2, size := 24) -> void:
	if r.has("skin"):
		_skin_pic(r.skin, c, 30)
	elif r.has("gems") and r.has("coins"):
		_price(str(int(r.coins)), "coin", c - Vector2(0, size * 0.6), size, GOLD)
		_price(str(int(r.gems)), "gem", c + Vector2(0, size * 0.8), size, Color(0.45, 0.8, 1.0))
	elif r.has("gems"):
		_price(str(int(r.gems)), "gem", c, size, Color(0.45, 0.8, 1.0))
	else:
		_price(str(int(r.get("coins", 0))), "coin", c, size, GOLD)


func _skin_pic(id: String, c: Vector2, r: float, col := Color.WHITE) -> void:
	if main.tuning.skins[id].item == "hero":
		ui._dye_face(id, c, r)
	else:
		ui._pic(id, c, Vector2(r * 3.0, r * 1.7), col)


func _d_goals() -> void:
	_title("ЗАДАНИЯ")
	var meta: RefCounted = main.meta
	if goal_tab == 0:
		for i in range(meta.s.tasks.size()):
			var t: Dictionary = meta.s.tasks[i]
			var td: Dictionary = meta.d.tasks[t.i]
			var r := Rect2(60, 160 + i * 150, 1160, 132)
			ui._frame("slot", r)
			ui._icon(td.icon, r.position + Vector2(70, 66), 38)
			ui._text(String(td.text) % int(td.n), r.position + Vector2(130, 52), 27, Color.WHITE)
			ui._gauge(Rect2(r.position.x + 126, r.position.y + 66, 460, 44), float(t.n) / float(td.n), Color(0.2, 0.75, 0.7))
			ui._text("%d / %d" % [t.n, td.n], Vector2(r.position.x + 356, r.position.y + 95), 19, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			_reward(td, r.position + Vector2(760, 76), 30)
			if t.got:
				ui._icon("done", r.position + Vector2(1020, 66), 34)
		ui._text("Новые задания каждый день. За каждое ещё +60 очков пропуска.", Vector2(640, 634), 20, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	elif goal_tab == 1:
		var list: Array = meta.d.feats
		for k in range(6):
			var i := goal_page * 6 + k
			if i >= list.size():
				break
			var f: Dictionary = list[i]
			var got: bool = meta.s.feats.get(f.id, false)
			var r := Rect2(24 + (k % 2) * 614, 160 + (k / 2) * 134, 604, 126)
			ui._frame("slot_on" if meta.feat_done(f) and not got else "slot", r)
			ui._icon(f.icon, r.position + Vector2(58, 63), 32, Color.WHITE if meta.feat_done(f) else Color(0.55, 0.62, 0.66))
			ui._text(f.name, r.position + Vector2(106, 44), 23, Color.WHITE)
			ui._text(f.text, r.position + Vector2(106, 70), 17, DIM)
			var have: int = mini(meta.stat(f.what), int(f.n))
			ui.draw_rect(Rect2(r.position + Vector2(106, 84), Vector2(250, 14)), Color(0.1, 0.14, 0.17))
			ui.draw_rect(Rect2(r.position + Vector2(106, 84), Vector2(250.0 * have / int(f.n), 14)), Color(0.2, 0.75, 0.7))
			ui._text("%d/%d" % [have, int(f.n)], r.position + Vector2(366, 98), 17, DIM)
			if got:
				ui._icon("done", r.position + Vector2(526, 63), 30)
			elif not meta.feat_done(f):
				_reward({"gems": f.gems}, r.position + Vector2(526, 72), 26)
		ui._text("%d / %d" % [goal_page + 1, (list.size() + 5) / 6], Vector2(640, 620), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var here: int = meta.gift_index(main.day)
		var ready: bool = meta.gift_ready(main.day)
		for i in range(7):
			var r := Rect2(38 + i * 172, 200, 164, 290)
			var past := i < here if ready else i < (here if here > 0 else 7)
			ui._frame("slot_on" if ready and i == here else "slot", r, Color(0.6, 0.65, 0.7) if past else Color.WHITE)
			ui._text("ДЕНЬ %d" % (i + 1), r.position + Vector2(82, 48), 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			ui._icon("done" if past else "gift", r.position + Vector2(82, 126), 42 + (3.0 * sin(ui._t * 4.0) if ready and i == here else 0.0))
			_reward(meta.d.gifts[i], r.position + Vector2(82, 226), 25)
		if not ready:
			ui._text("Следующий подарок завтра", Vector2(640, 590), 26, DIM, HORIZONTAL_ALIGNMENT_CENTER)


# ---------------------------------------------------------------- bestiary
func _d_bestiary() -> void:
	_title("БЕСТИАРИЙ")
	var meta: RefCounted = main.meta
	var list: Array = meta.story.beasts
	var L := layout()
	for i in range(list.size()):
		var id: String = list[i].id
		var n := "beast%d" % i
		if not L.has(n):
			continue
		var r: Rect2 = L[n].rect
		var rank: int = meta.study_rank(id)
		ui._push(r.get_center(), maxf(0.01, ui._enter(0.02 * i)) * ui._btn_scale(n))
		ui._frame("slot_on" if beast == i else "slot", r)
		var head: Texture2D = ui._bg_tex(HEADS + id + ".png")
		ui.draw_texture_rect(head, Rect2(r.position + Vector2(17, 20), Vector2(92, 92)), false, Color.WHITE if rank > 0 else Color(0.02, 0.05, 0.07))
		ui._fit(list[i].name if rank > 0 else "?", Vector2(r.get_center().x, r.position.y + 132), 18, 104, Color.WHITE)
		for q in range(3):
			ui._star(r.position + Vector2(41 + q * 22, 150), 8, q < rank)
		ui._pop()
		if rank - 1 > int(meta.s.study.get(id, 0)):
			_dot(r.position + Vector2(r.size.x - 14, 14))
	var b: Dictionary = list[beast]
	var rank: int = meta.study_rank(b.id)
	var box := Rect2(570, 96, 690, 546)
	ui._frame("panel", box)
	if rank == 0:
		ui._text("???", Vector2(915, 330), 90, Color(1, 1, 1, 0.3), HORIZONTAL_ALIGNMENT_CENTER)
		ui._text("Убей хотя бы одного, чтобы открыть запись", Vector2(915, 400), 22, DIM, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var tn: Dictionary = main.tuning[b.id]
	ui.Living.spot(ui, Vector2(730, 262), 124, Color(0.55, 0.08, 0.12, 0.28))
	ui._walker(b.id, Vector2(730, 384), 240.0)
	ui._text(b.name, Vector2(880, 158), 38, GOLD)
	ui._text("Водится: " + b.home, Vector2(880, 190), 18, DIM)
	var rows := [["Здоровье", clampf(float(tn.hp) / 420.0, 0.06, 1.0), "heart"], ["Урон", clampf(float(tn.dmg) / 30.0, 0.06, 1.0), "damage"], ["Скорость", clampf(float(tn.speed) / 3.2, 0.06, 1.0), "speed"]]
	for i in range(3):
		var y := 208.0 + i * 46.0
		ui._icon(rows[i][2], Vector2(896, y + 20), 15)
		ui._text(rows[i][0], Vector2(922, y + 27), 18, Color.WHITE)
		ui._gauge(Rect2(1024, y, 210, 40), rows[i][1], [Color(0.85, 0.16, 0.2), Color(1.0, 0.6, 0.12), Color(0.2, 0.7, 0.75)][i])
	var weak: String = main.ITEM_NAMES[b.weak] if rank >= 2 else "узнаешь на 25 убийствах"
	ui._text("Слабость:", Vector2(880, 376), 20, DIM)
	ui._text(weak, Vector2(984, 376), 20, Color(0.5, 0.95, 0.9))
	ui._para(b.about, Rect2(624, 404, 596, 84), 21, Color.WHITE)
	ui._para("Совет: " + b.tip, Rect2(624, 494, 596, 32), 19, Color(0.5, 0.95, 0.9))
	var seen: int = int(meta.s.seen.get(b.id, 0))
	var steps: Array = meta.d.study.steps
	var next: int = int(steps[rank]) if rank < 3 else int(steps[2])
	ui._gauge(Rect2(618, 544, 372, 46), clampf(float(seen) / next, 0.0, 1.0), Color(0.75, 0.55, 0.1))
	ui._text("Убито %d" % seen + (" / %d" % next if rank < 3 else ""), Vector2(804, 575), 19, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	ui._text(meta.d.study.names[rank - 1], Vector2(1004, 562), 22, GOLD)
	ui._text("урон по нему +%d%%" % int(float(meta.d.study.bonus[rank - 1]) * 100.0), Vector2(1004, 584), 17, DIM)


# ---------------------------------------------------------------- diary
func _d_diary() -> void:
	_title("СЮЖЕТ")
	var L := layout()
	for n in L:
		if not L[n].has("scene"):
			continue
		var id: String = L[n].scene
		var sc: Dictionary = main.meta.story.scenes[id]
		var seen: bool = main.meta.s.scenes.get(id, false)
		var r: Rect2 = L[n].rect
		ui._push(r.get_center(), ui._btn_scale(n))
		ui._frame("slot", r)
		var th := Rect2(r.position + Vector2(16, 16), Vector2(r.size.x - 32, r.size.y - 68))
		var pic := String(sc.lines[0].get("pic", ""))
		var mi: int = main.mission_index(id)
		if pic != "" and ui._maybe(FACE_DIR + pic + ".webp") != null:
			ui._crop(ui._maybe(FACE_DIR + pic + ".webp"), th)
		elif mi >= 0:
			ui._thumb(main.tuning.missions[mi].place, th, mi)
		else:
			ui.draw_rect(th, Color(0.05, 0.12, 0.14))
			_portrait("lisa" if id == "meet_lisa" else ("mefody" if id == "meet_mefody" else "hero"), th)
		if not seen:
			ui.draw_rect(th, Color(0.0, 0.03, 0.04, 0.88))
			ui._lock(th.get_center(), 28)
		ui._fit(sc.title if seen else "Ещё не случилось", Vector2(r.get_center().x, r.end.y - 22), 21, r.size.x - 30, Color.WHITE if seen else Color(1, 1, 1, 0.5))
		ui._pop()
	ui._text("%d / %d" % [diary_page + 1, (main.meta.story.order.size() + 7) / 8], Vector2(640, 618), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)


# ---------------------------------------------------------------- season pass
func _d_pass() -> void:
	_title("ПРОПУСК")
	var p: Dictionary = main.meta.d["pass"]
	var s: Dictionary = main.meta.s
	var tier: int = main.meta.tier()
	var need := int(p.tier_xp)
	ui._text(p.name, Vector2(40, 124), 27, Color(0.6, 0.9, 1.0))
	ui._text("Уровень %d" % tier, Vector2(780, 124), 24, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	ui._gauge(Rect2(800, 92, 440, 46), 1.0 if tier >= p.tiers.size() else float(int(s.pass_xp) % need) / need, Color(0.35, 0.6, 1.0))
	ui._text("МАКС" if tier >= p.tiers.size() else "%d / %d" % [int(s.pass_xp) % need, need], Vector2(1020, 122), 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	for i in range(p.tiers.size()):
		var x := 34.0 + i * 81.0
		var on := i < tier
		for row in range(2):
			var r := Rect2(x, 156 + row * 214, 79, 170)
			var gold := row == 1
			var got: bool = (s.pass_gold if gold else s.pass_free).get(i, false)
			var locked: bool = gold and not s.gold
			ui._frame("slot_on" if on and not got and not locked else "slot", r, Color(1.0, 0.88, 0.5) if gold else Color.WHITE)
			var rw: Dictionary = p.tiers[i].gold if gold else p.tiers[i].free
			var c := r.position + Vector2(39.5, 74)
			if rw.has("skin"):
				_skin_pic(rw.skin, c, 23.0)
				ui._fit(main.tuning.skins[rw.skin].name, r.position + Vector2(39.5, 130), 15, 66, Color.WHITE)
			else:
				var g: bool = rw.has("gems")
				ui._icon("gem" if g else "coins", c - Vector2(0, 8), 22)
				ui._text(str(int(rw.gems if g else rw.coins)), r.position + Vector2(39.5, 130), 20, Color(0.45, 0.8, 1.0) if g else GOLD, HORIZONTAL_ALIGNMENT_CENTER)
			if got:
				ui.draw_rect(r.grow(-10), Color(0, 0.03, 0.04, 0.55))
				ui._icon("done", c, 22)
			elif locked:
				ui._lock(r.position + Vector2(62, 22), 10)
		ui.Living.spot(ui, Vector2(x + 39.5, 348), 19, GOLD if on else Color(0.2, 0.26, 0.3))
		ui._text(str(i + 1), Vector2(x + 39.5, 355), 19, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	ui._text("Верхний ряд бесплатный, нижний золотой.", Vector2(40, 596), 19, DIM)
	ui._text("Очки дают бои и задания.", Vector2(40, 622), 19, DIM)
	if s.gold:
		ui._text("Золотой пропуск открыт", Vector2(1240, 612), 24, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)


# ---------------------------------------------------------------- shop
func _d_shop() -> void:
	_title("МАГАЗИН")
	var L := layout()
	for n in L:
		if not L[n].has("good"):
			continue
		var g: Dictionary = L[n].good
		var r: Rect2 = L[n].rect
		var mid := r.get_center().x
		var gone := sold(g)
		ui._push(r.get_center(), maxf(0.01, ui._enter(0.02 * int(n.substr(4)))) * ui._btn_scale(n))
		ui._frame("slot_on" if g.id in ["chest", "vip", "pass"] and not gone else "slot", r, Color(0.6, 0.65, 0.7) if gone else Color.WHITE)
		var nm: String = g.name
		var price := [str(int(g.get("rub", 0))) + " ₽", "", true]
		if g.id == "chest":
			price = ["ОТКРЫТЬ", "", true]
		elif g.id == "offer" and offer() != "":
			var c := offer_price(offer())
			nm = "«%s»" % main.tuning.skins[offer()].name
			price = [str(c.get("gems", c.get("coins", 0))), "gem" if c.has("gems") else "coin", true]
		elif g.has("cost"):
			price = [str(int(g.cost.get("gems", g.cost.get("coins", 0)))), "gem" if g.cost.has("gems") else "coin", true]
		if g.id == "offer" and offer() != "":
			_skin_pic(offer(), Vector2(mid, r.position.y + 92), 46)
			ui._push(r.get_center(), ui._btn_scale(n))
		else:
			ui._icon(g.icon, Vector2(mid, r.position.y + 94 + (4.0 * sin(ui._t * 3.0) if g.id == "chest" and not gone else 0.0)), 48)
		if g.has("tag") and not gone:
			ui.draw_rect(Rect2(r.position.x + 16, r.position.y + 16, r.size.x - 32, 26), Color(0.8, 0.1, 0.16))
			ui._text(g.tag, Vector2(mid, r.position.y + 36), 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		ui._fit(nm, Vector2(mid, r.position.y + 174), 23, r.size.x - 34, Color.WHITE)
		var about: String = g.get("about", "2000 монет и 50 кр." if g.id == "starter" else ("монеты и кристалл" if g.id == "chest" else ""))
		ui._fit(about, Vector2(mid, r.position.y + 198), 17, r.size.x - 34, DIM)
		if gone:
			ui._text("ЗАВТРА" if g.id == "chest" else "ЕСТЬ", Vector2(mid, r.position.y + 240), 23, Color(0.5, 1.0, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_price(price[0], price[1], Vector2(mid, r.position.y + 240), 27, GOLD)
		ui._pop()


# ---------------------------------------------------------------- settings
func _d_settings() -> void:
	ui._veil(0.7)
	ui._fit("НАСТРОЙКИ", Vector2(466 if back_to != "pause" else 640, 60), 36, 240, Color.WHITE)
	ui._frame("panel", Rect2(24, 94, 1232, 546))
	for i in range(ROWS.size()):
		var x := 60.0 + (i % 2) * 600.0
		var y := 122.0 + (i / 2) * 92.0
		ui._icon(ROWS[i][2], Vector2(x + 26, y + 37), 23)
		ui._text(ROWS[i][1], Vector2(x + 62, y + 46), 24, Color.WHITE)
		if i < 2:
			var v := int(round(float(main.meta.s.set[ROWS[i][0]]) * 5.0))
			for k in range(5):
				ui.draw_rect(Rect2(x + 354 + k * 24, y + 52 - k * 7, 18, 10 + k * 7), GOLD if k < v else Color(0.2, 0.26, 0.3))
	if back_to == "pause":
		_buttons()


# ---------------------------------------------------------------- cutscenes
func _line() -> Dictionary:
	var lines: Array = main.meta.story.scenes[main.scene_id].lines
	return lines[mini(main.scene_i, lines.size() - 1)]


func _line_time() -> float:
	return String(_line().text).length() / 42.0


func _d_scene() -> void:
	var ln := _line()
	var full := Rect2(-ui._ox, 0, 1280 + ui._ox * 2, 720)
	var who := String(ln.get("who", ""))
	var t: float = main.scene_t
	var pic: Texture2D = ui._maybe(FACE_DIR + String(ln.get("pic", "none")) + ".webp")
	if pic != null:                                  # a painted page: the camera creeps over it
		var k := 1.06 + 0.05 * sin(ui._t * 0.21)
		var sz := pic.get_size() * maxf(full.size.x / pic.get_width(), full.size.y / pic.get_height()) * k
		var off := Vector2(sin(ui._t * 0.17) * 0.4, cos(ui._t * 0.13) * 0.4) * (sz - full.size) * 0.5
		ui.draw_texture_rect(pic, Rect2(full.get_center() - sz * 0.5 + off, sz), false)
	else:
		ui._veil(0.35)
		var cast := []                               # everyone who speaks in this scene stands on the stage
		for l in main.meta.story.scenes[main.scene_id].lines:
			var w := String(l.get("who", ""))
			if w != "" and not w in cast:
				cast.append(w)
		cast.erase("hero")
		cast.push_front("hero")
		for i in range(cast.size()):
			var on: bool = cast[i] == who
			var x := 230.0 if i == 0 else (1050.0 if i == 1 or cast[i] == who else 1190.0)
			if i > 0 and not on and who != "hero" and who != "":
				continue
			var come := minf(1.0, ui._scr_t * 3.0)
			var sway := 6.0 * sin(ui._t * 7.0) * float(on and t < _line_time())
			var box := Rect2(x - 210 + (1.0 - come) * (-300.0 if i == 0 else 300.0), 60 + (0.0 if on else 24.0) - absf(sway) * 0.5, 420, 470)
			var col := Color.WHITE if on else Color(0.42, 0.48, 0.54)
			if cast[i] == "boss":
				ui._walker("boss", Vector2(box.get_center().x, 540), 420.0, -1.0, col)
			else:
				_portrait(cast[i], box, col)
	# cinema bars and the line itself
	ui.draw_rect(Rect2(-900, -400, 3080, 426), Color.BLACK)
	ui.draw_rect(Rect2(-900, 520, 3080, 600), Color(0.0, 0.02, 0.03, 0.9))
	ui.draw_rect(Rect2(-900, 518, 3080, 3), Color(0.8, 0.12, 0.18))
	var said := String(ln.text).left(int(t * 42.0))
	if who != "":
		var name: String = main.meta.story.names[who]
		var w: float = ui.font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 70.0
		ui._frame({"hero": "grey", "boss": "red", "lisa": "gold", "mefody": "violet"}.get(who, "grey"), Rect2(110, 486, w, 62))
		ui._text(name, Vector2(110 + w * 0.5, 526), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	ui._para(said, Rect2(130, 562, 1020, 140), 29, Color.WHITE, who == "")
	if t > _line_time():
		ui._arrow(Vector2(1210, 680 + 4.0 * sin(ui._t * 6.0)), 18, 1.0)
	_buttons(["skip"])
