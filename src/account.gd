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


## The window with the account.
func open() -> void:
	JavaScriptBridge.eval("window.__gate.open()", true)
