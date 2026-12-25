extends Control

const Words := preload("res://src/words.gd")
## HUD and touch controls, drawn in code. One finger per button (touches tracked by index),
## the mouse works as one more pointer for desktop tests. Buttons live in the 1280x720 screen.

const Living := preload("res://src/living_picture.gd")
const HeroCast := preload("res://src/hero_cast.gd")

var main: Node3D                 # the game; set by main.gd before this node enters the tree
var _down := {}                  # button name -> true while a pointer holds it
var _brief: Dictionary = {}    # button -> until when a quick tap still counts
const BRIEF := 0.12
var _edges := {}                 # button name -> true until consume() reads it
var _pointers := {}              # pointer id -> button name ("" if none)
var _tap := false
var _grip := {}                  # the finger that scrolls or turns something in a menu
var touch_seen := false
var _ox := 0.0                   # left offset that centres the 1280x720 screen on wider phones
var _t := 0.0                    # running clock for everything that breathes
var _scr := ""                   # screen shown now and how long it has been up
var _scr_t := 0.0
## The menu picture always covers the whole phone; a point of its middle 1280x720 part, on this screen.
func pic_point(p: Vector2) -> Vector2:
	var vs := get_viewport_rect().size
	var k := maxf(vs.x / main.MENU_PIC.x, vs.y / main.MENU_PIC.y)
	return (vs * 0.5 + (p - Vector2(640, 360)) * k * main.MENU_PIC.y / 720.0 - _at) / _k


var _press_k := {}               # button name -> 0 free .. 1 pushed in
var _lag_hp := 1.0               # the pale part of the health bar that follows behind
var _was_hp := 1.0
var _hurt := 0.0
var _edge: GradientTexture2D     # the red rim of a blow
var _ring := {}                 # how the loading ring is put together
var _load_out := 0.0             # the loading curtain goes up: 1..0
var _combo_pop := 0.0
var _was_combo := 0
var _coin_pop := 0.0
var _was_coins := 0
var _bang := 0.0                 # the ammo counter jumps with every shot
var _was_clip := 0
var screens: RefCounted          # the menus (src/screens.gd)
var font: FontFile
var thumb := Vector2.ZERO        # of the finger on the fire button, in its radii
var _insets := Vector4.ZERO      # px of the view hidden by the phone's own bars: left, top, right, bottom
var _insets_t := 0.0
var _k := 1.0                    # scale of the 1280x720 space
var _at := Vector2.ZERO          # its corner on the screen
var _sx := 0.0                   # shift of the corner parts of the HUD on wide phones
var tap_sound := false          # set on any button press; main plays a click

const ITEM_SUB := {"pistol": "без патронов-лимита", "rifle": "быстрая очередь", "shotgun": "залп вблизи", "katana": "удар вблизи", "grenade": "взрыв по площади", "minigun": "шквал огня", "plasma": "пробивает врагов", "flamer": "жжёт толпу вблизи", "tesla": "молния прыгает по врагам", "cryo": "замораживает всех рядом"}
const SLOT_W := 170.0
const SLOT_H := 76.0


## The buttons of the current screen. Circles have "c" and "r", rectangles have "rect".
const ICONS := "res://assets/sprites/icons/"
const FACES := "res://assets/ui/avatars/"
const FRAMES := "res://assets/ui/frames_art/"
const MAIN_BUTTONS := ["go", "retry", "ok", "resume", "next"]
const BUTTON_ICONS := {"back": "back", "retry": "retry", "menu": "map", "quit": "home", "go": "arms", "resume": "play"}

func _layout() -> Dictionary:
	var L := {}
	if main == null:
		return L
	if main.mode in main.MENUS:
		return screens.layout()
	if main.mode == "perk":
		for i in range(main.perk_choices.size()):
			L["perk_%d" % i] = {"rect": Rect2(110 + i * 370, 230, 340, 260), "label": "", "col": Color(0.1, 0.62, 0.62)}
		return L
	if main.mode == "over" or main.mode == "win":
		var next: bool = main.mode == "win" and main.game_mode == "campaign"
		if next:
			L["next"] = {"rect": Rect2(830, 594, 320, 92), "label": Words.t("ДАЛЬШЕ"), "kind": "gold", "ic": "play", "col": Color.WHITE}
		L["retry"] = {"rect": Rect2(130 if next else 300, 594, 320, 92), "label": Words.t("В ЛОББИ") if main.game_mode == "coop" else Words.t("ВЫШЕ") if main.game_mode == "tower" and main.result.get("win", false) and main.floor_no < main.arena.top() else Words.t("ЕЩЁ РАЗ"), "kind": "grey" if next else "red", "col": Color.WHITE}
		L["menu"] = {"rect": Rect2(480 if next else 660, 594, 320, 92), "label": Words.t("БАШНЯ") if main.game_mode == "tower" else Words.t("ДОСКА") if main.game_mode == "bosses" else Words.t("МИССИИ") if main.game_mode != "coop" else Words.t("НА КАРТУ"), "col": Color.WHITE}
		return L
	if main.mode == "loadout":
		L["back"] = {"rect": Rect2(40, 600, 220, 80), "label": Words.t("НАЗАД"), "col": Color(0.55, 0.55, 0.65)}
		var i := 0
		for id in main.ITEM_NAMES:
			L["pick_" + id] = {"rect": Rect2(50.0 + (i % 5) * 238.0, 195.0 + (i / 5) * 170.0, 228, 150), "label": Words.t(main.ITEM_NAMES[id]), "col": Color(0.55, 0.55, 0.65), "item": id}
			i += 1
		L["go"] = {"rect": Rect2(440, 590, 400, 90), "label": Words.t("В БОЙ") if main.game_mode != "coop" else Words.t("ГОТОВ") if not main.coop.mates.is_empty() else Words.t("В ЛОББИ"), "col": Color(0.88, 0.14, 0.18)}
		var ab: String = main.gear.chosen()
		if ab != "":                                 # a tap takes the next one
			L["ability"] = {"rect": Rect2(276, 596, 148, 80), "label": "", "kind": "violet", "col": Color.WHITE, "ability": ab}
		if main.game_mode == "campaign" and main.won("metro_train"):
			L["mod"] = {"rect": Rect2(880, 596, 360, 80), "label": Words.t("УСЛОВИЕ: ") + (String(main.meta.d.mods[main.mod].name).to_upper() if main.mod != "" else Words.t("НЕТ")), "kind": "violet" if main.mod != "" else "grey", "size": 23, "col": Color.WHITE}
		return L
	if main.mode == "howto":
		L["ok"] = {"rect": Rect2(440, 590, 400, 90), "label": Words.t("ПОНЯТНО"), "col": Color(0.88, 0.14, 0.18)}
		return L
	if main.mode == "pause":
		L["resume"] = {"rect": Rect2(440, 250, 400, 90), "label": Words.t("ПРОДОЛЖИТЬ"), "col": Color(0.88, 0.14, 0.18)}
		L["settings"] = {"rect": Rect2(440, 360, 400, 80), "label": Words.t("НАСТРОЙКИ"), "ic": "gear", "col": Color.WHITE}
		L["quit"] = {"rect": Rect2(440, 460, 400, 80), "label": Words.t("УЙТИ БЕЗ НАГРАДЫ"), "col": Color(0.55, 0.55, 0.65)}
		return L
	if main.mode != "play" or main.fall_t > 0.0:      # the last seconds of a lost run are watched, not played
		return L
	var side := _ox * 0.85
	var big := 1.18 if main.meta.s.set.big else 1.0
	L["pause"] = {"rect": Rect2(384 - side, 8, 76, 60), "label": "", "icon": "pause", "col": Color.WHITE}
	L["left"] = {"c": Vector2(105 - side, 585), "r": 72 * big, "label": "", "arrow": -1.0, "col": Color(0.55, 0.55, 0.65)}
	L["right"] = {"c": Vector2(275 * (1.04 if big > 1.0 else 1.0) - side, 585), "r": 72 * big, "label": "", "arrow": 1.0, "col": Color(0.55, 0.55, 0.65)}
	L["dash"] = {"c": Vector2(990 + side, 480), "r": 52 * big, "label": Words.t("РЫВОК"), "icon": "dash", "col": Color(0.18, 0.88, 0.91)}
	L["rage"] = {"c": Vector2(990 + side, 614), "r": 48 * big, "label": Words.t("ЯРОСТЬ"), "icon": "rage", "col": Color(1.0, 0.42, 0.1)}
	var has_gun := false
	for it in main.loadout:
		if it in main.HELD:
			has_gun = true
	if has_gun or main.coop.down:
		L["fire"] = {"c": Vector2(1150 + side, 570), "r": 90 * big, "label": Words.t("ОГОНЬ"), "icon": "rate", "col": Color(0.88, 0.14, 0.18), "hold": true}
	if main.coop.down:                                # seated: only the pistol is left
		for k in ["left", "right", "dash", "rage"]:
			L.erase(k)
		return L
	var ab: String = main.gear.chosen()
	if ab != "":
		L["ability"] = {"c": Vector2(1150 + side, 414), "r": 50 * big, "label": Words.t("ГОТОВО") if main.gear.charge >= 1.0 else "%d%%" % int(main.gear.charge * 100.0) if not main.gear.busy() else "", "icon": "ab_" + ab, "col": Color(0.2, 0.6, 1.0)}
	if main.gear.riding():                            # in the robot: its cannon, its rockets, no pockets
		L["dash"].label = Words.t("РАКЕТЫ")
		L["dash"].icon = "ab_strike"
		L["fire"] = {"c": Vector2(1150 + side, 570), "r": 90 * big, "label": Words.t("ОГОНЬ"), "icon": "rate", "col": Color(0.15, 0.5, 1.0), "hold": true}
		L.erase("ability")
		return L
	if main.coop.active() and not main.coop.frozen():       # a word to the other one
		L["say"] = {"rect": Rect2(116 - side, 128, 176, 50), "label": Words.t("СКАЗАТЬ"), "kind": "violet", "size": 20, "col": Color.WHITE}
		if main.coop.saying:
			for i in range(main.meta.d.coop.phrases.size()):
				L["say%d" % i] = {"rect": Rect2(116 - side, 186 + i * 60, 230, 54), "label": Words.t(main.meta.d.coop.phrases[i]), "kind": "grey", "size": 22, "col": Color.WHITE}
	if main.game_mode == "royale" and not main.royale.on():      # he has fallen: the table comes in a moment
		return {}
	if main.royale.on():
		screens.royal.pad(L, side, big)
		if main.hp <= 0.0:
			return {"pause": L.pause}
		return L
	if main.hunt.on():                                # a tap on his body or on the row over the fight chooses the part
		screens.board.spots(L)
	var n: int = main.loadout.size()
	var total := n * SLOT_W + (n - 1) * 10.0
	for i in range(n):
		var it: String = main.loadout[i]
		L["slot%d" % i] = {"rect": Rect2(640.0 - total * 0.5 + i * (SLOT_W + 10.0), 636, SLOT_W, SLOT_H), "label": Words.t(main.ITEM_NAMES[it]),
			"col": Color(1.0, 0.82, 0.23), "item": it}
	return L


func _ready() -> void:
	screens = load("res://src/screens.gd").new()
	screens.ui = self
	screens.main = main
	screens.show.ui = self
	screens.show.main = main
	font = load("res://assets/fonts/RussoOne-Regular.ttf")
	font.fallbacks = [ThemeDB.fallback_font]
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Is the button held? A quick tap counts for a moment longer, so a slow frame never loses a shot.
func held(name: String) -> bool:
	return _down.get(name, false) or _t < float(_brief.get(name, -1.0))


## The finger that turns or scrolls something moved to p.
func _slide(p: Vector2) -> void:
	if not _grip.moved and p.distance_to(_grip.from) > 14.0 * _k:
		_grip.moved = true
		_down[_grip.b] = false
	if _grip.moved:
		screens.show.drag(_grip.what, (p - _grip.at) / _k, maxf(_t - float(_grip.t), 0.008))
	_grip.at = p
	_grip.t = _t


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
	var b := _button_at((p - _at) / _k)
	if main.mode != "play" and _grip.is_empty() and screens.ask.is_empty():
		var g: String = screens.show.grabs((p - _at) / _k)
		if g != "" and (b == "" or b.begins_with("tier_") or b.begins_with("card_") or b.begins_with("flr_")):    # it may become a drag: the button waits for the finger to lift
			_grip = {"id": id, "what": g, "at": p, "from": p, "b": b, "moved": false, "t": _t}
			_down[b] = b != ""
			screens.show.speed = 0.0
			screens.spire.speed = 0.0
			screens.show.yaw_v = 0.0
			return
	_pointers[id] = b
	if b == "fire":
		_aim_thumb(p)
	if b != "":
		tap_sound = true
		_down[b] = true
		_edges[b] = true
		if b == "fire":
			_brief[b] = _t + BRIEF
	else:
		_tap = true


func _release(id: int) -> void:
	if _grip.get("id", -99) == id:
		var g := _grip
		_grip = {}
		_down[g.b] = false
		screens.show.let_go()
		if not g.moved and g.b != "":
			tap_sound = true
			_edges[g.b] = true
		return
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
		if _grip.get("id", -99) == event.index:
			_slide(event.position)
			return
		if main.mode != "play":                    # in a menu a finger that slides presses nothing new
			return
		if _pointers.get(event.index, "") == "fire" and main.royale.on() and main.royale.hand:      # the button is a stick there
			_aim_thumb(event.position)
			return
		var b := _button_at((event.position - _at) / _k)
		var old: String = _pointers.get(event.index, "")
		if b == "" and old in ["left", "right", "fire"]:
			var o: Dictionary = _layout().get(old, {})
			if not o.is_empty() and ((event.position - _at) / _k).distance_to(o.c) < o.r * 2.0:
				return                                 # a thumb that slips off the edge still holds the button
		if b != "" and not b in ["left", "right", "fire"]:      # what works at a touch wants a touch: no dash from a thumb that slid
			return
		if b != old:                               # a finger sliding from one button to another
			_release(event.index)
			_press(event.index, event.position)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(-1, event.position)
		else:
			_release(-1)
	elif event is InputEventMouseMotion and _pointers.get(-1, "") == "fire" and main.mode == "play":
		_aim_thumb(event.position)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _grip.get("id", -99) == -1:
		_slide(event.position)


## Where the thumb is on the fire button, its radius being 1.
func _aim_thumb(p: Vector2) -> void:
	var o: Dictionary = _layout().get("fire", {})
	if not o.is_empty():
		thumb = ((p - _at) / _k - (o.c as Vector2)) / float(o.r)


func _process(dt: float) -> void:
	queue_redraw()
	if main == null:
		return
	_t += dt
	_scr_t += dt
	_load_out = 1.0 if main.loading() else maxf(0.0, _load_out - dt * 3.0)
	if main.mode != _scr:
		_scr = main.mode
		_scr_t = 0.0
		_edges.clear()                             # a press belongs to the screen it was made on
		_down.clear()
		_pointers.clear()
		_grip = {}
		screens.show.let_go()
		if _scr == "missions":
			screens.show.centre_card(main.card_sel, screens.cards(screens.chapter()).size(), true)
	screens.show.tick(dt)
	screens.spire.tick(dt)
	_insets_t -= dt
	if _insets_t < 0.0:
		_insets_t = 0.7
		_read_insets()
	_fit_view()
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


## Asks the page (tools/pack_web.py) how much of the view the phone's own bars cover.
func _read_insets() -> void:
	if not OS.has_feature("web"):
		return
	var got: Variant = JavaScriptBridge.eval("window.__insets ? window.__insets() : '0,0,0,0'", true)
	var q := String(got).split(",")
	if q.size() == 4:
		_insets = Vector4(float(q[0]), float(q[1]), float(q[2]), float(q[3])) * get_viewport_rect().size.y


## Lays the 1280x720 space into the part of the view nothing covers.
func _fit_view() -> void:
	var vs := get_viewport_rect().size
	var free := Rect2(_insets.x, _insets.y, vs.x - _insets.x - _insets.z, vs.y - _insets.y - _insets.w)
	_k = minf(free.size.x / 1280.0, free.size.y / 720.0)
	_ox = maxf(0.0, (free.size.x / _k - 1280.0) * 0.5)
	_at = free.position + Vector2(_ox * _k, (free.size.y - 720.0 * _k) * 0.5)


## The whole screen in units of this canvas, the strips under the phone's camera and bars included.
func whole() -> Rect2:
	return Rect2(-_at / _k - Vector2(_sx, 0.0), get_viewport_rect().size / _k)


func _base() -> Transform2D:
	return Transform2D(0.0, Vector2(_k, _k), 0.0, _at + Vector2(_sx * _k, 0.0))


## Fills the phone's screen, where the browser allows it.
func go_full() -> void:
	if OS.has_feature("web"):
		var got := String(JavaScriptBridge.eval("window.__full ? window.__full() : 'no'", true))
		if got == "no":
			screens.say(Words.t("Открой ссылку в браузере и добавь на экран «Домой»"))
	else:
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)


## Everything drawn next is scaled by `k` (and turned by `rot`) around c; _pop() ends it.
func _push(c: Vector2, k: float, rot := 0.0) -> void:
	k = maxf(k, 0.001)
	draw_set_transform_matrix(_base() * Transform2D(0.0, c) * Transform2D(rot, Vector2(k, k), 0.0, Vector2.ZERO) * Transform2D(0.0, -c))


func _pop() -> void:
	draw_set_transform_matrix(_base())


## 0 -> 1 with a small overshoot, starting `after` seconds into the current screen.
func _enter(after := 0.0, time := 0.32) -> float:
	var x := clampf((_scr_t - after) / time, 0.0, 1.0) - 1.0
	return 1.0 + 2.7 * x * x * x + 1.7 * x * x


## Nine-patch pictures of tools/import_frames.py: size of a corner in
## units of this screen; each has 10 units of shadow round it and is drawn twice as fine as the screen.
const CORNER := {"panel": Vector2(54, 46), "slot": Vector2(35, 35), "slot_on": Vector2(35, 35), "gold": Vector2(42, 37), "red": Vector2(42, 37), "violet": Vector2(42, 37), "grey": Vector2(42, 37), "bar": Vector2(26, 21)}
const BOX_PAD := 10.0

## A rounded frame, button or bar stretched over `rc`; its corners keep their shape and shrink only in small boxes.
func _frame(kind: String, rc: Rect2, tint := Color.WHITE) -> void:
	if audit_on:
		audit.append(["box", kind, rc])
	var tex := _bg_tex(FRAMES + kind + ".png")
	var side: Vector2 = CORNER[kind]
	var k := minf(1.0, minf(rc.size.x / side.x, rc.size.y / side.y) * 0.5)
	var a := (side + Vector2.ONE * BOX_PAD) * 2.0    # corner in the picture, px
	var ts := tex.get_size()
	var box := rc.grow(BOX_PAD * k)
	var b := a * 0.5 * k                             # corner on the screen
	var sx := [0.0, a.x, ts.x - a.x, ts.x]
	var sy := [0.0, a.y, ts.y - a.y, ts.y]
	var dx := [box.position.x, box.position.x + b.x, box.end.x - b.x, box.end.x]
	var dy := [box.position.y, box.position.y + b.y, box.end.y - b.y, box.end.y]
	for y in range(3):
		for x in range(3):
			var to := Rect2(dx[x], dy[y], dx[x + 1] - dx[x], dy[y + 1] - dy[y])
			if to.size.x > 0.01 and to.size.y > 0.01:
				draw_texture_rect_region(tex, to, Rect2(sx[x], sy[y], sx[x + 1] - sx[x], sy[y + 1] - sy[y]), tint)


## A round medallion of radius `rad`.
func _disc(kind: String, c: Vector2, rad: float, tint := Color.WHITE) -> void:
	if audit_on:
		audit.append(["disc", kind, Rect2(c - Vector2(rad, rad), Vector2(rad, rad) * 2.0)])
	var h := Vector2.ONE * rad * 70.0 / 60.0
	draw_texture_rect(_bg_tex(FRAMES + kind + ".png"), Rect2(c - h, h * 2.0), false, tint)


var _flat := StyleBoxFlat.new()
## What was drawn in the last frame, for the check that words and icons keep inside their frames: [kind, name, rect].
var audit_on := false
var audit: Array = []

## A plain rounded shape, by default as round as it can be; `edge` px of outline, `glow` px of light round it.
func _pill(rc: Rect2, col: Color, radius := 999.0, edge := 0.0, edge_col := Color.WHITE, glow := 0.0) -> void:
	if rc.size.x <= 0.0 or rc.size.y <= 0.0:
		return
	if audit_on and rc.size.y >= 24.0:
		audit.append(["box", "pill", rc])
	_flat.bg_color = col
	_flat.set_corner_radius_all(int(minf(radius, minf(rc.size.x, rc.size.y) * 0.5)))
	_flat.corner_detail = 10
	_flat.set_border_width_all(int(edge))
	_flat.border_color = edge_col
	_flat.shadow_size = int(glow)
	_flat.shadow_color = Color(edge_col, 0.28 * edge_col.a)
	_flat.draw(get_canvas_item(), rc)


## The curtain while the pictures of the coming fight are unpacked: the place, the task and how far it is.
func _draw_loading() -> void:
	var a := _load_out
	draw_rect(whole(), Color(0.05, 0.025, 0.11, a))
	var pic: Texture2D = _bg_tex("res://assets/world/thumb_%s.webp" % main.bg) if ResourceLoader.exists("res://assets/world/thumb_%s.webp" % main.bg) else null
	if pic != null:
		var full := whole()
		var sz := pic.get_size() * maxf(full.size.x / pic.get_width(), full.size.y / pic.get_height())
		draw_texture_rect(pic, Rect2(full.get_center() - sz * 0.5, sz), false, Color(0.55, 0.5, 0.7, 0.4 * a))
	if main.stage.m.has("hunt") and main.game_mode != "coop":
		screens.board.approach(a)
		return
	_text(main.place_title(), Vector2(640, 128), 56, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER)
	_fit(main.task_text(), Vector2(640, 178), 27, 1000, Color(1.0, 0.86, 0.5, a))
	draw_ring(Vector2(640, 388), 350.0, main.load_share(), a)
	_text(Words.t("ЗАГРУЗКА") + "  %d%%" % int(main.load_share() * 100.0), Vector2(640, 622), 30, Color(1.0, 0.82, 0.23, a), HORIZONTAL_ALIGNMENT_CENTER)


## Our loading ring (tools/make_loader.py): slime fills the groove of a stone ring, a dead skull inside gnashes its teeth.
## The page shows the same one while the game itself is loaded (src/web/loader.html).
func draw_ring(c: Vector2, side: float, share: float, a := 1.0, on: CanvasItem = self, base := _base()) -> void:
	if _ring.is_empty():
		_ring = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/loader.json"))
	var r: float = side * _ring.radius
	var w: float = side * _ring.band
	var from := -PI * 0.5
	var to := from + TAU * clampf(share, 0.0, 1.0)
	on.draw_circle(c, r + w * 0.5, Color(0.04, 0.016, 0.08, a))
	if share > 0.004:
		on.draw_arc(c, r, from, to, 96, Color(0.2, 0.52, 0.08, a), w, true)
		on.draw_arc(c, r, from, to, 96, Color(0.44, 0.91, 0.18, a), w * 0.72, true)
		on.draw_arc(c, r + w * 0.18, from, to, 96, Color(0.85, 1.0, 0.55, a * 0.8), w * 0.13, true)
		for i in range(9):                              # bubbles run along with the slime
			var at := from + fposmod(i * 0.77 + _t * 0.5, TAU)
			if at < to - 0.05:
				on.draw_circle(c + Vector2.from_angle(at) * (r + w * 0.22 * sin(i * 2.4 + _t * 2.0)), w * (0.08 + 0.05 * (i % 3)), Color(0.9, 1.0, 0.7, a * 0.7))
		on.draw_circle(c + Vector2.from_angle(to) * r, w * (0.42 + 0.06 * sin(_t * 9.0)), Color(0.62, 1.0, 0.32, a))
	var box := Rect2(c - Vector2.ONE * side * 0.5, Vector2.ONE * side)
	on.draw_texture_rect(_bg_tex("res://assets/ui/load/ring.webp"), box, false, Color(1, 1, 1, a))
	var bite := maxf(0.0, sin(_t * 8.4)) * 0.05
	on.draw_set_transform_matrix(base * Transform2D(0.08 * sin(_t * 4.2), c))
	for part in ["jaw", "skull"]:
		var q: Array = _ring[part]
		var at := Vector2(q[0] - 0.5, q[1] - 0.5 + (bite if part == "jaw" else -bite * 0.3)) * side
		on.draw_texture_rect(_bg_tex("res://assets/ui/load/%s.webp" % part), Rect2(at, Vector2(q[2], q[3]) * side), false, Color(1, 1, 1, a))
	on.draw_set_transform_matrix(base)


## Darkens the whole screen behind a window.
func _veil(a: float) -> void:
	draw_rect(Rect2(-900, -400, 3080, 1520), Color(0.035, 0.015, 0.08, a))


## A bar in a rounded frame; `lag` is the pale part that follows behind.
func _gauge(rc: Rect2, f: float, col: Color, lag := 0.0) -> void:
	_pill(rc.grow(-5.0), Color(0.08, 0.05, 0.17))
	var inner := rc.grow(-6.5)
	if lag > f:
		_pill(Rect2(inner.position, Vector2(maxf(inner.size.y, inner.size.x * lag), inner.size.y)), Color(1.0, 0.86, 0.7, 0.9))
	if f > 0.0:
		_pill(Rect2(inner.position, Vector2(maxf(inner.size.y, inner.size.x * f), inner.size.y)), col.darkened(0.25))
		_pill(Rect2(inner.position, Vector2(maxf(inner.size.y, inner.size.x * f), inner.size.y * 0.8)), col)
		_pill(Rect2(inner.position + Vector2(7, 3), Vector2(maxf(4.0, inner.size.x * f - 14.0), inner.size.y * 0.24)), Color(1, 1, 1, 0.38))
	_frame("bar", rc)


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
	if id in main.THROWN:
		tex = _bg_tex("res://assets/sprites/%s.png" % ("weapons/cryo" if id == "cryo" else "props/grenade"))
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
	_note(id, tex, Transform2D(-PI / 2.0 if turned else 0.0, Vector2(k, k), 0.0, c))
	draw_set_transform_matrix(_base() * Transform2D(0.0, c + Vector2(0, 2.5 * sin(_t * 2.1 + seed_t))) * Transform2D((-PI / 2.0 if turned else 0.0) + sway, Vector2(k, k), 0.0, Vector2.ZERO))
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
	if audit_on:
		audit.append(["icon", who, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)])
	draw_colored_polygon(pts, tint, uvs, _bg_tex(FACES + who + ".png"))
	draw_arc(c, r, 0.0, TAU, 40, Color(0.04, 0.02, 0.03), 7.0)
	draw_arc(c, r, 0.0, TAU, 40, Color(0.96, 0.9, 0.92), 3.5)


var _seen_part := {}

## Writes down what a picture drawn about the middle of `at` really covers, its clear margins left out (only for the check).
func _note(id: String, tex: Texture2D, at: Transform2D) -> void:
	if not audit_on:
		return
	if not _seen_part.has(tex):
		var im := tex.get_image()
		if im.is_compressed():
			im.decompress()
		_seen_part[tex] = Rect2(im.get_used_rect())
	audit.append(["icon", id, at * Rect2(_seen_part[tex].position - tex.get_size() * 0.5, _seen_part[tex].size)])


## The same for a picture laid over `rc`.
func _note_in(id: String, tex: Texture2D, rc: Rect2) -> void:
	_note(id, tex, Transform2D(0.0, rc.size / tex.get_size(), 0.0, rc.get_center()))


## Words and icons that stick out of the frame they lie in, by more than `slack` px: ["text", name, frame, how far].
func spills(slack := 1.0) -> Array:
	var out: Array = []
	for i in range(audit.size()):
		var a: Array = audit[i]
		if a[0] != "text" and a[0] != "icon" or a[2].size.x < 2.0:
			continue
		for j in range(i - 1, -1, -1):                 # the frame on top of which it lies
			var b: Array = audit[j]
			if b[0] in ["text", "icon"] or not b[2].has_point(a[2].get_center()):
				continue
			var q: Rect2 = b[2]
			var far := maxf(maxf(q.position.x - a[2].position.x, a[2].end.x - q.end.x), maxf(q.position.y - a[2].position.y, a[2].end.y - q.end.y))
			if b[0] == "disc":                         # the ring is a circle: the corners of the word count
				var rad := q.size.x * 0.5
				far = -rad
				for c: Vector2 in [a[2].position, a[2].end, Vector2(a[2].position.x, a[2].end.y), Vector2(a[2].end.x, a[2].position.y)]:
					far = maxf(far, (c - q.get_center()).length() - rad * (0.86 if a[0] == "text" else 1.1))
			var edge := 0.0 if b[0] == "disc" else minf(5.0, q.size.x * 0.1) if b[1] == "pill" else minf(12.0, q.size.x * 0.1)
			if a[0] == "icon" and b[0] == "box" and b[1] != "pill":      # a picture also keeps off the rim above and below
				far = maxf(far, maxf(q.position.y - a[2].position.y, a[2].end.y - q.end.y) + minf(8.0, q.size.y * 0.1))
			if maxf(q.position.x + edge - a[2].position.x, a[2].end.x - q.end.x + edge) > slack or far > slack:
				out.append([a[0], a[1], b[1], snappedf(far, 0.1), a[2]])
			break
	return out


## An icon from the generated set, `r` = half its height.
func _icon(id: String, c: Vector2, r: float, col := Color.WHITE) -> void:
	_note(id, _bg_tex(ICONS + id + ".png"), Transform2D(0.0, Vector2(r, r) * 2.0 / _bg_tex(ICONS + id + ".png").get_size(), 0.0, c))
	draw_texture_rect(_bg_tex(ICONS + id + ".png"), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, col)


func _arrow(c: Vector2, r: float, side: float, a := 1.0) -> void:
	draw_texture_rect(_bg_tex(ICONS + "play.png"), Rect2(c - Vector2(r, r), Vector2(r * 2.0 * side, r * 2.0)), false, Color(1, 1, 1, a))


func _shield(c: Vector2, r: float) -> void:
	_icon("armor", c, r * 1.15)


func _coin(c: Vector2, r: float) -> void:
	if audit_on:
		audit.append(["icon", "coin", Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)])
	draw_texture_rect(_bg_tex("res://assets/sprites/props/coin.png"), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false)


func _text(s: String, pos: Vector2, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, _unused := -1.0) -> void:
	# centered and right-aligned text: pos.x is the middle (or the right edge); draw in a wide box around it
	var f := font
	var x := pos.x
	var w := -1.0
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x = pos.x - 1000.0
		w = 2000.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x = pos.x - 2000.0
		w = 2000.0
	var p := Vector2(x, pos.y)
	if audit_on:
		var wide := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var from := pos.x - (0.0 if align == HORIZONTAL_ALIGNMENT_LEFT else wide * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else wide)
		audit.append(["text", s, Rect2(from, pos.y - size * 0.72, wide, size * 0.72)])
	draw_string_outline(f, p, s, align, w, size, maxi(4, size / 5), Color(0.04, 0.02, 0.03))
	draw_string(f, p, s, align, w, size, col)


func _draw() -> void:
	if main == null:
		return
	_draw_screen()
	_sx = 0.0
	_pop()
	if main.mode == "play" and _load_out > 0.0:
		_draw_loading()
		return
	if _scr_t < 0.22 and main.mode != "pause" and main.mode != "perk":
		_veil(1.0 - _scr_t / 0.22)


func _draw_screen() -> void:
	audit.clear()
	_sx = 0.0
	_fit_view()
	draw_set_transform_matrix(_base())
	if main.mode in main.MENUS:
		screens.draw()
		return
	if main.mode == "howto":
		_draw_howto()
		return
	if main.mode == "loadout":
		_draw_loadout()
		return
	if main.royale.on() or main.game_mode == "royale":
		screens.royal.hud()
		_draw_danger(clampf(main.hp / main.hp_max, 0.0, 1.0))
		_draw_buttons()
		return
	_sx = -_ox * 0.85
	_pop()
	# health bar: round hero portrait + slanted bar (arcade HUD layout)
	var frac := clampf(main.hp / main.hp_max, 0.0, 1.0)
	var hp_bar := Rect2(62, 8, 312, 60)
	_gauge(hp_bar, frac, Color(0.88, 0.14, 0.18).lerp(Color(1.0, 0.55, 0.5), 0.5 + 0.5 * sin(_t * 9.0) if frac < 0.35 else 0.0), _lag_hp)
	if frac > 0.3:
		_glint(Rect2(77, 21, 282.0 * frac, 34), 0.0, 4.5)
	var jig := Vector2(sin(_t * 70.0), cos(_t * 57.0)) * 5.0 * _hurt
	_face(my_face(), Vector2(50, 50) + jig, 39.0, Color.WHITE.lerp(Color(1.0, 0.35, 0.35), _hurt))
	_text("HP %d" % ceili(maxf(main.hp, 0.0)), Vector2(100, 46), 22, Color.WHITE)
	_coin(Vector2(36, 104), 15.0)
	_push(Vector2(60, 104), 1.0 + 0.35 * _coin_pop)
	_text(sum(main.coins), Vector2(56, 112), 26, Color(1.0, 0.82, 0.23))
	_pop()
	_icon("skull", Vector2(37, 147), 18)
	_gem(Vector2(35, 190), 12)
	_text(sum(main.gems), Vector2(56, 198), 24, Color(0.45, 0.8, 1.0))
	var kl := "%d/%d" % [main.kills, main.goal_target] if main.goal == "kills" else "%d" % main.kills
	_text(kl, Vector2(66, 156), 26, Color.WHITE)
	if main.combo > 1:
		var heat := clampf(main.combo / 20.0, 0.0, 1.0)
		var cc := Color(0.95, 0.12, 0.16).lerp(Color(1.0, 0.75, 0.15), heat)
		_push(Vector2(50, 268), 1.0 + 0.55 * _combo_pop + 0.04 * sin(_t * 8.0), -0.06 - 0.1 * _combo_pop)
		_text("%d" % main.combo, Vector2(24, 268), 54, cc)
		_text(Words.t("КОМБО"), Vector2(24, 298), 30, cc)
		_pop()
		_pill(Rect2(24, 306, 120.0 * clampf(main.combo_t / main.tuning.combo_window, 0.0, 1.0), 7), cc)
	_sx = _ox * 0.85
	_pop()
	_draw_weapon_slot()
	_sx = 0.0
	_pop()
	var clock: float = main.stage.clock()                # counts down where there is a limit, and beats red at the end
	var hot: bool = clock >= 0.0 and clock < 15.0
	var secs := int(main.play_time) if clock < 0.0 else ceili(clock)
	if main.hunt.on():
		screens.board.hud()
	else:
		_push(Vector2(640, 34), 1.0 + (0.14 * maxf(0.0, 1.0 - fposmod(-clock, 1.0) * 3.0) if hot else 0.0))
		_text("%d:%02d" % [secs / 60, secs % 60], Vector2(640, 44), 32 if clock < 0.0 else 38, Color(1.0, 0.3, 0.3) if hot else (Color.WHITE if clock < 0.0 else Color(1.0, 0.85, 0.4)), HORIZONTAL_ALIGNMENT_CENTER)
		_pop()
	var wlabel := ""
	if main.hunt.on():
		pass
	elif main.goal == "reach":
		wlabel = ""
		_draw_road()
	elif main.game_mode == "timed":
		wlabel = Words.t("Осталось %d с · убито %d") % [maxi(0, int(ceil(main.goal_target - main.play_time))), main.kills]
	elif main.goal == "survive":
		wlabel = Words.t("Продержись: ещё %d с") % maxi(0, int(ceil(main.goal_target - main.play_time)))
	elif main.goal == "collect":
		wlabel = Words.t("Собрано %d/%d") % [main.stage.got, main.goal_target]
	elif main.goal == "kills":
		wlabel = Words.t("Убито %d/%d") % [main.kills, main.goal_target]
	else:
		wlabel = "%s %d/%d" % [Words.t("Схватка") if main.game_mode == "bosses" else Words.t("Волна"), maxi(1, mini(main.wave, main.cur_waves.size())), main.cur_waves.size()]
	_text(wlabel, Vector2(640, 76), 22, Color(1.0, 0.6, 0.69), HORIZONTAL_ALIGNMENT_CENTER)
	_draw_wards()
	for e in main.enemies:
		if (main.is_boss(e.kind) or e.get("marked", false)) and not main.hunt.on():
			_gauge(Rect2(330, 88, 620, 48), clampf(e.hp / e.hpmax, 0.0, 1.0), Color(0.78, 0.1, 0.55))
			if main.is_boss(e.kind):
				_face(e.kind, Vector2(330, 112), 34.0)
			else:
				_disc("disc_red", Vector2(330, 112), 34.0)
				_icon("crit", Vector2(330, 112), 22)
			var called: String = Words.t("ТРЕТЬЯ") if e.kind == "third" else Words.t("ОТРОСТОК")
			_text(main.stage.m.get("boss_name", called), Vector2(640, 119), 20, Color(1.0, 0.75, 0.88), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	if main.gear.riding():
		_draw_mech()
	# banners
	if main.mode == "play" and main.phase == "banner":
		var boss_next: bool
		if main.endless():
			boss_next = (main.wave + 1) % int(main.tuning.rogue.boss_every) == 0
		else:
			boss_next = main.wave < main.cur_waves.size() and (main.cur_waves[main.wave].has("boss") or main.cur_waves[main.wave].has("foe") or main.cur_waves[main.wave].has("third"))
		var first: bool = main.wave == 0 and main.game_mode == "campaign"
		var call: String = main.Stage.call_out(main.stage.m) if first or main.flows() else ""
		if call == "" and main.flows():
			call = Words.t("ПРОДЕРЖИСЬ!")
		if boss_next:
			call = Words.t("БОСС") if main.stage.m.get("boss_name", "") == "" else String(main.stage.m.boss_name)
		_banner(call if call != "" else Words.t("ВОЛНА %d") % (main.wave + 1), Color(1.0, 0.29, 0.42), 76, 2.2 - main.phase_t, main.phase_t)
		if main.wave == 0:                              # the story's own line of this stage
			var line: String = String(main.stage.m.get("brief", "")) if first else ""
			_fit(line if line != "" else Words.t("Держи комбо. Не теряй здоровье."), Vector2(640, 306), 27, 1000, Color(1, 1, 1, clampf((1.9 - main.phase_t) * 3.0, 0.0, 1.0) * clampf(main.phase_t * 4.0, 0.0, 1.0)))
	elif main.mode == "play" and main.phase == "gap":
		_banner(Words.t("Волна отбита!"), Color(0.42, 1.0, 0.6), 56, 2.4 - main.phase_t, main.phase_t)
	elif main.mode == "play" and main.flows() and main.tide.k == "horde" and main.tide.age < 1.5:
		_banner(Words.t("ОРДА!"), Color(1.0, 0.5, 0.2), 60, main.tide.age, 1.5 - main.tide.age)
	elif main.mode == "over" or main.mode == "win":
		_draw_results()
	if main.mode == "play":
		_draw_danger(frac)
		_draw_radio()
		_draw_cut()
	if main.mode == "perk":
		_draw_perks()
		return
	_draw_buttons()


func _draw_buttons() -> void:
	if main.mode == "pause":
		_veil(0.7)
		_frame("panel", Rect2(380, 96, 520, 490))
		_text(Words.t("ПАУЗА"), Vector2(640, 212), 70, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	# buttons
	var L := _layout()
	for n in L:
		var b: Dictionary = L[n]
		var on: bool = _down.get(n, false)
		if b.get("hidden", false):
			continue
		if b.has("rect"):
			_draw_rect_button(n, b, on)
			continue
		var near: float = (main.cam.unproject_position(Vector3(main.hero_x, 1.3, 0.0)) - _at).x / _k
		var fade := lerpf(0.34, 1.0, clampf((absf(near - b.c.x) - b.r - 30.0) / 70.0, 0.0, 1.0))   # never hides the hero
		_push(b.c, _btn_scale(n) * (1.0 + 0.05 * sin(_t * 9.0) if n == "rage" and main.rage >= 1.0 or n == "ability" and main.gear.charge >= 1.0 else 1.0))
		var lit := (0.55 if on else 0.3) * fade
		_disc("ring", b.c, b.r, Color(1, 1, 1, 0.92 * fade))
		Living.spot(self, b.c, b.r * 0.79, Color(b.col.r, b.col.g, b.col.b, lit + 0.3 * fade if n in ["fire", "rjump", "rdash"] else lit))
		if b.has("arrow"):
			_arrow(b.c, b.r * 0.42, b.arrow, fade)
		elif b.has("icon"):
			_icon(b.icon, b.c + Vector2(0, -b.r * 0.2), b.r * 0.47, Color(1, 1, 1, fade) if n != "rage" or main.rage >= 1.0 or main.rage_t > 0.0 else Color(0.5, 0.55, 0.6, fade))
			_fit(b.label, b.c + Vector2(0, b.r * 0.52), int(b.r * 0.3), b.r * 1.12, Color(1, 1, 1, fade))
		else:
			_text(b.label, b.c + Vector2(0, 10), int(b.r * 0.42), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		if n == "dash" and main.gear.riding():
			var wait: float = main.gear.mech.rocket / float(main.gear.d.list.mech.rocket.cd)
			if wait > 0.0:
				Living.spot(self, b.c, b.r, Color(0.02, 0.05, 0.08, 0.55))
				draw_arc(b.c, b.r - 5, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - wait), 40, Color(1.0, 0.55, 0.3), 7.0)
		elif n == "ability":
			var full: float = main.gear.left() if main.gear.busy() else main.gear.charge
			if not main.gear.busy() and full < 1.0:
				Living.spot(self, b.c, b.r * 0.86, Color(0.02, 0.03, 0.1, 0.4))
			if full > 0.01:
				draw_arc(b.c, b.r - 5, -PI * 0.5, -PI * 0.5 + TAU * full, 44, Color(0.35, 0.8, 1.0) if full < 1.0 or main.gear.busy() else Color(0.75, 1.0, 1.0), 7.0)
			if full >= 1.0 and not main.gear.busy():   # it calls to be pressed
				draw_arc(b.c, b.r + 4.0 + 9.0 * fposmod(_t * 1.2, 1.0), 0.0, TAU, 44, Color(0.5, 0.95, 1.0, 1.0 - fposmod(_t * 1.2, 1.0)), 5.0)
		elif b.get("wait", 0.0) > 0.0:
			Living.spot(self, b.c, b.r, Color(0.02, 0.05, 0.08, 0.55))
			draw_arc(b.c, b.r - 5, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - clampf(b.wait, 0.0, 1.0)), 40, Color(0.6, 1.0, 1.0), 7.0)
		elif n == "dash" and main.dash_cd > 0.0:       # the ring fills up again
			Living.spot(self, b.c, b.r, Color(0.02, 0.05, 0.08, 0.55))
			draw_arc(b.c, b.r - 5, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - clampf(main.dash_cd / main.dash_cd_full(), 0.0, 1.0)), 40, Color(0.6, 1.0, 1.0), 7.0)
		if b.get("call", false) and b.get("wait", 0.0) <= 0.0:
			for i in range(2):
				var t := fposmod(_t * 1.2 + i * 0.5, 1.0)
				draw_arc(b.c, b.r + 2.0 + 20.0 * t, 0.0, TAU, 44, Color(b.col, 1.0 - t), 7.0)
		if n == "rage":
			var full: float = main.rage_t / float(main.meta.d.rage.time) if main.rage_t > 0.0 else main.rage
			if full > 0.01:
				draw_arc(b.c, b.r - 5, -PI * 0.5, -PI * 0.5 + TAU * full, 40, Color(1.0, 0.55, 0.12) if main.rage < 1.0 else Color(1.0, 0.9, 0.3), 7.0)
		if n == "fire" and main.reload_t > 0.0:
			var u: float = 1.0 - main.reload_t / main.reload_d
			draw_arc(b.c, b.r - 8, -PI * 0.5, -PI * 0.5 + TAU * u, 48, Color(1.0, 0.82, 0.23), 10.0)
		_pop()
	if not touch_seen and main.mode == "play" and main.game_mode != "royale" and not main.hunt.on() and main.radio_t <= 0.0:
		if not DisplayServer.is_touchscreen_available():
			_text(Words.t("A/D: ход · J/Пробел: огонь · K: рывок · 1-3: слоты"), Vector2(640, 158), 16, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_CENTER, 0.0)


## The robot instead of the pockets: how much it still bears and how long it stays.
func _draw_mech() -> void:
	var m: Dictionary = main.gear.mech
	var f: float = clampf(m.hp / m.hpmax, 0.0, 1.0)
	var r := Rect2(446, 642, 388, 62)
	_gauge(r, f, Color(0.15, 0.6, 1.0) if f > 0.3 else Color(1.0, 0.3, 0.2))
	_text(Words.t("МАМОНТ  %d") % ceili(maxf(m.hp, 0.0)), Vector2(650, 681), 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var c := Vector2(446, 673)
	var last: bool = m.t < 10.0
	_disc("disc_red" if last else "disc_blue", c, 40.0)
	draw_arc(c, 40.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(m.t / m.full, 0.0, 1.0), 44, Color(1.0, 0.45, 0.35) if last else Color(0.6, 0.95, 1.0), 6.0)
	_push(c, 1.0 + (0.16 * maxf(0.0, 1.0 - fposmod(-m.t, 1.0) * 3.0) if last else 0.0))
	_text(str(ceili(m.t)), c + Vector2(0, 11), 31, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_pop()


## The way to the plane: a bar with the hero on it and the metres left in big figures.
func _draw_road() -> void:
	var full: float = main.finish_x() - 5.0
	var u := clampf((main.hero_x - 5.0) / full, 0.0, 1.0)
	var bar := Rect2(474, 62, 332, 30)
	_gauge(bar, u, Color(0.3, 0.85, 0.5))
	var ride: bool = main.rule() == "ride"
	var marks: Array = range(1, int(full / 20.0) + 1).map(func(i: int) -> float: return i * 20.0)
	if ride:                                     # the gangways between the carriages
		var cars: Dictionary = main.Place3D.places()[main.bg].cars
		marks = range(int(main.carriage()[1]) - 1).map(func(i: int) -> float: return float(cars.first) + i * (float(cars.len) + float(cars.gap)) - 5.0)
	for m in marks:
		_pill(Rect2(bar.position.x + 10 + (bar.size.x - 20) * m / full, 70, 3, 14), Color(1, 1, 1, 0.45))
	var aim := HeroCast.picture("res://assets/sprites/stage/%s.png" % ("door" if ride else "plane"))
	var ph := 58.0 if ride else 46.0
	draw_texture_rect(aim, Rect2(bar.end.x + 2, 77 - ph * 0.5 if ride else 77 - ph * 0.62 + 2.0 * sin(_t * 3.0), ph * aim.get_width() / aim.get_height(), ph), false)
	_face(my_face(), Vector2(bar.position.x + 10 + (bar.size.x - 20) * u, 77), 21.0)
	var left: int = main.metres_left()
	if main.lift_t >= 0.0:
		_banner(Words.t("СТАНЦИЯ!") if ride else Words.t("ВЗЛЁТ!"), Color(0.5, 1.0, 0.65), 76, (2.4 if ride else 2.8) - main.lift_t, main.lift_t)
		return
	_push(Vector2(640, 128), 1.0 + (0.08 * absf(sin(_t * 6.0)) if left <= 20 else 0.0))
	_text(Words.t("%d м") % left if left > 0 else (Words.t("НА ВЫХОД!") if ride else Words.t("В САМОЛЁТ!")), Vector2(640, 134), 36, Color(0.5, 1.0, 0.65) if left <= 20 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_pop()


## Health of those who are being protected.
func _draw_wards() -> void:
	if main.coop.active():
		var row := 0
		for m in main.coop.crew():
			if m.has("node"):
				_draw_mate(m, row)
				row += 1
	if not main.friend.is_empty():
		var f: float = main.friend.hp / main.friend.hpmax
		_sx = -_ox * 0.85
		_pop()
		_gauge(Rect2(148, 78, 226, 44), f, Color(1.0, 0.72, 0.15) if f > 0.35 else Color(1.0, 0.3, 0.2))
		_face("survivor", Vector2(140, 100), 27.0, Color.WHITE.lerp(Color(1.0, 0.35, 0.35), clampf(main.friend.flash * 2.0, 0.0, 1.0)))
		_text(Words.t("АЛИСА"), Vector2(180, 107), 18, Color.WHITE)
		_sx = 0.0
		_pop()
		var at: Vector2 = (main.cam.unproject_position(Vector3(main.friend.x, 3.0, 0.0)) - _at) / _k
		_pill(Rect2(at.x - 41, at.y - 4, 82, 12), Color(0.05, 0.02, 0.1, 0.85))
		_pill(Rect2(at.x - 39, at.y - 2, 78.0 * f, 8), Color(0.4, 1.0, 0.5) if f > 0.35 else Color(1.0, 0.3, 0.2))
	if not main.camp.is_empty():
		var f: float = main.camp.hp / main.camp.hpmax
		_push(Vector2(640, 110), 1.0 + 0.04 * main.camp.flash)
		_gauge(Rect2(470, 88, 340, 44), f, Color(0.3, 0.8, 0.5) if f > 0.35 else Color(1.0, 0.3, 0.2))
		_text(Words.t("ЛАГЕРЬ %d%%") % ceili(f * 100.0), Vector2(640, 117), 19, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		_pop()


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
			sub = Words.t(ITEM_SUB[item]) if main.is_owned(item) else Words.t("закрыто (арсенал)")
		else:
			chosen = main.sel == item
			if item in main.GUNS:
				var a: int = main.ammo.get(item, -1)
				sub = "∞" if a < 0 else str(a)
			elif item in main.THROWN:
				sub = "x%d" % main.thrown_left(item)
			elif item == "katana":
				sub = ""
	var ready: bool = n in MAIN_BUTTONS and (n != "go" or main.loadout.size() > 0)
	var kind := "grey"
	if item != "":
		kind = "slot_on" if chosen else "slot"
	elif b.has("kind"):
		kind = b.kind
	elif n in MAIN_BUTTONS:
		kind = "red"
	_frame(kind, r, Color.WHITE.darkened(0.5 if b.get("off", false) else 0.45 if n in MAIN_BUTTONS and not ready else (0.18 if on else 0.0)))
	if ready or kind == "gold" and not b.get("off", false) and r.size.x > 150.0:
		_glint(r.grow(-14.0))
	var big: int = b.get("size", 32)
	var mid := r.get_center().x
	if item != "" and main.mode == "loadout":
		var open: bool = main.is_owned(item)
		_pic(item, r.position + Vector2(r.size.x * 0.5, 45), Vector2(146, 50), Color.WHITE if open else Color(0.44, 0.54, 0.56), r.position.x)
		_push(r.get_center(), zoom)
		_fit(b.label, Vector2(mid, r.position.y + 96), 28, r.size.x - 44.0, Color.WHITE)
		_fit(Words.t("ВЗЯТО") if chosen else sub, Vector2(mid, r.position.y + 124), 20 if chosen else 16, r.size.x - 66.0, Color(1.0, 0.82, 0.23) if chosen else Color(1, 1, 1, 0.75))
	elif item != "":
		_pic(item, r.position + Vector2(r.size.x * 0.5, 34 if sub != "" else r.size.y * 0.5), Vector2(118, 42), Color.WHITE, r.position.x)
		_push(r.get_center(), zoom)
		_text(sub, Vector2(r.end.x - 20, r.end.y - 16), 17, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
	elif b.has("arrow"):
		_arrow(r.get_center(), r.size.y * 0.3, b.arrow)
	elif b.has("ability"):
		_icon("ab_" + b.ability, r.position + Vector2(48, r.size.y * 0.5), 29)
		_fit(Words.t("УР. %d") % main.gear.level(b.ability), r.position + Vector2(104, r.size.y * 0.5 + 8), 20, 58, Color.WHITE)
	elif b.has("icon"):
		_icon(b.icon, r.get_center(), r.size.y * 0.27)
	else:
		var ic: String = b.get("ic", BUTTON_ICONS.get(n, ""))
		var room := r.size.x - minf(76.0, r.size.x * 0.3) - (minf(r.size.y * 0.3, 26.0) * 2.0 + 6.0 if ic != "" else 0.0)
		while big > 13 and font.get_string_size(b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > room:
			big -= 1
		if ic != "":                                 # the icon and the words are centred together
			var wide: float = font.get_string_size(b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
			var ir := minf(r.size.y * 0.3, 26.0)
			_icon(ic, Vector2(mid - wide * 0.5 - 6.0, r.get_center().y), ir)
			mid += ir + 2.0
		_text(b.label, Vector2(mid, r.position.y + r.size.y * 0.5 + big * 0.35), big, Color(1, 1, 1, 0.5) if b.get("off", false) else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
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
	while size > 30 and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 1040.0:
		size -= 2
	_text(s, Vector2(640, 250), size, Color(col, a), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_pop()


## Red edges: a blink when hit, a slow heartbeat when nearly dead.
func _draw_danger(frac: float) -> void:
	var a := _hurt * 0.5
	if frac < 0.35 and frac > 0.0:
		a = maxf(a, 0.22 + 0.2 * pow(absf(sin(_t * 3.4)), 6.0))
	var still: float = clampf(main.gear.frozen * 1.5, 0.0, 1.0)
	if still > 0.0:                               # the time stands: a cold violet veil with a bright rim
		draw_rect(whole(), Color(0.3, 0.2, 0.75, 0.2 * still))
		draw_texture_rect(_rim(), whole(), false, Color(0.62, 0.45, 1.0, 0.42 * still))
	if a > 0.01:
		draw_texture_rect(_rim(), whole(), false, Color(0.85, 0.0, 0.08, minf(1.0, a * 1.5)))


## One soft oval frame: clear in the middle, full in the corners.
func _rim() -> Texture2D:
	if _edge == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.6, 0.8, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 0.34), Color.WHITE])
		_edge = GradientTexture2D.new()
		_edge.gradient = g
		_edge.fill = GradientTexture2D.FILL_RADIAL
		_edge.fill_from = Vector2(0.5, 0.5)
		_edge.fill_to = Vector2(1.16, 0.5)
		_edge.width = 256
		_edge.height = 128
	return _edge


## A star, dark until it is earned.
func _star(c: Vector2, r: float, on: bool) -> void:
	_icon("star", c, r * 1.15, Color.WHITE if on else Color(0.1, 0.16, 0.18, 0.9))


var _bg_cache := {}


## Lets go of the big pictures of the menus before a fight; what the fight shows is loaded again behind the curtain.
func free_pictures() -> void:
	_bg_cache.clear()


func _bg_tex(path: String) -> Texture2D:
	if not _bg_cache.has(path):
		_bg_cache[path] = load(path)
	return _bg_cache[path]


## A picture that may not exist (yet): null then.
func _maybe(path: String) -> Texture2D:
	if not _bg_cache.has(path) and not ResourceLoader.exists(path):
		_bg_cache[path] = null
	return _bg_tex(path)


## One centred line that shrinks until it fits into `room` px.
func _fit(s: String, c: Vector2, size: int, room: float, col: Color) -> void:
	while size > 9 and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > room:
		size -= 1
	_text(s, c, size, col, HORIZONTAL_ALIGNMENT_CENTER)


## The same, from the left end.
func _fit_left(s: String, at: Vector2, size: int, room: float, col: Color) -> void:
	while size > 9 and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > room:
		size -= 1
	_text(s, at, size, col)


## Text wrapped into a box, in the plain font that reads better in long lines.
func _para(s: String, rc: Rect2, size: int, col: Color, middle := false) -> void:
	var f := ThemeDB.fallback_font
	var al := HORIZONTAL_ALIGNMENT_CENTER if middle else HORIZONTAL_ALIGNMENT_LEFT
	while size > 13 and f.get_multiline_string_size(s, al, rc.size.x, size).y > rc.size.y:
		size -= 1
	var p := rc.position + Vector2(0, f.get_ascent(size))
	draw_multiline_string_outline(f, p, s, al, rc.size.x, size, -1, 5, Color(0.02, 0.03, 0.04))
	draw_multiline_string(f, p, s, al, rc.size.x, size, -1, col)
	if audit_on:
		audit.append(["text", s, Rect2(rc.position, Vector2(rc.size.x, f.get_multiline_string_size(s, al, rc.size.x, size).y))])


## A dark rounded plate with a glowing edge: the names on the world map.
func _plate(r: Rect2, col: Color, on: bool) -> void:
	_pill(r.grow(3.0), Color(0.04, 0.02, 0.09), 999.0, 0.0, col, (10.0 + 4.0 * sin(_t * 4.0)) if on else 0.0)
	_pill(r, Color(0.11, 0.07, 0.23, 0.97), 999.0, 4.0, col)
	_pill(Rect2(r.position + Vector2(r.size.y * 0.5, 7), Vector2(r.size.x - r.size.y, 4)), Color(1, 1, 1, 0.13))


## The outline of a flat ring lying on the ground.
func _oval(c: Vector2, half: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(29):
		pts.append(c + Vector2.from_angle(i * TAU / 28.0) * half)
	draw_polyline(pts, col, 3.0)


## The portrait of the hero in one of his outfits.
func _dye_face(id: String, c: Vector2, r: float) -> void:
	_face(id if _maybe(FACES + id + ".png") != null else "hero", c, r)


## Is there a portrait of this name: one of ours or an uploaded one?
func has_face(id: String) -> bool:
	return id != "" and _maybe(FACES + id + ".png") != null


## Puts an uploaded portrait among ours.
func add_face(id: String, t: Texture2D) -> void:
	_bg_cache[FACES + id + ".png"] = t


## My portrait everywhere: the one picked in the profile, else the chosen hero in what he wears.
func my_face() -> String:
	if has_face(main.meta.s.avatar):
		return main.meta.s.avatar
	var h: Dictionary = main.meta.hero()
	var id: String = main.costume()
	if id == "":
		id = h.id
	return id if _maybe(FACES + id + ".png") != null else "hero"


## A picture over the whole phone that drifts a little; false when there is none.
func _scenery(path: String) -> bool:
	var t: Texture2D = _maybe(path)
	if t == null:
		return false
	var full := whole()
	var far := t.get_size() * maxf(full.size.x / t.get_width(), full.size.y / t.get_height()) * 1.04
	draw_texture_rect(t, Rect2(full.get_center() - far * 0.5 + Vector2(sin(_t * 0.15), cos(_t * 0.11)) * 0.45 * (far - full.size), far), false)
	return true


## A part of a picture that fills `rc`, with round corners.
func _crop(t: Texture2D, rc: Rect2, at := 0.5, radius := 18.0, down := 0.5) -> void:
	if minf(rc.size.x, rc.size.y) < 4.0:                # still growing out of nothing
		return
	radius = minf(radius, minf(rc.size.x, rc.size.y) * 0.49)
	var k := maxf(rc.size.x / t.get_width(), rc.size.y / t.get_height())
	var sz := rc.size / k
	var src := Rect2(Vector2((t.get_width() - sz.x) * at, (t.get_height() - sz.y) * down), sz)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var mid := rc.size * 0.5 - Vector2(radius, radius)
	for q in range(4):
		for i in range(7):
			var v := Vector2.from_angle((q + i / 6.0) * PI * 0.5) * radius
			var p := mid * Vector2(1.0 if q in [0, 3] else -1.0, 1.0 if q < 2 else -1.0) + v + rc.size * 0.5
			pts.append(rc.position + p)
			uvs.append((src.position + p / k) / t.get_size())
	draw_colored_polygon(pts, Color.WHITE, uvs, t)


## The slowly panning picture of a place.
func _thumb(place: String, rc: Rect2, i := 0) -> void:
	_crop(_bg_tex("res://assets/world/thumb_%s.webp" % place), rc, 0.5 + 0.3 * sin(_t * 0.16 + i * 1.3))


var _cast := {}

## An enemy walking on the spot, `h` px tall, feet at `foot`; face -1 looks left.
func _walker(kind: String, foot: Vector2, h: float, face := 1.0, col := Color.WHITE, room := 9999.0) -> void:
	if _cast.is_empty():
		_cast = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/cast_enemies.json"))
	var d: Dictionary = _cast[kind]
	var f: Dictionary = d.walk[int(_t * 9.0) % d.walk.size()]
	var k: float = h / float(d.tall)
	var src := Rect2(f.rect[0], f.rect[1], f.rect[2], f.rect[3])
	var reach: float = d.walk.reduce(func(a: float, w: Dictionary) -> float: return maxf(a, maxf(w.at[0], w.rect[2] - w.at[0])), 1.0)
	if reach * k * 2.0 > room:                       # a long one is drawn smaller, all its steps alike
		k = room * 0.5 / reach
		foot.y -= (h - k * float(d.tall)) * 0.4
	draw_set_transform_matrix(_base() * Transform2D(0.0, foot) * Transform2D(0.0, Vector2(k * face, k), 0.0, Vector2.ZERO))
	draw_texture_rect_region(_bg_tex(main.EnemyCast.file(kind, "walk")), Rect2(-Vector2(f.at[0], f.at[1]), src.size), src, col)
	_pop()


func _draw_loadout() -> void:
	_veil(0.82)
	_text(Words.t("СНАРЯЖЕНИЕ"), Vector2(640, 100), 56, Color(1.0, 0.29, 0.42), HORIZONTAL_ALIGNMENT_CENTER)
	_text(Words.t("Выбери до %d предметов (%d/%d)") % [main.tuning.loadout_max, main.loadout.size(), main.tuning.loadout_max], Vector2(640, 156), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	var L := _layout()
	var order := 0
	for n in L:
		if _enter(order * 0.04) > 0.01:
			_draw_rect_button(n, L[n], _down.get(n, false), _enter(order * 0.04))
		order += 1
	if main.mod != "":
		var m: Dictionary = main.meta.d.mods[main.mod]
		_fit(Words.t("%s · награда +%d%%") % [m.about, int(float(m.reward) * 100.0)], Vector2(640, 556), 22, 1100, Color(0.85, 0.7, 1.0))


## Another player: his health under my own, an arrow when he is out of the picture, a call when he lies.
func _draw_mate(m: Dictionary, row: int) -> void:
	var c := Vector2(140 + row * 262, 100)
	var f: float = clampf(m.hp / m.hpmax, 0.0, 1.0)
	_sx = -_ox * 0.85
	_pop()
	var tin: bool = m.has("mech_body")
	if tin:                                           # he sits in the robot: its armour
		f = clampf(m.mech_body.hp, 0.0, 1.0)
	_gauge(Rect2(c.x + 8, 78, 226, 44), f, Color(0.2, 0.45, 1.0) if tin else Color(0.25, 0.75, 0.95) if f > 0.35 else Color(1.0, 0.3, 0.2))
	_face(main.coop.face_of(m), c, 27.0, Color(0.55, 0.55, 0.6) if m.down else Color.WHITE)
	_text(Words.t("НЕТ СВЯЗИ") if m.hush > 1.5 or m.away else main.coop.name_of(m).to_upper() if not m.down else Words.t("УПАЛ"), Vector2(c.x + 40, 107), 18, Color.WHITE)
	_sx = 0.0
	_pop()
	var at: Vector2 = (main.cam.unproject_position(Vector3(m.x, 2.5 if m.down else 3.1, 0.0)) - _at) / _k
	for who in main.coop.said:
		var mine: bool = who == main.coop.seat
		if not mine and who != m.seat or mine and row > 0:
			continue
		var x: float = main.hero_x if mine else float(m.x)
		var high := 3.4 if not (main.gear.riding() if mine else tin) else 5.0
		_bubble((main.cam.unproject_position(Vector3(x, high, 0.0)) - _at) / _k, main.coop.said[who][0], clampf(main.coop.said[who][1] * 4.0, 0.0, 1.0))
	var lo := -_ox + 60.0
	var hi := 1280.0 + _ox - 60.0
	if at.x < lo or at.x > hi:                        # out of the picture: his face at the edge
		c = Vector2(clampf(at.x, lo, hi), 330 + row * 84)
		var way := -1.0 if at.x < lo else 1.0
		_face(main.coop.face_of(m), c, 34.0, Color(1.0, 0.5, 0.5) if m.down else Color.WHITE)
		_arrow(c + Vector2(way * 50.0, 0), 15.0, way)
	elif m.down:
		_ring_call(at, m.help, Words.t("ОТБЕЙ ОТ ЗОМБИ!") if main.gnawed(m.x) else Words.t("ПОДНИМИ!"))
	if main.coop.down and row == 0:
		var me: Vector2 = (main.cam.unproject_position(Vector3(main.hero_x, 2.5, 0.0)) - _at) / _k
		_ring_call(me, main.coop.help, Words.t("ОТСТРЕЛИВАЙСЯ!") if main.gnawed(main.hero_x) else Words.t("ЖДИ НАПАРНИКА"))


## Words over a head.
func _bubble(c: Vector2, s: String, a: float) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 40.0
	c.x = clampf(c.x, -_ox + w * 0.5 + 10.0, 1280.0 + _ox - w * 0.5 - 10.0)
	c.y = maxf(c.y, 150.0)
	_pill(Rect2(c.x - w * 0.5, c.y - 46, w, 44), Color(0.97, 0.96, 1.0, 0.95 * a), 20.0, 4.0, Color(0.1, 0.06, 0.2, a))
	_text(s, c + Vector2(0, -15), 24, Color(0.1, 0.06, 0.2, a), HORIZONTAL_ALIGNMENT_CENTER, 0.0)


## The fight stands still until the line is whole again.
func _draw_cut() -> void:
	if not main.coop.frozen():
		return
	var mine: bool = main.coop.state == main.Coop.AGAIN
	_veil(0.55)
	_frame("panel", Rect2(320, 220, 640, 270))
	_fit(Words.t("СВЯЗЬ ПРЕРВАЛАСЬ") if mine else Words.t("НАПАРНИК ОТКЛЮЧИЛСЯ"), Vector2(640, 296), 38, 560, Color(1.0, 0.82, 0.23))
	_fit(Words.t("Возвращаю тебя в бой") if mine else Words.t("Ждём его, бой на паузе"), Vector2(640, 348), 25, 560, Color.WHITE)
	_text("%d" % main.coop.left_to_wait(), Vector2(640, 436), 60, Color(0.5, 1.0, 0.6), HORIZONTAL_ALIGNMENT_CENTER)


## Who did what in a shared fight; the better one wears the crown.
func _draw_tally(c: Vector2) -> void:
	var t: Dictionary = main.result.tally
	var who: Array = main.result.table
	var all := 0.0
	for q in t.values():
		all += float(q.dmg)
	var score := func(s: int) -> float:
		var q: Dictionary = t.get(s, {"kills": 0, "dmg": 0.0, "saves": 0})
		return float(q.dmg) / maxf(1.0, all) + 0.02 * float(q.kills) / maxf(1.0, main.kills) + 0.1 * float(q.saves)
	var top: float = who.map(func(r: Array) -> float: return score.call(r[0])).max()
	var w := 330.0 if who.size() < 3 else 240.0
	var starred := false
	for k in range(who.size()):
		var q: Dictionary = t.get(who[k][0], {"kills": 0, "dmg": 0.0, "saves": 0})
		var x := c.x + (k - (who.size() - 1) * 0.5) * (w + 14.0) - w * 0.5
		var best: bool = not starred and score.call(who[k][0]) >= top
		starred = starred or best
		var mid := x + w * 0.5 + 39.0
		var room := w - 96.0
		_pill(Rect2(x, c.y - 47, w, 88), Color(0.07, 0.04, 0.16, 0.85), 20.0, 3.0, Color(1.0, 0.82, 0.23) if best else Color(0.42, 0.34, 0.72))
		_face(who[k][1], Vector2(x + 44, c.y - 3), 31.0)
		if best:
			_star(Vector2(x + 44, c.y - 42), 14, true)
		_fit(String(who[k][2]).to_upper(), Vector2(mid, c.y - 22), 19, room, Color.WHITE)
		_fit(Words.t("Убито %d · урон %d") % [int(q.kills), int(q.dmg)], Vector2(mid, c.y + 5), 19, room, Color(0.5, 0.9, 0.88))
		_fit(Words.t("Спас друга: %d") % int(q.saves), Vector2(mid, c.y + 30), 17, room, Color(1, 1, 1, 0.75))


func _ring_call(c: Vector2, part: float, s: String) -> void:
	draw_arc(c, 30.0, 0.0, TAU, 40, Color(0.05, 0.02, 0.1, 0.85), 13.0, true)
	draw_arc(c, 30.0, -PI * 0.5, -PI * 0.5 + TAU * maxf(0.001, part), 40, Color(0.5, 1.0, 0.6), 7.0, true)
	_icon("medkit", c, 17.0 + 2.0 * sin(_t * 7.0))
	_text(s, c + Vector2(0, -48), 24, Color(1.0, 0.85, 0.4), HORIZONTAL_ALIGNMENT_CENTER)


## A friend on the radio: a face and a line under the clock.
func _draw_radio() -> void:
	if main.radio_t <= 0.0 or main.radio.size() < 2:
		return
	var a := clampf(main.radio_t * 3.0, 0.0, 1.0) * clampf((5.0 - main.radio_t) * 5.0, 0.0, 1.0)
	var who: String = main.radio[0]
	var f := ThemeDB.fallback_font
	var w := minf(600.0, f.get_string_size(main.radio[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x + 20.0)
	var r := Rect2(640 - w * 0.5 - 40, 100, w + 100, 78)
	_pill(r, Color(0.11, 0.07, 0.23, 0.88 * a), 26.0, 3.0, Color(0.72, 0.64, 1.0, a))
	var face := {"boss": "boss"}.get(who, who) as String
	if _maybe(FACES + face + ".png") != null:
		_face(face, r.position + Vector2(44, 39), 30.0, Color(1, 1, 1, a))
	else:
		_icon("sound", r.position + Vector2(44, 39), 24, Color(1, 1, 1, a))
	_text(main.meta.story.names[who], r.position + Vector2(86, 27), 17, Color(1.0, 0.82, 0.23, a))
	_para(main.radio[1], Rect2(r.position + Vector2(86, 32), Vector2(r.size.x - 96, 44)), 21, Color(1, 1, 1, a))


## A padlock icon centred at c.
func _lock(c: Vector2, r: float) -> void:
	_icon("lock", c, r * 1.25)


func _draw_results() -> void:
	if main.result.get("rogue", false):
		_veil(0.6)
		_frame("panel", Rect2(230, 50, 820, 526))
		var win_m: bool = main.result.win
		_fit(main.result.head, Vector2(640, 150), 70, 720, Color(1.0, 0.82, 0.23) if win_m else Color(1.0, 0.29, 0.29))
		_fit(main.result.line, Vector2(640, 246), 42, 740, Color.WHITE)
		_fit(main.result.rec, Vector2(640, 306), 28, 740, Color(0.5, 0.9, 0.88))
		if win_m:
			_confetti()
		if main.result.has("tally"):
			_draw_tally(Vector2(640, 366))
		else:
			_text(Words.t("Убито %d · лучшее комбо x%d") % [main.kills, main.best_combo], Vector2(640, 380), 28, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_text(Words.t("+%d монет") % int(float(main.result.gain) * clampf((_scr_t - 0.5) / 0.9, 0.0, 1.0)) + (Words.t("  ·  ускоритель x2") if main.boosted else ""), Vector2(640, 440), 34, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		if int(main.result.get("gems", 0)) > 0:
			_text(main.gems_text(int(main.result.gems)), Vector2(640, 484), 28, Color(0.45, 0.8, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_draw_xp_result(Vector2(640, 526))
		return
	var win: bool = main.result.get("win", false)
	_veil(0.6)
	_frame("panel", Rect2(160, 30, 960, 552))
	_push(Vector2(640, 105), _enter(0.0, 0.4))
	_text(Words.t("СЕКТОР ОЧИЩЕН") if win else (Words.t("ВРЕМЯ ВЫШЛО") if main.stage.late else Words.t("МИССИЯ ПРОВАЛЕНА")), Vector2(640, 130), 62, Color(1.0, 0.82, 0.23) if win else Color(1.0, 0.29, 0.29), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_pop()
	if win:
		_confetti()
		if String(main.tuning.missions[main.cur_mission].get("win", "")) != "":
			_text(Words.t("«%s»") % String(main.tuning.missions[main.cur_mission].get("win", "")), Vector2(640, 180), 26, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var rows := [[Words.t("Победа"), win], [Words.t("HP не ниже %d%%") % int(main.tuning.stars.hp_frac * 100), win and main.result.get("hp_ok", false)], [Words.t("Комбо x%d") % int(main.tuning.stars.combo), win and main.result.get("combo_ok", false)]]
	for k in range(3):
		var pop := _enter(0.35 + k * 0.3, 0.4)
		if pop < 0.02:
			continue
		_push(Vector2(430, 225 + k * 62), pop if rows[k][1] else 1.0, (1.0 - pop) * 2.5 + (0.08 * sin(_t * 2.5 + k) if rows[k][1] else 0.0))
		_star(Vector2(430, 225 + k * 62), 26, rows[k][1])
		_pop()
		_text(rows[k][0], Vector2(480, 236 + k * 62), 32, Color.WHITE if rows[k][1] else Color(1, 1, 1, 0.45))
	_text(Words.t("Убито %d · лучшее комбо x%d · %d:%02d") % [main.kills, main.best_combo, int(main.play_time) / 60, int(main.play_time) % 60], Vector2(640, 424), 25, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_text(Words.t("+%d монет") % int(float(main.result.get("gain", 0)) * clampf((_scr_t - 1.2) / 0.9, 0.0, 1.0)) + ("" if win else Words.t(" (за поражение четверть)")) + (Words.t("  ·  ускоритель x2") if main.boosted else ""), Vector2(640, 468), 32, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	if int(main.result.get("gems", 0)) > 0:
		_text(main.gems_text(int(main.result.gems)), Vector2(640, 500), 25, Color(0.45, 0.8, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_draw_xp_result(Vector2(640, 532))


func _confetti() -> void:
	for i in range(46):
		var h := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
		var g := fposmod(sin(i * 78.233) * 12345.678, 1.0)
		var y := fposmod(g * 760.0 + _scr_t * (90.0 + 120.0 * h), 780.0) - 30.0
		var x := -_ox + h * (1280.0 + 2.0 * _ox) + 26.0 * sin(_t * 1.6 + i)
		var w := 7.0 * absf(cos(_t * 4.0 + i)) + 1.0
		draw_rect(Rect2(x - w, y, w * 2.0, 8.0), Color.from_hsv(fposmod(0.92 + 0.27 * h, 1.0), 0.75, 1.0, clampf(_scr_t * 2.0, 0.0, 0.85)))


func _draw_perks() -> void:
	_veil(0.84)
	_text(Words.t("ВОЛНА %d ПРОЙДЕНА") % main.wave, Vector2(640, 110), 56, Color(0.5, 0.9, 0.88), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	_text(Words.t("Выбери улучшение"), Vector2(640, 170), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var L := _layout()
	for n in L:
		var r: Rect2 = L[n].rect
		var id: String = main.perk_choices[int(n.substr(5))]
		var info: Array = main.PERKS[id]
		var come := _enter(0.12 * int(n.substr(5)), 0.4)
		if come < 0.01:
			continue
		_push(r.get_center() + Vector2(0, 5.0 * sin(_t * 2.0 + r.position.x)), come * _btn_scale(n))
		_frame("slot_on", r)
		_glint(r.grow(-15.0), r.position.x * 0.004, 3.0)
		var mid := r.position.x + r.size.x * 0.5
		_icon(info[2], Vector2(mid, r.position.y + 74 + 3.0 * sin(_t * 3.0 + r.position.x)), 58)
		_text(Words.t(info[0]), Vector2(mid, r.position.y + 172), 40, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_fit(Words.t(info[1]), Vector2(mid, r.position.y + 206), 21, r.size.x - 44, Color(1, 1, 1, 0.8))
		var have: int = int(main.perks.get(id, 0))
		if have > 0:
			_text(Words.t("уже взято: %d") % have, Vector2(mid, r.position.y + 233), 17, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
		_pop()


func _draw_howto() -> void:
	_veil(0.8)
	_frame("panel", Rect2(20, 26, 1240, 554))
	_text(Words.t("КАК ИГРАТЬ"), Vector2(640, 124), 56, Color(1.0, 0.29, 0.42), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
	var lines := [
		["< >", Words.t("Бегай влево и вправо. Вверх и вниз нельзя.")],
		[Words.t("ОГОНЬ"), Words.t("Герой сам целится. Держи кнопку: стреляет или бьёт катаной.")],
		[Words.t("Слоты"), Words.t("Смена оружия внизу. Ещё тап: перезарядка. Граната летит сразу.")],
		[Words.t("РЫВОК"), Words.t("Короткая неуязвимость. Спасает от ударов и плевков.")],
		[Words.t("ЯРОСТЬ"), Words.t("Копится за убийства. Шесть секунд бешеного урона и скорости.")],
		[Words.t("Способность"), Words.t("Робот, костюм или дрон. Кнопка заряжается убийствами.")],
		[Words.t("Звёзды"), Words.t("Победа, HP не ниже 40% и комбо x8. Монеты идут в арсенал.")],
	]
	for k in range(lines.size()):
		_text(lines[k][0], Vector2(300, 188 + k * 56), 29, Color(1.0, 0.82, 0.23), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
		_text(lines[k][1], Vector2(330, 188 + k * 56), mini(24, int(24.0 * 890.0 / font.get_string_size(lines[k][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x)), Color.WHITE)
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
	var r := Rect2(1112, 8, 156, 104)
	_frame("slot_on", r)
	if main.gear.riding():
		_icon("ab_mech", r.get_center(), 40.0)
		return
	var counted: bool = main.clip.has(main.sel)
	_pic(main.sel, r.get_center() + Vector2(-3.0 * _bang, -12 if counted else 0), Vector2(116, 52 if counted else 66))
	if not counted:
		return
	var a: int = main.ammo.get(main.sel, -1)
	var c: int = main.clip[main.sel]
	_push(Vector2(1240, 90), 1.0 + 0.18 * _bang)
	_text("%d / %s" % [c, "∞" if a < 0 else str(a - c)], Vector2(1246, 90), 18, Color(1.0, 0.82, 0.23) if c > 0 else Color(1.0, 0.3, 0.3), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)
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
		draw_set_transform_matrix(_base() * Transform2D(-PI * 0.5, Vector2(k, k), 0.0, at + Vector2(0.0, -4.0 * _bang if i == lit else 0.0)))
		draw_texture(tex, -tex.get_size() * 0.5, Color.WHITE if i < lit else Color(0.0, 0.0, 0.0, 0.4))
	_pop()
	if u >= 0.0:
		_text(Words.t("ПЕРЕЗАРЯДКА"), Vector2(1256, 168), 18, Color(1.0, 0.82, 0.23, 0.65 + 0.35 * sin(_t * 12.0)), HORIZONTAL_ALIGNMENT_RIGHT, 0.0)


## The blue crystals with a twinkle, centred at c.
func _gem(c: Vector2, r: float) -> void:
	_icon("gem", c, r * 1.35)
	var tw := pow(maxf(0.0, sin(_t * 2.6 + c.x)), 8.0) * r * 0.7
	if tw > 0.5:
		var q := c + Vector2(r * 0.35, -r * 0.45)
		draw_line(q - Vector2(tw, 0), q + Vector2(tw, 0), Color.WHITE, 2.0)
		draw_line(q - Vector2(0, tw), q + Vector2(0, tw), Color.WHITE, 2.0)


## Level badge, XP bar, coins and crystals along the top (as in the map mock-up).
func _top_bar(y: float, money_x := 980.0, level := true) -> void:
	_wallet(y, money_x)
	if not level:
		return
	var li: Dictionary = main.level_info(main.total_xp)
	var c := Vector2(48, y + 24)
	_gauge(Rect2(66, y + 2, 262, 44), float(li.into) / float(li.need), Color(0.95, 0.7, 0.1))
	_face(my_face(), c, 32.0)
	_fit(Words.t("ур. %d") % li.level + "  ·  %d / %d XP" % [li.into, li.need], Vector2(204, y + 30), 17, 206, Color.WHITE)


## A sum of coins or crystals in three digits at most: 950, 1к, 8,83к, 100к, 1М. `up`: a price, never shown smaller than it is.
static func sum(n: int, up := false) -> String:
	if absi(n) < 1000:
		return str(n)
	var unit := 1000
	var mark := Words.t("к")
	for next in [[1000000, Words.t("М")], [1000000000, Words.t("Б")]]:
		# 999 600 as a price is already 1М
		if absi(n) >= next[0] or up and absi(n) > next[0] - next[0] / 1000:
			unit = next[0]
			mark = next[1]
	var whole := absi(n) / unit
	var step := unit / (100 if whole < 10 else 10 if whole < 100 else 1)     # what one unit of the last digit is worth
	var steps := (absi(n) + (step - 1 if up else 0)) / step
	var per := unit / step
	var s := str(steps / per)
	if steps % per != 0:
		s += Words.t(",") + str(steps % per).pad_zeros(str(per).length() - 1).rstrip("0")
	return ("-" if n < 0 else "") + s + mark


func _wallet(y: float, money_x: float) -> void:
	for q in [[0.0, 134.0], [142.0, 124.0]]:         # the coin and the crystals sit inside their pills
		_pill(Rect2(money_x + q[0] - 8.0, y + 1, q[1], 46), Color(0.1, 0.06, 0.2, 0.92), 999.0, 3.0, Color(0.42, 0.34, 0.72))
	_coin(Vector2(money_x + 16, y + 24), 16.0)
	_fit(sum(main.total_coins), Vector2(money_x + 76, y + 33), 24, 76, Color(1.0, 0.82, 0.23))
	_gem(Vector2(money_x + 158, y + 24), 12)
	_fit(sum(main.total_gems), Vector2(money_x + 212, y + 33), 24, 68, Color(0.45, 0.8, 1.0))


## "+XP" and a level-up line on a results screen, centred on c.
func _draw_xp_result(c: Vector2) -> void:
	var xp: int = int(main.result.get("xp", 0))
	if xp <= 0:
		return
	var ups: int = int(main.result.get("level_up", 0))
	var t := "+%d XP" % xp
	if ups > 0:
		t += Words.t("  ·  УРОВЕНЬ %d!  +%d кр.") % [main.level_info(main.total_xp).level, ups * int(main.tuning.xp.level_gems)]
	_text(t, c, 26, Color(1.0, 0.8, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 0.0)
