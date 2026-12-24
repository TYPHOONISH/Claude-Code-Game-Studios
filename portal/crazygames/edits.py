"""What the CrazyGames edition changes in the copy of the game. Every old text must be found exactly once, so a change
in the game that would break an edit stops the build instead of slipping through."""

EDITS = {
"src/main.gd": [
    ('const Account := preload("res://src/account.gd")\n', 'const Account := preload("res://src/account.gd")\nconst Portal := preload("res://src/portal.gd")\nvar portal := Portal.new()\n'),
    ('var mode := "title"  ', 'var mode := "title": set = _set_screen\nfunc _set_screen(to: String) -> void: mode = portal.screen(to, mode)\n#'),
    ('	Words.start()\n	tuning = _load_tuning()\n', '	portal.main = self\n	add_child(portal)\n	Words.start()\n	tuning = _load_tuning()\n'),
    ('	var cf := ConfigFile.new()\n	if cf.load(SAVE_PATH) == OK:\n		_read(cf)\n',
     '	var cf := ConfigFile.new()\n	var text := portal.saved()\n	if text != "" and Account.safe(text) and cf.parse(text) == OK:\n		_read(cf)\n'),
    ('	cf.save(SAVE_PATH)\n', '	pass                                      # portal.js keeps it\n'),
    ('	if fall_t <= 0.0:\n		_finish(false)\n', '	if fall_t <= 0.0 and not portal.offers_life():\n		_finish(false)\n'),
    ('	if mode == "pause":\n		_pause_update()\n		return\n', '	if mode == "again":\n		portal.act_again()\n		return\n	if mode == "pause":\n		_pause_update()\n		return\n'),
    ('		if end_t > 0.5:\n			if ui.consume("next"):\n				leave_results(true)\n			elif ui.consume("retry"):\n',
     '		if end_t > 0.5:\n			if ui.consume("double"):\n				portal.double()\n			elif ui.consume("next"):\n				portal.between()\n				leave_results(true)\n			elif ui.consume("retry"):\n				portal.between()\n'),
    ('			elif ui.consume("menu"):\n', '			elif ui.consume("menu"):\n				portal.between()\n'),
    ('		AudioServer.set_bus_mute(0, true)\n', ''),                     # portal.gd looks after the sound
    ('		AudioServer.set_bus_mute(0, false)\n', '		pass\n'),
],
"src/ui_layer.gd": [
    ('	if main.mode == "over" or main.mode == "win":\n		var next:', '''	if main.mode == "again":
		L["life"] = {"rect": Rect2(360, 330, 560, 104), "label": Words.t("ПОДНЯТЬСЯ: РЕКЛАМА"), "kind": "gold", "ic": "play", "size": 32, "col": Color.WHITE}
		L["lose"] = {"rect": Rect2(480, 460, 320, 78), "label": Words.t("СДАТЬСЯ"), "kind": "grey", "size": 26, "col": Color.WHITE}
		return L
	if main.mode == "over" or main.mode == "win":
		var next:'''),
    ('Words.t("НА КАРТУ"), "col": Color.WHITE}\n		return L\n', '''Words.t("НА КАРТУ"), "col": Color.WHITE}
		if main.portal.offers_double():
			L["double"] = {"rect": Rect2(), "label": Words.t("МОНЕТЫ X2: РЕКЛАМА"), "kind": "violet", "ic": "coins", "size": 21, "col": Color.WHITE}
			var row := ["double", "retry", "menu"] + (["next"] if next else [])
			var wide := 300.0 if next else 340.0
			for i in range(row.size()):
				L[row[i]].rect = Rect2(640.0 + (i - row.size() * 0.5) * (wide + 12.0) + 6.0, 594, wide, 92)
		return L
'''),
    ('	if main.mode == "howto":\n		_draw_howto()\n		return\n', '''	if main.mode == "again":
		_veil(0.45)
		_frame("panel", Rect2(280, 170, 720, 400))
		_fit(Words.t("ЕЩЁ НЕ ВСЁ!"), Vector2(640, 270), 58, 640, Color(1.0, 0.82, 0.23))
		var B := _layout()
		for n in B:
			_draw_rect_button(n, B[n], _down.get(n, false))
		return
	if main.mode == "howto":
		_draw_howto()
		return
'''),
],
"src/screens.gd": [
    # the first press of PLAY leads into the fight; what was skipped waits in the diary
    ('				elif main.meta.scene_new("intro"):\n					main.play_scene("intro", func() -> void: main.mode = "map")\n',
     '				elif main.stars_best.is_empty() and main.meta.scene_new("intro"):\n					main.meta.s.scenes["intro"] = true\n					main.meta.s.scenes["metro_platform"] = true\n					main._set_mission(0)\n					main.launch()\n'),
    # the lobby and the friends need our own server, which knows only our own pages
    ('	L["duo"] = _b(150 - ui._ox * 0.72, 628, 236, 78, Words.t("ЛОББИ"), "red", {"ic": "skins", "size": 28})\n', ''),
    ('	L["profile"] = {"rect": Rect2(12, 8, 318, 62), "label": "", "hidden": true, "col": Color.WHITE}\n', ''),
    # not for 12 years; the site has its own full-screen button
    ('["adult", "Режим 18+", "blood"], ', ''),
    ('	L["full"] = _b(660, 370, 554 if back_to == "pause" else 336, 74, Words.t("ВО ВЕСЬ ЭКРАН"), "violet", {"ic": "aim", "size": 24})\n', ''),
    ('		L["lang"] = _b(1010, 370, 204, 74,', '		L["lang"] = _b(660, 370, 554, 74,'),
    # no real money here: every price is in crystals
    ('	return "$%.2f" % n\n', '	return Words.t("%d кр.") % gems_for(n)\n\n\nstatic func gems_for(n: float) -> int:\n	return int(ceil(n * 9.0)) * 10\n'),
    ('''	if not main.admin:
		say(Words.t("Оплата скоро появится"), false)
		return
	ask = {"text": Words.t("«%s»  %s\\nЭто тестовая версия: деньги не списываются.\\nНастоящая оплата появится вместе с выходом в магазине приложений.") % [g.name, usd(g.usd)], "ok": Words.t("ПОЛУЧИТЬ"),
		"yes": func() -> void:
''', '''	if main.total_gems < gems_for(g.usd):
		say(Words.t("Не хватает кристаллов"), false)
		return
	ask = {"text": Words.t("«%s»  %s") % [g.name, usd(g.usd)], "ok": Words.t("КУПИТЬ"),
		"yes": func() -> void:
			if not _spend({"gems": gems_for(g.usd)}):
				return
'''),
    ('			say(Words.t("Тест: «%s» получено") % g.name)}', '			main._write_save()\n			say(Words.t("Уже получено") if g.name == "" else Words.t("«%s»") % g.name)}'),
    ('	elif g.id == "chest":\n		main.meta.s.chest_day', '	elif g.id == "ad_gems":\n		main.portal.gems(g.give)\n	elif g.id == "chest":\n		main.meta.s.chest_day'),
    ('	match String(g.id):\n		"chest":', '	match String(g.id):\n		"ad_gems": return not main.portal.gems_left()\n		"chest":'),
    ('			price[0] = Words.t("ОТКРЫТЬ")\n', '			price[0] = Words.t("ОТКРЫТЬ")\n		elif g.id == "ad_gems":\n			price[0] = Words.t("РЕКЛАМА")\n'),
    ('{"chest": Words.t("ЗАВТРА"), ', '{"chest": Words.t("ЗАВТРА"), "ad_gems": Words.t("ПОЗЖЕ"), '),
],
}

# English for the phrases only this edition has
PHRASES = {
    "Нет связи. Пробую ещё раз…": "No connection. Trying again…",
    "Загружаю город… %s%%": "Loading the city… %s%%",
    "Сейчас рекламы нет": "No ads right now",
    "ПОДНЯТЬСЯ: РЕКЛАМА": "GET UP: WATCH AD",
    "СДАТЬСЯ": "GIVE UP",
    "МОНЕТЫ X2: РЕКЛАМА": "COINS X2: WATCH AD",
    "%d кр.": "%d crystals",
    "«%s»  %s": "\"%s\"  %s",
    "РЕКЛАМА": "WATCH AD",
    "ПОЗЖЕ": "LATER",
    "15 кристаллов": "15 crystals",
    "до 3 раз в день": "up to 3 times a day",
}


def meta(m):
    """The shop without anything sold for money."""
    items = [g for g in m["shop"]["items"] if g["id"] != "starter" and not g["id"].startswith("gems_")]
    at = next(i for i, g in enumerate(items) if g["tab"] == 2)
    items.insert(at, {"id": "ad_gems", "tab": 2, "name": "15 кристаллов", "icon": "gem", "art": "gems", "give": {"gems": 15}, "about": "до 3 раз в день"})
    m["shop"]["items"] = items
    return m
