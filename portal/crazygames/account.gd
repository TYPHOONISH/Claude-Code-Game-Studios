## Stands in for src/account.gd in the CrazyGames edition: no sign-in of our own, the progress is kept by the site.
extends Node

const Portal := preload("res://src/portal.gd")

var main: Node3D
var nick := ""
var ranked := false                                           # no tables of the best without our own accounts
var ranks := {}
var pals := {}                  # no friends here: they need our own server
var bid := ""


static func here() -> bool:
	return false                                              # hides the account button


## A save holds only numbers, words and lists; anything that would build an object is not ours.
static func safe(text: String) -> bool:
	for bad in ["Object(", "Resource(", "SubResource", "ExtResource"]:
		if text.contains(bad):
			return false
	return true


func changed(text: String) -> void:
	Portal.ask("put(%s)" % JSON.stringify(text))


func speak(what: String) -> void:
	Portal.ask("speak(%s)" % JSON.stringify(what))


func open() -> void:
	pass


func ask_ranks() -> void:
	pass


## Nobody can be a friend in this edition.
func signed() -> bool:
	return false


func look() -> void:
	pass


func pal(_what := "", _who := "", _room := "") -> void:
	pass


func add_pal() -> void:
	pass


func add_pic() -> void:
	pass
