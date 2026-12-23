extends Node3D
## Vesperrot, first slice in Godot: one lane, 3D look with thick outlines, played like 2D.
## The hero walks left and right only; walkers come in waves; the pistol auto-aims.
## All numbers come from res://assets/data/tuning.json (data-driven, never hardcoded here).

const TUNING_PATH := "res://assets/data/tuning.json"
const OUTLINE_SHADER := preload("res://assets/shaders/outline.gdshader")
const WORLD_W := 24.0                 # world units; one unit is 80 px of the browser prototype
const CAM_SIZE := 7.2                 # visible height in world units (hero ~1/3 of the screen)
const CAM_Y := 2.3
const CAM_OVER := 2.8                 # the camera looks past both ends so the hero never stands under the buttons
const MUZZLE_Y := 1.32
const SoftRig := preload("res://src/soft_rig.gd")
const GunRig := preload("res://src/gun_rig.gd")
const FxLayer := preload("res://src/fx_layer.gd")
const LivingPicture := preload("res://src/living_picture.gd")
const Place3D := preload("res://src/world_3d.gd")
const HERO_SKINS := ["hero", "hero_neon", "hero_toxic", "hero_gold"]   # order of the pictures in the hero rig
const STEP_NAMES := ["banner", "fight", "gap"]

var tuning: Dictionary = {}
var rng := RandomNumberGenerator.new()
var outline_mat: ShaderMaterial
var cam: Camera3D
var ui: Control

var hero: Node3D
var hero_x := 3.0
var hero_face := 1
var hp := 100.0
var hp_max := 100.0
var inv := 0.0
var dash_t := 0.0
var dash_cd := 0.0
var fire_cd := 0.0
var walk_t := 0.0
var moving := false

var enemies: Array = []     # {node, x, hp, cd, face, flash}
var bullets: Array = []     # {x, y, x0 (muzzle), v, life, age, gun, dmg}
var wave := 0               # waves started
var queue: Array = []
var spawn_t := 0.0
var phase := "banner"
var phase_t := 2.2
var kills := 0
var coins := 0
var bark_t := 0.0          # seconds until the hero may speak again
var low_hp_said := false
var gems := 0              # blue crystals found this run
var total_gems := 0        # saved wallet
var total_xp := 0          # saved player experience; the level is derived from it
var combo := 0
var combo_t := 0.0
var best_combo := 0
var play_time := 0.0
var mode := "title"         # title | missions | armory | loadout | play | over | win
const SAVE_PATH := "user://vesperrot.cfg"
var total_coins := 0        # saved wallet
var stars_best := {}        # mission id -> best star count (saved)
var upgrades := {}          # item id or "armor" -> level (saved)
const ARMORY_TABS := [
	["pistol", "rifle", "shotgun", "katana", "grenade", "minigun", "plasma", "armor"],
	["rifle_kraken", "rifle_kitty", "shotgun_bolt", "plasma_abyss", "katana_wave", "katana_abyss", "minigun_octo", "hero_neon", "hero_toxic", "hero_gold"],
]
const ARMORY_IDS := ["pistol", "rifle", "shotgun", "katana", "grenade", "minigun", "plasma", "armor", "katana_wave", "minigun_octo", "hero_neon", "hero_toxic", "hero_gold"]
var armory_tab := 0
var mission_sel := 0       # mission highlighted on the select screen
var mission_page := 0      # page of four on the select screen
const MISSIONS_PER_PAGE := 4
var rogue := false          # endless mode: generated waves, a perk after each wave
var rogue_best := 0         # best wave reached (saved)
var perks := {}             # perk id -> times taken (this run)
var perk_choices: Array = []
const PERKS := {
	"dmg": ["Ярость", "+25% урона всем оружием", "damage"],
	"speed": ["Резвость", "+12% скорости бега", "speed"],
	"heal": ["Аптечка", "Лечит 45 HP", "medkit"],
	"maxhp": ["Крепость", "+20 к макс. HP и лечение 20", "maxhp"],
	"combo": ["Хладнокровие", "Комбо дольше на 1 с", "combo"],
	"coins": ["Мародёр", "+50% монет за убийства", "coins"],
}
var tutorial_done := false  # first-run how-to shown (saved)
var muted := false          # sound off (saved)
var music_on := true        # music under the fight (saved)
var voice_t := 2.0          # s until some zombie growls
var step_n := 0
var cur_mission := 0
var cur_waves: Array = []
var goal := "waves"         # waves | survive | kills
var goal_target := 0
var bg := ""                # the mission's place (assets/data/world.json)
var bg_pic: Place3D         # the 3D place behind the fight
var bg_layer: CanvasLayer
var menu_layer: CanvasLayer
var menu_pics := {}         # title and missions screens -> living picture
var fxl: FxLayer            # sparks, brass, blood, bullets, pickups
var gun: GunRig
var clip := {}              # gun -> rounds in the magazine; ammo[] counts all rounds, magazine included
var reload_t := 0.0         # s left of the current reload
var reload_d := 1.0
var idle_t := 0.0           # s since the last shot
var case_t := -1.0          # s until the pump throws out a spent shell
var dust_t := 0.0
var result := {}            # filled when a run ends: win, stars, gain, hp_ok, combo_ok
var loadout: Array = []     # up to loadout_max items: pistol rifle shotgun katana grenade
var sel := "pistol"         # the gun the fire button uses
var ammo := {}
var grenades := 0
var slash_cd := 0.0
var slash_fx := 0.0
var slash_node: MeshInstance3D
var nades: Array = []       # {x, y, vx, vy, t}
var fx: Array = []          # {node, t, life}
const GUNS := ["pistol", "rifle", "shotgun", "minigun", "plasma"]
const HELD := ["pistol", "rifle", "shotgun", "minigun", "plasma", "katana"]   # items the fire button uses once selected
const ITEM_NAMES := {"pistol": "Пистолет", "rifle": "Автомат", "shotgun": "Дробовик", "katana": "Катана", "grenade": "Граната", "minigun": "Миниган", "plasma": "Плазмаган"}
const BASE_OWNED := ["pistol", "rifle", "shotgun", "katana", "grenade"]
var owned := {}             # bought items and skins (saved)
var skin := {}              # item -> equipped skin id (saved)
var end_t := 0.0
var shake := 0.0             # screen shake, 0..1
var floaters: Array = []      # damage numbers {node, t, life}
const SLASH_TIME := 0.42      # s, one cut of the katana
const WINDUP := 0.35         # s before a blow when the enemy visibly draws back
const DEATH_TIME := 1.7      # s, fall, lie, crumble
var limbs: Array = []         # torn-off parts in flight and on the floor {node, v, spin, t, life, drip}
var dying: Array = []         # enemies falling over before they vanish
var web_t := 0.0               # the hero is stuck in a web: slow until it runs out
var spits: Array = []         # acid globs {x, v, dmg, life}
var loot: Array = []         # pickups {x, kind, t}
var sfx: Node


func _ready() -> void:
	tuning = _load_tuning()
	rng.seed = 1
	outline_mat = ShaderMaterial.new()
	outline_mat.shader = OUTLINE_SHADER
	_build_world()
	var script: Script = load("res://src/ui_layer.gd")
	ui = Control.new()
	ui.set_script(script)
	ui.main = self
	var fx_canvas := CanvasLayer.new()
	fx_canvas.layer = 2
	add_child(fx_canvas)
	fxl = FxLayer.new()
	fxl.main = self
	fx_canvas.add_child(fxl)
	bg_layer.add_child(fxl.ground)
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 3
	add_child(menu_layer)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	layer.add_child(ui)
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	sfx = load("res://src/sfx.gd").new()
	add_child(sfx)
	loadout = (tuning.loadout_default as Array).duplicate()
	_load_save()
	if skin.has("hero"):
		_apply_hero_skin()
	_set_mission(0)
	_start_run()
	sfx.hush()                                   # the run staged behind the title stays silent
	mode = "title"


## Wallet and best stars survive restarts (user:// is browser storage on the web build).
func _load_save() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return
	total_coins = int(cf.get_value("wallet", "coins", 0))
	total_gems = int(cf.get_value("wallet", "gems", 0))
	total_xp = int(cf.get_value("wallet", "xp", 0))
	stars_best = cf.get_value("progress", "stars", {})
	upgrades = cf.get_value("progress", "upgrades", {})
	rogue_best = int(cf.get_value("progress", "rogue_best", 0))
	owned = cf.get_value("progress", "owned", {})
	skin = cf.get_value("progress", "skin", {})
	muted = cf.get_value("settings", "muted", false)
	tutorial_done = cf.get_value("settings", "tutorial_done", false)
	music_on = cf.get_value("settings", "music", true)
	sfx.muted = muted
	sfx.music_on = music_on


func _write_save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("wallet", "coins", total_coins)
	cf.set_value("wallet", "gems", total_gems)
	cf.set_value("wallet", "xp", total_xp)
	cf.set_value("progress", "stars", stars_best)
	cf.set_value("progress", "upgrades", upgrades)
	cf.set_value("progress", "rogue_best", rogue_best)
	cf.set_value("progress", "owned", owned)
	cf.set_value("progress", "skin", skin)
	cf.set_value("settings", "muted", muted)
	cf.set_value("settings", "music", music_on)
	cf.set_value("settings", "tutorial_done", tutorial_done)
	cf.save(SAVE_PATH)


func is_owned(id: String) -> bool:
	return id == "armor" or BASE_OWNED.has(id) or owned.get(id, false)


## The art id of an item: its equipped skin, or the item itself.
func art_for(item: String) -> String:
	return skin.get(item, item)


## Armory card action: unlock a locked item or skin, equip an owned skin, otherwise upgrade.
func armory_act(id: String) -> bool:
	if tuning.skins.has(id):
		var it: String = tuning.skins[id].item
		if not is_owned(id):
			var sk: Dictionary = tuning.skins[id]
			if sk.has("gems"):
				if total_gems < int(sk.gems):
					return false
				total_gems -= int(sk.gems)
			else:
				if total_coins < int(sk.cost):
					return false
				total_coins -= int(sk.cost)
			owned[id] = true
		if skin.get(it, "") == id:
			skin.erase(it)
		else:
			skin[it] = id
		_write_save()
		if it == "hero":
			_apply_hero_skin()
		return true
	if not is_owned(id):
		var c := int(tuning[id].cost)
		if total_coins < c:
			return false
		total_coins -= c
		owned[id] = true
		_write_save()
		return true
	return buy_upgrade(id)


func upgrade_level(id: String) -> int:
	return int(upgrades.get(id, 0))


## Damage multiplier of an item from its armory level.
func dmg_mult(id: String) -> float:
	return (1.0 + float(tuning.armory.dmg_per_level) * upgrade_level(id)) * (1.0 + 0.25 * int(perks.get("dmg", 0)))


## The wave definition: authored for missions, generated for the endless mode.
func wave_def(n: int) -> Dictionary:
	if not endless():
		return cur_waves[n - 1]
	var r: Dictionary = tuning.rogue
	var d := {"walker": int(r.walker_base + r.walker_per_wave * n)}
	if n >= int(r.sieve_from):
		d["sieve"] = (n - 1) / 2
	if n >= int(r.runner_from):
		d["runner"] = n / 2
	if n >= int(r.spitter_from):
		d["spitter"] = (n - 1) / 3
	if n >= int(r.krasnukh_from):
		d["krasnukh"] = 1 + (n - int(r.krasnukh_from)) / 4
	if n >= int(r.get("hooded_from", 99)):
		d["hooded"] = (n - 1) / 3
	var own: Array = r.locals.get(bg, [])        # monsters that live only in this place
	for i in range(own.size()):
		var many := (n - int(r.locals_from) + own.size() - i) / own.size()
		if n >= int(r.locals_from) and many > 0:
			d[own[i]] = many
	if n % int(r.boss_every) == 0:
		d["boss"] = 1
	return d


## True when waves are generated without end (roguelike, survive and kill-count missions).
func endless() -> bool:
	return rogue or goal != "waves"


func is_last_wave() -> bool:
	return not endless() and wave >= cur_waves.size()


func _offer_perks() -> void:
	var ids := PERKS.keys()
	ids.shuffle()
	perk_choices = ids.slice(0, 3)
	mode = "perk"


func _take_perk(id: String) -> void:
	perks[id] = int(perks.get(id, 0)) + 1
	match id:
		"heal": hp = minf(hp_max, hp + 45.0)
		"maxhp":
			hp_max += 20.0
			hp = minf(hp_max, hp + 20.0)


func upgrade_cost(id: String) -> int:
	return int(tuning.armory.cost_base) * (upgrade_level(id) + 1)


func buy_upgrade(id: String) -> bool:
	if upgrade_level(id) >= int(tuning.armory.max_level) or total_coins < upgrade_cost(id):
		return false
	total_coins -= upgrade_cost(id)
	upgrades[id] = upgrade_level(id) + 1
	_write_save()
	return true


func mission_unlocked(i: int) -> bool:
	return i == 0 or int(stars_best.get(tuning.missions[i - 1].id, 0)) >= 1


func _set_mission(i: int) -> void:
	cur_mission = i
	var m: Dictionary = tuning.missions[i]
	cur_waves = m.get("waves", [])
	goal = m.get("goal", "waves")
	goal_target = int(m.get("target", 0))
	_build_background(m.place)


## Closes a run: stars by three conditions, coins into the saved wallet.
func _finish(win: bool) -> void:
	if rogue:
		var g := int(coins * float(tuning.rogue.coin_frac))
		total_coins += g
		var xr := _grant_xp(kills * int(tuning.xp.per_kill) + wave * int(tuning.xp.per_kill) * 3)
		total_gems += gems
		rogue_best = maxi(rogue_best, wave)
		_write_save()
		sfx.play("lose")
		result = {"win": false, "rogue": true, "wave": wave, "gain": g, "gems": gems, "xp": xr.xp, "level_up": xr.ups}
		mode = "over"
		end_t = 0.0
		return
	var st: Dictionary = tuning.stars
	var hp_ok := win and hp >= hp_max * float(st.hp_frac)
	var combo_ok := win and best_combo >= int(st.combo)
	var n := (1 if win else 0) + (1 if hp_ok else 0) + (1 if combo_ok else 0)
	var gain := coins if win else int(coins * float(tuning.death_coin_frac))
	total_coins += gain
	var xw := (int(tuning.xp.win_bonus) + n * int(tuning.xp.per_star)) if win else 0
	var xr := _grant_xp(kills * int(tuning.xp.per_kill) + xw)
	total_gems += gems
	var id: String = tuning.missions[cur_mission].id
	stars_best[id] = maxi(n, int(stars_best.get(id, 0)))
	_write_save()
	sfx.play("win" if win else "lose")
	if xr.ups > 0:
		sfx.later(1.6, "level")
	result = {"win": win, "stars": n, "gain": gain, "gems": gems, "xp": xr.xp, "level_up": xr.ups, "hp_ok": hp_ok, "combo_ok": combo_ok}
	mode = "win" if win else "over"
	end_t = 0.0


func _load_tuning() -> Dictionary:
	var f := FileAccess.open(TUNING_PATH, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text()) if f else null
	if typeof(data) != TYPE_DICTIONARY:
		push_error("tuning.json missing or invalid")
		return {}
	return data


# ---------------------------------------------------------------- world and figures
func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.next_pass = outline_mat
	return m


func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	return s


func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CANVAS      # the living picture is a canvas behind the 3D figures
	e.background_canvas_max_layer = -1
	env.environment = e
	add_child(env)
	bg_layer = CanvasLayer.new()
	bg_layer.layer = -5
	add_child(bg_layer)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = CAM_SIZE
	cam.position = Vector3(cam_half_w(), CAM_Y, 14.0)
	cam.current = true
	add_child(cam)
	hero = _make_hero()
	add_child(hero)


## The hero is a puppet cut from the character picture by tools/make_sprites.py:
## head, torso, two arms and two legs as Sprite3D parts on pivots, plus one sprite per weapon in the
## near hand. Positions and pivots come from assets/sprites/hero/parts.json (source-picture pixels).
const SPRITE_DIR := "res://assets/sprites/hero/"
var hero_parts := {}        # the front arm (it holds the gun): {node, base}
var hero_rig: SoftRig       # the rest of the body
var hero_weapons := {}      # weapon name -> Sprite3D
var swing_s := 0.0
var hero_px := 0.0
var hero_inv := 0.0
var dash_w := 0.0
var aim_w := 0.0
var kick := 0.0


## A sprite whose top-left corner sits at `top_left` (world units, relative to its parent).
func _sprite(path: String, top_left: Vector2, ps: float) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.texture = load(path)
	sp.centered = false
	sp.pixel_size = ps
	# a non-centered Sprite3D grows upward from its origin, so the origin is the bottom-left corner
	sp.position = Vector3(top_left.x, top_left.y - sp.texture.get_height() * ps, 0.0)
	sp.shaded = false
	sp.double_sided = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return sp


## Builds a puppet from <dir>/parts.json: pivots at the joints with a Sprite3D each.
## Returns {root, parts (name -> {node, base}), meta, ps_src (world units per source pixel)}.
func _build_puppet(dir: String, height: float, only: Array) -> Dictionary:
	var f := FileAccess.open(dir + "parts.json", FileAccess.READ)
	var meta: Dictionary = JSON.parse_string(f.get_as_text())
	var sc: float = meta.scale
	var bb: Array = meta.bbox
	var ps_src := height / float(bb[3] - bb[1])
	var root := Node3D.new()
	var parts := {}
	for pname in only:
		var d: Dictionary = meta.parts[pname]
		var pv: Array = d.pivot
		var pivot := Node3D.new()
		pivot.position = Vector3((pv[0] - meta.feet_x) * ps_src, (bb[3] - pv[1]) * ps_src, float(d.z) * 0.01)
		root.add_child(pivot)
		pivot.add_child(_sprite(dir + pname + ".png", Vector2((d.x - pv[0]) * ps_src, -(d.y - pv[1]) * ps_src), ps_src / sc))
		parts[pname] = {"node": pivot, "base": pivot.position}
	return {"root": root, "parts": parts, "meta": meta, "ps_src": ps_src}


## Builds the 3D place of a mission (assets/data/world.json) behind the lane.
func _build_background(place: String) -> void:
	bg = place
	if bg_pic != null:
		bg_pic.queue_free()
	bg_pic = Place3D.new()
	bg_layer.add_child(bg_pic)
	bg_layer.move_child(bg_pic, 0)
	bg_pic.setup(place)
	bg_pic.heard.connect(func(what: String) -> void: sfx.play(what))


## Lines the canvases up with the camera and picks the living picture of the current screen.
func _place_pictures() -> void:
	var vs := get_viewport().get_visible_rect().size
	bg_pic.look(cam.position.x, cam.position.y)
	fxl.follow(cam.position.x, cam.position.y, CAM_SIZE)
	var key: String = {"title": "title", "missions": "pumpkins"}.get(mode, "")
	if key != "" and not menu_pics.has(key):
		menu_pics[key] = LivingPicture.new()
		menu_layer.add_child(menu_pics[key])
		menu_pics[key].setup(key)
	for n in menu_pics:
		var pic: LivingPicture = menu_pics[n]
		pic.visible = n == key
		if n != key:
			continue
		if n == "title":                          # the painted buttons must stay under the invisible ones
			pic.scale = Vector2.ONE * (720.0 / pic.size.y)
			var side := maxf(0.0, (vs.x - 1280.0) * 0.5)
			pic.position = Vector2(side, 0.0)
			pic.set_side(side)
		else:
			pic.scale = Vector2.ONE * maxf(vs.x / pic.size.x, vs.y / pic.size.y)
			pic.position = (vs - pic.size * pic.scale) * 0.5
	bg_pic.visible = key == ""
	fxl.visible = key == ""


## Swaps the hero for the equipped colour skin (or the default look).
func _apply_hero_skin() -> void:
	var old := hero
	hero_weapons.clear()
	gun = null
	hero = _make_hero()
	add_child(hero)
	old.queue_free()


func _make_hero() -> Node3D:
	var sk: String = skin.get("hero", "")
	var dir: String = tuning.skins[sk].dir if sk != "" and tuning.skins.has(sk) else SPRITE_DIR
	var pup := _build_puppet(dir, float(tuning.hero.height), ["front_arm"])
	hero_parts = pup.parts
	hero_rig = SoftRig.new()
	hero_rig.setup("hero", float(tuning.hero.height))
	hero_rig.set_state(maxi(0, HERO_SKINS.find(dir.trim_suffix("/").get_file())))
	pup.root.add_child(hero_rig)
	var meta: Dictionary = pup.meta
	var sc: float = meta.scale
	var arm: Node3D = hero_parts.front_arm.node
	var apv: Array = meta.parts.front_arm.pivot
	gun = GunRig.new()
	pup.root.add_child(gun)
	gun.setup(hero_rig, arm)
	gun.line_y = float(hero_rig.data.h) - MUZZLE_Y / hero_rig.ps
	for wname in meta.weapons:
		if GunRig.spec().has(wname) or wname == "katana":
			continue
		var w: Dictionary = meta.weapons[wname]
		var grip: Array = w.get("grip", [w.w * 0.5, 40.0])
		var ws := _sprite(SPRITE_DIR + "w_" + wname + ".png",
			Vector2((meta.fist[0] - grip[0] - apv[0]) * pup.ps_src, -(meta.fist[1] - grip[1] - apv[1]) * pup.ps_src), pup.ps_src / sc / float(w.get("res", 1.0)))
		ws.sorting_offset = GunRig.Z_FAR - 1.0
		arm.add_child(ws)
		hero_weapons[wname] = ws
	# extra weapon art (new guns and skins) from the user's concept folder
	var wf := FileAccess.open("res://assets/sprites/weapons/weapons.json", FileAccess.READ)
	var extra: Dictionary = JSON.parse_string(wf.get_as_text())
	for wid in extra:
		if hero_weapons.has(wid) or GunRig.spec().has(wid) or wid.begins_with("katana"):
			continue
		var w2: Dictionary = extra[wid]
		var g2: Array = w2.grip
		var ws2 := _sprite("res://assets/sprites/weapons/" + wid + ".png",
			Vector2((meta.fist[0] - g2[0] - apv[0]) * pup.ps_src, -(meta.fist[1] - g2[1] - apv[1]) * pup.ps_src), pup.ps_src / sc / float(w2.res))
		ws2.sorting_offset = GunRig.Z_FAR - 1.0
		ws2.visible = false
		arm.add_child(ws2)
		hero_weapons[wid] = ws2
	_add_shadow(pup.root, float(tuning.hero.height) * 0.5)
	return pup.root


# ---------------------------------------------------------------- run control
func _start_run() -> void:
	for e in enemies:
		e.node.queue_free()
	for f in fx:
		f.node.queue_free()
	if fxl != null:
		fxl.clear()
	for f in floaters:
		f.node.queue_free()
	floaters.clear()
	for e in dying:
		e.node.queue_free()
	dying.clear()
	for l in limbs:
		l.node.queue_free()
	limbs.clear()
	spits.clear()
	web_t = 0.0
	loot.clear()
	shake = 0.0
	nades.clear()
	fx.clear()
	enemies.clear()
	bullets.clear()
	ammo.clear()
	clip.clear()
	reload_t = 0.0
	case_t = -1.0
	for g in GUNS:
		if loadout.has(g):
			ammo[g] = int(tuning[g].ammo)
			clip[g] = int(tuning[g].mag)
	sel = "pistol"
	for g in HELD:
		if loadout.has(g):
			sel = g
			break
	grenades = int(tuning.grenade.start) if loadout.has("grenade") else 0
	slash_cd = 0.0
	if ui != null:
		ui.consume("tap")
		ui.tap_sound = false
	var th: Dictionary = tuning.hero
	perks.clear()
	hp_max = float(th.hp_max) + float(tuning.armory.hp_per_level) * upgrade_level("armor")
	hp = hp_max
	hero_x = 3.0
	hero_face = 1
	inv = 0.0
	dash_t = 0.0
	dash_cd = 0.0
	fire_cd = 0.0
	wave = 0
	queue.clear()
	phase = "banner"
	sfx.play("wave")
	phase_t = 2.2
	kills = 0
	coins = 0
	gems = 0
	bark_t = 0.0
	low_hp_said = false
	combo = 0
	combo_t = 0.0
	best_combo = 0
	play_time = 0.0
	mode = "play"
	rng.seed = 1


func _wave_queue(n: int) -> Array:
	var q: Array = []
	var def: Dictionary = wave_def(n)
	for kind in def:
		for i in int(def[kind]):
			q.append(kind)
	return q


var _shadow_tex: GradientTexture2D

## A soft dark blob on the ground under a character; child of its node so it follows.
func _add_shadow(node: Node3D, width: float) -> void:
	if _shadow_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.75))
		g.set_color(1, Color(0, 0, 0, 0.0))
		_shadow_tex = GradientTexture2D.new()
		_shadow_tex.gradient = g
		_shadow_tex.fill = GradientTexture2D.FILL_RADIAL
		_shadow_tex.fill_from = Vector2(0.5, 0.5)
		_shadow_tex.fill_to = Vector2(1.0, 0.5)
		_shadow_tex.width = 64
		_shadow_tex.height = 64
	var q := MeshInstance3D.new()
	var m := QuadMesh.new()
	m.size = Vector2(width, width * 0.35)
	q.mesh = m
	q.rotation_degrees = Vector3(-90, 0, 0)
	q.position = Vector3(0, 0.03, 0.05)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _shadow_tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material_override = mat
	node.add_child(q)


## Where the camera wants to be for the hero's place.
func cam_goal() -> float:
	return clampf(hero_x, cam_half_w() - CAM_OVER, WORLD_W - cam_half_w() + CAM_OVER)


## A point past the edge of the picture, wherever the hero stands: the view is taken both as it is
## and as it will be once the camera has caught up, and the whole width of the body stays outside.
func off_screen(left: bool, height: float) -> float:
	var out := cam_half_w() + maxf(1.8, height * 0.55)
	return minf(cam.position.x, cam_goal()) - out if left else maxf(cam.position.x, cam_goal()) + out


func in_view(x: float) -> bool:
	return absf(x - cam.position.x) < cam_half_w() - 0.7


func _spawn(kind: String) -> void:
	var left := rng.randf() < 0.5
	var d: Dictionary = tuning[kind]
	var x := off_screen(left, float(d.height))
	var node: Node3D
	var tone := Color.WHITE
	var hmul := 1.0 + (float(tuning.rogue.hp_growth) * (wave - 1) if endless() else 0.0)
	var h: float = float(d.height)
	if kind == "boss":
		_bark("boss", true)
	elif kind == "walker":                       # no two of the crowd look quite the same
		h *= rng.randf_range(0.93, 1.07)
		tone = Color.from_hsv(rng.randf_range(0.0, 1.0), rng.randf_range(0.0, 0.14), rng.randf_range(0.88, 1.0))
	var rig := SoftRig.new()
	rig.setup(kind, h)
	rig.set_tint(tone)
	rig.phase = rng.randf()
	rig.clock = rng.randf() * 10.0
	node = rig
	_add_shadow(node, float(d.get("height", 2.4)) * 0.55)
	add_child(node)
	enemies.append({"node": node, "px": x, "z": -0.05 - rng.randf() * 0.3, "atk": 0.0, "moving": false, "x": x, "hp": float(d.hp) * hmul, "hpmax": float(d.hp) * hmul, "cd": 1.0 + rng.randf(),
		"face": 1, "flash": 0.0, "tone": tone, "lit": 0.0, "slam": 0.0, "tele": null, "phase2": false, "kind": kind, "seed": rng.randf() * 10.0})


# ---------------------------------------------------------------- input helpers
func axis() -> float:
	var a := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		a -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		a += 1.0
	if ui.held("left"):
		a -= 1.0
	if ui.held("right"):
		a += 1.0
	return clampf(a, -1.0, 1.0)


func fire_held() -> bool:
	return Input.is_physical_key_pressed(KEY_J) or Input.is_physical_key_pressed(KEY_SPACE) or ui.held("fire")


func dash_pressed() -> bool:
	return Input.is_physical_key_pressed(KEY_K) or ui.consume("dash")


# ---------------------------------------------------------------- the loop (fixed 60 Hz)
func _physics_process(dt: float) -> void:
	if ui.tap_sound:
		ui.tap_sound = false
		if mode != "play":
			sfx.play("click")
	_sound_scene()
	if mode == "pause":
		_pause_update()
		return
	if mode == "howto":
		if ui.consume("ok"):
			tutorial_done = true
			_write_save()
			_start_run()
		return
	if mode in ["title", "missions", "loadout", "armory", "perk"]:
		_menu_update()
		_sync_nodes(dt)
		return
	if mode != "play":
		_fx_update(dt)
		end_t += dt
		if end_t > 0.5:
			if ui.consume("retry") or Input.is_physical_key_pressed(KEY_ENTER):
				_start_run()
			elif ui.consume("menu"):
				mode = "title" if rogue else "missions"
		_sync_nodes(dt)
		return
	if ui.consume("pause"):
		mode = "pause"
		return
	play_time += dt
	_hero_update(dt)
	_wave_update(dt)
	if mode != "play":                           # the last wave ended here: nothing else may pay out twice
		_sync_nodes(dt)
		return
	_bullets_update(dt)
	_nades_update(dt)
	_fx_update(dt)
	_enemies_update(dt)
	_voices(dt)
	_spits_update(dt)
	_loot_update(dt)
	bark_t = maxf(0.0, bark_t - dt)
	if not low_hp_said and hp < hp_max * float(tuning.barks.low_hp_frac):
		low_hp_said = true
		_bark("low_hp", true)
	if combo > 0:
		combo_t -= dt
		if combo_t <= 0.0:
			combo = 0
	if not rogue and ((goal == "survive" and play_time >= goal_target) or (goal == "kills" and kills >= goal_target)):
		_win()
		return
	if hp <= 0.0:
		_finish(false)
	_sync_nodes(dt)


func _nearest_enemy() -> Dictionary:
	var best := {}
	var bd := 1e9
	for e in enemies:
		var d := absf(e.x - hero_x)
		if d < 12.0 and d < bd:
			bd = d
			best = e
	return best


func _hero_update(dt: float) -> void:
	var th: Dictionary = tuning.hero
	inv = maxf(0.0, inv - dt)
	dash_cd = maxf(0.0, dash_cd - dt)
	dash_t = maxf(0.0, dash_t - dt)
	fire_cd = maxf(0.0, fire_cd - dt)
	var a := axis()
	moving = absf(a) > 0.1
	if dash_pressed() and dash_cd <= 0.0 and dash_t <= 0.0:
		dash_t = th.dash_time
		web_t = 0.0                              # a dash tears the web
		dash_cd = th.dash_cd
		sfx.play("dash")
		for i in range(5):
			fxl.dust(hero_x, float(hero_face), 1.3)
	if dash_t > 0.0:
		hero_x += float(hero_face) * th.dash_speed * dt
		fxl.rush(hero_x, float(hero_face))
		fxl.rush(hero_x, float(hero_face))
	else:
		web_t = maxf(0.0, web_t - dt)
		hero_x += a * (float(tuning.web_slow) if web_t > 0.0 else 1.0) * th.speed * (1.0 + 0.12 * int(perks.get("speed", 0))) * dt
	hero_x = clampf(hero_x, 0.8, WORLD_W - 0.8)
	if moving:
		walk_t += dt
		dust_t -= dt
		if dust_t <= 0.0:
			dust_t = 0.2
			fxl.dust(hero_x - hero_face * 0.2, float(hero_face), 0.8)
		hero_face = 1 if a > 0.0 else -1
	var target := _nearest_enemy()
	if fire_held() and not target.is_empty() and sel != "katana":
		hero_face = 1 if target.x >= hero_x else -1
	slash_cd = maxf(0.0, slash_cd - dt)
	for i in range(3):
		if ui.consume("slot%d" % i):
			use_slot(i)
	_reload_update(dt)
	if fire_held() and dash_t <= 0.0:
		if sel == "katana":
			if slash_cd <= 0.0:
				_slash()
		elif fire_cd <= 0.0 and reload_t <= 0.0 and int(clip.get(sel, 0)) > 0 and not target.is_empty():
			_shoot(sel)
		elif fire_cd <= 0.0 and ammo.get(sel, -1) == 0:
			fire_cd = 0.35
			sfx.play("dry")


func _shoot(id: String) -> void:
	var p: Dictionary = tuning[id]
	fire_cd = p.rate
	idle_t = 0.0
	kick = 1.0
	clip[id] = int(clip[id]) - 1
	if ammo[id] > 0:
		ammo[id] -= 1
	sfx.play({"pistol": "shot"}.get(id, id))
	_dress_gun()
	aim_w = 1.0
	gun.level_now()
	gun.solve()                                  # the barrel is level before the first round leaves it
	gun.fired()
	var mz := Vector2(hero_x + hero_face * gun.muzzle.x, gun.muzzle.y)
	fxl.flash(mz.x, mz.y, float(hero_face), id)
	bg_pic.flare(mz.x, mz.y, Color(0.95, 0.35, 1.0) if id == "plasma" else Color(1.0, 0.75, 0.35), 8.5, 3.4 if id == "shotgun" else 1.9)
	if id == "shotgun":
		shake = maxf(shake, 0.3)
		bg_pic.startle()
		case_t = 0.2
	else:
		if id == "minigun":
			shake = maxf(shake, 0.14)
		fxl.brass(hero_x + hero_face * gun.eject.x, gun.eject.y, float(hero_face), gun.g.case)
	var n := int(p.get("pellets", 1))
	for i in range(n):
		var v := float(p.bullet_speed) * (1.0 + (rng.randf() - 0.5) * 0.25 if n > 1 else 1.0)
		# the round is counted from the hero's chest, so a zombie inside the barrel's length is hit too
		bullets.append({"x": hero_x + hero_face * 0.2, "x0": mz.x, "y": mz.y + ((rng.randf() - 0.5) * 0.5 if n > 1 else 0.0),
			"v": hero_face * v, "life": (float(p.range) + 0.7) / float(p.bullet_speed), "age": 0.0, "gun": id, "dmg": float(p.dmg) * dmg_mult(id),
			"pierce": int(p.get("pierce", 1)), "hit": []})


## Rounds the magazine of `id` could take now.
func missing_rounds(id: String) -> int:
	if not clip.has(id):
		return 0
	var full: int = int(tuning[id].mag)
	if int(ammo[id]) >= 0:
		full = mini(full, int(ammo[id]))
	return maxi(0, full - int(clip[id]))


## Starts swapping the magazine; loose shells take time by their number. False when there is nothing to load.
func start_reload() -> bool:
	var n := missing_rounds(sel)
	if reload_t > 0.0 or n <= 0:
		return false
	reload_d = float(tuning[sel].reload)
	_dress_gun()
	gun.shells = 1
	if gun.g.reload == "shells":
		gun.shells = clampi(n, 1, 6) if int(tuning[sel].mag) <= 8 else 3
		reload_d *= 0.4 + 0.6 * float(gun.shells) / 6.0 if int(tuning[sel].mag) <= 8 else 1.0
	reload_t = reload_d
	return true


## An empty magazine is changed at once, a half-empty one when nobody is around to shoot at.
func _reload_update(dt: float) -> void:
	idle_t += dt
	if case_t > 0.0:
		case_t -= dt
		if case_t <= 0.0 and gun.id != "":
			fxl.brass(hero_x + hero_face * gun.eject.x, gun.eject.y, float(hero_face), gun.g.case)
	if not sel in GUNS or not clip.has(sel):
		return
	if reload_t > 0.0:
		reload_t -= dt
		if reload_t <= 0.0:
			clip[sel] = int(clip[sel]) + missing_rounds(sel)
	elif int(clip[sel]) <= 0:
		start_reload()
	elif idle_t > 1.2 and enemies.is_empty() and missing_rounds(sel) > 0:
		start_reload()


## Puts the selected gun (with its skin) into the hero's hands.
func _dress_gun() -> void:
	gun.hold(art_for(sel) if sel in GUNS else "")
	if sel == "katana":
		gun.hold_blade(art_for(sel))
	elif gun.id == "":
		gun.hold_blade("")


## Sounds and falling parts of a reload, reported by the gun rig.
func _gun_events() -> void:
	for ev in gun.events:
		match ev:
			"out":
				sfx.play("pistol_out" if sel == "pistol" else "mag_out")
				var m: Array = gun.magazine()
				fxl.drop_mag(m[0], hero_x + hero_face * m[1].x, m[1].y, float(hero_face), m[2])
			"in":
				sfx.play("pistol_in" if sel == "pistol" else "mag_in")
				fxl.hit(hero_x + hero_face * gun.well.x, gun.well.y, float(hero_face), Color(1.0, 0.8, 0.4))
			"shell":
				sfx.play("shell")
			"rack":
				sfx.play("pump" if sel == "shotgun" else "rack")
	gun.events.clear()


## Slot i of the bottom row: a gun is selected, the katana swings, the grenade is thrown.
func use_slot(i: int) -> void:
	if mode != "play" or i >= loadout.size():
		return
	var item: String = loadout[i]
	if item in HELD:
		if sel == item:                          # a second tap on the gun in hand: reload it
			start_reload()
		else:
			reload_t = 0.0
			case_t = -1.0
			sfx.play({"shotgun": "pump", "katana": "slash", "minigun": "spin"}.get(item, "rack"))
		sel = item
	elif item == "grenade" and grenades > 0:
		grenades -= 1
		sfx.play("nade_throw")
		nades.append({"x": hero_x + hero_face * 0.6, "y": 1.4, "vx": hero_face * float(tuning.grenade.throw_speed),
			"vy": 4.5, "t": float(tuning.grenade.fuse)})


func _slash() -> void:
	var k: Dictionary = tuning.katana
	slash_cd = k.rate
	slash_fx = SLASH_TIME
	gun.blade_up = not gun.blade_up              # cuts go down and up in turn
	sfx.play("slash")
	var target := _nearest_enemy()
	if not target.is_empty() and absf(target.x - hero_x) < k.range + 1.0:
		hero_face = 1 if target.x >= hero_x else -1
	shake = maxf(shake, 0.25)
	for e in enemies:
		var dx: float = (e.x - hero_x) * hero_face
		if e.hp > 0.0 and dx > -float(k.behind) and dx < k.range:
			_damage(e, float(k.dmg) * dmg_mult("katana"), "katana")
			fxl.hit(e.x, MUZZLE_Y + 0.2, -float(hero_face), Color(1.0, 0.85, 0.85))
	var m := MeshInstance3D.new()
	m.mesh = _slash_arc(2.55, gun.blade_up)
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(1.0, 0.95, 0.96)
	mm.vertex_color_use_as_albedo = true
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material_override = mm
	m.position = Vector3(hero_x + hero_face * 0.3, 1.0, 0.3)
	m.scale.x = float(hero_face)
	m.sorting_offset = 25.0
	add_child(m)
	fx.append({"node": m, "t": -0.1, "life": 0.2, "arc": true})
	m.visible = false


var _arcs := {}

## The blade's trail: a crescent from behind the head to the floor, or the way back; thin and clear at its tail.
func _slash_arc(radius: float, up: bool) -> ArrayMesh:
	if _arcs.has(up):
		return _arcs[up]
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var n := 32
	for i in range(n + 1):
		var u := float(i) / n
		var dir := Vector2.from_angle(lerpf(2.3, -0.34, 1.0 - u if up else u))
		var wide := sin(pow(u, 2.2) * PI) * 0.2 * radius
		v.append(Vector3(dir.x * radius, dir.y * radius, 0.0))
		v.append(Vector3(dir.x * (radius - wide), dir.y * (radius - wide), 0.0))
		c.append(Color(1, 1, 1, minf(1.0, u * 1.5)))
		c.append(Color(1.0, 0.16, 0.24, u * 0.55))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	_arcs[up] = ArrayMesh.new()
	_arcs[up].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arr)
	return _arcs[up]


func _nades_update(dt: float) -> void:
	var keep: Array = []
	for g in nades:
		g.t -= dt
		g.vy -= 14.0 * dt
		g.x += g.vx * dt
		g.y = maxf(0.2, g.y + g.vy * dt)
		if g.y <= 0.2:
			g.vx *= 0.9
			g.vy = 0.0
		if g.t <= 0.0:
			_explode(g.x)
		else:
			keep.append(g)
	nades = keep


func _explode(x: float) -> void:
	sfx.play("boom")
	shake = 1.0
	var gd: Dictionary = tuning.grenade
	for e in enemies:
		if e.hp > 0.0 and absf(e.x - x) < gd.radius:
			_damage(e, float(gd.dmg) * dmg_mult("grenade"), "grenade")
	fxl.boom(x, float(gd.radius))
	bg_pic.flare(x, 1.0, Color(1.0, 0.6, 0.2), 14.0, 6.0, 4.0)
	bg_pic.startle()


func _blood(x: float, y: float, n: int) -> void:
	fxl.blood(x, y, n, signf(x - hero_x))


## A number or word that floats up from a hit and fades.
func _floater(x: float, y: float, text: String, col: Color) -> Dictionary:
	if floaters.size() > 24:
		return {}
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = 0.0095
	l.outline_size = 14
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = Vector3(x + rng.randf_range(-0.3, 0.3), y, 1.0)
	add_child(l)
	var f := {"node": l, "t": 0.0, "life": 0.7}
	floaters.append(f)
	return f


func _fx_update(dt: float) -> void:
	var fk: Array = []
	for f in floaters:
		f.t += dt
		if f.t >= f.life:
			f.node.queue_free()
		else:
			f.node.position.y += 2.6 * dt * (1.0 - f.t / f.life)
			f.node.scale = Vector3.ONE * (1.0 + 0.7 * maxf(0.0, 1.0 - f.t / 0.14))
			(f.node as Label3D).modulate.a = 1.0 - pow(f.t / f.life, 3.0)
			fk.append(f)
	floaters = fk
	var dk: Array = []
	for e in dying:
		e.t += dt
		var k: float = e.t / DEATH_TIME
		if k >= 1.0:
			e.node.queue_free()
		else:
			e.node.animate_death(dt, k)
			e.node.position.x += e.dir * 1.6 * dt * maxf(0.0, 1.0 - k * 2.0)
			dk.append(e)
	dying = dk
	_limbs_update(dt)
	var keep: Array = []
	for f in fx:
		f.t += dt
		if f.t >= f.life:
			f.node.queue_free()
		else:
			keep.append(f)
	fx = keep


## Pause: resume, leave the run (no reward), toggle sound. Also entered when the window loses focus.
## The sound button goes round: everything, no music, silence.
func cycle_sound() -> void:
	if muted:
		muted = false
		music_on = true
	elif music_on:
		music_on = false
	else:
		muted = true
	sfx.muted = muted
	sfx.music_on = music_on
	_write_save()


func sound_label() -> String:
	return "Звук: выкл" if muted else ("Звук: вкл" if music_on else "Звук: без музыки")


## Music and the sounds of the place for the current screen.
func _sound_scene() -> void:
	if not mode in ["play", "pause", "perk", "win", "over"]:
		sfx.scene({"mus_menu": 0.0})
		return
	var place: String = Place3D.places()[bg].sound
	var want := {place: 0.0}
	if mode == "play" or mode == "pause":
		var boss := enemies.any(func(e: Dictionary) -> bool: return e.kind == "boss")
		want["mus_boss" if boss else "mus_fight"] = 0.0 if mode == "play" else -12.0
	sfx.scene(want)


## The dead are never quiet: every few seconds one of them growls, big ones deeper.
func _voices(dt: float) -> void:
	voice_t -= dt
	if voice_t > 0.0 or enemies.is_empty():
		return
	voice_t = rng.randf_range(1.6, 3.8)
	var e: Dictionary = enemies[rng.randi() % enemies.size()]
	var big: bool = e.kind in ["boss", "krasnukh", "hooded"]
	sfx.play("big" if big else "growl", 1.25 if e.kind == "runner" else 1.0, -clampf(absf(e.x - hero_x) - 3.0, 0.0, 8.0))


func _pause_update() -> void:
	if ui.consume("resume"):
		mode = "play"
	elif ui.consume("quit"):
		mode = "title" if rogue else "missions"
	elif ui.consume("mute"):
		cycle_sound()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and mode == "play":
		mode = "pause"


func _menu_update() -> void:
	if mode == "perk":
		for i in range(perk_choices.size()):
			if ui.consume("perk_%d" % i):
				_take_perk(perk_choices[i])
				sfx.play("level")
				mode = "play"
		return
	if mode == "title":
		if ui.consume("rogue"):
			rogue = true
			_set_mission(rng.randi() % tuning.missions.size())
			mode = "loadout"
		if ui.consume("play"):
			rogue = false
			mode = "missions"
		if ui.consume("armory"):
			mode = "armory"
		if ui.consume("mute"):
			cycle_sound()
		return
	if mode == "armory":
		if ui.consume("back"):
			mode = "title"
		if ui.consume("tab0"):
			armory_tab = 0
		if ui.consume("tab1"):
			armory_tab = 1
		for id in ARMORY_TABS[armory_tab]:
			if ui.consume("up_" + id):
				sfx.play("buy" if armory_act(id) else "deny")
		return
	if mode == "missions":
		if ui.consume("back"):
			mode = "title"
		var pages: int = (tuning.missions.size() + MISSIONS_PER_PAGE - 1) / MISSIONS_PER_PAGE
		if ui.consume("mprev"):
			mission_page = (mission_page + pages - 1) % pages
		if ui.consume("mnext"):
			mission_page = (mission_page + 1) % pages
		for i in range(tuning.missions.size()):
			if ui.consume("mission_%d" % i) and mission_unlocked(i):
				if mission_sel == i:                 # a second tap on the chosen card starts it
					_set_mission(i)
					mode = "loadout"
				mission_sel = i
		if ui.consume("mstart") and mission_unlocked(mission_sel):
			_set_mission(mission_sel)
			mode = "loadout"
		return
	if ui.consume("back"):
		mode = "title" if rogue else "missions"
		return
	for id in ITEM_NAMES:
		if ui.consume("pick_" + id):
			if loadout.has(id):
				loadout.erase(id)
			elif loadout.size() < int(tuning.loadout_max) and is_owned(id):
				loadout.append(id)
	if ui.consume("go") and not loadout.is_empty():
		if tutorial_done:
			_start_run()
		else:
			mode = "howto"


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1: use_slot(0)
			KEY_2: use_slot(1)
			KEY_3: use_slot(2)
			KEY_ESCAPE, KEY_P:
				if mode == "play":
					mode = "pause"
				elif mode == "pause":
					mode = "play"
			KEY_H:
				use_slot(loadout.find("katana"))
			KEY_L:
				use_slot(loadout.find("grenade"))
			KEY_ENTER:
				match mode:
					"title": ui._edges["play"] = true
					"loadout": ui._edges["go"] = true


func _wave_update(dt: float) -> void:
	match phase:
		"banner":
			phase_t -= dt
			if phase_t <= 0.0:
				wave += 1
				if not endless() and wave > cur_waves.size():
					_win()
					return
				queue = _wave_queue(wave)
				phase = "fight"
				spawn_t = 0.3
		"fight":
			spawn_t -= dt
			if not queue.is_empty() and spawn_t <= 0.0 and enemies.size() < int(tuning.max_alive):
				_spawn(queue.pop_back())
				spawn_t = tuning.spawn_interval
			if queue.is_empty() and enemies.is_empty():
				if is_last_wave():
					_win()
					return
				phase = "gap"
				phase_t = 2.4
				if rogue:
					phase_t = float(tuning.rogue.gap)
					_offer_perks()
		"gap":
			phase_t -= dt
			if phase_t <= 0.0:
				phase = "banner"
				phase_t = 2.2
				sfx.play("wave")


func _win() -> void:
	_finish(true)


func _bullets_update(dt: float) -> void:
	for b in bullets:
		b.x += b.v * dt
		b.life -= dt
		b.age += dt
		for e in enemies:
			if e.hp > 0.0 and not b.hit.has(e) and absf(b.x - e.x) < float(tuning[e.kind].get("hit", 0.6)):
				_damage(e, b.dmg, "shotgun" if b.gun == "shotgun" else "bullet")
				b.hit.append(e)
				b.pierce -= 1
				fxl.hit(e.x - signf(b.v) * 0.3, b.y, signf(b.v), Color(1.0, 0.8, 0.4) if b.gun != "plasma" else Color(0.95, 0.4, 1.0))
				if b.pierce <= 0:
					b.life = 0.0
					break
	var keep: Array = []
	for b in bullets:
		if b.life > 0.0:
			keep.append(b)
	bullets = keep


## `how` is what hit: bullet, shotgun, katana or grenade (tuning.gore decides what comes off).
func _damage(e: Dictionary, d: float, how := "bullet") -> void:
	var was: float = e.hp / e.hpmax
	e.hp -= d
	_dismember(e, was, how)
	e.flash = 0.08
	var push := 0.04 if e.kind in ["boss", "krasnukh"] else 0.15      # the giants hardly budge
	e.x = clampf(e.x + float(sign(e.x - hero_x)) * push, minf(e.x, -1.5), maxf(e.x, WORLD_W + 1.5))
	_blood(e.x, 1.2 if e.kind != "boss" else 2.2, 5 if e.hp > 0.0 else 14)
	# quick hits add up in one number instead of piling up
	var num: Dictionary = e.get("num", {})
	var hot := Color(1.0, 0.9, 0.3) if e.hp > 0.0 else Color(1.0, 0.4, 0.3)
	if not num.is_empty() and num.t < 0.22 and is_instance_valid(num.node):
		num.sum += d
		num.t = 0.0
		num.node.text = str(int(round(num.sum)))
		num.node.modulate = hot
	else:
		num = _floater(e.x, 2.2 if e.kind != "boss" else 4.2, str(int(round(d))), hot)
		num.sum = d
		e.num = num
	if e.kind == "boss" and not e.phase2 and e.hp > 0.0 and e.hp < e.hpmax * 0.5:
		e.phase2 = true                          # the progenitor enrages and calls its brood
		e.tone = Color(1.0, 0.3, 0.3)
		e.node.set_tint(e.tone)
		shake = 1.0
		sfx.play("roar", 1.1)
		for k in range(3):
			_spawn("walker" if k < 2 else "runner")
		_floater(e.x, 5.0, "ЯРОСТЬ!", Color(1.0, 0.3, 0.5))
	sfx.play("hit" if e.hp > 0.0 else "gore")
	if e.hp <= 0.0:
		if e.kind == "boss":
			sfx.play("roar", 0.75)
		else:
			sfx.play("zdie", {"runner": 1.2, "krasnukh": 0.72, "hooded": 0.78}.get(e.kind, 1.0))
		sfx.later(0.5, "fall", 0.8 if e.kind in ["boss", "krasnukh", "hooded"] else 1.0)
		shake = maxf(shake, 0.35 if e.kind != "boss" else 1.0)
		kills += 1
		combo += 1
		combo_t = float(tuning.combo_window) + int(perks.get("combo", 0))
		best_combo = maxi(best_combo, combo)
		if combo == int(tuning.barks.combo_at):
			_bark("combo")
		_drop_loot(e)
		_drop_gems(e)
		if tuning[e.kind].has("hatch"):
			_hatch(e)
		fxl.gore(e.x, 5 if e.kind == "boss" or e.kind == "krasnukh" else 2)
		var pay := int(round(int(tuning.coin_value) * (1 + mini(combo / 5, int(tuning.get("combo_cap", 4)) - 1)) * int(tuning[e.kind].get("coin_mult", 1)) * (1.0 + 0.5 * int(perks.get("coins", 0)))))
		coins += pay
		fxl.reward("coin", e.x, clampi(pay / 2, 1, 8))


## Limbs come off as the hits add up; the last blow takes several at once.
func _dismember(e: Dictionary, was: float, how: String) -> void:
	var gr: Dictionary = tuning.gore
	var rig: SoftRig = e.node
	var dir := signf(e.x - hero_x) if e.x != hero_x else 1.0
	if e.hp <= 0.0:
		var parts := ["head", "arm_f", "arm_b", "leg_f", "leg_b"].filter(rig.has_limb)
		var n: int = int(gr.death_parts.get(how, 2))
		if how == "katana" and rig.has_limb("head"):      # a clean cut
			_tear(e, "head", dir, 1.0)
			parts.erase("head")
			n -= 1
		while n > 0 and not parts.is_empty():
			var part: String = parts[rng.randi() % parts.size()]
			parts.erase(part)
			_tear(e, part, dir, 1.35 if how in ["grenade", "shotgun"] else 1.0)
			n -= 1
		return
	var now: float = e.hp / e.hpmax
	for at in gr.limb_at:
		if was > float(at) and now <= float(at):
			var free := ["arm_b", "arm_f"].filter(rig.has_limb)
			if not gr.keep_legs.has(e.kind) and rig.lame == 0.0 and rng.randf() < float(gr.leg_chance):
				free = ["leg_f", "leg_b"]
			if not free.is_empty():
				_tear(e, free[rng.randi() % free.size()], dir, 0.8)


func _tear(e: Dictionary, part: String, dir: float, force: float) -> void:
	var rig: SoftRig = e.node
	var limb := rig.tear(part)
	if limb == null:
		return
	if limbs.size() >= 22:
		limbs.pop_front().node.queue_free()
	var at: Vector3 = limb.get_meta("at")
	var pos := Vector3(e.x + at.x * rig.scale.x, at.y, float(e.z) + 0.1)
	var big: float = 1.25 if e.kind == "boss" or e.kind == "krasnukh" else 1.0
	for c in limb.get_children():
		c.scale.x *= rig.scale.x
	limb.position = pos
	add_child(limb)
	limbs.append({"node": limb, "v": Vector2(dir * rng.randf_range(1.6, 5.2) * force, rng.randf_range(3.6, 6.8) * force / sqrt(big)), "spin": -dir * rng.randf_range(5.0, 13.0) / big,
		"t": 0.0, "life": float(tuning.gore.limb_life), "drip": 0.0, "low": float(limb.get_meta("size")), "head": part == "head"})
	fxl.blood(pos.x, pos.y, 7, dir)
	sfx.play("gore", 1.15)


## Torn-off parts: thrown, bouncing, dripping, then lying flat until they crumble.
func _limbs_update(dt: float) -> void:
	var keep: Array = []
	for l in limbs:
		l.t += dt
		if l.t >= l.life:
			l.node.queue_free()
			continue
		keep.append(l)
		var n: Node3D = l.node
		var left: float = l.life - l.t
		if left < 0.5:
			(n.get_meta("mat") as ShaderMaterial).set_shader_parameter("gone", 1.0 - left * 2.0)
			n.get_child(1).modulate.a = left * 2.0
		if l.v == Vector2.ZERO:
			if not l.head:                               # arms and legs come to rest lying down
				n.rotation.z = lerp_angle(n.rotation.z, roundf((n.rotation.z - PI / 2) / PI) * PI + PI / 2, minf(1.0, dt * 12.0))
			continue
		l.v.y -= 15.0 * dt
		n.position += Vector3(l.v.x, l.v.y, 0.0) * dt
		n.rotation.z += l.spin * dt
		l.drip -= dt
		if l.drip <= 0.0:
			l.drip = 0.07
			fxl.drop(n.position.x, n.position.y)
		if n.position.y < l.low and l.v.y < 0.0:
			n.position.y = l.low
			if l.v.y < -2.0:
				l.v = Vector2(l.v.x * 0.55, -l.v.y * 0.34)
				l.spin *= 0.5
				fxl.drop(n.position.x, 0.1)
			else:
				l.v = Vector2.ZERO
	limbs = keep


func _slam(e: Dictionary, d: Dictionary) -> void:
	e.tele = null
	fxl.slam(e.x, float(d.slam_radius))
	bg_pic.startle()
	sfx.play("slam")
	shake = 1.0
	e.atk = 0.4
	_blood(e.x, 0.2, 10)
	if absf(hero_x - e.x) < float(d.slam_radius):
		_hurt(float(d.dmg))


## Damage to the hero (ignored while invulnerable or dashing).
func _hurt(dmg: float) -> void:
	if inv > 0.0 or dash_t > 0.0:
		return
	hp -= dmg
	inv = tuning.hero.hurt_inv
	sfx.play("hurt")
	shake = maxf(shake, 0.6)
	_blood(hero_x, 1.1, 8)


## What was shut in the coffin climbs out when it breaks.
func _hatch(e: Dictionary) -> void:
	_spawn(tuning[e.kind].hatch)
	var out: Dictionary = enemies.back()
	out.x = e.x
	out.px = out.x
	out.node.position = Vector3(out.x, 0.0, out.z)
	_floater(e.x, 3.4, "СЮРПРИЗ!", Color(0.8, 0.55, 1.0))


## A glob of acid the Плевун spits toward the hero, or the web of the Бабка.
func _spit(e: Dictionary, speed: float, dmg: float) -> void:
	sfx.play("spit")
	spits.append({"x": e.x, "v": float(sign(hero_x - e.x)) * speed, "dmg": dmg, "life": 3.0, "web": float(tuning[e.kind].get("web", 0.0))})


func _spits_update(dt: float) -> void:
	var keep: Array = []
	for sp in spits:
		sp.x += sp.v * dt
		sp.life -= dt
		if absf(sp.x - hero_x) < 0.45 and inv <= 0.0 and dash_t <= 0.0:
			_hurt(sp.dmg)
			fxl.hit(hero_x, 1.5, signf(sp.v), Color(0.45, 0.85, 1.0) if sp.web == 0.0 else Color(0.95, 0.95, 1.0))
			if sp.web > 0.0:
				web_t = sp.web
				_floater(hero_x, 3.2, "ПАУТИНА!", Color(0.95, 0.95, 1.0))
			sp.life = 0.0
		if sp.life > 0.0:
			keep.append(sp)
	spits = keep


func _enemies_update(dt: float) -> void:
	for e in enemies:
		var d: Dictionary = tuning[e.kind]
		var rig: SoftRig = e.node
		var pace: float = float(d.speed) * (float(tuning.gore.lame_speed) if rig.lame > 0.0 else 1.0)
		var arms := 1.0 - float(tuning.gore.arm_loss) * (int(rig.lost.has("arm_f")) + int(rig.lost.has("arm_b")))
		e.flash = maxf(0.0, e.flash - dt)
		e.cd = maxf(0.0, e.cd - dt)
		var dx: float = hero_x - e.x
		e.face = 1 if dx >= 0.0 else -1
		var rng_d: float = float(d.get("range", 0.0))
		if rng_d > 0.0:                          # ranged: come into range, back off when crowded, spit
			var seen := in_view(e.x)             # it neither shoots from outside the picture nor hides there
			var back := in_view(e.x - float(sign(dx)) * 0.3)
			e.moving = not seen or absf(dx) > rng_d * 0.85 or (absf(dx) < rng_d * 0.4 and back)
			if not seen or absf(dx) > rng_d * 0.85:
				e.x += float(sign(dx)) * pace * dt
			elif absf(dx) < rng_d * 0.4 and back:
				e.x -= float(sign(dx)) * pace * dt
			if seen and absf(dx) < rng_d and e.cd <= 0.0:
				e.cd = d.attack_cd
				e.atk = 0.4
				_spit(e, float(d.spit_speed), float(d.dmg))
			continue
		if d.has("slam_radius"):                 # Краснух: stops, rises, and slams the ground in an area
			if e.slam > 0.0:
				e.moving = false
				e.slam -= dt
				if e.slam <= 0.0:
					_slam(e, d)
				continue
			e.moving = absf(dx) > d.reach * 0.8
			if e.moving:
				e.x += float(sign(dx)) * pace * dt
			elif e.cd <= 0.0:
				e.slam = float(d.windup)
				e.cd = d.attack_cd
				e.tele = {"x": e.x, "r": float(d.slam_radius)}      # drawn on the floor by the effects layer
			continue
		e.moving = absf(dx) > d.reach * 0.8
		if e.moving:
			e.x += float(sign(dx)) * pace * dt
		if absf(dx) < d.reach and e.cd <= 0.0:
			e.cd = d.attack_cd
			e.atk = 0.4
			_hurt(float(d.dmg) * arms)
	for i in range(enemies.size()):
		for j in range(i + 1, enemies.size()):
			var gap: float = enemies[j].x - enemies[i].x
			if absf(gap) < 0.5:
				var push := (0.5 - absf(gap)) * 0.5 * (1.0 if gap >= 0.0 else -1.0)
				enemies[i].x -= push
				enemies[j].x += push
	var alive: Array = []
	for e in enemies:
		if e.hp > 0.0:
			alive.append(e)
		else:
			e.t = 0.0
			e.dir = float(sign(e.x - hero_x)) if e.x != hero_x else 1.0
			dying.append(e)
	enemies = alive


## Feeds the game state of one enemy to its skeleton: gait by real distance, wind-up, blow, flinch.
func _animate_enemy(e: Dictionary, dt: float) -> void:
	var d: Dictionary = tuning[e.kind]
	var rig: SoftRig = e.node
	rig.scale.x = -float(e.face)
	if e.atk > 0.0:                              # set to 0.4 at the moment of the blow
		if e.atk == 0.4:
			rig.strike = 0.0
		e.atk = maxf(0.0, e.atk - dt)
	var wind := 0.0
	if d.has("slam_radius"):
		wind = smoothstep(0.0, 0.7, 1.0 - e.slam / float(d.windup)) if e.slam > 0.0 else 0.0
	else:
		var near: bool = absf(hero_x - e.x) < maxf(float(d.reach) * 1.15, float(d.get("range", 0.0)))
		wind = smoothstep(0.0, 1.0, 1.0 - e.cd / WINDUP) if near and e.cd < WINDUP else 0.0
	if e.flash > e.lit:
		rig.hurt = 1.0
	e.lit = e.flash
	rig.set_flash(clampf(e.flash / 0.08, 0.0, 1.0) * 0.42)
	var fwd: float = (e.x - e.px) * float(e.face) if e.moving else 0.0
	e.px = e.x
	rig.animate(dt, e.moving, fwd, wind)


func _animate_hero(dt: float) -> void:
	var k := minf(1.0, dt * 22.0)
	var rig := hero_rig
	var cfg: Dictionary = rig.cfg
	var fwd := absf(hero_x - hero_px)
	hero_px = hero_x
	if int(rig.phase * 2.0) != step_n:
		step_n = int(rig.phase * 2.0)
		if mode == "play" and moving and dash_t <= 0.0:
			sfx.play("step")
	swing_s = sin(rig.phase * TAU) * float(cfg.arm_swing) * rig.walk_w
	_dress_gun()
	var armed := gun.id != ""
	var aiming := mode == "play" and armed and (fire_held() or idle_t < 0.35)
	kick = maxf(0.0, kick - dt * 9.0)
	var target := 0.6 + swing_s * 0.1
	target -= kick * 0.2
	slash_fx = maxf(0.0, slash_fx - dt)
	gun.cut = 1.0 - slash_fx / SLASH_TIME
	var arm: Node3D = hero_parts.front_arm.node
	if not armed and gun.blade == "":
		arm.rotation.z = lerp_angle(arm.rotation.z, target, k)
		arm.scale.y = 1.0
	for wname in hero_weapons:
		hero_weapons[wname].visible = wname == art_for(sel)
	# the body follows the action: lean into a dash, brace when aiming, twist through a slash
	dash_w = move_toward(dash_w, 1.0 if dash_t > 0.0 else 0.0, dt * 9.0)
	aim_w = move_toward(aim_w, 1.0 if aiming else 0.0, dt * 8.0)
	var sl := 1.0 - slash_fx / SLASH_TIME if slash_fx > 0.0 else 1.0
	var swing_in := sin(minf(sl / 0.12, 1.0) * PI * 0.5) * (1.0 - smoothstep(0.12, 0.3, sl))
	var swing_out := smoothstep(0.12, 0.35, sl) * (1.0 - smoothstep(0.55, 1.0, sl))
	if inv > hero_inv:
		rig.hurt = 1.0
	hero_inv = inv
	rig.extra = [[cfg.dash, dash_w], [cfg.aim, aim_w], [cfg.slash_wind, swing_in], [cfg.slash_hit, swing_out],
		[{"x": -5.0, "chest": -0.05, "head": -0.03}, kick]]
	gun.aim = aim_w
	gun.swing = swing_s
	gun.reload = 1.0 - reload_t / reload_d if reload_t > 0.0 and armed else -1.0
	gun.empty = armed and int(clip.get(sel, 1)) <= 0
	gun.tick(dt)
	rig.animate(dt, moving and dash_t <= 0.0 and mode == "play", fwd, 0.0)
	_gun_events()
	if armed or gun.blade != "":                 # the gun rig has placed both arms
		return
	var pv := Vector2(254.0, 246.0)              # the shoulder in rig pixels
	arm.position = rig.point("chest", pv) + Vector3(0.0, 0.0, 0.06)


func _sync_nodes(dt: float) -> void:
	hero.position = Vector3(hero_x, 0.0, 0.0)
	hero.scale.x = float(hero_face)
	_animate_hero(dt)
	hero.visible = not (inv > 0.0 and int(inv * 18.0) % 2 == 0)
	for e in enemies:
		e.node.position = Vector3(e.x, 0.0, e.z)
		_animate_enemy(e, dt)
	for f in fx:
		var k: float = f.t / f.life
		if f.has("arc"):
			f.node.visible = k >= 0.0
			f.node.rotation.z = -0.25 * k * f.node.scale.x
			(f.node.material_override as StandardMaterial3D).albedo_color.a = 1.0 - k * k
	var target := cam_goal()
	cam.position.x = lerpf(cam.position.x, target, minf(1.0, dt * 6.0))
	shake = maxf(0.0, shake - dt * 3.0)
	var jolt := maxf(shake, bg_pic.rumble * 0.16)
	cam.position.y = CAM_Y + sin(bg_pic.clock * 90.0) * jolt * 0.12
	cam.position.x += cos(bg_pic.clock * 70.0) * shake * 0.1
	_place_pictures()


## Chance of a medkit or ammo crate when a zombie dies (tuning.loot).
func _drop_loot(e: Dictionary) -> void:
	var lt: Dictionary = tuning.loot
	var chance := float(lt.drop) * (4.0 if e.kind == "boss" or e.kind == "krasnukh" else 1.0)
	if randf() > chance:
		return
	var kind := "medkit" if randf() < float(lt.medkit_share) else "ammo"
	var lx := clampf(float(e.x), 1.0, WORLD_W - 1.0)
	loot.append({"x": lx, "kind": kind, "t": 0.0})


## Bobbing pickups; walk over one to take it, they vanish after a while.
func _loot_update(dt: float) -> void:
	var lt: Dictionary = tuning.loot
	for l in loot.duplicate():
		l.t += dt
		var gone: bool = l.t > float(lt.life)
		if absf(l.x - hero_x) < 0.8 and not gone:
			if l.kind == "medkit":
				_bark("medkit")
				hp = minf(hp + float(lt.heal), hp_max)
				_floater(l.x, 2.2, "+%d HP" % int(lt.heal), Color(0.4, 1.0, 0.5))
			else:
				for g in ammo.keys():
					if int(ammo[g]) >= 0:
						ammo[g] = int(ammo[g]) + int(ceil(float(tuning[g].ammo) * float(lt.ammo_frac)))
				grenades += 1 if loadout.has("grenade") else 0
				_floater(l.x, 2.2, "ПАТРОНЫ", Color(1.0, 0.85, 0.3))
			sfx.play("heal" if l.kind == "medkit" else "ammo")
			fxl.sparkle(l.x, 0.6, Color(1.0, 0.5, 0.5) if l.kind == "medkit" else Color(1.0, 0.85, 0.4))
			gone = true
		if gone:
			loot.erase(l)


## Blue crystals: a small chance from any zombie, guaranteed from the big ones (tuning.gems).
func _drop_gems(e: Dictionary) -> void:
	var gd: Dictionary = tuning.gems
	var n := int(gd.big_kinds.get(e.kind, 0))
	if n == 0 and randf() < float(gd.drop):
		n = 1
	if n > 0:
		gems += n
		fxl.reward("gem", e.x, n)
		_floater(e.x, 3.0, gems_text(n), Color(0.45, 0.8, 1.0))


## "+1 кристалл", "+3 кристалла", "+12 кристаллов".
static func gems_text(n: int) -> String:
	var word := "кристаллов"
	if n % 100 < 11 or n % 100 > 14:
		word = "кристалл" if n % 10 == 1 else ("кристалла" if n % 10 in [2, 3, 4] else word)
	return "+%d %s" % [n, word]


## XP needed to climb from `level` to the next one (tuning.xp).
func xp_for_level(level: int) -> int:
	return int(round(float(tuning.xp.level_base) * pow(float(tuning.xp.level_growth), level - 1)))


## The player level for a total XP: {level, into (XP inside the level), need (XP for the next)}.
func level_info(xp: int) -> Dictionary:
	var lv := 1
	var left := xp
	while left >= xp_for_level(lv):
		left -= xp_for_level(lv)
		lv += 1
	return {"level": lv, "into": left, "need": xp_for_level(lv)}


## Adds XP to the wallet and pays a crystal for every level gained. Returns {xp, ups}.
func _grant_xp(amount: int) -> Dictionary:
	var before: int = level_info(total_xp).level
	total_xp += amount
	var ups: int = level_info(total_xp).level - before
	total_gems += ups * int(tuning.xp.level_gems)
	return {"xp": amount, "ups": ups}


## Half the visible world width: the camera is orthographic with a fixed height, so wider phones see more.
func cam_half_w() -> float:
	var vs := get_viewport().get_visible_rect().size
	return CAM_SIZE * vs.x / vs.y * 0.5


## The hero says a short line (tuning.barks) over his head; one at a time unless forced.
func _bark(kind: String, force := false) -> void:
	if bark_t > 0.0 and not force:
		return
	var lines: Array = tuning.barks.get(kind, [])
	if lines.is_empty():
		return
	bark_t = float(tuning.barks.cooldown)
	_floater(hero_x, 3.6, String(lines[rng.randi() % lines.size()]), Color(1.0, 1.0, 0.85))
