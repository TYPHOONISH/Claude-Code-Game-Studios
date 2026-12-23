extends SceneTree
## Headless logic tests for Vesperrot. Run:
##   godot --headless --path . -s tests/unit/vesperrot/run_tests.gd
## Exit code 0 = all passed. Tests use the game's real tuning.json; save data is not touched
## because every test that finishes a run restores the wallet first.

var _fails := 0
var _checks := 0


func check(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	var game: Node3D = load("res://src/main.gd").new()
	root.add_child(game)
	await process_frame
	_test_wave_defs(game)
	_test_damage_multiplier(game)
	_test_unlocks_and_costs(game)
	_test_stars(game)
	_test_endless_flag(game)
	_test_levels(game)
	_test_rigs(game)
	_test_monsters(game)
	_test_spawn_off_screen(game)
	_test_reload(game)
	_test_hands(game)
	_test_dismember(game)
	_test_living_pictures(game)
	_test_places(game)
	_test_sounds(game)
	_test_single_payout(game)
	print("%d checks, %d failed" % [_checks, _fails])
	quit(1 if _fails > 0 else 0)


func _test_wave_defs(g: Node3D) -> void:
	g.rogue = false
	g.goal = "waves"
	g.cur_waves = g.tuning.missions[0].waves
	var def: Dictionary = g.wave_def(1)
	check(def.has("walker"), "authored wave 1 has walkers")
	g.rogue = true
	var w1: Dictionary = g.wave_def(1)
	var w5: Dictionary = g.wave_def(5)
	check(not w1.has("boss"), "generated wave 1 has no boss")
	check(w5.has("boss"), "generated wave 5 has a boss")
	check(int(w5.walker) > int(w1.walker), "generated waves grow")
	check(w5.has("krasnukh"), "generated wave 5 has a Krasnukh")
	g.rogue = false


func _test_damage_multiplier(g: Node3D) -> void:
	g.upgrades.clear()
	g.perks.clear()
	check(is_equal_approx(g.dmg_mult("rifle"), 1.0), "no upgrades -> x1.0")
	g.upgrades["rifle"] = 2
	check(is_equal_approx(g.dmg_mult("rifle"), 1.4), "rifle level 2 -> x1.4")
	g.perks["dmg"] = 1
	check(is_equal_approx(g.dmg_mult("rifle"), 1.4 * 1.25), "perk stacks multiplicatively")
	g.upgrades.clear()
	g.perks.clear()


func _test_unlocks_and_costs(g: Node3D) -> void:
	g.owned.clear()
	g.upgrades.clear()
	check(g.is_owned("pistol"), "pistol owned by default")
	check(not g.is_owned("minigun"), "minigun locked by default")
	check(g.upgrade_cost("pistol") == int(g.tuning.armory.cost_base), "first upgrade costs the base")
	var coins_before: int = g.total_coins
	g.total_coins = 0
	check(not g.armory_act("minigun"), "cannot unlock without coins")
	g.total_coins = 10000
	check(g.armory_act("minigun") and g.is_owned("minigun"), "unlock with coins")
	check(g.total_coins == 10000 - int(g.tuning.minigun.cost), "unlock charges the cost")
	g.total_coins = coins_before
	g.owned.clear()


func _test_stars(g: Node3D) -> void:
	var saved_coins: int = g.total_coins
	var saved_stars: Dictionary = g.stars_best.duplicate()
	g.rogue = false
	g.cur_mission = 0
	g.hp_max = 100.0
	g.hp = 90.0
	g.best_combo = 9
	g.coins = 50
	g._finish(true)
	check(g.result.stars == 3, "win + healthy + combo = 3 stars")
	g.hp = 10.0
	g.best_combo = 2
	g._finish(true)
	check(g.result.stars == 1, "win only = 1 star")
	g._finish(false)
	check(g.result.stars == 0 and g.result.gain == int(50 * float(g.tuning.death_coin_frac)), "loss: no stars, partial coins")
	g.total_coins = saved_coins
	g.stars_best = saved_stars


func _test_endless_flag(g: Node3D) -> void:
	g.rogue = false
	g.goal = "waves"
	check(not g.endless(), "waves mission is finite")
	g.goal = "survive"
	check(g.endless(), "survive mission generates waves")
	g.goal = "waves"


func _test_levels(g: Node3D) -> void:
	var l1: Dictionary = g.level_info(0)
	check(l1.level == 1 and l1.into == 0, "zero XP is level 1")
	var need1: int = g.xp_for_level(1)
	check(g.level_info(need1 - 1).level == 1, "one XP short stays level 1")
	check(g.level_info(need1).level == 2 and g.level_info(need1).into == 0, "exact XP reaches level 2")
	check(g.xp_for_level(5) > g.xp_for_level(4), "levels get more expensive")
	var xp0: int = g.total_xp
	var gems0: int = g.total_gems
	g.total_xp = 0
	var r: Dictionary = g._grant_xp(need1)
	check(r.ups == 1 and g.total_gems == gems0 + int(g.tuning.xp.level_gems), "a level-up pays crystals")
	g.total_xp = xp0
	g.total_gems = gems0


## Wherever the hero and the camera are, a new enemy appears outside the picture and then walks in.
func _test_spawn_off_screen(g: Node3D) -> void:
	g._start_run()
	var worst := 99.0
	for place in [0.8, 3.0, 8.0, 12.0, 16.0, 21.0, 23.2]:
		for cam_at in [g.cam_half_w() - g.CAM_OVER, 12.0, g.WORLD_W - g.cam_half_w() + g.CAM_OVER]:
			g.hero_x = place
			for kind in ["walker", "suitcase", "coffin", "bride", "granny", "boss"]:
				for i in range(4):
					g.cam.position.x = cam_at
					g._spawn(kind)
					var x: float = g.enemies.back().x
					worst = minf(worst, minf(absf(x - cam_at), absf(x - g.cam_goal())) - g.cam_half_w())
					g.enemies.pop_back().node.queue_free()
	check(worst >= 1.5, "enemies always appear outside the picture (%.2f)" % worst)
	g.hero_x = 0.8
	g.cam.position.x = g.cam_goal()
	g._spawn("spitter")
	var e: Dictionary = g.enemies.back()
	e.x = g.off_screen(true, 2.9)
	e.cd = 0.0
	g._damage(e, 1.0)
	check(not g.in_view(e.x), "a hit does not throw an enemy into the picture")
	g._enemies_update(0.02)
	check(g.spits.is_empty() and e.moving, "nobody shoots from outside the picture")
	for i in range(400):
		g._enemies_update(0.02)
	check(g.in_view(e.x) and not g.spits.is_empty(), "the shooter walks in first, then shoots")


func _check_legless(r: Node3D, kind: String) -> void:
	var worst := 0.0
	var top := 0.0
	for f in range(90):
		r.animate(1.0 / 60.0, true, 0.01, 0.0)
	for f in range(240):
		var p0: float = r.phase
		var a: Vector3 = r.point("root", r.rest("root"))
		r.animate(1.0 / 60.0, true, 0.01, 0.0)
		var b: Vector3 = r.point("root", r.rest("root"))
		top = maxf(top, b.y - r.ps * (r.data.h - r.rest("root").y))
		if r.cfg.has("hop") and p0 < r.phase and r.phase < float(r.cfg.duty):
			worst = maxf(worst, absf((b.x - a.x) * float(r.cfg.face) + 0.01))
	check(top > 0.2, "%s: leaves the ground (%.2f)" % [kind, top])
	check(worst < 0.005, "%s: stands still between hops (%.4f)" % [kind, worst])


## The monsters of the places: a broken coffin lets a walker out, a web slows the hero until he dashes.
func _test_monsters(g: Node3D) -> void:
	g._start_run()
	g._spawn("coffin")
	var c: Dictionary = g.enemies.back()
	c.x = 9.0
	g._damage(c, 9999.0)
	check(g.enemies.back().kind == "walker" and absf(g.enemies.back().x - c.x) < 0.01, "a walker climbs out of the broken coffin")
	g._spawn("granny")
	g.inv = 0.0
	g.dash_t = 0.0
	g.enemies.back().x = g.hero_x + 0.5
	g._spit(g.enemies.back(), 7.0, 1.0)
	g._spits_update(0.03)
	check(g.web_t > 1.0, "the web sticks to the hero")
	for m in g.tuning.missions:
		for w in m.get("waves", []):
			for kind in w:
				check(g.tuning.has(kind) and g.tuning[kind].has("hp"), "%s: %s is a known enemy" % [m.id, kind])
		check(g.tuning.rogue.locals.has(m.place), m.place + " has monsters of its own")


## Every enemy kind has a sound skeleton: valid weights, feet that stay planted, a pose that recovers.
func _test_rigs(g: Node3D) -> void:
	var rig_script: GDScript = load("res://src/soft_rig.gd")
	for kind in ["walker", "runner", "sieve", "boss", "krasnukh", "hooded", "spitter", "suitcase", "coffin", "bride", "granny", "hero"]:
		var r: Node3D = rig_script.new()
		r.setup(kind, float(g.tuning[kind].height))
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/rigs/" + r.cfg.rig + ".json"))
		var ok: bool = raw.bones.size() <= r.MAX_BONES and raw.verts.size() == raw.weights.size()
		for w in raw.weights:
			ok = ok and w[0] < raw.bones.size() and w[1] < raw.bones.size() and w[2] >= 0.0 and w[2] <= 1.0
		for i in range(raw.bones.size()):
			ok = ok and int(raw.bones[i].parent) < i
		check(ok, kind + ": bones and weights are valid")
		for pose in ["idle", "walk", "wind", "hit"]:
			for b in r.cfg[pose]:
				ok = ok and (b in ["x", "y", "jaw"] or r.has_bone(b))
		check(ok, kind + ": every bone named in anim.json exists")
		if r.data.legs.is_empty():               # hops or floats: nothing to plant
			_check_legless(r, kind)
			r.free()
			continue
		# walk: while the foot is down it must move back exactly as fast as the body moves forward
		var dist := 0.004
		for f in range(120):
			r.animate(1.0 / 60.0, true, dist, 0.0)
		var worst := 0.0
		var ankle: Vector2 = r.rest("leg_f3")
		for f in range(200):
			var p0: float = r.phase
			var a: Vector3 = r.point("leg_f3", ankle)
			r.animate(1.0 / 60.0, true, dist, 0.0)
			if p0 > 0.12 and r.phase < float(r.cfg.duty) - 0.12 and r.phase > p0:
				var b2: Vector3 = r.point("leg_f3", ankle)
				worst = maxf(worst, absf((b2.x - a.x) * float(r.cfg.face) + dist))
		check(worst < dist * 0.5, "%s: planted foot does not skate (%.4f)" % [kind, worst])
		r.strike = 0.0
		for f in range(120):
			r.animate(1.0 / 60.0, false, 0.0, 0.0)
		check(r.strike == 1.0 and absf(r.ang[0] - float(r.cfg.idle.get("root", 0.0))) < 0.05, kind + ": returns to rest after a blow")
		r.free()
	var script: GDScript = rig_script
	check(script.hit_curve(0.0) == 0.0 and script.hit_curve(0.25) == 1.0 and script.hit_curve(1.0) == 0.0, "blow curve: out and back")


func _arm(g: Node3D, gun: String) -> void:
	g.loadout = [gun]
	g._start_run()
	g._dress_gun()


## An emptied magazine is refilled from the reserve after the reload time, never beyond it.
func _test_reload(g: Node3D) -> void:
	_arm(g, "rifle")
	var mag := int(g.tuning.rifle.mag)
	var all := int(g.tuning.rifle.ammo)
	check(g.clip.rifle == mag and g.ammo.rifle == all, "run starts with a full magazine")
	check(not g.start_reload(), "a full magazine is not changed")
	g._shoot("rifle")
	check(g.clip.rifle == mag - 1 and g.ammo.rifle == all - 1, "a shot takes one round")
	g.clip.rifle = 0
	g.ammo.rifle = 10
	g._reload_update(0.01)
	check(g.reload_t > 0.0, "an empty magazine starts a reload")
	g._reload_update(float(g.tuning.rifle.reload) + 0.1)
	check(g.reload_t <= 0.0 and g.clip.rifle == 10 and g.ammo.rifle == 10, "the reload takes only what is left")
	g.clip.rifle = 0
	g.ammo.rifle = 0
	check(not g.start_reload(), "nothing to load without ammo")
	_arm(g, "pistol")
	g.clip.pistol = 0
	check(g.start_reload(), "the pistol reloads from endless ammo")
	g._reload_update(float(g.tuning.pistol.reload) + 0.1)
	check(g.clip.pistol == int(g.tuning.pistol.mag), "the pistol magazine is full again")
	_arm(g, "shotgun")
	g.clip.shotgun = int(g.tuning.shotgun.mag) - 1
	g.start_reload()
	check(g.reload_d < float(g.tuning.shotgun.reload), "one shell loads faster than six")


## Every gun picture is there; long guns are held with both hands, the pistol with one.
func _test_hands(g: Node3D) -> void:
	var spec: Dictionary = g.gun.spec()
	for id in spec:
		if id.begins_with("_"):
			continue
		var gd: Dictionary = spec[id]
		var ok: bool = ResourceLoader.exists("res://assets/%s.png" % gd.src) and ResourceLoader.exists("res://assets/sprites/guns/%s_body.png" % id)
		check(ok and ResourceLoader.exists("res://assets/sprites/props/%s.png" % gd.round), "pictures of " + id)
		var long: bool = not id.begins_with("pistol")
		check((int(gd.hands) == 2) == long, id + " hands")
		g.gun.hold(id)
		g.gun.level_now()
		g.gun.reload = -1.0
		g.gun.solve()
		var rig: Node3D = g.hero_rig
		rig.solve(0.0)
		var arm := "arm_b" if long else "arm_f"          # the hand on the trigger: near for long guns, far for the pistol
		var at: Vector2 = g.gun.near_at if long else g.gun.far_at
		var cuff: Vector2 = rig.glob[rig.data.ids[arm + "2"]] * (g.gun.near_wrist if long else g.gun.far_wrist)
		check(g.gun._hand["trigger" if long else "trigger_far"].visible and at.distance_to(g.gun.at(Vector2(gd.grip[0], gd.grip[1]))) < 2.0, id + ": a finger on the trigger")
		check(cuff.distance_to(at) < 42.0, "%s: that hand is on its arm (%d px)" % [id, cuff.distance_to(at)])
		check(g.gun._hand.support.visible == long, id + ": the other hand carries long guns only")
		if long:
			var cuff2: Vector2 = rig.glob[rig.data.ids.arm_f2] * g.gun.far_wrist
			check(cuff2.distance_to(g.gun.at(Vector2(gd.fore[0], gd.fore[1]))) < 48.0, "%s: the far hand is on its arm (%d px)" % [id, cuff2.distance_to(g.gun.far_at)])
		check(g.gun.muzzle.x > 0.6 and absf(g.gun.muzzle.y - g.MUZZLE_Y) < 0.35, id + " points forward at chest height")
	_arm(g, "katana")
	check(g.gun.id == "" and g.gun.blade == "katana", "the katana is a blade, not a gun")
	check(g.gun.BLADE_LONG < float(g.tuning.hero.height) and float(g.tuning.katana.range) > 3.0, "the katana is shorter than the hero, yet its cut reaches past the blade")
	_arm(g, "rifle")
	check(g.gun.id != "" and g.gun.blade == "", "a gun replaces the blade")


## Limbs come off with the damage, the body goes on, and the pieces are cleaned up.
func _test_dismember(g: Node3D) -> void:
	g._start_run()
	g._spawn("walker")
	var e: Dictionary = g.enemies.back()
	var rig: Node3D = e.node
	var full: int = rig.body.mesh.get_faces().size()
	g._damage(e, e.hpmax * 0.4)
	check(rig.lost.size() == 1 and g.limbs.size() == 1, "one limb is lost at 60% health")
	check(rig.body.mesh.get_faces().size() < full, "the lost limb is gone from the body")
	check(not rig.lost.has("head"), "the head stays on while alive")
	check(rig.tear(rig.lost.keys()[0]) == null, "a limb comes off once")
	g._damage(e, e.hpmax, "grenade")
	check(rig.lost.size() >= 5, "a grenade takes a body apart")
	for i in range(200):
		g._limbs_update(0.03)
	check(g.limbs.is_empty(), "torn limbs disappear")
	g._start_run()
	g._spawn("boss")
	var b: Dictionary = g.enemies.back()
	b.x = g.WORLD_W - 0.5
	for i in range(9):
		g._damage(b, b.hpmax * 0.1)
	check(b.node.lame == 0.0, "the boss never loses a leg")
	b.hp = 1000.0
	for i in range(900):
		g._damage(b, 1.0)
	check(b.x >= -1.5 and b.x <= g.WORLD_W + 1.5, "fire cannot push the boss out of the place")
	g._start_run()
	check(g.enemies.is_empty() and g.limbs.is_empty(), "a new run starts clean")


## The menu pictures have their motion maps, and their lamps fit the shader.
func _test_living_pictures(g: Node3D) -> void:
	var spec: Dictionary = g.LivingPicture.spec()
	for k in spec:
		check(ResourceLoader.exists("res://assets/backgrounds/live/%s_a.png" % k) and ResourceLoader.exists("res://assets/backgrounds/live/%s_b.png" % k), "motion maps of " + k)
		check(spec[k].get("lamps", []).size() <= 16 and spec[k].get("movers", []).size() <= 12, k + " fits the shader")


## Every mission has a 3D place with all its materials, a card picture and a sound.
func _test_places(g: Node3D) -> void:
	var places: Dictionary = g.Place3D.places()
	var re := RegEx.create_from_string('"([a-z_0-9]+)\\.webp"')
	for m in g.tuning.missions:
		check(places.has(m.place), m.id + " has a place")
		check(ResourceLoader.exists("res://assets/world/thumb_%s.webp" % m.place), m.id + " has a card picture")
	for hit in re.search_all(FileAccess.get_file_as_string("res://assets/data/world.json")):
		check(ResourceLoader.exists("res://assets/world/" + hit.get_string(1) + ".webp"), "world picture " + hit.get_string(1))
	for k in places:
		if k.begins_with("_"):
			continue
		g.bg_pic.setup(k)
		check(g.bg_pic.get_child_count() > 0, k + " is built")


## Every sound the code asks for exists, and nothing plays when the sound is off.
func _test_sounds(g: Node3D) -> void:
	var re := RegEx.create_from_string('sfx\\.(?:play|later)\\((?:[0-9.]+, )?"([a-z_]+)"')
	for f in ["main", "fx_layer"]:
		for hit in re.search_all(FileAccess.get_file_as_string("res://src/%s.gd" % f)):
			check(g.sfx.has(hit.get_string(1)), "sound " + hit.get_string(1))
	for k in ["shot", "rifle", "shotgun", "minigun", "plasma", "gore", "growl", "big", "brass", "hull", "mag_drop", "crow", "bats", "train", "pump", "pistol_in", "pistol_out", "spin", "deny", "ammo"]:
		check(g.sfx.has(k), "sound " + k)
	for pair in [[1, "+1 кристалл"], [3, "+3 кристалла"], [5, "+5 кристаллов"], [12, "+12 кристаллов"], [22, "+22 кристалла"]]:
		check(g.gems_text(pair[0]) == pair[1], pair[1])
	g.muted = false
	g.music_on = true
	g.cycle_sound()
	check(not g.muted and not g.music_on, "second state: no music")
	g.cycle_sound()
	check(g.muted and g.sfx.muted, "third state: silence")
	g.cycle_sound()
	check(not g.muted and g.music_on, "back to full sound")


## Winning pays once, even when the goal and the last wave are reached in the same frame.
func _test_single_payout(g: Node3D) -> void:
	_arm(g, "pistol")
	g.rogue = false
	g.goal = "kills"
	g.goal_target = 1
	g.kills = 1
	g.coins = 50
	g.wave = g.cur_waves.size()
	g.phase = "fight"
	g.queue = []
	g.enemies.clear()
	var before: int = g.total_coins
	g._physics_process(1.0 / 60.0)
	check(g.mode == "win", "the mission is won")
	check(g.total_coins - before == 50, "coins are paid once, got %d" % (g.total_coins - before))
