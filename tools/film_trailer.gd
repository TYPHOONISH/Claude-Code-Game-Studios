## Films about 18 seconds of the real fight in four places with four weapons, for the preview video of a game site.
## xvfb-run godot --path . --write-movie /tmp/t.avi --fixed-fps 30 --resolution 1920x1080 -s tools/film_trailer.gd -- <part 0..3> --lang=en
extends SceneTree
const SHOTS := [                     # mission, weapon, costume, seconds, enemies
	[0, "rifle", "", 4.5, ["walker", "sieve", "walker", "runner"]],
	[4, "katana", "", 4.5, ["runner", "walker", "hooded", "runner", "walker"]],
	[6, "minigun", "minigun_octo", 4.5, ["walker", "runner", "hooded", "sieve", "walker", "runner"]],
	[8, "plasma", "", 5.0, ["boss", "walker", "runner", "walker"]],
]
var g: Node3D
var t := 0.0
var idx := 0
var shot: Array


func _initialize() -> void:
	shot = SHOTS[int(OS.get_cmdline_user_args()[0])]
	g = load("res://src/main.gd").new()
	root.add_child(g)
	await process_frame
	if shot[2] != "":
		g.skin = {shot[1]: shot[2]}
	g._set_mission(shot[0])
	g.loadout = [shot[1]]
	g.tutorial_done = true
	g._start_run()
	g.sel = shot[1]
	g.ui.visible = false
	g.phase = "staged"


func _process(dt: float) -> bool:
	if g == null or g.mode != "play":
		return false
	t += dt
	g.hp = g.hp_max
	g.phase = "staged"
	g.phase_t = 99.0
	while idx < shot[4].size() and t >= idx * 0.3:
		g._spawn(shot[4][idx])
		idx += 1
	g.ui._down["fire"] = t > (1.3 if shot[1] == "katana" else 2.7)      # a gun waits until they are in the picture
	g.ui._down["right"] = t < 0.7
	return t > float(shot[3]) + 1.0
