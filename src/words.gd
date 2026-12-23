## The language of the game. Every phrase is written in Russian in the code and the data; assets/data/en.json holds
## the English for each of them. Words.t("...") gives the phrase in the language that is on.
extends RefCounted

const PATH := "res://assets/data/en.json"

static var lang := "ru"
static var _en := {}


## Picks the language at the start: the one the page chose (src/web/gate.js), else `--lang=en` of the command line.
static func start() -> void:
	var want := ""
	if OS.has_feature("web"):
		want = str(JavaScriptBridge.eval("window.__lang || ''", true))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang="):
			want = a.get_slice("=", 1)
	speak(want if want != "" else "ru")


## Turns a language on: "ru" or "en".
static func speak(what: String) -> void:
	lang = "en" if what == "en" else "ru"
	if lang == "en" and _en.is_empty():
		_en = JSON.parse_string(FileAccess.get_file_as_string(PATH))


## The phrase in the language that is on; what has no translation stays as it is.
static func t(phrase: String) -> String:
	return _en.get(phrase, phrase) if lang == "en" else phrase


## The same data with every phrase in it translated.
static func tell(data: Variant) -> Variant:
	if lang != "en":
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
