## Measures what a frame costs, screen by screen: ms, draw calls, things drawn, picture memory.
## Usage: xvfb-run -a godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/measure_frames.gd -- [level 0..3]
## The ms are of the scripts and of handing over the 2D drawing, without the drawing itself.
## The numbers are observations; the ms are of this machine, a weak phone's browser needs 5 to 8 times as long.
extends SceneTree

const SPOTS := ["title", "map", "armory", "shop", "fight:0:0", "fight:0:20", "fight:22:12", "fight:44:12", "fight:130:12", "fight:250:12", "fight:300:12", "fight:420:12"]
var g: Node3D
var i := -1
var n := 0
var all: Array = []
var was := 0
var spent := 0.0               # from the first node's turn to the moment the drawing starts, ms

class First extends Node:
	var to: SceneTree
	func _process(_dt: float) -> void:
		to.was = Time.get_ticks_usec()
var skip := 0

func _initialize() -> void:
	g = load("res://src/main.gd").new()
	root.add_child(g)
	var f := First.new()
	f.to = self
	f.process_priority = -4000
	root.add_child(f)
	RenderingServer.frame_pre_draw.connect(func() -> void: spent = (Time.get_ticks_usec() - was) / 1000.0)

func _next() -> void:
	i += 1
	n = 0
	skip = 50
	all.clear()
	if i >= SPOTS.size():
		return
	var a: PackedStringArray = OS.get_cmdline_user_args()
	g.meta.s.set.gfx = 1 + int(a[0] if a.size() > 0 else "0")
	g.quality.apply()
	g.tutorial_done = true
	var s: PackedStringArray = SPOTS[i].split(":")
	if s[0] != "fight":
		g.mode = s[0]
		return
	g._set_mission(int(s[1]))
	g.loadout = ["minigun", "rifle", "katana"]
	g.owned.minigun = true
	g._start_run()
	g.mode = "play"
	g.sel = "minigun"
	g.hp_max = 99999.0
	g.hp = 99999.0

func _process(_dt: float) -> bool:
	if i < 0:
		if g.is_node_ready() and Engine.get_process_frames() > 20:
			_next()
		return false
	if i < SPOTS.size() and SPOTS[i].begins_with("fight"):
		g.hp = 99999.0
		g.clip.minigun = 60
		var want := int(SPOTS[i].get_slice(":", 2))
		var kinds: Array = g._run_kinds().filter(func(k: String) -> bool: return not g.is_boss(k) and k != "survivor")
		while want > 0 and not g.loading() and g.enemies.size() < want and not kinds.is_empty():
			g._spawn(kinds[g.enemies.size() % kinds.size()])
		if want > 0 and not g.loading():
			g.ui._down["fire"] = true
	if skip > 0:
		skip -= 0 if g.loading() else 1
		return false
	n += 1
	if spent <= 0.0:
		return false
	all.append(spent)
	if n >= 90:
		all.sort()
		print("%-14s middle %5.1f ms, worst %5.1f ms, calls %4d, objects %5d, triangles %6d, pictures %4d MB, nodes %4d" % [SPOTS[i], all[n / 2], all[n - 2], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		g.ui._down.erase("fire")
		_next()
	return i >= SPOTS.size()
