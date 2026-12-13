extends Node3D
## Vesperrot, first slice in Godot: one lane, 3D look with thick outlines, played like 2D.
## The hero walks left and right only; walkers come in waves; the pistol auto-aims.
## All numbers come from res://assets/data/tuning.json (data-driven, never hardcoded here).

const TUNING_PATH := "res://assets/data/tuning.json"
const OUTLINE_SHADER := preload("res://assets/shaders/outline.gdshader")
const WORLD_W := 24.0                 # world units; one unit is 80 px of the browser prototype
const CAM_SIZE := 7.2                 # visible height in world units (hero ~1/3 of the screen)
const CAM_Y := 2.3
const MUZZLE_Y := 1.32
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
var bullets: Array = []     # {node, x, v, life, dmg}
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
	"dmg": ["Ярость", "+25% урона всем оружием"],
	"speed": ["Резвость", "+12% скорости бега"],
	"heal": ["Аптечка", "Лечит 45 HP"],
	"maxhp": ["Крепость", "+20 к макс. HP и лечение 20"],
	"combo": ["Хладнокровие", "Комбо дольше на 1 с"],
	"coins": ["Мародёр", "+50% монет за убийства"],
}
var tutorial_done := false  # first-run how-to shown (saved)
var muted := false          # sound off (saved)
var cur_mission := 0
var cur_waves: Array = []
var goal := "waves"         # waves | survive | kills
var goal_target := 0
var bg_node: Sprite3D
var result := {}            # filled when a run ends: win, stars, gain, hp_ok, combo_ok
var loadout: Array = []     # up to loadout_max items: pistol rifle shotgun katana grenade
var sel := "pistol"         # the gun the fire button uses
var ammo := {}
var grenades := 0
var slash_cd := 0.0
var slash_fx := 0.0
var slash_node: MeshInstance3D
var nades: Array = []       # {node, x, y, vx, vy, t}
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
var dying: Array = []         # enemies falling over before they vanish
var spits: Array = []         # thread globs {node, x, v, dmg, life}
var loot: Array = []         # pickups {node, x, kind, t}
var gibs: Array = []         # blood bits {node, x, y, vx, vy, t}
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
	var layer := CanvasLayer.new()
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
	sfx.muted = muted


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
	if n >= int(r.get("selfie_from", 99)):
		d["selfie"] = n / 2
	if n >= int(r.get("hooded_from", 99)):
		d["hooded"] = (n - 1) / 3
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
	_build_background(m.bg)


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


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(color)
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _box(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	return s


func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c


func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.32, 0.04, 0.18)
	env.environment = e
	add_child(env)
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
const UPPER := ["head", "torso", "front_arm", "rear_arm"]      # parts that bob when the hero moves
var hero_parts := {}        # name -> {node, base}
var hero_weapons := {}      # weapon name -> Sprite3D
var swing_s := 0.0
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
func _build_puppet(dir: String, height: float) -> Dictionary:
	var f := FileAccess.open(dir + "parts.json", FileAccess.READ)
	var meta: Dictionary = JSON.parse_string(f.get_as_text())
	var sc: float = meta.scale
	var bb: Array = meta.bbox
	var ps_src := height / float(bb[3] - bb[1])
	var root := Node3D.new()
	var parts := {}
	for pname in meta.parts:
		var d: Dictionary = meta.parts[pname]
		var pv: Array = d.pivot
		var pivot := Node3D.new()
		pivot.position = Vector3((pv[0] - meta.feet_x) * ps_src, (bb[3] - pv[1]) * ps_src, float(d.z) * 0.01)
		root.add_child(pivot)
		pivot.add_child(_sprite(dir + pname + ".png", Vector2((d.x - pv[0]) * ps_src, -(d.y - pv[1]) * ps_src), ps_src / sc))
		parts[pname] = {"node": pivot, "base": pivot.position}
	return {"root": root, "parts": parts, "meta": meta, "ps_src": ps_src}


## One wide picture behind the lane; its floor line is put on y = 0 where the hero stands.
func _build_background(bg: Dictionary) -> void:
	if bg_node != null:
		bg_node.queue_free()
	var sp := Sprite3D.new()
	sp.texture = load(bg.file)
	sp.centered = false
	sp.shaded = false
	sp.transparent = false
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var ps: float = float(bg.width) / float(sp.texture.get_width())
	sp.pixel_size = ps
	sp.position = Vector3(bg.x, -(sp.texture.get_height() - float(bg.floor_px)) * ps, bg.z)
	add_child(sp)
	bg_node = sp


## Swaps the hero for the equipped colour skin (or the default look).
func _apply_hero_skin() -> void:
	var old := hero
	hero_weapons.clear()
	hero = _make_hero()
	add_child(hero)
	old.queue_free()


func _make_hero() -> Node3D:
	var sk: String = skin.get("hero", "")
	var dir: String = tuning.skins[sk].dir if sk != "" and tuning.skins.has(sk) else SPRITE_DIR
	var pup := _build_puppet(dir, float(tuning.hero.height))
	hero_parts = pup.parts
	var meta: Dictionary = pup.meta
	var sc: float = meta.scale
	var arm: Node3D = hero_parts.front_arm.node
	var apv: Array = meta.parts.front_arm.pivot
	for wname in meta.weapons:
		var w: Dictionary = meta.weapons[wname]
		var grip: Array = w.get("grip", [w.w * 0.5, 40.0])
		var ws := _sprite(SPRITE_DIR + "w_" + wname + ".png",
			Vector2((meta.fist[0] - grip[0] - apv[0]) * pup.ps_src, -(meta.fist[1] - grip[1] - apv[1]) * pup.ps_src), pup.ps_src / sc / float(w.get("res", 1.0)))
		ws.position.z = -0.005
		arm.add_child(ws)
		hero_weapons[wname] = ws
	# extra weapon art (new guns and skins) from the user's concept folder
	var wf := FileAccess.open("res://assets/sprites/weapons/weapons.json", FileAccess.READ)
	var extra: Dictionary = JSON.parse_string(wf.get_as_text())
	for wid in extra:
		if hero_weapons.has(wid):
			continue
		var w2: Dictionary = extra[wid]
		var g2: Array = w2.grip
		var ws2 := _sprite("res://assets/sprites/weapons/" + wid + ".png",
			Vector2((meta.fist[0] - g2[0] - apv[0]) * pup.ps_src, -(meta.fist[1] - g2[1] - apv[1]) * pup.ps_src), pup.ps_src / sc / float(w2.res))
		ws2.position.z = -0.005
		ws2.visible = false
		arm.add_child(ws2)
		hero_weapons[wid] = ws2
	_add_shadow(pup.root, float(tuning.hero.height) * 0.5)
	return pup.root


func _make_walker() -> Node3D:
	var n := Node3D.new()
	_part(n, _capsule(0.4, 1.4), Vector3(0, 0.95, 0), Color(0.35, 0.27, 0.44))
	_part(n, _sphere(0.42), Vector3(0.05, 1.9, 0), Color(0.6, 0.47, 0.77))
	if rng.randf() < 0.33:
		_part(n, _sphere(0.45), Vector3(0.0, 2.05, 0), Color(1.0, 0.44, 0.68), Vector3(1.0, 0.55, 1.0))
	_part(n, _sphere(0.09), Vector3(0.42, 1.95, 0.15), Color(1.0, 0.88, 0.29))
	_part(n, _sphere(0.09), Vector3(0.42, 1.95, -0.15), Color(1.0, 0.88, 0.29))
	_part(n, _box(0.7, 0.16, 0.16), Vector3(0.6, 1.4, 0.3), Color(0.6, 0.47, 0.77))
	_part(n, _box(0.7, 0.16, 0.16), Vector3(0.6, 1.2, -0.3), Color(0.54, 0.41, 0.71))
	return n


# ---------------------------------------------------------------- run control
func _start_run() -> void:
	for e in enemies:
		if e.tele != null:
			e.tele.queue_free()
		e.node.queue_free()
	for b in bullets:
		b.node.queue_free()
	for n in nades:
		n.node.queue_free()
	for f in fx:
		f.node.queue_free()
	for g in gibs:
		g.node.queue_free()
	gibs.clear()
	for f in floaters:
		f.node.queue_free()
	floaters.clear()
	for e in dying:
		e.node.queue_free()
	dying.clear()
	for sp in spits:
		sp.node.queue_free()
	spits.clear()
	for l in loot:
		l.node.queue_free()
	loot.clear()
	shake = 0.0
	nades.clear()
	fx.clear()
	enemies.clear()
	bullets.clear()
	ammo.clear()
	for g in GUNS:
		if loadout.has(g):
			ammo[g] = int(tuning[g].ammo)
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


func _spawn(kind: String) -> void:
	var left := rng.randf() < 0.5
	var x := cam.position.x + (-(cam_half_w() + 1.2) if left else cam_half_w() + 1.2)
	var d: Dictionary = tuning[kind]
	var node: Node3D
	var parts := {}
	var tone := Color.WHITE
	var hmul := 1.0 + (float(tuning.rogue.hp_growth) * (wave - 1) if endless() else 0.0)
	if kind == "boss":
		_bark("boss", true)
		var pup := _build_puppet("res://assets/sprites/sieve/", float(d.height))
		node = pup.root
		parts = pup.parts
		if kind == "boss":                       # the progenitor: a bigger, blood-red sieve
			tone = Color(1.0, 0.5, 0.5)
			_tint(parts, tone)
	elif d.has("states"):                        # single-picture mutants with damage states
		var tex: Array = []
		for sp_path in d.states:
			tex.append(load(sp_path))
		var pivot := Node3D.new()
		var spr := Sprite3D.new()
		spr.texture = tex[0]
		spr.centered = false
		spr.shaded = false
		spr.double_sided = true
		spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		var th: float = float(d.height)
		spr.pixel_size = th / tex[0].get_height()
		spr.position = Vector3(-tex[0].get_width() * spr.pixel_size * 0.5, 0.0, 0.0)
		pivot.add_child(spr)
		node = Node3D.new()
		node.add_child(pivot)
		parts = {"spr": {"node": pivot, "base": pivot.position, "sprite": spr, "tex": tex}}
	else:
		var wp := _build_puppet("res://assets/sprites/walker/", float(d.get("height", 2.65)))
		node = wp.root
		parts = wp.parts
		if kind == "runner":                     # the redrunner: a fast, reddish walker
			tone = Color(1.1, 0.5, 0.42)
		else:
			tone = Color.from_hsv(rng.randf_range(0.2, 0.42), rng.randf_range(0.0, 0.25), rng.randf_range(0.8, 1.0))
		_tint(parts, tone)
	_add_shadow(node, float(d.get("height", 2.4)) * 0.55)
	add_child(node)
	enemies.append({"node": node, "parts": parts, "atk": 0.0, "moving": false, "x": clampf(x, -1.0, WORLD_W + 1.0), "hp": float(d.hp) * hmul, "hpmax": float(d.hp) * hmul, "cd": 1.0 + rng.randf(),
		"face": 1, "flash": 0.0, "tone": tone, "lit": false, "slam": 0.0, "tele": null, "phase2": false, "kind": kind, "seed": rng.randf() * 10.0})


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
	_bullets_update(dt)
	_nades_update(dt)
	_fx_update(dt)
	_enemies_update(dt)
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
		dash_cd = th.dash_cd
	if dash_t > 0.0:
		hero_x += float(hero_face) * th.dash_speed * dt
	else:
		hero_x += a * th.speed * (1.0 + 0.12 * int(perks.get("speed", 0))) * dt
	hero_x = clampf(hero_x, 0.8, WORLD_W - 0.8)
	if moving:
		walk_t += dt
		hero_face = 1 if a > 0.0 else -1
	var target := _nearest_enemy()
	if fire_held() and not target.is_empty() and sel != "katana":
		hero_face = 1 if target.x >= hero_x else -1
	slash_cd = maxf(0.0, slash_cd - dt)
	for i in range(3):
		if ui.consume("slot%d" % i):
			use_slot(i)
	if fire_held() and dash_t <= 0.0:
		if sel == "katana":
			if slash_cd <= 0.0:
				_slash()
		elif fire_cd <= 0.0 and ammo.has(sel) and ammo[sel] != 0 and not target.is_empty():
			_shoot(sel)


func _shoot(gun: String) -> void:
	var p: Dictionary = tuning[gun]
	fire_cd = p.rate
	kick = 1.0
	if ammo[gun] > 0:
		ammo[gun] -= 1
	sfx.play("shotgun" if gun == "shotgun" else ("rifle" if gun in ["rifle", "minigun", "plasma"] else "shot"))
	var n := int(p.get("pellets", 1))
	var fl := MeshInstance3D.new()
	fl.mesh = _sphere(0.22)
	var flm := StandardMaterial3D.new()
	flm.albedo_color = Color(1.0, 0.85, 0.4)
	flm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fl.material_override = flm
	fl.position = Vector3(hero_x + hero_face * 0.85, MUZZLE_Y, 0.5)
	add_child(fl)
	fx.append({"node": fl, "t": 0.0, "life": 0.06})
	for i in range(n):
		var b := MeshInstance3D.new()
		b.mesh = _sphere(0.09)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.35, 1.0) if gun == "plasma" else Color(1.0, 0.95, 0.66)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b.material_override = m
		add_child(b)
		var v := float(p.bullet_speed) * (1.0 + (rng.randf() - 0.5) * 0.25 if n > 1 else 1.0)
		bullets.append({"node": b, "x": hero_x + hero_face * 0.9, "y": MUZZLE_Y + ((rng.randf() - 0.5) * 0.5 if n > 1 else 0.0),
			"v": hero_face * v, "life": float(p.range) / float(p.bullet_speed), "dmg": float(p.dmg) * dmg_mult(gun),
			"pierce": int(p.get("pierce", 1)), "hit": []})


## Slot i of the bottom row: a gun is selected, the katana swings, the grenade is thrown.
func use_slot(i: int) -> void:
	if mode != "play" or i >= loadout.size():
		return
	var item: String = loadout[i]
	if item in HELD:
		sel = item
	elif item == "grenade" and grenades > 0:
		grenades -= 1
		var n := MeshInstance3D.new()
		n.mesh = _sphere(0.18)
		n.material_override = _mat(Color(0.3, 0.55, 0.3))
		add_child(n)
		nades.append({"node": n, "x": hero_x + hero_face * 0.6, "y": 1.4, "vx": hero_face * float(tuning.grenade.throw_speed),
			"vy": 4.5, "t": float(tuning.grenade.fuse)})


func _slash() -> void:
	var k: Dictionary = tuning.katana
	slash_cd = k.rate
	slash_fx = 0.42
	sfx.play("slash")
	var target := _nearest_enemy()
	if not target.is_empty() and absf(target.x - hero_x) < k.range + 1.5:
		hero_face = 1 if target.x >= hero_x else -1
	for e in enemies:
		var dx: float = (e.x - hero_x) * hero_face
		if e.hp > 0.0 and dx > -0.3 and dx < k.range:
			_damage(e, float(k.dmg) * dmg_mult("katana"))
	var m := MeshInstance3D.new()
	m.mesh = _box(k.range, 0.12, 0.3)
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(1, 1, 1)
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material_override = mm
	m.position = Vector3(hero_x + hero_face * k.range * 0.5, 1.3, 0.3)
	add_child(m)
	fx.append({"node": m, "t": 0.0, "life": 0.14})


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
			g.node.queue_free()
		else:
			keep.append(g)
	nades = keep


func _explode(x: float) -> void:
	sfx.play("boom")
	shake = 1.0
	var gd: Dictionary = tuning.grenade
	for e in enemies:
		if e.hp > 0.0 and absf(e.x - x) < gd.radius:
			_damage(e, float(gd.dmg) * dmg_mult("grenade"))
	var s := MeshInstance3D.new()
	s.mesh = _sphere(gd.radius)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.6, 0.15, 0.7)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s.material_override = m
	s.position = Vector3(x, 0.9, 0.5)
	add_child(s)
	fx.append({"node": s, "t": 0.0, "life": 0.3})


func _blood(x: float, y: float, n: int) -> void:
	for i in range(n):
		var q := MeshInstance3D.new()
		q.mesh = _box(0.09, 0.09, 0.02)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.75, 0.08, 0.14)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		q.material_override = m
		q.position = Vector3(x, y, 0.4)
		add_child(q)
		gibs.append({"node": q, "x": x, "y": y, "vx": rng.randf_range(-3.0, 3.0), "vy": rng.randf_range(1.0, 4.5), "t": 0.0})


## A number or word that floats up from a hit and fades.
func _floater(x: float, y: float, text: String, col: Color) -> void:
	if floaters.size() > 24:
		return
	var l := Label3D.new()
	l.text = text
	l.font_size = 64
	l.pixel_size = 0.012
	l.outline_size = 14
	l.modulate = col
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = Vector3(x + rng.randf_range(-0.3, 0.3), y, 1.0)
	add_child(l)
	floaters.append({"node": l, "t": 0.0, "life": 0.7})


func _fx_update(dt: float) -> void:
	var fk: Array = []
	for f in floaters:
		f.t += dt
		if f.t >= f.life:
			f.node.queue_free()
		else:
			f.node.position.y += 1.6 * dt
			(f.node as Label3D).modulate.a = 1.0 - f.t / f.life
			fk.append(f)
	floaters = fk
	var dk: Array = []
	for e in dying:
		e.t += dt
		var k: float = e.t / 0.5
		if k >= 1.0:
			e.node.queue_free()
		else:
			e.node.rotation.z = -e.dir * 1.3 * minf(k * 2.0, 1.0)
			e.node.position.x += e.dir * 1.2 * dt
			_tint(e.parts, Color(e.tone.r, e.tone.g, e.tone.b, 1.0 - k))
			dk.append(e)
	dying = dk
	var gk: Array = []
	for g in gibs:
		g.t += dt
		g.vy -= 14.0 * dt
		g.x += g.vx * dt
		g.y += g.vy * dt
		if g.has("stay"):                       # gore chunk: bounces once, then lies on the floor
			if g.y < 0.08:
				g.y = 0.08
				g.vx *= 0.5
				g.vy = absf(g.vy) * 0.3 if absf(g.vy) > 2.0 else 0.0
			if g.t > float(g.stay):
				g.node.queue_free()
			else:
				g.node.position = Vector3(g.x, g.y, 0.45)
				gk.append(g)
			continue
		if g.t > 0.8 or g.y < 0.0:
			g.node.queue_free()
		else:
			g.node.position = Vector3(g.x, g.y, 0.4)
			gk.append(g)
	gibs = gk
	var keep: Array = []
	for f in fx:
		f.t += dt
		if f.t >= f.life:
			f.node.queue_free()
		else:
			keep.append(f)
	fx = keep


## Pause: resume, leave the run (no reward), toggle sound. Also entered when the window loses focus.
func _pause_update() -> void:
	if ui.consume("resume"):
		mode = "play"
	elif ui.consume("quit"):
		mode = "title" if rogue else "missions"
	elif ui.consume("mute"):
		muted = not muted
		sfx.muted = muted
		_write_save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and mode == "play":
		mode = "pause"


func _menu_update() -> void:
	if ui.tap_sound:
		ui.tap_sound = false
		sfx.play("click")
	if mode == "perk":
		for i in range(perk_choices.size()):
			if ui.consume("perk_%d" % i):
				_take_perk(perk_choices[i])
				sfx.play("win")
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
			muted = not muted
			sfx.muted = muted
			_write_save()
		return
	if mode == "armory":
		if ui.consume("back"):
			mode = "title"
		if ui.consume("tab0"):
			armory_tab = 0
		if ui.consume("tab1"):
			armory_tab = 1
		for id in ARMORY_TABS[armory_tab]:
			if ui.consume("up_" + id) and armory_act(id):
				sfx.play("win")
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


func _win() -> void:
	_finish(true)


func _bullets_update(dt: float) -> void:
	for b in bullets:
		b.x += b.v * dt
		b.life -= dt
		for e in enemies:
			if e.hp > 0.0 and not b.hit.has(e) and absf(b.x - e.x) < float(tuning[e.kind].get("hit", 0.6)):
				_damage(e, b.dmg)
				b.hit.append(e)
				b.pierce -= 1
				if b.pierce <= 0:
					b.life = 0.0
					break
	var keep: Array = []
	for b in bullets:
		if b.life > 0.0:
			keep.append(b)
		else:
			b.node.queue_free()
	bullets = keep


func _damage(e: Dictionary, d: float) -> void:
	e.hp -= d
	e.flash = 0.08
	e.x += float(sign(e.x - hero_x)) * 0.15
	_blood(e.x, 1.2 if e.kind != "boss" else 2.2, 5 if e.hp > 0.0 else 14)
	_floater(e.x, 2.2 if e.kind != "boss" else 4.2, str(int(round(d))), Color(1.0, 0.9, 0.3) if e.hp > 0.0 else Color(1.0, 0.4, 0.3))
	if e.kind == "boss" and not e.phase2 and e.hp > 0.0 and e.hp < e.hpmax * 0.5:
		e.phase2 = true                          # the progenitor enrages and calls its brood
		e.tone = Color(1.0, 0.3, 0.3)
		_tint(e.parts, e.tone)
		shake = 1.0
		sfx.play("boom")
		for k in range(3):
			_spawn("walker" if k < 2 else "runner")
		_floater(e.x, 5.0, "ЯРОСТЬ!", Color(1.0, 0.3, 0.5))
	sfx.play("hit" if e.hp > 0.0 else "kill")
	if e.hp <= 0.0:
		shake = maxf(shake, 0.35 if e.kind != "boss" else 1.0)
		kills += 1
		combo += 1
		combo_t = float(tuning.combo_window) + int(perks.get("combo", 0))
		best_combo = maxi(best_combo, combo)
		if combo == int(tuning.barks.combo_at):
			_bark("combo")
		_drop_loot(e)
		_drop_gems(e)
		_gore(e.x, 3 if e.kind == "boss" or e.kind == "krasnukh" else 2)
		coins += int(round(int(tuning.coin_value) * (1 + mini(combo / 5, int(tuning.get("combo_cap", 4)) - 1)) * int(tuning[e.kind].get("coin_mult", 1)) * (1.0 + 0.5 * int(perks.get("coins", 0)))))


## A red strip on the floor warning where a slam will land.
func _telegraph(x: float, radius: float) -> MeshInstance3D:
	var q := MeshInstance3D.new()
	q.mesh = _box(radius * 2.0, 0.05, 0.9)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.1, 0.15, 0.4)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material_override = m
	q.position = Vector3(x, 0.04, 0.5)
	add_child(q)
	return q


func _slam(e: Dictionary, d: Dictionary) -> void:
	if e.tele != null:
		e.tele.queue_free()
		e.tele = null
	sfx.play("boom")
	shake = 1.0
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


## A glob of thread the Нитевод spits toward the hero.
func _spit(e: Dictionary, speed: float, dmg: float) -> void:
	var b := MeshInstance3D.new()
	b.mesh = _sphere(0.16)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.9, 1.0)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	b.material_override = m
	b.position = Vector3(e.x, 1.5, 0.3)
	add_child(b)
	spits.append({"node": b, "x": e.x, "v": float(sign(hero_x - e.x)) * speed, "dmg": dmg, "life": 3.0})


func _spits_update(dt: float) -> void:
	var keep: Array = []
	for sp in spits:
		sp.x += sp.v * dt
		sp.life -= dt
		sp.node.position.x = sp.x
		if absf(sp.x - hero_x) < 0.45 and inv <= 0.0 and dash_t <= 0.0:
			_hurt(sp.dmg)
			sp.life = 0.0
		if sp.life > 0.0:
			keep.append(sp)
		else:
			sp.node.queue_free()
	spits = keep


func _enemies_update(dt: float) -> void:
	for e in enemies:
		var d: Dictionary = tuning[e.kind]
		e.flash = maxf(0.0, e.flash - dt)
		e.cd = maxf(0.0, e.cd - dt)
		var dx: float = hero_x - e.x
		e.face = 1 if dx >= 0.0 else -1
		var rng_d: float = float(d.get("range", 0.0))
		if rng_d > 0.0:                          # ranged: come into range, back off when crowded, spit
			e.moving = absf(dx) > rng_d * 0.85 or absf(dx) < rng_d * 0.4
			if absf(dx) > rng_d * 0.85:
				e.x += float(sign(dx)) * d.speed * dt
			elif absf(dx) < rng_d * 0.4:
				e.x -= float(sign(dx)) * d.speed * dt
			if absf(dx) < rng_d and e.cd <= 0.0:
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
				e.x += float(sign(dx)) * d.speed * dt
			elif e.cd <= 0.0:
				e.slam = float(d.windup)
				e.cd = d.attack_cd
				e.tele = _telegraph(e.x, float(d.slam_radius))
			continue
		e.moving = absf(dx) > d.reach * 0.8
		if e.moving:
			e.x += float(sign(dx)) * d.speed * dt
		if absf(dx) < d.reach and e.cd <= 0.0:
			e.cd = d.attack_cd
			e.atk = 0.4
			_hurt(float(d.dmg))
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
			if e.tele != null:
				e.tele.queue_free()
			e.t = 0.0
			e.dir = float(sign(e.x - hero_x)) if e.x != hero_x else 1.0
			dying.append(e)
	enemies = alive


## The "Решето" mutant: the picture faces left, shuffles on both legs and swipes with both arms.
func _animate_puppet_enemy(e: Dictionary, dt: float) -> void:
	var ps: Dictionary = e.parts
	if ps.has("spr"):
		_animate_sprite_enemy(e, dt)
		return
	if ps.has("front_arm"):
		_animate_zombie(e, dt)
		return
	e.node.scale.x = -float(e.face)
	var ph: float = play_time * 4.0 + e.seed
	var swing := sin(ph) * 0.3 if e.moving else 0.0
	ps.left_leg.node.rotation.z = swing
	ps.right_leg.node.rotation.z = -swing
	ps.left_arm.node.rotation.z = -swing * 0.8
	ps.right_arm.node.rotation.z = swing * 0.8
	ps.head.node.position.y = ps.head.base.y + sin(ph * 2.0) * 0.03
	ps.head.node.rotation.z = sin(ph) * 0.04
	if e.atk > 0.0:
		e.atk = maxf(0.0, e.atk - dt)
		var reach := -sin((1.0 - e.atk / 0.4) * PI) * 1.3
		ps.left_arm.node.rotation.z = reach
		ps.right_arm.node.rotation.z = reach


## Single-picture mutants: sway and squash walk, damage state by health, a rise-and-drop for the slam.
func _animate_sprite_enemy(e: Dictionary, dt: float) -> void:
	var ps: Dictionary = e.parts.spr
	var piv: Node3D = ps.node
	e.node.scale.x = -float(e.face)
	var ph: float = play_time * 4.0 + e.seed
	var tex: Array = ps.tex
	var st := mini(tex.size() - 1, int((1.0 - clampf(e.hp / e.hpmax, 0.0, 1.0)) * tex.size()))
	if (ps.sprite as Sprite3D).texture != tex[st]:
		(ps.sprite as Sprite3D).texture = tex[st]
	var sq := sin(ph * 2.0) * 0.03 if e.moving else sin(ph) * 0.012
	piv.scale = Vector3(1.0 - sq, 1.0 + sq, 1.0)
	piv.rotation.z = sin(ph) * 0.05 if e.moving else 0.0
	piv.position.y = 0.0
	if e.slam > 0.0:                              # windup: rise and lean back, then drop
		var w: float = float(tuning[e.kind].windup)
		var k: float = 1.0 - e.slam / w
		piv.position.y = sin(minf(k, 0.85) / 0.85 * PI * 0.5) * 0.5
		piv.rotation.z = -0.25 * k
	elif e.atk > 0.0:
		e.atk = maxf(0.0, e.atk - dt)
		piv.rotation.z = sin((1.0 - e.atk / 0.4) * PI) * 0.18


## Walker: the hero's cut-out parts, tinted; arms stretched out, a shuffling gait, a lunge when it bites.
func _tint(parts: Dictionary, c: Color) -> void:
	for pn in parts:
		(parts[pn].node.get_child(0) as Sprite3D).modulate = c


func _animate_zombie(e: Dictionary, dt: float) -> void:
	var ps: Dictionary = e.parts
	e.node.scale.x = float(e.face)
	var ph: float = play_time * (9.0 if e.kind == "runner" else 5.0) + e.seed
	var swing := sin(ph) * 0.4 if e.moving else 0.0
	ps.near_leg.node.rotation.z = swing
	ps.far_leg.node.rotation.z = -swing
	var raise := 1.35 + sin(ph * 0.7) * 0.12
	ps.front_arm.node.rotation.z = raise
	ps.rear_arm.node.rotation.z = raise - 0.25 + sin(ph) * 0.1
	ps.head.node.position.y = ps.head.base.y + sin(ph * 2.0) * 0.03
	ps.head.node.rotation.z = -0.18 + sin(ph) * 0.05
	ps.torso.node.rotation.z = -0.1
	if e.atk > 0.0:
		e.atk = maxf(0.0, e.atk - dt)
		var k: float = sin((1.0 - e.atk / 0.4) * PI)
		ps.front_arm.node.rotation.z = raise + k * 0.5
		ps.rear_arm.node.rotation.z = raise + k * 0.4
		ps.torso.node.rotation.z = -0.1 + k * 0.3


func _animate_hero(dt: float) -> void:
	var k := minf(1.0, dt * 22.0)
	var swing := sin(walk_t * 11.0) * 0.55 if moving else 0.0
	swing_s = lerpf(swing_s, swing, k)
	var bob := absf(cos(walk_t * 11.0)) * 0.045 if moving else sin(play_time * 2.2) * 0.01
	for pname in UPPER:
		var p: Dictionary = hero_parts[pname]
		p.node.position.y = p.base.y + bob
	hero_parts.near_leg.node.rotation.z = swing_s
	hero_parts.far_leg.node.rotation.z = -swing_s
	hero_parts.rear_arm.node.rotation.z = swing_s * 0.8
	hero_parts.head.node.rotation.z = sin(walk_t * 11.0) * 0.025 if moving else 0.0
	var aiming := mode == "play" and sel != "katana" and fire_held()
	kick = maxf(0.0, kick - dt * 9.0)
	var target := (0.6 if sel == "katana" else 1.25) + swing_s * 0.1
	if aiming:
		target = PI * 0.5
	target -= kick * 0.2
	if slash_fx > 0.0:
		slash_fx = maxf(0.0, slash_fx - dt)
		var p := 1.0 - slash_fx / 0.42
		target = lerpf(0.6, -2.4, p / 0.35) if p < 0.35 else (lerpf(-2.4, 1.7, (p - 0.35) / 0.35) if p < 0.7 else lerpf(1.7, 0.6, (p - 0.7) / 0.3))
		k = 1.0
	var arm: Node3D = hero_parts.front_arm.node
	arm.rotation.z = lerpf(arm.rotation.z, target, k)
	for wname in hero_weapons:
		hero_weapons[wname].visible = wname == art_for(sel)


func _sync_nodes(dt: float) -> void:
	hero.position = Vector3(hero_x, 0.0, 0.0)
	hero.scale.x = float(hero_face)
	_animate_hero(dt)
	hero.visible = not (inv > 0.0 and int(inv * 18.0) % 2 == 0)
	for e in enemies:
		e.node.position = Vector3(e.x, absf(sin(play_time * 5.0 + e.seed)) * 0.05, 0.0)
		if e.parts.is_empty():
			e.node.rotation_degrees.y = 0.0 if e.face > 0 else 180.0
		else:
			_animate_puppet_enemy(e, dt)
			var lit: bool = e.flash > 0.0
			if lit != e.lit:
				e.lit = lit
				_tint(e.parts, Color(2.2, 1.7, 1.7) if lit else e.tone)
	for g in nades:
		g.node.position = Vector3(g.x, g.y, 0.0)
	for f in fx:
		var k: float = f.t / f.life
		if f.node.mesh is SphereMesh:
			f.node.scale = Vector3.ONE * (0.4 + k * 0.6)
	for b in bullets:
		b.node.position = Vector3(b.x, b.y, 0.0)
	var target := clampf(hero_x, cam_half_w(), WORLD_W - cam_half_w())
	cam.position.x = lerpf(cam.position.x, target, minf(1.0, dt * 6.0))
	shake = maxf(0.0, shake - dt * 3.0)
	cam.position.y = CAM_Y + sin(play_time * 90.0) * shake * 0.12
	cam.position.x += cos(play_time * 70.0) * shake * 0.1


## Chance of a medkit or ammo crate when a zombie dies (tuning.loot).
func _drop_loot(e: Dictionary) -> void:
	var lt: Dictionary = tuning.loot
	var chance := float(lt.drop) * (4.0 if e.kind == "boss" or e.kind == "krasnukh" else 1.0)
	if randf() > chance:
		return
	var kind := "medkit" if randf() < float(lt.medkit_share) else "ammo"
	var n := MeshInstance3D.new()
	n.mesh = _box(0.5, 0.4, 0.4)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.15, 0.2) if kind == "medkit" else Color(0.95, 0.75, 0.2)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	n.material_override = m
	var lx := clampf(float(e.x), 1.0, WORLD_W - 1.0)
	n.position = Vector3(lx, 0.3, 0.6)
	add_child(n)
	loot.append({"node": n, "x": lx, "kind": kind, "t": 0.0})


## Bobbing pickups; walk over one to take it, they vanish after a while.
func _loot_update(dt: float) -> void:
	var lt: Dictionary = tuning.loot
	for l in loot.duplicate():
		l.t += dt
		l.node.position.y = 0.3 + 0.08 * sin(l.t * 5.0)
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
			sfx.play("click")
			gone = true
		if gone:
			l.node.queue_free()
			loot.erase(l)


## Cartoon gore on a kill: eyeballs and limb bits fly out and lie on the floor for a while.
func _gore(x: float, n: int) -> void:
	for i in range(n):
		var q := MeshInstance3D.new()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if i % 2 == 0:
			var sp := SphereMesh.new()
			sp.radius = 0.11
			sp.height = 0.22
			q.mesh = sp
			m.albedo_color = Color(0.95, 0.93, 0.9)
			var pupil := MeshInstance3D.new()
			var pm := SphereMesh.new()
			pm.radius = 0.05
			pm.height = 0.1
			pupil.mesh = pm
			var pmat := StandardMaterial3D.new()
			pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			pmat.albedo_color = Color(0.6, 0.05, 0.1)
			pupil.material_override = pmat
			pupil.position = Vector3(0.0, 0.0, 0.08)
			q.add_child(pupil)
		else:
			q.mesh = _box(0.32, 0.1, 0.08)
			m.albedo_color = Color(0.45, 0.55, 0.42)
			q.rotation.z = rng.randf_range(-1.0, 1.0)
		q.material_override = m
		q.position = Vector3(x, 1.2, 0.45)
		add_child(q)
		gibs.append({"node": q, "x": x, "y": 1.2, "vx": rng.randf_range(-2.5, 2.5), "vy": rng.randf_range(3.0, 5.5), "t": 0.0, "stay": float(tuning.get("gore_life", 4.0))})


## Blue crystals: a small chance from any zombie, guaranteed from the big ones (tuning.gems).
func _drop_gems(e: Dictionary) -> void:
	var gd: Dictionary = tuning.gems
	var n := int(gd.big_kinds.get(e.kind, 0))
	if n == 0 and randf() < float(gd.drop):
		n = 1
	if n > 0:
		gems += n
		_floater(e.x, 3.0, "+%d кристалл" % n if n == 1 else "+%d кристалла" % n, Color(0.45, 0.8, 1.0))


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
