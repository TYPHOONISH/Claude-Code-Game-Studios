## The player's account in the web build. The page (src/web/gate.js) asks for the nick, mail and password and talks to the
## server; this node takes the progress it brings, decides whether that or the one on the phone is newer, and hands new saves over.
extends Node

const Words := preload("res://src/words.gd")
const EVERY := 0.25             # s between looks at the page

var main: Node3D
var nick := ""                  # "" = nobody has signed in
var _wait := 0.0
var _gift := {}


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
	set_process(here())


func _process(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = EVERY
	var said := str(JavaScriptBridge.eval("window.__lang", true))      # changed at the door
	if said in ["ru", "en"] and said != Words.lang and main.mode in main.MENUS:
		main.speak(said)
	if _gift.is_empty():
		var got := str(JavaScriptBridge.eval("window.__gate.take()", true))
		if got != "":
			var d: Variant = JSON.parse_string(got)
			_gift = d if d is Dictionary else {}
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


## The language picked in the settings: the page speaks it too and remembers it for the next start.
func speak(what: String) -> void:
	if here():
		JavaScriptBridge.eval("window.__gate.speak(%s)" % JSON.stringify(what), true)


## The window with the account.
func open() -> void:
	JavaScriptBridge.eval("window.__gate.open()", true)
