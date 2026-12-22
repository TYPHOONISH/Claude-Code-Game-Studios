extends Control
## HUD and touch controls, drawn in code. One finger per button (touches tracked by index),
## the mouse works as one more pointer for desktop tests. Buttons live in the 1280x720 screen.

const Living := preload("res://src/living_picture.gd")

var main: Node3D                 # the game; set by main.gd before this node enters the tree
var _down := {}                  # button name -> true while a pointer holds it
var _edges := {}                 # button name -> true until consume() reads it
var _pointers := {}              # pointer id -> button name ("" if none)
var _tap := false
var touch_seen := false
var _ox := 0.0                   # left offset that centres the 1280x720 screen on wider phones
var _t := 0.0                    # running clock for everything that breathes
var _scr := ""                   # screen shown now and how long it has been up
var _scr_t := 0.0
var _press_k := {}               # button name -> 0 free .. 1 pushed in
var _lag_hp := 1.0               # the pale part of the health bar that follows behind
var _was_hp := 1.0
var _hurt := 0.0
var _combo_pop := 0.0
var _was_combo := 0
var _coin_pop := 0.0
var _was_coins := 0
var _bang := 0.0                 # the ammo counter jumps with every shot
var _was_clip := 0
var tap_sound := false          # set on any button press; main plays a click

const ITEM_SUB := {"pistol": "без патронов-лимита", "rifle": "быстрая очередь", "shotgun": "залп вблизи", "katana": "удар вблизи", "grenade": "взрыв по площади", "minigun": "шквал огня", "plasma": "пробивает врагов"}
const SLOT_W := 170.0
const SLOT_H := 76.0


## The buttons of the current screen. Circles have "c" and "r", rectangles have "rect".
const ICONS := "res://assets/sprites/icons/"
const FACES := "res://assets/ui/avatars/"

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
		L["mprev"] = {"rect": Rect2(470, 600, 90, 70), "label": "", "arrow": -1.0, "col": Color(0.55, 0.55, 0.65)}
		L["mnext"] = {"rect": Rect2(720, 600, 90, 70), "label": "", "arrow": 1.0, "col": Color(0.55, 0.55, 0.65)}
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
		L["mute"] = {"rect": Rect2(440, 360, 400, 80), "label": main.sound_label(), "col": Color(1.0, 0.82, 0.23)}
		L["quit"] = {"rect": Rect2(440, 460, 400, 80), "label": "В МЕНЮ (без награды)", "col": Color(0.55, 0.55, 0.65)}
		return L
	if main.mode != "play":
		return L
	L["pause"] = {"rect": Rect2(360, 14, 70, 56), "label": "", "icon": "pause", "col": Color(0.55, 0.55, 0.65)}
	L["left"] = {"c": Vector2(105 - _ox * 0.85, 585), "r": 72, "label": "", "arrow": -1.0, "col": Color(0.55, 0.55, 0.65)}
	L["right"] = {"c": Vector2(275 - _ox * 0.85, 585), "r": 72, "label": "", "arrow": 1.0, "col": Color(0.55, 0.55, 0.65)}
	L["dash"] = {"c": Vector2(990 + _ox * 0.85, 480), "r": 52, "label": "РЫВОК", "icon": "dash", "col": Color(0.18, 0.88, 0.91)}
	var has_gun := false
	for it in main.loadout:
		if it in main.HELD:
			has_gun = true
	if has_gun:
		L["fire"] = {"c": Vector2(1150 + _ox * 0.85, 570), "r": 90, "label": "ОГОНЬ", "icon": "rate", "col": Color(0.88, 0.14, 0.18), "hold": true}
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


func _process(dt: float) -> void:
	queue_redraw()
	if main == null:
		return
	_t += dt
	_scr_t += dt
	if main.mode != _scr:
		_scr = main.mode
		_scr_t = 0.0
	for n in _down:
		_press_k[n] = move_toward(float(_press_k.get(n, 0.0)), 1.0 if _down[n] else 0.0, dt * (16.0 if _down[n] else 7.0))
	var f := clampf(main.hp / main.hp_max, 0.0, 1.0)
	if f < _was_hp - 0.001:
		_hurt = 1.0
	_was_hp = f
	_lag_hp = f if f > _lag_hp else move_toward(_lag_hp, f, dt * 0.35)
	_hurt = maxf(0.0, _hurt - dt * 2.6)
	if main.combo > _was_combo:
		_combo_pop = 1.0
	_was_combo = main.combo
	_combo_pop = maxf(0.0, _combo_pop - dt * 5.0)
	if main.coins > _was_coins:
		_coin_pop = 1.0
	_was_coins = main.coins
	_coin_pop = maxf(0.0, _coin_pop - dt * 4.0)
	var c: int = main.clip.get(main.sel, 0)
	if c < _was_clip:
		_bang = 1.0
	_was_clip = c
	_bang = maxf(0.0, _bang - dt * 9.0)


## Everything drawn next is scaled by `k` (and turned by `rot`) around c; _pop() ends it.
func _push(c: Vector2, k: float, rot := 0.0) -> void:
	k = maxf(k, 0.001)
	draw_set_transform_matrix(Transform2D(0.0, Vector2(_ox, 0.0) + c) * Transform2D(rot, Vector2(k, k), 0.0, Vector2.ZERO) * Transform2D(0.0, -c))


func _pop() -> void:
	draw_set_transform(Vector2(_ox, 0.0), 0.0, Vector2.ONE)


## 0 -> 1 with a small overshoot, starting `after` seconds into the current screen.
func _enter(after := 0.0, time := 0.32) -> float:
	var x := clampf((_scr_t - after) / time, 0.0, 1.0) - 1.0
	return 1.0 + 2.7 * x * x * x + 1.7 * x * x


## Size of a button now: pushed in under the finger, the main ones breathe.
func _btn_scale(n: String) -> float:
	var k := 1.0 - 0.08 * float(_press_k.get(n, 0.0))
	if n in ["go", "retry", "ok", "resume", "mstart"]:
		k *= 1.0 + 0.022 * sin(_t * 3.6)
	return k


## A slanted glint that runs over a rectangle every few seconds.
func _glint(r: Rect2, after := 0.0, every := 3.2) -> void:
	var x := fmod(_t + after, every) / 0.6
	if x > 1.0:
		return
	var w := 34.0
	var sl := r.size.y * 0.45
	var at := r.position.x + x * (r.size.x - w - sl)
	draw_colored_polygon(PackedVector2Array([Vector2(at + sl, r.position.y), Vector2(at + sl + w, r.position.y), Vector2(at + w, r.end.y), Vector2(at, r.end.y)]), Color(1, 1, 1, 0.34 * sin(x * PI)))


## Item picture fitted into a box, muzzle to the right, rocking a little.
func _pic(id: String, c: Vector2, box: Vector2, col := Color.WHITE, seed_t := 0.0) -> void:
	var tex: Texture2D = null
	var turned := true
	if id == "grenade":
		tex = _bg_tex("res://assets/sprites/props/grenade.png")
		turned = false
	elif id == "armor":
		_shield(c, box.y * 0.5)
		return
	elif main.tuning.skins.has(id) and main.tuning.skins[id].item == "hero":
		_face(id, c, box.y * 0.5)
		return
	else:
		tex = _item_icon(id)
	if tex == null:
		return
	var sz := tex.get_size()
	var fit := Vector2(sz.y, sz.x) if turned else sz
	var k := minf(box.x / fit.x, box.y / fit.y)
	var sway := 0.05 * sin(_t * 1.7 + seed_t)
	draw_set_transform_matrix(Transform2D(0.0, Vector2(_ox, 0.0) + c + Vector2(0, 2.5 * sin(_t * 2.1 + seed_t))) * Transform2D((-PI / 2.0 if turned else 0.0) + sway, Vector2(k, k), 0.0, Vector2.ZERO))
	draw_texture(tex, -sz * 0.5, col)
	_pop()


## A round portrait in a light ring.
func _face(who: String, c: Vector2, r: float, tint := Color.WHITE) -> void:
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in range(40):
		var v := Vector2.from_angle(i * TAU / 40.0)
		pts.append(c + v * r)
		uvs.append(Vector2(0.5, 0.5) + v * 0.5)
	draw_colored_polygon(pts, tint, uvs, _bg_tex(FACES + who + ".png"))
	draw_arc(c, r, 0.0, TAU, 40, Color(0.04, 0.02, 0.03), 7.0)
	draw_arc(c, r, 0.0, TAU, 40, Color(0.96, 0.9, 0.92), 3.5)


## An icon from the generated set, `r` = half its height.
func _icon(id: String, c: Vector2, r: float, col := Color.WHITE) -> void:
	draw_texture_rect(_bg_tex(ICONS + id + ".png"), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


func _arrow(c: Vector2, r: float, side: float) -> void:
	draw_texture_rect(_bg_tex(ICONS + "play.png"), Rect2(c - Vector2(r, r), Vector2(r * 2.0 * side, r * 2.0)), false)


func _shield(c: Vector2, r: float) -> void:
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.85, -r * 0.6), c + Vector2(r * 0.7, r * 0.35), c + Vector2(0, r), c + Vector2(-r * 0.7, r * 0.35), c + Vector2(-r * 0.85, -r * 0.6)])
	draw_colored_polygon(pts, Color(0.75, 0.12, 0.2))
	draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[2], pts[3]]), Color(0.92, 0.24, 0.28))
	pts.append(pts[0])
	draw_polyline(pts, Color(0.96, 0.9, 0.92), 4.0)


func _spinning_coin(c: Vector2, r: float) -> void:
	var t: Texture2D = _bg_tex("res://assets/sprites/props/coin.png")
	var w := absf(cos(_t * 2.4)) * r + 1.5
	draw_texture_rect(t, Rect2(c - Vector2(w, r), Vector2(w * 2.0, r * 2.0)), false)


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
	_draw_screen()
	_pop()
	if _scr_t < 0.22 and main.mode != "pause" and main.mode != "perk":
		draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.03, 0.0, 0.05, 1.0 - _scr_t / 0.22))


func _draw_screen() -> void:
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
	if _lag_hp > frac:
		var lw := w * _lag_hp
		draw_colored_polygon(PackedVector2Array([Vector2(x0, 22), Vector2(x0 + lw + slant * 0.9, 22), Vector2(x0 + lw, 50), Vector2(x0, 50)]), Color(1.0, 0.86, 0.7, 0.9))
	if frac > 0.0:
		var fw := w * frac
		draw_colored_polygon(PackedVector2Array([Vector2(x0, 22), Vector2(x0 + fw + slant * 0.9, 22), Vector2(x0 + fw, 50), Vector2(x0, 50)]), Color(0.88, 0.14, 0.18).lerp(Color(1.0, 0.55, 0.5), 0.5 + 0.5 * sin(_t * 9.0) if frac < 0.35 else 0.0))
		if fw > 60.0:
			_glint(Rect2(x0, 22, fw, 28), 0.0, 4.5)
	draw_polyline(PackedVector2Array([Vector2(x0, 20), Vector2(x0 + w + slant, 20), Vector2(x0 + w, 52), Vector2(x0, 52), Vector2(x0, 20)]), Color(0.96, 0.9, 0.92), 3.0)
	var jig := Vector2(sin(_t * 70.0), cos(_t * 57.0)) * 5.0 * _hurt
	var worn: String = main.skin.get("hero", "")
	_face(worn if worn != "" else "hero", Vector2(50, 50) + jig, 39.0, Color.WHITE.lerp(Color(1.0, 0.35, 0.35), _hurt))
	_text("HP %d" % ceili(maxf(main.hp, 0.0)), Vector2(x0 + 14, 44), 20, Color.WHITE)
	_spinning_coin(Vector2(36, 104), 15.0)
	_push(Vector2(60, 104), 1.0 + 0.35 * _coin_pop)
	_text("%d" % main.coins, Vector2(56, 112), 26, Color(1.0, 0.82, 0.23))
	_pop()
	_icon("skull", Vector2(37, 147), 18)
	_gem(Vector2(35, 190), 12)
	_text("%d" % main.gems, Vector2(56, 198), 24, Color(0.45, 0.8, 1.0))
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
		var heat := clampf(main.combo / 20.0, 0.0, 1.0)
		var cc := Color(0.95, 0.12, 0.16).lerp(Color(1.0, 0.75, 0.15), heat)
		_push(Vector2(50, 232), 1.0 + 0.55 * _combo_pop + 0.04 * sin(_t * 8.0), -0.06 - 0.1 * _combo_pop)
		_text("%d" % main.combo, Vector2(24, 232), 54, cc)
		_text("КОМБО", Vector2(24, 262), 30, cc)
		_pop()
		draw_rect(Rect2(24, 270, 120.0 * clampf(main.combo_t / main.tuning.combo_window, 0.0, 1.0), 6), cc)
	for e in main.enemies:
		if e.kind == "boss":
			draw_rect(Rect2(340, 100, 600, 18), Color(0, 0, 0, 0.65))
			draw_rect(Rect2(340, 100, 600.0 * clampf(e.hp / e.hpmax, 0.0, 1.0), 18), Color(0.75, 0.1, 0.55))
			draw_rect(Rect2(340, 100, 600, 18), Color(0.04, 0.02, 0.03), false, 3.0)
			_face("boss", Vector2(330, 112), 32.0)
			_text("ПРАРОДИТЕЛЬ", Vector2(640, 117), 18, Color(1.0, 0.6, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	# banners
	if main.mode == "play" and main.phase == "banner":
		var boss_next: bool
		if main.endless():
			boss_next = (main.wave + 1) % int(main.tuning.rogue.boss_every) == 0
		else:
			boss_next = main.wave + 1 == main.cur_waves.size() and main.cur_waves[main.cur_waves.size() - 1].has("boss")
		_banner("БОСС" if boss_next else "ВОЛНА %d" % (main.wave + 1), Color(1.0, 0.29, 0.42), 76, 2.2 - main.phase_t, main.phase_t)
		if main.wave == 0:
			_text("Держи комбо. Не теряй здоровье.", Vector2(640, 320), 28, Color(1, 1, 1, clampf((1.9 - main.phase_t) * 3.0, 0.0, 1.0) * clampf(main.phase_t * 4.0, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	elif main.mode == "play" and main.phase == "gap":
		_banner("Волна отбита!", Color(0.42, 1.0, 0.6), 56, 2.4 - main.phase_t, main.phase_t)
	elif main.mode == "over" or main.mode == "win":
		_draw_results()
	if main.mode == "play":
		_draw_danger(frac)
	if main.mode == "perk":
		_draw_perks()
		return
	if main.mode == "pause":
		draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.04, 0.0, 0.06, 0.75))
		_text("ПАУЗА", Vector2(640, 190), 70, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	# buttons
	var L := _layout()
	for n in L:
		if main.mode == "loadout":
			break
		var b: Dictionary = L[n]
		var on: bool = _down.get(n, false)
		if b.has("rect"):
			_draw_rect_button(n, b, on)
			continue
		_push(b.c, _btn_scale(n))
		Living.spot(self, b.c, b.r, Color(0.04, 0.02, 0.05, 0.5))
		Living.spot(self, b.c, b.r, Color(b.col.r, b.col.g, b.col.b, 0.85 if on else 0.2))
		draw_arc(b.c, b.r, 0.0, TAU, 48, b.col, 5.0)
		if b.has("arrow"):
			_arrow(b.c, b.r * 0.42, b.arrow)
		elif b.has("icon"):
			_icon(b.icon, b.c + Vector2(0, -b.r * 0.16), b.r * 0.56)
			_text(b.label, b.c + Vector2(0, b.r * 0.68), int(b.r * 0.3), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		else:
			_text(b.label, b.c + Vector2(0, 10), int(b.r * 0.42), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		if n == "dash" and main.dash_cd > 0.0:       # the ring fills up again
			Living.spot(self, b.c, b.r, Color(0.02, 0.05, 0.08, 0.55))
			draw_arc(b.c, b.r - 5, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - main.dash_cd / float(main.tuning.hero.dash_cd)), 40, Color(0.6, 1.0, 1.0), 7.0)
		if n == "fire" and main.reload_t > 0.0:
			var u: float = 1.0 - main.reload_t / main.reload_d
			draw_arc(b.c, b.r - 8, -PI * 0.5, -PI * 0.5 + TAU * u, 48, Color(1.0, 0.82, 0.23), 10.0)
		_pop()
	if main.mode == "loadout":
		draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.08, 0.0, 0.04, 0.82), true)
		_text("СНАРЯЖЕНИЕ", Vector2(640, 110), 64, Color(1.0, 0.29, 0.42), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text("Выбери до %d предметов (%d/%d)" % [main.tuning.loadout_max, main.loadout.size(), main.tuning.loadout_max], Vector2(640, 170), 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		var order := 0
		for n in L:
			var b: Dictionary = L[n]
			if _enter(order * 0.04) > 0.01:
				_draw_rect_button(n, b, _down.get(n, false), _enter(order * 0.04))
			order += 1
		return
	if not touch_seen and main.mode == "play":
		if not DisplayServer.is_touchscreen_available():
			_text("A/D: ход · J/Пробел: огонь · K: рывок · 1-3: слоты", Vector2(640, 104), 16, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_CENTER, 0.0)


func _draw_rect_button(n: String, b: Dictionary, on: bool, grow := 1.0) -> void:
	var r: Rect2 = b.rect
	var zoom := grow * _btn_scale(n)
	_push(r.get_center(), zoom)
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
	if n in ["go", "play", "retry", "ok", "resume", "mstart"]:
		_glint(r)
	var big := 34 if main.mode != "play" else 24
	var mid := r.get_center().x
	if item != "" and main.mode == "loadout":
		var open: bool = main.is_owned(item)
		_pic(item, r.position + Vector2(r.size.x * 0.5, 40), Vector2(150, 56), Color.WHITE if open else Color(0.5, 0.44, 0.58), r.position.x)
		_push(r.get_center(), zoom)
		_text(b.label, Vector2(mid, r.position.y + 92), 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text("ВЗЯТО" if chosen else sub, Vector2(mid, r.position.y + 124), 20 if chosen else 16, Color(1.0, 0.82, 0.23) if chosen else Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	elif item != "":
		_pic(item, r.position + Vector2(r.size.x * 0.5, 28), Vector2(120, 42), Color.WHITE, r.position.x)
		_push(r.get_center(), zoom)
		_text(sub, Vector2(r.end.x - 10, r.end.y - 8), 18, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
	elif b.has("arrow"):
		_arrow(r.get_center(), r.size.y * 0.3, b.arrow)
	elif b.has("icon"):
		_icon(b.icon, r.get_center(), r.size.y * 0.34)
	else:
		_text(b.label, Vector2(mid, r.position.y + r.size.y * 0.5 + 12), big, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_pop()


## A headline that slams in, hangs, and leaves; `t` since it appeared, `left` until it goes.
func _banner(s: String, col: Color, size: int, t: float, left: float) -> void:
	var a := clampf(t / 0.1, 0.0, 1.0) * clampf(left / 0.25, 0.0, 1.0)
	var k := 1.0 + 1.6 * pow(1.0 - clampf(t / 0.2, 0.0, 1.0), 2.0) + 0.02 * sin(_t * 4.0)
	var gap := 330.0 * clampf(t / 0.3, 0.0, 1.0)
	for d in [-1.0, 1.0]:
		var x: float = 640.0 + d * gap
		draw_colored_polygon(PackedVector2Array([Vector2(640.0, 268), Vector2(x, 274), Vector2(640.0, 280)]) if gap > 4.0 else PackedVector2Array([Vector2(639, 268), Vector2(641, 268), Vector2(640, 280)]), Color(col, a * 0.8))
	_push(Vector2(640, 225), k, 0.012 * sin(_t * 31.0) * maxf(0.0, 1.0 - t * 3.0))
	_text(s, Vector2(640, 250), size, Color(col, a), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_pop()


## Red edges: a blink when hit, a slow heartbeat when nearly dead.
func _draw_danger(frac: float) -> void:
	var a := _hurt * 0.5
	if frac < 0.35 and frac > 0.0:
		a = maxf(a, 0.22 + 0.2 * pow(absf(sin(_t * 3.4)), 6.0))
	if a <= 0.01:
		return
	var c0 := Color(0.85, 0.0, 0.08, a)
	var c1 := Color(0.85, 0.0, 0.08, 0.0)
	var l := -_ox
	var r := 1280.0 + _ox
	for q in [[Vector2(l, 0), Vector2(l + 190, 0), Vector2(l + 190, 720), Vector2(l, 720)], [Vector2(r, 0), Vector2(r - 190, 0), Vector2(r - 190, 720), Vector2(r, 720)]]:
		draw_polygon(PackedVector2Array(q), PackedColorArray([c0, c1, c1, c0]))
	for q in [[Vector2(l, 0), Vector2(l, 110), Vector2(r, 110), Vector2(r, 0)], [Vector2(l, 720), Vector2(l, 610), Vector2(r, 610), Vector2(r, 720)]]:
		draw_polygon(PackedVector2Array(q), PackedColorArray([c0, c1, c1, c0]))


## A star, dark until it is earned.
func _star(c: Vector2, r: float, on: bool) -> void:
	_icon("star", c, r * 1.15, Color.WHITE if on else Color(0.16, 0.13, 0.2, 0.9))


func _draw_title() -> void:
	_top_bar(14.0, 350.0)
	_text("v1.0", Vector2(1258, 696), 22, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
	_text(main.sound_label(), Vector2(681, 690), 22, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var L := _layout()
	for n in L:
		var r: Rect2 = L[n].rect
		if not L[n].get("hidden", false):
			_draw_rect_button(n, L[n], _down.get(n, false))
			continue
		var push: float = _press_k.get(n, 0.0)        # painted buttons: glow, glint, darken under the finger
		if n == "play":
			var g := 0.5 + 0.5 * sin(_t * 3.0)
			for i in range(3):
				draw_rect(r.grow(2.0 + i * 5.0), Color(1.0, 0.75, 0.25, (0.5 - i * 0.15) * g), false, 5.0)
		_glint(r.grow(-8.0), {"play": 0.0, "armory": 2.4, "mute": 1.8}[n], 3.6)
		if push > 0.0:
			draw_rect(r.grow(-6.0), Color(0.05, 0.0, 0.08, 0.4 * push))


func _draw_missions() -> void:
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
		var come := _enter(0.05 * (i % main.MISSIONS_PER_PAGE))
		if come < 0.01:
			continue
		_push(r.get_center(), come * _btn_scale(n) * (1.0 + (0.012 * sin(_t * 3.6) if chosen else 0.0)))
		draw_rect(r, Color(0.1, 0.07, 0.14))
		# the picture: a slice of this mission's own background
		var tex: Texture2D = _bg_tex(m.bg.file)
		var th := Rect2(r.position + Vector2(10, 82), Vector2(r.size.x - 20, r.size.y - 124))
		var sh: float = tex.get_height() * 0.92
		var sw: float = sh * th.size.x / th.size.y
		draw_texture_rect_region(tex, th, Rect2((tex.get_width() - sw) * (0.32 + 0.3 * sin(_t * 0.16 + i * 1.3)), tex.get_height() * 0.04, sw, sh))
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
		if chosen and open:
			_glint(th, 1.0)
		_pop()


var _bg_cache := {}


func _bg_tex(path: String) -> Texture2D:
	if not _bg_cache.has(path):
		_bg_cache[path] = load(path)
	return _bg_cache[path]


## A padlock icon centred at c.
func _lock(c: Vector2, r: float) -> void:
	_icon("lock", c, r * 1.25)


func _draw_results() -> void:
	if main.result.get("rogue", false):
		draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.05, 0.0, 0.06, 0.78))
		_text("ТЫ ПАЛ", Vector2(640, 150), 76, Color(1.0, 0.29, 0.29), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text("Дошёл до волны %d" % main.result.wave, Vector2(640, 250), 48, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text("Рекорд: волна %d" % main.rogue_best, Vector2(640, 310), 32, Color(0.8, 0.5, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text("Убито %d · лучшее комбо x%d" % [main.kills, main.best_combo], Vector2(640, 380), 28, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text("+%d монет" % int(float(main.result.gain) * clampf((_scr_t - 0.5) / 0.9, 0.0, 1.0)), Vector2(640, 470), 36, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		if int(main.result.get("gems", 0)) > 0:
			_text(main.gems_text(int(main.result.gems)), Vector2(640, 520), 30, Color(0.45, 0.8, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_draw_xp_result(Vector2(640, 560))
		return
	var win: bool = main.result.get("win", false)
	draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.05, 0.0, 0.06, 0.72))
	_push(Vector2(640, 105), _enter(0.0, 0.4))
	_text("СЕКТОР ОЧИЩЕН" if win else "МИССИЯ ПРОВАЛЕНА", Vector2(640, 130), 70, Color(1.0, 0.82, 0.23) if win else Color(1.0, 0.29, 0.29), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_pop()
	if win:
		_confetti()
		_text("«%s»" % String(main.tuning.missions[main.cur_mission].get("win", "")), Vector2(640, 180), 26, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var rows := [["Победа", win], ["HP не ниже %d%%" % int(main.tuning.stars.hp_frac * 100), main.result.get("hp_ok", false)], ["Комбо x%d" % int(main.tuning.stars.combo), main.result.get("combo_ok", false)]]
	for k in range(3):
		var pop := _enter(0.35 + k * 0.3, 0.4)
		if pop < 0.02:
			continue
		_push(Vector2(430, 225 + k * 62), pop if rows[k][1] else 1.0, (1.0 - pop) * 2.5 + (0.08 * sin(_t * 2.5 + k) if rows[k][1] else 0.0))
		_star(Vector2(430, 225 + k * 62), 26, rows[k][1])
		_pop()
		_text(rows[k][0], Vector2(480, 236 + k * 62), 32, Color.WHITE if rows[k][1] else Color(1, 1, 1, 0.45))
	_text("Убито %d · лучшее комбо x%d · %d:%02d" % [main.kills, main.best_combo, int(main.play_time) / 60, int(main.play_time) % 60], Vector2(640, 450), 26, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_text("+%d монет" % int(float(main.result.get("gain", 0)) * clampf((_scr_t - 1.2) / 0.9, 0.0, 1.0)) + ("" if win else " (за поражение — четверть)"), Vector2(640, 510), 34, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	if int(main.result.get("gems", 0)) > 0:
		_text(main.gems_text(int(main.result.gems)), Vector2(640, 540), 26, Color(0.45, 0.8, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_draw_xp_result(Vector2(640, 568))


func _confetti() -> void:
	for i in range(46):
		var h := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
		var g := fposmod(sin(i * 78.233) * 12345.678, 1.0)
		var y := fposmod(g * 760.0 + _scr_t * (90.0 + 120.0 * h), 780.0) - 30.0
		var x := -_ox + h * (1280.0 + 2.0 * _ox) + 26.0 * sin(_t * 1.6 + i)
		var w := 7.0 * absf(cos(_t * 4.0 + i)) + 1.0
		draw_rect(Rect2(x - w, y, w * 2.0, 8.0), Color.from_hsv(fposmod(0.92 + 0.27 * h, 1.0), 0.75, 1.0, clampf(_scr_t * 2.0, 0.0, 0.85)))


func _draw_armory() -> void:
	draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.06, 0.0, 0.05, 0.88))
	_text("ОРУЖЕЙНАЯ", Vector2(640, 90), 56, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_text("Монеты: %d" % main.total_coins, Vector2(1250, 60), 28, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
	_gem(Vector2(1004, 50), 13)
	_text("%d" % main.total_gems, Vector2(1030, 60), 28, Color(0.45, 0.8, 1.0))
	var L := _layout()
	var mx: int = int(main.tuning.armory.max_level)
	var card := 0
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
		var come := _enter(0.02 * card)
		card += 1
		if come < 0.01:
			continue
		var zoom := come * _btn_scale(n)
		_push(r.get_center(), zoom)
		draw_rect(r, Color(0.04, 0.02, 0.05, 0.9))
		draw_rect(r, Color(1.0, 0.82, 0.23, (0.75 + 0.25 * sin(_t * 4.0)) if can else 0.25), false, 4.0 if can else 2.0)
		if can:
			_glint(r, card * 0.35, 4.0)
		_pic(id, r.position + Vector2(r.size.x * 0.5, 44), Vector2(190, 66), Color.WHITE if have else Color(0.62, 0.55, 0.7), card * 1.3)
		_push(r.get_center(), zoom)
		if not have:
			_lock(r.position + Vector2(r.size.x - 26, 26), 13)
		_text(nm, Vector2(mid, r.position.y + 104), 27, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text(sub, Vector2(mid, r.position.y + 128), 16, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		if have and not is_skin:
			for k in range(mx):
				draw_rect(Rect2(mid - mx * 18 + k * 36 + 4, r.position.y + 138, 28, 9), Color(1.0, 0.82, 0.23) if k < lv else Color(0.2, 0.18, 0.22))
		_text(act, Vector2(mid, r.position.y + 178), 22, Color(1.0, 0.82, 0.23) if can else Color(1, 1, 1, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_pop()


func _draw_perks() -> void:
	draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.05, 0.0, 0.08, 0.8))
	_text("ВОЛНА %d ПРОЙДЕНА" % main.wave, Vector2(640, 110), 56, Color(0.8, 0.5, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_text("Выбери улучшение", Vector2(640, 170), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var L := _layout()
	for n in L:
		var r: Rect2 = L[n].rect
		var id: String = main.perk_choices[int(n.substr(5))]
		var info: Array = main.PERKS[id]
		var come := _enter(0.12 * int(n.substr(5)), 0.4)
		if come < 0.01:
			continue
		_push(r.get_center() + Vector2(0, 5.0 * sin(_t * 2.0 + r.position.x)), come * _btn_scale(n))
		draw_rect(r, Color(0.04, 0.02, 0.05, 0.92))
		_glint(r, r.position.x * 0.004, 3.0)
		draw_rect(r, Color(0.7, 0.3, 1.0, 0.95 if _down.get(n, false) else 0.6), false, 4.0)
		var mid := r.position.x + r.size.x * 0.5
		_icon(info[2], Vector2(mid, r.position.y + 74 + 3.0 * sin(_t * 3.0 + r.position.x)), 58)
		_text(info[0], Vector2(mid, r.position.y + 172), 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text(info[1], Vector2(mid, r.position.y + 206), 21, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		var have: int = int(main.perks.get(id, 0))
		if have > 0:
			_text("уже взято: %d" % have, Vector2(mid, r.position.y + 238), 18, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_pop()


func _draw_howto() -> void:
	draw_rect(Rect2(-_ox - 2, 0, 1280.0 + _ox * 2.0 + 4, 720), Color(0.05, 0.0, 0.06, 0.9))
	_text("КАК ИГРАТЬ", Vector2(640, 110), 64, Color(1.0, 0.29, 0.42), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var lines := [
		["< >", "Бегай влево и вправо. Вверх и вниз нельзя."],
		["ОГОНЬ", "Герой сам целится. Держи кнопку: стреляет или бьёт катаной."],
		["Слоты", "Нижние кнопки: смена оружия. Ещё один тап: перезарядка. Граната летит сразу."],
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
	var art: String = main.art_for(item) if main.ITEM_NAMES.has(item) and main.mode != "armory" else item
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
	_pic(main.sel, r.get_center() + Vector2(-3.0 * _bang, -10), Vector2(112, 58))
	if not main.clip.has(main.sel):
		return
	var a: int = main.ammo.get(main.sel, -1)
	var c: int = main.clip[main.sel]
	_push(Vector2(1250, 96), 1.0 + 0.18 * _bang)
	_text("%d / %s" % [c, "∞" if a < 0 else str(a - c)], Vector2(1252, 104), 20, Color(1.0, 0.82, 0.23) if c > 0 else Color(1.0, 0.3, 0.3), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
	_pop()
	# the magazine as a row of rounds: they go out one by one and come back while reloading
	var full: int = int(main.tuning[main.sel].mag)
	var n := mini(full, 15)
	var u: float = 1.0 - main.reload_t / main.reload_d if main.reload_t > 0.0 else -1.0
	var lit := ceili(float(c) / full * n) if u < 0.0 else int(maxf(0.0, (u - 0.3) / 0.6) * n)
	var tex: Texture2D = _bg_tex("res://assets/sprites/props/%s.png" % main.gun.spec()[main.art_for(main.sel)].round)
	var k := 16.0 / tex.get_height()
	for i in range(n):
		var at := Vector2(1252.0 - i * 13.5, 130.0)
		draw_set_transform(at + Vector2(_ox, -4.0 * _bang if i == lit else 0.0), -PI * 0.5, Vector2(k, k))
		draw_texture(tex, -tex.get_size() * 0.5, Color.WHITE if i < lit else Color(0.0, 0.0, 0.0, 0.4))
	_pop()
	if u >= 0.0:
		_text("ПЕРЕЗАРЯДКА", Vector2(1256, 168), 18, Color(1.0, 0.82, 0.23, 0.65 + 0.35 * sin(_t * 12.0)), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)


## The blue crystals with a twinkle, centred at c.
func _gem(c: Vector2, r: float) -> void:
	_icon("gem", c, r * 1.35)
	var tw := pow(maxf(0.0, sin(_t * 2.6 + c.x)), 8.0) * r * 0.7
	if tw > 0.5:
		var q := c + Vector2(r * 0.35, -r * 0.45)
		draw_line(q - Vector2(tw, 0), q + Vector2(tw, 0), Color.WHITE, 2.0)
		draw_line(q - Vector2(0, tw), q + Vector2(0, tw), Color.WHITE, 2.0)


## Level badge, XP bar, coins and crystals along the top (as in the map mock-up).
func _top_bar(y: float, money_x := 980.0) -> void:
	var li: Dictionary = main.level_info(main.total_xp)
	var c := Vector2(48, y + 24)
	Living.spot(self, c, 26, Color(0.95, 0.7, 0.1))
	Living.spot(self, c, 21, Color(0.12, 0.08, 0.16))
	_text("%d" % li.level, c + Vector2(0, 11), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var bar := Rect2(82, y + 14, 230, 20)
	draw_rect(bar, Color(0, 0, 0, 0.65))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(li.into) / float(li.need), bar.size.y)), Color(0.95, 0.7, 0.1))
	draw_rect(bar, Color(0.96, 0.9, 0.92), false, 2.0)
	_text("%d / %d XP" % [li.into, li.need], Vector2(197, y + 31), 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_spinning_coin(Vector2(money_x, y + 24), 17.0)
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
