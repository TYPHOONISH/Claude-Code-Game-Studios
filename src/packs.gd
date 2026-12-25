## The parts of the game that are not in its first download: places (all of the later acts, the second ones of act I) and costumes.
## tools/pack_web.py makes them (assets/data/packs.json says what is in each); the page keeps them ready in window.__packs.
## Outside the web build everything is there from the start and nothing here does anything.
extends Node

const DATA := "res://assets/data/packs.json"
const Place3D := preload("res://src/world_3d.gd")
const EnemyCast := preload("res://src/enemy_cast.gd")
const EVERY := 0.2              # s between looks at the page

signal came(key: String)        # a part has arrived and can be used

var main: Node3D
var _asked := {}
var _wait := 0.0
var _hint := 3.0                # s until the act the player is in is fetched ahead

static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	return _data


## The part a place is in, "" when it came with the game.
static func of_place(place: String) -> String:
	for key in data().acts:
		if data().acts[key].has(place):
			return key
	return ""


## Every part a fight in this place needs: its own and that of a floor it borrows.
static func of_fight(place: String) -> Array:
	var out: Array = []
	var d: Dictionary = Place3D.places().get(place, {})
	var things: Array = d.get("props", [])
	for p in [place, String(things[0].tex).get_slice("_", 0) if not things.is_empty() else ""] + [d.get("floor", {}), d.get("ceiling", {}), d.get("behind", {})].map(func(l: Dictionary) -> String: return String(l.get("tex", "")).get_slice("_", 0)):
		var key := of_place(p)
		if key != "" and not out.has(key):
			out.append(key)
	return out


## The parts the pictures of these enemies are in; the small ones wear those of the big (assets/data/cast_enemies.json, "as").
static func of_foes(kinds: Array) -> Array:
	var out: Array = []
	for k in kinds:
		var who: String = EnemyCast.data().get(k, {}).get("as", k)
		for key in data().foes:
			if data().foes[key].has(who) and not out.has(key):
				out.append(key)
	return out


## The part a set of poses is in, "" when it came with the game.
static func of_look(look: String) -> String:
	return "look_" + look if data().looks.has(look) else ""


## Is this part here?
static func has(key: String) -> bool:
	if key == "":
		return true
	if key.begins_with("look_"):
		return ResourceLoader.exists("res://assets/sprites/cast/%s/pistol.png" % key.trim_prefix("look_"))
	if data().art.has(key):
		return ResourceLoader.exists("res://assets/sprites/" + data().art[key])
	if data().get("story", {}).has(key):
		return ResourceLoader.exists("res://assets/ui/story/s_%s.webp" % data().story[key][0])
	if data().foes.has(key):
		return ResourceLoader.exists(EnemyCast.file(data().foes[key][0], "act"))
	var first: String = "res://assets/world/" + data().acts[key][0]
	return ResourceLoader.exists(first + "_p0.webp") or ResourceLoader.exists(first + "_wall.webp")


static func on_page() -> bool:
	return OS.has_feature("web") and bool(JavaScriptBridge.eval("!!window.__packs", true))


## The costume that can be put on now: `want`, or `plain` until its pictures are here.
func look(want: String, plain: String) -> String:
	if want == "" or not FileAccess.file_exists("res://assets/data/cast_%s.json" % want):
		return plain
	if has(of_look(want)):
		return want
	ask(of_look(want))
	return plain


## Starts fetching a part; asking twice does no harm.
func ask(key: String) -> void:
	if has(key) or _asked.has(key):
		return
	_asked[key] = 0
	if on_page():
		JavaScriptBridge.eval("window.__packs.get('%s')" % key, true)


## The parts of `keys` that are still on their way; they are asked for.
func missing(keys: Array) -> Array:
	var out := keys.filter(func(k: String) -> bool: return not has(k))
	for k in out:
		ask(k)
	return out if on_page() else []


## 0..1: how much of these parts has arrived.
func share(keys: Array) -> float:
	var sum := 0.0
	for k in keys:
		sum += 1.0 if has(k) else float(_asked.get(k, 0)) / 100.0
	return sum / maxf(1.0, keys.size())


func _process(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = EVERY
	if _hint > 0.0:
		_hint -= EVERY
	elif main.mode in ["map", "missions", "loadout"]:          # what the next fight will want is fetched while he chooses
		for key in main._parts():
			ask(key)
	elif main.mode == "scene":
		main.ui.screens._want_moments(main.scene_id)
	elif main.mode == "royale" or main.royale.on():
		for k in main.royale.parts():
			ask(k)
	elif main.mode == "hunt" and data().art.has("titan"):
		ask("titan")
	elif main.mode == "coop":
		for k in main.coop.wants():
			ask(k)
	for key in _asked.keys():
		if has(key) or not on_page():
			continue
		_asked[key] = int(JavaScriptBridge.eval("window.__packs.part('%s')" % key, true))
		if _asked[key] >= 100 and ProjectSettings.load_resource_pack("/%s.pck" % key, false):
			came.emit(key)
