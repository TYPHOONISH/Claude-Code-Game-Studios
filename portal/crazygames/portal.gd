## The link to CrazyGames: adverts, saves, and the second part of the game that arrives during the first fight.
## Lives only in the copy made by tools/pack_crazygames.py; the page's side of it is portal.js.
extends Node

const Words := preload("res://src/words.gd")
const MORE := "/more.pck"             # where portal.js puts the second part
const FIRST := ["title", "scene", "howto", "play", "pause", "again", "perk", "over", "win", "settings"]   # screens the first part is enough for
const QUIET_RUNS := 2                 # runs of a visit without an advert between them
const GEMS_A_DAY := 3                 # how often a day crystals are given for an advert

var main: Node3D
var ready_all := true                 # the whole game is here
var ads := false                      # the site can show adverts
var offers := false                   # rewards for adverts are offered; no longer once none came (the site's first weeks have none)
var note := ""                        # what the waiting screen says
var _want := ""                       # the screen that waits for the second part
var _then := Callable()               # what follows the advert, called with true when it was watched
var _runs := 0
var _tried := false                   # the hero has already been offered to get up in this run
var _told := ""
var _tick := 0.0
var _cover: CanvasLayer
var _line: Label
var _back: ColorRect
var _part := 0


static func on_page() -> bool:
	return OS.has_feature("web") and bool(JavaScriptBridge.eval("!!window.__portal", true))


static func ask(what: String) -> String:
	return str(JavaScriptBridge.eval("window.__portal." + what, true)) if on_page() else ""


static func yes(what: String) -> bool:                # the engine hands a page's true over as a number
	return on_page() and bool(JavaScriptBridge.eval("!!window.__portal." + what, true))


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ready_all = not OS.has_feature("web") and not OS.get_cmdline_user_args().has("--first")
	_unpack()


func _ready() -> void:
	ads = yes("ads()")
	offers = ads
	_cover = CanvasLayer.new()
	_cover.layer = 50
	_cover.visible = false
	add_child(_cover)
	var back := ColorRect.new()
	back.color = Color(0.05, 0.02, 0.1)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.add_child(back)
	back.draw.connect(func() -> void: main.ui.draw_ring(back.size * 0.5 - Vector2(0, 50), 350.0, maxf(0.0, _part * 0.01), 1.0, back, Transform2D.IDENTITY))
	_back = back
	_line = Label.new()
	_line.set_anchors_preset(Control.PRESET_FULL_RECT)
	_line.offset_top = 380                         # below the ring
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line.add_theme_font_override("font", load("res://assets/fonts/RussoOne-Regular.ttf"))
	_line.add_theme_font_size_override("font_size", 36)
	_line.add_theme_color_override("font_color", Color(1.0, 0.82, 0.23))
	_cover.add_child(_line)


func _unpack() -> void:
	if not ready_all and FileAccess.file_exists(MORE):
		ready_all = ProjectSettings.load_resource_pack(MORE, false)


## The saved progress of this player as text, "" for a new one.
func saved() -> String:
	return ask("saved()")


## The screen the game may show now; one the first part has no pictures for waits behind the cover.
func screen(to: String, from: String) -> String:
	var fine: bool = ready_all or (to in FIRST and (to != "play" or main.cur_mission == 0 and main.game_mode == "campaign"))
	if to != "play" and to != from and from == "play" and _told != "":
		ask("fight(false)")
	if fine:
		_want = ""
		if to == "play" and from != "play" and main.is_inside_tree() and _told != "":
			ask("fight(true)")
		return to
	_want = to
	ask("more()")
	return from


func _process(dt: float) -> void:
	_tick -= dt
	if _cover.visible:
		_back.queue_redraw()
	if _tick > 0.0 or not on_page():
		return
	_tick = 0.2
	if _told == "":                                   # the title is on the screen
		_told = "loaded"
		ask("loaded()")
	_unpack()
	if _want != "" and ready_all:
		var to := _want
		_want = ""
		main.mode = to
	_cover.visible = _want != ""
	if _cover.visible:
		var part := int(ask("part()"))
		_part = part
		_line.text = Words.t("Нет связи. Пробую ещё раз…") if part < 0 else Words.t("Загружаю город… %s%%") % part
	if _then.is_valid():
		var said := ask("said()")
		if said in ["done", "fail", "none"]:
			var f := _then
			_then = Callable()
			get_tree().paused = false
			ads = ads and said != "none"
			f.call(said == "done")
	AudioServer.set_bus_mute(0, yes("quiet()"))


## Shows an advert ("rewarded" or "midgame"), then calls `then`.
func advert(kind: String, then: Callable) -> void:
	if _then.is_valid():
		return
	if not on_page():
		then.call(false)
		return
	_then = then if kind != "rewarded" else func(seen: bool) -> void:
		offers = seen
		then.call(true)                               # no advert came: this once it is a gift
	get_tree().paused = true
	ask("advert('%s')" % kind)


## Between two runs, never in the first ones; the site itself decides whether enough time has passed.
func between() -> void:
	_runs += 1
	_tried = false
	if _runs > QUIET_RUNS and ads and on_page():
		advert("midgame", func(_seen: bool) -> void: pass)


# ---------------------------------------------------------------- the hero gets up
## The hero is down: may he be offered to get up? Once a run, alone.
func offers_life() -> bool:
	if _tried or not offers or main.game_mode == "coop" or (not main.friend.is_empty() and main.friend.hp <= 0.0) or (not main.camp.is_empty() and main.camp.hp <= 0.0):
		return false
	_tried = true
	main.fall_t = 0.01
	main.mode = "again"
	return true


func act_again() -> void:
	if main.ui.consume("life"):
		advert("rewarded", func(seen: bool) -> void:
			if seen:
				rise()
			else:
				lose())
	elif main.ui.consume("lose"):
		lose()


func lose() -> void:
	main.fall_t = 0.0
	main._finish(false)


func rise() -> void:
	main.fall_t = 0.0
	main.hp = main.hp_max * 0.6
	main.inv = 3.0
	main.gun.fallen = -1.0
	main.gun.slain = false
	main.disperse()
	main.mode = "play"
	main.fxl.sparkle(main.hero_x, 1.2, Color(1.0, 1.0, 1.0))
	main.sfx.play("level")


# ---------------------------------------------------------------- rewards
func offers_double() -> bool:
	return offers and int(main.result.get("gain", 0)) > 0 and not main.result.get("doubled", false)


func double() -> void:
	main.result.doubled = true
	advert("rewarded", func(seen: bool) -> void:
		if seen:
			main.total_coins += int(main.result.gain)
			main.result.gain = int(main.result.gain) * 2
			main._write_save()
			main.sfx.play("level")
		else:
			main.result.doubled = false)


func gems_left() -> bool:
	return offers and int(main.meta.s.bought.get("ad_%d" % main.day, 0)) < GEMS_A_DAY


func gems(give: Dictionary) -> void:
	advert("rewarded", func(seen: bool) -> void:
		if not seen:
			main.ui.screens.say(Words.t("Сейчас рекламы нет"), false)
			return
		var key := "ad_%d" % main.day
		for k in main.meta.s.bought.keys():       # yesterday's counts are of no use
			if String(k).begins_with("ad_") and k != key:
				main.meta.s.bought.erase(k)
		main.meta.s.bought[key] = int(main.meta.s.bought.get(key, 0)) + 1
		main.ui.screens.say(main.grant(give)))
