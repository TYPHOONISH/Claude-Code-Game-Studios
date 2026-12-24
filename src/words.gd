## The language of the game. Every phrase is written in Russian in the code and the data; assets/data/<language>.json holds
## the same phrases in the other languages. Words.t("...") gives the phrase in the language that is on.
extends RefCounted

const DIR := "res://assets/data/"
## The languages as their own speakers call them, in the order of the buttons.
const ALL := {"ru": "РУССКИЙ", "en": "ENGLISH", "uk": "УКРАЇНСЬКА", "be": "БЕЛАРУСКАЯ", "pl": "POLSKI", "de": "DEUTSCH"}
## What is read where a phrase is missing: "" is the Russian of the code.
const NEAR := {"ru": "", "en": "", "uk": "", "be": "", "pl": "en", "de": "en"}
## The languages that say "21 crystal", not "21 crystals".
const COUNTS := ["ru", "uk", "be"]

static var lang := "ru"
static var _books := {}
static var _now := {}
static var _next := {}


## Picks the language at the start: the one the page chose (src/web/gate.js), else `--lang=en` of the command line.
static func start() -> void:
	var want := ""
	if OS.has_feature("web"):
		want = str(JavaScriptBridge.eval("window.__lang || ''", true))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			want = a.get_slice("=", 1)
	speak(want if want != "" else "ru")


## Turns a language on, one of ALL.
static func speak(what: String) -> void:
	lang = what if ALL.has(what) else "en"
	_now = _book(lang)
	_next = _book(NEAR[lang])


static func _book(what: String) -> Dictionary:
	if what in ["", "ru"]:
		return {}
	if not _books.has(what):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + what + ".json"))
		_books[what] = d if d is Dictionary else {}
	return _books[what]


## The phrase in the language that is on; what has no translation stays as it is.
static func t(phrase: String) -> String:
	return _now[phrase] if _now.has(phrase) else _next.get(phrase, phrase)


## The word that goes with a number: 1 crystal, 2 crystals, 5 crystals.
static func count(n: int, one: String, two: String, five: String) -> String:
	if n % 10 == 1 and n % 100 != 11 and (n == 1 or lang in COUNTS):
		return t(one)
	return t(two) if n % 10 in [2, 3, 4] and not n % 100 in [12, 13, 14] else t(five)


## The same data with every phrase in it translated.
static func tell(data: Variant) -> Variant:
	if lang == "ru":
		return data
	if data is String:
		return t(data)
	if data is Array:
		return data.map(func(x: Variant) -> Variant: return tell(x))
	if data is Dictionary:
		var out := {}
		for k in data:
			out[k] = tell(data[k])
		return out
	return data
