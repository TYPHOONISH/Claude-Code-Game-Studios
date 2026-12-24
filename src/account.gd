## The player's account in the web build. The page (src/web/gate.js) asks for the nick, mail and password and talks to the
## server; this node takes the progress it brings, decides whether that or the one on the phone is newer, and hands new saves over.
extends Node

const Words := preload("res://src/words.gd")
const EVERY := 0.25             # s between looks at the page

var main: Node3D
var nick := ""                  # "" = nobody has signed in
var _wait := 0.0
var _gift := {}
var ranked := false             # are there tables of the best to look at?
var ranks := {}                 # the last answer about them: {week, boards, last} or {error}
var _asked := false
var pals := {}                  # friends: {list, asks, sent, calls}, as the server told last
var bid := ""                   # who is to be called as soon as my lobby has a number
var _pal_t := 6.0               # s until the server hears of me again
var _did := ""
var _heard := {}                # invitations and requests already shown
var _pics := {}                 # uploaded pictures asked for: id -> when to ask again


## True when the page has the door in it.
static func here() -> bool:
	return OS.has_feature("web") and bool(JavaScriptBridge.eval("!!window.__gate", true))


## Whose progress goes on: "server", "local" (what is on this phone) or "fresh" (from the first day).
## owner = whose the progress on the phone is: "mine", "nobody" (played without an account) or "other".
static func pick(owner: String, dirty: bool, same: bool, has_server: bool, local_xp: int, server_xp: int) -> String:
	if owner == "other":
		return "server" if has_server else "fresh"
	if not has_server:
		return "local"
	if owner == "nobody":
		return "local" if local_xp > server_xp else "server"
	if same:                                                  # nobody else has saved since
		return "local"
	return "local" if dirty and local_xp >= server_xp else "server"


## The experience written in the text of a save, -1 when it is not a save.
static func xp_of(text: String) -> int:
	var cf := ConfigFile.new()
	if text == "" or not safe(text) or cf.parse(text) != OK or not cf.has_section("wallet"):
		return -1
	return int(cf.get_value("wallet", "xp", 0))


## A save holds only numbers, words and lists; anything that would build an object is not ours.
static func safe(text: String) -> bool:
	for bad in ["Object(", "Resource(", "SubResource", "ExtResource"]:
		if text.contains(bad):
			return false
	return true


func _ready() -> void:
	ranked = here()
	set_process(ranked)


func _process(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = EVERY
	var said := str(JavaScriptBridge.eval("window.__lang", true))      # changed at the door
	if Words.ALL.has(said) and said != Words.lang and main.mode in main.MENUS:
		main.speak(said)
	if _gift.is_empty():
		var got := str(JavaScriptBridge.eval("window.__gate.take()", true))
		if got != "":
			var d: Variant = JSON.parse_string(got)
			_gift = d if d is Dictionary else {}
	if _asked:
		var tables := str(JavaScriptBridge.eval("window.__gate.top()", true))
		if tables != "":
			_asked = false
			var a: Variant = JSON.parse_string(tables)
			take_ranks(a if a is Dictionary else {"error": "net"})
	_friends()
	_pictures()
	if not _gift.is_empty() and main.mode in main.MENUS:      # never in the middle of a fight
		var g := _gift
		_gift = {}
		settle(g)


## Puts what the server sent to work.
func settle(g: Dictionary) -> void:
	nick = String(g.get("nick", ""))
	main.admin = g.has("id") and bool(g.get("admin", false))
	if not g.has("id"):                                       # a guest, or no connection: the phone's own progress
		return
	var text := String(g.get("save", ""))
	var there := xp_of(text)
	match pick(String(g.owner), bool(g.dirty), bool(g.same), there >= 0, main.total_xp, there):
		"server": main.load_text(text)
		"fresh": main.wipe()
	main.crown()
	if here():
		JavaScriptBridge.eval("window.__gate.own()", true)
	changed(main.save_text())


## A new save: the page sends it to the server a little later.
func changed(text: String) -> void:
	if here():
		JavaScriptBridge.eval("window.__gate.put(%s)" % JSON.stringify(text), true)


## Hands in the best results of the week and asks for the tables.
func ask_ranks() -> void:
	if not here() or _asked:
		return
	_asked = true
	JavaScriptBridge.eval("window.__gate.ask(%s)" % JSON.stringify(JSON.stringify(main.meta.results(main.day))), true)


## The tables have come: a place in those of last week is paid once.
func take_ranks(a: Dictionary) -> void:
	if a.has("error") and ranks.has("boards"):            # the old ones are better than none
		return
	ranks = a
	if not a.get("last") is Dictionary or int(main.meta.s.board_paid) >= int(a.get("week", 0)):
		return
	var pay := 0
	for id in a.last:
		pay += main.meta.prize(int(a.last[id]))
	if pay > 0:
		main.meta.s.board_paid = int(a.week)
		var said: String = main.grant({"gems": pay})
		if main.mode in main.MENUS:
			main.ui.screens.say(Words.t("Итоги недели: %s") % said, true, "reward")


## The language picked in the settings: the page speaks it too and remembers it for the next start.
func speak(what: String) -> void:
	if here():
		JavaScriptBridge.eval("window.__gate.speak(%s)" % JSON.stringify(what), true)


# ---------------------------------------------------------------- friends
## Is somebody signed in who can have friends?
func signed() -> bool:
	return ranked and nick != ""


## Asks for the news of the friends right away.
func look() -> void:
	_pal_t = 0.0


## What I am doing, for the friends: menu, lobby or fight.
func doing() -> String:
	return "fight" if main.mode in ["play", "pause", "perk"] else "lobby" if main.coop.on() else "menu"


## Does one thing with the player `who` (server/worker.js, pals) and tells the server that I am here.
func pal(what := "", who := "", room := "") -> void:
	if not signed():
		return
	_pal_t = 12.0 if main.mode in ["friends", "coop"] else 45.0
	JavaScriptBridge.eval("window.__gate.pal(%s)" % JSON.stringify(JSON.stringify({"face": main.ui.my_face(), "level": main.level(), "doing": doing(), "do": what, "who": who, "room": room})), true)


## The window of the page where a nick can be typed.
func add_pal() -> void:
	if signed():
		JavaScriptBridge.eval("window.__gate.add()", true)


func _friends() -> void:
	if not signed():
		return
	_pal_t -= EVERY
	if doing() != _did:                               # the friends see soon that he went into a fight or a lobby
		_did = doing()
		_pal_t = minf(_pal_t, 2.0)
	if _pal_t <= 0.0:
		pal()
	if bid != "" and main.coop.on() and main.coop.code.length() == 5:
		pal("call", bid, main.coop.code)
		bid = ""
	var said := str(JavaScriptBridge.eval("window.__gate.pals()", true))
	if said != "":
		var a: Variant = JSON.parse_string(said)
		if a is Dictionary:
			take_pals(a)
	if main.mode in main.MENUS and main.mode != "scene":
		invite()


## The news of the friends have come.
func take_pals(a: Dictionary) -> void:
	if not a.get("list") is Array:
		return
	pals = a
	var word: String = {"asked": Words.t("Запрос отправлен"), "friends": Words.t("Теперь вы друзья"), "nobody": Words.t("Такого ника нет"), "self": Words.t("Это твой собственный ник"),
		"already": Words.t("Вы уже друзья"), "full": Words.t("Друзей уже слишком много"), "often": Words.t("Слишком часто. Подожди немного"), "called": Words.t("Друг получит приглашение")}.get(String(a.get("said", "")), "")
	if word != "" and main.mode in main.MENUS:
		main.ui.screens.say(word, a.said in ["asked", "friends", "called"], "level" if a.said == "friends" else "")
	for f in a.get("asks", []):
		if not _heard.has("ask " + String(f.nick)):
			_heard["ask " + String(f.nick)] = true
			if word == "" and main.mode in main.MENUS:
				main.ui.screens.say(Words.t("%s хочет дружить") % f.nick, true, "level")


## Shows the invitation of a friend into his lobby, one at a time.
func invite() -> void:
	var list: Array = pals.get("calls", [])
	if list.is_empty() or not main.ui.screens.ask.is_empty():
		return
	var c: Dictionary = list.pop_front()
	pal("heard", String(c.nick))
	var room := String(c.room)
	if main.coop.on() and main.coop.code == room:
		return
	main.buzz(120)
	main.sfx.play("level")
	main.ui.screens.ask = {"text": Words.t("%s зовёт тебя в своё лобби") % c.nick, "ok": Words.t("ВОЙТИ"), "yes": func() -> void:
		main.ui.screens.lobby.sheet = ""
		main.ui.screens._go("coop")
		main.ui.screens.back_to = "map"
		main.coop.open(room)}


# ---------------------------------------------------------------- the picture of the player
## Is this the name of a picture somebody uploaded?
static func is_pic(face: String) -> bool:
	return face.length() == 12 and face.begins_with("pic_") and face.substr(4).is_valid_hex_number()


## The window of the page where a photo is chosen and cut.
func add_pic() -> void:
	if ranked:
		JavaScriptBridge.eval("window.__gate.picture()", true)


## Uploaded pictures of mine and of my friends come from the page; what is still missing is asked for.
func _pictures() -> void:
	var said := str(JavaScriptBridge.eval("window.__gate.pics()", true))
	if said != "":
		var list: Variant = JSON.parse_string(said)
		for p in (list if list is Array else []):
			if take_pic(String(p.get("id", "")), String(p.get("data", ""))) and p.get("mine", false):
				main.meta.s.avatar = String(p.id)
				main._write_save()
				look()
				main.ui.screens.lobby.sheet = ""
				main.ui.screens.say(Words.t("Новая аватарка готова"), true, "level")
	var want := {}
	if is_pic(main.meta.s.avatar):
		want[main.meta.s.avatar] = ""
	for f in pals.get("list", []):
		if is_pic(String(f.face)):
			want[String(f.face)] = String(f.nick)
	for id: String in want:
		if main.ui.has_face(id) or Time.get_ticks_msec() < int(_pics.get(id, 0)):
			continue
		_pics[id] = Time.get_ticks_msec() + 40000
		JavaScriptBridge.eval("window.__gate.pic(%s,%s)" % [JSON.stringify(want[id]), JSON.stringify(id)], true)


## Makes a portrait of the JPEG in `data` (base64) under the name `id`; false when it is none.
func take_pic(id: String, data: String) -> bool:
	if not is_pic(id) or data.length() > 40000:
		return false
	var im := Image.new()
	if im.load_jpg_from_buffer(Marshalls.base64_to_raw(data)) != OK or im.is_empty():
		return false
	im.generate_mipmaps()
	main.ui.add_face(id, ImageTexture.create_from_image(im))
	return true


## The window with the account.
func open() -> void:
	JavaScriptBridge.eval("window.__gate.open()", true)
