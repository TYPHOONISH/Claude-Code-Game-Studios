## Keeps the game smooth on any phone. Four levels of picture quality (assets/data/quality.json); on "auto" it times the
## frames and steps down until they are quick enough. A phone whose browser holds it at 30 frames (battery saving) gains
## nothing from a worse picture: that is noticed, and the good one comes back.
extends Node

const PATH := "res://assets/data/quality.json"

static var _data := {}

var main: Node3D
var level := 0
var given_up := false            # stepping down did not help: leave the picture alone until the next start
var _t := 0.0
var _n := 0
var _rest := 2.5
var _from := -1                  # the level at which it became slow, and how long a frame took there
var _was := 0.0
var _good := 0                   # smooth stretches in a row
var _best := 0                   # a better level than this has already proved too slow today


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _data


## The numbers of the level in use.
func now() -> Dictionary:
	return data().levels[level]


## Name of the player's choice for the settings screen: 0 is auto, then the levels from the best down.
static func label(choice: int) -> String:
	return "АВТО" if choice <= 0 else String(data().levels[choice - 1].name)


## Where a phone never seen before begins: what its browser tells of cores and GB of memory (0: it tells nothing).
static func first(cores: int, memory: float) -> int:
	for g in data().auto.guess:
		if cores > 0 and cores <= int(g.cores) or memory > 0.0 and memory <= float(g.memory):
			return int(g.level)
	return 0


func start() -> int:
	if not OS.has_feature("web"):
		return 0
	return first(int(JavaScriptBridge.eval("navigator.hardwareConcurrency||0", true)), float(JavaScriptBridge.eval("navigator.deviceMemory||0", true)))


## Takes the choice from the settings.
func apply() -> void:
	var want := int(main.meta.s.set.get("gfx", 0))
	var auto := int(main.meta.s.set.get("gfx_auto", -1))
	level = clampi(want - 1 if want > 0 else auto if auto >= 0 else start(), 0, data().levels.size() - 1)
	_from = -1
	_good = 0
	_best = 0
	given_up = false
	_calm()
	push()


## Hands the level to everything that draws.
func push() -> void:
	var q := now()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__lines=%d" % int(q.lines), true)
	if main.bg_pic != null:
		main.bg_pic.set_quality(q)
	for a in main.air:
		a.share = float(q.air)
	main.fxl.most = int(q.bits)


func _calm() -> void:
	_t = 0.0
	_n = 0
	_rest = float(data().auto.rest)


func _process(dt: float) -> void:
	if main == null or int(main.meta.s.set.get("gfx", 0)) > 0 or given_up or main.loading():
		return
	if dt > 0.3:                              # the phone slept or the tab was hidden
		_calm()
		return
	tick(dt)


## Counts one frame of `dt` seconds and changes the level when a stretch of them was slow.
func tick(dt: float) -> void:
	if _rest > 0.0:
		_rest -= dt
		return
	_t += dt
	_n += 1
	var a: Dictionary = data().auto
	if _t < float(a.window):
		return
	var frame := _t / _n
	_calm()
	var last: int = data().levels.size() - 1
	if frame <= 1.0 / float(a.slow_fps):
		_from = -1
		if int(main.meta.s.set.gfx_auto) != level:
			main.meta.s.set.gfx_auto = level
			main._write_save()
		_good += 1
		if _good >= int(a.climb) and level > _best:      # a hiccup at the start must not spoil the picture for good
			_good = 0
			level -= 1
			push()
		return
	_good = 0
	_best = maxi(_best, mini(level + 1, last))
	if _from < 0:
		_from = level
		_was = frame
	if level - _from >= 2 or level == last:
		if frame > _was * float(a.better) and level > _from:
			level = _from                         # two steps down and no quicker: it is not the picture
			given_up = true
		elif level < last:
			_from = -1
		push()
		return
	level += 1
	push()
