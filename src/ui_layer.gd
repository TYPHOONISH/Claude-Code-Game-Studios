extends Control
## HUD and touch controls, drawn in code. One finger per button (touches tracked by index),
## the mouse works as one more pointer for desktop tests. Buttons live in the 1280x720 screen.

var main: Node3D                 # the game; set by main.gd before this node enters the tree
var _down := {}                  # button name -> true while a pointer holds it
var _edges := {}                 # button name -> true until consume() reads it
var _pointers := {}              # pointer id -> button name ("" if none)
var _tap := false
var touch_seen := false
var _ox := 0.0                   # left offset that centres the 1280x720 screen on wider phones
var tap_sound := false          # set on any button press; main plays a click

const ITEM_SUB := {"pistol": "без патронов-лимита", "rifle": "быстрая очередь", "shotgun": "залп вблизи", "katana": "удар вблизи", "grenade": "взрыв по площади", "minigun": "шквал огня", "plasma": "пробивает врагов"}
const SLOT_W := 170.0
const SLOT_H := 76.0


## The buttons of the current screen. Circles have "c" and "r", rectangles have "rect".
const ZOMBIE_ICON := preload("res://assets/sprites/mutants/walker.png")

const HERO_HEAD := preload("res://assets/sprites/hero/head.png")
const TITLE_ART := preload("res://assets/ui/title.jpg")

func _layout() -> Dictionary:
	var L := {}
	if main == null:
		return L
	if main.mode == "title":
		# the menu picture has the buttons painted on it; these are invisible hit areas over them
		L["play"] = {"rect": Rect2(467, 329, 421, 107), "label": "", "col": Color.WHITE, "hidden": true}
		L["armory"] = {"rect": Rect2(478, 452, 406, 88), "label": "", "col": Color.WHITE, "hidden": true}
		L["mute"] = {"rect": Rect2(478, 559, 406, 92), "label": "", "col": Color.WHITE, "hidden": true}
		L["rogue"] = {"rect": Rect2(1010, 20, 250, 60), "label": "РОГАЛИК", "col": Color(0.7, 0.3, 1.0)}
		return L
	if main.mode == "armory":
		L["tab0"] = {"rect": Rect2(310, 112, 320, 60), "label": "ОРУЖИЕ", "col": Color(1.0, 0.82, 0.23), "tab": 0}
		L["tab1"] = {"rect": Rect2(650, 112, 320, 60), "label": "СКИНЫ", "col": Color(1.0, 0.82, 0.23), "tab": 1}
		var ids: Array = main.ARMORY_TABS[main.armory_tab]
		for k in range(ids.size()):
			L["up_" + ids[k]] = {"rect": Rect2(30 + (k % 5) * 244, 184 + (k / 5) * 206, 232, 196), "label": "", "col": Color(1.0, 0.82, 0.23)}
		L["back"] = {"rect": Rect2(40, 610, 220, 80), "label": "НАЗАД", "col": Color(0.55, 0.55, 0.65)}
		return L
	if main.mode == "missions":
		var first: int = main.mission_page * main.MISSIONS_PER_PAGE
		for k in range(main.MISSIONS_PER_PAGE):
			var i := first + k
			if i < main.tuning.missions.size():
				L["mission_%d" % i] = {"rect": Rect2(34 + k * 303, 170, 290, 340), "label": "", "col": Color(0.88, 0.14, 0.18)}
		L["back"] = {"rect": Rect2(40, 590, 260, 90), "label": "НАЗАД", "col": Color(0.55, 0.55, 0.65)}
		L["mprev"] = {"rect": Rect2(470, 600, 90, 70), "label": "<", "col": Color(0.55, 0.55, 0.65)}
		L["mnext"] = {"rect": Rect2(720, 600, 90, 70), "label": ">", "col": Color(0.55, 0.55, 0.65)}
		L["mstart"] = {"rect": Rect2(940, 590, 300, 90), "label": "НАЧАТЬ", "col": Color(1.0, 0.72, 0.1)}
		return L
	if main.mode == "perk":
		for i in range(main.perk_choices.size()):
			L["perk_%d" % i] = {"rect": Rect2(110 + i * 370, 230, 340, 260), "label": "", "col": Color(0.7, 0.3, 1.0)}
		return L
	if main.mode == "over" or main.mode == "win":
		L["retry"] = {"rect": Rect2(300, 580, 310, 90), "label": "ЕЩЁ РАЗ", "col": Color(0.88, 0.14, 0.18)}
		L["menu"] = {"rect": Rect2(670, 580, 310, 90), "label": "МЕНЮ" if main.rogue else "МИССИИ", "col": Color(0.55, 0.55, 0.65)}
		return L
	if main.mode == "loadout":
		L["back"] = {"rect": Rect2(40, 600, 220, 80), "label": "НАЗАД", "col": Color(0.55, 0.55, 0.65)}
		var i := 0
		for id in main.ITEM_NAMES:
			var rx: float = 168.0 + i * 236.0 if i < 4 else 286.0 + (i - 4) * 236.0
			var ry := 195.0 if i < 4 else 365.0
			L["pick_" + id] = {"rect": Rect2(rx, ry, 220, 150), "label": main.ITEM_NAMES[id], "col": Color(0.55, 0.55, 0.65), "item": id}
			i += 1
		L["go"] = {"rect": Rect2(440, 540, 400, 90), "label": "В БОЙ", "col": Color(0.88, 0.14, 0.18)}
		return L
	if main.mode == "howto":
		L["ok"] = {"rect": Rect2(440, 590, 400, 90), "label": "ПОНЯТНО", "col": Color(0.88, 0.14, 0.18)}
		return L
	if main.mode == "pause":
		L["resume"] = {"rect": Rect2(440, 250, 400, 90), "label": "ПРОДОЛЖИТЬ", "col": Color(0.88, 0.14, 0.18)}
		L["mute"] = {"rect": Rect2(440, 360, 400, 80), "label": "Звук: выкл" if main.muted else "Звук: вкл", "col": Color(1.0, 0.82, 0.23)}
		L["quit"] = {"rect": Rect2(440, 460, 400, 80), "label": "В МЕНЮ (без награды)", "col": Color(0.55, 0.55, 0.65)}
		return L
	if main.mode != "play":
		return L
	L["pause"] = {"rect": Rect2(360, 14, 70, 56), "label": "II", "col": Color(0.55, 0.55, 0.65)}
	L["left"] = {"c": Vector2(105 - _ox * 0.85, 585), "r": 72, "label": "<", "col": Color(0.55, 0.55, 0.65)}
	L["right"] = {"c": Vector2(275 - _ox * 0.85, 585), "r": 72, "label": ">", "col": Color(0.55, 0.55, 0.65)}
	L["dash"] = {"c": Vector2(990 + _ox * 0.85, 480), "r": 52, "label": "РЫВОК", "col": Color(0.18, 0.88, 0.91)}
	var has_gun := false
	for it in main.loadout:
		if it in main.HELD:
			has_gun = true
	if has_gun:
		L["fire"] = {"c": Vector2(1150 + _ox * 0.85, 570), "r": 90, "label": "ОГОНЬ", "col": Color(0.88, 0.14, 0.18), "hold": true}
	var n: int = main.loadout.size()
	var total := n * SLOT_W + (n - 1) * 10.0
	for i in range(n):
		var it: String = main.loadout[i]
		L["slot%d" % i] = {"rect": Rect2(640.0 - total * 0.5 + i * (SLOT_W + 10.0), 636, SLOT_W, SLOT_H), "label": main.ITEM_NAMES[it],
			"col": Color(1.0, 0.82, 0.23), "item": it}
	return L


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func held(name: String) -> bool:
	return _down.get(name, false)


## True once after a press of an edge button (dash) or an anywhere-tap on the end screens.
func consume(name: String) -> bool:
	if name == "tap":
		var t := _tap
		_tap = false
		return t
	var v: bool = _edges.get(name, false)
	_edges[name] = false
	return v


func _button_at(p: Vector2) -> String:
	var L := _layout()
	for n in L:
		var b: Dictionary = L[n]
		if b.has("rect"):
			if (b.rect as Rect2).has_point(p):
				return n
		elif p.distance_to(b.c) <= b.r:
			return n
	return ""


func _press(id: int, p: Vector2) -> void:
	var b := _button_at(p - Vector2(_ox, 0.0))
	_pointers[id] = b
	if b != "":
		tap_sound = true
		_down[b] = true
		_edges[b] = true
	else:
		_tap = true


func _release(id: int) -> void:
	var b: String = _pointers.get(id, "")
	_pointers.erase(id)
	if b != "":
		var still := false
		for k in _pointers:
			if _pointers[k] == b:
				still = true
		_down[b] = still


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		touch_seen = true
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		var b := _button_at(event.position - Vector2(_ox, 0.0))
		var old: String = _pointers.get(event.index, "")
		if b != old:                               # a finger sliding from one button to another
			_release(event.index)
			_press(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(-1, event.position)
		else:
			_release(-1)


func _process(_dt: float) -> void:
	queue_redraw()


func _text(s: String, pos: Vector2, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, _unused := -1.0) -> void:
	# centered and right-aligned text: pos.x is the middle (or the right edge); draw in a wide box around it
	var f := ThemeDB.fallback_font
	var x := pos.x
	var w := -1.0
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x = pos.x - 1000.0
		w = 2000.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x = pos.x - 2000.0
		w = 2000.0
	var p := Vector2(x, pos.y)
	draw_string_outline(f, p, s, align, w, size, maxi(4, size / 5), Color(0.04, 0.02, 0.03))
	draw_string(f, p, s, align, w, size, col)


func _draw() -> void:
	if main == null:
		return
	_ox = maxf(0.0, (get_viewport_rect().size.x - 1280.0) * 0.5)
	draw_set_transform(Vector2(_ox, 0.0), 0.0, Vector2.ONE)
	if main.mode == "title":
		_draw_title()
		return
	if main.mode == "missions":
		_draw_missions()
		return
	if main.mode == "howto":
		_draw_howto()
		return
	if main.mode == "armory":
		_draw_armory()
		return
	# health bar: round hero portrait + slanted bar (arcade HUD layout)
	var frac := clampf(main.hp / main.hp_max, 0.0, 1.0)
	var x0 := 84.0
	var w := 260.0
	var slant := 22.0
	draw_colored_polygon(PackedVector2Array([Vector2(x0, 20), Vector2(x0 + w + slant, 20), Vector2(x0 + w, 52), Vector2(x0, 52)]), Color(0, 0, 0, 0.6))
	if frac > 0.0:
		var fw := w * frac
		draw_colored_polygon(PackedVector2Array([Vector2(x0, 22), Vector2(x0 + fw + slant * 0.9, 22), Vector2(x0 + fw, 50), Vector2(x0, 50)]), Color(0.88, 0.14, 0.18))
	draw_polyline(PackedVector2Array([Vector2(x0, 20), Vector2(x0 + w + slant, 20), Vector2(x0 + w, 52), Vector2(x0, 52), Vector2(x0, 20)]), Color(0.96, 0.9, 0.92), 3.0)
	draw_circle(Vector2(50, 50), 38, Color(0.55, 0.08, 0.2))
	if HERO_HEAD != null:
		draw_texture_rect(HERO_HEAD, Rect2(18, 14, 64, 64), false)
	draw_arc(Vector2(50, 50), 38, 0.0, TAU, 40, Color(0.96, 0.9, 0.92), 4.0)
	_text("HP %d" % ceili(maxf(main.hp, 0.0)), Vector2(x0 + 14, 44), 20, Color.WHITE)
	draw_circle(Vector2(36, 104), 11, Color(1.0, 0.82, 0.23))
	draw_arc(Vector2(36, 104), 11, 0.0, TAU, 20, Color(0.7, 0.5, 0.1), 3.0)
	_text("%d" % main.coins, Vector2(56, 112), 26, Color(1.0, 0.82, 0.23))
	var zh: Texture2D = ZOMBIE_ICON
	if zh != null:
		draw_texture_rect_region(zh, Rect2(18, 122, 44, 44), Rect2(10, 0, 250, 250))
	_gem(Vector2(112, 190), 12)
	_text("%d" % main.gems, Vector2(132, 198), 24, Color(0.45, 0.8, 1.0))
	var kl := "%d/%d" % [main.kills, main.goal_target] if main.goal == "kills" and not main.rogue else "%d" % main.kills
	_text(kl, Vector2(66, 156), 26, Color.WHITE)
	_draw_weapon_slot()
	var secs := int(main.play_time)
	_text("%d:%02d" % [secs / 60, secs % 60], Vector2(640, 44), 32, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var wlabel := ""
	if main.rogue:
		wlabel = "Волна %d (рекорд %d)" % [main.wave, main.rogue_best]
	elif main.goal == "survive":
		wlabel = "Продержись: ещё %d с" % maxi(0, int(ceil(main.goal_target - main.play_time)))
	elif main.goal == "kills":
		wlabel = "Убито %d/%d" % [main.kills, main.goal_target]
	else:
		wlabel = "Волна %d/%d" % [maxi(1, mini(main.wave, main.cur_waves.size())), main.cur_waves.size()]
	_text(wlabel, Vector2(640, 76), 22, Color(1.0, 0.6, 0.69), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	if main.combo > 1:
		_text("%d" % main.combo, Vector2(24, 232), 54, Color(0.95, 0.12, 0.16))
		_text("КОМБО", Vector2(24, 262), 30, Color(0.95, 0.12, 0.16))
		draw_rect(Rect2(24, 270, 120.0 * clampf(main.combo_t / main.tuning.combo_window, 0.0, 1.0), 6), Color(0.95, 0.12, 0.16))
	for e in main.enemies:
		if e.kind == "boss":
			draw_rect(Rect2(340, 100, 600, 18), Color(0, 0, 0, 0.65))
			draw_rect(Rect2(340, 100, 600.0 * clampf(e.hp / e.hpmax, 0.0, 1.0), 18), Color(0.75, 0.1, 0.55))
			draw_rect(Rect2(340, 100, 600, 18), Color(0.04, 0.02, 0.03), false, 3.0)
			_text("ПРАРОДИТЕЛЬ", Vector2(640, 138), 22, Color(1.0, 0.6, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	# banners
	if main.mode == "play" and main.phase == "banner":
		var boss_next: bool
		if main.endless():
			boss_next = (main.wave + 1) % int(main.tuning.rogue.boss_every) == 0
		else:
			boss_next = main.wave + 1 == main.cur_waves.size() and main.cur_waves[main.cur_waves.size() - 1].has("boss")
		_text("БОСС" if boss_next else "ВОЛНА %d" % (main.wave + 1), Vector2(640, 250), 76, Color(1.0, 0.29, 0.42), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		if main.wave == 0:
			_text("Держи комбо. Не теряй здоровье.", Vector2(640, 320), 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	elif main.mode == "play" and main.phase == "gap":
		_text("Волна отбита!", Vector2(640, 250), 56, Color(0.42, 1.0, 0.6), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	elif main.mode == "over" or main.mode == "win":
		_draw_results()
	if main.mode == "perk":
		_draw_perks()
		return
	if main.mode == "pause":
		draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.04, 0.0, 0.06, 0.75))
		_text("ПАУЗА", Vector2(640, 190), 70, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	# buttons
	var L := _layout()
	for n in L:
		var b: Dictionary = L[n]
		var on: bool = _down.get(n, false)
		if b.has("rect"):
			_draw_rect_button(n, b, on)
			continue
		draw_circle(b.c, b.r, Color(0.04, 0.02, 0.05, 0.5))
		draw_circle(b.c, b.r, Color(b.col.r, b.col.g, b.col.b, 0.85 if on else 0.2))
		draw_arc(b.c, b.r, 0.0, TAU, 48, b.col, 5.0)
		_text(b.label, b.c + Vector2(0, 10), int(b.r * 0.42), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	if main.mode == "loadout":
		draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.08, 0.0, 0.04, 0.82), true)
		_text("СНАРЯЖЕНИЕ", Vector2(640, 110), 64, Color(1.0, 0.29, 0.42), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text("Выбери до %d предметов (%d/%d)" % [main.tuning.loadout_max, main.loadout.size(), main.tuning.loadout_max], Vector2(640, 170), 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		for n in L:
			var b: Dictionary = L[n]
			_draw_rect_button(n, b, _down.get(n, false))
		return
	if not touch_seen and main.mode == "play":
		_text("A/D: ход · J/Пробел: огонь · K: рывок · 1-3: слоты", Vector2(640, 104), 16, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_CENTER, 0.0)


func _draw_rect_button(n: String, b: Dictionary, on: bool) -> void:
	var r: Rect2 = b.rect
	var chosen := false
	var sub := ""
	var item: String = b.get("item", "")
	if item != "":
		if main.mode == "loadout":
			chosen = main.loadout.has(item)
			sub = ITEM_SUB[item] if main.is_owned(item) else "закрыто (оружейная)"
		else:
			chosen = main.sel == item
			if item in main.GUNS:
				var a: int = main.ammo.get(item, -1)
				sub = "∞" if a < 0 else str(a)
			elif item == "grenade":
				sub = "x%d" % main.grenades
			elif item == "katana":
				sub = "ближний бой"
	var base: Color = b.col
	draw_rect(r, Color(0.04, 0.02, 0.05, 0.62), true)          # dark backing so labels read over the picture
	var fill := Color(base.r, base.g, base.b, 0.55 if (on or chosen) else 0.18)
	if n in ["go", "play", "retry", "ok", "resume", "mstart"]:
		fill = Color(base.r, base.g, base.b, 0.9 if main.loadout.size() > 0 else 0.25)
	draw_rect(r, fill, true)
	draw_rect(r, base if (chosen or n in ["go", "play", "retry", "ok", "resume", "mstart"]) else Color(base.r, base.g, base.b, 0.5), false, 5.0 if chosen else 3.0)
	var big := 34 if main.mode != "play" else 24
	var mid := r.position.x + r.size.x * 0.5
	if sub == "":
		_text(b.label, Vector2(mid, r.position.y + r.size.y * 0.5 + 12), big, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	else:
		_text(b.label, Vector2(mid, r.position.y + r.size.y * 0.45), big if main.mode == "loadout" else 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text(sub, Vector2(mid, r.position.y + r.size.y * (0.7 if main.mode == "loadout" else 0.82)), 18, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	if chosen and main.mode == "loadout":
		_text("ВЗЯТО", Vector2(mid, r.position.y + r.size.y - 12), 20, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)


## A five-point star as a filled polygon (the fallback font has no star glyph).
func _star(c: Vector2, r: float, on: bool) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var a := -PI * 0.5 + i * PI / 5.0
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, Color(1.0, 0.82, 0.23) if on else Color(0.2, 0.18, 0.22, 0.9))
	pts.append(pts[0])
	draw_polyline(pts, Color(0.04, 0.02, 0.03), 3.0)


func _side_fill(col: Color) -> void:
	draw_rect(Rect2(-_ox - 2, 0, _ox + 2, 720), col)
	draw_rect(Rect2(1280, 0, _ox + 2, 720), col)


func _draw_title() -> void:
	_side_fill(Color(0.1, 0.05, 0.25))
	draw_texture_rect(TITLE_ART, Rect2(0, 0, 1280, 720), false)
	_top_bar(14.0, 350.0)
	_text("Звук: выкл" if main.muted else "Звук: вкл", Vector2(681, 690), 22, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var L := _layout()
	for n in L:
		if not L[n].get("hidden", false):
			_draw_rect_button(n, L[n], _down.get(n, false))


func _draw_missions() -> void:
	_side_fill(Color(0.1, 0.05, 0.22))
	var bgt: Texture2D = _bg_tex("res://assets/backgrounds/pumpkins.jpg")
	draw_texture_rect_region(bgt, Rect2(0, 0, 1280, 720), Rect2(0, 0, bgt.get_width(), bgt.get_width() * 9.0 / 16.0))
	draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.06, 0.0, 0.1, 0.45))
	draw_colored_polygon(PackedVector2Array([Vector2(380, 56), Vector2(900, 56), Vector2(920, 100), Vector2(900, 144), Vector2(380, 144), Vector2(360, 100)]), Color(0.55, 0.07, 0.2))
	draw_polyline(PackedVector2Array([Vector2(380, 56), Vector2(900, 56), Vector2(920, 100), Vector2(900, 144), Vector2(380, 144), Vector2(360, 100), Vector2(380, 56)]), Color(0.96, 0.9, 0.92), 3.0)
	_text("ВЫБОР МИССИИ", Vector2(640, 118), 52, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_top_bar(14.0)
	var pages: int = (main.tuning.missions.size() + main.MISSIONS_PER_PAGE - 1) / main.MISSIONS_PER_PAGE
	_text("%d / %d" % [main.mission_page + 1, pages], Vector2(640, 648), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var sm: Dictionary = main.tuning.missions[main.mission_sel]
	if main.mission_unlocked(main.mission_sel):
		_text(sm.brief, Vector2(640, 556), 24, Color(1, 1, 1, 0.95), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var L := _layout()
	for n in L:
		var b: Dictionary = L[n]
		if not n.begins_with("mission_"):
			if n == "mstart" and not main.mission_unlocked(main.mission_sel):
				continue
			_draw_rect_button(n, b, _down.get(n, false))
			continue
		var i := int(n.substr(8))
		var m: Dictionary = main.tuning.missions[i]
		var open: bool = main.mission_unlocked(i)
		var chosen: bool = main.mission_sel == i
		var r: Rect2 = b.rect
		draw_rect(r, Color(0.1, 0.07, 0.14))
		# the picture: a slice of this mission's own background
		var tex: Texture2D = _bg_tex(m.bg.file)
		var th := Rect2(r.position + Vector2(10, 82), Vector2(r.size.x - 20, r.size.y - 124))
		var sh: float = tex.get_height() * 0.92
		var sw: float = sh * th.size.x / th.size.y
		draw_texture_rect_region(tex, th, Rect2(tex.get_width() * 0.12, tex.get_height() * 0.04, sw, sh))
		if not open:
			draw_rect(th, Color(0.02, 0.0, 0.06, 0.55))
			_lock(th.get_center(), 34)
		else:
			var got: int = int(main.stars_best.get(m.id, 0))
			draw_rect(Rect2(th.position.x, th.end.y - 34, th.size.x, 34), Color(0, 0, 0, 0.5))
			for k in range(3):
				_star(Vector2(th.get_center().x - 44 + k * 44, th.end.y - 17), 13, k < got)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 78)), Color(0.18, 0.13, 0.2))
		_text("%d. %s" % [i + 1, m.name], Vector2(r.get_center().x, r.position.y + 48), 26, Color.WHITE if open else Color(1, 1, 1, 0.5), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text(m.sub, Vector2(r.get_center().x, r.end.y - 12), 17, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		draw_rect(r, Color(1.0, 0.78, 0.15) if chosen else Color(0.7, 0.68, 0.76), false, 6.0 if chosen else 3.0)


var _bg_cache := {}


func _bg_tex(path: String) -> Texture2D:
	if not _bg_cache.has(path):
		_bg_cache[path] = load(path)
	return _bg_cache[path]


## A padlock icon centred at c.
func _lock(c: Vector2, r: float) -> void:
	draw_arc(c + Vector2(0, -r * 0.15), r * 0.55, PI, TAU, 16, Color(0.85, 0.85, 0.9), 6.0)
	draw_rect(Rect2(c + Vector2(-r * 0.8, -r * 0.15), Vector2(r * 1.6, r * 1.2)), Color(0.85, 0.85, 0.9))
	draw_circle(c + Vector2(0, r * 0.4), r * 0.2, Color(0.2, 0.18, 0.25))


func _draw_results() -> void:
	if main.result.get("rogue", false):
		draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.05, 0.0, 0.06, 0.78))
		_text("ТЫ ПАЛ", Vector2(640, 150), 76, Color(1.0, 0.29, 0.29), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text("Дошёл до волны %d" % main.result.wave, Vector2(640, 250), 48, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text("Рекорд: волна %d" % main.rogue_best, Vector2(640, 310), 32, Color(0.8, 0.5, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text("Убито %d · лучшее комбо x%d" % [main.kills, main.best_combo], Vector2(640, 380), 28, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text("+%d монет" % main.result.gain, Vector2(640, 470), 36, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		if int(main.result.get("gems", 0)) > 0:
			_text("+%d кристаллов" % int(main.result.gems), Vector2(640, 520), 30, Color(0.45, 0.8, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_draw_xp_result(Vector2(640, 560))
		return
	var win: bool = main.result.get("win", false)
	draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.05, 0.0, 0.06, 0.72))
	_text("СЕКТОР ОЧИЩЕН" if win else "МИССИЯ ПРОВАЛЕНА", Vector2(640, 130), 70, Color(1.0, 0.82, 0.23) if win else Color(1.0, 0.29, 0.29), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	if win:
		_text("«%s»" % String(main.tuning.missions[main.cur_mission].get("win", "")), Vector2(640, 180), 26, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var rows := [["Победа", win], ["HP не ниже %d%%" % int(main.tuning.stars.hp_frac * 100), main.result.get("hp_ok", false)], ["Комбо x%d" % int(main.tuning.stars.combo), main.result.get("combo_ok", false)]]
	for k in range(3):
		_star(Vector2(430, 225 + k * 62), 24, rows[k][1])
		_text(rows[k][0], Vector2(480, 236 + k * 62), 32, Color.WHITE if rows[k][1] else Color(1, 1, 1, 0.45))
	_text("Убито %d · лучшее комбо x%d · %d:%02d" % [main.kills, main.best_combo, int(main.play_time) / 60, int(main.play_time) % 60], Vector2(640, 450), 26, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_text("+%d монет" % main.result.get("gain", 0) + ("" if win else " (за поражение — четверть)"), Vector2(640, 510), 34, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	if int(main.result.get("gems", 0)) > 0:
		_text("+%d кристаллов" % int(main.result.gems), Vector2(640, 540), 26, Color(0.45, 0.8, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_draw_xp_result(Vector2(640, 568))


func _draw_armory() -> void:
	draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.06, 0.0, 0.05, 0.88))
	_text("ОРУЖЕЙНАЯ", Vector2(640, 90), 56, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_text("Монеты: %d" % main.total_coins, Vector2(1250, 60), 28, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
	_gem(Vector2(1010, 50), 13)
	_text("%d" % main.total_gems, Vector2(1030, 60), 28, Color(0.45, 0.8, 1.0))
	var L := _layout()
	var mx: int = int(main.tuning.armory.max_level)
	for n in L:
		var b: Dictionary = L[n]
		if n.begins_with("tab"):
			var on_tab: bool = main.armory_tab == int(b.tab)
			draw_rect(b.rect, Color(0.04, 0.02, 0.05, 0.9))
			draw_rect(b.rect, b.col if on_tab else Color(b.col.r, b.col.g, b.col.b, 0.3), false, 4.0 if on_tab else 2.0)
			_text(b.label, Vector2(b.rect.position.x + b.rect.size.x * 0.5, b.rect.position.y + 40), 30, Color.WHITE if on_tab else Color(1, 1, 1, 0.5), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
			continue
		if not n.begins_with("up_"):
			_draw_rect_button(n, b, _down.get(n, false))
			continue
		var id: String = n.substr(3)
		var r: Rect2 = b.rect
		var mid := r.position.x + r.size.x * 0.5
		var is_skin: bool = main.tuning.skins.has(id)
		var have: bool = main.is_owned(id)
		var lv: int = main.upgrade_level(id)
		var nm := ""
		var sub := ""
		var act := ""
		var can := false
		if is_skin:
			var sd: Dictionary = main.tuning.skins[id]
			nm = sd.name
			sub = "Скин героя" if sd.item == "hero" else "Скин: " + main.ITEM_NAMES[sd.item].to_lower()
			if have:
				var worn: bool = main.skin.get(sd.item, "") == id
				act = "Снять" if worn else "Надеть"
				can = true
			else:
				if sd.has("gems"):
					act = "Купить: %d кр." % int(sd.gems)
					can = main.total_gems >= int(sd.gems)
				else:
					act = "Купить: %d" % int(sd.cost)
					can = main.total_coins >= int(sd.cost)
		elif not have:
			nm = main.ITEM_NAMES[id]
			sub = "Закрыто"
			var c: int = int(main.tuning[id].cost)
			act = "Купить: %d" % c
			can = main.total_coins >= c
		else:
			nm = "Броня" if id == "armor" else main.ITEM_NAMES[id]
			sub = "Здоровье +%d" % int(main.tuning.armory.hp_per_level * lv) if id == "armor" else "Урон +%d%%" % int(main.tuning.armory.dmg_per_level * lv * 100.0)
			can = lv < mx and main.total_coins >= main.upgrade_cost(id)
			act = ("Улучшить: %d" % main.upgrade_cost(id)) if lv < mx else "МАКС"
		draw_rect(r, Color(0.04, 0.02, 0.05, 0.9))
		draw_rect(r, Color(1.0, 0.82, 0.23, 0.9 if can else 0.25), false, 4.0 if can else 2.0)
		_text(nm, Vector2(mid, r.position.y + 48), 32, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text(sub, Vector2(mid, r.position.y + 84), 20, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		if have and not is_skin:
			for k in range(mx):
				draw_rect(Rect2(mid - mx * 18 + k * 36 + 4, r.position.y + 104, 28, 12), Color(1.0, 0.82, 0.23) if k < lv else Color(0.2, 0.18, 0.22))
		_text(act, Vector2(mid, r.position.y + 168), 24, Color(1.0, 0.82, 0.23) if can else Color(1, 1, 1, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 0.0)


func _draw_perks() -> void:
	draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.05, 0.0, 0.08, 0.8))
	_text("ВОЛНА %d ПРОЙДЕНА" % main.wave, Vector2(640, 110), 56, Color(0.8, 0.5, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_text("Выбери улучшение", Vector2(640, 170), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var L := _layout()
	for n in L:
		var r: Rect2 = L[n].rect
		var id: String = main.perk_choices[int(n.substr(5))]
		var info: Array = main.PERKS[id]
		draw_rect(r, Color(0.04, 0.02, 0.05, 0.92))
		draw_rect(r, Color(0.7, 0.3, 1.0, 0.95 if _down.get(n, false) else 0.6), false, 4.0)
		var mid := r.position.x + r.size.x * 0.5
		_text(info[0], Vector2(mid, r.position.y + 90), 44, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text(info[1], Vector2(mid, r.position.y + 160), 22, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		var have: int = int(main.perks.get(id, 0))
		if have > 0:
			_text("уже взято: %d" % have, Vector2(mid, r.position.y + 220), 20, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)


func _draw_howto() -> void:
	draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.05, 0.0, 0.06, 0.9))
	_text("КАК ИГРАТЬ", Vector2(640, 110), 64, Color(1.0, 0.29, 0.42), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var lines := [
		["< >", "Бегай влево и вправо. Вверх и вниз нельзя."],
		["ОГОНЬ", "Герой сам целится. Держи кнопку: стреляет или бьёт катаной."],
		["Слоты", "Нижние кнопки: смена оружия. Граната бросается сразу."],
		["РЫВОК", "Короткая неуязвимость. Спасает от ударов и плевков."],
		["Звёзды", "Победа, HP не ниже 40% и комбо x8. Монеты идут в оружейную."],
	]
	for k in range(lines.size()):
		_text(lines[k][0], Vector2(300, 215 + k * 68), 32, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
		_text(lines[k][1], Vector2(330, 215 + k * 68), 26, Color.WHITE)
	var L := _layout()
	for n in L:
		_draw_rect_button(n, L[n], _down.get(n, false))


var _icon_cache := {}


## Texture for a loadout item's HUD icon, honouring skins; null for items without art.
func _item_icon(item: String) -> Texture2D:
	var art: String = main.art_for(item)
	for p in ["res://assets/sprites/weapons/%s.png" % art, "res://assets/sprites/hero/w_%s.png" % art, "res://assets/sprites/hero/w_%s.png" % item]:
		if ResourceLoader.exists(p):
			if not _icon_cache.has(p):           # a texture drawn from a local would be freed before the frame
				_icon_cache[p] = load(p)
			return _icon_cache[p]
	return null


## Top-right slot: the held weapon's picture and its ammo, framed in gold.
func _draw_weapon_slot() -> void:
	var r := Rect2(1130, 14, 130, 96)
	draw_rect(r, Color(0.05, 0.03, 0.06, 0.6))
	draw_rect(r, Color(1.0, 0.72, 0.1), false, 4.0)
	var tex := _item_icon(main.sel)
	if tex != null:
		var sz := tex.get_size()
		var k := minf(112.0 / sz.y, 64.0 / sz.x)
		draw_set_transform(r.get_center() + Vector2(_ox, -6), -PI / 2.0, Vector2(k, k))
		draw_texture(tex, -sz / 2.0)
		draw_set_transform(Vector2(_ox, 0.0), 0.0, Vector2.ONE)
	var a: int = main.ammo.get(main.sel, -1)
	_text("∞" if a < 0 else "%d" % a, Vector2(1252, 104), 22, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)


## A blue crystal icon (a faceted diamond) centred at c.
func _gem(c: Vector2, r: float) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.8, -r * 0.2), c + Vector2(0, r), c + Vector2(-r * 0.8, -r * 0.2)])
	draw_colored_polygon(pts, Color(0.25, 0.65, 1.0))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.8, -r * 0.2), c + Vector2(0, -r * 0.1), c + Vector2(-r * 0.8, -r * 0.2)]), Color(0.6, 0.88, 1.0))
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.04, 0.1, 0.25), 2.0)


## Level badge, XP bar, coins and crystals along the top (as in the map mock-up).
func _top_bar(y: float, money_x := 980.0) -> void:
	var li: Dictionary = main.level_info(main.total_xp)
	var c := Vector2(48, y + 24)
	draw_circle(c, 26, Color(0.95, 0.7, 0.1))
	draw_circle(c, 21, Color(0.12, 0.08, 0.16))
	_text("%d" % li.level, c + Vector2(0, 11), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var bar := Rect2(82, y + 14, 230, 20)
	draw_rect(bar, Color(0, 0, 0, 0.65))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(li.into) / float(li.need), bar.size.y)), Color(0.95, 0.7, 0.1))
	draw_rect(bar, Color(0.96, 0.9, 0.92), false, 2.0)
	_text("%d / %d XP" % [li.into, li.need], Vector2(197, y + 31), 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	draw_circle(Vector2(money_x, y + 24), 14, Color(1.0, 0.82, 0.23))
	_text("%d" % main.total_coins, Vector2(money_x + 22, y + 34), 26, Color(1.0, 0.82, 0.23))
	_gem(Vector2(money_x + 150, y + 24), 14)
	_text("%d" % main.total_gems, Vector2(money_x + 172, y + 34), 26, Color(0.45, 0.8, 1.0))


## "+XP" and a level-up line on a results screen, centred on c.
func _draw_xp_result(c: Vector2) -> void:
	var xp: int = int(main.result.get("xp", 0))
	if xp <= 0:
		return
	var ups: int = int(main.result.get("level_up", 0))
	var t := "+%d XP" % xp
	if ups > 0:
		t += "  ·  УРОВЕНЬ %d!  +%d кр." % [main.level_info(main.total_xp).level, ups * int(main.tuning.xp.level_gems)]
	_text(t, c, 26, Color(1.0, 0.8, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
