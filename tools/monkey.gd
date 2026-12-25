## A restless player without a plan: taps, drags and fights at random and finds what nobody thought of.
## godot --headless --path . -s tools/monkey.gd -- <seed> <actions> [fresh|middle|all|fight]
## Errors come out as Godot prints them; the last line tells where the monkey has been.
extends SceneTree

const SIZES := [Vector2i(1280, 720), Vector2i(1560, 720), Vector2i(1700, 720), Vector2i(1024, 768)]
var rng := RandomNumberGenerator.new()
var g: Node3D
var seen := {}
var odd := {}


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	rng.seed = int(a[0])
	var wealth: String = a[2] if a.size() > 2 else "middle"
	root.size = SIZES[int(a[0]) % SIZES.size()]
	g = load("res://src/main.gd").new()
	root.add_child(g)
	await process_frame
	root.size = SIZES[int(a[0]) % SIZES.size()]
	await process_frame
	if wealth != "fresh":
		var n: int = 205 if wealth == "middle" else g.tuning.missions.size()
		for m in g.tuning.missions.slice(0, n):
			g.stars_best[m.id] = 1 + rng.randi() % 3
		g._front = -1
		g.total_coins = 900000
		g.meta.s.gems = 9000
		g.total_xp = 300000
		g.admin = wealth == "all"
		if wealth in ["all", "fight"]:
			for h in g.meta.d.heroes:
				g.meta.s.heroes[h.id] = true
			for id in g.meta.story.scenes:
				g.meta.s.scenes[id] = true
	var last := ""
	var kinds: Array = g.meta.d.modes.keys() if g.meta.d.modes is Dictionary else []
	kinds = kinds.filter(func(x: String) -> bool: return not x in ["coop", "royale"] and not x.begins_with("_"))
	var round := 0
	for k in range(int(a[1])):
		if wealth == "hunt" and k % 90 == 0:             # one of the huge ones after another
			g.hunt_id = g.hunt.d.bosses[(k / 90) % g.hunt.d.bosses.size()].id
			g._set_mode("bosses")
			g._start_run()
			g.gear.charge = 1.0
		if wealth == "fight" and k % 60 == 0:           # another fight every so often, wherever the monkey is
			round += 1
			_fight(round, kinds)
		var L: Dictionary = g.ui._layout()
		var at: String = g.mode
		seen[at] = seen.get(at, 0) + 1
		_look_at(L, at)
		var names := L.keys()
		var p := Vector2(rng.randf() * root.size.x, rng.randf() * root.size.y)
		if not names.is_empty() and rng.randf() < 0.85:
			last = names[rng.randi() % names.size()]
			var b: Dictionary = L[last]
			var c: Vector2 = b.rect.get_center() if b.has("rect") else b.c
			p = c * g.ui._k + g.ui._at
		g.ui._press(1, p)
		for f in range(1 + rng.randi() % (30 if g.mode == "play" else 3)):
			g._process(rng.randf_range(0.01, 0.09))
		if rng.randf() < 0.2 and g.ui._grip.get("id", -99) == 1:
			g.ui._slide(p + Vector2(rng.randf_range(-400, 400), rng.randf_range(-60, 60)))
		g.ui._release(1)
		for f in range(1 + rng.randi() % 3):
			g._process(0.03)
		if g.mode == "play" and rng.randf() < 0.05 and wealth in ["all", "fight"]:
			g.hp = maxf(g.hp, 5000.0)
		if g.mode == "play" and rng.randf() < 0.01:
			g.hp = 0.5
		if k % 4 == 0:
			await process_frame
	print("SEEN ", seen)
	print("ODD ", JSON.stringify(odd, " "))
	quit()


## A stage or a mode with a random hero and random weapons.
func _fight(n: int, kinds: Array) -> void:
	var guns: Array = g.GUNS.duplicate()
	for id in guns:
		g.owned[id] = true
	g.loadout = [guns[rng.randi() % guns.size()], guns[rng.randi() % guns.size()], "katana"]
	g.meta.s.hero = g.meta.d.heroes[rng.randi() % g.meta.d.heroes.size()].id
	g.dark = rng.randf() < 0.2
	if n % 3 == 0:
		g._set_mode("rogue" if rng.randf() < 0.4 else kinds[rng.randi() % kinds.size()])
	else:
		g._set_mission(rng.randi() % g.tuning.missions.size())
	seen["fight " + (g.game_mode if n % 3 == 0 else g.goal + " " + g.stage.m.get("rule", ""))] = 1
	if g.game_mode == "rogue":                      # the expedition begins on its map, somewhere along the way
		g.set_out()
		g.trail.run().merge({"row": rng.randi_range(-1, 5), "skulls": 300, "circle": rng.randi() % 3}, true)
		return
	g._start_run()
	g.mode = "play"
	g.hp = 9000.0


## Buttons off the screen or lying on one another.
func _look_at(L: Dictionary, at: String) -> void:
	var all: Rect2 = g.ui.whole().grow(2.0)
	var flat := []
	for n in L:
		if not L[n].has("rect") or L[n].get("hidden", false):
			continue
		var r: Rect2 = L[n].rect
		if not all.encloses(r) and not n.begins_with("card_") and not n.begins_with("tier_"):
			odd["%s/%s off %s" % [at, n, root.size]] = str(r)
		for q in flat:
			var o: Rect2 = r.intersection(L[q].rect)
			if minf(o.size.x, o.size.y) > 14.0 and not L[q].rect.encloses(r) and not r.encloses(L[q].rect):
				odd["%s/%s over %s %s" % [at, n, q, root.size]] = str(o)
		flat.append(n)
