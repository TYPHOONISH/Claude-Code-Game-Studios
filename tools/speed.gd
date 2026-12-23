## Measures what a frame of a crowded fight costs, and which part of the game costs it: every part is switched off in turn.
## godot --path . --resolution 1560x720 --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/speed.gd -- [stage index]
extends SceneTree

const FRAMES := 300
var g: Node3D


func _initialize() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	g = load("res://src/main.gd").new()
	root.add_child(g)
	await process_frame
	g.meta.s.set.sound = 0.0
	g.meta.s.set.music = 0.0
	var a := OS.get_cmdline_user_args()
	g._set_mission(int(a[0]) if a.size() > 0 else 130)
	g._start_run()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for i in range(12):
		g._spawn(["walker", "runner", "hound", "sieve"][i % 4])
	for i in range(40):
		_hold()
		await process_frame
	var parts := {"everything": [], "no hud": [g.ui], "no effects": [g.fxl, g.fxl.ground], "no place": [g.bg_pic], "no weather": g.air, "no enemies": g.enemies.map(func(e: Dictionary) -> Node: return e.node), "no hero": [g.hero], "nothing": [g.ui, g.fxl, g.fxl.ground, g.bg_pic, g.air[0], g.air[1], g.hero] + g.enemies.map(func(e: Dictionary) -> Node: return e.node)}
	for p in parts:
		for n in parts[p]:
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
		await _measure(p)
		for n in parts[p]:
			n.visible = true
			n.process_mode = Node.PROCESS_MODE_INHERIT
	quit()


func _hold() -> void:
	g.hp = g.hp_max
	g.phase = "fight"
	for e in g.enemies:
		e.hp = e.hpmax
		e.x = clampf(e.x, g.hero_x - 7.0, g.hero_x + 7.0)
	g.ui._down["fire"] = true


func _measure(what: String) -> void:
	var all: Array = []
	var calls := 0.0
	var last := Time.get_ticks_usec()
	for i in range(FRAMES):
		_hold()
		await process_frame
		var now := Time.get_ticks_usec()
		all.append((now - last) / 1000.0)
		last = now
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	all.sort()
	print("%-12s middle %.2f ms  slowest tenth %.2f ms  worst %.2f ms  draw calls %.0f" % [what, all[FRAMES / 2], all[int(FRAMES * 0.9)], all[-1], calls / FRAMES])
