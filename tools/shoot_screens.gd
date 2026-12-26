## Photographs every screen and every location of the real game, at 1280x720 or a wide phone size:
## xvfb-run godot --path . --resolution 1560x720 -s tools/shoot_screens.gd -- <output folder> [screen ...]
extends SceneTree
const Words := preload("res://src/words.gd")
var SCREENS := ["title", "map", "place0", "place2", "place4", "armory", "weapon", "wskins", "wskins_locked", "hero_pass", "heroes", "skills", "goals0", "goals1", "goals2", "bestiary", "diary", "pass", "shop0", "shop1", "shop2", "settings", "ask",
	"scene_intro", "scene_metro_platform", "scene_lab_heart", "loadout", "howto", "trail_map", "trail_start", "trail_trophy", "trail_shop", "trail_event", "trail_fire", "trail_said", "trail_clear", "trail_quit", "perk", "win", "over", "win_mode", "pause", "radio", "bg0", "bg1", "bg4", "bg6", "bg8", "bg10", "bg0r", "bg4r", "bg10r",
	"pass_end", "pass_mid", "show_skin", "show_skin_run", "show_skin_cut", "show_gun", "show_gun_turn", "show_gun_back", "show_gun_edge", "show_gun_shot", "show_gun_kat", "show_gun_hero", "escape", "escape_end", "lift", "escort", "defend", "gore", "gore:runner", "gore:spitter", "gore:krasnukh", "gore:gasman", "gore:granny", "win_escape", "coop_off", "coop_wait", "coop_ready", "coop_fight", "coop_down", "coop_away", "coop_seek", "coop_again", "coop_plus", "coop_pals", "coop_three", "friends", "friends_out", "friends_faces", "map_lobby", "coop_cut", "coop_say", "coop_tally", "ability", "duo_lisa", "duo_mefody", "duo_grom", "duo_yuki", "duo_grom+grom_bear", "duo_yuki+yuki_kitsune", "scene_meet_grom", "scene_meet_yuki", "heroes_grom", "gallery", "gallery2", "scene_roof_third", "place_sewer", "place_base", "map2", "act2", "modes", "goals3", "goals4", "horde", "comeback", "load", "hit", "collect", "clock", "marked", "tower_win", "spire", "spire_low", "spire_top", "spire_boss", "event", "champs", "bg130", "bg150", "bg170", "bg200", "bg225", "flamer", "tesla", "bg12", "bg15", "bg17", "night", "night_off", "map3", "map4", "act4", "tongues", "kit1", "kit2", "kit3", "kit4", "bag", "book0", "book1", "book2", "book3", "feats1", "feats2", "feats3", "feats4"]
var g: Node3D
var i := -1
var t := 9.0
var dir := ""
var skip := false

func _initialize() -> void:
	dir = OS.get_cmdline_user_args()[0]
	SCREENS += Array(OS.get_cmdline_user_args()).slice(1).filter(func(n: String) -> bool: return not n in SCREENS and not n.begins_with("--"))
	g = load("res://src/main.gd").new()
	root.add_child(g)

func _process(dt: float) -> bool:
	t += dt
	g.ui.audit_on = true
	if t < 1.5:
		return false
	if i >= 0 and not skip:
		for q in g.ui.spills():
			print("SPILL ", SCREENS[i], " ", q)
		root.get_texture().get_image().save_jpg("%s/%s.jpg" % [dir, SCREENS[i]], 0.9)
	i += 1
	t = 0.0
	if i >= SCREENS.size():
		return true
	var s: String = SCREENS[i]
	var only := Array(OS.get_cmdline_user_args().slice(1)).filter(func(x: String) -> bool: return not x.begins_with("--"))      # --lang=en for the English pictures
	if not only.is_empty() and not s in only:
		t = 9.0
		skip = true
		return false
	skip = false
	_show(s)
	return false


## Puts the game into the state that the picture needs: a player some way into the story.
func _show(s: String) -> void:
	var m: RefCounted = g.meta
	g.total_coins = 640
	g.total_gems = 25
	g.total_xp = 900
	g.stars_best = {"metro_platform": 3, "metro_train": 2, "siege": 2, "purge": 1, "cemetery": 3}
	m.s.seen = {"walker": 130, "runner": 40, "sieve": 12, "hooded": 3, "hound": 26, "boss": 1}
	m.s.skills = {"hp": 2, "heal": 1, "dmg": 1}
	m.s.pass_xp = 6000
	m.s.plans = 2
	g.owned = {"rifle_gold": true, "katana_wave": true, "hero_frost": true, "minigun": true}
	g.upgrades = {"rifle": 3, "rifle_mag": 1}
	m.s.heroes = {"vesper": true, "lisa": true}
	m.s.stats = {"kills": 212, "combo": 23, "stars": 11, "met": 6, "wins": 5}
	for id in m.story.order.slice(0, 6):
		m.s.scenes[id] = true
	g.ui.screens.ask = {}
	g.ui.screens.note_t = 0.0
	g.radio_t = 0.0
	g.result = {"win": s.begins_with("win"), "stars": 2, "gain": 84, "gems": 2, "xp": 120, "level_up": 1, "hp_ok": true, "combo_ok": false}
	var num := int(s.right(1)) if s.right(1).is_valid_int() else 0
	if s == "heroes_grom":
		m.s.heroes.grom = true
		m.s.hero = "grom"
		g.ui.screens.hero_sel = "grom"
		g.owned.grom_bear = true
		g.skin.grom = "grom_bear"
		g.mode = "heroes"
		return
	g.ui.screens.hero_sel = "vesper"
	g.ui.screens.gallery = -1
	if s.begins_with("gallery"):
		g.mode = "heroes"
		g.ui.screens.gallery = 0 if s == "gallery" else 9
		g.ui.screens.gallery_t = g.ui._t - 1.0
		return
	if s in ["map3", "map4", "act4", "map2", "act2", "night", "night_off", "modes", "hunt_board", "hunt_won", "hunt_file", "hunt_file:bell", "hunt_load", "hunt_mid", "hunt_open", "hunt_rush", "hunt_toll", "hunt_back", "hunt_last", "hunt_fire", "hunt_fin", "tower_win", "event", "champs"] or s.is_valid_identifier() and s.begins_with("bg") and num < 0:
		for x in g.tuning.missions.slice(0, 126):
			g.stars_best[x.id] = 2
		g._front = -1
		m.s.tower = 11
		m.s.event_pts = 340
	if s in ["map3", "map4", "act4"]:
		for x in g.tuning.missions.slice(0, 405):
			g.stars_best[x.id] = 2
		g._front = -1
		g.mode = "map"
		g.ui.screens._turn_act(3 if s == "map3" else 4)
		if s == "act4":
			g.ui.screens.open_place(false)
		return
	if s == "map2":
		g.mode = "map"
		g.ui.screens._turn_act(2)
		return
	if s == "act2":
		g.mode = "map"
		g.ui.screens._turn_act(2)
		g.ui.screens.open_place(false)
		return
	if s.begins_with("night"):
		g.chapter_sel = 1
		g.ui.screens.open_place(false)
		g.dark = s == "night"
		g.stars_best[g.tuning.missions[20].id + "!"] = 3
		return
	if s.begins_with("trail_"):                      # the pages of the expedition
		var tr = g.trail
		tr.rng.seed = 5
		g._set_mode("rogue")
		tr.start()
		if s == "trail_start":
			return
		tr.run().merge({"row": 2, "hp": 0.62, "skulls": 87, "coins": 900, "gems": 4, "boons": {"fury": 2, "heart": 1, "fang": 1, "phoenix": 1, "weak": 1, "powder": 1}}, true)
		match s:
			"trail_trophy":
				tr.offer(1)
				tr.run().offer[0] = "fury"
				tr.run().offer[2] = "glass"
			"trail_shop":
				tr.run().view = "shop"
				tr._fill_shop()
				tr.run().stock[2] = ""
			"trail_event": tr.run().merge({"view": "event", "event": "doctor"}, true)
			"trail_fire": tr.run().merge({"view": "event", "event": "fire"}, true)
			"trail_said":
				tr.run().merge({"view": "event", "event": "doctor"}, true)
				tr.answer(0)
			"trail_clear": tr.run().view = "clear"
			"trail_quit": g.ui.screens.ask = {"text": Words.t("Закончить вылазку и забрать добычу? Упадёшь дальше, останется только половина."), "ok": Words.t("ОТСТУПИТЬ"), "yes": tr.leave}
		return
	if s == "modes":
		g.ui.screens.open_place(true)
		return
	if s == "comeback":
		m.s.away = 9
		g.tutorial_done = true
		g.mode = "map"
		g.ui.screens._a_map()
		return
	if s.begins_with("spire"):
		m.s.tower = {"spire": 11, "spire_low": 0, "spire_top": 29, "spire_boss": 11}[s]
		g._set_mode("tower")
		g.ui.screens.spire._seen = 0
		g.ui.screens.spire.open()
		if s == "spire_boss":
			g.ui.screens.spire.sel = 15
			g.ui.screens.spire.scroll = g.ui.screens.spire._to(15)
			g.ui.screens.spire.aim = -1.0
		return
	if s.begins_with("floor"):                       # floor7: the fight on this floor of the Tower
		g.floor_no = int(s.trim_prefix("floor"))
		g._set_mode("tower")
		g._start_run()
		g.phase = "fight"
		return
	if s.begins_with("titan"):
		_titan(s)
		return
	if s.begins_with("hunt"):
		_hunt(s)
		return
	if s.begins_with("royale"):
		_royale(s)
		return
	if s == "tower_win":
		g._set_mode("tower")
		g.result.merge({"rogue": true, "head": Words.t("ЭТАЖ %d ПРОЙДЕН") % 12, "line": Words.t("Башня, этаж %d") % 12, "rec": Words.t("Награда этажа: +%d монет и +%d кр.") % [460, 3]})
		g.mode = "win"
		return
	if s.begins_with("kit") or s == "bag":           # every weapon once in the hands and in the pockets, the big buttons on
		var all: Array = g.ITEM_NAMES.keys().filter(func(x: String) -> bool: return x != "armor")
		for x in all:
			g.owned[x] = true
		if s == "bag":
			g.loadout = ["cryo", "katana", "grenade"]
			g.mode = "loadout"
			return
		g.loadout = [["katana", "grenade", "cryo"], ["flamer", "katana", "minigun"], ["plasma", "tesla", "shotgun"], ["shotgun", "rifle", "katana"]][num - 1]
		m.s.set.big = num % 2 == 0
		g._set_mission(num * 30)
		g._start_run()
		g.mode = "play"
		g.sel = g.loadout[0]
		return
	if s == "tongues":
		g.mode = "settings"
		g.ui.screens.tongues = true
		return
	g.ui.screens.tongues = false
	if s.begins_with("book") or s.begins_with("feats"):      # the other pages of the bestiary and of the feats
		g.mode = "bestiary" if s.begins_with("book") else "goals"
		g.ui.screens.beast_page = num
		g.ui.screens.beast = num * 18 + 4
		g.ui.screens.goal_tab = 1
		g.ui.screens.goal_page = num
		for b in m.story.beasts:
			m.s.seen[b.id] = 40
		return
	if s in ["load", "hit", "collect", "clock", "marked", "event", "champs", "flamer", "tesla", "horde"]:
		var want := {"collect": "collect", "horde": "kills", "clock": "limit", "marked": "foe"}
		var at := 44
		for x in range(g.tuning.missions.size()):
			var ms: Dictionary = g.tuning.missions[x]
			if want.has(s) and (ms.get("goal", "") == want[s] or ms.has(want[s])):
				at = x
				break
		if s in ["event", "champs"]:
			g._set_mode("event")
		else:
			g._set_mission(at)
		g.curtain = s == "load"
		if s in ["flamer", "tesla"]:
			g.owned[s] = true
			g.loadout = [s, "katana"]
		g._start_run()
		g.mode = "play"
		if s == "load":
			g.load_wait = 999999
			g.EnemyCast.also(["res://assets/data/none.png"])
		if s == "hit":
			g.hp = 18.0
		if s == "horde":
			g.phase = "fight"
			g.kills = 21
			g.tide = {"k": "horde", "t": 9.0, "age": -0.3, "n": 1, "last": true}
			for q in range(8):
				g._spawn("walker")
				g.enemies.back().x = 4.0 + q * 2.1
		if s in ["flamer", "tesla"]:
			g.sel = s
		if s in ["marked", "champs"]:
			for q in range(4):
				g._spawn("walker")
				var e: Dictionary = g.enemies.back()
				e.x = 8.0 + q * 2.4
				if s == "champs":
					e.trait = ["swift", "bomb", "toxic", "leech"][q]
				elif q == 0:
					g.stage.crown(e, true)
		return
	if s in ["place_sewer", "place_base"]:
		for id in m.d.chapters.map(func(c: Dictionary) -> Array: return c.get("missions", [])).reduce(func(a: Array, b: Array) -> Array: return a + b, []):
			g.stars_best[id] = 2
		g.mode = "missions"
		g.chapter_sel = 4 if s == "place_sewer" else 5
		return
	if s == "pass_mid":
		g.mode = "pass"
		g.ui.screens.show.scroll = 330.0
		return
	if s == "pass_end":
		g.mode = "pass"
		g.ui.screens.show.scroll = g.ui.screens.show.reach()
		return
	if s.begins_with("hold:"):                                # hold:<skin>:<idle|run|fire>[:hero]: a skin in the hands of the hero, a full purse above
		g.total_coins = 1000154
		g.total_gems = 100000
		if s.count(":") > 2:
			g.meta.s.hero = s.split(":")[3]
			g.meta.s.heroes[s.split(":")[3]] = true
		g.ui.screens.show.look(s.split(":")[1], "pass", [])
		g.ui.screens.show.on_hero = true
		g.ui.screens.show.doing = s.split(":")[2]
		g.ui.screens.show._burst = -0.7
		g.ui.screens.show._shot = 0.62 if "katana" in s else 0.0
		return
	if s.begins_with("show_"):
		var h: RefCounted = g.ui.screens.show
		h.look("hero_night" if s.begins_with("show_skin") else "rifle_kraken", "pass", h.prizes())
		h.on_hero = s in ["show_skin_run", "show_skin_cut", "show_gun_hero"]
		h.doing = {"show_skin_run": "run", "show_skin_cut": "blade"}.get(s, "fire")
		if s in ["show_gun_edge", "show_gun_shot", "show_gun_kat"]:
			h.look({"show_gun_edge": "rifle_kraken", "show_gun_shot": "shotgun", "show_gun_kat": "katana"}[s], "pass", h.prizes())
			h.yaw = 1.15
			h.tilt = 0.35
			h.yaw_v = 0.0
		if s in ["show_gun_turn", "show_gun_back"]:
			h.yaw = 0.0 if s == "show_gun_turn" else 2.2
			h.yaw_v = 1.9
			h.idle_t = -9.0
		return
	if s in ["friends", "friends_out", "friends_faces", "coop_pals"]:
		_pals("" if s == "friends_out" else "VesperFan")
	if s.begins_with("friends"):
		g.ui.screens.lobby.open_friends()
		if s == "friends_faces":
			g.meta.s.avatar = "lisa"
			g.ui.screens.lobby.sheet = "faces"
		return
	if s.begins_with("coop_") or s.begins_with("duo_") or s == "map_lobby":
		var c: Node = g.coop
		c.leave()
		c.code = "48215"
		c.host = true
		c.seat = 0
		c.lead = 0
		c.note = ""
		c.what = "horde" if s in ["coop_three", "coop_tally"] else "bosses" if s != "coop_wait" else "story"
		c.nth = 7
		c.state = {"coop_off": c.OFF, "coop_wait": c.WAITING, "coop_plus": c.WAITING, "coop_pals": c.WAITING, "coop_seek": c.SEEK, "coop_again": c.AGAIN}.get(s, c.READY)
		if c.state == c.READY:
			c._got({"sys": "come", "seat": 1})
			c._got({"f": 1, "e": [["me", s.substr(4).get_slice("+", 0) if s.begins_with("duo_") else "lisa", s.get_slice("+", 1) if "+" in s else "", 9, "Alisa_77", false]]})
			c.mates[1].ready = s != "coop_ready"
			if s in ["coop_three", "map_lobby", "coop_tally", "coop_down", "coop_say"]:
				c._got({"sys": "come", "seat": 2})
				c._got({"f": 2, "e": [["me", "grom", "", 14, "Bogdan", false]]})
		g.ui.screens.lobby.sheet = {"coop_plus": "plus", "coop_pals": "pals"}.get(s, "")
		g.mode = "map" if s == "map_lobby" else "coop"
		if s in ["coop_off", "coop_wait", "coop_ready", "coop_seek", "coop_again", "coop_plus", "coop_pals", "coop_three", "map_lobby"]:
			return
		c.place = "platform"
		c.start(c.mates.keys() + [0])
		if c.mates.has(2):
			c.mates[2].tx = 5.6
			c.mates[2].x = 5.6
			c.mates[2].hp = 88.0
		for pl in c.mates.values():
			pl.hush = -60.0
		var pal: Dictionary = c.mate
		g.hero_x = 9.0
		pal.tx = {"coop_away": 25.0}.get(s, 12.2)
		pal.x = pal.tx
		pal.aim = true
		pal.art = "shotgun"
		pal.hp = 62.0
		if s == "coop_cut":
			pal.away = true
			g.mode = "play"
			return
		if s == "coop_say":
			c.saying = true
			c.said = {0: ["КО МНЕ!", 9.0], 1: ["ПРИКРОЮ!", 9.0], 2: ["Я ПУСТОЙ!", 9.0]}
			c._seat_mech(pal, false)
		if s == "coop_tally":
			c.tally = {0: {"kills": 61, "dmg": 8450.0, "saves": 1}, 1: {"kills": 48, "dmg": 9120.0, "saves": 2}, 2: {"kills": 33, "dmg": 5120.0, "saves": 0}}
			g.kills = 109
			g.mode = "play"
			g._finish(true)
			return
		if s == "coop_down":
			pal.down = true
			pal.hp = 0.0
			pal.help = 0.6
		for q in range(4):
			g._spawn(["walker", "granny", "gasman", "runner"][q])
			g.enemies.back().x = 15.5 + q * 1.3
		g.mode = "play"
		return
	if s.begins_with("car"):                      # inside the metro train: car:<x>, car_out:<seconds since the door>
		g._set_mission(range(g.tuning.missions.size()).filter(func(i: int) -> bool: return g.tuning.missions[i].id == "metro_07")[0])
		g._start_run()
		g.hero_x = float(s.get_slice(":", 1)) if s.begins_with("car:") else g.finish_x()
		if s.begins_with("car_out"):
			g.lift_t = float(s.get_slice(":", 1))
		else:
			for q in range(3):
				g._spawn(["walker", "ticket", "runner"][q])
				g.enemies.back().x = g.hero_x + 3.0 + q * 1.4
		g.cam.position.x = g.cam_goal()
		g.mode = "play"
		return
	if s in ["escape", "escape_end", "lift", "escort", "defend"] or s.begins_with("gore"):
		g.meta.s.set.adult = s.begins_with("gore")
		if s.begins_with("gore"):
			g._set_mission(0)
		else:
			g._set_mode(s.get_slice("_", 0) if s != "lift" else "escape")
		g._start_run()
		if s == "lift":
			g.hero_x = g.finish_x() + 0.1
		elif s == "escape_end":
			g.hero_x = g.finish_x() - 3.0
		elif s.begins_with("gore"):
			var kind: String = s.get_slice(":", 1) if ":" in s else "walker"
			for q in range(4):
				g._spawn(kind)
				g.enemies.back().x = 7.5 + q * 1.7
			g.enemies[-4].node.torn = "arm"
			g.enemies[-3].node.torn = "legs"
			g._damage(g.enemies[-2], 9999.0, "grenade")
			g._damage(g.enemies[-1], 9999.0, "katana")
		g.mode = "play"
		return
	if s.begins_with("bg") or s == "radio" or s == "pause":
		g._set_mission(int(s.trim_prefix("bg").trim_suffix("r")) if s != "pause" else 0)
		g._start_run()
		g.hero_x = g.WORLD_W + 9.0 if s.ends_with("r") else 5.0
		if s == "radio":
			g.radio = ["lisa", Words.t("Слева, слева! Ой, и справа тоже!")]
			g.radio_t = 5.0
			g.hero_x = -9.0
			g.rage = 1.0
		if s == "pause":
			g.mode = "pause"
	elif s.begins_with("place"):
		g.chapter_sel = num
		g.card_sel = 1
		g.mode = "missions"
	elif s.begins_with("armory"):
		g.mode = "armory"
	elif s.begins_with("goals"):
		g.ui.screens.goal_tab = num
		g.account.ranked = true
		if num == 4:
			var rows: Array = ["Охотник77", "Night_Wolf", "Марічка", "Kowalski", "Zed", "Аня", "Длинноеимя_1234", "Bolt", "Крот", "Max"].map(func(n: String) -> Array: return [n, 0, 0])
			var tables := {}
			for id in ["wave", "timed", "tower"]:
				tables[id] = {"list": range(10).map(func(i: int) -> Array: return [rows[i][0], 240 - i * 13, int(i == 3)]), "all": 128, "place": 4, "n": 201}
			tables.tower = {"list": [], "all": 0, "place": 0, "n": 0}
			g.account.ranks = {"week": 1, "boards": tables, "last": {}}
		g.mode = "goals"
	elif s.begins_with("scene_"):
		g.scene_place(s.substr(6))
		g.play_scene(s.substr(6), func() -> void: g.mode = "map")
		g.scene_i = 1 if s != "scene_intro" else 0
		g.scene_t = 9.0
	elif s.begins_with("wskins"):
		g.mode = "weapon"
		g.ui.screens.item = "plasma" if s.ends_with("locked") else "rifle"
		g.skin = {"rifle": "rifle_gold"}
		g.ui.screens.skins_open = true
	elif s == "hero_pass":
		g.ui.screens.show.look("grom_bear", "pass", g.ui.screens.show.prizes())
	elif s.begins_with("shop"):
		g.mode = "shop"
		g.ui.screens.shop_tab = num
	elif s == "soon":                                # a player presses the golden pass
		g.mode = "pass"
		g.ui.screens._pay({"id": "pass", "name": "", "usd": 4.99})
	elif s == "ask":
		g.mode = "shop"
		g.admin = true
		g.ui.screens._pay({"id": "vip", "name": Words.t("VIP на 30 дней"), "usd": 2.99})
	elif s.begins_with("note_"):                     # what a purchase says, on every kind of screen
		g.mode = {"note_map": "map", "note_shop": "shop", "note_armory": "armory", "note_heroes": "heroes", "note_long": "pass"}[s]
		g.ui.screens.shop_tab = 1
		g.ui.screens.say(Words.t("Сундук: ") + "+350 монет, +12 кристаллов, чертёж x3" if s == "note_long" else Words.t("Куплено!"))
		g.ui.screens.note_t = 3.6
	elif s == "win_mode":
		g.game_mode = "bosses"
		g.result.merge({"rogue": true, "head": Words.t("КОРОЛИ ПАЛИ"), "line": Words.t("Схваток выиграно: %d из %d") % [6, 6], "rec": Words.t("Рекорд: %d") % 6})
		g.mode = "win"
	else:
		g.mode = s
		g.ui.screens.item = "rifle"
		if s == "perk":
			g.perk_choices = ["dmg", "speed", "heal"]


## The board, the files and moments of the boss hunt.
func _hunt(s: String) -> void:
	var h: RefCounted = g.hunt
	g.meta.s.hunt = {} if s == "hunt_board" else {"butcher": 2, "stoker": 1}
	g.game_mode = "bosses"
	g.ui.screens.board.open()
	if s in ["hunt_board", "hunt_won"]:
		return
	if s.begins_with("hunt_file"):
		g.ui.screens.board.file = s.get_slice(":", 1) if ":" in s else "butcher"
		return
	g.hunt_id = {"hunt_load": "bell", "hunt_toll": "bell", "hunt_back": "king", "hunt_last": "king", "hunt_fire": "stoker"}.get(s, "butcher")
	g.loadout = ["rifle", "shotgun", "grenade"]
	g._set_mode("bosses")
	g.stage.m.small = true
	g._start_run()
	if s == "hunt_load":
		g.load_all = 400
		g.load_wait = 99999
		return
	g.phase = "fight"
	g.wave = 1
	g.queue = []
	g.hp = 90.0
	g.inv = 0.0
	g.hero_x = 9.0
	h.enter()
	h.e.x = 14.0
	h._in = true
	h._next = 99.0
	g.enemies[0].hp *= 0.86
	h.parts.head.hp *= 0.5
	g.play_time = 1.0 if s == "hunt_mid" else 30.0
	var blow := func(id: String, ahead: float) -> void:
		h._start(h.b.moves.filter(func(q: Dictionary) -> bool: return q.id == id)[0])
		h.move.t = 1.5 + ahead
		h.move.full = h.move.t * 1.15
	match s:
		"hunt_mid": blow.call("chop", 0.3)
		"hunt_open": h.open = 9.0
		"hunt_rush":
			h.phase = 2
			blow.call("rush", 0.4)
		"hunt_toll": blow.call("toll", 0.4)
		"hunt_back":
			h.e.x = 7.0
			h.e.face = -1
			g.hero_face = -1
			h.phase = 1
			h._lay("growth", 1.7, 0.0)
			h._turn = -9.0
		"hunt_last":
			h.phase = 1
			h._change()
			h.phase = 2
			h.parts.arm_r.broken = true
			h.parts.head.broken = true
			h.change = 0.0
			h.rubble.r = 0.5
			h.falling = {}
			blow.call("roots", 0.02)
			h.move.t = 1.38
		"hunt_fire":
			h.phase = 1
			h._fire.n = 3
			h._fire.t = 0.0
			h.d.fire.warn = 0.2
			blow.call("breath", 0.02)
			h.move.t = 1.3
		"hunt_fin":
			h.parts.arm_r.broken = true
			h._end()


## A titan in the middle of a blow: titan_<moment>[:<boss>].
func _titan(s: String) -> void:
	var h: RefCounted = g.hunt
	g.meta.s.hunt = {}
	g.game_mode = "bosses"
	g.hunt_id = s.get_slice(":", 1) if ":" in s else "butcher"
	s = s.get_slice(":", 0)
	g.loadout = ["rifle", "shotgun", "grenade"]
	g._set_mode("bosses")
	g._start_run()
	g.phase = "fight"
	g.wave = 1
	g.queue = []
	g.hero_x = 7.0
	h.enter()
	h._next = 99.0
	for q in h.hands.values() + [h.head]:
		q.x = q.gx
		q.y = q.gy
	if s in ["titan_one", "titan_breath"]:
		h._break("arm_r")
	if s in ["titan_last", "titan_bite", "titan_end"]:
		h._break("arm_r")
		h._break("arm_l")
	h.change = 0.0
	for z in h.hands.values() + [h.head]:
		z.x = z.gx
		z.y = z.gy
	var blow := func(kind: String, t: float) -> void:
		h._start(h.b.moves.filter(func(q: Dictionary) -> bool: return q.kind == kind)[0] if h.b.moves.any(func(q: Dictionary) -> bool: return q.kind == kind) else {"id": "x", "kind": kind, "warn": 1.5, "dmg": 9, "rest": 2.0, "look": "fire", "n": 2, "r": 1.6})
		h.move.t = 1.5 + t
		h.move.full = h.move.t * 1.15
	match s:
		"titan_slam": blow.call("slam", 0.2)
		"titan_lie": blow.call("slam", -1.0)
		"titan_sweep": blow.call("sweep", -1.2)
		"titan_spit": blow.call("spit", -1.0)
		"titan_breath": blow.call("breath", 0.4)
		"titan_columns": blow.call("columns", 0.3)
		"titan_bite": blow.call("bite", -0.9)
		"titan_end": h._end()


## Friends for the pictures: one of each kind.
func _pals(me: String) -> void:
	var a: Node = g.account
	a.ranked = true
	a.nick = me
	a.pals = {"asks": [{"nick": "Night_Owl", "face": "yuki", "level": 4}], "sent": ["Shadow"], "calls": [], "list": [
		{"nick": "Alisa_77", "face": "lisa", "level": 9, "ago": 5, "doing": "lobby"}, {"nick": "Bogdan", "face": "grom", "level": 14, "ago": 3, "doing": "fight"},
		{"nick": "Tymko", "face": "vesper", "level": 21, "ago": 8, "doing": "menu"}, {"nick": "Zlata", "face": "yuki", "level": 6, "ago": 780, "doing": ""}, {"nick": "Mykola_the_Great", "face": "mefody", "level": 3, "ago": 190000, "doing": ""}]}


## The dead city without a server: the words of one are put into the mouth of src/royale.gd.
func _royale(s: String) -> void:
	var r: Node = g.royale
	r.set_process(false)
	r.leave()
	g.ui.screens.royal.open()
	if s == "royale":
		return
	r.me = 1
	r.hand = s in ["royale_hand", "royale_hall"]
	r.who = {1: ["Ворон", "vesper", ""], 2: ["Kira", "lisa", ""], 3: ["Bolt", "grom", ""], 4: ["Мефодий", "mefody", ""]}
	if s == "royale_hall":
		r.state = r.WAIT
		r.here = 4
		r.left = 9
		return
	if s == "royale_end":
		r.state = r.DONE
		r.rank = 1
		r.kills = 3
		r.clock = 803.0
		r.pay = {"coins": 420, "gems": 6}
		r.table = []
		for i in range(12):
			r.table.append([i + 1, "", "vesper", i + 1, 5 - i / 3, 40 - i * 3, 900 - i * 60, i > 3])
		return
	var where: String = {"royale_gas": "gas", "royale_base": "base", "royale_lab": "lab", "royale_factory": "factory", "royale_hand": "city", "royale_zone": "city"}.get(s, s.get_slice(":", 1) if s.begins_with("royale_deep") else s.trim_prefix("royale_") if r.d.places.has(s.trim_prefix("royale_")) else "cemetery")
	var x := 14.0
	var p: Dictionary = r.d.places[where]
	if s == "royale_exit":
		x = float(p.exits[0][1])
	r.state = r.WAIT
	r._set_out()
	r._ws = WebSocketPeer.new()
	var low: int = {"royale_fog": 1, "royale_base": 2}.get(s, 0)
	var things := [[1, "rifle", x + 2.5, 2], [2, "medkit", x - 2.0, 0], [3, "ammo", x - 3.2, 0], [4, "tesla", x + 0.6, 3], [5, "armor", x - 4.4, 0]]
	r._got({"t": "s", "c": 260.0, "n": 7, "me": [x, 1, 62.0, 30.0, 1, [["pistol", 0, 12, -1], ["rifle", 2, 21, 60], null], 2, 1, 3, 0, 0, 0, 0, 0, 1, "", where, 0, low],
		"p": [[2, x + 5.5, -1, "shotgun", 64, 0, 1, 1, 0.0], [3, x - 5.0, 1, "rifle", 100, 1, 0, 0, 0.0], [4, x + 8.0, -1, "pistol", 100, 0, 0, 2, 0.0]],
		"z": [[11, "walker", x + 7.0, -1, 80, 0], [12, "hound", x - 7.0, 1, 100, 0], [13, "runner", x + 3.8, -1, 50, 0]],
		"g": things, "o": [x + 9.0] if s == "royale_lab" else [], "r": 1, "v": [x + 1.7, x - 6.0, x + 7.0],
		"k": [x - 4.0, 70] if s == "royale_gas" else [], "b": [x + 3.0, 2.0] if s == "royale_factory" else [], "w": [x - 6.0, x + 6.0] if s == "royale_zone" else [],
		"e": [["zone", "gas", 1], ["zone", "lab", 2], ["zone", "factory", 3], ["lairs", ["hospital", "fair", "sewer", "port"]], ["zone", where, 2] if s == "royale_zone" else ["noise", "base"], ["event", "boss", "base", 20.0], ["fell", 7, 2, 7]]})
	g.phase = "royale"
	r.low = low
	if s.begins_with("royale_high"):               # royale_high:<place>:<what he does>
		var id := s.get_slice(":", 1)
		var what := s.get_slice(":", 2)
		var q: Dictionary = r.d.places[id]
		var f: Dictionary = q.floors[{"cellar": 2, "car": 3, "span": 4, "lift": 0, "second": 1}.get(what, 0)]
		var hx: float = float(f.way) if what in ["ladder", "lift"] else float(q.bars[1][0]) if what == "jump" else float(q.bars[0][0]) + 3.2 if what == "slide" else float(f.x)
		var part := what.get_slice("=", 1).to_float() if "=" in what else 1.6      # ladder=2.7: that high
		what = what.get_slice("=", 0)
		if what in ["ladder", "lift"]:
			hx = float(f.way)
		var hy: float = float(f.y) if not what in ["ladder", "lift", "jump", "slide"] else part if what != "slide" else 0.0
		var g0 := [["pistol", 0, 12, -1], ["rifle", 2, 21, 60], null]
		var lot: Array = []
		for i in range(q.loot.size()):
			var l = q.loot[i]
			lot.append([100 + i, "chest", l[0] if l is Array else l, 0, l[1] if l is Array else 0.0])
		var here: Array = [[2, hx + 2.4, -1, "shotgun", 64, 0, 0, 0, 0.0, 0, hy, 0], [3, hx - 4.6, 1, "rifle", 100, 1, 0, 0, 0.0, 0, 0.0, 0], [4, hx + 5.5, -1, "pistol", 100, 0, 0, 0, 0.0, 0, 0.0, 0]]
		if what == "cellar":
			here = here.slice(0, 1)
		r._got({"t": "s", "c": 262.0, "n": 7, "me": [hx, 1, 62.0, 30.0, 1, g0, 2, 1, 3, 0, 0, 0, 0, 0, 1, "", id, 0, 0, 0, hy, 3.3 if what in ["ladder", "lift"] else null, 0], "p": here,
			"z": [[21, "walker", hx - (1.2 if what == "ladder" else 2.6), 1, 80, 0, hy if what != "jump" and what != "slide" and what != "car" else 0.0, 1 if what == "ladder" else 0]], "g": lot, "o": [], "r": 1, "v": q.cover, "k": [], "b": [], "w": []})
		r._dash_t = 0.0
		if what in ["ladder", "lift"]:
			r.y = hy
			r.climb = [float(f.y), 0.0001]
			for foe in g.enemies:                      # he comes up the same way
				foe.climbs = true
		if what == "jump":
			r.vy = 0.5
		elif what == "slide":
			r._dash_t = 99.0
			r.d.dash.speed = 0.0
			r.covers = []
			r._pull = 0.0
		for i in range(4):
			r.step(0.0001 if what in ["jump", "slide", "ladder", "lift"] else 0.016)
		r.under = 1.0 if hy < 0.0 else 0.0
		g.cam_up = r.view_up()
		g.cam.position.x = g.cam_goal()
	if s.begins_with("royale_come"):               # the ways of the infected into a place, at the moment after the colon (0..1)
		r._crowd([])
		r.covers = []
		r.people[2].node.position.y = 0.0
		var k := s.get_slice(":", 1).to_float()
		for way in r.d.director.rise:                 # time all but stands still for the picture
			r.d.director.rise[way] *= 1000.0
		for id in r.people.keys():
			r.people[id].node.queue_free()
			r.people.erase(id)
		r.things = []
		var list: Array = []
		for i in range(5):
			list.append([30 + i, ["walker", "runner", "runner", "hound", "walker"][i], [10.0, 12.2, 15.6, 17.6, 19.4][i], -1, 100, 0])
		r._crowd(list)
		for i in range(5):
			var e: Dictionary = g.enemies[i]
			e.way = ["hole", "roof", "door", "nest", "gate"][i]
			r._come(e, 0.0001)
			for n in range(20):
				r._come(e, k * float(r.d.director.rise[e.way]) / 20.0)
	if s.begins_with("royale_chests"):
		r.covers = []
		r.things = [[1, "chest", x - 5.0, 0], [6, "legend", x + 0.6, 3], [2, "vault", x + 2.6, 2], [3, "supply", x + 5.0, 2], [4, "rifle", x - 2.0, 2], [5, "medkit", x - 0.9, 0]]
		r.marks.append(["open", x - 2.0, 2.45, "chest", 0.0])
		if ":" in s:                                # at the chest, before it gives way
			r.marks.clear()
			r.d.open = 1000.0
			r.things = [[2, "vault", x + 0.9, 2]]
			r.opening = 0.7
			r.grabs.append(["tesla", x - 2.0, 3, -10.0])
	if s.begins_with("royale_sly"):                # the sword kept low through its cut, a chest searched, a wound seen to
		var n := 0
		for q in [[1, 1.0, false, false, ""], [1, 0.1, false, false, ""], [1, 0.25, false, false, ""], [1, 0.5, false, false, ""], [2, 1.0, false, false, ""], [2, 0.4, false, false, ""], [0, 1.0, false, true, ""], [0, 1.0, false, true, "res://assets/sprites/props/medkit.png"]]:
			var h: Node3D = load("res://src/hero_cast.gd").new()
			h.setup(s.get_slice(":", 1) if ":" in s else "hunter", float(g.tuning.hero.height))
			g.add_child(h)
			h.position = Vector3(x - 5.4 + 3.6 * (n % 4), 0.0 if n > 3 else 2.6, 0.4)
			h.hold_blade("katana_wave")
			h.stance = q[0]
			h.cut = q[1]
			h.blade_up = q[2]
			h.busy = q[3]
			h.aid = q[4]
			h.tick(0.016, false, 0.0)
			h.set("_snap", 0.0)
			h.solve()
			n += 1
		r.covers = []
		r.things = []
		r.people.clear()
	if s.begins_with("royale_deep"):               # royale_deep:<place>:<x>: the street itself, without buttons and with few people
		g.ui.visible = false
		g.hero_x = s.get_slice(":", 2).to_float()
		g.hero_px = g.hero_x
		g.cam.position.x = g.cam_goal()
		for z in g.enemies:
			z.x = g.hero_x + 4.0
		if g.front != null:
			g.front._process(10.0)
		if g.alive != null:                        # royale_deep:<place>:<x>:fight: after rounds and a blast, a shadow behind the glass
			g.alive.wait = 99.0
			g.bg_pic.look(g.cam.position.x, g.cam.position.y)
			if s.get_slice_count(":") > 3:
				for k in range(4):
					g.alive.shot(g.hero_x, 1, 1.5, 0.0, 16.0, 16.0, 60.0)
				g.alive.blast(g.hero_x + 7.0)
				for k in range(12):
					g.alive._process(0.02)
				g.alive.happen("breath")
				for k in range(5):
					g.alive._process(0.04)
			else:
				g.alive.happen("zombie")
				for k in range(60):
					g.alive._process(0.05)
	if s.begins_with("royale_leaps"):              # royale_leaps:<look,look…>: each climbs above, leaps and slides below
		var looks := s.get_slice(":", 1).split(",")
		for i in range(looks.size() * 2):
			var h: Node3D = load("res://src/hero_cast.gd").new()
			h.setup(looks[i / 2], float(g.tuning.hero.height))
			g.add_child(h)
			h.position = Vector3(x - 6.6 + 13.2 * i / maxf(1.0, looks.size() * 2 - 1.0), 0.0 if i % 2 == 0 else 2.2, 0.4)
			h.hold("rifle")
			h.slide = i % 4 == 0
			h.air = 0.12 if i % 4 == 2 else 0.0
			h.climb = i % 2 == 1
			for k in range(9):
				h.tick(0.016, false, 0.0)
		r.covers = []
		r.things = []
	if s.begins_with("royale_poses"):              # low, with every kind of weapon, to both sides, after a painted sword has been in the hands
		var i := 0
		for q in [["pistol", 1, -1.0], ["katana_wave", 1, 1.0], ["pistol", 1, 0.5], ["rifle", 2, -1.0], ["katana_wave", 2, -1.0], ["shotgun", 2, 0.5], ["minigun", 1, -1.0]]:
			var h: Node3D = load("res://src/hero_cast.gd").new()
			h.setup(s.get_slice(":", 1) if ":" in s else "lisa", float(g.tuning.hero.height))
			g.add_child(h)
			h.position = Vector3(x - 6.6 + 2.2 * i, 0.0 if i % 2 == 0 else 1.7, 0.4)
			h.scale.x = -1.0 if i % 3 == 0 else 1.0
			h.hold_blade("katana_wave")
			h.solve()
			h.hold("" if q[0].begins_with("katana") else q[0])
			h.hold_blade(q[0] if q[0].begins_with("katana") else "")
			h.stance = q[1]
			h.reload = q[2]
			h.tick(0.016, false, 0.0)
			i += 1
		r.covers = []
		r.things = []
	if r.people.has(2):
		r.people[2].hurt = 9.0
	if s == "royale_fog":                         # down behind a cover: nothing past it, and a mark where one was seen last
		r.dim = [0.0, 1.0]
		r.dim_x = [0.0, x + 1.7]
		r.people[2].node.queue_free()
		r.people[4].node.queue_free()
		r.people.erase(2)
		r.people.erase(4)
		r.marks.append(["lost", x + 5.5, 3.0, 2])
	if s == "royale_zone":
		r.murk = 1.0
	if s == "royale_hand":
		r.slope = 0.3
