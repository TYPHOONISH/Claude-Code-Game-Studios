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
	_test_edges(game)
	_test_meta(game)
	_test_economy(game)
	_test_account(game)
	_test_words(game)
	_test_story(game)
	_test_modes(game)
	_test_journeys(game)
	_test_quick_tap(game)
	_test_coop(game)
	_test_foes(game)
	_test_bodies(game)
	_test_gear(game)
	_test_menus(game)
	_test_showroom(game)
	_test_cards(game)
	_test_stage(game)
	_test_arena(game)
	_test_acts(game)
	_test_packs(game)
	_test_quality(game)
	_test_boss_moves(game)
	_test_flow(game)
	_test_trail(game)
	_test_boons(game)
	_test_loading(game)
	_test_nightmare(game)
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
	g.goal = "waves"
	g.cur_waves = g.tuning.missions[0].waves
	var def: Dictionary = g.wave_def(1)
	check(def.has("walker"), "authored wave 1 has walkers")
	var w1: Dictionary = g.made_wave(1)
	var w5: Dictionary = g.made_wave(5)
	check(not w1.has("boss"), "generated wave 1 has no boss")
	check(w5.has("boss"), "generated wave 5 has a boss")
	check(int(w5.walker) > int(w1.walker), "generated waves grow")
	check(w5.has("krasnukh"), "generated wave 5 has a Krasnukh")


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
	check(g.upgrade_cost("pistol") == int(g.tuning.armory.costs[0]), "first upgrade costs the base")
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
			for kind in ["walker", "hound", "coffin", "bride", "granny", "boss"]:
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
	g.enemies.back().face = -1
	g._spit(g.enemies.back(), 7.0, 1.0)
	g._spits_update(0.03)
	check(g.web_t > 1.0, "the web sticks to the hero")
	for m in g.tuning.missions:
		for w in m.get("waves", []):
			for kind in w:
				if kind == "foe":                    # the marked enemy: its kind stands in the stage itself
					kind = m.foe
				check(g.tuning.has(kind) and g.tuning[kind].has("hp"), "%s: %s is a known enemy" % [m.id, kind])
		check(g.tuning.rogue.locals.has(m.place), m.place + " has monsters of its own")


## The monsters of the locations: numbers, pictures, a home, and the stages that bring them.
func _test_foes(g: Node3D) -> void:
	var foes: Array = []
	for key in g.Packs.data().foes:
		if key.begins_with("foes"):
			foes += g.Packs.data().foes[key]
	check(foes.size() == 48, "two monsters for each of the 24 locations")
	var met := {}
	for i in range(g.tuning.missions.size()):
		for w in g.tuning.missions[i].get("waves", []):
			for k in w:
				if k in foes:
					met[k] = int(met.get(k, 0)) + 1
	for k in foes:
		check(g.tuning.has(k) and int(met.get(k, 0)) >= 10, "%s is met on his own ground (%d waves)" % [k, int(met.get(k, 0))])
		var c: Dictionary = g.EnemyCast.data().get(k, {})
		check(c.get("walk", []).size() == 8 and c.get("act", []).size() == 8 and c.get("parts", []).size() == 4 and ResourceLoader.exists(g.EnemyCast.file(k, "walk")), "%s has all his pictures" % k)
		var d: Dictionary = g.tuning[k]
		check(g.sfx.has(d.get("cry", "")) and g.sfx.has(d.get("end", "")), "%s has a voice of his own" % k)
		if d.has("split"):
			check(g.tuning.has(d.split), "%s falls apart into somebody" % k)
		if d.has("look") and not d.look in ["round", "shard"]:
			check(g.tuning.throws.has(d.look), "%s throws something known" % k)
	for m in g.tuning.missions:
		check(not g.tuning.rogue.locals.get(m.place, []).filter(func(k: String) -> bool: return k in foes).is_empty(), "%s has a monster of its own" % m.place)


## The bosses of the stages: each has a body of his own that nobody of the crowd wears (tools/boss_bodies.py).
func _test_bodies(g: Node3D) -> void:
	var worn := {}
	for m in g.tuning.missions:
		if not m.has("boss_name"):
			continue
		var b: String = m.get("body", "")
		if b == "":
			check(m.id in ["lab_heart", "roof_third"], "%s has a boss of his own" % m.id)
			continue
		check(not worn.has(b) and not g.tuning.has(b), "%s is met once" % b)
		worn[b] = true
		var c: Dictionary = g.EnemyCast.data().get(b, {})
		check(c.get("walk", []).size() == 4 and c.get("act", []).size() == 8 and ResourceLoader.exists(g.EnemyCast.file(b, "walk")), "%s has all his pictures" % b)
		check(g.Packs.of_foes([b]).size() == 1, "%s is in one part" % b)
	var i: int = g.mission_index("metro_08")
	g._set_mission(i)
	g.mode = "play"
	g._start_run()
	g.enemies.clear()
	check("b_metro_08" in g._run_looks() and not "b_metro_08" in g._run_kinds(), "his pictures are loaded, his strength is that of his kind")
	g._spawn("foe")
	var e: Dictionary = g.enemies.back()
	check(e.kind == "sieve" and e.node.kind == "b_metro_08", "the inspector wears his own body")
	e.node.headless = false
	g._dismember(e, "katana")
	check(not e.node.headless, "and stays in one piece")
	g._spawn("sieve")
	check(g.enemies.back().node.kind == "sieve", "the crowd does not")
	g.enemies.clear()
	g.game_mode = "horde"
	check(g.boss_body("boss").begins_with("b_"), "the endless night borrows one of them")
	g._set_mission(i)


## The six abilities: opened by the story, charged by kills, paid for, and what each does.
func _test_gear(g: Node3D) -> void:
	var q: Node = g.gear
	var stars: Dictionary = g.stars_best.duplicate()
	for m in g.tuning.missions:
		g.stars_best[m.id] = 1
	g._set_mission(0)
	g.mode = "play"
	g._start_run()
	g.enemies.clear()
	check(q.d.order.size() == 6, "six abilities")
	for id in q.d.order:
		q.clear()
		check(q.has(id), "the story brings %s" % id)
		g.meta.s.ability = id
		g.hp = g.hp_max * 0.5
		var foe: Dictionary = g._put_enemy("walker", g.hero_x + 2.5, 2.4, Color.WHITE, 5000.0)
		q.charge = 0.5
		check(not q.use(), "%s waits for its charge" % id)
		q.charge = 1.0
		check(q.use() and q.charge < 0.1, "%s is used up" % id)
		var t := 0.0
		while t < 6.0:
			t += 1.0 / 30.0
			g.ui._down["fire"] = id == "mech"
			if id == "mech" and t > 3.0 and t < 3.1:
				g.ui.press("dash") if g.ui.has_method("press") else null
			g.step(1.0 / 30.0)
			foe.x = clampf(foe.x, g.hero_x + 1.6, g.hero_x + 5.0)
		g.ui._down["fire"] = false
		check(id == "stasis" or foe.hp < foe.hpmax, "%s hurts (%s, hp %d, %s)" % [id, g.mode, g.hp, q.things])
		if id == "mech":
			var bot: Node3D = q.mech.node
			bot.animate(0.5, false, 0.0, 0.0)
			var pose: String = bot.shown
			var stands: Transform3D = bot._mi.transform
			var tip: Vector2 = bot.fire()
			bot.animate(0.0, false, 0.0, 0.0)
			check(bot.shown == pose and bot._mi.transform.is_equal_approx(stands) and bot._slide.max() == 1.0 and tip.x > 3.0, "only a barrel moves when the robot shoots")
			var before: float = g.hp
			check(q.riding() and q.mech.phase == "run", "the hero sits in the robot")
			g.inv = 0.0
			g._hurt(20.0)
			check(g.hp == before and q.mech.hp < q.mech.hpmax, "the robot takes the blows")
			q._burst()
			check(not q.riding() and g.inv > 0.0, "and the hero jumps out unhurt")
		if id == "dome":
			g.hero_x = q.dome.get("x", g.hero_x)
			check(q.sheltered(g.hero_x) or q.dome.is_empty(), "nothing reaches whoever stands under the dome")
		if id == "stasis":
			q.stop_time(2.0, true)
			check(q.held(foe) and q.wound() > 1.0, "the dead stand still and are hurt more")
		for e in g.enemies:
			e.node.queue_free()
		g.enemies.clear()
		g.bullets.clear()
	q.clear()
	g.stars_best = stars
	g.meta.s.ability = ""
	g.mode = "title"


const Place3D := preload("res://src/world_3d.gd")
const KINDS := ["walker", "runner", "sieve", "boss", "krasnukh", "hooded", "spitter", "hound", "coffin", "bride", "granny"]


## Every enemy kind has all its poses; walking turns through the gait, a blow shows wind-up and hit, then rest.
func _test_rigs(g: Node3D) -> void:
	var script: GDScript = load("res://src/enemy_cast.gd")
	for kind in KINDS:
		var r: Node3D = script.new()
		r.setup(kind, float(g.tuning[kind].height))
		check(r.cfg.walk.size() == 8 and r.cfg.act.size() == 8 and r.cfg.parts.size() == 4, kind + ": eight steps, eight poses, four parts")
		var inside := true
		for sheet in ["walk", "act", "parts"]:
			var t: Texture2D = load(g.EnemyCast.file(kind, sheet))
			for f in r.cfg[sheet]:
				inside = inside and f.rect[0] + f.rect[2] <= t.get_width() and f.rect[1] + f.rect[3] <= t.get_height()
		check(inside, kind + ": every pose lies on its sheet")
		var seen := {}
		for f in range(240):
			r.animate(1.0 / 60.0, true, float(r.cfg.stride) / 60.0, 0.0)
			seen[r.shown] = true
		check(seen.size() == 8 + int(seen.has("act0")), kind + ": the gait uses all its pictures")
		r.animate(1.0 / 60.0, false, 0.0, 0.8)
		check(r.shown == "act1", kind + ": winds up before a blow")
		r.strike = 0.0
		r.animate(1.0 / 60.0, false, 0.0, 0.0)
		check(r.shown == "act2", kind + ": strikes")
		for f in range(90):
			r.animate(1.0 / 60.0, false, 0.0, 0.0)
		check(r.shown == "act0", kind + ": returns to rest after a blow")
		r.hurt = 1.0
		r.animate(1.0 / 60.0, false, 0.0, 0.0)
		check(r.shown == "act3", kind + ": flinches")
		r.animate_death(0.016, 0.1)
		check(r.shown == "act4", kind + ": is thrown off its feet")
		r.animate_death(0.016, 0.7)
		check(r.shown == "act5", kind + ": lies dead")
		r.free()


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


## Every weapon and weapon skin has six whole poses of the hero; the barrel points forward; reloads tell their steps.
func _test_hands(g: Node3D) -> void:
	var c: Node3D = g.gun
	var arts: Array = ["pistol", "rifle", "shotgun", "minigun", "plasma", "katana"]
	for sk in g.tuning.skins:
		if g.tuning.skins[sk].item != "hero" and not g.tuning.skins[sk].has("accent"):
			arts.append(sk)
	for art in arts:
		check(c.sheets.has(art) and c.sheets[art].size() == 6, art + " has six poses of its own")
	check(c.sheets.legs.size() == 8 and c.sheets.stand.size() == 6, "eight running steps and six stands")
	var spec: Dictionary = c.spec()
	for id in spec:
		if id.begins_with("_"):
			continue
		check(ResourceLoader.exists("res://assets/sprites/props/%s.png" % spec[id].round), "the rounds of " + id)
		c.hold(id)
		c.aim_now()
		c.reload = -1.0
		c.tick(1.0, false, 0.0)
		check(c.muzzle.x > 0.8 and c.muzzle.y > 1.4 and c.muzzle.y < 2.6, "%s points forward (%.2f, %.2f)" % [id, c.muzzle.x, c.muzzle.y])
		var seen := {}
		c.shells = 2
		c.events.clear()
		for i in range(101):
			c.reload = i / 100.0
			c.solve()
			seen[c.upper] = true
		var want: Array = ["out", "in", "rack"] if spec[id].reload == "mag" else ["shell", "shell", "rack"]
		check(c.events == want and seen.size() >= 4, id + ": the reload shows and tells every step")
		c.reload = -1.0
		c.events.clear()
	_arm(g, "katana")
	check(g.gun.id == "" and g.gun.blade == "katana", "the katana is a blade, not a gun")
	var cuts := {}
	for up in [false, true]:
		c.blade_up = up
		for i in range(30):
			c.cut = i / 30.0
			c.solve()
			cuts[c.upper] = true
	check(cuts.size() == 6, "both cuts together use all six poses of the blade")
	c.cut = 1.0
	_arm(g, "rifle")
	check(g.gun.id != "" and g.gun.blade == "", "a gun replaces the blade")
	c.tick(0.5, true, 0.3)
	check(c.lower.begins_with("legs"), "he runs on his legs")


## A blast leaves only pieces, a blade takes the head, and the pieces are cleaned up.
func _test_dismember(g: Node3D) -> void:
	check(not g.adult(), "a new player sees no gore")
	g._start_run()
	g._spawn("walker")
	g._damage(g.enemies.back(), 9999.0, "grenade")
	check(g.limbs.is_empty() and not g.enemies.back().node.burst, "without 18+ nothing is torn off")
	g.meta.s.set.adult = true
	g._start_run()
	g._spawn("walker")
	var arm: Dictionary = g.enemies.back()
	g.tuning.gore.arm = 1.0
	g._damage(arm, arm.hpmax * 0.5, "pistol")
	check(arm.node.torn == "arm" and g.limbs.size() == 1, "18+: a wounded walker loses an arm and walks on")
	g.tuning.gore.legs = 1.0
	g._start_run()
	g._spawn("walker")
	var low: Dictionary = g.enemies.back()
	g._damage(low, low.hpmax * 0.7, "shotgun")
	check(low.node.torn == "legs" and low.get("crawl", false) and g.limbs.size() == 2, "18+: a blast takes the legs, he crawls")
	low.node.animate(0.016, true, 0.02, 0.0)
	check(low.node.shown.begins_with("torn"), "he is drawn crawling")
	g.tuning.gore.arm = 0.0
	g.tuning.gore.legs = 0.0
	g._start_run()
	g._spawn("walker")
	var e: Dictionary = g.enemies.back()
	g._damage(e, e.hpmax * 0.4)
	check(g.limbs.is_empty() and not e.node.headless, "a wounded enemy is still whole")
	g._damage(e, e.hpmax, "grenade")
	check(e.node.burst and g.limbs.size() == 6, "a grenade takes a body apart")
	g._spawn("walker")
	var k: Dictionary = g.enemies.back()
	g._damage(k, k.hpmax, "katana")
	check(k.node.headless and g.limbs.size() == 7, "the katana takes the head")
	k.node.animate_death(0.016, 0.8)
	check(k.node.shown == "act7", "the headless body lies down")
	for i in range(200):
		g._limbs_update(0.03)
	check(g.limbs.is_empty(), "torn limbs disappear")
	g._start_run()
	g._spawn("boss")
	var b: Dictionary = g.enemies.back()
	b.x = g.WORLD_W - 0.5
	b.hp = 1000.0
	for i in range(900):
		g._damage(b, 1.0)
	check(b.x >= -g.CAM_OVER and b.x <= g.WORLD_W + g.CAM_OVER, "fire cannot push the boss out of the place")
	g._start_run()
	check(g.enemies.is_empty() and g.limbs.is_empty(), "a new run starts clean")


## The menu pictures have their motion maps, and their lamps fit the shader.
func _test_living_pictures(g: Node3D) -> void:
	for id in g.meta.d.modes.keys() + ["daily"] + g.arena.d.event.list.map(func(e: Dictionary) -> String: return e.id):       # every card of the arena has a painting of its own
		check(id == "event" or ResourceLoader.exists("res://assets/world/thumb_m_%s.webp" % id), "a card for the mode " + id)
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
	for f in DirAccess.get_files_at("res://src"):    # all of them: the buttons of the lobby were silent until 2026-12-25
		if f.ends_with(".gd"):
			for hit in re.search_all(FileAccess.get_file_as_string("res://src/" + f)):
				check(g.sfx.has(hit.get_string(1)), "sound %s of %s" % [hit.get_string(1), f])
	for q in g.hunt.d.bosses:
		check(not q.titan.voice.is_empty() and q.titan.voice.all(func(v: Array) -> bool: return g.sfx.has(v[0])), q.id + " has a voice of his own")
	for k in ["shot", "rifle", "shotgun", "minigun", "plasma", "gore", "growl", "big", "brass", "hull", "mag_drop", "crow", "bats", "train", "pump", "pistol_in", "pistol_out", "spin", "deny", "ammo"]:
		check(g.sfx.has(k), "sound " + k)
	for pair in [[1, "+1 кристалл"], [3, "+3 кристалла"], [5, "+5 кристаллов"], [12, "+12 кристаллов"], [22, "+22 кристалла"]]:
		check(g.gems_text(pair[0]) == pair[1], pair[1])
	g.meta.s.set.music = 0.0
	g.apply_settings()
	check(g.sfx.music_vol == 0.0 and g.sfx.sound_vol > 0.0, "music can be off with the sounds on")
	g.meta.s.set.music = 0.8
	g.apply_settings()


## Winning pays once, even when the goal and the last wave are reached in the same frame.
func _test_single_payout(g: Node3D) -> void:
	_arm(g, "pistol")
	g.goal = "kills"
	g.goal_target = 1
	g.kills = 1
	g.coins = 50
	g.wave = g.cur_waves.size()
	g.phase = "fight"
	g.queue = []
	g.enemies.clear()
	var before: int = g.total_coins
	g.step(1.0 / 60.0)
	check(g.mode == "win", "the mission is won")
	check(g.total_coins - before == 50, "coins are paid once, got %d" % (g.total_coins - before))


## The hero can walk until he touches the edge of the picture, on both sides.
func _test_edges(g: Node3D) -> void:
	_arm(g, "pistol")
	for side in [-1.0, 1.0]:
		g.hero_x = side * 100.0
		g.moving = false
		g._hero_update(1.0 / 60.0)
		g.cam.position.x = g.cam_goal()
		var gap: float = g.cam_half_w() - absf(g.hero_x - g.cam.position.x)
		check(absf(gap - g.EDGE) < 0.05, "side %d: the hero stands %.2f from the edge of the picture" % [int(side), gap])
	g.hero_x = 12.0
	g.cam.position.x = g.cam_goal()


## Skills, tasks, gifts, study, pass: assets/data/meta.json.
func _test_meta(g: Node3D) -> void:
	var m: RefCounted = g.Meta.new()
	check(m.points_left(1) == 0 and m.points_left(4) == 3, "a skill point per level")
	check(not m.learn("heal", 9), "the second skill waits for the first")
	check(m.learn("hp", 2) and not m.learn("hp", 2), "a point is spent once")
	m.new_day(100)
	var first: Array = m.s.tasks.duplicate(true)
	check(first.size() == 3, "three tasks a day")
	m.new_day(100)
	check(m.s.tasks == first, "the same day keeps its tasks")
	var td: Dictionary = m.d.tasks[m.s.tasks[0].i]
	if td.get("best", false):
		m.best(td.what, int(td.n))
	else:
		m.add(td.what, int(td.n))
	check(m.task_done(0) and not m.take_task(0).is_empty() and m.take_task(0).is_empty(), "a task pays once")
	check(not m.take_gift(100).is_empty() and m.take_gift(100).is_empty(), "one gift a day")
	check(m.gift_index(101) == 1, "tomorrow brings the second gift")
	check(m.gift_index(130) == 0, "a long absence starts the week again")
	for i in range(25):
		m.killed("walker", "pistol", false)
	check(m.study_rank("walker") == 2 and m.hunt_mult("walker", "pistol") > 1.0, "study makes the hunt easier")
	check(m.take_study("walker") > 0 and m.take_study("walker") == 0, "study pays once")
	m.s.pass_xp = int(m.d["pass"].tier_xp) * 2
	check(m.take_pass().size() == 2 and m.take_pass().is_empty(), "the free track pays once")
	m.s.gold = true
	check(m.take_pass().size() == 2, "the golden track opens what is behind")
	for t in m.d["pass"].tiers:
		for way in ["free", "gold"]:
			check(not t[way].has("hero"), "heroes come with the story, not with the pass")
			check(not t[way].has("skin") or way == "gold" and g.tuning.skins[t[way].skin].has("pass"), "the pass gives skins of its own on the golden road")
	var copy: RefCounted = g.Meta.new()
	copy.restore(m.s)
	check(copy.s.pass_xp == m.s.pass_xp and copy.rank("hp") == 1, "the state survives a save")
	copy.restore({"skills": 5})
	check(copy.s.skills is Dictionary, "a broken save does no harm")
	check(m.trial(5, {}) == m.trial(5, {}), "the trial is the same all day")


## Money: skins only for dollars, a sale for crystals, seasons, blueprints, boosters, the privilege for a time.
func _test_economy(g: Node3D) -> void:
	var scr: RefCounted = g.ui.screens
	g.wipe()
	for id in g.tuning.skins:
		var sd: Dictionary = g.tuning.skins[id]
		check(float(sd.usd) > 0.0 and not sd.has("cost") and not sd.has("gems"), id + " is sold for dollars only")
	g.total_coins = 99999
	g.total_gems = 99999
	for q in [[950, "950"], [1000, "1к"], [2000, "2к"], [8839, "8,83к"], [12000, "12к"], [100000, "100к"], [1000154, "1М"], [2500000, "2,5М"], [999999, "999к"], [-1500, "-1,5к"]]:
		check(g.ui.sum(q[0]) == q[1], "%d is written %s, not %s" % [q[0], q[1], g.ui.sum(q[0])])
	for q in [[1347, "1,35к"], [9999, "10к"], [999999, "1М"], [1500, "1,5к"]]:
		check(g.ui.sum(q[0], true) == q[1], "a price of %d is written %s, not %s" % [q[0], q[1], g.ui.sum(q[0], true)])
	_voices(g)
	_joints()
	_moved()
	check(not g.armory_act("rifle_gold") and g.total_coins == 99999, "coins do not buy a skin")
	for good in g.meta.d.shop.items:
		check(not (good.get("give", {}).has("gems") and good.has("cost")), good.id + ": crystals are never sold for game money")
	g.admin = true
	scr.ask = {}
	scr.buy_skin("rifle_gold", 2.99)
	check(not g.is_owned("rifle_gold") and "$2.99" in scr.ask.text, "a skin asks for its price in dollars")
	scr.ask.yes.call()
	scr.ask = {}
	g.admin = false
	check(g.is_owned("rifle_gold") and g.total_gems == int(g.meta.d.admin.gems), "and is given after the consent; the owner's purse is full again after every save")
	g.total_gems = 99999
	var m: RefCounted = g.meta
	var keep: int = g.day
	var friday: int = m.day_of("2027-02-05")
	check(m.sale_on(friday) and m.sale_on(friday + 2) and not m.sale_on(friday + 3) and not m.sale_on(friday - 1), "the sale runs from Friday to Sunday")
	check(m.sale_on(m.day_of("2026-12-30")), "and on the holidays")
	check(m.week(friday) == m.week(friday + 2) and m.week(friday + 3) == m.week(friday) + 1, "a week begins on Monday")
	g.day = friday
	var id: String = scr.sale()
	check(id != "" and not g.is_owned(id) and id != scr.offer(), "the sale has its own skin")
	scr._buy({"id": "sale"})
	scr.ask.yes.call()
	scr.ask = {}
	check(g.is_owned(id) and g.total_gems == 99999 - scr.sale_price(id) and scr.sale() == "", "one skin a week for crystals")
	g.day = friday + 4
	check(scr.sale() == "", "no sale on a Tuesday")
	for i in range(40):
		g.day = friday + i
		check(scr.offer_price(scr.offer()) < float(g.tuning.skins[scr.offer()].usd), "the skin of the day is cheaper")
	m.add_vip(100)
	check(m.vip(100) and m.vip(99 + int(m.d.vip.days)) and not m.vip(100 + int(m.d.vip.days)), "the privilege lasts its days")
	m.add_vip(110)
	check(m.vip(99 + 2 * int(m.d.vip.days)), "a second one is added to the first")
	# blueprints pay only for the dear levels
	g.upgrades.clear()
	m.s.plans = 1
	g.total_coins = 0
	check(not g.buy_upgrade("rifle") and m.s.plans == 1, "a cheap level does not take a blueprint")
	g.upgrades["rifle"] = 2
	var road: Dictionary = g.stars_best
	g.stars_best = {}
	check(not g.buy_upgrade("rifle") and m.s.plans == 1 and g.cap_place(2, 15) == m.d.chapters[0].name, "no money and no blueprint buys more than the story has opened")
	g.stars_best = {m.d.chapters[0].missions.back(): 1}
	check(g.buy_upgrade("rifle") and m.s.plans == 0 and g.upgrade_level("rifle") == 3, "a blueprint pays for a dear one")
	g.stars_best = road
	_test_growth(g)
	_test_ranks(g)
	check(not g.buy_upgrade("rifle"), "without it coins are needed")
	# a booster doubles one run
	g.goal = "waves"
	g.game_mode = "story"
	m.s.boost = 1
	g.coins = 100
	g._finish(true)
	var twice: int = g.result.gain
	g.coins = 100
	g._finish(true)
	check(m.s.boost == 0 and twice == 2 * int(g.result.gain), "a booster doubles the pay of one run")
	check(m.first_win("escape", 50) and not m.first_win("escape", 50) and m.first_win("escape", 51), "crystals of a mode once a day")
	# a skin won again pays crystals
	g.owned.erase("yuki_kitsune")
	g.total_gems = 0
	g.grant({"skin": "yuki_kitsune"})
	check(g.is_owned("yuki_kitsune") and g.total_gems == 0, "the pass brings a costume")
	g.grant({"skin": "yuki_kitsune"})
	check(g.total_gems == ceili(float(g.tuning.skins.yuki_kitsune.usd) * float(m.d.shop.again_per_usd)), "a second time crystals")
	# heroes come with the story only
	for h in m.d.heroes:
		check(h.id == "vesper" or h.has("after"), h.id + " joins in the story")
		if h.has("after"):
			check(m.story.after[h.after] == "meet_" + h.id and m.story.scenes.has("meet_" + h.id), h.id + " is met in a scene of his own")
			m.s.heroes.erase(h.id)
			g.play_scene("meet_" + h.id, func() -> void: g.mode = "map")
			g.scene_next(true)
			check(m.s.heroes.get(h.id, false), h.id + " is in the squad after the scene")
	# a costume belongs to the hero it was sewn for
	g.owned["grom_bear"] = true
	g.owned["hero_frost"] = true
	g.skin.clear()
	g.armory_act("grom_bear")
	check(g.costume() == "" and g.skin == {"grom": "grom_bear"}, "Vesper does not wear the bear")
	m.s.hero = "grom"
	check(g.costume() == "grom_bear" and scr.dresses("grom") == ["grom_bear"], "Grom does")
	g.armory_act("hero_frost")
	check(g.costume() == "grom_bear", "the frost of Vesper does not touch him")
	m.s.hero = "vesper"
	check(g.costume() == "hero_frost", "and is on Vesper")
	g.skin.clear()
	# the shop changes every night
	g.owned.clear()
	var seen := {}
	for i in range(40):
		g.day = friday + i
		var now: Array = scr.showcase()
		g.day += 1
		for sid in scr.showcase():
			check(not now.has(sid), "tomorrow other skins are sold")
		for sid in now:
			seen[sid] = true
			check(not g.tuning.skins[sid].has("pass"), "skins of the pass are not in the shop")
	for sid in g.tuning.skins:
		check(seen.has(sid) or g.tuning.skins[sid].has("pass"), sid + " can be got")
	check(scr._skin_state("yuki_kitsune")[2] == false, "a costume of the pass has no price")
	check(m.to_reset() > 0 and m.to_reset() <= 86400, "the clock of the shop runs")
	# a weapon shows its skins
	scr.item = "pistol"
	scr.skins_open = true
	g.mode = "weapon"
	var row: Dictionary = g.ui._layout()
	check(row.wskin0.wskin == "" and row.wskin1.wskin == "pistol_ice", "a weapon shows its skins, closed ones too")
	scr.skins_open = false
	# seasons
	var p: Dictionary = m.d["pass"]
	var first := int(p.start)
	check(m.season_of(first) == 1 and m.season_of(first + int(p.days) - 1) == 1 and m.season_of(first + int(p.days)) == 2, "a season lasts its days")
	check(m.season_left(first) == int(p.days) and m.season_left(first + int(p.days) - 1) == 1, "the last day is counted")
	m.s.season = 1
	m.s.pass_xp = int(p.tier_xp) * 3
	m.s.pass_free = {}
	m.s.pass_gold = {}
	m.s.gold = true
	var rest: Array = m.new_season(first + int(p.days))
	check(rest.size() == 6 and m.s.pass_xp == 0 and not m.s.gold and m.s.season == 2, "a new season pays what was left and starts over")
	check(m.new_season(first + int(p.days) + 1).is_empty(), "only once")
	g.day = keep
	g.wipe()


## Every scene, beast, chapter and icon the data names exists.
func _test_story(g: Node3D) -> void:
	var st: Dictionary = g.meta.story
	for id in st.order:
		check(st.scenes.has(id) and st.scenes[id].lines.size() > 0, "scene " + id)
	for id in st.scenes:
		check(st.order.has(id), id + " is in the diary")
		for l in st.scenes[id].lines:
			check(not l.has("who") or st.names.has(l.who), id + " has known speakers")
	for m in g.tuning.missions:
		var homes := 0
		for c in g.meta.d.chapters:
			homes += 1 if c.get("missions", []).has(m.id) else 0
		check(homes == 1, m.id + " is on the map once")
	check(st.beasts.size() == 65, "seventeen beasts and two of each location")
	for b in st.beasts:
		check(g.tuning.has(b.id) and g.ITEM_NAMES.has(b.weak) and ResourceLoader.exists("res://assets/ui/heads/%s.png" % b.id), "beast " + b.id)
	for id in g.meta.d.skills.nodes:
		check(ResourceLoader.exists("res://assets/sprites/icons/%s.png" % g.meta.d.skills.nodes[id].icon), "icon of " + id)
	g.play_scene("intro", func() -> void: g.mode = "map")
	for i in range(st.scenes.intro.lines.size()):
		check(g.mode == "scene", "the scene goes on")
		g.scene_next()
	check(g.mode == "map" and not g.meta.scene_new("intro"), "a scene ends once and is remembered")


## The side modes start, end and pay.
func _test_modes(g: Node3D) -> void:
	g.loadout = ["pistol"]
	for id in ["bosses", "timed", "daily"]:
		g._set_mode(id)
		g._start_run()
		check(g.mode == "play" and g.game_mode == id, id + " starts")
		check(g.endless() == (id in ["timed", "daily"]) or not g.cur_waves.is_empty(), id + " has enemies to send")
		g.coins = 100
		g.wave = 1
		var before: int = g.total_coins
		g._finish(id != "timed")
		check(g.total_coins > before and g.result.has("head"), id + " pays")
	g._set_mission(0)
	g._start_run()
	g.rage = 1.0
	var plain: float = g.dmg_mult("pistol")
	check(g.go_wild() and g.dmg_mult("pistol") > plain and not g.go_wild(), "rage hits harder and is spent")
	g.rage_t = 0.0
	g.hp = 0.0
	g.step(1.0 / 60.0)
	check(g.mode == "play" and g.fall_t > 0.0, "the hero falls before the results")
	g._spawn("walker")
	g.enemies.back().x = g.hero_x + 3.0
	for i in range(int(float(g.tuning.swarm.time) * 60.0) - 20):
		g.step(1.0 / 60.0)
	check(g.gun.lower == "down%d" % g.gun.LYING and g.enemies.back().node.shown.begins_with("feed"), "he lies and what is near feeds")
	for i in range(40):
		g.step(1.0 / 60.0)
	check(g.mode == "over", "then the run is over")


## Through the moving metro train: carriages, the oncoming train between them, the door at the end.
func _test_ride(g: Node3D) -> void:
	var cars: Dictionary = g.Place3D.places().carriage.cars
	var rides: Array = g.tuning.missions.filter(func(m: Dictionary) -> bool: return m.get("rule", "") == "ride")
	check(rides.size() >= 2, "several stages lead through a train")
	for m in rides:
		var out: float = float(m.target) + 3.0
		check(absf(g.Place3D.TrainCar.middle_near(cars, out) - out) < 0.01, "the way out of %s is in the middle of a carriage" % m.id)
	g._set_mission(g.mission_index(rides[0].id))
	g._start_run()
	check(g.bg_pic.car != null and is_equal_approx(g.bg_pic.car.exit_x, g.finish_x()), "the door to the station is where the way ends")
	check(g.carriage() == [1, 7], "it starts in the first of seven carriages")
	g.hero_x = float(cars.first)
	g.hp = 9999.0
	for i in range(4):
		g.step(1.0 / 60.0)
		g.bg_pic._process(1.0 / 60.0)
	check(g.carriage()[0] == 2, "past the gangway he is in the second")
	g.hero_x = g.finish_x() - 5.0
	g.step(1.0 / 60.0)
	check(g.bg_pic.go < 0.5, "the train slows down before the station")
	g.hero_x = g.finish_x()
	g.step(1.0 / 60.0)
	check(g.lift_t >= 0.0 and g.bg_pic.go < 0.05, "and stands when he is at the door")
	for i in range(200):
		g.step(1.0 / 60.0)
	check(g.mode == "win", "and he gets out")
	g._start_run()
	check(g.bg_pic.go == 1.0 and g.bg_pic.car.open == 0.0, "another try starts in a moving train with the door shut")


## The road to the plane, the survivor and the camp.
func _test_journeys(g: Node3D) -> void:
	g._set_mode("escape")
	g._start_run()
	var full: int = g.metres_left()
	check(g.goal == "reach" and full >= 60, "the escape shows the metres to the plane")
	g.hero_x += 10.0
	check(g.metres_left() == full - 10, "ten steps right are ten metres less")
	g.hero_x = g.finish_x()
	g.step(1.0 / 60.0)
	check(g.lift_t >= 0.0, "at the plane it takes off")
	for i in range(200):
		g.step(1.0 / 60.0)
	check(g.mode == "win", "and the escape is won")
	_test_ride(g)
	g._set_mode("escort")
	g._start_run()
	check(not g.friend.is_empty() and g.friend.hp > 0.0, "a survivor walks with the hero")
	g._hurt_friend(99999.0)
	for i in range(200):
		g.step(1.0 / 60.0)
	check(g.mode == "over", "the run is lost with the survivor")
	g._set_mode("defend")
	g._start_run()
	check(not g.camp.is_empty(), "the camp stands behind the hero")
	for i in range(8):
		g._spawn("walker")
		check(g.enemies.back().x > g.hero_x, "the crowd comes only from the right")
	g._hurt_camp(99999.0)
	for i in range(200):
		g.step(1.0 / 60.0)
	check(g.mode == "over", "the run is lost with the camp")
	g._set_mission(0)
	g.mode = "title"


## A finger that touches FIRE and lifts within one frame still shoots.
func _test_quick_tap(g: Node3D) -> void:
	g._set_mission(0)
	g._start_run()
	g.mode = "play"
	var b: Dictionary = g.ui._layout()["fire"]
	var p: Vector2 = b.c * g.ui._k + g.ui._at
	g.ui._press(5, p)
	g.ui._release(5)
	check(g.ui.held("fire"), "a quick tap on fire is not lost")
	g.ui._t += 1.0
	check(not g.ui.held("fire"), "and it does not stick")
	g.ui._press(5, p)
	var slid := InputEventScreenDrag.new()
	slid.index = 5
	slid.position = g.ui._layout()["dash"].c * g.ui._k + g.ui._at
	g.ui._input(slid)
	check(not g.ui.consume("dash") and g.ui.held("fire"), "a thumb that slides from fire onto the dash does not dash")
	g.ui._release(5)
	g.ui._press(5, slid.position)
	check(g.ui.consume("dash"), "a touch of the dash does")
	g.ui._release(5)
	g.mode = "title"


## Two players without a server: the messages of the other phone are fed in by hand.
func _test_coop(g: Node3D) -> void:
	var c: Node = g.coop
	_test_lobby(g)
	c.host = false
	c.seat = 0
	c.lead = 1
	c._lead = 1
	c.state = c.READY
	c.mate = {"hero": "vesper", "skin": "", "level": 1, "nick": ""}
	var go := {"what": "horde", "nth": -1, "place": g.meta.d.coop.places[0], "level": 3, "power": 1.0, "date": g.day, "crew": [0, 1]}
	g.mode = "coop"
	c._got({"f": 1, "e": [["me", "lisa", "", 7], ["go", go]]})
	check(g.mode == "play" and c.guest(), "the word of the host starts the fight")
	check(g.cur_waves.size() == int(g.meta.d.coop.waves) and g.cur_waves[-1].has("boss"), "the shared fight ends with the boss")
	check(c.mate.has("node") and c.name_of(c.mate) == "Лиса", "the mate stands on the lane")
	c._got({"f": 1, "e": [["spawn", 1, "walker", 15.0, 3.0, "ffffffff", 50.0]], "w": [1, 1, 0.5, 3, 2.0, [[1, 14.0, 0.5, -1, 1, 0.0, 0, 0]]]})
	check(g.enemies.size() == 1 and g.enemies[0].nx == 14.0 and g.enemies[0].hp == 25.0, "the crowd of the host is shown")
	g._damage(g.enemies[0], 9999.0, "bullet", "rifle")
	check(g.enemies[0].hp > 0.0 and c._out.any(func(e: Array) -> bool: return e[0] == "@" and e[1] == 1 and e[2] == "hit"), "the guest reports a hit and kills nobody")
	c._got({"f": 1, "e": [["die", 1, "bullet", "rifle"]]})
	check(g.enemies[0].hp <= 0.0 and g.kills == 1, "the host says who dies")
	for late in [0.0, 0.1, 0.2]:                 # words come late and in bunches: the mate still runs at his own pace
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var post: Array = []
		for k in range(160):
			post.append([k * 0.05 + rng.randf() * late, 100.0 + k * 0.05, 4.0 + k * 0.05 * 3.75])
			if k > 0:
				post[k][0] = maxf(post[k][0], post[k - 1][0])      # the line keeps the order
		g.lane += 60.0
		c.mate.path = []
		var top := 0.0
		var low := 0.0
		var hops := 0
		for f in range(470):
			while not post.is_empty() and post[0][0] <= f / 60.0:
				var w: Array = post.pop_front()
				c._mate_state(c.mate, [w[2], 1, 1, 0, "pistol", "00000000", -1.0, 0, 60, 120, 0, 0.0, 0, -1, w[1]])
			var from: float = c.mate.x
			c._trace(c.mate, 1.0 / 60.0)
			hops += int(c.mate.dash)
			if f > 90:
				top = maxf(top, (c.mate.x - from) * 60.0)
				low = minf(low, (c.mate.x - from) * 60.0)
		g.lane -= 60.0
		print("mate, words up to %.1f s late: pace %.1f..%.1f" % [late, low, top])
		check(top < 3.75 * 1.25 and low >= 0.0 and hops == 0, "the mate runs evenly, words up to %.1f s late" % late)
	c.mate.path = []
	c._got({"f": 1, "s": [g.hero_x + 0.5, -1, 0, 1, "shotgun", "00000000", -1.0, 0, 60, 120, 0, 0.0, 0]})
	c.mate.x = c.mate.tx
	g.hp = 0.0
	g.step(0.016)
	check(c.down and g.mode == "play", "a fallen hero waits for help")
	g._put_enemy("walker", g.hero_x + 0.8, 2.4, Color.WHITE, 50.0).feed = true
	for i in range(200):
		c.down_update(0.016)
	check(c.down and c.help == 0.0, "nobody is helped up while something gnaws at him")
	g.gun.fallen = 1.0
	g.fire_cd = 0.0
	var arms := [g.clip.duplicate(), g.ammo.duplicate()]
	g.ui._down["fire"] = true
	c.down_update(0.016)
	g.ui._down["fire"] = false
	check(not g.bullets.is_empty() and arms == [g.clip, g.ammo], "a seated hero shoots, and no round of the loadout is spent")
	g.bullets.clear()
	g.enemies.back().node.queue_free()
	g.enemies.pop_back()
	for i in range(200):
		c.down_update(0.016)
	check(not c.down and g.hp > 0.0 and g.gun.fallen < 0.0, "the mate helps him up")
	for bad in [{}, {"f": 1, "e": 5}, {"f": 1, "e": [[], 3, ["go"], ["hit", 1], ["spawn", 2, "none", 1, 1, "x", 1], ["shot", "bomb"], ["hurt"]]}, {"f": 1, "s": [1, 2]}, {"f": 1, "s": "x"}, {"f": 1, "w": [1, 2, 3, 4, 5, 6]}, {"f": 1, "w": [1, 9, 0, -5, 0, [[1], 7, ["x", 1, 1, 1, 1, 1, 1, 1]]]}, {"sys": 4}]:
		c._got(bad)
	check(g.mode == "play" and g.enemies.size() <= 1, "nonsense from the line changes nothing")
	c.host = true
	c.lead = 0
	c.lander = c.mate
	c.mate.down = true
	for i in range(3):
		g._put_enemy("walker", c.mate.x + 2.0 + i, 2.4, Color.WHITE, 50.0)
	for i in range(200):
		c.lure(0.016)
	check(g.enemies.filter(func(e: Dictionary) -> bool: return e.feed).size() == g.meta.d.coop.gnaw.size() and g.gnawed(c.mate.x), "two of the crowd fall upon the mate, the rest fight on")
	c.mate.down = false
	c.lure(0.016)
	check(not g.gnawed(c.mate.x), "and let go when he stands")
	var both: Dictionary = g._put_enemy("walker", 9.0, 2.4, Color.WHITE, 500.0)
	check(c.cross(both, false, "bullet") == 1.0 and c.cross(both, true, "bullet") > 1.0, "two who hit the same one hit harder")
	g._damage(both, 100.0, "bullet", "rifle")
	check(c.tally[0].dmg > 0.0, "what each has done is counted")
	c._got({"f": 1, "e": [["mech", "in", 900], ["thing", "turret", 9.0, 5.0], ["bombs", 9.0], ["dome", 9.0, 3.0], ["stasis", 1.0], ["blue"], ["rocket", 12.0], ["say", 1], ["care", 10.0]]})
	check(c.mate.has("mech_body") and g.gear.things.size() == 1 and g.gear.bombs.size() > 3 and c.said.has(1), "the abilities of the mate are seen here")
	c.sync(0.016)
	check(not c.mate.node.visible, "and he sits in his robot")
	c._got({"f": 1, "s": [9.0, -1, 0, 1, "shotgun", "00000000", -1.0, 0, 60, 120, 0, 0.0, 0, -1]})
	check(not c.mate.has("mech_body"), "until it is gone")
	g.gear.clear()
	c._got({"sys": "lost", "seat": 1})
	var when: float = g.play_time
	g.step(0.05)
	check(c.active() and c.frozen() and g.play_time == when, "a broken line stops the fight")
	c._got({"sys": "back", "seat": 1})
	check(not c.frozen() and c._out.any(func(e: Array) -> bool: return e[0] == "here"), "and it goes on when he is back")
	c.host = false
	c.lead = 1
	c._got({"f": 1, "e": [["all", [[7, "walker", 12.0, 2.4, "ffffffff", 50.0], ["x"], 3]]]})
	check(g.enemies.size() == 1 and g.enemies[0].id == 7, "whoever was away gets the whole crowd again")
	for q in range(c.LONE + 2):
		c._got({"f": 1, "w": [1, 1, 1.0, 0, 1.0, []]})
	check(g.enemies.is_empty(), "whom the host no longer knows is not left behind")
	c._got({"f": 1, "e": [["spawn", 70, "boss", g.hero_x + 3.0, 4.0, "ffffffff", 900.0], ["spawn", 71, "walker", 15.0, 2.4, "ffffffff", 50.0]]})
	var great: Dictionary = c._enemy(70)
	c._got({"f": 1, "e": [["move", 70, "charge", -1.0, g.hero_x + 3.0], ["move", 70, "x", 1.0, 1.0], ["falls", ["a"]], ["falls", 3], ["falls", [1.0, 2.5]], ["guard", 70, [71, 99]]]})
	check(great.has("move") and g.moves.falls.size() == 2 and great.kin.size() == 1, "the moves of the great one reach the other phone, nonsense does not")
	check(g.moves.wound(great) < 1.0, "his shield holds here too")
	g.hp = 100.0
	g.inv = 0.0
	g.dash_t = 0.0
	var stood: float = great.x
	for i in range(90):
		c.follow(0.02)
	check(g.hp < 100.0 and great.x < stood, "and his charge hurts the hero of this phone")
	g.moves.begin()
	c._got({"sys": "gone", "seat": 1, "lead": 0})
	check(not c.active() and g.mode == "play" and c.host, "a mate who left leaves the fight running")
	c.leave()
	c.note = ""
	for e in g.enemies + g.dying:
		if e is Dictionary and e.has("node") and is_instance_valid(e.node):
			e.node.queue_free()
	g.enemies.clear()
	g.dying.clear()
	g._set_mission(0)
	g.mode = "title"


## The portrait of the player: picked from ours or uploaded; friends see it, strangers see the hero.
func _test_avatar(g: Node3D) -> void:
	var L: RefCounted = g.ui.screens.lobby
	var a: Node = g.account
	var had: Dictionary = a.pals
	g.meta.s.avatar = ""
	var plain: String = g.ui.my_face()
	for id in L.OURS:
		check(g.ui.has_face(id), "there is a portrait " + id)
	check(L.face_open("boss") and L.face_open("hero"), "monsters and the first hero are free")
	check(L.face_open("hero_blood") == g.is_owned("hero_blood"), "a portrait of a skin comes with the skin")
	g.meta.s.avatar = "boss"
	check(g.ui.my_face() == "boss", "the picked portrait is worn")
	g.meta.s.avatar = "pic_00c0ffee"
	check(g.ui.my_face() == plain, "until the photo is here the hero stands in")
	var im := Image.create(32, 32, false, Image.FORMAT_RGB8)
	im.fill(Color.RED)
	var data := Marshalls.raw_to_base64(im.save_jpg_to_buffer())
	for bad in [["pic_00c0ffee", "AAAA"], ["hero", data], ["../../../x", data], ["pic_zzzzzzzz", data]]:
		check(not a.take_pic(bad[0], bad[1]), "not a photo: " + bad[0])
	check(a.take_pic("pic_00c0ffee", data) and g.ui.my_face() == "pic_00c0ffee", "the photo is worn")
	a.pals = {"list": [{"nick": "Ann", "face": "pic_00c0ffee", "level": 7, "ago": 1, "doing": "menu"}]}
	check(g.coop.face_of({"nick": "Ann", "hero": "lisa"}) == "pic_00c0ffee", "a friend shows his picture in the lobby")
	check(g.coop.face_of({"nick": "Bob", "hero": "lisa"}) == "lisa", "a stranger shows his hero")
	a.pals = had
	g.meta.s.avatar = ""


## The button of a task leads to where it is done, with the weapon it asks for.
func _test_go_do(g: Node3D) -> void:
	var S: RefCounted = g.ui.screens
	var bag: Array = g.loadout.duplicate()
	var was: String = g.mode
	g.loadout = ["pistol", "rifle", "katana"]
	S._go_do("by_shotgun")
	check(g.mode == "missions" and not g.arena_on and g.loadout == ["pistol", "rifle", "shotgun"], "a task for the shotgun puts it into the bag")
	S._go_do("by_shotgun")
	check(g.loadout == ["pistol", "rifle", "shotgun"], "and only once")
	for what in {"floors": "tower", "events": "event"}:
		S._go_do(what)
		check(g.arena_on and g.meta.d.arena.modes[g.card_sel] == {"floors": "tower", "events": "event"}[what], what + " are played among the modes")
	var had: Dictionary = g.owned.duplicate()
	g.owned.erase("tesla")
	S._go_do("by_tesla")
	check(g.mode == "armory" and not g.loadout.has("tesla"), "a weapon not bought yet is shown in the shop of weapons")
	g.owned = had
	g.loadout = bag
	g.arena_on = false
	g.mode = was


## The lobby: three places, a mode all agree on, and what each mode makes of the fight.
func _test_lobby(g: Node3D) -> void:
	var c: Node = g.coop
	var L: RefCounted = g.ui.screens.lobby
	c._got({"sys": "in", "seat": 0, "lead": 0, "here": [], "away": []})
	check(c.state == c.WAITING and c.host and c.on() and not c.active(), "alone in the lobby")
	g.mode = "coop"
	check(g.ui._layout().has("plus0") and g.ui._layout().has("plus2") and g.ui._layout().ready.off, "two free places, nobody to be ready with")
	L.sheet = "plus"
	check(g.ui._layout().keys().filter(func(k: String) -> bool: return k not in ["shut", "back"]) == ["pals", "seek"], "behind the plus: friends or a stranger, nothing else")
	L.sheet = ""
	c._got({"sys": "come", "seat": 1})
	c._got({"sys": "come", "seat": 2})
	c._got({"f": 1, "e": [["me", "lisa", "", 7, "Ann", false]]})
	c._got({"f": 2, "e": [["me", "grom", "", 9, "Bob", false]]})
	check(c.state == c.READY and c.mates.size() == 2 and not g.ui._layout().has("plus0") and not g.ui._layout().has("plus2"), "both places are taken")
	check(L.place_of(0).nick == "Ann" and L.place_of(2).nick == "Bob" and L.place_of(1).has("me"), "I stand in the middle")
	c._out.clear()
	c._got({"f": 2, "e": [["pick", "tower", -1]]})
	check(c.what == "tower" and c._out.has(["pick", "tower", -1]), "anybody may choose, the leader repeats it for all")
	c._got({"f": 2, "e": [["pick", "nonsense", -1], ["pick", "story", 99999]]})
	check(c.what == "story" and c.nth < g.tuning.missions.size(), "nonsense is not chosen")
	_test_avatar(g)
	_test_go_do(g)
	c.pick("story")
	check(c.nth >= 0 and not g.tuning.missions[c.nth].has("rule") and c.nth <= c.front(), "a mission that all may play")
	c.place = ""
	for w in g.meta.d.coop.modes:                    # the weapons can be chosen before the first fight
		c.pick(w)
		g._set_mode("coop")
		check(g.stage.m.place != "" and float(g.stage.m.hp) > 0.0, "the stage is there before the first fight: " + w)
	g.mode = "coop"
	for w in g.meta.d.coop.modes:
		c.pick(w)
		var s: Dictionary = c.about()
		check(s.name != "" and s.sub != "" and FileAccess.file_exists("res://assets/world/thumb_%s.webp" % s.place) and FileAccess.file_exists("res://assets/sprites/icons/%s.png" % s.icon), "the lobby tells about " + w)
	var acts: Array = g.Packs.data().acts.keys() + g.Packs.data().foes.keys()
	for w in g.meta.d.coop.modes:
		g.mode = "coop"
		c.pick(w)
		for m in [1, 2]:
			c._got({"f": m, "e": [["ready", true, c.what, c.nth, {"horde": 1, "front": 0, "tower": 1}, acts]]})
		check(not c.playing and c.mates[1].ready, "it waits for me: " + w)
		c.set_ready(true)
		c._wish = false
		c.ready_me = true
		c._try_start()
		check(c.playing and g.mode == "play" and c.crew().size() == 2 and g.game_mode == "coop", "all are ready, the fight begins: " + w)
		check(g.stage.m.hp >= 1.3 and g.stage.m.has("waves"), "three meet a tougher crowd: " + w)
		for i in range(400):
			g.hp = g.hp_max
			for m in c.crew():
				m.hush = 0.0
			g.step(0.02)
		check(not g.enemies.is_empty() and g.enemies[0].has("id"), "and somebody comes: " + w)
		c._got({"sys": "lost", "seat": 2})
		check(not c.frozen() and c.standing().size() == 1 and c.present().size() == 1, "one of three is cut off: the others fight on: " + w)
		c.sync(0.016)
		check(not c.mates[2].node.visible and c.mates[1].node.visible, "he is not on the lane meanwhile")
		c.lead = 2
		check(c.frozen(), "when it is the leader all wait")
		c.lead = 0
		c._got({"sys": "back", "seat": 2})
		c.sync(0.016)
		check(c.standing().size() == 2 and c.mates[2].node.visible, "and he is among us again")
		var had := int(g.stars_best.get(c.mission(), 0))
		g._finish(true)
		check(g.mode == "win" and not c.playing and c.state == c.READY and g.result.table.size() == 3 and g.result.head != "" and g.result.line != "", "it ends and the lobby stays: " + w)
		if w == "story":
			check(had > 0 or int(g.stars_best.get(c.mission(), 0)) == 1, "the mission counts for everybody")
		for q in g.enemies + g.dying:
			if q is Dictionary and q.has("node") and is_instance_valid(q.node):
				q.node.queue_free()
		g.enemies.clear()
		g.dying.clear()
	c._out.clear()
	c.tell(["shot", "rifle"])
	check(c._out.is_empty(), "a fight of my own is nobody's business")
	c._got({"sys": "gone", "seat": 1, "lead": 0})
	check(c.mates.size() == 1 and L.place_of(0).nick == "Bob", "one left, one stays")
	c.leave()
	check(L.seen({"doing": "menu"}) == "в сети" and L.seen({"doing": "", "ago": 300}) == "в сети 5 мин назад" and L.seen({"doing": "", "ago": 7300}) == "в сети 2 ч назад" and L.seen({"doing": "", "ago": 200000}) == "в сети 2 дн. назад", "when a friend was seen")
	var a: Node = g.account
	a.pals = {"asks": [{"nick": "New", "face": "hero", "level": 2}], "sent": ["Shy"], "calls": [], "list": [{"nick": "Old", "face": "hero", "level": 3, "ago": 90000, "doing": ""}, {"nick": "Now", "face": "lisa", "level": 5, "ago": 3, "doing": "menu"}]}
	check(L.rows().map(func(f: Dictionary) -> String: return f.nick) == ["New", "Now", "Old", "Shy"], "who asks comes first, then who is here")
	a.pals = {}
	g.mode = "title"


## Mission cards keep their size, a finger moves the row, and every card can be reached; the second act and the modes open.
func _test_cards(g: Node3D) -> void:
	var s: RefCounted = g.ui.screens
	var h: RefCounted = s.show
	var stars: Dictionary = g.stars_best.duplicate()
	for m in g.tuning.missions:
		g.stars_best[m.id] = 1
	g._front = -1
	g.chapter_sel = 0
	s.open_place(false)
	g.card_sel = 0
	h.centre_card(0, 20, true)
	var L: Dictionary = g.ui._layout()
	check(L.card_0.rect.size == Vector2(290, 330), "a card has its full size")
	check(not L.has("card_19"), "the last card waits beyond the edge")
	check(h.grabs(Vector2(600, 300)) == "scroll", "a finger on the row moves it")
	check(h.grabs(Vector2(600, 660)) == "", "and below it does not")
	h.drag("scroll", Vector2(-300, 0), 0.05)
	check(h.scroll == 300.0, "the row follows the finger")
	h.let_go()
	h.speed = 0.0
	h.centre_card(19, 20, true)
	L = g.ui._layout()
	check(L.has("card_19") and L.card_19.rect.end.x < 1280.0 + g.ui._ox, "the last card can be seen whole")
	h.centre_card(9, 20)
	for i in range(240):
		h.tick(1.0 / 60.0)
	check(absf(g.ui._layout().card_9.rect.get_center().x - 640.0) < 30.0, "a chosen card slides to the middle")
	g.mode = "map"
	s._turn_act(2)
	check(int(s.spot().act) == 2 and g.ui._layout().has("place_%d" % g.chapter_sel), "the second act has its own map")
	var kept: Dictionary = g.stars_best.duplicate()
	g.stars_best = {}
	for i in range(130):
		g.stars_best[g.tuning.missions[i].id] = 1
	g._front = -1
	g.go_on()
	check(g.cur_mission == 130 and int(s.spot().act) == 2 and s.spot().missions[g.card_sel] == g.tuning.missions[130].id, "the map opens where the story goes on")
	g.stars_best = kept
	g._front = -1
	s._turn_act(1)
	check(int(s.spot().act) == 1, "and the way back")
	for x in ["grenade", "cryo", "rifle", "katana"]:
		s.show.look(x, "weapon", [x])
		s.show.on_hero = false
		check(g.ui._layout().has("show_b") == (x in ["rifle", "katana"]), "the hero holds only what has a grip: " + x)
	g.mode = "map"
	g.stars_best = {}
	g._front = -1
	s._turn_act(3)
	check(int(s.spot().act) == 1, "an act that is not open yet stays shut")
	for x in g.tuning.missions:
		g.stars_best[x.id] = 1
	g._front = -1
	for n in range(1, g.meta.d.acts.size() + 1):
		s._turn_act(n)
		check(s.act_now() == n and g.ui._layout().has("act") == (n < 4) and g.ui._layout().has("act_back") == (n > 1), "act %d has its map" % n)
		check(g.meta.d.chapters.filter(func(c: Dictionary) -> bool: return int(c.act) == n).size() == 6, "and six locations")
	s.open_place(true)
	check(s.cards(s.chapter()).size() == 10, "ten modes")
	var tabs: Dictionary = g.ui._layout()
	check(tabs.card_3.rect.get_area() > tabs.card_4.rect.get_area() * 3.0 and s.cards(s.chapter()).slice(0, 4).map(func(k: Dictionary) -> String: return k.mode) == ["royale", "rogue", "tower", "bosses"], "four of them are the main ones")
	for i in range(9):
		check(g.ui.whole().encloses(tabs["card_%d" % i].rect) and not tabs["card_%d" % i].rect.intersects(tabs.start.rect) and not tabs["card_%d" % i].rect.intersects(tabs.back.rect), "mode %d lies whole on the screen" % i)
	for k in s.cards(s.chapter()):
		check(k.name != "" and k.sub != "" and k.about != "" and k.icon != "", "a card of the mode %s tells everything" % k.mode)
		check(FileAccess.file_exists("res://assets/sprites/icons/" + k.icon + ".png"), "icon " + k.icon)
	g.arena_on = false
	g.stars_best = stars
	g._front = -1
	g.chapter_sel = 0
	g.card_sel = 0
	g.mode = "title"


## Every stage of the campaign can be played: a task in words, an icon, its strength never falls within an act.
func _test_stage(g: Node3D) -> void:
	check(g.tuning.missions.size() == 480, "480 stages")
	var was := 0.0
	for m in g.tuning.missions:
		check(g.Stage.task(m) != "" and g.Stage.icon(m) != "", m.id + " says what to do")
		check(float(m.get("hp", 1.0)) >= was - 0.6, m.id + " is not easier than the one before")
		was = float(m.get("hp", 1.0))
	var at: int = -1
	for i in range(g.tuning.missions.size()):
		if g.tuning.missions[i].get("goal", "") == "collect":
			at = i
			break
	g._set_mission(at)
	g._start_run()
	g.mode = "play"
	g.stage.tick(0.01)
	check(g.stage.relics.size() == 1, "a thing to collect lies there")
	g.hero_x = g.stage.relics[0].x
	for i in range(200):
		g.hero_x = g.stage.relics[0].x if not g.stage.relics.is_empty() else g.hero_x
		g.stage.tick(0.05)
	check(g.stage.got > 0, "standing at it takes it")
	g.stage.got = g.goal_target
	check(g.stage.done(), "all of them end the stage")
	g.stage.m = {"limit": 10}
	g.play_time = 4.0
	check(g.stage.clock() == 6.0 and not g.stage.timed_out(), "the clock runs down")
	g.play_time = 11.0
	check(g.stage.timed_out(), "and ends the fight")
	g._set_mission(0)
	g.mode = "title"


## The button under the pause leads out of every mode; a match of Dead Royale leaves the pockets as they were.
func _test_quit(g: Node3D) -> void:
	var was: String = g.game_mode
	for q in [["campaign", "missions"], ["bosses", "hunt"], ["tower", "spire"], ["timed", "missions"], ["royale", "royale"]]:
		g.game_mode = q[0]
		g.mode = "pause"
		g.ui._edges["quit"] = true
		g._pause_update()
		check(g.mode == q[1], "out of %s by the pause" % q[0])
	g.game_mode = was
	var mine: Array = g.loadout.duplicate()
	g.royale._pockets = mine.duplicate()
	g.loadout = g.HELD.duplicate()
	g.royale.leave()
	check(g.loadout == mine and g.loadout.size() <= int(g.tuning.loadout_max), "after a match the three chosen weapons are back")


## The foreground of the Dead City is only a picture: it must be there in every place and never hide anybody in sight.
func _test_depth(r: Node) -> void:
	var fore: GDScript = load("res://src/foreground.gd")
	var spec: Dictionary = fore.spec()
	var vs := Vector2(1560, 720)
	for id in r.d.places:
		var world := String(r.d.places[id].world)
		check(spec.places.has(world), id + " has its depth")
		var f: Node2D = fore.new()
		var ways: Array = r.d.places[id].exits.map(func(e: Array) -> float: return float(e[1]))
		f.setup(world, 72.0, ways)
		var kinds := {}
		for q in f.list:
			kinds[q[0]] = true
			var eye := Vector2(float(q[2]), 2.3)
			var b: Rect2 = f.box(q, eye, vs)
			if q[0] == "low":
				check(b.position.y > vs.y * 0.5 + 2.3 * vs.y / 7.2 - 12.0, "%s: %s stays below the feet" % [id, q[1].resource_path.get_file()])
			else:
				var up: Rect2 = f.box(q, eye + Vector2(0, 0.6), vs)
				check(up.position.y - b.position.y > 55.0, "%s: %s stays where it is when somebody jumps" % [id, q[1].resource_path.get_file()])
				check(b.end.y < vs.y * 0.3, "%s: %s stays over the heads" % [id, q[1].resource_path.get_file()])
		check(kinds.size() == 2, id + " has things above and below, and no pillars")
		f.free()


## The living places: everything has its picture, glass breaks after so many rounds and stays broken, bits have a limit.
func _test_alive(g: Node3D, r: Node) -> void:
	var made: GDScript = load("res://src/alive.gd")
	var held: String = r.place
	var mode: String = g.game_mode
	g.game_mode = "royale"
	made.broken.clear()
	for id in made.spec().places:
		check(r.d.places.has(id), id + " is a place of the city")
		r.place = id
		g._build_background(r.d.places[id].world)
		var a: Node2D = g.alive
		check(a != null, id + " lives")
		for t in a.things:
			for art in {"cabinet": ["cabinet", "cabinet_broken"], "tank": ["tank", "tank_broken"]}.get(t.k, [t.k]):
				check(a._tex(art) != null, "%s: %s is painted" % [id, art])
			check(float(t.z) <= -2.0, "%s: %s stands behind the fight" % [id, t.k])
		check(a.fires.size() > 6, id + ": what is painted on the wall glows")
		var tank: Dictionary = a.things.filter(func(t: Dictionary) -> bool: return t.k == "tank")[0]
		g.cam.position.x = float(tank.x)
		for i in range(int(a.rules().shots) - 1):
			a.shot(float(tank.x) - 5.0, 1, 1.5, 0.0, 14.0, 14.0, 60.0)
		for i in range(20):
			a._process(0.05)
		check(not tank.broke, id + ": a few rounds do not burst a tank")
		a.shot(float(tank.x) - 5.0, -1, 1.5, 0.0, 14.0, 14.0, 60.0)
		a.shot(float(tank.x) - 5.0, 1, 1.5, 0.0, 14.0, 14.0, 60.0)
		for l in a._late.duplicate():
			l[1].call()
		check(tank.broke, id + ": one more does")
		for i in range(30):
			a.blast(float(tank.x))
			a.happen("breath")
		check(a.bits.size() == int(a.rules().most), id + ": never more bits than allowed")
		g._build_background(r.d.places[id].world)
		check(g.alive.things[tank.n].broke, id + ": what is broken stays so when he comes back")
	made.broken.clear()
	r.place = "port"
	g._build_background(r.d.places.port.world)
	check(g.alive == null, "the other places are as they were")
	r.place = held
	g.game_mode = mode


## The phone counts jumps, ladders and barriers as the server does (tests/unit/royale/match.test.mjs has the same cases).
func _test_royale_heights(g: Node3D, r: Node) -> void:
	var held := {"place": r.place, "hp": g.hp, "x": g.hero_x, "mode": g.mode, "sel": g.sel}
	var made: Dictionary = {"floors": [{"k": "roof", "x": 20.0, "y": 3.3, "w": 7.0, "way": 17.3, "by": "ladder"}, {"k": "cellar", "x": 20.0, "y": -3.5, "w": 18.0, "way": 13.0, "by": "hatch"}, {"k": "car", "x": 30.0, "y": 1.55, "w": 3.0}], "bars": [[40.0, "low"], [50.0, "high"]], "exits": [], "hide": [], "radio": 0}
	r.d.places["_try"] = made
	r.place = "_try"
	g.hp = 100.0
	g.sel = "rifle"
	r.low = 0
	r.covers = []
	r.nests = []
	r.truck = []
	r.y = 0.0
	r.vy = 0.0
	r.climb = []
	g.hero_x = 17.3
	check(r.acts().size() == 1 and r.acts()[0][0] == "climb", "a ladder is offered to whoever stands at it")
	r._mount(r.stair())
	for i in range(80):
		r._rise(0.02)
	check(r.y == 3.3 and r.climb.is_empty(), "the ladder leads onto the roof")
	check(r.support(24.0, 3.3) == 0.0 and r.support(20.0, 0.0) == 0.0 and r.support(20.0, -3.5) == -3.5, "beside the roof is the street, under it too, in the cellar its floor")
	g.hero_x = 20.0
	check(r.blocked(1, 2.09, -0.9, 14.0) < 3.0, "nobody shoots through the roof he stands on")
	g.hero_x = 23.0
	check(r.blocked(1, 2.09, -0.9, 4.0) == 4.0, "from its edge the way down is free")
	r.y = 0.0
	g.hero_x = 39.0
	check(absf(r.barred(39.9) - 39.4) < 0.01, "a barricade stops whoever walks")
	r.y = 1.0
	check(r.barred(39.9) == 39.9, "not whoever jumps")
	r.y = 0.0
	g.hero_x = 47.5
	check(absf(r.barred(48.5) - 47.9) < 0.01, "a pipe stops whoever stands")
	r.low = 2
	check(r.barred(48.5) == 48.5, "not whoever crawls")
	g.hero_x = 50.0
	check(r.crammed(), "nobody stands up under a pipe")
	r._dash_t = 0.0
	r.squeeze()
	check(r._dash_t == 0.0 and r.low == 2 and not r._bent, "whoever lay down himself is left to crawl")
	r.low = 0
	r.squeeze()
	check(r._dash_t > 0.0 and r._bent, "a slide goes on until he is through")
	g.hero_x = 53.0
	r.squeeze()
	check(r.low == 0 and not r._bent, "and then he stands up by himself")
	r._dash_t = 0.0
	g.hero_x = 17.3
	var L: Dictionary = {}
	g.ui.screens.royal.pad(L, 0.0, 1.0)
	check(L.has("ract0") and L.ract0.c.x > 900.0 and L.keys().all(func(k: String) -> bool: return k == "ract0" or not L[k].has("c") or L[k].c.distance_to(L.ract0.c) > L[k].r + L.ract0.r), "one button at the right does what can be done here, and lies over no other")
	r.pings.erase("gas")
	r._event(["event", "hot", "gas", 20.0])
	check(r.pings.gas[0] == "crown", "the legendary chest is on the map")
	r._event(["noise", "gas", "shots"])
	check(r.pings.gas[0] == "crown", "shots do not wipe it off")
	r.pings.erase("gas")
	r._event(["noise", "gas", "shots"])
	check(r.pings.gas[0] == "sound", "a fight elsewhere is heard")
	r.pings.erase("gas")
	r.low = 0
	g.hero_x = 30.0
	r.vy = float(r.d.jump.v)
	var top := 0.0
	var air := 0.0
	while r.vy != 0.0 and air < 3.0:
		r._rise(0.02)
		air += 0.02
		top = maxf(top, r.y)
	check(r.y == 1.55 and top > 1.7 and top < 2.6 and air < 1.1, "a jump ends on the roof of a car: %.2f up, %.2f s" % [top, air])
	r.under = 1.0
	var above: Dictionary = r._stand([91, "walker", 20.0, 1, 100, 0, 0.0, 0])
	r._crowd_step(0.02)
	check(not above.node.visible, "from a cellar nobody sees who walks over it")
	r.under = 0.0
	r._crowd([])
	var last_up := 0.0
	var way_up := float(r._floors()[0].way) if r._floors()[0].by == "lift" else 0.0
	for i in range(1, 34):
		var now_up: float = r.ride(way_up, i * 0.1)
		check(now_up >= last_up - 0.001 and now_up <= 3.31, "a cage goes up all the time and never past its floor")
		last_up = now_up
	var body: Node3D = load("res://src/hero_cast.gd").new()
	body.setup("hunter", 2.6)
	body.hold("rifle")
	var seen := {}
	body.climb = true
	for i in range(34):
		body.crest = 3.3 - i * 0.1
		body.tick(0.03, false, 0.0)
		seen[body.lower] = true
	check(seen.has("leap0") and seen.has("leap1") and seen.has("leap2") and seen.has("leap3") and seen.has("leap4"), "a ladder: arm over arm, over the edge, onto the feet: %s" % [seen.keys()])
	body.climb = false
	body.air = 0.12
	body.tick(0.03, true, 0.1)
	check(body.lower == "leap4", "a leap begins in the knees")
	body.tick(0.1, true, 0.1)
	check(body.lower == "leap5", "then he is stretched out")
	body.air = 0.62
	body.tick(0.03, true, 0.1)
	check(body.lower == "leap6", "and falls feet first")
	body.air = 0.0
	body.slide = true
	body.tick(0.03, false, 0.0)
	check(body.lower == "leap7", "a slide is a picture of its own")
	body.free()
	r.d.places.erase("_try")
	r.place = held.place
	r.y = 0.0
	r._air = false
	r.lifts.clear()
	g.hp = held.hp
	g.hero_x = held.x
	g.mode = held.mode
	g.sel = held.sel


## Every place of Dead Royale has a picture, a seat on the map and something to hide behind.
## What a phone does with the words of the server: they come late and unevenly, and nobody on the screen may jump, blink or vanish for it.
func _test_royale_words(g: Node3D) -> void:
	var r: Node = g.royale
	r._off = INF
	r._wob = 0.0
	r._late = 0.25
	var path: Array = []
	var last := 0.0
	var worst := 0.0
	var next := 0
	var late := [0.05, 0.12, 0.05, 0.17, 0.06, 0.05, 0.14, 0.09]
	for i in range(240):                                             # a walk of 3 units a second, a word every 0.1 s, up to 0.12 s late, 60 pictures a second
		var at := i / 60.0
		while next * 0.1 + late[next % 8] <= at:
			r.hear(next * 0.1, at)
			r.tread(path, next * 0.1, next * 0.3)
			next += 1
		if at > 1.0:
			var x: float = r.along(path, r.shown(at))
			if last > 0.0:
				worst = maxf(worst, absf(x - last - 0.05))
			last = x
	check(worst < 0.02, "a walk seen over a bad line is even (%.3f)" % worst)
	check(path.size() < 16, "old places are forgotten")
	r._off = INF
	var saved: Array = [r.me, r.who, r.state]
	_test_depth(r)
	_test_alive(g, r)
	_test_royale_heights(g, r)
	r.me = 1
	r.who = {1: ["A", "vesper", ""], 2: ["B", "lisa", ""]}
	r.state = r.WAIT
	r._set_out()
	var word := {"t": "s", "c": 5.0, "n": 7, "me": [14.0, 1, 90.0, 0.0, 0, [["katana", 0, 0, -1], null, null], 0, 0, 0, 0, 0, 0, 0, 0, 1, "", "cemetery", 1, 0],
		"p": [[2, 18.0, -1, "pistol", 40, 0, 0, 0, 0.0]], "z": [[11, "walker", 20.0, -1, 30, 0]], "g": [], "o": [], "r": 0, "v": []}
	r._got(word.duplicate(true))
	g.gun.hurt = 0.0
	g.inv = 0.0
	r._got(word.duplicate(true))
	check(r.safe and g.inv <= 0.0, "whoever has just come stands still behind a shield, he does not blink as if he were hit")
	var end := word.duplicate(true)
	end.z = []
	end.p = []
	end.e = [["dead", 11, 1], ["fell", 2, 1, "shot", 6]]
	r._got(end)
	check(g.enemies.is_empty() and g.dying.size() == 1, "the dead fall, they do not vanish")
	check(r.bodies.size() == 1 and r.bodies[0].node.fallen >= 0.0 and r.people.is_empty(), "so do the players")
	g.gun.hold_blade("katana_wave")                                  # a painted sword leaves a gap in the picture under it
	g.gun.solve()
	g.gun.stance = 1
	g.gun.solve()
	check(float(g.gun._up.material_override.get_shader_parameter("wide")) == 0.0, "nothing is cut out of a crouching hero")
	g.gun.stance = 0
	r.leave()
	check(r.bodies.is_empty(), "nobody is left lying there after the match")
	var irons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/guns.json"))
	for look in ["hunter", "lisa", "mefody", "grom", "yuki", "bear", "fire", "frost", "kitsune", "kraken", "moss", "shogun", "toy", "volt"]:
		var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/cast_%s.json" % look))
		check(c.get("sly", []).size() == 8, "%s has all the pictures of a sword kept low and of a searched chest" % look)
		for i in range(6):
			check(c.sly[i].rod.size() == 3, "%s knows where the sword lies in picture %d" % [look, i])
		for id in irons:
			if not irons[id] is Dictionary or not irons[id].has("grip"):
				continue
			var q: Dictionary = irons[id]
			var gap := 0.0
			for pose in c.low:
				var put: Vector2 = load("res://src/hero_cast.gd").hold_low(q, pose)
				var belly: float = put.y + (float(q.grip[1]) - (float(q.fore[1]) if int(q.hands) == 2 else 38.0)) * float(q.scale)
				gap = maxf(gap, absf(belly - float(pose.palm[1])))
			check(gap < (24.0 if String(id).begins_with("minigun") else 16.0), "keeping low, %s has %s lying on the open hand: %.0f px off" % [look, id, gap])
	r.place = "city"
	r.things = [[7, "rifle", g.hero_x + 1.0, 2]]
	r._event(["took", "rifle", 2])
	check(r.grabs.size() == 1 and is_equal_approx(r.grabs[0][1], g.hero_x + 1.0), "what I take flies to me from where it lay")
	g.ui._down.clear()                                               # no finger of an earlier test is left on the screen
	g.ui._brief.clear()
	r.hand = false
	g.moving = false
	r.opening = 0.5
	g.hp = 50.0
	r.step(0.016)
	g.gun.tick(0.016, false, 0.0)
	check(g.gun.busy and g.gun.lower.begins_with("sly") and not g.gun.get("_low").visible and r.opening > 0.5, "he kneels at the chest while it opens")
	r.opening = 0.0
	r.grabs.clear()
	r.things.clear()
	r.place = ""
	for way in r.d.director.rise:
		var e: Dictionary = r._stand([50, "walker", 14.0, -1, 100, 0])
		e.way = way
		r._come(e, 0.0001)
		check({"hole": e.lift < -2.0, "roof": e.lift > 6.0}.get(way, e.node.squeeze < 0.9), "%s: at first he is not here yet" % way)
		var steps := 0
		while e.way != "" and steps < 200:
			r._come(e, 0.016)
			steps += 1
		check(steps < 110 and e.lift == 0.0 and e.node.squeeze == 1.0 and float(e.node._mat.get_shader_parameter("ground")) < -50.0, "%s: then he is an ordinary one" % way)
		g.enemies.erase(e)
		e.node.queue_free()
	for id in r.d.places:
		check(load("res://src/royale_look.gd").LIGHT.has(id), "%s lights the things that stand in it" % id)
	var mode_was: String = g.mode
	var kind_was: String = g.game_mode
	var state_was: int = r.state
	g.mode = "play"
	g.game_mode = "royale"
	r.state = r.DONE
	check(g.ui._layout().is_empty(), "whoever has fallen sees no buttons of another mode")
	r.state = state_was
	g.game_mode = kind_was
	g.mode = mode_was
	r.place = "city"
	r.things = [[1, "vault", g.hero_x + 0.5, 2], [2, "rifle", g.hero_x + 1.2, 0]]
	r.radio = false
	r.go = ""
	g.hp = 50.0
	check(r.acts()[0][0] == "take" and r.acts()[0][1] == load("res://src/words.gd").t("ОТКРЫТЬ СУНДУК"), "the nearest thing is the chest: open it")
	var own_guns: Array = r.guns
	r.guns = [["pistol", 0, 12, 0], ["rifle", 1, 30, float(r.d.guns.rifle.ammo) * 2.0], null]
	check(r.stocked("rifle", 1) and not r.stocked("rifle", 2) and not r.stocked("plasma", 0), "a gun I have, full of rounds, is not offered again")
	r.guns[1][3] = 5
	check(not r.stocked("rifle", 1), "but for its rounds it is")
	r.guns = own_guns
	var was_x: float = g.hero_x
	var was_face: float = float(g.hero_face)
	for b in r.d.places[r.place].bars:                 # a thing in the way says which button gets past it
		g.hero_x = float(b[0]) - 3.0
		g.hero_face = 1
		check(r.asks() == ("jump" if b[1] == "low" else "slide") or b[1] == "low" and r.asks() == "", "%s asks for its move" % b[1])
		g.hero_x = float(b[0]) - 2.15
		check(r.asks() == ("jump" if b[1] == "low" else "slide"), "%s asks for its move from close by" % b[1])
		g.hero_face = -1
		check(r.asks() == "" or b[1] == "low", "with his back to it nothing calls")
	g.hero_x = was_x
	g.hero_face = was_face
	r.things.clear()
	r.place = ""
	for e in g.dying:
		e.node.queue_free()
	g.dying.clear()
	r.me = saved[0]
	r.who = saved[1]
	g.mode = "title"


func _test_royale_places(g: Node3D) -> void:
	var d: Dictionary = g.royale.d
	var seats := {}
	check(d.places.size() == int(d.players), "a place for each of the twelve")
	for id in d.places:
		check(ResourceLoader.exists("res://assets/world/thumb_%s.webp" % d.places[id].world), "a picture of " + id)
		check(g.royale.Look.COVER.has(id), "cover to draw in " + id)
		check(g.ui.screens.royal.SEAT.has(id), "a seat on the map for " + id)
		seats[g.ui.screens.royal.SEAT.get(id)] = true
	check(seats.size() == d.places.size(), "no two on one seat")
	g.royale.place = "port"
	var first: Array = g.royale.parts(true)
	var whole: Array = g.royale.parts()
	g.royale.place = ""
	check(first.size() < whole.size() and first.all(func(k: String) -> bool: return k in whole), "only the place he stands in is waited for")


## The titans: arms first, then the head; out of everything they do there is a way; the dash goes where the hero runs.
func _test_titans(g: Node3D) -> void:
	var h: RefCounted = g.hunt
	for q in h.d.bosses:
		g.game_mode = "bosses"
		g.hunt_id = q.id
		g._set_mode("bosses")
		g._start_run()
		check(h.on() and h.vast(), q.id + " is a titan")
		g._spawn(h.kind)
		check(g.enemies.has(h.e) and not h.e.node.visible and h.parts.size() == 3, q.id + " comes with two arms and a head")
		g.phase = "fight"
		var share: float = h.parts.values().reduce(func(a: float, p: Dictionary) -> float: return a + float(p.max), 0.0)
		check(absf(share - float(h.e.hpmax)) < 1.0, q.id + ": the parts make up the whole of him")
		check(not h.ready("head") and h.worth("head") == 0.0, "the head is out of reach at first")
		h.want = "arm_l"
		check(h.aimed() == "arm_l", "a tapped arm is aimed at")
		h.want = "head"
		check(h.aimed() != "head", "the head is not, before its time")
		h.want = ""
		for m in h.b.moves:                          # shown first, and there is always somewhere to go
			for x in [2.0, 9.0, 16.0]:
				h.phase = 2
				h.move = {}
				h.globs.clear()
				h.zones.clear()
				for id in h.ARMS:
					h.hands[id].lie = 0.0
				h.head.lie = 0.0
				g.hero_x = x
				check(float(m.warn) >= 0.75, "%s %s is shown in time" % [q.id, m.id])
				h._start(m)
				if m.kind == "spit":
					h._spit(m)
					h.move = {}
				if m.kind in ["sweep", "brood"]:
					continue
				var way: float = h.advice()
				var far := 0.0
				while way != 0.0 and h.danger(g.hero_x) and far < 9.0:
					g.hero_x += way * 0.1
					far += 0.1
				check(not h.danger(g.hero_x) and far / float(g.tuning.hero.speed) < float(m.warn), "%s %s can be left on foot from %.0f (%.1f)" % [q.id, m.id, x, far])
		h.phase = 0
		h.move = {}
		h.globs.clear()
		h.zones.clear()
		for id in h.ARMS:
			h.hands[id].x = h.hands[id].gx
			h.want = id
			h.change = 0.0
			while not h.broken(id):
				h.e.hp -= h.strike(float(h.e.hpmax) * 0.05, "bullet")
		check(h.phase == 2 and h.ready("head") and h.aimed() == "head", q.id + ": with both arms gone the head comes down")
		check(h.b.moves.filter(func(m: Dictionary) -> bool: return m.kind in ["slam", "sweep"]).all(func(m: Dictionary) -> bool: return not h.able(m)), "no arm, no blow of an arm")
		h.change = 0.0
		h.head.lie = 1.0
		check(h.worth("head") > 1.5, "while it lies it hurts more")
		h.head.lie = 0.0                             # the head never leaves the neck, whatever it does (seen by the user on 2026-12-25)
		var neck: float = h.art._up(h, 0.0, float(h.d.titan.high)) - float(h.head.y)
		h._start(h.b.moves.filter(func(m: Dictionary) -> bool: return m.kind == "bite")[0] if h.b.moves.any(func(m: Dictionary) -> bool: return m.kind == "bite") else h.b.moves[-1])
		var whole := true
		for step in range(150):
			g.hero_x = 4.0 + 10.0 * float(step / 40 % 2)
			g.hp = g.hp_max
			h.tick(1.0 / 60.0)
			whole = whole and is_equal_approx(float(h.head.x), float(h.torso.x)) and is_equal_approx(h.art.chest(h, 0.0).x, float(h.head.x)) and is_equal_approx(h.art._up(h, 0.0, float(h.d.titan.high)) - float(h.head.y), neck)
		check(whole, q.id + ": head and body are one piece")
		h.move = {}
		h.head.lie = 0.0
		var n := 0
		while h.fin <= 0.0 and n < 99:
			h.e.hp -= h.strike(float(h.e.hpmax) * 0.05, "bullet")
			n += 1
		check(h.fin > 0.0 and float(h.e.hp) > 0.0, q.id + " falls with his head, not before")
	g.hero_x = 9.0
	g.hero_face = 1
	g.dash_t = 0.0
	g.dash_cd = 0.0
	g.mode = "play"
	g.ui._down["left"] = true
	g.ui._edges["dash"] = true
	g._hero_update(1.0 / 60.0)
	g.hero_face = 1                                   # he shoots back while he runs
	var was: float = g.hero_x
	g._hero_update(1.0 / 60.0)
	check(g.hero_x < was, "the dash goes where he runs, not where he shoots")
	g.ui._down["left"] = false
	g.dash_t = 0.0
	g.enemies.clear()
	g.hunt_id = "butcher"


## Crouching and lying: every weapon lies in the hands with its muzzle ahead, about where the server fires from.
func _test_low() -> void:
	var cast: GDScript = load("res://src/hero_cast.gd")
	var body: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/royale.json")) as Dictionary).body
	var guns: Dictionary = cast.spec()
	for f in DirAccess.get_files_at("res://assets/data"):
		if not f.begins_with("cast_") or not f.ends_with(".json"):
			continue
		var look := f.trim_prefix("cast_").trim_suffix(".json")
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/" + f))
		if not data.has("low") or not ResourceLoader.exists("res://assets/sprites/cast/%s/low.png" % look):
			continue
		check(data.low.size() == 8, look + " has eight low poses")
		var h: Node3D = cast.new()
		h.setup(look, 2.9)
		check(h.sheets_for(["pistol"], true).any(func(p: String) -> bool: return p.ends_with("/low.png")) and not h.sheets_for(["pistol"]).any(func(p: String) -> bool: return p.ends_with("/low.png")), look + ": the low poses are loaded only where he creeps")
		h.aim = 1.0
		for low in [1, 2]:
			h.stance = low
			for art in guns:
				if art == "_note":
					continue
				h.hold(art)
				for k in range(12):
					h.tick(1.0 / 30.0, k > 5, 0.1)
				check(h.muzzle.x > 0.5 and absf(h.muzzle.y - float(body.muzzle[low])) < 0.4, "%s %s low %d: the muzzle is at %s" % [look, art, low, h.muzzle])
			h.hold_blade("katana")
			h.tick(1.0 / 30.0, false, 0.0)
			check(h.pictures()[0] != null and h.pictures()[1] != null, look + " keeps his sword low, too")
			h.hold_blade("")
		h.free()


## The boss hunt: the board, distance, parts that break, the arena and the pay.
func _test_hunt(g: Node3D) -> void:
	_test_quit(g)
	var h: RefCounted = g.hunt
	var s: RefCounted = g.ui.screens
	var kept := [g.meta.s.hunt, g.total_gems, g.total_coins, g.meta.s.plans, g.meta.s.stats.duplicate()]
	g.meta.s.hunt = {}
	check(h.d.bosses.size() >= 4, "somebody to hunt")
	for i in range(h.d.bosses.size()):
		var q: Dictionary = h.d.bosses[i]
		check(g.tuning.has(q.body) and g.EnemyCast.data().has(q.body), "a body for " + q.id)
		check(ResourceLoader.exists("res://assets/world/thumb_%s.webp" % q.place), "a place for " + q.id)
		check(q.moves.size() >= 4 and q.arena.size() >= 2, "%s has habits of his own and an arena that changes" % q.id)
		check(q.moves.any(func(m: Dictionary) -> bool: return m.get("part", "") == "arm_l"), "%s loses a blow with his far arm" % q.id)
		check(float(q.height) >= 7.2 * 0.6 and float(q.height) <= 7.2 * 0.8, "%s fills most of the picture" % q.id)
		for part in h.PARTS:
			check(q.at[part].size() == 3, "%s: %s in every pose" % [q.id, part])
		if i > 0:
			check(int(q.coins) > int(h.d.bosses[i - 1].coins) and not h.unlocked(i), "%s pays more and waits for his turn" % q.id)
	s.board.open()
	check(g.mode == "hunt" and s.layout().has("wanted_0"), "the board opens")
	g.ui._edges["wanted_1"] = true
	s.board.act()
	check(s.board.file == "", "the next one stays closed")
	g.ui._edges["wanted_0"] = true
	s.board.act()
	check(s.board.file == "butcher" and s.layout().has("prepare"), "the file opens")
	g.ui._edges["prepare"] = true
	s.board.act()
	check(g.mode == "loadout" and g.game_mode == "bosses" and g.stage.m.hunt == "butcher", "then the preparation")
	g.stage.m.small = true                       # the old fight against the walking one
	g._start_run()
	check(h.on() and g.is_boss(h.kind), "a hunt begins")
	g._spawn(h.kind)
	var e: Dictionary = h.e
	check(g.enemies.has(e) and h.parts.size() == 5, "he comes with five parts")
	check(g.ui._layout().has("dash"), "there is a dash out of his reach")
	g.ui._edges["dash"] = true
	check(g.dash_pressed(), "and it works")
	g.ui._edges["plate_head"] = true
	s.board.take()
	check(h.want == "head" and h.chosen, "a plate over the fight chooses the part")
	h.want = ""
	var dist := func(x: float) -> void:
		e.x = 14.0
		h._in = true
		g.hero_x = 14.0 - x
	dist.call(2.0)
	check(h.zone() == "near", "face to face")
	dist.call(5.0)
	check(h.zone() == "mid", "the middle")
	dist.call(8.0)
	check(h.zone() == "far", "far away")
	var hit := func(part: String, x: float) -> float:
		dist.call(x)
		h.want = part
		return h.strike(10.0, "bullet")
	check(hit.call("head", 5.0) > hit.call("head", 8.0), "the middle distance is the best one")
	check(hit.call("head", 5.0) > hit.call("arm_l", 5.0), "the head hurts more than an arm")
	var shut: float = hit.call("chest", 5.0)
	h.open = 1.0
	check(hit.call("chest", 5.0) > shut * 3.0, "the chest is worth waiting for")
	h.open = 0.0
	e.face = 1
	dist.call(2.0)
	check(h.behind() and h.aimed() == "back", "from behind the back shows")
	e.face = -1
	var far: Array = h.b.moves.filter(func(m: Dictionary) -> bool: return m.get("part", "") == "arm_l")
	check(h.able(far[0]), "he reaches far")
	h._break("arm_l")
	check(not h.able(far[0]) and h.torn() == 1 and h.stun > 0.0, "and without the arm no more; he staggers")
	check(int(h.bounty("butcher", 1).coins) > int(h.bounty("butcher").coins), "a torn part pays")
	for m in h.b.moves:                              # out of every blow there is a way on foot
		if m.kind in ["rain", "brood", "charge"]:
			continue
		h.stun = 0.0
		dist.call(4.0)
		h._start(m)
		for i in range(400):
			if h.move.is_empty() or h.move.t <= 0.05:
				break
			g.hero_x += h.advice() * 3.75 * 0.016
			h.move.t -= 0.016
		check(h.move.is_empty() or not h.danger(g.hero_x), "walking is enough against " + m.id)
		h.move = {}
	h.phase = 0
	e.hp = e.hpmax * 0.5
	var some: int = g._pay_hunt(false).coins
	check(some > 0 and some < int(h.bounty("butcher").coins) / 2 and h.beaten("butcher") == 0, "a lost hunt pays for the harm done")
	e.hp = e.hpmax * 0.6
	h.act(0.016)
	check(h.phase == 1 and h.change > 0.0, "at two thirds he changes")
	check(h.strike(50.0, "bullet") == 0.0, "nothing hurts him meanwhile")
	h.change = 0.0
	e.hp = 1.0
	h.strike(500.0, "bullet")
	check(h.busy() and h.fin > 0.0 and g.mode == "play", "the end is shown before the results")
	for i in range(400):
		h.tick(0.033)
	check(not h.busy() and not g.enemies.has(e) or e.hp <= 0.0, "and then it is over")
	check(h.torn() == 1, "only what the player has torn off is paid")
	var coins: int = g.total_coins
	g._win()
	check(g.total_coins > coins and h.beaten("butcher") == 1 and h.unlocked(1) and h.trophies() == 2, "the bounty, a trophy, the next poster")
	check(g.stage.hp(1) < g.stage.m.hp * 100.0 and h.stage("butcher", [1.0, 1.0]).hp > h.stage("butcher", [1.0, 1.0], 0).hp, "he comes back stronger")
	g._set_stage({"id": "x", "name": "x", "hunt": "bell", "hp": 2.0, "dmg": 1.5})
	check(g.cur_waves.size() == 1 and g.stage.m.place == "arenabell" and float(g.stage.m.hp) == 2.0, "one line puts him into the story")
	g.meta.s.hunt = {"butcher": 99, "stoker": 1, "king": 1, "bell": 1}
	check(int(h.bounty("butcher").gems) == 0 and int(h.bounty("butcher").coins) > 0, "no endless crystals")
	g.meta.s.hunt = kept[0]
	g.total_gems = kept[1]
	g.total_coins = kept[2]
	g.meta.s.plans = kept[3]
	g.meta.s.stats = kept[4]
	g._set_mission(0)
	g.mode = "title"


## Thirty floors, each in a place of its own; they grow harder and pay more; a floor pays once; the screen leads there.
func _test_tower(g: Node3D, a: RefCounted) -> void:
	var walls := {}
	for f in g.arena.d.tower.floors:                 # thirty floors, thirty places, all their pictures here
		walls[f.place] = true
		check(Place3D.here(f.place) and ResourceLoader.exists("res://assets/world/thumb_%s.webp" % f.place), "%s is painted" % f.place)
		var life: Array = Place3D.places()[f.place].get("life", [])
		check(not life.any(func(l: Dictionary) -> bool: return l.kind == "draft"), "only what rides has a draft: " + f.place)
	check(walls.size() == g.arena.d.tower.floors.size(), "no two floors look the same")
	var kept := [g.meta.s.tower, g.total_gems, g.total_coins, g.meta.s.plans]
	var places := {}
	check(a.top() == 30, "thirty floors")
	for n in range(1, a.top() + 1):
		var f: Dictionary = a.tower_floor(n)
		places[f.place] = true
		check(ResourceLoader.exists("res://assets/world/thumb_%s.webp" % f.place), "a picture for floor %d" % n)
		check(f.has("boss_name") == a.master(n), "a master on every fifth floor, %d" % n)
		check(not f.has("mod") or g.meta.d.mods.has(f.mod), "a known condition on floor %d" % n)
		if n > 1:
			var low: Dictionary = a.tower_floor(n - 1)
			check(float(f.hp) > float(low.hp) and float(f.dmg) >= float(low.dmg), "floor %d is harder than the one below" % n)
			check(int(a.tower_pay(n).coins) > int(a.tower_pay(n - 1).coins), "and pays more")
		if n > 5 and a.master(n):
			check(int(a.tower_pay(n).gems) > int(a.tower_pay(n - 5).gems), "every master pays more than the last")
	check(places.size() == a.top(), "every floor has its own place")
	var whole := 0
	for n in range(1, a.top() + 1):
		whole += int(a.tower_pay(n).gems)
	check(int(a.tower_pay(a.top()).gems) == 100 and whole <= 250, "a hundred crystals at the top, and the whole climb is worth about two dollars of them (%d)" % whole)
	var sp: RefCounted = g.ui.screens.spire
	g.meta.s.tower = 4
	sp._seen = 0
	sp.open()
	check(g.mode == "spire" and sp.sel == 5 and g.ui.screens.layout().has("climb"), "the Tower opens at the next floor")
	sp.scroll = 300.0
	check(g.ui.screens.show.grabs(Vector2(480, 300)) == "climb" and g.ui.screens.show.grabs(Vector2(1000, 300)) == "", "only the tower itself is dragged")
	g.ui.screens.show.drag("climb", Vector2(0, 90), 0.016)
	check(sp.scroll == 390.0 and sp.held, "the finger pulls it down")
	g.ui.screens.show.let_go()
	for i in range(200):
		sp.scroll = maxf(sp.scroll, sp.reach() + 50.0) if i == 0 else sp.scroll
		sp.tick(0.033)
	check(sp.scroll <= sp.reach() + 1.0, "and it never glides past its top")
	for part in ["sky", "roof", "balcony", "gate", "pole", "stop", "stop_won", "ring", "arrow", "wall%d" % (sp._band(1) + 1), "wall%d" % (sp._band(a.top()) + 1)]:
		check(ResourceLoader.exists(sp.ART + part + ".webp"), "the Tower is painted, not drawn with shapes: " + part)
	for n in range(1, a.top() + 1):
		sp.scroll = sp._to(n)
		check(sp._at(n).y > 170.0 and sp._at(n).y < 500.0, "floor %d can be brought before the eyes" % n)
	sp.sel = 6
	check(not g.ui.screens.layout().has("climb") and g.ui.screens.layout().has("mine"), "a floor above it is closed")
	sp.sel = 5
	g.ui._edges["climb"] = true
	sp.act()
	check(g.mode == "loadout" and g.game_mode == "tower" and g.floor_no == 5 and g.stage.m.id == "tower_5", "the button leads to the fight of that floor")
	var gems: int = g.total_gems
	g._start_run()
	g._win()
	check(g.meta.s.tower == 5 and g.total_gems - gems >= int(a.tower_pay(5).gems), "the first victory counts and pays")
	gems = g.total_gems
	g.floor_no = 5
	g._set_mode("tower")
	g._start_run()
	g._win()
	check(g.meta.s.tower == 5 and g.total_gems - gems < 25, "the second one does not pay again")
	g.leave_results(false)
	check(g.mode == "spire" and sp.sel == 6, "after the results the hunter is back in the Tower")
	g.meta.s.tower = a.top()
	check(a.next_floor() == a.top(), "nothing above the top")
	sp.open()
	check(g.ui.screens.layout().has("climb"), "the top may be fought again")
	g.meta.s.tower = 47
	a.new_day(g.day)
	check(g.meta.s.tower == a.top() - 1, "who climbed the old endless Tower still has the top to win")
	g.meta.s.tower = kept[0]
	g.total_gems = kept[1]
	g.total_coins = kept[2]
	g.meta.s.plans = kept[3]
	sp._seen = 0
	g.floor_no = 1


## The Tower grows, the event of the week changes, contracts and the chest pay once.
func _test_arena(g: Node3D) -> void:
	var a: RefCounted = g.arena
	check(JSON.stringify(a.tower_floor(7)) == JSON.stringify(a.tower_floor(7)), "a floor is the same for everybody")
	_test_tower(g, a)
	_test_royale_places(g)
	_test_royale_words(g)
	_test_hunt(g)
	_test_titans(g)
	_test_low()
	check(a.event(g.day).id != a.event(g.day + 7).id, "a new event every week")
	check(a.event_left(g.day) >= 1 and a.event_left(g.day) <= 7, "a week has seven days")
	for id in ["tower", "event"]:
		g._set_mode(id)
		check(g.cur_waves.size() > 0 or g.goal != "waves", id + " can be started")
	a.new_day(g.day)
	check(g.meta.s.pacts.size() == 4, "four contracts")
	check(a.take_pact(0).is_empty(), "an unfinished contract pays nothing")
	for i in range(4):
		g.meta.s.pacts[i].n = 99999
	check(not a.chest_ready() or a.pact_done(0), "the chest waits for the contracts")
	for i in range(4):
		check(not a.take_pact(i).is_empty(), "a finished contract pays")
		check(a.take_pact(i).is_empty(), "but only once")
	check(a.chest_ready() and not a.take_chest().is_empty() and a.take_chest().is_empty(), "the chest opens once")
	g._set_mission(0)
	g.mode = "title"


## The picture gets simpler on a slow phone, stays on a quick one, and the player's own choice is kept.
func _test_quality(g: Node3D) -> void:
	var q: Node = g.quality
	var levels: Array = q.data().levels
	g.meta.s.set.gfx = 0
	g.meta.s.set.gfx_auto = 0
	q.apply()
	var run := func(ms: Callable, secs: float) -> void:
		var t := 0.0
		while t < secs:
			var dt: float = ms.call(q.level)
			q.tick(dt)
			t += dt
	run.call(func(_l: int) -> float: return 1.0 / 60.0, 20.0)
	check(q.level == 0, "sixty frames a second keep the best picture")
	run.call(func(l: int) -> float: return [0.045, 0.030, 0.0166, 0.0166][l], 25.0)
	check(q.level == 2, "a slow phone gets a simpler picture until it runs smoothly, level %d" % q.level)
	run.call(func(l: int) -> float: return [0.045, 0.030, 0.0166, 0.0166][l], 120.0)
	check(q.level == 2, "and it stays there")
	run.call(func(_l: int) -> float: return 1.0 / 60.0, 5.0)
	g.meta.s.set.gfx_auto = 2
	q.apply()
	run.call(func(_l: int) -> float: return 1.0 / 60.0, 120.0)
	check(q.level == 0, "a strong phone that stumbled once gets the best picture back, level %d" % q.level)
	g.meta.s.set.gfx = 1
	q.apply()
	run.call(func(_l: int) -> float: return 0.05, 10.0)
	check(q.level == 0, "the player's own choice is kept")
	check(q.first(8, 8.0) == 0 and q.first(0, 0.0) == 0, "a strong or an unknown phone begins with the best picture")
	check(q.first(8, 2.0) > q.first(4, 4.0) and q.first(4, 4.0) > 0, "a weak one begins with a simpler one")
	var foe := Vector2(g.hero_x, g.gun.phase)
	g._shown = false
	g._owed = 0.0
	g._sync_nodes(0.02)
	g._shown = true
	check(is_equal_approx(g._owed, 0.02) and g.gun.phase == foe.y, "bodies move once a picture, not once a step")
	g._sync_nodes(0.02)
	check(g._owed == 0.0, "and lose no time by it")
	g.HeroCast._tex[g.HeroCast.DIR + "hunter/zz.png"] = null
	g.HeroCast.keep_only(["lisa"])
	check(not g.HeroCast._tex.has(g.HeroCast.DIR + "hunter/zz.png"), "costumes nobody wears leave the memory")
	for l in levels:
		check(q.label(levels.find(l) + 1) != "", "quality %s has a name" % l.id)
	g.meta.s.set.gfx = 0
	g.meta.s.set.gfx_auto = 0
	q.apply()


## Where the task is to kill, hold out or collect, the dead come without waves: a stream, a horde, a lull.
func _test_flow(g: Node3D) -> void:
	var was: int = g.cur_mission
	for want in ["kills", "survive", "collect", "waves"]:
		var i := 0
		while g.tuning.missions[i].get("goal", "waves") != want or g.tuning.missions[i].has("rule"):
			i += 1
		g._set_mission(i)
		g._start_run()
		g.mode = "play"
		check(g.flows() == (want != "waves"), "%s: %s" % [want, "a crowd without a pause" if want != "waves" else "waves to beat off"])
		if want == "waves":
			continue
		var seen := {}
		var gap := false
		var longest := 0.0
		for k in range(1500):
			g._wave_update(0.04)
			gap = gap or g.phase == "gap"
			seen[g.tide.k] = true
			longest = maxf(longest, g.spawn_t)
			for e in g.enemies:
				e.node.queue_free()
			g.enemies.clear()
		check(not gap and seen.size() == 3, "%s: a stream, a horde and a lull, never a pause between waves" % want)
		check(longest < 8.0, "%s: nobody waits long for the next one" % want)
	var road: Dictionary = g.stars_best
	var bite: Array = []
	for far in [0, 200]:                         # the side modes keep up with the story
		g.stars_best = {}
		for i in range(far):
			g.stars_best[g.tuning.missions[i].id] = 1
		g._front = -1
		for id in ["timed", "daily", "event"]:
			g._set_mode(id)
			bite.append(g.stage.hp(1))
			check(g.flows(), "%s has no waves either" % id)
	check(bite[3] > bite[0] and bite[4] > bite[1] and bite[5] > bite[2], "and is stronger for one who has come further")
	g.stars_best = road
	g._front = -1
	g._set_mission(was)
	g.mode = "title"


## The expedition: the ways never cross and all lead on, the steps, the trader, the meetings, the end.
func _test_trail(g: Node3D) -> void:
	var road: Dictionary = g.stars_best.duplicate()
	var purse := [g.total_coins, g.total_gems]
	var t = g.trail
	g.loadout.assign(["pistol", "katana"])
	g._set_mode("rogue")
	check(t.v("dmg") == 0.0, "no trophies outside of a run")
	for turn in range(60):
		t.start()
		var rows: Array = t.run().map
		check(rows.size() == int(t.d.steps) and rows.back().size() == 1 and rows.back()[0].k == "boss", "a circle ends with its master")
		for i in range(rows.size() - 1):
			var reached := {}
			var edge := 0
			for n in rows[i]:
				check(not n.to.is_empty() and n.to[0] >= edge, "every place leads on and no ways cross")
				edge = n.to.back()
				for x in n.to:
					reached[x] = true
			check(reached.size() == rows[i + 1].size(), "every place can be reached")
		check(rows.any(func(r: Array) -> bool: return r.any(func(n: Dictionary) -> bool: return n.k == "shop")) , "there is a trader")
	check(g.mode == "trail" and t.on() and t.ways().size() == 3, "the run begins at the crossroads")
	check(not t.go(9), "nobody walks where no way leads")
	# a fight, its reward, the next step
	check(t.go(1) and g.mode == "play" and g.game_mode == "rogue", "a step into a fight")
	g.hp = g.hp_max * 0.5
	g.coins = 50
	g._finish(true)
	check(g.mode == "trail" and t.run().view == "trophy" and int(t.run().row) == 0 and int(t.run().col) == 1, "a victory opens the trophies")
	check(is_equal_approx(t.run().hp, 0.5) and int(t.run().skulls) >= int(t.d.skulls.fight) and int(t.run().coins) == 50, "wounds, skulls and coins stay")
	var id: String = t.run().offer[0]
	t.choose(0)
	check(t.have(id) == 1 and t.run().view == "map", "the trophy is taken")
	# a saved run comes back as it was, numbers as the file keeps them
	var kept: Variant = JSON.parse_string(JSON.stringify(t.run()))
	g.meta.s.trail = kept
	check(not t.ways().is_empty() and t.go(t.ways()[0]), "a run goes on after a pause")
	if g.mode == "play":
		g.hp = g.hp_max * 0.25
		t.fled()
		check(is_equal_approx(t.run().hp, 0.25) and int(t.run().row) == 0, "who flees keeps the wounds and the place")
	# the trader
	t.run().view = "shop"
	t.run().boons = {}
	t._sum = {}
	t.run().skulls = 0
	t._fill_shop()
	check(t.run().stock.size() == 4 and not t.buy(0) and not t.reroll() and not t.bandage(), "nothing is free")
	t.run().skulls = 1000
	id = t.run().stock[2]
	var price: int = t.cost(id)
	check(t.buy(2) and not t.buy(2) and t.have(id) == 1 and int(t.run().skulls) == 1000 - price, "a thing is sold once")
	var first: int = t.roll_cost()
	check(t.reroll() and t.roll_cost() > first, "new goods cost more every time")
	t.run().hp = 0.5
	check(t.bandage() and is_equal_approx(t.run().hp, 0.5 + float(t.d.heal[1]) / 100.0), "bandages heal")
	# every answer of every meeting, many times over
	for e in t.d.events:
		for i in range(e.options.size()):
			for turn in range(12):
				t.run().merge({"view": "event", "event": e.id, "said": "", "sprung": false, "skulls": 200, "hp": 0.3, "boons": {"fury": 1, "weak": 1}}, true)
				t._sum = {}
				check(t.answer(i) and t.run().said != "" and not t.answer(i), "%s: an answer is given once" % e.id)
				check(float(t.run().hp) >= 0.05 and float(t.run().hp) <= 1.0 and int(t.run().skulls) >= 0, "and never kills or leaves debts")
	t.run().merge({"skulls": 0, "boons": {}, "said": ""}, true)
	t._sum = {}
	t.run().event = "fire"
	check(t.can(t.event().options[0]) and not t.can(t.event().options[1]) and not t.can(t.event().options[2]), "what cannot be done is not offered")
	# the master, the crossroads and the way home
	t.run().row = int(t.d.steps) - 2
	t.run().col = 0
	check(t.go(t.ways()[0]) and g.stage.m.has("boss_name"), "the master waits at the end")
	g._finish(true)
	check(t.run().offer.all(func(k: String) -> bool: return int(t.d.boons[k].rare) == 2) and int(t.run().gems) > 0, "he leaves legends and crystals")
	t.choose(-1)
	check(t.run().view == "clear", "then the crossroads")
	var easy: float = t.stage_of({"k": "fight", "place": "platform"}, 1).hp
	check(t.stage_of({"k": "fight", "place": "platform"}, 9).hp > easy * 1.5, "deeper is harder")
	t.deeper()
	check(int(t.run().circle) == 1 and int(t.run().row) == -1, "a new circle")
	t.run().coins = 1000
	g.total_coins = 0
	t.leave()
	check(g.mode == "win" and not t.on() and g.total_coins >= int(1000 * float(t.d.pay)) and g.result.head != "", "home with the loot")
	# death ends it
	t.start()
	t.go(0)
	g._finish(false)
	check(g.mode == "over" and not t.on(), "death ends the run")
	g.set_out()
	check(g.mode == "trail" and t.on(), "and another begins")
	g.meta.s.trail = {}
	g.stars_best = road
	g.total_coins = purse[0]
	g.total_gems = purse[1]
	g._front = -1
	g._set_mission(0)
	g.mode = "title"


## Every trophy does what its card says.
func _test_boons(g: Node3D) -> void:
	var t = g.trail
	g.loadout.assign(["pistol", "katana"])
	g._set_mode("rogue")
	t.start()
	var known := ["dmg", "rate", "speed", "hp", "leech", "armor", "crit", "dash", "charge", "boom", "burn", "ice", "big", "rage", "greed", "mag", "edge", "thorn", "meal", "rise", "flow"]
	for id in t.d.boons:
		for k in t.d.boons[id].eff:
			check(k in known, "%s: %s is known" % [id, k])
		check(ResourceLoader.exists("res://assets/sprites/icons/%s.png" % t.d.boons[id].icon), id + " has an icon")
	t.go(0)
	var was := {"dmg": g.dmg_mult("pistol"), "rate": g.gun_rate("pistol"), "mag": g.gun_mag("pistol"), "dash": g.dash_cd_full()}
	for id in ["fury", "drum", "mags", "wind"]:
		t.take(id)
	check(g.dmg_mult("pistol") > was.dmg * 1.1 and g.gun_rate("pistol") < was.rate and g.gun_mag("pistol") > was.mag and g.dash_cd_full() < was.dash, "damage, rate, magazine and dash")
	g._spawn("walker")
	var e: Dictionary = g.enemies.back()
	e.x = g.hero_x + 1.0
	e.hp = 9999.0
	g.inv = 0.0
	var hp0: float = g.hp
	g._hurt(10.0)
	var full: float = hp0 - g.hp
	t.take("plate")
	t.take("thorn")
	g.inv = 0.0
	hp0 = g.hp
	g._hurt(10.0)
	check(hp0 - g.hp < full * 0.95 and e.hp < 9999.0, "the plate holds and the jacket bites")
	t.take("fang")
	t.take("powder")
	t.run().boons.powder = 20
	t._sum = {}
	hp0 = g.hp
	var skulls := int(t.run().skulls)
	g._damage(e, 99999.0, "bullet", "pistol")
	check(g.hp > hp0 and int(t.run().skulls) > skulls and not g.blasts.is_empty(), "a kill heals, pays and blows up")
	t.take("phoenix")
	g.hp = 0.0
	check(t.rise() and g.hp > 0.0, "the feather raises the fallen")
	g.hp = 0.0
	check(not t.rise(), "but once")
	g.meta.s.trail = {}
	g._set_mission(0)
	check(g.trail.v("dmg") == 0.0, "nothing is carried into the story")
	g.mode = "title"


## The great ones warn before every move, a dash saves the hero, and a charge leaves them open.
func _test_boss_moves(g: Node3D) -> void:
	var was: int = g.cur_mission
	g._set_mission(59)
	g._start_run()
	g.mode = "play"
	var m: RefCounted = g.moves
	var d: Dictionary = g.tuning.boss_moves
	for k in ["charge", "rain", "wave", "call"]:
		for safe in [false, true]:
			for e in g.enemies:
				e.node.queue_free()
			g.enemies.clear()
			m.begin()
			g.hero_x = 10.0
			g.cam.position.x = g.cam_goal()
			g._spawn("boss")
			var e: Dictionary = g.enemies.back()
			e.x = 13.5
			g.hp = 100.0
			g.inv = 0.0
			m.start(e, k, -1.0)
			var early := false
			for i in range(170):
				g.inv = 0.0
				g.dash_t = 0.1 if safe else 0.0
				if e.has("move"):
					m.act(e, g.hero_x - e.x, 0.02)
				m.tick(0.02)
				early = early or g.hp < 100.0 and i * 0.02 < 0.5
			check(not early, "%s: the hero has half a second to answer" % k)
			if k == "call":
				check(e.guard > 0.0 and m.wound(e) < 1.0, "a shield while the helpers live")
				for f in e.kin:
					f.hp = 0.0
				m.tick(0.02)
				check(m.wound(e) == 1.0, "and none without them")
			else:
				check((g.hp == 100.0) == safe, "%s: only a dash saves him" % k)
			if k == "charge":
				check(m.wound(e) > 1.0, "after a charge he stands open")
	g.dash_t = 0.0
	var great: Dictionary = g.enemies[0]
	check(m.of(great).size() == d.sets.finale.size(), "the last one of a place knows every move")
	g._spawn("walker")
	check(m.of(g.enemies.back()).is_empty(), "the crowd knows none")
	for id in d.sets:
		for k in d.sets[id]:
			check(d.has(k) and m.TIPS.has(k), "%s: move %s is known" % [id, k])
	for e in g.enemies:
		e.node.queue_free()
	g.enemies.clear()
	m.begin()
	g._set_mission(was)
	g.mode = "title"


## The tables of the best: what is told to the server, what a place pays, and that it pays once.
func _test_ranks(g: Node3D) -> void:
	var m: RefCounted = g.meta
	var day: int = g.day
	var kept := [m.s.board, m.s.board_paid, g.total_gems, g.account.ranks, m.s.tower]
	m.s.board = {}
	m.s.tower = 4
	m.note("wave", 9, day)
	m.note("wave", 6, day)
	check(m.results(day) == {"week": m.week(day), "tower": 4, "wave": 9}, "the best of the week is kept")
	check(m.results(day + 7).week == m.week(day) and not m.results(day + 14).has("wave"), "a late result keeps its week, an old one is dropped")
	m.note("timed", 30, day + 7)
	check(not m.s.board.has("wave") and m.s.board.timed == 30, "Monday begins anew")
	check(m.prize(0) == 0 and m.prize(1) > m.prize(2) and m.prize(2) > m.prize(10) and m.prize(5000) == 0, "prizes fall with the place")
	m.s.board_paid = 0
	g.total_gems = 0
	var a := {"week": 5, "boards": {}, "last": {"wave": 1.0, "timed": 0.0}}
	g.account.take_ranks(a)
	g.account.take_ranks(a)
	check(g.total_gems == m.prize(1), "a week is paid once")
	g.account.take_ranks({"error": "net"})
	check(g.account.ranks.has("boards"), "a broken line does not wipe the tables")
	m.s.board = kept[0]
	m.s.board_paid = kept[1]
	g.total_gems = kept[2]
	g.account.ranks = kept[3]
	m.s.tower = kept[4]


## The strength of a hero is spread over all four acts, whatever the purse holds.
func _test_growth(g: Node3D) -> void:
	var caps: Array = g.tuning.armory.caps
	var places: int = g.meta.d.chapters.filter(func(c: Dictionary) -> bool: return c.has("missions")).size()
	check(caps.size() == places and caps.back() == g.tuning.armory.max_level and caps[1] <= 3, "the last level opens in the last location")
	for i in range(1, caps.size()):
		check(caps[i] >= caps[i - 1] and caps[i] <= caps[i - 1] + 1, "a level at a time")
	var most := 0
	for id in g.meta.d.skills.nodes:
		most += int(g.meta.d.skills.nodes[id].max)
	# XP of a stage on the average grows with the crowd: 850, 1050, 1300 (tools/play_campaign.gd career)
	check(g.level_info(20 * 850).level - 1 <= most / 8, "the first location gives a few points, not all")
	check(g.level_info(120 * 1050).level - 1 <= most / 2, "half of the skills are left for the later acts")
	check(g.level_info(480 * 1300).level - 1 >= most, "the whole story is enough for every skill")
	# a save from before gives the points back and pays out what is above the cap
	var was := [g.upgrades, g.total_coins, g.meta.s.skills, g.stars_best]
	g.upgrades = {"rifle": 5, "armor/mag": 1, "ab_mech": 6}
	g.total_coins = 0
	g.meta.s.skills = {"dmg": 3}
	g.stars_best = {}
	g.meta.s.econ = 0
	g._settle()
	var c: Array = g.tuning.armory.costs
	var a: Array = g.gear.d.level.costs
	check(g.upgrades["rifle"] == 2 and g.upgrades["armor/mag"] == 1 and g.meta.s.skills.is_empty(), "levels above the cap are taken back")
	check(g.total_coins == int(c[2]) + int(c[3]) + int(c[4]) + int(a[1]) + int(a[2]) + int(a[3]) + int(a[4]) + int(a[5]), "and paid for: %d" % g.total_coins)
	g._settle()
	check(g.upgrades["rifle"] == 2, "only once")
	g.upgrades = was[0]
	g.total_coins = was[1]
	g.meta.s.skills = was[2]
	g.stars_best = was[3]


## A finished location opens as a nightmare: stronger, with stars of its own, and the story's progress stays as it was.
func _test_nightmare(g: Node3D) -> void:
	var was: Dictionary = g.stars_best.duplicate()
	var c: Dictionary = g.meta.d.chapters[0]
	g.stars_best = {c.missions[0]: 3}
	g._front = -1
	check(not g.dark_open(c), "an unfinished location has no nightmare")
	for id in c.missions:
		g.stars_best[id] = 2
	g._front = -1
	check(g.dark_open(c), "a finished one has")
	g.dark = true
	var first: int = g.mission_index(c.missions[0])
	check(g.can_play(first) and not g.can_play(first + 1), "it begins with the first mission")
	check(not g.can_play(g.mission_index(g.meta.d.chapters[1].missions[0])), "the next location is not there yet")
	g._set_mission(first)
	var m: Dictionary = g.tuning.missions[first]
	check(g.stage.hp(1) > float(m.hp) * 1.5 and g.stage.dmg() > float(m.dmg) and float(g.stage.m.elite) > 0.1, "the enemies are stronger")
	g._start_run()
	g._finish(true)
	check(int(g.stars_best.get(c.missions[0] + "!", 0)) >= 1 and int(g.stars_best[c.missions[0]]) == 2, "its stars are kept apart")
	check(g.can_play(first + 1) and g.mission_unlocked(first + 1), "the next one opens")
	g.leave_results(true)
	check(g.cur_mission == first + 1 and g.dark, "and follows")
	g.ui.screens.open_place(false)
	check(not g.dark, "the map leads to the ordinary missions")
	g.stars_best = was
	g._front = -1
	g._set_mission(0)
	g.mode = "title"


## What the web build downloads later is really there, and act I needs none of it.
func _test_packs(g: Node3D) -> void:
	var packs: GDScript = g.Packs
	for key in packs.data().acts:
		check(packs.has(key), key + " is there")
		for p in packs.data().acts[key]:
			check(g.Place3D.places().has(p) and packs.of_place(p) == key, p + " is a place of " + key)
	for key in packs.data().art:
		check(packs.has(key), key + " is there")
	for look in packs.data().looks:
		check(packs.has("look_" + look), look + " is there")
	for i in range(120):
		check(packs.of_place(g.tuning.missions[i].place) in ["", "more1"], "act I has its main places from the start: " + g.tuning.missions[i].id)
	check(packs.of_fight(g.tuning.missions[0].place).is_empty(), "the first fight waits for nothing")
	check(packs.of_fight("pearltrain") == ["more3", "act3"], "a place on a borrowed floor needs both parts")
	for c in g.meta.d.chapters:                      # every location has several places, and never three fights in one of them running
		var row: Array = c.missions.map(func(id: String) -> String: return String(g.tuning.missions[g.mission_index(id)].place))
		var kinds := {}
		for p in row:
			kinds[p] = true
		check(kinds.size() >= 4, c.id + " has different places")
		for p in kinds:
			check(g.Place3D.here(p), "the pictures of %s are there" % p)
	for i in range(120, g.tuning.missions.size()):
		check(packs.of_place(g.tuning.missions[i].place) != "", "a later act comes later: " + g.tuning.missions[i].id)
	check(g.packs.look("bear", "grom") == "bear" and g.packs.look("nobody", "grom") == "grom", "a costume without pictures leaves the plain one")


## Behind the curtain nothing of the fight moves, and it lifts by itself.
func _test_loading(g: Node3D) -> void:
	g._set_mission(25)
	g.curtain = true
	g._start_run()
	g.mode = "play"
	check(g.loading(), "a fight begins with the curtain")
	var n := 0
	while g.loading() and n < 900:
		g._process(1.0 / 60.0)
		check(g.play_time == 0.0 or not g.loading(), "the clock stands still")
		n += 1
	check(not g.loading() and n >= 3, "the curtain lifts, %d frames" % n)
	check(g.EnemyCast.left() == 0, "every picture is ready")
	check(g.ui.whole().encloses(Rect2(0, 0, 1280, 720)), "the edge of a hit covers the whole screen")
	g.curtain = false
	g._set_mission(0)
	g.mode = "title"


## The ribbon of the pass follows the finger, a tap still opens a card, and every prize has its own picture.
func _test_showroom(g: Node3D) -> void:
	var h: RefCounted = g.ui.screens.show
	g.ui.screens._go("pass")
	h.scroll = 0.0
	h.drag("scroll", Vector2(-120, 0), 0.016)
	check(h.scroll == 120.0, "the ribbon follows the finger")
	h.let_go()
	for i in range(200):
		h.tick(1.0 / 60.0)
	check(h.scroll > 120.0 and h.scroll <= h.reach() + 1.0, "it runs on and stops inside")
	for id in g.tuning.skins:
		check(h.art(id) != null, id + " has a big picture")
		if g.tuning.skins[id].item != "hero":
			check(h.Solid.has(id), id + " can be turned in 3D")
		else:
			var c: Node3D = h.HeroCast.new()
			c.setup(g.tuning.skins[id].look, 2.8)
			for s in ["legs", "stand", "pistol", "rifle", "katana", "shotgun", "minigun", "plasma"]:
				check(c.sheets.has(s), "%s is drawn for %s" % [id, s])
			c.free()
	h.look("rifle_kraken", "pass", h.prizes())
	check(g.mode == "preview" and h.item() == "rifle", "a weapon opens in full size")
	g.mode = "title"


## Every menu can be laid out, and every button lies on the screen.
func _test_menus(g: Node3D) -> void:
	for m in g.MENUS:
		g.scene_id = "intro"
		g.scene_i = 0
		g.mode = m
		var L: Dictionary = g.ui._layout()
		check(not L.is_empty(), m + " has buttons")
		for n in L:
			check(n == "scene" or n.begins_with("place_") or n.begins_with("tier_") or n.begins_with("card_") or Rect2(0, 0, 1280, 720).encloses(L[n].rect), "%s: %s is on the screen" % [m, n])
	for c in g.meta.d.chapters:                          # places keep clear of the edges a 16:9 phone cuts off
		check(c.at[0] >= 200 and c.at[0] <= 1080 and c.at[1] >= 100 and c.at[1] <= 660, c.id + " is well inside the map")
	for item in g.ui.screens.MENUS:                      # every menu opens from the map and leads back to it
		g.mode = "map"
		g.ui._edges["go_" + item[0]] = true
		g.ui.screens.act()
		check(g.mode == item[0], item[0] + " opens from the map")
		g.ui._edges["back"] = true
		g.ui.screens.act()
		check(g.mode == "map", item[0] + " leads back to the map")
	g.ui.screens.ask = {}
	g.total_coins = 0
	g.total_gems = 0
	for good in g.meta.d.shop.items:
		if good.has("usd"):
			g.ui.screens._buy(good)
			check(g.ui.screens.ask.is_empty(), good.id + " is not given for nothing")
	check(g.total_gems == 0 and not g.meta.s.gold, "real-money goods stay in the shop")
	g.admin = true
	for good in g.meta.d.shop.items:
		g.ui.screens._buy(good)
		if good.has("usd"):
			check(not g.ui.screens.ask.is_empty(), good.id + " asks first")
			g.ui.screens.ask.yes.call()
			g.ui.screens.ask = {}
	g.admin = false
	check(g.meta.vip(g.day) and g.meta.s.gold and g.total_gems > 1000, "the test purchases are handed out")
	g.wipe()
	check(g.total_gems == 0 and not g.meta.s.vip and g.mode == "title", "a wiped game is new")


func _test_account(g: Node3D) -> void:
	var a: Node = g.account
	for c in [["nobody", false, false, false, 500, -1, "local", "a new account takes the progress of the phone"],
			["nobody", false, false, true, 0, 300, "server", "an empty phone gets the progress of the account"],
			["nobody", false, false, true, 900, 300, "local", "a phone that went further keeps its own"],
			["other", true, false, true, 900, 300, "server", "a stranger's progress is not mixed in"],
			["other", true, false, false, 900, -1, "fresh", "and a new account does not inherit it"],
			["mine", false, false, true, 100, 300, "server", "what another phone has saved comes here"],
			["mine", true, true, true, 100, 300, "local", "played without a connection, nobody else saved"],
			["mine", true, false, true, 100, 300, "server", "both saved: the further one stays"],
			["mine", true, false, true, 400, 300, "local", "both saved, this phone is further"]]:
		check(a.pick(c[0], c[1], c[2], c[3], c[4], c[5]) == c[6], c[7])
	g.wipe()
	g.total_coins = 777
	g.total_xp = 1234
	g.owned["hero_frost"] = true
	g.stars_best["metro_platform"] = 2
	g.meta.s.gold = true
	var text: String = g.save_text()
	check(a.xp_of(text) == 1234 and text.length() < 20000, "a save is a short text")
	check(a.xp_of("") == -1 and a.xp_of("rubbish [") == -1 and a.xp_of('[wallet]\nxp=Object(Node,"a":1)') == -1, "what is not a save is not taken")
	g.wipe()
	check(g.total_coins == 0 and not g.is_owned("hero_frost"), "wiped")
	a.settle({"id": "x", "nick": "Рома", "owner": "nobody", "dirty": false, "same": false, "save": text})
	check(g.total_coins == 777 and g.total_xp == 1234 and g.is_owned("hero_frost") and g.meta.s.gold and int(g.stars_best.metro_platform) == 2, "the progress comes back from the server")
	check(a.nick == "Рома", "the nick is known")
	g.meta.s.gold = false
	g.ui.screens._pay({"id": "pass", "name": "x", "usd": 4.99})
	check(g.ui.screens.ask.is_empty() and not g.meta.s.gold, "the golden pass is not given for nothing")
	a.settle({"id": "x", "nick": "Рома", "admin": true, "owner": "mine", "dirty": false, "same": true, "save": text})
	check(g.admin and g.meta.s.gold and g.total_coins == 1000000 and g.total_gems == 1000000, "the owner has the pass and a full purse")
	g.total_coins = 2000000
	g.day += int(g.meta.d["pass"].days)
	g._new_day()
	check(g.meta.s.gold and g.total_coins == 2000000, "and the pass of the next season too")
	g.day -= int(g.meta.d["pass"].days)
	a.settle({"id": "y", "nick": "Аня", "owner": "other", "dirty": false, "same": false, "save": ""})
	check(not g.admin and g.total_coins == 0 and not g.meta.s.gold, "another player begins from the first day")
	check(not g.load_text('[wallet]\ncoins=Object(Node,"x":1)'), "a save with an object in it is refused")
	a.nick = ""
	g.wipe()


## Every phrase of the code and the data has its English, with the same numbers in it, and the language changes at once.
func _test_words(g: Node3D) -> void:
	var books := {}
	for l: String in g.Words.ALL:
		if l != "ru":
			books[l] = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % l))
	var ru := RegEx.create_from_string("[А-Яа-яЁё]")
	var lit := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"|#.*")
	var slot := RegEx.create_from_string("%[0-9.]*[ds%]|%\\.[0-9]f")
	var said := {}
	for file in DirAccess.get_files_at("res://src"):
		if not file.ends_with(".gd"):
			continue
		var f := file.get_basename()
		for line in FileAccess.get_file_as_string("res://src/" + file).split("\n"):
			for m in lit.search_all(line):
				if m.get_string().begins_with("#"):
					break
				if ru.search(m.get_string(1)):
					said[m.get_string(1).c_unescape()] = f
	for own in g.Words.ALL.values():                     # said in the language they name
		said.erase(own)
	for f in ["meta", "story", "tuning", "campaign", "arena", "hunt", "royale"]:
		_phrases(JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % f)), f, ru, said)
	check(said.size() > 700, "the phrases are found: %d" % said.size())
	var alien := {"uk": RegEx.create_from_string("[ЁёЪъЫыЭэЎў]"), "be": RegEx.create_from_string("[ИиЩщЪъЇїЄєҐґ]")}      # letters this language does not have
	for l: String in books:
		var wrong := []
		for p in said:
			var t := String(books[l].get(p, ""))
			var a := slot.search_all(p).map(func(m: RegExMatch) -> String: return m.get_string())
			var b := slot.search_all(t).map(func(m: RegExMatch) -> String: return m.get_string())
			if t == "" or (alien.get(l, ru) as RegEx).search(t) != null or a != b:
				wrong.append("%s «%s»" % [said[p], p])
		check(wrong.is_empty(), "%s has every phrase, %d do not fit: %s" % [l, wrong.size(), wrong.slice(0, 5)])
	var was: Dictionary = g.meta.s.duplicate(true)
	g.speak("en")
	var left := {}
	_phrases([g.tuning, g.meta.d, g.meta.story], "data", ru, left)
	check(left.is_empty() and g.gems_text(1) == "+1 crystal" and g.gems_text(3) == "+3 crystals", "the game speaks English: %s" % [left.keys().slice(0, 3)])
	check(g.gems_text(21) == "+21 crystals", "21 crystals in English")
	check(g.meta.s == was, "the progress stays")
	var feat := {}
	for f in g.meta.d.feats:
		feat[f.id] = int(f.n)
	check(feat.book == g.meta.story.beasts.size() and feat.stars3 == g.tuning.missions.size() * 3, "the feats for everything ask for everything there is")
	for l: Array in [["uk", "Веспер", "+21 кристал"], ["be", "Веспер", "+21 крышталь"], ["pl", "Vesper", "+21 kryształów"], ["de", "Vesper", "+21 Kristalle"]]:
		g.speak(l[0])
		check(g.meta.d.heroes[0].name == l[1] and g.gems_text(21) == l[2], "%s: %s, %s" % [l[0], g.meta.d.heroes[0].name, g.gems_text(21)])
	g.speak("xx")
	check(g.Words.lang == "en", "an unknown language is English")
	g.speak("ru")
	check(g.meta.d.heroes[0].name == "Веспер" and g.gems_text(3) == "+3 кристалла", "and Russian again")


func _phrases(x: Variant, from: String, ru: RegEx, out: Dictionary) -> void:
	if x is String and ru.search(x):
		out[x] = from
	elif x is Array:
		for y in x:
			_phrases(y, from, ru, out)
	elif x is Dictionary:
		for k in x:
			_phrases(x[k], from, ru, out)


## The upper body sits on the hips in every pose of every weapon: a belt found in the wrong place tears the figure in two.
func _joints() -> void:
	for f in DirAccess.get_files_at("res://assets/data"):
		if not f.begins_with("cast_") or not f.ends_with(".json") or f == "cast_toy.json":
			continue
		var sheets: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/" + f)) as Dictionary).get("sheets", {})
		for n: String in sheets:
			var plain := n.split("_")[0]
			if n in ["legs", "stand", "down"]:
				continue
			for i in range(sheets[n].size()):
				var a: Array = sheets[n][i].at
				if not n.contains("katana"):                 # a sword reaches out behind the back, the rest do not
					check(a[0] > 70.0 and a[0] < 210.0, "%s %s %d: the belt is at %d" % [f, n, i, a[0]])
				if n != plain and not n.contains("katana"):
					check(absf(a[0] - sheets[plain][i].at[0]) < 45.0, "%s %s %d stands like the plain weapon" % [f, n, i])
				check(absf(a[1] - sheets[plain][i].at[1]) < 60.0, "%s %s %d is as tall as with the plain weapon" % [f, n, i])


## A skin given to another weapon in an update is still owned and worn.
func _moved() -> void:
	var g: Node = load("res://src/main.gd").new()
	g.tuning = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/tuning.json"))
	g.owned = {"rifle_kitty": true}
	g.skin = {"rifle": "rifle_kitty"}
	g._move_skins()
	check(g.is_owned("shotgun_kitty") and g.skin.get("shotgun", "") == "shotgun_kitty" and not g.skin.has("rifle"), "a skin that moved to another weapon stays with its owner")
	g.free()


## Every painted weapon has a voice and a shot of its own, and every sound the game asks for by name exists.
func _voices(g: Node) -> void:
	var heard := {}
	for id: String in g.tuning.skins:
		if g.tuning.skins[id].item == "hero":
			continue
		var v: String = g.Shots.style(id).get("voice", "")
		check(v != "" and g.sfx.has(v) and not heard.has(v), id + " has a voice of its own")
		heard[v] = true
	for k in g.sfx.LATER:
		check(g.sfx.has(k), "the sound " + k + " is there")
	for p in g.Place3D.places():
		check(p == "_note" or FileAccess.file_exists("res://assets/audio/%s.ogg" % g.Place3D.places()[p].sound), "the place %s can be heard" % p)
	for who in g.meta.story.names:
		check(g.meta.d.voices.has(who), who + " speaks")


## Every act has a map and places of its own, and an omen that changes the fight.
func _test_acts(g: Node3D) -> void:
	var seen := {}
	var pics := {}
	for i in range(g.tuning.missions.size()):
		var act: int = i / 120
		var place: String = g.tuning.missions[i].place
		check(int(seen.get(place, act)) == act, "%s stands in one act only" % place)
		seen[place] = act
	for a in g.meta.d.acts:
		pics[a.get("pic", "map")] = true
	check(pics.size() == 4, "four acts, four maps")
	g.enemies.clear()
	g._put_enemy("walker", g.hero_x + 6.0, 2.75, Color.WHITE, 50.0)
	check(g.aim_slope(g.hero_x + 1.0, 2.1, 1.0) == 0.0, "rounds fly level at the grown ones")
	g.enemies.clear()
	g._put_enemy("hound", g.hero_x + 6.0, 1.85, Color.WHITE, 50.0)
	check(g.aim_slope(g.hero_x + 1.0, 2.1, 1.0) < 0.0, "and dip to a hound")
	g.enemies.clear()
	var o: RefCounted = g.omens
	for want in [[1, ""], [5, "train"], [121, "icicles"], [250, "voice"], [370, "beam"]]:
		var at: int = want[0]
		while g.tuning.missions[at].get("goal", "") == "reach":
			at += 1
		g._set_mission(at)
		g._start_run()
		check(o.kind == want[1], "stage %d has the omen %s" % [at, want[1]])
		g.mode = "play"
		g.inv = 0.0
		g.hp = g.hp_max * 0.5
		var e: Dictionary = g._put_enemy("walker", g.hero_x + 0.2, 2.4, Color.WHITE, 5000.0)
		match o.kind:
			"train":
				o.call_train(1.0)
				var full: float = g.hp
				for k in range(400):
					g.dash_t = 0.0
					o.tick(0.02)
				check(o.train.is_empty() and e.hp < 5000.0, "the train takes the dead along and is gone")
				check(g.hp < full, "it hurts the one who stood still")
				o.call_train(-1.0)
				g.hp = full
				for k in range(400):
					g.dash_t = 0.1
					o.tick(0.02)
				check(g.hp == full, "a dash saves from the train")
				g.dash_t = 0.0
			"icicles":
				o.drop(3)
				check(o.falls.size() == 3 and o.falls[0].x == g.hero_x, "the first icicle aims at the hero")
				o.tick(1.4)
				check(g.hp < g.hp_max * 0.5 and e.hp < 5000.0 and e.ice > 0.0, "an icicle wounds both and freezes the dead one")
			"voice":
				o.warn = 0.1
				o.tick(0.2)
				check(o.asleep(e) and o.wound(e) > 1.0, "the Voice puts them to sleep")
				o.tick(5.0)
				check(not o.asleep(e) and o.pace() > 1.0, "they wake up in a hurry")
			"beam":
				o.shine(g.hero_x)
				var was: float = g.hp
				o.tick(1.0)
				check(o.lit() and g.hp > was and o.might() > 1.0, "the beam heals and makes strong")
				check(e.hp < 5000.0, "and burns the dead")
				o.wait = 99.0
				o.tick(20.0)
				check(o.might() == 1.0, "then it goes out")
	g._set_mission(0)
	g.mode = "title"
