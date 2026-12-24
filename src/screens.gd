## Every menu screen around the fight: the world map, locations, arsenal details, heroes, skills, goals, bestiary,
## diary, season pass, shop, settings and cutscenes. ui_layer.gd asks this object for the buttons (layout), the
## picture (draw) and lets it react (act). Everything lives in the same 1280x720 space as the HUD.
extends RefCounted

const Words := preload("res://src/words.gd")

const GOLD := Color(1.0, 0.82, 0.23)
const DIM := Color(1, 1, 1, 0.72)
## The menus of the world map: rewards on the left edge of the screen, the squad on the right one.
const MENUS := [["shop", "МАГАЗИН", "coins", "disc_violet"], ["pass", "ПРОПУСК", "badge", "disc_blue"], ["goals", "ЗАДАНИЯ", "calendar", "disc_green"], ["diary", "СЮЖЕТ", "scroll", "disc_red"],
	["armory", "АРСЕНАЛ", "arms", "disc_gold"], ["heroes", "ГЕРОИ", "skins", "disc_teal"], ["skills", "НАВЫКИ", "skills", "disc_blue"], ["bestiary", "БЕСТИАРИЙ", "book", "disc_pink"]]
const FACE_DIR := "res://assets/ui/story/"
const BEASTS := 18                # on a page of the bestiary
const HEADS := "res://assets/ui/heads/"

var ui: Control
var main: Node3D
var back_to := "map"            # where the menus return: title, map or pause
var item := "pistol"            # shown on the weapon screen
var hero_sel := "vesper"
var gallery := -1               # the picture shown over the whole screen, -1 = none
var gallery_t := 0.0
var gallery_way := 1
var node_sel := "hp"
var goal_tab := 0
var skins_open := false          # the weapon shows its skins instead of its upgrades
var shop_tab := 0                # offers, skins, currency
var goal_page := 0
var beast_page := 0
var beast := 0
var diary_page := 0
var ask := {}                   # an open question {text, yes, ok}
var note := ""                  # a line about the last action
var note_t := 0.0
var _talk_t := 0.0
var show: RefCounted            # the season pass and the showroom (src/showroom.gd)
var invited := false            # the link of a friend was followed
var digits := ""                # the room number being typed
var way: RefCounted             # the screens of the expedition, src/trail_screen.gd
var how_back := false           # the how-to was opened from the settings
var _dots := {}
var _dots_at := -1.0


# ---------------------------------------------------------------- helpers
func _init() -> void:
	show = load("res://src/showroom.gd").new()
	show.screens = self
	way = load("res://src/trail_screen.gd").new()
	way.screens = self


## The key of the hand picture for a weapon skin: some skins only recolour the ordinary weapon.
func held_art(id: String) -> String:
	var sd: Dictionary = main.tuning.skins.get(id, {})
	return id if sd.is_empty() or not sd.has("accent") else String(sd.item)


func say(s: String, ok := true, sound := "") -> void:
	note = s
	note_t = 2.6
	main.sfx.play(sound if sound != "" else "buy" if ok else "deny")


## The murmur of whoever speaks while the letters of the line appear.
func speak(dt: float) -> void:
	_talk_t -= dt
	var who := String(_line().get("who", ""))
	if who == "" or _talk_t > 0.0 or main.scene_t > _line_time() or main.scene_t < 0.05:
		return
	_talk_t = 0.085
	if String(_line().text).substr(int(main.scene_t * 42.0), 1) in [" ", ".", ",", "…", "—", "\n"]:
		return
	main.sfx.play("talk", float(main.meta.d.voices.get(who, 1.0)))


func _b(x: float, y: float, w: float, h: float, label := "", kind := "grey", more := {}) -> Dictionary:
	var b := {"rect": Rect2(x, y, w, h), "label": label, "kind": kind, "col": Color.WHITE}
	b.merge(more, true)
	return b


func dots() -> Dictionary:
	if absf(ui._t - _dots_at) > 0.4 or _dots_at < 0.0:
		_dots_at = ui._t
		_dots = main.meta.dots(main.day, main.level())
		_dots["goals"] = _dots.get("goals", false) or main.arena.waiting()
		_dots["modes"] = main.won("metro_platform") and int(main.meta.s.daily_day) < main.day
	return _dots


## Can the location of the map be entered?
func chapter_open(c: Dictionary) -> bool:
	if c.has("missions"):
		return main.mission_unlocked(main.mission_index(c.missions[0]))
	return main.won(c.get("after", ""))


func chapter_stars(c: Dictionary, night := false) -> Array:
	var got := 0
	for id in c.get("missions", []):
		got += int(main.stars_best.get(main.star_key(id, night), 0))
	return [got, c.get("missions", []).size() * 3]


## What can be started in a location: its missions; or, in the arena, the modes, the trial of the day among them.
func cards(c: Dictionary) -> Array:
	var out: Array = []
	for id in c.get("missions", []):
		var i: int = main.mission_index(id)
		var m: Dictionary = main.tuning.missions[i]
		out.append({"mission": i, "name": "%d. %s" % [out.size() + 1, m.name], "sub": main.Stage.task(m), "icon": main.Stage.icon(m), "place": m.place, "about": m.brief, "open": main.can_play(i),
			"stars": int(main.stars_best.get(main.star_key(id), 0)), "air": String(m.get("air", "")), "boss": m.has("boss_name")})
	for id in c.get("modes", []):
		out.append(_mode_card(id))
	return out


func _mode_card(id: String) -> Dictionary:
	var day: int = main.day
	if id == "daily":
		var t: Dictionary = main.trial()
		var md: Dictionary = main.meta.d.mods[t.mod]
		return {"mode": "daily", "name": Words.t("Испытание дня"), "sub": Words.t("Награда получена") if int(main.meta.s.daily_day) >= day else Words.t("Награда: 150 монет, 2 кр."), "place": t.place, "icon": "calendar",
			"about": Words.t("Убей %d. Условие «%s»: %s.") % [int(main.meta.d.daily.target), md.name, md.about], "open": main.won("metro_platform"), "daily": true}
	if id == "coop":
		var k: Dictionary = main.meta.d.coop.card
		return {"mode": id, "name": Words.t(k.name), "sub": Words.t(k.sub), "place": k.place, "about": Words.t(k.about), "open": true, "icon": k.icon, "air": ""}
	var m: Dictionary = main.meta.d.modes[id]
	var out := {"mode": id, "name": m.name, "sub": m.sub, "place": m.place, "about": m.about, "open": main.won(m.get("after", "")), "icon": m.icon, "air": ""}
	if id == "tower":
		var n := int(main.meta.s.tower) + 1
		var f: Dictionary = main.arena.tower_floor(n)
		var pay: Dictionary = main.arena.tower_pay(n)
		out.merge({"name": Words.t("Башня: этаж %d") % n, "sub": main.Stage.task(f), "place": f.place, "air": f.air,
			"about": Words.t("За победу: %d монет") % int(pay.coins) + (Words.t(", %d кр. и чертёж") % int(pay.gems) if pay.has("gems") else "") + ". " + m.about}, true)
	elif id == "rogue" and main.trail.on():
		out.sub = Words.t("Вылазка не закончена: круг %d") % (int(main.trail.run().circle) + 1)
	elif id == "rogue" and main.rogue_best > 0:
		out.sub = Words.t("Рекорд: волна %d") % main.rogue_best
	elif id == "event":
		var e: Dictionary = main.arena.event(day)
		var next: Dictionary = main.arena.event_next()
		out.merge({"name": e.name, "icon": e.icon, "place": e.place, "air": e.air, "daily": true,
			"sub": Words.t("Очки: %d / %d") % [int(main.meta.s.event_pts), int(next.at)] if not next.is_empty() else Words.t("Все награды недели получены"),
			"about": Words.t("Событие недели, осталось дней: %d. ") % main.arena.event_left(day) + e.about}, true)
	return out


## The act the map shows.
func act_now() -> int:
	return int(spot().act)


## The location chosen on the map, and what the cards show now: that location or the arena with the modes.
func spot() -> Dictionary:
	return main.meta.d.chapters[main.chapter_sel]


func chapter() -> Dictionary:
	return main.meta.d.arena if main.arena_on else spot()


## Is this act within reach?
func act_open(n: int) -> bool:
	for c in main.meta.d.chapters:
		if int(c.act) == n:
			return chapter_open(c)
	return false


## Shows the other act on the map, at its furthest open location.
func _turn_act(n: int) -> void:
	if not act_open(n):
		say(Words.t("Этот акт откроется, когда закончится предыдущий"), false)
		return
	for i in range(main.meta.d.chapters.size()):
		var c: Dictionary = main.meta.d.chapters[i]
		if int(c.act) == n and chapter_open(c):
			main.chapter_sel = i


func open_place(modes: bool) -> void:
	main.dark = false
	main.arena_on = modes
	main.card_sel = _first_card()
	main.mode = "missions"


# ---------------------------------------------------------------- layout
func layout() -> Dictionary:
	var L := {}
	if not ask.is_empty():
		if ask.get("only", false):
			L["yes"] = _b(500, 440, 280, 80, ask.ok, "gold", {"ic": "gift"})
			return L
		L["yes"] = _b(400, 440, 230, 80, ask.ok, "gold")
		L["no"] = _b(650, 440, 230, 80, Words.t("ОТМЕНА"))
		return L
	var m: String = main.mode
	match m:
		"scene":
			L["scene"] = {"rect": ui.whole(), "label": "", "hidden": true, "col": Color.WHITE}
			L["skip"] = _b(1070 + ui._ox * 0.85, 40, 190, 60, Words.t("ПРОПУСТИТЬ"), "grey", {"size": 20})
			return {"skip": L.skip, "scene": L.scene}
		"title": _l_title(L)
		"map": _l_map(L)
		"missions": _l_place(L)
		"armory": _l_armory(L)
		"weapon": _l_weapon(L)
		"abilities": _l_abilities(L)
		"heroes": _l_heroes(L)
		"skills": _l_skills(L)
		"goals": _l_goals(L)
		"bestiary": _l_bestiary(L)
		"diary": _l_diary(L)
		"pass": show.layout_pass(L)
		"preview": show.layout_show(L)
		"shop": _l_shop(L)
		"settings": _l_settings(L)
		"coop": _l_coop(L)
		"trail": way.layout(L)
	if m == "map":
		L["gear"] = {"rect": Rect2(1170 + ui._ox * 0.72, 8, 84, 84), "label": "", "col": Color.WHITE, "round": "gear"}
	elif m != "title" and not (m == "settings" and back_to == "pause"):
		L["back"] = _b(34, 644, 230, 70, Words.t("НАЗАД"), "grey", {"ic": "back", "size": 26})
	return L


const PLAY := Rect2(430, 566, 420, 122)          # the big button; src/title_scene.gd sets fire to it

func _l_title(L: Dictionary) -> void:
	L["play"] = _b(PLAY.position.x, PLAY.position.y, PLAY.size.x, PLAY.size.y, Words.t("ИГРАТЬ"), "gold", {"ic": "play", "size": 58})


func _l_map(L: Dictionary) -> void:
	var list: Array = main.meta.d.chapters
	for i in range(list.size()):
		if int(list[i].act) != int(spot().act):
			continue
		var at: Vector2 = ui.pic_point(Vector2(list[i].at[0], list[i].at[1]))
		var w: float = 250.0 if list[i].id in ["cemetery", "city", "lab", "base"] and act_now() == 1 else 190.0 if act_now() == 1 else clampf(ui.font.get_string_size(list[i].name, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 80.0, 230.0, 380.0)
		var side: float = 130.0 - ui._ox * 0.72              # on a narrow screen the signs keep clear of the menu columns
		var low: float = 260.0 if at.y > 500.0 and at.x < 640.0 else 0.0      # and of the two big buttons below on the left
		var left: float = clampf(at.x - w * 0.5, side + low, 1280.0 - side - w)
		var top: float = minf(at.y - 32.0, 546.0) if left + w > 1026.0 else at.y - 32.0      # clear of the PLAY button in the corner
		L["place_%d" % i] = {"rect": Rect2(left, top, w, 64), "label": "", "col": Color.WHITE, "chapter": i}
	for i in range(MENUS.size()):
		var x: float = 1158.0 + ui._ox * 0.72 if i >= 4 else 14.0 - ui._ox * 0.72
		L["go_" + MENUS[i][0]] = {"rect": Rect2(x, 100 + (i % 4) * 128, 108, 122), "label": "", "col": Color.WHITE, "menu": MENUS[i]}
	var act := act_now()
	if act < main.meta.d.acts.size():
		L["act"] = _b(1100, 12, 54, 58, "", "violet" if act_open(act + 1) else "grey", {"arrow": 1.0} if act_open(act + 1) else {"ic": "lock", "size": 22})
	if act > 1:
		L["act_back"] = _b(874, 12, 54, 58, "", "violet", {"arrow": -1.0})
	L["modes"] = _b(150 - ui._ox * 0.72, 542, 236, 78, Words.t("РЕЖИМЫ"), "violet", {"ic": "cup", "size": 27, "dot": "modes"})
	L["duo"] = _b(150 - ui._ox * 0.72, 628, 236, 78, Words.t("ВДВОЁМ"), "red", {"ic": "skins", "size": 28})
	L["go_title"] = {"rect": Rect2(26 - ui._ox * 0.72, 624, 84, 84), "label": "", "col": Color.WHITE, "round": "home"}
	if chapter_open(spot()):
		L["enter"] = _b(1032, 616, 214, 82, Words.t("ИГРАТЬ"), "gold", {"ic": "play", "size": 30})


const CARD_STEP := 302.0       # the cards keep their size; a finger moves the row

func _l_place(L: Dictionary) -> void:
	if main.dark_open(chapter()):
		L["dark"] = _b(40, 548, 280, 84, Words.t("ОБЫЧНЫЙ") if main.dark else Words.t("КОШМАР"), "grey" if main.dark else "red", {"ic": "hard"})
	var list := cards(chapter())
	if main.arena_on:
		_l_arena(L, list)
		return
	var x: float = show.cards_from(list.size())
	for i in range(list.size()):
		var r := Rect2(x + i * CARD_STEP, 126, 290, 330)
		if r.end.x > -ui._ox - 60.0 and r.position.x < 1340.0 + ui._ox:      # the rest wait beyond the edges
			L["card_%d" % i] = {"rect": r, "label": "", "col": Color.WHITE, "card": list[i]}
	if main.card_sel < list.size() and list[main.card_sel].open:
		L["start"] = _b(960, 548, 280, 84, Words.t("НАЧАТЬ"), "gold", {"ic": "play"})


## The arena: the main modes on big cards, the others small in a row below.
func _l_arena(L: Dictionary, list: Array) -> void:
	var big := int(main.meta.d.arena.main)
	var left: float = 20.0 - ui._ox * 0.72
	var wide: float = 1280.0 - left * 2.0
	for i in range(list.size()):
		var n := big if i < big else list.size() - big
		var gap := 14.0 if i < big else 8.0
		var w: float = (wide - gap * (n - 1)) / n
		var k := i if i < big else i - big
		L["card_%d" % i] = {"rect": Rect2(left + k * (w + gap), 90.0 if i < big else 418.0, w, 288.0 if i < big else 112.0), "label": "", "col": Color.WHITE, "card": list[i]}
	if main.card_sel < list.size() and list[main.card_sel].open:
		L["start"] = _b(960, 624, 280, 84, Words.t("НАЧАТЬ"), "gold", {"ic": "play"})


func _l_armory(L: Dictionary) -> void:
	for k in range(main.ARMORY.size()):
		L["up_" + main.ARMORY[k]] = {"rect": Rect2(22 + (k % 6) * 207, 100 + (k / 6) * 268, 201, 256), "label": "", "col": Color.WHITE}
	L["go_gear"] = {"rect": Rect2(22 + 5 * 207, 368, 201, 256), "label": "", "col": Color.WHITE}


func _l_abilities(L: Dictionary) -> void:
	for k in range(main.gear.d.order.size()):
		var id: String = main.gear.d.order[k]
		if not main.gear.has(id):
			continue
		var at := Vector2(22 + (k % 3) * 414, 96 + (k / 3) * 270)
		var mine: bool = main.gear.chosen() == id
		var top: bool = main.gear.full(id)
		L["abt_" + id] = _b(at.x + 22, at.y + 176, 166, 66, Words.t("ВЗЯТО") if mine else Words.t("ВЗЯТЬ"), "violet" if mine else "grey", {"size": 23})
		var later: bool = main.gear.waits(id) != ""
		L["abu_" + id] = _b(at.x + 200, at.y + 176, 184, 66, Words.t("МАКС") if top else Words.t("ПОЗЖЕ") if later else ui.sum(main.gear.cost(id), true), "gold", {"off": top or later or main.total_coins < main.gear.cost(id), "ic": "" if top or later else "coin", "size": 25})


## The skins made for a weapon, bought or not.
func skins_of(what: String) -> Array:
	return main.tuning.skins.keys().filter(func(id: String) -> bool: return main.tuning.skins[id].item == what)


func _l_weapon(L: Dictionary) -> void:
	if ResourceLoader.exists("res://assets/ui/art/%s.webp" % item):
		L["look3d"] = _b(330, 640, 300, 74, Words.t("ПОСМОТРЕТЬ"), "violet", {"ic": "aim", "size": 25})
	var skins := skins_of(item)
	if not skins.is_empty():
		var have: int = skins.filter(func(id: String) -> bool: return main.is_owned(id)).size()
		L["wtab"] = _b(650, 640, 330, 74, (Words.t("УЛУЧШЕНИЯ") if main.is_owned(item) else Words.t("ОРУЖИЕ")) if skins_open else Words.t("СКИНЫ  %d/%d") % [have, skins.size()], "gold", {"ic": "damage" if skins_open else "skins", "size": 25})
	if skins_open:
		skins.push_front("")                         # the weapon as it was made
		for i in range(skins.size()):
			L["wskin%d" % i] = {"rect": Rect2(524 + (i % 2) * 364, 100 + (i / 2) * 224, 356, 216), "label": "", "col": Color.WHITE, "wskin": skins[i]}
		return
	if not main.is_owned(item):
		L["buy"] = _b(700, 380, 400, 90, Words.t("КУПИТЬ: %s") % ui.sum(int(main.tuning[item].cost), true), "gold", {"ic": "coin", "off": main.total_coins < int(main.tuning[item].cost)})
		return
	for n in range(3):
		var id: String = item + axes()[n].id
		var full: bool = main.upgrade_level(id) >= int(main.tuning.armory.max_level)
		var plan: bool = main.by_plan(id)
		if not full and main.upgrade_level(id) >= main.upgrade_cap():
			L["axis%d" % n] = _b(1010, 156 + n * 122, 218, 78, Words.t("ПОЗЖЕ"), "gold", {"off": true, "size": 24})
			continue
		L["axis%d" % n] = _b(1010, 156 + n * 122, 218, 78, Words.t("МАКС") if full else (Words.t("ЧЕРТЁЖ") if plan else ui.sum(main.upgrade_cost(id), true)), "gold", {"off": full or not plan and main.total_coins < main.upgrade_cost(id), "ic": "" if full else ("wrench" if plan else "coin"), "size": 24 if plan else 28})


## Colour of the little bar `z` (0..4) at level `lv`: gold for the first five levels, then blue, then crimson over it.
static func _pip(z: int, lv: int) -> Color:
	return [Color(0.09, 0.05, 0.19), GOLD, Color(0.35, 0.85, 1.0), Color(1.0, 0.35, 0.5)][clampi((lv - z + 4) / 5, 0, 3)]


func axes() -> Array:
	return main.meta.d.axes.get(item, main.meta.d.axes.gun)


func _l_heroes(L: Dictionary) -> void:
	if gallery >= 0:                                 # the picture alone, as big as the phone allows
		L["art_all"] = {"rect": ui.whole(), "label": "", "hidden": true, "col": Color.WHITE}
		L["art_prev"] = _b(150, 312, 88, 96, "", "grey", {"arrow": -1.0})
		L["art_next"] = _b(1042, 312, 88, 96, "", "grey", {"arrow": 1.0})
		return
	var list: Array = main.meta.d.heroes
	L["art"] = {"rect": Rect2(28, 92, 364, 546), "label": "", "col": Color.WHITE}
	for i in range(list.size()):
		L["hero_" + list[i].id] = {"rect": Rect2(406 + i * 171, 92, 166, 200), "label": "", "col": Color.WHITE, "hero": list[i]}
	var h: Dictionary = main.meta.hero(hero_sel)
	var has: bool = main.meta.s.heroes.get(h.id, false)
	if not main.meta.drawn(h):
		pass
	elif has:
		if main.meta.s.hero != h.id:
			L["pick_hero"] = _b(1016, 396, 222, 78, Words.t("ВЫБРАТЬ"), "gold")
	var sewn := dresses(h.id)
	for i in range(sewn.size()):
		L["dress_" + sewn[i]] = {"rect": Rect2(832 - minf(200.0, 856.0 / sewn.size()) * sewn.size() * 0.5 + i * minf(200.0, 856.0 / sewn.size()), 504, minf(200.0, 856.0 / sewn.size()) - 6.0, 134), "label": "", "col": Color.WHITE, "skin": sewn[i]}


## The costumes made for a hero.
func dresses(who: String) -> Array:
	return main.tuning.skins.keys().filter(func(id: String) -> bool: return main.tuning.skins[id].item == "hero" and main.tuning.skins[id].get("who", "vesper") == who)


func _l_skills(L: Dictionary) -> void:
	var br: Array = main.meta.d.skills.branches
	for b in range(3):
		for n in range(4):
			var id: String = br[b].nodes[n]
			L["node_" + id] = {"rect": Rect2(230 + n * 158, 132 + b * 168, 112, 112), "label": "", "col": Color(br[b].color), "node": id}
	L["learn"] = _b(900, 450, 340, 84, Words.t("ИЗУЧИТЬ"), "gold", {"off": main.meta.points_left(main.level()) <= 0 or not main.meta.skill_open(node_sel) or main.meta.rank(node_sel) >= int(main.meta.d.skills.nodes[node_sel].max)})
	L["respec"] = _b(900, 556, 340, 66, Words.t("СБРОСИТЬ: %s") % ui.sum(int(main.meta.d.skills.respec), true), "grey", {"ic": "retry", "size": 22, "off": main.total_coins < int(main.meta.d.skills.respec) or main.meta.s.skills.is_empty()})


func _l_goals(L: Dictionary) -> void:
	var tabs := [Words.t("ЗАДАНИЯ ДНЯ"), Words.t("ДОСТИЖЕНИЯ"), Words.t("ПОДАРКИ"), Words.t("КОНТРАКТЫ")] + ([Words.t("РЕКОРДЫ")] if main.account.ranked else [])
	var wide := 1226.0 / tabs.size()
	for i in range(tabs.size()):
		L["gtab%d" % i] = _b(32 + i * wide, 92, wide - 10, 56, tabs[i], "gold" if goal_tab == i else "grey", {"size": 22})
	if goal_tab == 4:
		if main.account.ranks.get("error", "") == "door":
			L["door"] = _b(490, 420, 300, 80, Words.t("ВОЙТИ"), "gold", {"size": 28})
		return
	if goal_tab == 3:
		for i in range(main.meta.s.pacts.size()):
			if main.arena.pact_done(i) and not main.meta.s.pacts[i].got:
				L["pact%d" % i] = _b(990, 176 + i * 100, 220, 66, Words.t("ЗАБРАТЬ"), "gold", {"size": 24})
		if main.arena.chest_ready():
			L["chest"] = _b(900, 568, 310, 74, Words.t("ОТКРЫТЬ"), "gold", {"ic": "gift", "size": 28})
		return
	if goal_tab == 0:
		for i in range(main.meta.s.tasks.size()):
			if main.meta.task_done(i) and not main.meta.s.tasks[i].got:
				L["task%d" % i] = _b(960, 184 + i * 150, 240, 80, Words.t("ЗАБРАТЬ"), "gold", {"size": 26})
	elif goal_tab == 1:
		var list: Array = main.meta.d.feats
		for k in range(6):
			var i := goal_page * 6 + k
			if i < list.size() and main.meta.feat_done(list[i]) and not main.meta.s.feats.get(list[i].id, false):
				L["feat%d" % i] = _b(474 + (k % 2) * 614, 192 + (k / 2) * 134, 150, 62, Words.t("ВЗЯТЬ"), "gold", {"size": 22})
		L["gprev"] = _b(500, 580, 80, 62, "", "grey", {"arrow": -1.0})
		L["gnext"] = _b(700, 580, 80, 62, "", "grey", {"arrow": 1.0})
	elif main.meta.gift_ready(main.day):
		L["gift"] = _b(490, 540, 300, 88, Words.t("ЗАБРАТЬ"), "gold", {"ic": "gift"})


func _l_bestiary(L: Dictionary) -> void:
	for k in range(BEASTS):
		var i := beast_page * BEASTS + k
		if i < main.meta.story.beasts.size():
			L["beast%d" % i] = {"rect": Rect2(18 + (k % 6) * 91, 96 + (k / 6) * 184, 88, 176), "label": "", "col": Color.WHITE, "beast": i}
	L["bprev"] = _b(300, 650, 80, 62, "", "grey", {"arrow": -1.0})
	L["bnext"] = _b(484, 650, 80, 62, "", "grey", {"arrow": 1.0})


func _l_diary(L: Dictionary) -> void:
	var order: Array = main.meta.story.order
	for k in range(8):
		var i := diary_page * 8 + k
		if i < order.size():
			L["page_" + order[i]] = {"rect": Rect2(40 + (k % 4) * 304, 100 + (k / 4) * 232, 290, 220), "label": "", "col": Color.WHITE, "scene": order[i]}
	L["dprev"] = _b(500, 578, 80, 62, "", "grey", {"arrow": -1.0})
	L["dnext"] = _b(700, 578, 80, 62, "", "grey", {"arrow": 1.0})


func _l_shop(L: Dictionary) -> void:
	for i in range(3):
		L["stab%d" % i] = _b(180 + i * 312, 88, 300, 54, [Words.t("АКЦИИ"), Words.t("СКИНЫ"), Words.t("ВАЛЮТА")][i], "gold" if shop_tab == i else "grey", {"size": 23})
	var list: Array = []
	if shop_tab == 1:
		for id in showcase():
			list.append({"id": "skin_" + id, "skin": id, "name": "", "usd": offer_price(id) if id == offer() else main.tuning.skins[id].usd})
			if id == offer():
				list.back()["tag"] = Words.t("СКИДКА 30%")
	else:
		list = main.meta.d.shop.items.filter(func(g: Dictionary) -> bool: return int(g.tab) == shop_tab)
	var row := 5 if list.size() > 8 else (4 if list.size() > 6 else 3)
	var w := 244.0 if row > 3 else 330.0
	if shop_tab == 1:
		row = 5
		w = 244.0
	for i in range(list.size()):
		L["shop%d" % i] = {"rect": Rect2(640 - row * w * 0.5 + 4 + (i % row) * w, 158 + (i / row) * 244, w - 8, 234 if shop_tab != 1 else 440), "label": "", "col": Color.WHITE, "good": list[i]}


var tongues := false              # the languages are shown in place of the settings

const ROWS := [["music", "Музыка", "music"], ["sound", "Звуки", "sound"], ["vibro", "Вибрация", "vibro"], ["shake", "Тряска экрана", "hard"], ["numbers", "Цифры урона", "crit"], ["adult", "Режим 18+", "blood"], ["big", "Крупные кнопки", "hand"]]

func _l_settings(L: Dictionary) -> void:
	if tongues:
		for i in range(Words.ALL.size()):
			var id: String = Words.ALL.keys()[i]
			L["lang_" + id] = _b(190 + (i % 2) * 460, 176 + (i / 2) * 140, 440, 112, Words.ALL[id], "gold" if id == Words.lang else "violet", {"size": 34})
		return
	for i in range(ROWS.size()):
		var x := 60.0 + (i % 2) * 600.0
		var y := 112.0 + (i / 2) * 86.0
		if i < 2:
			L["vol-" + ROWS[i][0]] = _b(x + 270, y, 74, 74, "", "grey", {"arrow": -1.0})
			L["vol+" + ROWS[i][0]] = _b(x + 480, y, 74, 74, "", "grey", {"arrow": 1.0})
		else:
			var on: bool = main.meta.s.set.get(ROWS[i][0], false)
			L["set_" + ROWS[i][0]] = _b(x + 360, y, 194, 74, Words.t("ВКЛ") if on else Words.t("ВЫКЛ"), "gold" if on else "grey", {"size": 26})
	L["full"] = _b(660, 370, 554 if back_to == "pause" else 336, 74, Words.t("ВО ВЕСЬ ЭКРАН"), "violet", {"ic": "aim", "size": 24})
	if back_to != "pause":
		L["lang"] = _b(1010, 370, 204, 74, Words.ALL[Words.lang], "gold", {"size": 22})
	var known: bool = back_to != "pause" and main.account.here()
	L["how"] = _b(660, 456, 554, 74, Words.t("КАК ИГРАТЬ"), "grey", {"ic": "book", "size": 24})
	L["gfx"] = _b(340, 456, 274, 74, Words.t(main.Quality.label(int(main.meta.s.set.gfx))), "violet", {"size": 26})
	if known:
		L["account"] = _b(76, 542, 538, 74, Words.t("АККАУНТ"), "violet", {"ic": "skins", "size": 24})
	if back_to == "pause":
		L["to_pause"] = _b(660, 542, 554, 74, Words.t("НАЗАД"), "red", {"ic": "back", "size": 26})
	else:
		L["wipe"] = _b(660, 542, 554, 74, Words.t("СБРОСИТЬ ВСЁ"), "grey", {"ic": "trash", "size": 24})


# ---------------------------------------------------------------- actions
func _go(to: String) -> void:
	if main.mode in ["title", "map"]:
		back_to = main.mode
	main.mode = to
	tongues = false
	note_t = 0.0
	if to == "pass":
		show.open_pass()
	if to == "diary":                                # the book opens where the story stands
		var last := 0
		for k in range(main.meta.story.order.size()):
			if main.meta.s.scenes.get(main.meta.story.order[k], false):
				last = k
		diary_page = last / 8


func act() -> void:
	if not ask.is_empty():
		if ui.consume("yes"):
			var f: Callable = ask.yes
			ask = {}
			f.call()
		elif ui.consume("no"):
			ask = {}
		return
	for t in MENUS:
		if ui.consume("go_" + t[0]):
			_go(t[0])
			return
	if ui.consume("go_title"):
		main.mode = "title"
		return
	if ui.consume("back"):
		if tongues:
			tongues = false
			return
		if main.mode == "heroes" and gallery >= 0:
			gallery = -1
			return
		if main.mode == "coop":
			main.coop.leave()
			main.coop.note = ""
			digits = ""
		if main.mode == "trail":
			main.game_mode = "campaign"
			main.mode = "missions"
			return
		main.mode = show.back if main.mode == "preview" else "armory" if main.mode in ["weapon", "abilities"] else ("map" if main.mode == "missions" or back_to != "title" else "title")
		note_t = 0.0
		return
	if ui.consume("gear") or ui.consume("go_settings"):
		_go("settings")
		return
	match main.mode:
		"title":
			if ui.consume("play"):
				if not invited and main.coop.invited() != "":    # came by the link of a friend
					invited = true
					_go("coop")
					back_to = "map"
					main.coop.open(main.coop.invited())
				elif main.meta.scene_new("intro"):
					main.play_scene("intro", func() -> void: main.mode = "map")
				else:
					_go("map")
		"map": _a_map()
		"missions": _a_place()
		"armory": _a_armory()
		"weapon": _a_weapon()
		"abilities": _a_abilities()
		"heroes": _a_heroes()
		"skills": _a_skills()
		"goals": _a_goals()
		"bestiary": _a_bestiary()
		"diary": _a_diary()
		"pass": _a_pass()
		"preview": show.act_show()
		"shop": _a_shop()
		"settings": _a_settings()
		"coop": _a_coop()
		"trail": way.act()
		"scene":
			if ui.consume("skip"):
				main.scene_next(true)
			elif ui.consume("scene"):
				if main.scene_t < _line_time() - 0.1:
					main.scene_t = 99.0
				else:
					main.scene_next()


func _a_map() -> void:
	var back_gift: Dictionary = main.arena.comeback()
	if not back_gift.is_empty() and main.tutorial_done:
		var words: String = Words.t("С возвращением, охотник!\n\nМы придержали для тебя: %d монет, %d кр. и ускоритель на %d боя.") % [back_gift.coins, back_gift.gems, back_gift.boost]
		ask = {"text": words, "ok": Words.t("ЗАБРАТЬ"), "only": true, "yes": func() -> void:
			main.meta.s.away = 0
			say(main.grant(back_gift), true, "reward")
			main._write_save()}
		return
	var fresh: String = main.gear.news() if main.tutorial_done else ""
	if fresh != "":
		var g: Dictionary = main.gear.d.list[fresh]
		ask = {"text": Words.t("НОВАЯ СПОСОБНОСТЬ") + "\n\n" + String(g.name) + "\n" + String(g.about), "icon": "ab_" + fresh, "ok": Words.t("БЕРУ"), "only": true, "yes": func() -> void:
			main.meta.s.told[fresh] = true
			main.gear.choose(fresh)
			say(Words.t("Кнопка заряжается в бою за убийства"), true, "reward")
			main._write_save()}
		return
	for i in range(main.meta.d.chapters.size()):
		if ui.consume("place_%d" % i):
			var again: bool = main.chapter_sel == i
			main.chapter_sel = i
			if again and chapter_open(spot()):
				open_place(false)
			return
	if ui.consume("act"):
		_turn_act(act_now() + 1)
		return
	if ui.consume("act_back"):
		_turn_act(act_now() - 1)
		return
	if ui.consume("modes"):
		open_place(true)
		return
	if ui.consume("duo"):
		_go("coop")
		return
	if ui.consume("enter"):
		open_place(false)


## The card a player most likely wants: the first mission not won yet.
func _first_card() -> int:
	var list := cards(chapter())
	for i in range(list.size()):
		if list[i].open and int(list[i].get("stars", 1)) == 0:
			return i
	return 0


func _a_place() -> void:
	if ui.consume("dark"):
		main.dark = not main.dark
		main.card_sel = _first_card()
		show.centre_card(main.card_sel, cards(chapter()).size())
		main.sfx.play("roar" if main.dark else "void")
		return
	var list := cards(chapter())
	for i in range(list.size()):
		if ui.consume("card_%d" % i):
			if main.card_sel == i and list[i].open:
				_begin(list[i])
				return
			main.card_sel = i
			show.centre_card(i, list.size())
	if ui.consume("start") and main.card_sel < list.size() and list[main.card_sel].open:
		_begin(list[main.card_sel])


func _begin(c: Dictionary) -> void:
	if c.get("mode", "") == "coop":
		back_to = "map"
		_go("coop")
		return
	if c.get("mode", "") == "rogue" and main.trail.on():
		main.trail.open()
		return
	if c.has("mission"):
		main._set_mission(c.mission)
		main.mod = ""
	else:
		main._set_mode(c.mode)
	main.mode = "loadout"


func _a_armory() -> void:
	for id in main.ARMORY:
		if ui.consume("up_" + id):
			item = id
			skins_open = false
			main.mode = "weapon"


	if ui.consume("go_gear"):
		main.mode = "abilities"


func _a_abilities() -> void:
	for id in main.gear.d.order:
		if ui.consume("abt_" + id):
			main.gear.choose(id)
			main._write_save()
		if ui.consume("abu_" + id):
			if main.gear.train(id):
				say(Words.t("%s: уровень %d") % [main.gear.d.list[id].name, main.gear.level(id)])
			elif main.gear.waits(id) != "":
				say(_later(main.gear.waits(id)), false)
			elif not main.gear.full(id):
				say(Words.t("Не хватает монет"), false)


func _later(place: String) -> String:
	return Words.t("Следующий уровень откроет локация «%s»") % place


func _a_weapon() -> void:
	if ui.consume("look3d"):
		show.look(item, "weapon", main.ARMORY.filter(func(k: String) -> bool: return not k in ["grenade", "cryo", "armor"]))
		return
	if ui.consume("wtab"):
		skins_open = not skins_open
		return
	var L := layout()
	for n in L:
		if L[n].has("wskin") and ui.consume(n):
			if L[n].wskin != "":
				show.look(L[n].wskin, "weapon", skins_of(item))
			elif main.skin.has(item):
				main.armory_act(main.skin[item])     # taking the skin off
				say(Words.t("Обычный вид"))
			return
	if ui.consume("buy"):
		if main.armory_act(item):
			say(Words.t("Куплено!"))
		else:
			say(Words.t("Не хватает монет"), false)
	for n in range(3):
		if ui.consume("axis%d" % n):
			if main.buy_upgrade(item + axes()[n].id):
				main.sfx.play("buy")
			else:
				var lv: int = main.upgrade_level(item + axes()[n].id)
				var place: String = main.cap_place(lv, int(main.tuning.armory.max_level))
				say(_later(place) if place != "" else Words.t("Не хватает монет") if lv < int(main.tuning.armory.max_level) else Words.t("Уже максимум"), false)


func _a_heroes() -> void:
	if gallery >= 0:
		for way in [-1, 1]:
			if ui.consume("art_prev" if way < 0 else "art_next"):
				gallery = posmod(gallery + way, arts().size())
				gallery_way = way
				gallery_t = ui._t
		if ui.consume("art_all"):
			gallery = -1
		return
	if ui.consume("art"):
		gallery = maxi(0, arts().map(func(a: Dictionary) -> String: return a.id).find(hero_sel))
		gallery_t = ui._t
		return
	for h in main.meta.d.heroes:
		if ui.consume("hero_" + h.id):
			hero_sel = h.id
	var h: Dictionary = main.meta.hero(hero_sel)
	if ui.consume("pick_hero"):
		main.meta.s.hero = h.id
		main._write_save()
		main._apply_hero_skin()
		say(h.name + Words.t(" идёт в бой"))
	for id in main.tuning.skins:
		if main.tuning.skins[id].item == "hero" and ui.consume("dress_" + id):
			show.look(id, "heroes", dresses(h.id))


func _a_skills() -> void:
	for id in main.meta.d.skills.nodes:
		if ui.consume("node_" + id):
			node_sel = id
	if ui.consume("learn"):
		if main.meta.learn(node_sel, main.level()):
			main._write_save()
			main.sfx.play("level")
		else:
			say(Words.t("Нет очков навыков: повышай уровень") if main.meta.points_left(main.level()) <= 0 else Words.t("Сначала изучи предыдущий навык"), false)
	if ui.consume("respec"):
		var c := int(main.meta.d.skills.respec)
		if main.total_coins >= c and not main.meta.s.skills.is_empty():
			main.total_coins -= c
			main.meta.s.skills = {}
			main._write_save()
			say(Words.t("Очки возвращены"))


func _a_goals() -> void:
	if ui.consume("gtab4"):
		goal_tab = 4
		main.account.ask_ranks()
	if ui.consume("door"):
		main.account.ranks = {}
		goal_tab = 0
		main.account.open()
	for i in range(4):
		if ui.consume("gtab%d" % i):
			goal_tab = i
		if ui.consume("pact%d" % i):
			var p: Dictionary = main.arena.take_pact(i)
			if not p.is_empty():
				main.meta.s.pass_xp += 150
				say(main.grant(p), true, "reward")
	if ui.consume("chest"):
		var box: Dictionary = main.arena.take_chest()
		if not box.is_empty():
			say(main.grant(box), true, "chest")
	for i in range(3):
		if ui.consume("task%d" % i):
			var t: Dictionary = main.meta.take_task(i)
			if not t.is_empty():
				main.meta.s.pass_xp += 60
				say(main.grant(t), true, "reward")
	var list: Array = main.meta.d.feats
	for i in range(list.size()):
		if ui.consume("feat%d" % i):
			var f: Dictionary = main.meta.take_feat(i)
			if not f.is_empty():
				say(main.grant({"gems": f.gems}), true, "reward")
	var pages := (list.size() + 5) / 6
	if ui.consume("gprev"):
		goal_page = (goal_page + pages - 1) % pages
	if ui.consume("gnext"):
		goal_page = (goal_page + 1) % pages
	if ui.consume("gift"):
		var g: Dictionary = main.meta.take_gift(main.day)
		if not g.is_empty():
			say(main.grant(g), true, "reward")


func _a_bestiary() -> void:
	var pages: int = (main.meta.story.beasts.size() + BEASTS - 1) / BEASTS
	for n in ["bprev", "bnext"]:
		if ui.consume(n):
			beast_page = (beast_page + (1 if n == "bnext" else pages - 1)) % pages
			beast = beast_page * BEASTS
	for i in range(main.meta.story.beasts.size()):
		if ui.consume("beast%d" % i):
			beast = i
			var got: int = main.meta.take_study(main.meta.story.beasts[i].id)
			if got > 0:
				say(Words.t("Изучено! ") + main.grant({"gems": got}))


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
			main.scene_place(id)
			main.play_scene(id, func() -> void: main.mode = "diary")
			return


## Everything earned in the pass goes to the player.
func take_pass() -> void:
	var n := 0
	for r in main.meta.take_pass():
		main.grant(r)
		n += 1
	if n > 0:
		say(Words.t("Наград получено: %d") % n)


func _a_pass() -> void:
	show.act_pass()
	if ui.consume("take_pass"):
		take_pass()
	if ui.consume("gold_usd"):
		_pay({"id": "pass", "name": Words.t("Золотой пропуск"), "usd": main.meta.d["pass"].usd})


func _a_shop() -> void:
	var L := layout()
	for i in range(3):
		if ui.consume("stab%d" % i):
			shop_tab = i
			return
	for n in L:
		if L[n].has("good") and ui.consume(n):
			_buy(L[n].good)
			return


## Skins the shop sells: those of the season pass are won there.
func _wanted() -> Array:
	return main.tuning.skins.keys().filter(func(id: String) -> bool: return not main.tuning.skins[id].has("pass") and not main.is_owned(id))


## The skins in the shop today, the same for everyone. Each night the window moves on, so tomorrow all of them are others.
func showcase() -> Array:
	var out: Array = []
	for sort in ["hero", "weapon"]:
		var pool: Array = main.tuning.skins.keys().filter(func(id: String) -> bool: return not main.tuning.skins[id].has("pass") and (main.tuning.skins[id].item == "hero") == (sort == "hero"))
		var n := mini(int(main.meta.d.shop.show[sort]), pool.size())
		for i in range(n):
			out.append(pool[(main.day * n + i) % pool.size()])
	return out


## The skin sold cheaper today, one of the showcase, or "" when the player has them all.
func offer() -> String:
	var left := showcase().filter(func(id: String) -> bool: return not main.is_owned(id))
	return left[main.day * 7 % left.size()] if not left.is_empty() else ""


func offer_price(id: String) -> float:
	return snappedf(float(main.tuning.skins[id].usd) * float(main.meta.d.shop.offer_cut), 0.1) - 0.01


## The skin of the week for crystals: only on the days of a sale, one a week; "" otherwise.
func sale() -> String:
	if not main.meta.sale_on(main.day) or int(main.meta.s.sale_week) == main.meta.week(main.day):
		return ""
	var left := _wanted()
	left.erase(offer())
	return left[main.meta.week(main.day) * 5 % left.size()] if not left.is_empty() else ""


func sale_price(id: String) -> int:
	return int(ceil(float(main.tuning.skins[id].usd) * float(main.meta.d.shop.sale.per_usd) / 10.0)) * 10


## A price in dollars, as it is written on the buttons.
static func usd(n: float) -> String:
	return "$%.2f" % n


func sold(g: Dictionary) -> bool:
	match String(g.id):
		"chest": return int(main.meta.s.chest_day) >= main.day
		"offer": return offer() == ""
		"sale": return sale() == ""
		"vip": return main.meta.vip(main.day)
		"pass": return main.meta.s.gold
	return main.meta.s.bought.get(g.id, false)


func _spend(cost: Dictionary) -> bool:
	if main.total_coins < int(cost.get("coins", 0)) or main.total_gems < int(cost.get("gems", 0)):
		return false
	main.total_coins -= int(cost.get("coins", 0))
	main.total_gems -= int(cost.get("gems", 0))
	return true


func _buy(g: Dictionary) -> void:
	if g.has("skin"):
		show.look(g.skin, "shop", showcase())
	elif g.id == "sale" and sold(g):
		say(Words.t("Акция бывает по выходным и праздникам"), false)
	elif sold(g):
		say(Words.t("Уже получено"), false)
	elif g.id == "chest":
		main.meta.s.chest_day = main.day
		var c: Array = main.meta.d.shop.chest
		var twice := 2 if main.meta.vip(main.day) else 1
		say(Words.t("Сундук: ") + main.grant({"coins": randi_range(int(c[0]), int(c[1])) * twice, "gems": int(main.meta.d.shop.chest_gems) * twice}), true, "chest")
	elif g.id == "offer":
		buy_skin(offer(), offer_price(offer()))
	elif g.id == "sale":
		var id := sale()
		if main.total_gems < sale_price(id):
			say(Words.t("Не хватает кристаллов"), false)
			return
		ask = {"text": Words.t("Скин «%s» за %d кристаллов?") % [main.tuning.skins[id].name, sale_price(id)], "ok": Words.t("КУПИТЬ"), "yes": func() -> void:
			if _spend({"gems": sale_price(id)}):
				main.meta.s.sale_week = main.meta.week(main.day)
				say(main.grant({"skin": id}), true, "reward")}
	elif g.has("usd"):
		_pay(g)
	elif _spend(g.cost):
		say(main.grant(g.give), true, "reward")
	else:
		say(Words.t("Не хватает кристаллов"), false)


## A skin costs real money; `price` is lower on the day of its offer.
func buy_skin(id: String, price: float) -> void:
	_pay({"id": "skin", "name": main.tuning.skins[id].name, "usd": price, "give": {"skin": id}})


## Real money. There is no payment service yet, so nobody gets these goods for nothing; only the owner of the game
## (main.admin, decided by the server) takes them as a test.
func _pay(g: Dictionary) -> void:
	if not main.admin:
		say(Words.t("Оплата скоро появится"), false)
		return
	ask = {"text": Words.t("«%s»  %s\nЭто тестовая версия: деньги не списываются.\nНастоящая оплата появится вместе с выходом в магазине приложений.") % [g.name, usd(g.usd)], "ok": Words.t("ПОЛУЧИТЬ"),
		"yes": func() -> void:
			match String(g.id):
				"vip": main.meta.add_vip(main.day)
				"pass": main.meta.s.gold = true
				_:
					if g.get("once", false):
						main.meta.s.bought[g.id] = true
			main.grant(g.get("give", {}))
			say(Words.t("Тест: «%s» получено") % g.name)}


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
			if r[0] == "adult" and not st.get("adult", false):
				ask = {"text": Words.t("Режим 18+ показывает кровь, раны и оторванные части тела. Он только для взрослых.\n\nТебе уже исполнилось 18 лет?"), "ok": Words.t("МНЕ ЕСТЬ 18"), "yes": func() -> void:
					main.meta.s.set.adult = true
					main._write_save()
					say(Words.t("Режим 18+ включён"))}
				continue
			st[r[0]] = not st.get(r[0], false)
			main._write_save()
			if r[0] == "vibro":
				main.buzz(80)
	if ui.consume("gfx"):                         # auto, then from the best to the lightest
		st.gfx = (int(st.gfx) + 1) % (main.Quality.data().levels.size() + 1)
		st.gfx_auto = -1
		main.apply_settings()
		main._write_save()
		say(Words.t("Игра сама подберёт картинку под твой телефон") if int(st.gfx) == 0 else Words.t("Чем ниже качество, тем плавнее игра"))
	if ui.consume("full"):
		ui.go_full()
	if ui.consume("lang"):
		tongues = true
		return
	for id: String in Words.ALL:
		if ui.consume("lang_" + id):
			tongues = false
			main.speak(id)
			main.account.speak(id)
	if ui.consume("account"):
		main.account.open()
	if ui.consume("how"):
		how_back = true
		main.mode = "howto"
	if ui.consume("to_pause"):
		main.mode = "pause"
	if ui.consume("wipe"):
		ask = {"text": Words.t("Стереть весь прогресс?\nМонеты, звёзды, герои и скины пропадут навсегда."), "ok": Words.t("СТЕРЕТЬ"), "yes": func() -> void: main.wipe()}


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
		"abilities": _d_abilities()
		"heroes": _d_heroes()
		"skills": _d_skills()
		"goals": _d_goals()
		"bestiary": _d_bestiary()
		"diary": _d_diary()
		"pass": show.draw_pass()
		"preview": show.draw_show()
		"shop": _d_shop()
		"settings": _d_settings()
		"coop": _d_coop()
		"trail": way.draw()
	if m != "scene" and not (m == "heroes" and gallery >= 0):
		_chrome()
	if note_t > 0.0 and note != "":
		_note()
	if not ask.is_empty():
		ui._veil(0.75)
		ui._frame("panel", Rect2(300, 180, 680, 370))
		if ask.has("icon"):
			ui._icon(ask.icon, Vector2(640, 196), 44)
		ui._para(ask.text, Rect2(350, 226, 580, 190), 27, Color.WHITE, true)
		_buttons(["yes", "no"])


## What has just been bought or won: it slides into the empty corner right of the purse and covers nothing.
func _note() -> void:
	var a := clampf(note_t * 3.0, 0.0, 1.0)
	var come := clampf((2.6 - note_t) * 5.0, 0.0, 1.0)
	var from := 884.0
	var room: float = 1280.0 + ui._ox * 0.8 - from
	var y := 8.0
	if main.mode == "map":                           # that corner belongs to the acts and the settings there
		from = 640.0 - 210.0
		room = 420.0
		y = 70.0
	var wide: float = ui.font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	var w := minf(room, wide + 60.0)
	var r := Rect2(from + (room - w) * 0.5, y - 80.0 * pow(1.0 - come, 2.0), w, 62)
	ui._frame("slot_on", r, Color(1, 1, 1, a))
	if wide <= (room - 50.0) * 1.35:
		ui._fit(note, r.get_center() + Vector2(0, 8), 22, room - 50.0, Color(GOLD, a))
	else:                                            # a long one in two lines
		ui._para(note, Rect2(r.position + Vector2(24, 8), r.size - Vector2(48, 16)), 19, Color(GOLD, a), true)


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


## The wallet, the ordinary buttons and the menus of the map.
func _chrome() -> void:
	var m: String = main.mode
	if m != "title" and (m != "settings" or back_to != "pause"):
		ui._top_bar(14.0, 610.0, m != "pass")
	if ask.is_empty():
		_buttons()
	if m != "map":
		return
	var L := layout()
	for n in L:
		var r: Rect2 = L[n].rect
		var k: float = 1.0 - 0.1 * float(ui._press_k.get(n, 0.0))
		if L[n].has("menu"):
			var mn: Array = L[n].menu
			var c := r.position + Vector2(54, 50)
			ui._push(c, k * maxf(0.01, ui._enter(0.03 * r.position.y / 128.0)))
			ui._disc(mn[3], c, 48.0)
			ui._icon(mn[2], c, 30)
			ui._pill(Rect2(c.x - 58, c.y + 36, 116, 30), Color(0.1, 0.06, 0.2, 0.96), 999.0, 3.0, Color(0.05, 0.02, 0.1))
			ui._fit(Words.t(mn[1]), Vector2(c.x, c.y + 57), 17, 100, Color.WHITE)
			ui._pop()
			if dots().get(mn[0], false):
				_dot(c + Vector2(36, -36))
		elif L[n].has("round"):
			ui._push(r.get_center(), k)
			ui._disc("ring", r.get_center(), 38.0)
			ui._icon(L[n].round, r.get_center(), 23)
			ui._pop()


func _title(s: String) -> void:
	ui._veil(0.55)
	ui._frame("violet", Rect2(346, 10, 240, 64))
	ui._fit(s, Vector2(466, 52), 32, 172, Color.WHITE)


func _d_title() -> void:
	ui._text("v1.2", Vector2(1262, 704), 18, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_RIGHT)
	if main.account.nick != "":
		ui._text(main.account.nick, Vector2(18, 704), 22, GOLD)


# ---------------------------------------------------------------- the world map
func _d_map() -> void:
	var list: Array = main.meta.d.chapters
	var L := layout()
	var now: Dictionary = main.meta.d.acts[act_now() - 1]
	if now.has("bits"):                              # snow of the second act, spores of the third, embers of the fourth
		_snow(Color(String(now.bits)), act_now() > 2)
	var sign_box := Rect2(932, 12, 164, 58)
	ui._pill(sign_box, Color(0.05, 0.02, 0.12, 0.8), 14.0)
	ui._fit(Words.t(now.name), Vector2(sign_box.get_center().x, 48), 20, 152, Color.WHITE)
	for i in range(list.size()):
		var c: Dictionary = list[i]
		if int(c.act) != int(spot().act):
			continue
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
			ui._fit(c.name, Vector2(mid.x - 14, mid.y + 8), 21, r.size.x - 74, Color(1, 1, 1, 0.75))
			ui._lock(Vector2(r.end.x - 24, mid.y), 14)
		elif st[1] > 0:
			ui._fit(c.name, Vector2(mid.x, mid.y - 2), 21, r.size.x - 34, Color.WHITE)
			ui._star(Vector2(mid.x - 32, mid.y + 17), 10, true)
			ui._text("%d/%d" % st, Vector2(mid.x - 14, mid.y + 24), 19, GOLD)
		ui._pop()
	# what is chosen
	var c := spot()
	ui._frame("slot", Rect2(820, 604, 440, 106))
	ui._fit(c.name, Vector2(934, 651), 26, 190, Color.WHITE)
	if not chapter_open(c):
		ui._fit(Words.t("Пройди предыдущую локацию"), Vector2(1044, 686), 20, 400, Color(1.0, 0.6, 0.6))
	else:
		var st := chapter_stars(c)
		ui._text("%d / %d" % st, Vector2(952, 686), 23, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
		ui._star(Vector2(890, 678), 13, true)


## Snow over the map; `up`: motes that rise instead.
func _snow(tone: Color, up := false) -> void:
	var full: Rect2 = ui.whole()
	for i in range(int(70 * float(main.quality.now().air))):
		var a := fposmod(sin(i * 12.99) * 43758.5, 1.0)
		var b := fposmod(sin(i * 78.23) * 12345.7, 1.0)
		var size := 2.0 + 4.0 * b
		var y := fposmod(a * full.size.y + ui._t * (30.0 + 50.0 * b), full.size.y)
		var x := fposmod(b * 7.0 * full.size.x + ui._t * 22.0 + 26.0 * sin(ui._t * 0.8 + a * 9.0), full.size.x)
		ui.Living.spot(ui, full.position + Vector2(x, full.size.y - y if up else y), size, Color(tone, 0.35 + 0.4 * a))


func _d_arena() -> void:
	var c := chapter()
	_title(c.name)
	var L := layout()
	var list := cards(c)
	var big := int(main.meta.d.arena.main)
	ui._text(Words.t("ДРУГИЕ РЕЖИМЫ"), Vector2(640, 407), 20, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	for i in range(list.size()):
		var n := "card_%d" % i
		var k: Dictionary = list[i]
		var r: Rect2 = L[n].rect
		var on: bool = main.card_sel == i
		var come: float = ui._enter(0.05 * i)
		if come < 0.01:
			continue
		var tone := Color.WHITE if k.open else Color(1, 1, 1, 0.55)
		ui._push(r.get_center(), come * ui._btn_scale(n) * (1.0 + (0.01 * sin(ui._t * 3.6) if on else 0.0)))
		ui._frame("slot_on" if on else "slot", r)
		if i < big:
			var th := Rect2(r.position + Vector2(17, 17), r.size - Vector2(34, 34))
			ui._thumb(k.place, th, i)
			ui._pill(Rect2(th.position.x, th.end.y - 92, th.size.x, 92), Color(0.05, 0.02, 0.12, 0.78), 14.0)
			var at := Vector2(r.get_center().x, th.position.y + 82.0)
			var dim := Color.WHITE if k.open else Color(0.35, 0.35, 0.45)
			var foot: float = th.end.y - 92.0
			var bob := 3.0 * sin(ui._t * 2.0 + i)
			match k.mode:                                 # who waits there, alive
				"rogue":
					ui._walker("walker", Vector2(at.x - 118.0, foot), 140.0, 1.0, dim, 130.0)
					ui._walker("runner", Vector2(at.x + 118.0, foot), 140.0, -1.0, dim, 130.0)
				"tower": ui._walker("boss", Vector2(at.x + 104.0, foot), 154.0, -1.0, dim, 150.0)
				"coop":
					ui._face("hero", at + Vector2(-66.0, bob), 60.0)
					ui._face("lisa", at + Vector2(66.0, -bob), 60.0)
			if k.open:
				if k.mode != "coop":
					ui._icon(k.icon, at - Vector2(70.0 if k.mode == "tower" else 0.0, 0.0), 54.0 + 2.0 * sin(ui._t * 2.4 + i * 1.7))
			else:
				ui._pill(th, Color(0.0, 0.03, 0.04, 0.5), 14.0)
				ui._lock(at, 40)
			ui._fit(k.name, Vector2(at.x, th.end.y - 48), 38, th.size.x - 30, tone)
			ui._fit(k.sub, Vector2(at.x, th.end.y - 17), 21, th.size.x - 30, GOLD if k.open else DIM)
			if on and k.open:
				ui._glint(th, 1.0)
		else:
			var th := Rect2(r.position + Vector2(11, 11), r.size - Vector2(22, 22))
			ui._thumb(k.place, th, i)
			ui._pill(th, Color(0.03, 0.01, 0.09, 0.62), 12.0)
			if k.open:
				ui._icon(k.icon, Vector2(r.get_center().x, th.position.y + 30), 24)
			else:
				ui._lock(Vector2(r.get_center().x, th.position.y + 30), 17)
			ui._fit(k.name, Vector2(r.get_center().x, th.end.y - 14), 20, th.size.x - 14, Color(0.6, 1.0, 0.7) if k.get("daily", false) and k.open else tone)
		ui._pop()
	if main.card_sel < list.size():
		var k: Dictionary = list[main.card_sel]
		var tail: String = "" if main.card_sel < big else String(k.sub) + ". "
		ui._para(tail + k.about if k.open else Words.t("Сначала пройди предыдущую миссию."), Rect2(150, 540, 980, 60), 22, Color.WHITE, true)


func _d_place() -> void:
	if main.arena_on:
		_d_arena()
		return
	var c := chapter()
	if main.dark:                                    # the room turns red and breathes
		ui._pill(ui.whole(), Color(0.55, 0.0, 0.05, 0.3 + 0.06 * sin(ui._t * 1.7)), 0.0)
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
		var come: float = ui._enter(0.05 * clampf((r.position.x + ui._ox) / CARD_STEP, 0.0, 6.0))
		if come < 0.01:
			continue
		ui._push(r.get_center(), come * ui._btn_scale(n) * (1.0 + (0.012 * sin(ui._t * 3.6) if on else 0.0)))
		ui._frame("slot_on" if on else "slot", r)
		var th := Rect2(r.position + Vector2(17, 66), Vector2(r.size.x - 34, r.size.y - 118))
		ui._thumb(k.place, th, i)
		if not k.open:
			ui._pill(th, Color(0.0, 0.03, 0.04, 0.62), 18.0)
			ui._lock(th.get_center(), 34)
		elif k.has("mission"):
			ui._pill(Rect2(th.position.x + 8, th.end.y - 40, th.size.x - 16, 34), Color(0.05, 0.02, 0.12, 0.7))
			for q in range(3):
				ui._star(Vector2(th.get_center().x - 44 + q * 44, th.end.y - 23), 13, q < k.stars)
		else:
			ui._pill(th, Color(0.0, 0.03, 0.04, 0.35), 18.0)
			ui._icon(k.icon, th.get_center(), 52)
		ui._fit(k.name, Vector2(r.get_center().x, r.position.y + 48), 25, r.size.x - 34, Color(0.6, 1.0, 0.7) if k.get("daily", false) else (Color.WHITE if k.open else Color(1, 1, 1, 0.55)))
		var wide: float = minf(ui.font.get_string_size(k.sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x, r.size.x - 74.0)
		ui._icon(k.icon, Vector2(r.get_center().x - wide * 0.5 - 10.0, r.end.y - 30), 13, Color.WHITE if k.open else Color(1, 1, 1, 0.5))
		ui._fit(k.sub, Vector2(r.get_center().x + 12.0, r.end.y - 24), 18, r.size.x - 74, Color(1.0, 0.8, 0.45) if k.get("boss", false) else DIM)
		if on and k.open:
			ui._glint(th, 1.0)
		ui._pop()
	var far: float = show.reach()
	if far > 0.0:                                    # there is more to the sides: arrows and a thin bar say so
		var beat := 5.0 * sin(ui._t * 5.0)
		if show.scroll > 40.0:
			ui._arrow(Vector2(30.0 - ui._ox - beat, 292), 24, -1.0)
		if show.scroll < far - 40.0:
			ui._arrow(Vector2(1250.0 + ui._ox + beat, 292), 24, 1.0)
		var part: float = clampf(1240.0 / (1240.0 + far), 0.1, 1.0)
		ui._pill(Rect2(440, 466, 400, 8), Color(0.05, 0.02, 0.12, 0.8))
		ui._pill(Rect2(440 + 400.0 * (1.0 - part) * clampf(show.scroll / far, 0.0, 1.0), 466, 400.0 * part, 8), GOLD)
	if main.card_sel < list.size():
		var k: Dictionary = list[main.card_sel]
		ui._para(k.about if k.open else Words.t("Сначала пройди предыдущую миссию."), Rect2(180, 488, 920, 60), 23, Color.WHITE, true)
	var got := chapter_stars(c, main.dark)
	if main.dark:
		ui._fit(Words.t("Враги злее, чемпионов больше, монет в полтора раза больше"), Vector2(640, 646), 21, 620, Color(1.0, 0.55, 0.5))
	if got[1] > 0:
		ui._star(Vector2(585, 594), 18, true)
		ui._text("%d / %d" % got, Vector2(612, 603), 28, GOLD)


# ---------------------------------------------------------------- arsenal
func _skin_state(id: String) -> Array:
	var sd: Dictionary = main.tuning.skins[id]
	if main.is_owned(id):
		return [Words.t("СНЯТЬ") if main.skin.get(main.slot_of(id), "") == id else Words.t("НАДЕТЬ"), "", true]
	if sd.has("pass"):
		return [Words.t("В ПРОПУСКЕ"), "badge", false]
	if not showcase().has(id):
		return [Words.t("НЕ СЕГОДНЯ"), "", false]
	return [usd(offer_price(id) if id == offer() else float(sd.usd)), "", true]


## A line with an optional small icon before it, centred at c.
func _price(s: String, icon: String, c: Vector2, size: int, col: Color) -> void:
	if icon != "":
		var w: float = ui.font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		ui._icon(icon, c + Vector2(-w * 0.5 - 4, -size * 0.36), size * 0.62)
		c.x += size * 0.55
	ui._text(s, c, size, col, HORIZONTAL_ALIGNMENT_CENTER)


func _d_armory() -> void:
	_title(Words.t("АРСЕНАЛ"))
	var L := layout()
	var k := 0
	for id in main.ARMORY:
		var n: String = "up_" + id
		if not L.has(n):
			continue
		var r: Rect2 = L[n].rect
		var mid := r.get_center().x
		var have: bool = main.is_owned(id)
		var come: float = ui._enter(0.02 * k)
		k += 1
		if come < 0.01:
			continue
		var zoom: float = come * ui._btn_scale(n)
		ui._push(r.get_center(), zoom)
		ui._frame("slot", r)
		ui._pic(main.skin.get(id, id), r.position + Vector2(r.size.x * 0.5, 76), Vector2(168, 94), Color.WHITE if have else Color(0.55, 0.64, 0.66), k * 1.3)
		ui._push(r.get_center(), zoom)
		if not have:
			ui._lock(r.position + Vector2(r.size.x - 34, 34), 13)
		ui._fit(Words.t("Броня") if id == "armor" else Words.t(main.ITEM_NAMES[id]), Vector2(mid, r.position.y + 158), 26, r.size.x - 30, Color.WHITE)
		if not have:
			_price(ui.sum(int(main.tuning[id].cost), true), "coin", Vector2(mid, r.position.y + 212), 25, GOLD if main.total_coins >= int(main.tuning[id].cost) else Color(1, 1, 1, 0.5))
		else:
			item = id if main.mode == "armory" else item
			for q in range(3):                   # the three upgrades at a glance
				var y := r.position.y + 178 + q * 21
				ui._icon(axes()[q].icon, Vector2(mid - 70, y + 6), 9)
				for z in range(5):
					ui._pill(Rect2(mid - 54 + z * 27, y, 23, 11), _pip(z, main.upgrade_level(id + axes()[q].id)))
		ui._pop()
	_d_gear_card(L.go_gear.rect)


## The twelfth card of the arsenal: the big abilities.
func _d_gear_card(r: Rect2) -> void:
	var zoom: float = ui._enter(0.24) * ui._btn_scale("go_gear")
	if zoom < 0.01:
		return
	ui._push(r.get_center(), zoom)
	ui._frame("violet", r)
	var all: Array = main.gear.d.order
	for i in range(6):                               # the six of them in two rows
		var c := r.position + Vector2(48 + (i % 3) * 52, 66 + (i / 3) * 56)
		ui._icon("ab_" + String(all[i]), c, 25.0 + 2.0 * sin(ui._t * 2.0 + i), Color.WHITE if main.gear.has(all[i]) else Color(0.3, 0.3, 0.45))
	ui._fit(Words.t("Способности"), Vector2(r.get_center().x, r.position.y + 176), 25, r.size.x - 34, Color.WHITE)
	ui._text("%d / %d" % [main.gear.open().size(), all.size()], Vector2(r.get_center().x, r.position.y + 212), 23, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	ui._pop()


func _d_abilities() -> void:
	_title(Words.t("СПОСОБНОСТИ"))
	var g: Node = main.gear
	for k in range(g.d.order.size()):
		var id: String = g.d.order[k]
		var it: Dictionary = g.d.list[id]
		var r := Rect2(22 + (k % 3) * 414, 96 + (k / 3) * 270, 406, 262)
		var come: float = ui._enter(0.03 * k)
		if come < 0.01:
			continue
		var on: bool = g.has(id)
		ui._push(r.get_center(), come)
		ui._frame("slot_on" if g.chosen() == id else "slot", r)
		ui._icon("ab_" + id, r.position + Vector2(80, 88), 55.0 + 2.0 * sin(ui._t * 2.2 + k), Color.WHITE if on else Color(0.3, 0.32, 0.45))
		ui._fit(it.name, r.position + Vector2(262, 54), 26, 232, Color.WHITE)
		if on:
			ui._para(it.sub, Rect2(r.position + Vector2(150, 64), Vector2(230, 62)), 19, DIM, true)
			for z in range(int(g.d.level.max)):
				ui._pill(Rect2(r.position + Vector2(152 + z * 23, 138), Vector2(19, 11)), GOLD if z < g.level(id) else Color(0.09, 0.05, 0.19))
		else:
			ui._lock(r.position + Vector2(262, 100), 17)
			ui._fit(Words.t("Откроется в главе"), r.position + Vector2(203, 188), 21, 340, DIM)
			ui._fit("«%s»" % g.brought_by(id), r.position + Vector2(203, 222), 25, 340, GOLD)
		ui._pop()


func _d_weapon() -> void:
	_title(Words.t("БРОНЯ") if item == "armor" else String(Words.t(main.ITEM_NAMES[item])).to_upper())
	ui._frame("panel", Rect2(34, 100, 470, 440))
	ui.Living.spot(ui, Vector2(269, 260), 150, Color(0.2, 0.7, 0.75, 0.16))
	ui._pic(main.skin.get(item, item), Vector2(269, 250), Vector2(390, 210))
	var line := {"armor": Words.t("Держит удар")}.get(item, Words.t(ui.ITEM_SUB.get(item, ""))) as String
	ui._text(line, Vector2(269, 420), 23, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	if item != "armor" and main.is_owned(item):
		var t := Words.t("Урон %d") % int(round(float(main.tuning[item].dmg) * (1.0 + 0.2 * main.upgrade_level(item))))
		if item in main.GUNS:
			t += Words.t("  ·  Магазин %d  ·  %.1f в сек") % [main.gun_mag(item), 1.0 / main.gun_rate(item)]
		ui._text(t, Vector2(269, 462), 21, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	if skins_open:
		_d_weapon_skins()
		return
	if not main.is_owned(item):
		ui._text(Words.t("Закрыто"), Vector2(900, 320), 40, DIM, HORIZONTAL_ALIGNMENT_CENTER)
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
			ui._pill(Rect2(r.position.x + 104 + z * 48, r.position.y + 64, 42, 16), _pip(z, lv))
	var top := int(main.tuning.armory.max_level)
	var place: String = main.cap_place(main.upgrade_cap(), top)
	if place != "":
		ui._fit(Words.t("Сейчас до уровня %d. Выше откроет локация «%s»") % [main.upgrade_cap(), place], Vector2(885, 536), 21, 700, DIM)


## The ordinary look and every skin of the weapon: worn, bought, or closed with its price.
func _d_weapon_skins() -> void:
	var L := layout()
	var k := 0
	for n in L:
		if not L[n].has("wskin"):
			continue
		var id: String = L[n].wskin
		var r: Rect2 = L[n].rect
		var mid := r.get_center().x
		var have: bool = id == "" or main.is_owned(id)
		var on: bool = main.skin.get(item, "") == id
		ui._push(r.get_center(), maxf(0.01, ui._enter(0.03 * k)) * ui._btn_scale(n))
		k += 1
		ui._frame("slot_on" if on else "slot", r)
		var win := Rect2(r.position + Vector2(13, 13), Vector2(r.size.x - 26, 122))
		var g: Color = show.glow_of(id)
		ui._pill(win, g.darkened(0.62), 22.0)
		ui.draw_texture_rect(ui.Living.soft_dot(), win, false, Color(g, 0.7))
		show._weapon(item if id == "" else id, win.get_center(), Vector2(win.size.x - 40, 100), 0.0, -0.1 + 0.03 * sin(ui._t * 1.5 + k))
		ui._push(r.get_center(), ui._btn_scale(n))
		if not have:
			ui._lock(r.position + Vector2(r.size.x - 38, 40), 15)
		ui._fit(Words.t("Обычный") if id == "" else Words.t("«%s»") % main.tuning.skins[id].name, Vector2(mid, r.position.y + 164), 25, r.size.x - 40, Color.WHITE)
		if on:
			ui._text(Words.t("НАДЕТО"), Vector2(mid, r.position.y + 194), 21, Color(0.5, 1.0, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
		else:
			ui._text(Words.t("НАДЕТЬ") if have else _skin_state(id)[0], Vector2(mid, r.position.y + 194), 22, GOLD if have or _skin_state(id)[2] else DIM, HORIZONTAL_ALIGNMENT_CENTER)
		ui._pop()


# ---------------------------------------------------------------- heroes
func _portrait(face: String, r: Rect2, col := Color.WHITE) -> void:
	var t: Texture2D = ui._maybe(FACE_DIR + face + ".webp")
	if t == null:
		ui._icon("lock", r.get_center(), 50, Color(1, 1, 1, 0.5))
		return
	var k := minf(r.size.x / t.get_width(), r.size.y / t.get_height())
	var sz := t.get_size() * k
	ui.draw_texture_rect(t, Rect2(r.position.x + (r.size.x - sz.x) * 0.5, r.end.y - sz.y, sz.x, sz.y), false, col)


## Every painted picture of the heroes and their costumes, heroes first.
func arts() -> Array:
	var out: Array = []
	for h in main.meta.d.heroes:
		out.append({"id": h.id, "name": h.name, "line": h.about, "open": bool(main.meta.s.heroes.get(h.id, false))})
		for id in dresses(h.id):
			if show.art(id) != null:
				out.append({"id": id, "name": "%s · %s" % [h.name, main.tuning.skins[id].name], "line": main.tuning.skins[id].get("about", ""), "open": true})
	return out


## The gallery: one picture over the whole height, its own blurred light behind, sparks before it.
func _d_gallery() -> void:
	var list := arts()
	var a: Dictionary = list[gallery % list.size()]
	var t: Texture2D = show.art(a.id)
	var come := minf(1.0, (ui._t - gallery_t) * 3.2)
	come = 1.0 - pow(1.0 - come, 3.0)
	var wide: Rect2 = ui.whole()
	ui._crop(t, wide, 0.5, 1.0, 0.3)
	ui._veil(0.72)
	var glow: Color = show.glow_of(a.id)
	for i in range(3):
		var g := 420.0 + i * 130.0 + 24.0 * sin(ui._t * 0.9 + i)
		ui.draw_texture_rect(ui.Living.soft_dot(), Rect2(Vector2(640 - g, 360 - g), Vector2(g, g) * 2.0), false, Color(glow, 0.16 * come))
	var h := 700.0 * (1.0 + 0.012 * sin(ui._t * 0.8))
	var w := h * t.get_width() / t.get_height()
	var at := Vector2(640 + (1.0 - come) * 160.0 * gallery_way + 5.0 * sin(ui._t * 0.55), 360 + 4.0 * sin(ui._t * 0.7))
	ui._push(at, 1.0)
	ui.draw_rect(Rect2(at - Vector2(w, h) * 0.5 - Vector2(5, 5), Vector2(w + 10, h + 10)), Color(0.02, 0.01, 0.05, 0.9))
	ui.draw_texture_rect(t, Rect2(at - Vector2(w, h) * 0.5, Vector2(w, h)), false, (Color.WHITE if a.open else Color(0.42, 0.42, 0.55)) * Color(1, 1, 1, come))
	ui._pop()
	for i in range(26):                              # sparks that rise past the hero
		var u := fmod(ui._t * (0.05 + 0.012 * (i % 5)) + i * 0.377, 1.0)
		var p := Vector2(300 + fmod(i * 97.3, 680.0) + 22.0 * sin(ui._t * 0.9 + i * 1.7), 740 - u * 780.0)
		var r := 5.0 + 3.0 * (i % 4)
		ui.draw_texture_rect(ui.Living.soft_dot(), Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(glow.lightened(0.5), 0.75 * sin(u * PI)))
	ui._pill(Rect2(300, 604, 680, 96), Color(0.05, 0.02, 0.12, 0.8), 22.0)
	ui._fit(a.name, Vector2(640, 646), 34, 640, GOLD)
	ui._para(a.line if a.open else Words.t("Откроется по сюжету"), Rect2(320, 652, 640, 44), 19, Color.WHITE, true)
	ui._text("%d / %d" % [gallery % list.size() + 1, list.size()], Vector2(1086, 440), 22, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_buttons(["art_prev", "art_next", "back"])


func _d_heroes() -> void:
	if gallery >= 0:
		_d_gallery()
		return
	_title(Words.t("ГЕРОИ"))
	var L := layout()
	if L.has("art") and show.art(hero_sel) != null:
		var ar: Rect2 = L["art"].rect
		var known: bool = main.meta.s.heroes.get(hero_sel, false)
		ui._push(ar.get_center(), maxf(0.01, ui._enter(0.0)) * ui._btn_scale("art"))
		ui._frame("slot", ar)
		var worn: String = main.skin.get("hero" if hero_sel == "vesper" else hero_sel, "")
		var look: String = worn if worn != "" and show.art(worn) != null else hero_sel
		ui._crop(show.art(look), ar.grow(-11), 0.5 + 0.12 * sin(ui._t * 0.4), 20.0, 0.12 + 0.08 * sin(ui._t * 0.31))
		if not known:
			ui._pill(ar.grow(-11), Color(0.03, 0.01, 0.08, 0.55), 20.0)
			ui._lock(ar.get_center(), 40)
		ui._glint(ar.grow(-11), 0.7)
		ui._pill(Rect2(ar.position.x + 82, ar.end.y - 66, 200, 44), Color(0.05, 0.02, 0.12, 0.8), 18.0)
		ui._icon("aim", Vector2(ar.position.x + 112, ar.end.y - 44), 14)
		ui._text(Words.t("ВЕСЬ АРТ"), Vector2(ar.position.x + 194, ar.end.y - 37), 20, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
		ui._pop()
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
		_portrait("card_" + h.id, Rect2(r.position + Vector2(16, 18), Vector2(r.size.x - 32, 134)), Color.WHITE if has and ready else Color(0.25, 0.32, 0.36))
		ui._pill(Rect2(r.position.x + 12, r.position.y + 148, r.size.x - 24, 40), Color(0.05, 0.02, 0.12, 0.75))
		ui._fit(h.name, Vector2(r.get_center().x, r.position.y + 175), 22, r.size.x - 40, Color.WHITE)
		if main.meta.s.hero == h.id:
			ui._icon("done", r.position + Vector2(r.size.x - 34, 34), 20)
		elif not has or not ready:
			ui._lock(r.position + Vector2(r.size.x - 34, 34), 15)
		ui._pop()
	var h: Dictionary = main.meta.hero(hero_sel)
	ui._frame("slot", Rect2(404, 300, 856, 196))
	ui._text(h.name, Vector2(436, 350), 30, GOLD)
	ui._text(h.role, Vector2(452 + ui.font.get_string_size(h.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x, 350), 21, DIM)
	ui._para(h.about, Rect2(436, 360, 560, 62), 21, Color.WHITE)
	ui._para(h.perk, Rect2(436, 428, 560, 56), 21, Color(0.5, 0.95, 0.9))
	if not main.meta.drawn(h):
		ui._text(Words.t("СКОРО"), Vector2(1126, 440), 34, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	elif main.meta.s.hero == h.id:
		ui._text(Words.t("В БОЮ"), Vector2(1126, 440), 34, Color(0.5, 1.0, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
	elif h.has("after") and not main.meta.s.heroes.get(h.id, false):
		ui._para(Words.t("Придёт в отряд после миссии «%s»") % main.tuning.missions[main.mission_index(h.after)].name, Rect2(1006, 372, 240, 110), 20, DIM, true)
	if dresses(h.id).is_empty():
		ui._text(Words.t("Наряды для этого героя появятся позже"), Vector2(832, 578), 22, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	for n in L:
		if not L[n].has("skin"):
			continue
		var id: String = L[n].skin
		var r: Rect2 = L[n].rect
		var sd: Dictionary = main.tuning.skins[id]
		var st := _skin_state(id)
		ui._push(r.get_center(), ui._btn_scale(n))
		ui._frame("slot_on" if main.skin.get(main.slot_of(id), "") == id else "slot", r)
		ui._dye_face(id, Vector2(r.get_center().x, r.position.y + 46), 30)
		ui._fit(sd.name, Vector2(r.get_center().x, r.position.y + 96), 21, r.size.x - 18, Color.WHITE)
		_price(st[0], "", Vector2(r.get_center().x, r.position.y + 119), 21 if st[0].begins_with("$") else (17 if r.size.x > 160.0 else 13), GOLD if st[2] else Color(1, 1, 1, 0.55))
		ui._pop()


# ---------------------------------------------------------------- skills
func _d_skills() -> void:
	_title(Words.t("НАВЫКИ"))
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
				ui.draw_line(c - Vector2(110, 0), c - Vector2(48, 0), col if open else Color(0.24, 0.19, 0.42), 7.0)
			ui._push(c, ui._btn_scale("node_" + id) * (1.08 if node_sel == id else 1.0))
			if node_sel == id:
				ui.Living.spot(ui, c, 58 + 3 * sin(ui._t * 4.0), Color(col, 0.35))
			ui._disc("ring" if not open else ["disc_red", "disc_gold", "disc_teal"][b], c, 48.0, Color.WHITE if open else Color(0.62, 0.6, 0.72))
			ui._icon(nd.icon, c, 28, Color.WHITE if open else Color(0.4, 0.45, 0.5))
			for q in range(int(nd.max)):
				ui.Living.spot(ui, c + Vector2((q - (int(nd.max) - 1) * 0.5) * 20.0, 54), 8.0, Color(0.03, 0.05, 0.06))
				ui.Living.spot(ui, c + Vector2((q - (int(nd.max) - 1) * 0.5) * 20.0, 54), 5.5, col if q < have else Color(0.24, 0.19, 0.42))
			ui._pop()
	ui._frame("panel", Rect2(872, 96, 390, 546))
	var nd: Dictionary = meta.d.skills.nodes[node_sel]
	ui._icon(nd.icon, Vector2(1067, 176), 46)
	ui._fit(nd.name, Vector2(1067, 264), 30, 330, Color.WHITE)
	var now: int = meta.rank(node_sel)
	if now > 0:
		ui._para(Words.t("Сейчас: ") + String(nd.text) % int(now * float(nd.step)), Rect2(900, 280, 334, 62), 20, Color(0.5, 0.95, 0.9), true)
	if now < int(nd.max):
		ui._para(Words.t("Дальше: ") + String(nd.text) % int((now + 1) * float(nd.step)), Rect2(900, 338, 334, 62), 20, DIM, true)
	else:
		ui._text(Words.t("Изучено полностью"), Vector2(1067, 366), 21, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	ui._text(Words.t("Очков: %d") % meta.points_left(main.level()), Vector2(1067, 430), 26, GOLD, HORIZONTAL_ALIGNMENT_CENTER)


# ---------------------------------------------------------------- goals
func _reward(r: Dictionary, c: Vector2, size := 24) -> void:
	if r.has("skin"):
		_skin_pic(r.skin, c, 30)
	elif r.has("plans") or r.has("boost"):
		_price("x%d" % int(r.get("plans", r.get("boost", 0))), "wrench" if r.has("plans") else "rate", c, size, Color(0.6, 1.0, 0.8))
	elif r.has("gems") and r.has("coins"):
		_price(ui.sum(int(r.coins)), "coin", c - Vector2(0, size * 0.6), size, GOLD)
		_price(ui.sum(int(r.gems)), "gem", c + Vector2(0, size * 0.8), size, Color(0.45, 0.8, 1.0))
	elif r.has("gems"):
		_price(ui.sum(int(r.gems)), "gem", c, size, Color(0.45, 0.8, 1.0))
	else:
		_price(ui.sum(int(r.get("coins", 0))), "coin", c, size, GOLD)


func _skin_pic(id: String, c: Vector2, r: float, col := Color.WHITE) -> void:
	if main.tuning.skins[id].item == "hero":
		ui._dye_face(id, c, r)
	else:
		ui._pic(id, c, Vector2(r * 3.0, r * 1.7), col)


func _d_goals() -> void:
	_title(Words.t("ЗАДАНИЯ"))
	var meta: RefCounted = main.meta
	if goal_tab == 4:
		_d_ranks()
		return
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
		ui._text(Words.t("Новые задания каждый день. За каждое ещё +60 очков пропуска."), Vector2(640, 634), 20, DIM, HORIZONTAL_ALIGNMENT_CENTER)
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
			ui._pill(Rect2(r.position + Vector2(106, 84), Vector2(250, 14)), Color(0.09, 0.05, 0.19))
			ui._pill(Rect2(r.position + Vector2(106, 84), Vector2(250.0 * have / int(f.n), 14)), Color(0.2, 0.75, 0.7))
			ui._text("%d/%d" % [have, int(f.n)], r.position + Vector2(366, 98), 17, DIM)
			if got:
				ui._icon("done", r.position + Vector2(526, 63), 30)
			elif not meta.feat_done(f):
				_reward({"gems": f.gems}, r.position + Vector2(526, 72), 26)
		ui._text("%d / %d" % [goal_page + 1, (list.size() + 5) / 6], Vector2(640, 620), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	elif goal_tab == 3:
		var pacts: Array = meta.s.pacts
		for i in range(pacts.size()):
			var p: Dictionary = pacts[i]
			var pd: Dictionary = main.arena.d.pacts[p.i]
			var r := Rect2(60, 158 + i * 100, 1160, 96)
			ui._frame("slot", r)
			ui._icon(pd.icon, r.position + Vector2(62, 48), 30)
			ui._text(String(pd.text) % int(pd.n), r.position + Vector2(112, 40), 25, Color.WHITE)
			ui._gauge(Rect2(r.position.x + 108, r.position.y + 48, 420, 38), float(p.n) / float(pd.n), Color(0.6, 0.35, 0.95))
			ui._text("%d / %d" % [int(p.n), int(pd.n)], Vector2(r.position.x + 318, r.position.y + 73), 17, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			_reward(pd, r.position + Vector2(770, 58), 28)
			if p.got:
				ui._icon("done", r.position + Vector2(1040, 48), 30)
		var box := Rect2(280, 560, 940, 90)
		var wait: bool = not main.arena.chest_ready()
		ui._frame("slot_on" if main.arena.chest_ready() else "slot", box)
		ui._icon("gift", box.position + Vector2(56, 45), 30 + (3.0 * sin(ui._t * 4.0) if main.arena.chest_ready() else 0.0))
		ui._text(Words.t("Сундук недели"), box.position + Vector2(100, 40), 23, Color.WHITE)
		ui._text(Words.t("Уже открыт. Новый в понедельник") if meta.s.pact_chest else Words.t("За все четыре контракта"), box.position + Vector2(100, 66), 17, DIM)
		var inside: Dictionary = main.arena.d.chest
		for q in range(3):
			var what: String = ["coins", "gems", "plans"][q]
			_reward({what: inside[what]}, box.position + Vector2((396 if wait else 420) + q * 96, 54), 22)
		if wait:
			ui._para(Words.t("Новые контракты через %d дн.") % main.arena.event_left(main.day), Rect2(1010, 582, 180, 52), 17, DIM, true)
	else:
		var here: int = meta.gift_index(main.day)
		var ready: bool = meta.gift_ready(main.day)
		for i in range(7):
			var r := Rect2(38 + i * 172, 200, 164, 290)
			var past := i < here if ready else i < (here if here > 0 else 7)
			ui._frame("slot_on" if ready and i == here else "slot", r, Color(0.6, 0.65, 0.7) if past else Color.WHITE)
			ui._text(Words.t("ДЕНЬ %d") % (i + 1), r.position + Vector2(82, 48), 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			ui._icon("done" if past else "gift", r.position + Vector2(82, 126), 42 + (3.0 * sin(ui._t * 4.0) if ready and i == here else 0.0))
			_reward(meta.d.gifts[i], r.position + Vector2(82, 226), 25)
		if not ready:
			ui._text(Words.t("Следующий подарок завтра"), Vector2(640, 590), 26, DIM, HORIZONTAL_ALIGNMENT_CENTER)


## The tables of the best: ten names each, and the own place under them.
func _d_ranks() -> void:
	var a: Dictionary = main.account.ranks
	if not a.get("boards") is Dictionary:
		ui._frame("panel", Rect2(290, 220, 700, 320))
		var why := Words.t("Загружаю") + ".".repeat(int(ui._t * 2.0) % 4)
		if a.has("error"):
			why = Words.t("Войди в аккаунт, чтобы соревноваться") if a.error == "door" else Words.t("Нет связи. Загляни позже")
		ui._fit(why, Vector2(640, 350), 30, 620, Color.WHITE)
		return
	var boards: Array = main.meta.d.ranks.boards
	for k in range(boards.size()):
		var bd: Dictionary = boards[k]
		var t: Dictionary = a.boards.get(bd.id, {})
		var r := Rect2(32 + k * 409, 158, 398, 424)
		ui._frame("panel", r)
		ui._icon(bd.icon, r.position + Vector2(50, 44), 25)
		ui._text(bd.name, r.position + Vector2(84, 46), 25, GOLD)
		ui._text(Words.t("за неделю") if bd.id != "tower" else Words.t("за всё время"), r.position + Vector2(84, 68), 16, DIM)
		var list: Array = t.get("list", [])
		for i in range(mini(list.size(), 10)):
			var y := r.position.y + 100 + i * 29.0
			var mine := int(list[i][2]) == 1
			var tone: Color = [Color(1.0, 0.82, 0.28), Color(0.82, 0.88, 0.96), Color(0.93, 0.62, 0.36)][i] if i < 3 else Color(0.66, 0.6, 0.84)
			if mine:
				ui._pill(Rect2(r.position.x + 18, y - 21, 362, 28), Color(0.45, 0.24, 0.85, 0.75), 10.0)
			ui._text(str(i + 1), Vector2(r.position.x + 44, y), 21, tone, HORIZONTAL_ALIGNMENT_CENTER)
			ui._text(String(list[i][0]).left(16), Vector2(r.position.x + 68, y), 20, Color.WHITE)
			ui._text(str(int(list[i][1])), Vector2(r.position.x + 370, y), 21, tone, HORIZONTAL_ALIGNMENT_RIGHT)
		if list.is_empty():
			ui._para(Words.t("Пока никого. Стань первым!"), Rect2(r.position + Vector2(40, 180), Vector2(318, 90)), 24, Color.WHITE, true)
		var place := int(t.get("place", 0))
		var foot := Words.t("Ты ещё не играл") if place == 0 else Words.t("Ты: %d место из %d") % [place, int(t.get("all", 0))]
		ui._fit(foot, r.position + Vector2(199, 402), 20, 350, GOLD if place > 0 else DIM)
	var pay: Array = main.meta.d.ranks.prizes
	ui._fit(Words.t("В понедельник кристаллы за место: 1 — %d, до %d — %d, до %d — %d") % [int(pay[0][1]), int(pay[1][0]), int(pay[1][1]), int(pay[2][0]), int(pay[2][1])], Vector2(760, 622), 21, 940, DIM)


# ---------------------------------------------------------------- bestiary
func _d_bestiary() -> void:
	_title(Words.t("БЕСТИАРИЙ"))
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
		ui._push(r.get_center(), maxf(0.01, ui._enter(0.02 * (i % BEASTS))) * ui._btn_scale(n))
		ui._frame("slot_on" if beast == i else "slot", r)
		var head: Texture2D = ui._bg_tex(HEADS + id + ".png")
		ui._note_in("pic", head, Rect2(r.position + Vector2(10, 31), Vector2(68, 68)))
		ui.draw_texture_rect(head, Rect2(r.position + Vector2(10, 31), Vector2(68, 68)), false, Color.WHITE if rank > 0 else Color(0.05, 0.03, 0.11))
		ui._fit(list[i].name if rank > 0 else "?", Vector2(r.get_center().x, r.position.y + 130), 17, 66, Color.WHITE)
		for q in range(3):
			ui._star(r.position + Vector2(22 + q * 22, 150), 8, q < rank)
		ui._pop()
		if rank - 1 > int(meta.s.study.get(id, 0)):
			_dot(r.position + Vector2(r.size.x - 14, 14))
	ui._text("%d / %d" % [beast_page + 1, (list.size() + BEASTS - 1) / BEASTS], Vector2(432, 691), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var b: Dictionary = list[beast]
	var rank: int = meta.study_rank(b.id)
	var box := Rect2(570, 96, 690, 546)
	ui._frame("panel", box)
	if rank == 0:
		ui._text("???", Vector2(915, 330), 90, Color(1, 1, 1, 0.3), HORIZONTAL_ALIGNMENT_CENTER)
		ui._text(Words.t("Убей хотя бы одного, чтобы открыть запись"), Vector2(915, 400), 22, DIM, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var tn: Dictionary = main.tuning[b.id]
	ui.Living.spot(ui, Vector2(730, 262), 124, Color(0.55, 0.08, 0.12, 0.28))
	if main.packs.missing(main.Packs.of_foes([b.id])).is_empty():
		ui._walker(b.id, Vector2(730, 384), 240.0, 1.0, Color.WHITE, 270.0)
	else:                                            # its pictures are still being downloaded
		ui._note_in("pic", ui._bg_tex(HEADS + String(b.id) + ".png"), Rect2(640, 200, 180, 180))
		ui.draw_texture_rect(ui._bg_tex(HEADS + String(b.id) + ".png"), Rect2(640, 200, 180, 180), false)
	ui._text(b.name, Vector2(880, 158), 38, GOLD)
	ui._text(Words.t("Водится: ") + b.home, Vector2(880, 190), 18, DIM)
	var rows := [[Words.t("Здоровье"), clampf(float(tn.hp) / 420.0, 0.06, 1.0), "heart"], [Words.t("Урон"), clampf(float(tn.dmg) / 30.0, 0.06, 1.0), "damage"], [Words.t("Скорость"), clampf(float(tn.speed) / 3.2, 0.06, 1.0), "speed"]]
	for i in range(3):
		var y := 208.0 + i * 46.0
		ui._icon(rows[i][2], Vector2(896, y + 20), 15)
		ui._text(rows[i][0], Vector2(922, y + 27), 18, Color.WHITE)
		ui._gauge(Rect2(1024, y, 210, 40), rows[i][1], [Color(0.85, 0.16, 0.2), Color(1.0, 0.6, 0.12), Color(0.2, 0.7, 0.75)][i])
	var weak: String = Words.t(main.ITEM_NAMES[b.weak]) if rank >= 2 else Words.t("узнаешь на 25 убийствах")
	ui._text(Words.t("Слабость:"), Vector2(880, 376), 20, DIM)
	ui._text(weak, Vector2(888 + ui.font.get_string_size(Words.t("Слабость:"), HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x, 376), 20, Color(0.5, 0.95, 0.9))
	ui._para(b.about, Rect2(624, 404, 596, 84), 21, Color.WHITE)
	ui._para(Words.t("Совет: ") + b.tip, Rect2(624, 494, 596, 32), 19, Color(0.5, 0.95, 0.9))
	var seen: int = int(meta.s.seen.get(b.id, 0))
	var steps: Array = meta.d.study.steps
	var next: int = int(steps[rank]) if rank < 3 else int(steps[2])
	ui._gauge(Rect2(618, 544, 372, 46), clampf(float(seen) / next, 0.0, 1.0), Color(0.75, 0.55, 0.1))
	ui._text(Words.t("Убито %d") % seen + (" / %d" % next if rank < 3 else ""), Vector2(804, 575), 19, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	ui._text(meta.d.study.names[rank - 1], Vector2(1004, 562), 22, GOLD)
	ui._text(Words.t("урон по нему +%d%%") % int(float(meta.d.study.bonus[rank - 1]) * 100.0), Vector2(1004, 584), 17, DIM)


# ---------------------------------------------------------------- diary
func _d_diary() -> void:
	_title(Words.t("СЮЖЕТ"))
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
		var mi: int = main.scene_mission(id) if not id.begins_with("meet_") else -1
		if pic != "" and ui._maybe(FACE_DIR + pic + ".webp") != null:
			ui._crop(ui._maybe(FACE_DIR + pic + ".webp"), th)
		elif mi >= 0:
			ui._thumb(main.tuning.missions[mi].place, th, mi)
		else:
			ui._pill(th, Color(0.05, 0.12, 0.14), 18.0)
			_portrait(id.trim_prefix("meet_") if id.begins_with("meet_") else "hero", th)
		if not seen:
			ui._pill(th, Color(0.0, 0.03, 0.04, 0.88), 18.0)
			ui._lock(th.get_center(), 28)
		ui._fit(sc.title if seen else Words.t("Ещё не случилось"), Vector2(r.get_center().x, r.end.y - 22), 21, r.size.x - 30, Color.WHITE if seen else Color(1, 1, 1, 0.5))
		ui._pop()
	ui._text("%d / %d" % [diary_page + 1, (main.meta.story.order.size() + 7) / 8], Vector2(640, 618), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)


# ---------------------------------------------------------------- shop
func _d_shop() -> void:
	_title(Words.t("МАГАЗИН"))
	var L := layout()
	var k := 0
	for n in L:
		if not L[n].has("good"):
			continue
		var g: Dictionary = L[n].good
		var r: Rect2 = L[n].rect
		var mid := r.get_center().x
		var y := r.position.y
		var low := r.end.y - 234.0              # the words stand at the foot of the card
		var win := Rect2(r.position + Vector2(13, 13), Vector2(r.size.x - 26, r.size.y - 118))
		var gone: bool = main.is_owned(g.skin) if g.has("skin") else sold(g)
		ui._push(r.get_center(), maxf(0.01, ui._enter(0.02 * k)) * ui._btn_scale(n))
		k += 1
		ui._frame("slot_on" if g.id in ["chest", "vip", "pass"] and not gone else "slot", r, Color(0.6, 0.65, 0.7) if gone and not g.has("skin") else Color.WHITE)
		var nm: String = g.name
		var about: String = g.get("about", "")
		var price := [usd(g.get("usd", 0.0)), "", true]
		var tagged: bool = g.has("tag") and not gone
		var pic: String = g.get("skin", offer() if g.id == "offer" else (sale() if g.id == "sale" else ""))
		if pic != "":
			nm = Words.t("«%s»") % main.tuning.skins[pic].name
			about = Words.t("Скин · Веспер") if main.tuning.skins[pic].item == "hero" else Words.t(main.ITEM_NAMES[main.tuning.skins[pic].item])
		if g.id == "chest":
			price[0] = Words.t("ОТКРЫТЬ")
		elif g.id == "offer" and pic != "":
			price[0] = usd(offer_price(pic))
			about = Words.t("вместо ") + usd(main.tuning.skins[pic].usd)
		elif g.id == "sale" and pic != "":
			price = [ui.sum(sale_price(pic), true), "gem", true]
		elif g.has("cost"):
			price = [ui.sum(int(g.cost.get("gems", 0)), true), "gem", true]
		if pic != "":
			_skin_card(pic, win, k)
			ui._push(r.get_center(), ui._btn_scale(n))
		elif g.has("art") and show.art(g.art) != null:
			var t: Texture2D = show.art(g.art)
			if t.get_height() > 1.45 * t.get_width():
				ui._crop(t, Rect2(r.position + Vector2(13, 13), Vector2(r.size.x - 26, 116)), 0.7, 20.0, 0.24)
			else:
				var q := minf(190.0 / t.get_width(), (90.0 if tagged else 108.0) / t.get_height())
				ui._note_in("pic", t, Rect2(Vector2(mid, y + (86 if tagged else 74)) - t.get_size() * q * 0.5, t.get_size() * q))
				ui.draw_texture_rect(t, Rect2(Vector2(mid, y + (86 if tagged else 74)) - t.get_size() * q * 0.5, t.get_size() * q), false)
		else:
			ui._icon(g.icon, Vector2(mid, y + (87 if tagged else 74) + (3.0 * sin(ui._t * 3.0) if g.id == "chest" and not gone else 0.0)), 42 if tagged else 46)
		if tagged:
			ui._pill(Rect2(r.position.x + 44, y + 11, r.size.x - 88, 28), Color(0.9, 0.13, 0.26), 999.0, 3.0, Color(0.05, 0.02, 0.1))
			ui._fit(g.tag, Vector2(mid, y + 31), 17, r.size.x - 116, Color.WHITE)
		if g.id == "sale" and pic == "":
			about = Words.t("по выходным и праздникам")
		ui._fit(nm, Vector2(mid, low + 154), 23, r.size.x - 34, Color.WHITE)
		ui._fit(about, Vector2(mid, low + 178), 17, r.size.x - 34, DIM)
		if gone:
			var word: String = {"chest": Words.t("ЗАВТРА"), "sale": Words.t("СКОРО")}.get(g.id, Words.t("ЕСТЬ"))
			ui._text(word, Vector2(mid, low + 215), 23, Color(0.5, 1.0, 0.6) if word != Words.t("СКОРО") else DIM, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_price(price[0], price[1], Vector2(mid, low + 215), 27, GOLD)
		ui._pop()
	if shop_tab == 1:
		var left: int = main.meta.to_reset() / 60
		ui._icon("hourglass", Vector2(470, 676), 20)
		ui._text(Words.t("Новые скины через %d ч %02d мин") % [left / 60, left % 60], Vector2(500, 685), 24, Color.WHITE)


## A skin in a frame: the splash art of a costume, or the weapon in its own light.
func _skin_card(id: String, r: Rect2, k: int) -> void:
	if main.tuning.skins[id].item == "hero":
		ui._crop(show.art(id), r, 0.5, 20.0, 0.12)
	else:
		var g: Color = show.glow_of(id)
		ui._pill(r, g.darkened(0.62), 20.0)
		ui.draw_texture_rect(ui.Living.soft_dot(), r, false, Color(g, 0.75))
		show._weapon(id, r.get_center(), Vector2(r.size.x - 20, minf(150.0, r.size.y - 30)) * (1.0 if r.size.y < 200.0 else 1.12), 0.0, (-0.14 if r.size.y < 200.0 else -0.62) + 0.03 * sin(ui._t * 1.5 + k))


# ---------------------------------------------------------------- settings
# ---------------------------------------------------------------- two players
func _l_coop(L: Dictionary) -> void:
	match main.coop.state:
		main.Coop.OFF:
			L["seek"] = _b(120, 344, 440, 96, Words.t("НАЙТИ НАПАРНИКА"), "gold", {"ic": "play", "size": 30})
			L["make"] = _b(120, 476, 440, 96, Words.t("ПОЗВАТЬ ДРУГА"), "violet", {"ic": "skins", "size": 30})
			for i in range(10):
				var k := (i + 1) % 10
				L["num_%d" % k] = _b(716 + (i % 5) * 92, 316 + (i / 5) * 88, 82, 78, str(k), "grey", {"size": 34})
			L["num_del"] = _b(716, 498, 174, 82, Words.t("СТЕРЕТЬ"), "grey", {"size": 23})
			L["join"] = _b(902, 498, 264, 82, Words.t("ВОЙТИ"), "gold" if digits.length() == 5 else "grey", {"size": 30, "off": digits.length() < 5})
		main.Coop.SEEK, main.Coop.AGAIN:
			L["quit_seek"] = _b(480, 480, 320, 84, Words.t("ОТМЕНА"), "grey", {"size": 28})
		main.Coop.WAITING when not main.coop._pair:
			L["invite"] = _b(420, 480, 440, 96, Words.t("ПОЗВАТЬ ДРУГА"), "gold", {"ic": "skins", "size": 30})
		main.Coop.READY:
			if not main.coop.ready_me:
				L["arm"] = _b(440, 548, 400, 92, Words.t("К БОЮ"), "gold", {"ic": "arms", "size": 38})


func _a_coop() -> void:
	var c: Node = main.coop
	if ui.consume("make"):
		c.open()
	if ui.consume("seek"):
		c.seek()
	if ui.consume("quit_seek"):
		c.leave()
		c.note = ""
	for i in range(10):
		if ui.consume("num_%d" % i) and digits.length() < 5:
			digits += str(i)
			c.note = ""
	if ui.consume("num_del"):
		digits = digits.left(-1)
	if ui.consume("join") and digits.length() == 5:
		c.open(digits)
	if ui.consume("invite"):
		_invite()
	if ui.consume("arm"):
		main._set_mode("coop")
		main.mode = "loadout"


## Hands the link of the room to the phone: its own "share" sheet, or the clipboard.
func _invite() -> void:
	var link := "%s/?room=%s" % [String(main.coop.address()).replace("ws", "http").replace("httphttp", "http"), main.coop.code]
	if main.coop.address().begins_with("wss://"):
		link = "https://%s/?room=%s" % [main.coop.address().substr(6), main.coop.code]
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(u){var c=function(){navigator.clipboard&&navigator.clipboard.writeText(u).catch(function(){})};if(navigator.share){navigator.share({title:'Vesperrot',text:%s,url:u}).catch(function(e){if(e.name!='AbortError')c()})}else c()})(%s)" % [JSON.stringify(Words.t("Давай вдвоём против зомби!")), JSON.stringify(link)], true)
	else:
		DisplayServer.clipboard_set(link)
	say(Words.t("Отправь другу ссылку или номер комнаты"))


## A hero standing in the room with his name under him.
func _seat(face: String, title: String, sub: String, x: float, ok: bool, flip: bool) -> void:
	var r := Rect2(x, 150, 380, 372)
	ui._frame("slot_on" if ok else "slot", r)
	var t: Texture2D = ui._maybe(FACE_DIR + face + ".webp")
	if t != null:
		var k := minf(330.0 / t.get_width(), 250.0 / t.get_height())
		var sz := t.get_size() * k
		var at := Vector2(r.get_center().x, r.position.y + 272)
		ui.draw_set_transform_matrix(ui._base() * Transform2D(0.0, at) * Transform2D(0.0, Vector2(-1.0 if flip else 1.0, 1.0), 0.0, Vector2.ZERO))
		ui.draw_texture_rect(t, Rect2(-sz.x * 0.5, -sz.y, sz.x, sz.y), false)
		ui._pop()
	ui._fit(title, Vector2(r.get_center().x, r.position.y + 312), 30, 330, Color.WHITE)
	ui._fit(sub, Vector2(r.get_center().x, r.position.y + 346), 21, 330, Color(0.6, 1.0, 0.7) if ok else DIM)


func _d_coop() -> void:
	_title(Words.t("ВДВОЁМ"))
	var c: Node = main.coop
	var me: Dictionary = main.meta.hero()
	match c.state:
		main.Coop.OFF:
			ui._frame("panel", Rect2(70, 110, 540, 500))
			ui._frame("panel", Rect2(670, 110, 540, 500))
			ui._fit(Words.t("ВМЕСТЕ СИЛЬНЕЕ"), Vector2(340, 182), 34, 460, GOLD)
			ui._para(Words.t("Бейте одного зомби вдвоём: урон +25%. Аптечка лечит обоих. Упал напарник: встань рядом и подними его."), Rect2(116, 204, 448, 130), 23, Color.WHITE, true)
			ui._fit(Words.t("ЕСТЬ НОМЕР?"), Vector2(940, 182), 34, 460, GOLD)
			for i in range(5):
				var r := Rect2(740 + i * 82, 204, 72, 84)
				ui._pill(r, Color(0.07, 0.04, 0.16), 14.0, 3.0, GOLD if i == digits.length() else Color(0.42, 0.34, 0.72))
				if i < digits.length():
					ui._text(digits[i], r.get_center() + Vector2(0, 19), 52, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			if c.note != "":
				ui._fit(c.note, Vector2(640, 96), 24, 700, Color(1.0, 0.65, 0.5))
				if c.note in [Words.t("Сервер не отвечает"), Words.t("Не получилось связаться с сервером")]:
					ui._fit(Words.t("Для игры вдвоём открой: ") + String(main.meta.d.coop.site), Vector2(760, 682), 24, 900, GOLD)
		main.Coop.SEEK:
			ui._frame("panel", Rect2(290, 160, 700, 440))
			ui._fit(Words.t("Ищу напарника") + ".".repeat(int(ui._t * 2.0) % 4), Vector2(640, 250), 40, 600, GOLD)
			var spin := Vector2(640, 336)
			ui.draw_arc(spin, 40.0, 0.0, TAU, 48, Color(0.07, 0.04, 0.16), 12.0, true)
			ui.draw_arc(spin, 40.0, ui._t * 4.0, ui._t * 4.0 + 2.0, 24, Color(0.5, 1.0, 0.6), 8.0, true)
			ui._text("%d:%02d" % [int(c.sought) / 60, int(c.sought) % 60], spin + Vector2(0, 9), 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			ui._fit((c.note + ". ") if c.note != "" else Words.t("Пока никого нет. Можно подождать или позвать друга") if c.sought > 20.0 else Words.t("Подойдёт любой, кто тоже ищет бой вдвоём"), Vector2(640, 430), 24, 620, DIM)
		main.Coop.AGAIN:
			ui._frame("panel", Rect2(290, 160, 700, 440))
			ui._fit(Words.t("Связь прервалась"), Vector2(640, 260), 40, 600, GOLD)
			ui._fit(Words.t("Возвращаюсь в комнату") + ".".repeat(int(ui._t * 2.0) % 4), Vector2(640, 350), 30, 600, Color.WHITE)
		main.Coop.WAITING when c._pair:
			ui._frame("panel", Rect2(340, 250, 600, 200))
			ui._fit(Words.t("Напарник найден") + ".".repeat(int(ui._t * 2.0) % 4), Vector2(640, 366), 40, 520, Color.WHITE)
		main.Coop.CALLING:
			ui._frame("panel", Rect2(340, 250, 600, 200))
			ui._fit(Words.t("Соединяюсь") + ".".repeat(int(ui._t * 2.0) % 4), Vector2(640, 366), 40, 520, Color.WHITE)
		main.Coop.WAITING:
			ui._frame("panel", Rect2(290, 120, 700, 490))
			ui._fit(Words.t("НОМЕР КОМНАТЫ"), Vector2(640, 196), 32, 600, GOLD)
			for i in range(5):
				var r := Rect2(395 + i * 100, 222, 90, 116)
				ui._pill(r, Color(0.07, 0.04, 0.16), 18.0, 4.0, GOLD)
				ui._text(c.code[i], r.get_center() + Vector2(0, 26), 72, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
			ui._fit((c.note + ". " if c.note != "" else "") + Words.t("Ждём напарника") + ".".repeat(int(ui._t * 2.0) % 4), Vector2(640, 400), 28, 620, Color.WHITE)
			ui._fit(Words.t("Можно выйти в мессенджер: комната ждёт тебя 4 минуты"), Vector2(640, 442), 21, 620, DIM)
		main.Coop.READY:
			_seat("card_" + me.id, me.name, Words.t("К БОЮ!") if c.ready_me else Words.t("собирается"), 190, c.ready_me, false)
			_seat("card_" + c._hero(c.mate.get("hero", "vesper")).id, c.mate_name(), Words.t("НЕТ СВЯЗИ") if c.away else Words.t("К БОЮ!") if c.ready_mate else Words.t("уровень %d") % int(c.mate.get("level", 1)), 710, c.ready_mate, true)
			ui._text("+", Vector2(640, 356), 74, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
			if c.ready_me:
				ui._fit(Words.t("Ждём, пока напарник возьмёт оружие") + ".".repeat(int(ui._t * 2.0) % 4), Vector2(640, 600), 28, 800, Color.WHITE)


func _d_settings() -> void:
	ui._veil(0.7)
	ui._frame("violet", Rect2(346 if back_to != "pause" else 510, 10, 260 if back_to == "pause" else 240, 64))
	ui._fit(Words.t("НАСТРОЙКИ"), Vector2(466 if back_to != "pause" else 640, 52), 32, 172, Color.WHITE)
	ui._frame("panel", Rect2(24, 94, 1232, 546))
	if tongues:
		return
	for i in range(ROWS.size()):
		var x := 60.0 + (i % 2) * 600.0
		var y := 112.0 + (i / 2) * 86.0
		ui._icon(ROWS[i][2], Vector2(x + 26, y + 37), 23)
		ui._text(Words.t(ROWS[i][1]), Vector2(x + 62, y + 46), 24, Color.WHITE)
		if i < 2:
			var v := int(round(float(main.meta.s.set[ROWS[i][0]]) * 5.0))
			for k in range(5):
				ui._pill(Rect2(x + 354 + k * 24, y + 52 - k * 7, 18, 10 + k * 7), GOLD if k < v else Color(0.09, 0.05, 0.19))
	ui._icon("aim", Vector2(86, 493), 23)
	ui._text(Words.t("Графика"), Vector2(122, 502), 24, Color.WHITE)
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
	var full: Rect2 = ui.whole()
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
	ui._frame("panel", Rect2(90, 512, 1100, 192))         # what is being said
	var said := String(ln.text).left(int(t * 42.0))
	if who != "":
		var name: String = main.meta.story.names[who]
		var w: float = ui.font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 70.0
		ui._frame({"hero": "grey", "boss": "red", "third": "red", "lisa": "gold", "mefody": "violet"}.get(who, "grey"), Rect2(130, 482, w, 62))
		ui._text(name, Vector2(130 + w * 0.5, 521), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	ui._para(said, Rect2(140, 554, 1000, 130), 29, Color.WHITE, who == "")
	if t > _line_time():
		ui._arrow(Vector2(1158, 672 + 4.0 * sin(ui._t * 6.0)), 18, 1.0)
	_buttons(["skip"])
