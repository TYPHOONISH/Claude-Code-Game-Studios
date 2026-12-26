extends Node3D

const Words := preload("res://src/words.gd")
## Vesperrot, first slice in Godot: one lane, 3D look with thick outlines, played like 2D.
## The hero walks left and right only; walkers come in waves; the pistol auto-aims.
## All numbers come from res://assets/data/tuning.json (data-driven, never hardcoded here).

const TUNING_PATH := "res://assets/data/tuning.json"
const OUTLINE_SHADER := preload("res://assets/shaders/outline.gdshader")
const WORLD_W := 24.0                 # world units; one unit is 80 px of the browser prototype
const CAM_SIZE := 7.2                 # visible height in world units (hero ~1/3 of the screen)
const CAM_Y := 2.3
const CAM_OVER := 2.8                 # the place goes on past the lane; the hero may walk up to the very edge of the picture
const EDGE := 0.65                    # how near the hero's middle comes to that edge
const HIT_Y := 1.6                    # where a blade meets a zombie
const EnemyCast := preload("res://src/enemy_cast.gd")
const HeroCast := preload("res://src/hero_cast.gd")
const FxLayer := preload("res://src/fx_layer.gd")
const LivingPicture := preload("res://src/living_picture.gd")
const TitleScene := preload("res://src/title_scene.gd")
const Place3D := preload("res://src/world_3d.gd")
const Foreground := preload("res://src/foreground.gd")
const Alive := preload("res://src/alive.gd")
const STEP_NAMES := ["banner", "fight", "gap"]
const Meta := preload("res://src/meta.gd")
const Shots := preload("res://src/shots.gd")
const Elements := preload("res://src/elements.gd")
const Gear := preload("res://src/gear.gd")
const Omens := preload("res://src/omens.gd")
const BossMoves := preload("res://src/boss_moves.gd")
const Coop := preload("res://src/coop.gd")
const Stage := preload("res://src/stage.gd")
const Arena := preload("res://src/arena.gd")
const Trail := preload("res://src/trail.gd")
const Hunt := preload("res://src/hunt.gd")
const Titan := preload("res://src/titan.gd")
const Royale := preload("res://src/royale.gd")
const Weather := preload("res://src/weather.gd")
const Quality := preload("res://src/quality.gd")
const CAMPAIGN_PATH := "res://assets/data/campaign.json"
const Account := preload("res://src/account.gd")
const Packs := preload("res://src/packs.gd")
var packs: Packs
const MENUS := ["title", "map", "missions", "armory", "weapon", "heroes", "skills", "goals", "bestiary", "diary", "pass", "abilities", "preview", "shop", "settings", "scene", "royale", "coop", "friends", "trail", "spire", "hunt"]

var tuning: Dictionary = {}
var rng := RandomNumberGenerator.new()
var rng_fx := RandomNumberGenerator.new()    # for looks only: never touches the fight
var outline_mat: ShaderMaterial
var cam: Camera3D
var ui: Control

var lane := WORLD_W              # length of this run's lane; the journeys are longer
var left_edge := -CAM_OVER      # the picture's left end; on a journey it follows and nobody walks back
var coop: Coop                  # the lobby and the others in a shared fight (src/coop.gd)
var account: Node            # who plays, and the progress on the server
var friend := {}                # the survivor walking with the hero {node, x, hp, hpmax, face, px, flash, cry}
var camp := {}                  # what is defended {x (its right side), hp, hpmax, flash}
var lift_t := -1.0              # s since everybody boarded the plane
var trip_t := 0.0               # s until the next enemy of a journey
var ride_car := 0               # the carriage called out last
var trip_next := 0.0            # metres walked at which the next ambush springs
var blasts: Array = []          # gas cylinders about to go off {x, t, r, dmg}
var hero: Node3D
var hero_x := 3.0
var hero_face := 1
var hp := 100.0
var hp_max := 100.0
var inv := 0.0
var dash_t := 0.0
var dash_way := 1.0               # the side the dash goes to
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
var tide := {"k": "stream", "t": 0.0, "age": 0.0, "n": 0, "last": false}      # of the endless crowd, see _flow_update
var phase_t := 2.2
var kills := 0
var coins := 0
var bark_t := 0.0          # seconds until the hero may speak again
var low_hp_said := false
var heart_t := 0.0             # s until the next heartbeat of a hero near death
var gems := 0              # blue crystals found this run
var total_gems := 0        # saved wallet
var admin := false         # the owner of the game is signed in; only the server can say so
var boosted := false       # this run was paid double by a booster
var total_xp := 0          # saved player experience; the level is derived from it
var combo := 0
var combo_t := 0.0
var best_combo := 0
var play_time := 0.0
var mode := "title"         # title | missions | armory | loadout | play | over | win
const SAVE_PATH := "user://vesperrot.cfg"
var total_coins := 0        # saved wallet
var stars_best := {}        # mission id -> best star count (saved); of the nightmare under id + "!"
var dark := false           # the location is being played as a nightmare
var upgrades := {}          # item id or "armor" -> level (saved)
const MENU_PIC := Vector2(1560, 720)          # size of the pictures of the title and the map
const ARMORY := ["pistol", "rifle", "shotgun", "katana", "grenade", "minigun", "plasma", "flamer", "tesla", "cryo", "armor"]
var chapter_sel := 0       # location chosen on the world map
var card_sel := 0          # card chosen inside the location
var floor_no := 1             # the floor of the Tower chosen last
var game_mode := "campaign" # campaign | rogue | bosses | timed | daily
var mod := ""              # condition of this run (assets/data/meta.json, mods)
var meta: Meta             # everything kept between fights
var day := 0               # today, days since 1970
var rage := 0.0            # 0..1, filled by kills
var rage_t := 0.0          # s of rage left
var calm_t := 0.0          # s since the hero was last hurt
var risen := false         # the second wind was used this run
var fall_t := 0.0          # s left of the hero's fall before the results
var radio: Array = []      # [who, text] heard now
var radio_t := 0.0
var scene_id := ""         # cutscene on the screen
var scene_i := 0
var scene_t := 0.0
var _heard := "title"          # the menu whose page has been turned
var scene_then := Callable()
var seed_run := 0          # tests fix the dice with this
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
var _front := -1             # the furthest open stage of the campaign, -1: count it anew
var cur_waves: Array = []
var goal := "waves"         # waves | survive | kills | reach
var goal_target := 0
var bg := ""                # the mission's place (assets/data/world.json)
var _sky := ""               # its weather, for building it once more
var bg_pic: Place3D         # the 3D place behind the fight
var bg_layer: CanvasLayer
var alive: Node2D              # what moves and breaks in it by itself (src/alive.gd), null where nothing does
var front: Node2D              # and before that what the fight itself goes on behind (src/foreground.gd)
var near_layer: CanvasLayer    # what stands between the player and the fight
var menu_layer: CanvasLayer
var menu_pics := {}         # title and missions screens -> living picture
var title: TitleScene       # what goes on in the first of them
var fxl: FxLayer            # sparks, brass, blood, bullets, pickups
var gun: HeroCast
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
var cryos := 0               # frost grenades left
var shots: Shots            # the 3D bodies of dressed rounds, shards, trails of swords
var stage: Stage             # the rules of the stage being played
var trail: Trail              # the expedition, the roguelike
var hunt: Hunt                # one huge boss, distance, parts that break (src/hunt.gd)
var royale: Royale            # twelve in a dead city, counted by the server (src/royale.gd)
var hunt_id := "butcher"      # the one chosen on the board
var lean := 1.0               # how close the picture is
var arena: Arena              # the Tower, the event of the week, contracts
var arena_on := false        # the cards show the modes, not a location
var air: Array = []          # two sheets of weather: behind the fighters and before them
var omens: Omens            # what the act does to a fight: icicles, the Voice, the beam of the dawn
var moves := BossMoves.new()
var gear: Gear               # the big abilities: the robot, the turret, the strike...
var elements: Elements      # fire, frost, lightning, the tricks of the new monsters, barrels
var slash_cd := 0.0
var slash_fx := 0.0
var slash_node: MeshInstance3D
var nades: Array = []       # {x, y, vx, vy, t}
var fx: Array = []          # {node, t, life}
const GUNS := ["pistol", "rifle", "shotgun", "minigun", "plasma", "flamer", "tesla"]
const HELD := ["pistol", "rifle", "shotgun", "minigun", "plasma", "flamer", "tesla", "katana"]   # items the fire button uses once selected
const ITEM_NAMES := {"pistol": "Пистолет", "rifle": "Автомат", "shotgun": "Дробовик", "katana": "Катана", "grenade": "Граната", "minigun": "Миниган", "plasma": "Плазмаган", "flamer": "Огнемёт", "tesla": "Тесла", "cryo": "Криограната"}
const THROWN := ["grenade", "cryo"]
const BASE_OWNED := ["pistol", "rifle", "shotgun", "katana", "grenade"]
var owned := {}             # bought items and skins (saved)
var skin := {}              # item -> equipped skin id (saved)
var end_t := 0.0
var cam_up := 0.0              # how far the picture has gone up to a roof or down into a cellar (Dead Royale)
var shake := 0.0             # screen shake, 0..1
var floaters: Array = []      # damage numbers {node, t, life}
const SLASH_TIME := 0.42      # s, one cut of the katana
const WINDUP := 0.35         # s before a blow when the enemy visibly draws back
const DEATH_TIME := 1.7      # s, fall, lie, crumble
var limbs: Array = []         # torn-off parts in flight and on the floor {node, v, spin, t, life, drip}
var dying: Array = []         # enemies falling over before they vanish
var web_look := ""             # what holds him: "" a web, "ice", or something of tuning.throws
var pull_v := 0.0             # a hook drags him, units per second
var web_t := 0.0               # the hero is stuck in a web: slow until it runs out
var spits: Array = []         # acid globs {x, v, dmg, life}
var loot: Array = []         # pickups {x, kind, t}
var sfx: Node


func _ready() -> void:
	Words.start()
	tuning = _load_tuning()
	meta = Meta.new()
	arena = Arena.new(self)
	meta.arena = arena
	trail = Trail.new(self)
	hunt = Titan.new(self)
	day = meta.today()
	account = Account.new()
	account.main = self
	add_child(account)
	coop = Coop.new()
	coop.main = self
	add_child(coop)
	royale = Royale.new()
	royale.main = self
	add_child(royale)
	outline_mat = ShaderMaterial.new()
	outline_mat.shader = OUTLINE_SHADER
	packs = Packs.new()
	packs.main = self
	packs.came.connect(_pack_came)
	add_child(packs)
	shots = Shots.new()
	add_child(shots)
	stage = Stage.new(self)
	omens = Omens.new()
	omens.main = self
	moves.main = self
	elements = Elements.new()
	elements.main = self
	gear = Gear.new()
	gear.main = self
	add_child(gear)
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
	quality = Quality.new()
	quality.main = self
	add_child(quality)
	loadout = (tuning.loadout_default as Array).duplicate()
	_load_save()
	_new_day()
	apply_settings()
	_apply_hero_skin()
	_set_mission(0)
	go_on()
	_start_run()
	sfx.hush()                                   # the run staged behind the title stays silent
	mode = "title"


## Wallet and best stars survive restarts (user:// is browser storage on the web build).
func _load_save() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		_read(cf)


## Goes on with the progress written in `text`, as save_text() makes it. False when it cannot be read.
func load_text(text: String) -> bool:
	var cf := ConfigFile.new()
	if not Account.safe(text) or cf.parse(text) != OK:
		return false
	_read(cf)
	_new_day()
	apply_settings()
	_apply_hero_skin()
	_keep(cf_of())
	go_on()
	return true


## The map and the cards open where the story goes on, not at the first stage.
func go_on() -> void:
	if not mission_unlocked(1):
		return
	_set_mission(mini(_front, tuning.missions.size() - 1))
	show_chapter(tuning.missions[cur_mission].id)


func _read(cf: ConfigFile) -> void:
	total_coins = int(cf.get_value("wallet", "coins", 0))
	total_gems = int(cf.get_value("wallet", "gems", 0))
	total_xp = int(cf.get_value("wallet", "xp", 0))
	stars_best = cf.get_value("progress", "stars", {})
	_front = -1
	upgrades = cf.get_value("progress", "upgrades", {})
	rogue_best = int(cf.get_value("progress", "rogue_best", 0))
	owned = cf.get_value("progress", "owned", {})
	skin = cf.get_value("progress", "skin", {})
	_move_skins()
	muted = cf.get_value("settings", "muted", false)
	tutorial_done = cf.get_value("settings", "tutorial_done", false)
	music_on = cf.get_value("settings", "music", true)
	meta.restore(cf.get_value("meta", "state", {}))
	for h in meta.d.heroes:                      # whoever the story has already brought is in the squad
		if h.has("after") and won(h.after):
			meta.s.heroes[h.id] = true
		if owned.erase("hero_" + h.id):          # for a day Grom and Yuki were costumes
			meta.s.heroes[h.id] = true
		if skin.get("hero", "") == "hero_" + h.id:
			skin.erase("hero")
	if muted or not music_on:                    # the old sound button became two volumes
		meta.s.set.music = 0.0
		meta.s.set.sound = 0.0 if muted else meta.s.set.sound
		muted = false
		music_on = true


## Today's tasks, and the season: rewards left in the old one are handed out.
func _new_day() -> void:
	_settle()
	meta.new_day(day, is_owned)
	arena.new_day(day)
	for r in meta.new_season(day):
		grant(r)
	crown()


## The owner of the game has the golden pass of every season and a full purse at each start.
func crown() -> void:
	if admin:
		meta.s.gold = true
		total_coins = maxi(total_coins, int(meta.d.admin.coins))
		total_gems = maxi(total_gems, int(meta.d.admin.gems))


## A skin that an update gave to another weapon goes on being the player's.
func _move_skins() -> void:
	for was: String in tuning.moved_skins:
		var now: String = tuning.moved_skins[was]
		if owned.has(was):
			owned[now] = owned[was]
			owned.erase(was)
		for it: String in skin.keys():
			if skin[it] == was:
				skin.erase(it)
				skin[tuning.skins[now].item] = now


## Forgets everything and starts from the first day.
func wipe() -> void:
	total_coins = 0
	total_gems = 0
	total_xp = 0
	stars_best = {}
	upgrades = {}
	rogue_best = 0
	owned = {}
	skin = {}
	tutorial_done = false
	loadout = (tuning.loadout_default as Array).duplicate()
	meta.restore({})
	_new_day()
	chapter_sel = 0
	card_sel = 0
	apply_settings()
	_apply_hero_skin()
	_write_save()
	mode = "title"


## Puts the settings to work.
func apply_settings() -> void:
	sfx.music_vol = float(meta.s.set.music)
	sfx.sound_vol = float(meta.s.set.sound)
	quality.apply()


func _write_save() -> void:
	crown()
	var cf := cf_of()
	_keep(cf)
	account.changed(cf.encode_to_text())


func _keep(cf: ConfigFile) -> void:
	cf.save(SAVE_PATH)


## The whole progress as text.
func save_text() -> String:
	return cf_of().encode_to_text()


## The whole progress as a file of settings.
func cf_of() -> ConfigFile:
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
	cf.set_value("meta", "state", meta.s)
	return cf


## Pays out a reward {coins, gems, plans, boost, skin, hero}; returns it in words. A hero who is already there pays his price.
func grant(what: Dictionary) -> String:
	var said: Array = []
	if what.has("coins"):
		total_coins += int(what.coins)
		said.append(Words.t("+%d монет") % int(what.coins))
	if what.has("gems"):
		total_gems += int(what.gems)
		said.append(gems_text(int(what.gems)))
	if what.has("skin"):
		if owned.get(what.skin, false):              # a skin won again pays crystals
			return grant({"gems": int(ceil(float(tuning.skins[what.skin].usd) * float(meta.d.shop.again_per_usd)))})
		owned[what.skin] = true
		said.append(Words.t("Скин «%s»") % tuning.skins[what.skin].name)
	if what.has("plans"):
		meta.s.plans += int(what.plans)
		said.append(Words.t("Чертежи: +%d") % int(what.plans))
	if what.has("boost"):
		meta.s.boost += int(what.boost)
		said.append(Words.t("Ускоритель на %d боя") % int(what.boost))
	if what.has("hero"):
		meta.s.heroes[what.hero] = true
		said.append(String(meta.hero(what.hero).name) + Words.t(" в отряде!"))
	_write_save()
	return ", ".join(said)


func level() -> int:
	return level_info(total_xp).level


func is_owned(id: String) -> bool:
	return id == "armor" or BASE_OWNED.has(id) or owned.get(id, false)


## The art id of an item: its equipped skin, or the item itself.
func art_for(item: String) -> String:
	var sk: String = skin.get(item, item)
	return item if tuning.skins.get(sk, {}).has("accent") else sk


## The colour an equipped skin gives to the bright parts of an item; transparent = as drawn.
func accent_for(item: String) -> Color:
	var sk: Dictionary = tuning.skins.get(skin.get(item, ""), {})
	return Color(sk.accent) if sk.has("accent") else Color(0, 0, 0, 0)


## Where a skin is worn: its weapon, or the hero it was sewn for ("hero" = Vesper).
func slot_of(id: String) -> String:
	var sd: Dictionary = tuning.skins[id]
	return sd.get("who", sd.item)


## The costume on the chosen hero, "" = his own clothes.
func costume() -> String:
	return skin.get("hero" if meta.hero().id == "vesper" else meta.hero().id, "")


## Armory card action: unlock a locked weapon, put an owned skin on or off, otherwise upgrade. Skins are bought in the shop.
func armory_act(id: String) -> bool:
	if tuning.skins.has(id):
		var it := slot_of(id)
		if not is_owned(id):
			return false
		if skin.get(it, "") == id:
			skin.erase(it)
		else:
			skin[it] = id
		sfx.play("wear")
		_write_save()
		if tuning.skins[id].item == "hero":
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
	var m := (1.0 + float(tuning.armory.dmg_per_level) * upgrade_level(id)) * (1.0 + 0.25 * int(perks.get("dmg", 0)))
	m *= (1.0 + meta.skill("dmg") / 100.0) * meta.hero_mul("katana" if id == "katana" else "gun")
	return m * (float(meta.d.rage.dmg) if rage_t > 0.0 else 1.0) * (omens.might() if omens != null else 1.0) * (trail.might() if trail != null else 1.0)


func _axis(id: String, n: int) -> float:
	var kind: String = id if meta.d.axes.has(id) else "gun"
	return upgrade_level(id + ("/mag" if n == 1 else "/rate")) * float(meta.d.axes[kind][n].step)


## Rounds in a magazine, rounds carried and seconds between shots with every upgrade counted.
func gun_mag(id: String) -> int:
	return int(round(int(tuning[id].mag) * (1.0 + _axis(id, 1) / 100.0) * (1.0 + trail.v("mag"))))


func gun_ammo(id: String) -> int:
	var a := int(tuning[id].ammo)
	return a if a < 0 else int(round(a * (1.0 + _axis(id, 1) / 100.0) * (1.0 + meta.skill("ammo") / 100.0) * (1.0 + trail.v("mag")) * meta.hero_mul("ammo")))


func gun_rate(id: String) -> float:
	return float(tuning[id].rate) * (1.0 - _axis(id, 2) / 100.0) / (float(meta.d.rage.rate) if rage_t > 0.0 else 1.0) / (1.0 + trail.v("rate"))


func dash_cd_full() -> float:
	return float(tuning.hero.dash_cd) * (1.0 - meta.skill("dash") / 100.0) * meta.hero_mul("dash") * maxf(float(trail.d.dash_min), 1.0 - trail.v("dash"))


## A number of the chosen condition, or `none` when the run has no such condition.
func mod_v(key: String, none: float) -> float:
	return float(meta.d.mods[mod].get(key, none)) if mod != "" else none


## Radius from which the hero picks things up.
func reach() -> float:
	return 0.8 * (1.0 + _axis("armor", 2) / 100.0)


## The wave definition: authored for missions, generated for the endless mode.
func wave_def(n: int) -> Dictionary:
	if game_mode == "timed":                     # who has come further meets worse than walkers
		return made_wave(n + mini(8, maxi(_front, 0) / 40))
	if endless():
		return made_wave(n) if cur_waves.is_empty() else cur_waves[(n - 1) % cur_waves.size()]
	return cur_waves[n - 1]


## Wave n of the endless modes; the monsters of the place join the usual crowd.
func made_wave(n: int) -> Dictionary:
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
	return goal != "waves"


## True where the dead come without a pause: the task is to kill, hold out or collect, so there are no waves to beat off.
func flows() -> bool:
	return endless() and goal != "reach"


## How much of the task is done, 0..1.
func task_done() -> float:
	var n := maxf(1.0, goal_target)
	return clampf({"kills": kills / n, "survive": play_time / n, "collect": stage.got / n}.get(goal, 0.0), 0.0, 1.0)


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
	var c: Array = tuning.armory.costs
	return int(c[mini(upgrade_level(id), c.size() - 1)])


## Locations of the story gone through to the end.
func places_done() -> int:
	return meta.d.chapters.filter(func(c: Dictionary) -> bool: return c.has("missions") and won(c.missions.back())).size()


## How far something with `top` levels can be raised after `done` locations: the last level opens in the last one.
func cap_after(done: int, top: int) -> int:
	var caps: Array = tuning.armory.caps
	return clampi(int(round(float(caps[mini(done, caps.size() - 1)]) * top / float(caps.back()))), 2, top)


## The highest level of a weapon and of the armour that can be bought by now, however full the purse is.
func upgrade_cap() -> int:
	return cap_after(places_done(), int(tuning.armory.max_level))


## The location to finish for the level after `lv` of something with `top` levels, "" when it is open already.
func cap_place(lv: int, top: int) -> String:
	var done := places_done()
	if lv < cap_after(done, top) or lv >= top:
		return ""
	while cap_after(done, top) <= lv:
		done += 1
	return meta.d.chapters.filter(func(c: Dictionary) -> bool: return c.has("missions"))[done - 1].name


## A save from the days when points and levels came too fast: the points are given back to be spent anew, and what was
## paid above the present cap returns as coins.
func _settle() -> void:
	if int(meta.s.econ) >= 2:
		return
	meta.s.econ = 2
	meta.s.skills = {}
	for id in upgrades.keys():
		var big: bool = String(id).begins_with("ab_")
		var costs: Array = gear.d.level.costs if big else tuning.armory.costs
		var cap := cap_after(places_done(), int(gear.d.level.max)) - 1 if big else upgrade_cap()
		while int(upgrades[id]) > cap:
			upgrades[id] = int(upgrades[id]) - 1
			total_coins += int(costs[mini(int(upgrades[id]), costs.size() - 1)])


## A blueprint pays for this upgrade instead of coins: only for the dear ones, so none is wasted.
func by_plan(id: String) -> bool:
	return int(meta.s.plans) > 0 and upgrade_level(id) >= int(tuning.armory.plan_from)


func buy_upgrade(id: String) -> bool:
	if upgrade_level(id) >= upgrade_cap():
		return false
	if by_plan(id):
		meta.s.plans -= 1
	elif total_coins < upgrade_cost(id):
		return false
	else:
		total_coins -= upgrade_cost(id)
	upgrades[id] = upgrade_level(id) + 1
	_write_save()
	return true


func mission_unlocked(i: int) -> bool:
	if _front < 0:                               # the furthest one won; whoever played an older version keeps his place
		_front = 0
		for k in range(tuning.missions.size()):
			if int(stars_best.get(tuning.missions[k].id, 0)) >= 1:
				_front = k + 1
	return i <= _front


## The name under which the stars of a mission are kept.
func star_key(id: String, night: bool = dark) -> String:
	return id + "!" if night else id


## A location can be played as a nightmare once every mission of it is won.
func dark_open(c: Dictionary) -> bool:
	return c.has("missions") and c.missions.all(func(id: String) -> bool: return won(id))


## Can mission `i` be started now, in the nightmare too? There it wants the one before it in the same location.
func can_play(i: int) -> bool:
	if not dark:
		return mission_unlocked(i)
	for c in meta.d.chapters:
		var k: int = c.get("missions", []).find(tuning.missions[i].id)
		if k >= 0:
			return dark_open(c) and (k == 0 or won(star_key(c.missions[k - 1])))
	return false


func _set_mission(i: int) -> void:
	cur_mission = i
	game_mode = "campaign"
	_set_stage(Stage.darker(tuning.missions[i], tuning.nightmare) if dark else tuning.missions[i])


## Prepares the fight a stage describes: of the campaign, of the Tower or of the event.
func _set_stage(m: Dictionary) -> void:
	if m.has("hunt") and not m.has("waves"):    # a stage of the story that only names one of the hunted
		m = m.merged(hunt.stage(m.hunt, [m.get("hp", 1.0), m.get("dmg", 1.0)], 0))
	stage.take(m)
	mod = m.get("mod", "")
	cur_waves = m.get("waves", [])
	goal = m.get("goal", "waves")
	goal_target = int(m.get("target", 0))
	_build_background(m.place, m.get("air", ""))


## Prepares one of the side modes (assets/data/meta.json, modes).
func _set_mode(id: String) -> void:
	game_mode = id
	stage.take({})
	if id == "rogue":                            # src/trail.gd makes its fights
		return
	mod = ""
	cur_waves = []
	goal = "waves"
	goal_target = 0
	var place := ""
	var pick := RandomNumberGenerator.new()
	pick.randomize()
	if id == "coop":
		_set_stage(coop.stage())
		return
	if id in ["tower", "event"]:
		_set_stage(arena.tower_floor(floor_no) if id == "tower" else arena.event_stage(day))
		return
	match id:
		"bosses":
			_set_stage(hunt.stage(hunt_id, strength()))
			return
		"timed":
			goal = "survive"
			goal_target = int(meta.d.timed.target)
			_level_with_story()
			place = meta.d.timed.places[pick.randi() % meta.d.timed.places.size()]
		"escape", "escort":
			goal = "reach"
			goal_target = int(trip().length) + int(trip().step) * mini(mode_level(id) - 1, 8)
			place = trip().places[(mode_level(id) - 1) % trip().places.size()]
		"defend":
			place = meta.d.defend.places[(mode_level(id) - 1) % meta.d.defend.places.size()]
			bg = place
			for n in range(mini(int(meta.d.defend.waves) + mode_level(id) / 3, 8)):
				cur_waves.append(made_wave(n + mini(mode_level(id), 6)))
		"daily":
			var t := trial()
			goal = "kills"
			goal_target = int(meta.d.daily.target)
			_level_with_story()
			mod = t.mod
			place = t.place
	_build_background(place)


## The next step of a mode that gets harder with every win; a stage names its own.
func mode_level(id: String) -> int:
	return int(stage.m.level) if stage.m.has("level") else meta.stat(id) + 1


## The set of rules in force: "escape", "escort" and "defend" are modes of their own and kinds of stages, too.
func rule() -> String:
	return stage.m.get("rule", game_mode)


## Numbers of the journey being played (assets/data/meta.json).
func trip() -> Dictionary:
	return meta.d[rule() if rule() in ["escape", "escort", "ride"] else "escape"]


## Health and damage of everybody on the furthest stage of the story open to this player.
func strength() -> Array:
	mission_unlocked(1)
	var i := mini(_front, tuning.missions.size() - 1)
	var m: Dictionary = tuning.missions[i]
	return [float(m.hp) * Stage.bend(tuning.curve, i, 2), float(m.dmg) * Stage.bend(tuning.curve, i, 1)]


## A side mode as strong as the place in the story: neither a walk for the grown nor a wall for the new.
func _level_with_story(part := 1.0) -> void:
	var s := strength()
	stage.take({"goal": goal, "target": goal_target, "hp": maxf(1.0, s[0] * part), "dmg": maxf(1.0, s[1] * part)})


## Metres left to the plane.
func metres_left() -> int:
	return maxi(0, int(ceil(finish_x() - hero_x)))


## Where the ramp of the plane begins.
func finish_x() -> float:
	return lane - 5.0


## Today's trial and the location of the map it belongs to.
func trial() -> Dictionary:
	var where := {}
	for c in meta.d.chapters:
		for m in tuning.missions:
			if c.get("missions", []).has(m.id):
				where[m.place] = c.id
	return meta.trial(day, where)


## True when the mission `id` has been won (or nothing is asked for).
func won(id: String) -> bool:
	return id == "" or int(stars_best.get(id, 0)) >= 1


func mission_index(id: String) -> int:
	if _index.size() != tuning.missions.size():
		for i in range(tuning.missions.size()):
			_index[tuning.missions[i].id] = i
	return _index.get(id, -1)


## The stage beside which a scene happens, or -1.
func scene_mission(id: String) -> int:
	for h in meta.d.heroes:
		if id == "meet_" + h.id:
			return mission_index(h.get("after", ""))
	return mission_index(id.trim_prefix("after_"))


## Seen again from the book, a scene brings its own place with it.
func scene_place(id: String) -> void:
	var i := scene_mission(id)
	if i >= 0:
		_build_background(tuning.missions[i].place, tuning.missions[i].get("air", ""))


## Shows a scene of assets/data/story.json; `then` is called when it is over.
func play_scene(id: String, then: Callable) -> void:
	scene_id = id
	scene_i = 0
	scene_t = 0.0
	scene_then = then
	mode = "scene"


## The next line of the scene, or its end.
func scene_next(skip := false) -> void:
	scene_i += 1
	scene_t = 0.0
	sfx.play("page", 1.2)
	if skip or scene_i >= meta.story.scenes[scene_id].lines.size():
		meta.s.scenes[scene_id] = true
		if scene_id == "end":
			meta.best("story", 1)
		if scene_id == "dawn":
			meta.best("story2", 1)
		var ends: int = ["after_lab2_20", "after_lab3_20", "after_lab4_20"].find(scene_id)
		if ends >= 0:
			meta.best("story%d" % (ends + 3), 1)
		for h in meta.d.heroes:                      # whoever joins the hero is met in a scene
			if scene_id == "meet_" + h.id:
				meta.s.heroes[h.id] = true
		_write_save()
		scene_then.call()


## From the equipment screen into the fight: the mission's scene first, then the how-to on the first run.
func launch() -> void:
	if game_mode == "coop":                      # from the weapons back into the lobby
		mode = "coop"
		ui.screens.lobby.ready()
		return
	var id: String = tuning.missions[cur_mission].id
	if game_mode == "campaign" and meta.scene_new(id):
		play_scene(id, launch)
	elif tutorial_done:
		set_out()
	else:
		mode = "howto"


## The fight itself, or the map of the expedition.
func set_out() -> void:
	if game_mode == "rogue":
		trail.start()
	else:
		_start_run()


## Leaves the results: the scene that follows a won mission, then the screen asked for.
func leave_results(next: bool) -> void:
	var then := func() -> void:
		if game_mode == "coop":                      # the lobby waits, on the screen or behind the map
			mode = "map" if next else "coop"
			return
		if game_mode == "campaign" and next and cur_mission + 1 < tuning.missions.size() and can_play(cur_mission + 1):
			_set_mission(cur_mission + 1)
			mod = ""
			mode = "loadout"
		else:
			mode = "map" if next else "missions"
			if game_mode == "tower" and not next:
				ui.screens.spire.open()
				return
			if game_mode == "bosses" and not next:
				ui.screens.board.open()
				return
		show_chapter(tuning.missions[cur_mission].id)
	var id: String = meta.story.after.get(coop.mission() if game_mode == "coop" else tuning.missions[cur_mission].id, "")
	if (game_mode == "campaign" or game_mode == "coop" and id != "") and result.get("win", false) and meta.scene_new(id):
		play_scene(id, then)
	else:
		then.call()


## Points the map at the location of a mission.
func show_chapter(id: String) -> void:
	if game_mode != "campaign":
		return
	for c in range(meta.d.chapters.size()):
		var k: int = meta.d.chapters[c].get("missions", []).find(id)
		if k >= 0:
			chapter_sel = c
			card_sel = k


## Pay of a run: condition, privilege, booster.
func _bonus() -> float:
	return (1.0 + mod_v("reward", 0.0)) * (float(meta.d.vip.mult) if meta.vip(day) else 1.0) * (float(meta.d.boost.mult) if boosted else 1.0)


## The side modes end here: records, rewards, and three lines for the results screen.
func _finish_mode(win: bool) -> void:
	var g := int(coins * float(tuning.rogue.coin_frac))
	var extra := 0
	var head := Words.t("ТЫ ПАЛ")
	var line := ""
	var rec := ""
	var shared := game_mode == "coop"
	match coop.what if shared else game_mode:
		"story":
			var id := coop.mission()
			head = Words.t("МИССИЯ ПРОЙДЕНА") if win else Words.t("ВРЕМЯ ВЫШЛО") if stage.late else head
			line = String(coop.about().name)
			g = coins if win else int(coins * float(tuning.death_coin_frac))
			rec = Words.t("Упал друг? Встань рядом, и он поднимется") if not win else ""
			if win and not won(id):
				stars_best[id] = 1
				_front = -1
				extra = int(tuning.stars.gems)
				rec = Words.t("Миссия засчитана каждому из вас")
		"rogue":
			g = coins
			head = Words.t("ТЫ ВЫБРАЛСЯ!") if win else head
			rogue_best = maxi(rogue_best, wave)
			meta.best("rogue", wave)
			meta.note("wave", wave, day)
			line = Words.t("Кругов пройдено: %d, волн отбито: %d") % [trail.last.circles, wave]
			rec = Words.t("Рекорд: волна %d") % rogue_best
		"bosses":
			if shared:
				head = Words.t("КОРОЛИ ПАЛИ") if win else head
				line = Words.t("Схваток выиграно: %d из %d") % [wave if win else maxi(0, wave - 1), cur_waves.size()]
			else:
				var paid := _pay_hunt(win)
				g += int(paid.coins)
				extra = int(paid.gems)
				head = Words.t("ЦЕЛЬ УНИЧТОЖЕНА") if win else head
				line = String(paid.line)
				rec = String(paid.rec)
		"timed":
			head = Words.t("ВРЕМЯ ВЫШЛО") if win else head
			g = int(coins * float(meta.d.timed.coin_frac))
			if not shared:                       # the tables are for those who did it alone
				meta.best("timed", kills)
				meta.note("timed", kills, day)
			line = Words.t("Убито за бой: %d") % kills
			rec = Words.t("Рекорд: %d") % meta.stat("timed")
		"daily":
			head = Words.t("ИСПЫТАНИЕ ПРОЙДЕНО") if win else head
			line = Words.t("Условие: %s") % String(meta.d.mods[mod].name).to_lower()
			rec = Words.t("Попробуй ещё раз: награда ждёт до полуночи")
			if win:
				rec = Words.t("Награда дня уже получена")
				if int(meta.s.daily_day) < day:
					meta.s.daily_day = day
					g += int(meta.d.daily.coins)
					extra = int(meta.d.daily.gems)
					rec = Words.t("Награда дня: +%d монет и +%d кр.") % [int(meta.d.daily.coins), extra]
		"tower":
			var n: int = coop.level if shared else floor_no
			g = int(coins * float(tuning.death_coin_frac)) if not win else coins
			head = Words.t("ЭТАЖ %d ПРОЙДЕН") % n if win else Words.t("ВРЕМЯ ВЫШЛО") if stage.late else head
			line = Words.t("Башня, этаж %d") % n
			rec = Words.t("Рекорд: этаж %d") % int(meta.s.tower)
			if win and n > int(meta.s.tower) - 5:          # the low ones are too easy for the task of the day
				meta.add("floors")
			if win and n == int(meta.s.tower) + 1:
				var pay := arena.tower_pay(n)
				meta.s.tower = n
				meta.best("tower", n)
				g += int(pay.coins)
				extra = int(pay.gems)
				meta.s.plans += int(pay.plans)
				rec = Words.t("Башня покорена! +%d монет и +%d кр.") % [int(pay.coins), extra] if n == arena.top() else Words.t("Награда этажа: +%d монет и +%d кр.") % [int(pay.coins), extra]
		"event":
			var pts := arena.event_points(kills, best_combo, stage.crowned)
			g = int(coins * float(arena.d.event.coin_frac))
			meta.add("events")
			head = Words.t("СОБЫТИЕ ПРОЙДЕНО") if win else head
			line = Words.t("Очки: +%d, всего за неделю %d") % [pts, int(meta.s.event_pts) + pts]
			var won_now: Array = []
			for r in arena.event_add(pts):
				won_now.append(grant(r))
			var next := arena.event_next()
			rec = Words.t("Награда: %s") % ", ".join(won_now) if not won_now.is_empty() else (Words.t("До награды осталось: %d") % (int(next.at) - int(meta.s.event_pts)) if not next.is_empty() else Words.t("Все награды недели получены"))
		"horde":
			var many: int = coop.crew().size()
			head = [Words.t("ТЫ ВЫЖИЛ!"), Words.t("ОБА ВЫЖИЛИ!"), Words.t("ВСЕ ВЫЖИЛИ!")][mini(many, 2)] if win else [Words.t("ТЫ ПАЛ"), Words.t("ОБА ПАЛИ"), Words.t("ВСЕ ПАЛИ")][mini(many, 2)]
			line = Words.t("Уровень %d пройден") % coop.level if win else Words.t("Волна %d из %d") % [wave, cur_waves.size()]
			rec = Words.t("Упал друг? Встань рядом, и он поднимется") if not win else ""
			if win:
				g += int(meta.d.coop.coins) + 25 * mini(coop.level, 12)
				extra = int(meta.d.coop.gems) if meta.first_win("coop", day) else 0
				meta.best("coop", maxi(coop.level, meta.stat("coop")))
				rec = Words.t("Первая победа дня: +%d кр.") % extra if extra > 0 else Words.t("Дальше будет труднее")
		"escape", "escort", "defend":
			var lv := mode_level(game_mode)
			var words: Dictionary = {"escape": [Words.t("СПАСЁН!"), Words.t("Осталось пройти: %d м") % metres_left()], "escort": [Words.t("ОБА СПАСЕНЫ!"), Words.t("Осталось пройти: %d м") % metres_left()], "defend": [Words.t("ЛАГЕРЬ УСТОЯЛ!"), Words.t("Волна %d из %d") % [wave, cur_waves.size()]]}
			var lost := Words.t("АЛИСА ПОГИБЛА") if not friend.is_empty() and friend.hp <= 0.0 else (Words.t("ЛАГЕРЬ ПАЛ") if not camp.is_empty() and camp.hp <= 0.0 else head)
			head = words[game_mode][0] if win else lost
			line = Words.t("Уровень %d пройден") % lv if win else words[game_mode][1]
			rec = Words.t("Следующий будет труднее") if win else Words.t("Уровень %d") % lv
			if win:
				g += int(meta.d[game_mode].coins) + 20 * mini(lv, 10)
				extra = int(meta.d[game_mode].gems) if meta.first_win(game_mode, day) else 0
				meta.best(game_mode, lv)
				rec = Words.t("Первая победа дня: +%d кр. Дальше уровень %d") % [extra, lv + 1] if extra > 0 else Words.t("Дальше уровень %d") % (lv + 1)
	if shared and win and coop.what != "horde":
		meta.add("shared")
		if meta.first_win("coop", day):
			extra += int(meta.d.coop.gems)
			rec = Words.t("Первая победа дня: +%d кр.") % int(meta.d.coop.gems)
	g = int(g * _bonus())
	gems += extra
	total_coins += g
	total_gems += gems
	var xr := _grant_xp(int((kills * int(tuning.xp.per_kill) + wave * int(tuning.xp.per_kill) * 3) * _bonus()))
	result = {"win": win, "rogue": true, "wave": wave, "gain": g, "gems": gems, "xp": xr.xp, "level_up": xr.ups, "head": head, "line": line, "rec": rec}
	if game_mode == "coop" and coop.active():
		result.tally = coop.tally
		result.table = coop.table()
	coop.finish()
	_write_save()
	if game_mode in ["rogue", "timed", "tower"] or shared and coop.what == "tower":
		account.ask_ranks()
	sfx.play("win" if win else "lose")
	mode = "win" if win else "over"
	end_t = 0.0


## What the hunt brings: the bounty, more for every part torn off, and a trophy for the first victory.
func _pay_hunt(win: bool) -> Dictionary:
	var id := String(hunt.b.id)
	var torn := hunt.torn()
	if not win:
		var left := clampf(float(hunt.e.hp) / float(hunt.e.hpmax), 0.0, 1.0) if not hunt.e.is_empty() else 1.0
		return {"coins": int(float(hunt.bounty(id).coins) * float(hunt.d["try"]) * (1.0 - left)), "gems": 0, "line": Words.t("У него осталось %d%% здоровья") % ceili(left * 100.0), "rec": Words.t("Частей тела сломано: %d из %d") % [torn, hunt.PARTS.size()]}
	var pay := hunt.bounty(id, torn)
	var first := hunt.beaten(id) == 0
	meta.s.hunt[id] = mini(hunt.beaten(id) + 1, int(hunt.d.ranks))
	meta.s.plans += int(pay.plans)
	meta.best("hunt", hunt.d.bosses.filter(func(q: Dictionary) -> bool: return hunt.beaten(q.id) > 0).size())
	if not hunt.kind in ["boss", "third"]:
		meta.add("bosses")
	pay.line = Words.t("Награда за голову: +%d монет") % int(pay.coins)
	pay.rec = Words.t("Трофей: %s. Урон в охоте +%d%%") % [hunt.b.trophy, int(hunt.d.trophy)] if first else Words.t("Частей тела сломано: %d из %d") % [torn, hunt.PARTS.size()]
	return pay


## Closes a run: stars by three conditions, coins into the saved wallet.
func _finish(win: bool) -> void:
	if game_mode == "rogue" and trail.fought(win):
		return
	boosted = int(meta.s.boost) > 0
	if boosted:
		meta.s.boost -= 1
	meta.add("runs")
	meta.best("combo", best_combo)
	if win:
		meta.add("wins")
	if game_mode != "campaign":
		_finish_mode(win)
		return
	var st: Dictionary = tuning.stars
	var hp_ok := win and hp >= hp_max * float(st.hp_frac)
	var combo_ok := win and best_combo >= int(st.combo)
	var n := (1 if win else 0) + (1 if hp_ok else 0) + (1 if combo_ok else 0)
	var gain := coins if win else int(coins * float(tuning.death_coin_frac))
	gain = int(gain * _bonus() * (float(tuning.nightmare.coins) if dark else 1.0))
	total_coins += gain
	var xw := (int(tuning.xp.win_bonus) + n * int(tuning.xp.per_star)) if win else 0
	var xr := _grant_xp(int((kills * int(tuning.xp.per_kill) + xw) * _bonus()))
	var id: String = tuning.missions[cur_mission].id
	id = star_key(id)
	gems += maxi(0, n - int(stars_best.get(id, 0))) * int(st.gems)      # every new star brings crystals
	total_gems += gems
	stars_best[id] = maxi(n, int(stars_best.get(id, 0)))
	_front = -1
	var sum := 0
	for k in stars_best:
		sum += int(stars_best[k])
	meta.best("stars", sum)
	_write_save()
	sfx.play("win" if win else "lose")
	if xr.ups > 0:
		sfx.later(1.6, "level")
	for k in range(3):                           # as the stars come up on the screen
		if [win, hp_ok, combo_ok][k]:
			sfx.later(0.42 + k * 0.3, "star", 0.9 + 0.14 * k)
	result = {"win": win, "stars": n, "gain": gain, "gems": gems, "xp": xr.xp, "level_up": xr.ups, "hp_ok": hp_ok, "combo_ok": combo_ok}
	mode = "win" if win else "over"
	end_t = 0.0


func _load_tuning() -> Dictionary:
	var f := FileAccess.open(TUNING_PATH, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text()) if f else null
	if typeof(data) != TYPE_DICTIONARY:
		push_error("tuning.json missing or invalid")
		return {}
	data.missions = JSON.parse_string(FileAccess.get_file_as_string(CAMPAIGN_PATH)).stages
	return Words.tell(data)


## Changes the language at once, one of Words.ALL. Only in the menus: a fight keeps the data it began with.
func speak(what: String) -> void:
	Words.speak(what)
	tuning = _load_tuning()
	stage.take({})
	meta.read_words()
	arena.read_words()
	hunt.read_words()
	trail.read_words()
	gear.read_words()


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
	for i in range(2):
		air.append(Weather.new())
		air[i].near = i == 1
	bg_layer.add_child(air[0])
	near_layer = CanvasLayer.new()
	near_layer.layer = 0
	add_child(near_layer)
	near_layer.add_child(air[1])
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = CAM_SIZE
	cam.position = Vector3(cam_half_w(), CAM_Y, 14.0)
	cam.current = true
	add_child(cam)
	hero = _make_hero()
	add_child(hero)


var hero_px := 0.0
var quality: Quality
var _shown := true             # this step is the last one before the picture is drawn
var _owed := 0.0               # s of movement the bodies have not shown yet
var curtain := OS.has_feature("web") or OS.has_feature("mobile")   # elsewhere the disk is quick enough
var _drawn := 0
var load_all := 0                # pictures the coming fight waits for; 0 when it runs
var load_wait := 0
var load_t := 0.0               # how long the curtain has been down
var shaders_built := false
var _tests: Array[MeshInstance3D] = []
var _tick := 0
var _index := {}                 # mission id -> its number
var hero_inv := 0.0


## Builds the 3D place of a mission (assets/data/world.json) behind the lane.
func _build_background(place: String, sky := "") -> void:
	bg = place
	_sky = sky
	if bg_pic != null:
		if bg_pic.car != null:
			bg_pic.car.queue_free()
		bg_pic.queue_free()
	if front != null:
		front.queue_free()
		front = null
	if alive != null:
		alive.queue_free()
		alive = null
	bg_pic = Place3D.new()
	lane = royale.wide() if game_mode == "royale" else goal_target + 8.0 if goal == "reach" else WORLD_W
	bg_pic.right = lane + 14.0
	bg_layer.add_child(bg_pic)
	bg_layer.move_child(bg_pic, 0)
	for a in air:
		a.set_kind(sky)
	bg_pic.snow = float(air[0].spec.get("snow", 0.0))
	if rule() == "ride":
		bg_pic.exit_x = finish_x()
	if game_mode == "royale":
		bg_pic.deep = Foreground.spec().places.get(place, {})
	bg_pic.setup(place)
	if game_mode == "royale":
		front = Foreground.new()
		front.main = self
		near_layer.add_child(front)
		front.setup(place, lane, royale.d.places[royale.place].exits.map(func(e: Array) -> float: return float(e[1])) if royale.d.places.has(royale.place) else [])
		if Alive.has(royale.place):
			alive = Alive.new()
			alive.main = self
			alive.bg = bg_pic
			bg_layer.add_child(alive)
			bg_layer.move_child(alive, 1)
			alive.setup(royale.place)
	if bg_pic.car != null:
		near_layer.add_child(bg_pic.car)
		near_layer.move_child(bg_pic.car, 0)
	bg_pic.modulate = Color.WHITE.lerp(Color(String(air[0].spec.get("tint", "#ffffff"))), float(Place3D.places()[place].get("air", 1.0)))
	bg_layer.move_child(air[0], -1)
	if quality != null:
		bg_pic.set_quality(quality.now())
		if alive != null:
			alive.set_quality(quality.now())
	bg_pic.heard.connect(func(what: String) -> void: sfx.play(what))


## Lines the canvases up with the camera and picks the living picture of the current screen.
func _place_pictures() -> void:
	var vs := get_viewport().get_visible_rect().size
	if bg_pic.car != null:
		bg_pic.car.walker = hero_x
	bg_pic.look(cam.position.x, cam.position.y)
	fxl.follow(cam.position.x, cam.position.y, cam.size)
	for a in air:
		a.cam_x = cam.position.x
	var key := ""
	if mode in MENUS and mode != "scene":
		key = {"title": "title", "map": meta.d.acts[int(ui.screens.spot().act) - 1].get("pic", "map"), "trail": "map"}.get(mode, "hideout")
	if mode == "settings" and ui.screens.back_to == "pause":
		key = ""
	if key != "" and not menu_pics.has(key):
		menu_pics[key] = LivingPicture.new()
		menu_layer.add_child(menu_pics[key])
		menu_pics[key].setup(key)
		if menu_pics[key].cfg.has("scene"):
			title = TitleScene.new()
			menu_pics[key].add_child(title)
			title.setup(menu_pics[key].cfg.scene)
			title.heard.connect(func(what: String) -> void: sfx.play(what) if what == "thunder" else null)
	for n in menu_pics:
		var pic: LivingPicture = menu_pics[n]
		pic.visible = n == key
		if n != key:
			continue
		pic.scale = Vector2.ONE * maxf(vs.x / pic.size.x, vs.y / pic.size.y)      # the whole phone, edge to edge
		pic.position = (vs - pic.size * pic.scale) * 0.5
		if key == "title":
			if vs.x / pic.scale.x < 1090.0:            # a tablet: the hunter and the whole logo stay in sight
				pic.scale = Vector2.ONE * vs.x / 1090.0
				pic.position = Vector2(-112.0 * pic.scale.x, 0.0)
				pic.set_side(0.0, maxf(0.0, vs.y / pic.scale.y - pic.size.y) + 1.0)
			var play: Rect2 = ui.screens.PLAY
			title.button = Rect2((ui._at + play.position * ui._k - pic.position) / pic.scale, play.size * ui._k / pic.scale)
			if quality != null:
				title.thrift = 1.0 - float(quality.now().air)
		if mode == "map":                            # every act sees the map in its own light, the twin city in a mirror
			var act: Dictionary = meta.d.acts[int(ui.screens.spot().act) - 1]
			pic.light(Color(String(act.tint)))
			if act.get("flip", false):
				pic.position.x += pic.size.x * pic.scale.x
				pic.scale.x = -pic.scale.x
	bg_pic.visible = key == ""
	for a in air:
		a.visible = key == "" and not a.spec.is_empty()
	hero.visible = not mode in ["scene", "loadout", "howto"] and not gear.riding()
	fxl.visible = key == ""


## The enemies that the coming run can send.
func _run_kinds() -> Array:
	if game_mode == "royale":
		return royale.kinds()
	var kinds := {}
	if cur_waves.is_empty():             # endless waves are made up as they come
		for k in ["walker", "sieve", "runner", "spitter", "krasnukh", "hooded", "boss"] + tuning.rogue.locals.get(bg, []):
			kinds[k] = true
	else:
		for w in cur_waves:
			kinds.merge(w)
	if goal == "reach":
		for step in trip().crowd:
			for k in step:
				kinds[k] = true
	if rule() == "escort":
		kinds["survivor"] = true
	if kinds.erase("foe"):
		kinds[stage.m.foe] = true
	if kinds.has("third"):
		kinds["hound"] = true
	if stage.m.has("hunt"):
		kinds["walker"] = true
	for k in kinds.keys():
		for way in ["hatch", "split"]:
			if tuning.has(k) and tuning[k].has(way):
				kinds[tuning[k][way]] = true
	return kinds.keys()


## The body the boss of this fight wears, "" for the one of his kind (tools/boss_bodies.py): that of the stage, elsewhere one of
## those he has met, another one after every win.
func boss_body(kind: String, marked := false) -> String:
	var own := String(stage.m.get("body", ""))
	if own != "":
		return own if marked or kind == "boss" else ""
	if kind != "boss" or stage.m.has("mission") or hunt.on():
		return ""
	var met: Array = tuning.missions.filter(func(m: Dictionary) -> bool: return m.has("body") and not m.has("foe") and (won(m.id) or String(m.id).get_slice("_", 0) in ["metro", "cemetery", "city", "drain"])).map(func(m: Dictionary) -> String: return m.body)
	return "" if met.is_empty() else met[posmod(hash(game_mode) + meta.stat(game_mode) + day, met.size())]


## The pictures of the coming enemies: their kinds and the body of the boss.
func _run_looks() -> Array:
	var kinds := _run_kinds()
	for b in [boss_body("boss") if kinds.has("boss") else "", boss_body("", true)]:
		if b != "":
			kinds.append(b)
	return kinds


## Swaps the hero for the equipped colour skin (or the default look).
func _apply_hero_skin() -> void:
	var old := hero
	gun = null
	hero = _make_hero()
	add_child(hero)
	old.queue_free()


func _make_hero() -> Node3D:
	var who: Dictionary = meta.hero()
	var sk := costume()
	var sd: Dictionary = tuning.skins.get(sk, {})
	var root := Node3D.new()
	gun = HeroCast.new()
	gun.setup(packs.look(String(sd.get("look", "")), who.look), float(tuning.hero.height) * float(who.tall), Color(sd.dye) if sd.has("dye") else Color(0, 0, 0, 0))
	root.add_child(gun)
	_add_shadow(root, float(tuning.hero.height) * 0.5)
	return root


# ---------------------------------------------------------------- run control
## Pictures the fight will want besides the enemies: the hero with every weapon he carries, and the materials of effects.
func _run_things() -> Array:
	var list: Array = gun.sheets_for(loadout.map(func(w: String) -> String: return art_for(w)).filter(func(a: String) -> bool: return a != ""), game_mode == "royale") if gun != null else []
	sfx.ready_for(loadout.map(func(w: String) -> String: return String(Shots.style(skin.get(w, w)).get("voice", ""))))
	for f in ["mist", "bits", "ice", "lava", "volt", "crystal"]:
		list.append(Shots.DIR + f + ".webp")
	return list


## Name of the place and what is asked of the player, for the curtain.
func place_title() -> String:
	if game_mode == "campaign":
		return String(stage.m.get("name", ""))
	return String(meta.d.modes[game_mode].name) if meta.d.modes.has(game_mode) else ""


func task_text() -> String:
	return Stage.task(stage.m) if game_mode == "campaign" or stage.m.has("hunt") else ""


func _start_run() -> void:
	EnemyCast.adult = adult()
	fxl.adult = adult()
	HeroCast.keep_only([gun.look_id])
	ui.free_pictures()
	EnemyCast.expect(_run_looks())
	EnemyCast.also(_run_things())
	load_all = EnemyCast.left() + 1 if curtain else 0
	load_wait = 3
	load_t = 0.0
	if not curtain:
		while EnemyCast.warm():
			pass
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
	blasts.clear()
	shots.clear()
	elements.clear()
	gear.clear()
	web_t = 0.0
	pull_v = 0.0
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
			ammo[g] = gun_ammo(g)
			clip[g] = gun_mag(g) if ammo[g] < 0 else mini(gun_mag(g), ammo[g])
	sel = "pistol"
	for g in HELD:
		if loadout.has(g):
			sel = g
			break
	grenades = int(tuning.grenade.start) + int(_axis("grenade", 1)) if loadout.has("grenade") else 0
	cryos = int(tuning.cryo.start) if loadout.has("cryo") else 0
	slash_cd = 0.0
	if ui != null:
		ui.consume("tap")
		ui.tap_sound = false
	var th: Dictionary = tuning.hero
	perks.clear()
	hp_max = float(th.hp_max) + float(tuning.armory.hp_per_level) * upgrade_level("armor") + meta.skill("hp")
	hp_max = maxf(1.0, round(hp_max * meta.hero_mul("hp") * mod_v("hp", 1.0) * maxf(0.3, 1.0 + trail.v("hp"))))
	hp = hp_max * (trail.health() if game_mode == "rogue" else 1.0)
	rage = 0.0
	rage_t = 0.0
	calm_t = 0.0
	risen = false
	fall_t = 0.0
	radio_t = 0.0
	gun.stand_up(true)
	gun.helping = false
	gun.bitten = false
	hero_x = 5.0
	hero_face = 1
	stage.begin()
	coop.begin()
	left_edge = -CAM_OVER
	elements.place_barrels()
	omens.begin(cur_mission / 120 + 1)
	moves.begin()
	hunt.begin()
	lean = 1.0
	lift_t = -1.0
	trip_t = 2.5
	trip_next = 18.0
	ride_car = 0
	bg_pic.go = 1.0
	if bg_pic.car != null:
		bg_pic.car.open = 0.0
	hero.visible = true
	_place_guests()
	inv = 0.0
	dash_t = 0.0
	dash_cd = 0.0
	fire_cd = 0.0
	wave = 0
	queue.clear()
	tide = {"k": "stream", "t": rng.randf_range(tuning.flow.stream.time[0], tuning.flow.stream.time[1]), "age": 0.0, "n": 0, "last": false}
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
	if seed_run != 0:
		rng.seed = seed_run
	else:
		rng.randomize()
	hero_px = hero_x
	cam.position.x = cam_goal()                  # no run starts with the picture sliding in


## The masters of the last waves: one at a time, with a bar of their own.
func is_boss(kind: String) -> bool:
	return kind == "foe" or hunt != null and hunt.kind == kind or tuning[kind].get("boss", false)


## The giants: they hardly budge, fall heavily and drop more.
func is_big(kind: String) -> bool:
	return is_boss(kind) or tuning[kind].get("big", false)


func _wave_queue(n: int) -> Array:
	var q: Array = []
	var def: Dictionary = wave_def(n)
	for kind in def:
		var many := int(def[kind])
		if not is_boss(kind):
			many = int(ceil(many * mod_v("count", 1.0)))
		if game_mode == "coop" and not is_boss(kind):
			many = int(ceil(many * coop.count()))
		for i in many:
			q.append(kind)
	if n > 1 or endless():                       # a mixed crowd; the big one comes last
		for i in range(q.size() - 1, 0, -1):
			var j := rng.randi() % (i + 1)
			var t = q[i]
			q[i] = q[j]
			q[j] = t
		for k in q.filter(is_boss):
			q.erase(k)
			q.push_front(k)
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
	node.set_meta("shadow", q)
	node.add_child(q)


## Where the camera wants to be for the hero's place.
func cam_goal() -> float:
	var ahead := 2.2 if goal == "reach" else (1.5 if not camp.is_empty() else 0.0)      # the way matters more than what is behind
	if game_mode == "royale":
		return clampf(hero_x + hero_face * 1.4, cam_half_w() + left_edge, lane - cam_half_w() + CAM_OVER)
	if hunt.on():                                # both of them in one picture
		ahead = hunt.look()
	if lift_t >= 0.0 and rule() != "ride":       # the picture follows the plane a little way
		return hero_x + ahead + minf(5.0, 2.0 + plane_at().x * 0.6)
	return clampf(hero_x + ahead, cam_half_w() + left_edge, lane - cam_half_w() + CAM_OVER)


## A point past the edge of the picture, wherever the hero stands: the view is taken both as it is
## and as it will be once the camera has caught up, and the whole width of the body stays outside.
func off_screen(left: bool, height: float) -> float:
	var eyes := [cam.position.x, cam_goal()] + coop.eyes()
	var out := cam_half_w() + maxf(1.8, height * 0.55)
	if edge_gap(left) < 4.0:                     # at the edge of the map nobody jumps out right beside him
		out += 1.6
	return eyes.min() - out if left else eyes.max() + out


## How far the hero stands from the left or right end of the world.
func edge_gap(left: bool) -> float:
	return hero_x - left_edge if left else lane + CAM_OVER - hero_x


func in_view(x: float) -> bool:
	return absf(x - cam.position.x) < cam_half_w() - 0.7 or coop.eyes().any(func(eye: float) -> bool: return absf(x - eye) < cam_half_w() - 0.7)


func _spawn(kind: String) -> void:
	if hunt.on() and kind == hunt.kind and hunt.e.is_empty():
		hunt.enter()
		return
	var marked := kind == "foe"
	if marked:
		kind = stage.m.foe
	var left := rng.randf() < 0.5
	if edge_gap(left) < 4.0 and rng.randf() < 0.7:   # with his back to the wall they come mostly from the front
		left = not left
	if not camp.is_empty():
		left = false                             # behind the camp there is only the river
	elif goal == "reach":
		left = rng.randf() < float(trip().behind)
	var d: Dictionary = tuning[kind]
	var x := off_screen(left, float(d.height))
	var tone := Color.WHITE
	var hmul := 1.0 + (float(tuning.rogue.hp_growth) * (wave - 1) if endless() else 0.0)
	if not stage.m.is_empty():
		hmul = stage.hp(wave)
	elif game_mode in ["escape", "escort", "defend"]:
		hmul = 1.0 + 0.08 * mini(mode_level(game_mode) - 1, 15)
	var h: float = float(d.height)
	if is_boss(kind):
		if not stage.m.is_empty():
			hmul *= float(stage.m.get("boss_hp", 1.0))
		elif game_mode == "defend":
			hmul *= 0.7
		buzz(80)
		sfx.play("horn")
		if kind == "boss":
			_bark("boss", true)
		else:
			sfx.play("void")
			_floater(x, 5.0, Words.t(d.name), Color(0.9, 0.55, 1.0))
	elif kind == "walker":                       # no two of the crowd look quite the same
		h *= rng.randf_range(0.93, 1.07)
		tone = Color.from_hsv(rng.randf_range(0.0, 1.0), rng.randf_range(0.0, 0.14), rng.randf_range(0.88, 1.0))
	if air[0].spec.has("crowd"):                 # the frost shows on them
		tone *= Color(String(air[0].spec.crowd))
	if marked:
		h *= float(tuning.champions.marked_height)
		buzz(80)
		sfx.play("roar", 1.15)
		_floater(x, 4.4, Words.t(stage.m.boss_name), Color(1.0, 0.75, 0.3))
	var e := _put_enemy(kind, x, h, tone, float(d.hp) * hmul, boss_body(kind, marked) if marked or kind == "boss" else "")
	if not stage.m.is_empty():
		stage.crown(e, marked)
		if e.get("trait", "") != "":
			e.node.scale.y = float(tuning.champions.height)
	coop.spawned(e, h)


## Stands an enemy on the lane; `body` names other pictures than those of its kind.
func _put_enemy(kind: String, x: float, h: float, tone: Color, life: float, body := "") -> Dictionary:
	var rig := EnemyCast.new()
	if not EnemyCast.data().has(body) or not ResourceLoader.exists(EnemyCast.file(body, "act")):
		body = ""
	rig.setup(kind if body == "" else body, h)
	rig.set_tint(tone)
	rig.phase = rng.randf()
	rig.clock = rng.randf() * 10.0
	_add_shadow(rig, float(tuning[kind].get("height", 2.4)) * 0.55)
	add_child(rig)
	enemies.append({"node": rig, "px": x, "z": -0.05 - rng.randf() * 0.3, "atk": 0.0, "moving": false, "x": x, "hp": life, "hpmax": life, "cd": 1.0 + rng.randf(),
		"face": 1, "flash": 0.0, "tone": tone, "lit": 0.0, "slam": 0.0, "tele": null, "phase2": false, "spot": 0.0, "feed": false, "kind": kind, "seed": rng.randf() * 10.0, "body": body,
		"burn": 0.0, "ice": 0.0, "zap": 0.0, "lick": 0.0, "look": "", "coat_t": 0.0, "hop": 0.0, "bit": false, "turn": 0, "volley": 0, "volley_t": 0.0})
	return enemies.back()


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
## The game moves with the picture, whatever the phone's refresh rate; a long frame is cut into short steps.
func _process(dt: float) -> void:
	if _drawn < 3 and OS.has_feature("web"):      # the page takes its own loading picture away once ours is on the screen
		_drawn += 1
		if _drawn == 3:
			JavaScriptBridge.eval("window.__ready && window.__ready()", true)
	dt = minf(dt, 0.1)
	var n := ceili(dt * 45.0)
	for i in range(n):
		_shown = i == n - 1
		step(dt / n)


## The later parts of the game this fight cannot do without.
func _parts() -> Array:
	var out: Array = royale.parts(true) if game_mode == "royale" else Packs.of_fight(bg) + Packs.of_foes(_run_looks())
	if hunt.on() and hunt.vast() and Packs.data().art.has("titan"):
		out.append("titan")
	var dress := Packs.of_look(String(tuning.skins.get(costume(), {}).get("look", "")))
	return out if dress == "" else out + [dress]


## A part has arrived: what stood in for it goes.
func _pack_came(_key: String) -> void:
	var fighting := mode in ["play", "pause", "perk"] and not loading()
	if bg_pic.shown != bg and Packs.of_fight(bg).all(func(k: String) -> bool: return Packs.has(k)):
		_build_background(bg, _sky)
	if not fighting and packs.missing(_parts()).is_empty():
		_apply_hero_skin()
		if loading() and game_mode != "coop":
			_start_run()


## True while the pictures of the coming fight are being unpacked behind the curtain.
func loading() -> bool:
	return mode == "play" and load_all > 0


## 0..1: how much of them is there.
func load_share() -> float:
	if not packs.missing(_parts()).is_empty():
		return packs.share(_parts())
	return minf(1.0 - float(EnemyCast.left()) / maxf(1.0, load_all), load_t / float(Quality.data().curtain))


## Unpacks for a sixtieth of a second, then lets the curtain be drawn. The shaders of shots and blades are built here too.
func _load_step(dt: float) -> void:
	if not packs.missing(_parts()).is_empty():
		return
	load_t += dt
	var t := Time.get_ticks_msec()
	while EnemyCast.left() > 0 and Time.get_ticks_msec() - t < 16:
		EnemyCast.warm()
	if EnemyCast.left() > 0 or load_t < float(Quality.data().curtain):
		return
	if load_wait == 3:
		_shader_test(true)
	load_wait -= 1
	if load_wait <= 0:
		_shader_test(false)
		load_all = 0


## Shows one tiny body of every kind of material behind the curtain: the browser builds a shader when it is first drawn.
func _shader_test(on: bool) -> void:
	for n in _tests:
		n.queue_free()
	_tests.clear()
	if not on or shaders_built:
		return
	shaders_built = true
	var s: Dictionary = Shots.style("katana_blood")
	var ball := MeshInstance3D.new()
	ball.mesh = Shots.mesh("orb")
	ball.material_override = Shots.material("ice", Color.WHITE)
	_tests.append(ball)
	if s.has("arc"):
		_tests.append(Shots.arc(s, 1.0, true))
	for n in _tests:
		add_child(n)
		n.position = Vector3(cam.position.x, cam.position.y, 0.5)
		n.scale = Vector3.ONE * 0.02


## One step of the game, `dt` seconds.
func step(dt: float) -> void:
	_tick += 1
	if loading():
		_load_step(dt)
		_sync_nodes(dt)
		return
	if ui.tap_sound:
		ui.tap_sound = false
		if mode != "play":
			sfx.play("click")
	_sound_scene()
	if mode in MENUS and _tick % 60 == 0 and meta.today() > day:
		day = meta.today()                        # the night came while a menu was open
		_new_day()
	if mode == "pause":
		if game_mode == "royale":                 # the match does not wait
			royale.step(dt)
			_sync_nodes(dt)
		_pause_update()
		return
	if mode == "howto":
		if ui.consume("ok"):
			var again: bool = ui.screens.how_back    # opened from the settings
			ui.screens.how_back = false
			tutorial_done = true
			_write_save()
			if again:
				mode = "settings"
			else:
				set_out()
		return
	if mode in MENUS or mode in ["loadout", "perk"]:
		scene_t += dt
		if mode != _heard and mode != "scene":
			sfx.play("page")
		_heard = mode
		if mode == "scene":
			ui.screens.speak(dt)
		_menu_update()
		_sync_nodes(dt)
		return
	if mode != "play":
		_fx_update(dt)
		end_t += dt
		if end_t > 0.5:
			if ui.consume("next"):
				leave_results(true)
			elif ui.consume("retry"):
				if game_mode == "coop":
					leave_results(false)
				else:
					if game_mode == "tower":         # the next floor, or the same one again
						if result.get("win", false):
							floor_no = mini(arena.top(), floor_no + 1)
						_set_mode("tower")
					set_out()
			elif ui.consume("menu"):
				leave_results(game_mode == "coop")
		_sync_nodes(dt)
		return
	if ui.consume("pause"):
		mode = "pause"
		return
	if game_mode == "royale":
		royale.step(dt)
		_sync_nodes(dt)
		return
	if ui.consume("say"):
		coop.saying = not coop.saying
	for i in range(meta.d.coop.phrases.size()):
		if ui.consume("say%d" % i):
			coop.say(i)
	if coop.frozen():                            # one of us is cut off: all wait
		_sync_nodes(0.0)
		return
	if fall_t > 0.0:                             # the hero goes down before the results
		_fall_update(dt)
		return
	if lift_t >= 0.0:
		_lift_update(dt)
		return
	dt *= hunt.slow()                            # the end of a huge one is worth a look
	play_time += dt
	radio_t = maxf(0.0, radio_t - dt)
	if coop.down:
		coop.down_update(dt)
	elif gear.riding():
		gear.drive(dt)
	else:
		_hero_update(dt)
	if goal == "reach":
		_trip_update(dt)
	elif not coop.guest() and mode == "play":
		_wave_update(dt)
	if mode != "play":                           # the last wave ended here: nothing else may pay out twice
		_sync_nodes(dt)
		return
	_bullets_update(dt)
	_nades_update(dt)
	_fx_update(dt)
	elements.tick(dt)
	gear.tick(dt)
	omens.tick(dt)
	moves.tick(dt)
	hunt.tick(dt)
	if hunt.on():
		ui.screens.board.take()
	_enemies_update(dt)
	_friend_update(dt)
	_blasts_update(dt)
	_voices(dt)
	_spits_update(dt)
	_loot_update(dt)
	bark_t = maxf(0.0, bark_t - dt)
	if not low_hp_said and hp > 0.0 and hp < hp_max * float(tuning.barks.low_hp_frac):
		low_hp_said = true
		_bark("low_hp", true)
	heart_t -= dt
	if heart_t <= 0.0 and hp > 0.0 and hp < hp_max * 0.35:           # as long as the edges of the screen pulse red
		heart_t = 0.92
		sfx.play("heart")
	if combo > 0:
		combo_t -= dt
		if combo_t <= 0.0:
			combo = 0
	stage.tick(dt)
	if not coop.guest() and (hp > 0.0 or not coop.standing().is_empty()) and ((goal == "survive" and play_time >= goal_target) or (goal == "kills" and kills >= goal_target) or stage.done()):
		_win()
		return
	if not coop.guest() and stage.timed_out():
		_finish(false)
		_sync_nodes(dt)
		return
	if not friend.is_empty() and friend.hp <= 0.0 or not camp.is_empty() and camp.hp <= 0.0:
		_finish(false)
		_sync_nodes(dt)
		return
	if hp <= 0.0 and not coop.down:
		if meta.rank("wind") > 0 and not risen:
			risen = true
			hp = hp_max * meta.skill("wind") / 100.0
			inv = 2.0
			fxl.sparkle(hero_x, 1.2, Color(1.0, 1.0, 1.0))
			_floater(hero_x, 3.6, Words.t("ЕЩЁ НЕ ВСЁ!"), Color(1.0, 1.0, 1.0))
			sfx.play("level")
		elif trail.rise():
			inv = 2.5
			fxl.sparkle(hero_x, 1.2, Color(1.0, 0.7, 0.25))
			_floater(hero_x, 3.6, Words.t("ЕЩЁ НЕ ВСЁ!"), Color(1.0, 0.8, 0.35))
			sfx.play("fire", 0.8)
		elif coop.active():
			coop.fall()
		else:
			go_down()
	_sync_nodes(dt)


## The hero is beaten: he drops, and what is near falls upon him.
func go_down() -> void:
	fall_t = float(tuning.swarm.time)
	inv = 0.0
	shake = 1.0
	buzz(200)
	gun.fall(true)
	sfx.play("hurt", 0.8)
	sfx.later(0.45, "fall", 0.9)


## The last seconds of a lost run: the nearest ones feed, the others gather around.
func _fall_update(dt: float) -> void:
	fall_t -= dt
	moving = false
	idle_t = 9.0
	reload_t = 0.0
	inv = 0.0
	_fx_update(dt)
	swarm(hero_x, tuning.swarm.spots, dt)
	for i in range(enemies.size()):
		var e: Dictionary = enemies[i]
		e.flash = maxf(0.0, e.flash - dt)
		e.slam = 0.0
		if e.spot == 0.0:
			var side := 1.0 if e.x >= hero_x else -1.0
			_walk_to(e, hero_x + side * (2.4 + 0.45 * (i % 6)), float(tuning[e.kind].speed), dt)
			e.face = -int(side)
	_sync_nodes(dt)
	if fall_t <= 0.0:
		_finish(false)


## One step towards x; false when it stands there.
func _walk_to(e: Dictionary, x: float, pace: float, dt: float) -> bool:
	e.moving = absf(x - e.x) > 0.06
	if e.moving:
		e.face = 1 if x > e.x else -1
		e.x = move_toward(e.x, x, pace * dt)
	return e.moving


## Enemies take the places around somebody who lies at x and gnaw at him. `spots`: how far off, left and right.
func swarm(x: float, spots: Array, dt: float) -> void:
	var free := spots.duplicate()
	for e in enemies:
		if e.spot != 0.0 and e.hp > 0.0:
			free.erase(e.spot)
	for spot in free:
		var best := {}
		for e in enemies:
			if e.spot == 0.0 and e.hp > 0.0 and e.slam <= 0.0 and EnemyCast.data()[e.kind].has("feed") and absf(e.x - x) < float(tuning.swarm.smell) \
					and (best.is_empty() or absf(e.x - x - spot) < absf(best.x - x - spot)):
				best = e
		if not best.is_empty():
			best.spot = float(spot)
	for e in enemies:
		if e.spot == 0.0:
			continue
		e.feed = not _walk_to(e, x + e.spot, float(tuning[e.kind].speed) * float(tuning.swarm.hurry), dt)
		if e.feed:
			e.face = -1 if e.spot > 0.0 else 1
		e.cd = maxf(e.cd, 0.6)


## Nobody lies there any more: back to the fight.
func disperse() -> void:
	for e in enemies:
		e.spot = 0.0
		e.feed = false


## Is somebody at x being gnawed at?
func gnawed(x: float) -> bool:
	return enemies.any(func(e: Dictionary) -> bool: return e.feed and e.hp > 0.0 and absf(e.x - x) < 2.0)


## A short shake of the phone, when the settings allow it.
func buzz(ms: int) -> void:
	if meta.s.set.vibro:
		Input.vibrate_handheld(ms)


## Spends a full rage bar.
func go_wild() -> bool:
	if rage < 1.0 or rage_t > 0.0:
		return false
	rage = 0.0
	rage_t = float(meta.d.rage.time)
	shake = maxf(shake, 0.7)
	sfx.play("rage")
	buzz(120)
	_floater(hero_x, 3.8, Words.t("ЯРОСТЬ!"), Color(1.0, 0.45, 0.2))
	return true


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
	rage_t = maxf(0.0, rage_t - dt)
	calm_t += dt
	if meta.rank("regen") > 0 and calm_t > 4.0 and hp < hp_max:
		hp = minf(hp_max, hp + meta.skill("regen") * dt)
	if ui.consume("rage") or Input.is_physical_key_pressed(KEY_R):
		go_wild()
	if ui.consume("ability") or Input.is_physical_key_pressed(KEY_Q):
		if gear.use():
			return
	var a := axis()
	moving = absf(a) > 0.1
	if dash_pressed() and dash_cd <= 0.0 and dash_t <= 0.0:
		dash_t = th.dash_time
		dash_way = signf(a) if moving else float(hero_face)      # where he runs, not where he shoots
		web_t = 0.0                              # a dash tears the web
		dash_cd = dash_cd_full()
		sfx.play("dash")
		for i in range(5):
			fxl.dust(hero_x, float(hero_face), 1.3)
	if dash_t > 0.0:
		hero_x += dash_way * th.dash_speed * dt
		fxl.rush(hero_x, float(hero_face))
		fxl.rush(hero_x, float(hero_face))
	else:
		web_t = maxf(0.0, web_t - dt)
		hero_x += a * (float(tuning.web_slow) if web_t > 0.0 else 1.0) * th.speed * (1.0 + 0.12 * int(perks.get("speed", 0)) + trail.v("speed")) * run_mult() * dt
	if pull_v != 0.0:
		hero_x += pull_v * dt
		pull_v = move_toward(pull_v, 0.0, dt * 26.0)
	hero_x = clampf(hero_x, left_edge + EDGE, lane + CAM_OVER - EDGE)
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
			for it in loadout:                       # an empty gun is put away by itself
				if it in HELD and it != sel and int(ammo.get(it, -1)) != 0:
					use_slot(loadout.find(it))
					break


func run_mult() -> float:
	return (1.0 + meta.skill("speed") / 100.0) * meta.hero_mul("speed") * (float(meta.d.rage.speed) if rage_t > 0.0 else 1.0) * hunt.drag()


func _shoot(id: String) -> void:
	var p: Dictionary = tuning[id]
	fire_cd = gun_rate(id)
	idle_t = 0.0
	clip[id] = int(clip[id]) - 1
	var look: String = skin.get(id, id)
	coop.tell(["shot", id])
	if ammo[id] > 0:
		ammo[id] -= 1
	shot_voice(id, look)
	_dress_gun()
	gun.aim_now()
	gun.solve()                                  # the barrel is level before the first round leaves it
	gun.fired()
	var mz := Vector2(hero_x + hero_face * gun.muzzle.x, gun.muzzle.y)
	fxl.flash(mz.x, mz.y, float(hero_face), id, look)
	bg_pic.flare(mz.x, mz.y, Color(Shots.style(look).get("glow", "#ffbf59")), 8.5, 3.4 if id == "shotgun" else 1.9)
	if id == "shotgun":
		shake = maxf(shake, 0.3)
		bg_pic.startle()
		case_t = 0.2
	else:
		if id == "minigun":
			shake = maxf(shake, 0.14)
		fxl.brass(hero_x + hero_face * gun.eject.x, gun.eject.y, float(hero_face), gun.g.case)
	if p.has("chain"):
		elements.chain(mz.x, mz.y, float(hero_face), id, look)
		return
	var slope := aim_slope(mz.x, mz.y, hero_face)
	var n := int(p.get("pellets", 1))
	for i in range(n):
		var v := float(p.bullet_speed) * (1.0 + (rng.randf() - 0.5) * 0.25 if n > 1 else 1.0)
		# the round is counted from the hero's chest, so a zombie inside the barrel's length is hit too
		bullets.append({"x": hero_x + hero_face * 0.2, "x0": mz.x, "y": mz.y, "base": mz.y, "slope": slope, "off": (rng.randf() - 0.5) * (0.9 if n > 1 else float(p.get("spray", 0.0))), "look": look,
			"v": hero_face * v, "life": (float(p.range) + 0.7) / float(p.bullet_speed), "age": 0.0, "gun": id, "dmg": float(p.dmg) * dmg_mult(id),
			"pierce": int(p.get("pierce", 1)), "hit": []})


## A round flies level out of the muzzle; it only goes down (height per unit of way) when the nearest one ahead is lower
## than the barrel: a hound, a crawler.
func aim_slope(x: float, y: float, face: float) -> float:
	var gap := 99.0
	var low := y
	for e in enemies:
		var far: float = (e.x - x) * face
		if e.hp <= 0.0 or far < -1.0 or far >= gap:
			continue
		gap = far
		if hunt.owns(e):
			low = hunt.spot(hunt.aimed()).y
			continue
		var top: float = float(tuning[e.kind].get("height", 2.8)) * (0.42 if e.get("crawl", false) else 1.0)
		low = y if top > y + 0.2 else top * 0.6
	return (low - y) / maxf(gap, 0.8)


## The shot of a weapon: a painted one has a voice of its own (assets/data/shots.json).
func shot_voice(id: String, look: String, pitch := 1.0, db := 0.0) -> void:
	var own: String = Shots.style(look).get("voice", "")
	sfx.play(own if own != "" and sfx.has(own) else "slash" if id == "katana" else {"pistol": "shot"}.get(id, id), pitch, db)


## Rounds the magazine of `id` could take now.
func missing_rounds(id: String) -> int:
	if not clip.has(id):
		return 0
	var full := gun_mag(id)
	if int(ammo[id]) >= 0:
		full = mini(full, int(ammo[id]))
	return maxi(0, full - int(clip[id]))


## Starts swapping the magazine; loose shells take time by their number. False when there is nothing to load.
func start_reload() -> bool:
	var n := missing_rounds(sel)
	if reload_t > 0.0 or n <= 0:
		return false
	reload_d = float(tuning[sel].reload) * (1.0 - _axis(sel, 2) / 100.0) * (1.0 - meta.skill("reload") / 100.0)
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
	gun.set_accent(accent_for(sel))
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
	if mode != "play" or i < 0 or i >= loadout.size():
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
	elif item in THROWN and thrown_left(item) > 0:
		if item == "cryo":
			cryos -= 1
		else:
			grenades -= 1
		sfx.play("nade_throw")
		nades.append({"x": hero_x + hero_face * 0.6, "y": 1.4, "vx": hero_face * float(tuning.grenade.throw_speed),
			"vy": 4.5, "t": float(tuning.grenade.fuse), "kind": item})
		coop.tell(["nade", snappedf(hero_x + hero_face * 0.6, 0.01), hero_face * float(tuning.grenade.throw_speed), item])


## How many of this throwable are left.
func thrown_left(item: String) -> int:
	return cryos if item == "cryo" else grenades


func _slash() -> void:
	var k: Dictionary = tuning.katana
	slash_cd = gun_rate("katana")
	var far := float(k.range) * (1.0 + _axis("katana", 1) / 100.0)
	slash_fx = SLASH_TIME
	coop.tell(["slash"])
	gun.blade_up = not gun.blade_up              # cuts go down and up in turn
	shot_voice("katana", skin.get("katana", "katana"))
	var target := _nearest_enemy()
	if not target.is_empty() and absf(target.x - hero_x) < far + 1.0:
		hero_face = 1 if target.x >= hero_x else -1
	shake = maxf(shake, 0.25)
	var look: String = skin.get("katana", "katana")
	elements.knock(hero_x - float(k.behind) * hero_face, hero_x + far * hero_face, float(k.dmg))
	for e in enemies.duplicate():                # a broken coffin adds an enemy while we count
		var dx: float = (e.x - hero_x) * hero_face
		if e.hp > 0.0 and dx > -float(k.behind) and dx < far + maxf(0.0, float(e.get("hit", 0.6)) - 0.6):
			_paint_hit(e, look)
			_damage(e, float(k.dmg) * dmg_mult("katana"), "katana", "katana")
			fxl.strike(e.x, HIT_Y, -float(hero_face), look)
	_arc_fx(hero_x, hero_face, gun.blade_up, look)


## The white trail of a cut made at x.
func _arc_fx(x: float, face: int, up: bool, look := "", stance := 0, base := 0.0) -> void:
	var high: float = [1.4, 0.95, 0.4][stance] + base
	var wide: float = [1.0, 0.8, 0.32][stance]      # a cut of a lying one goes along the ground
	var s := Shots.style(look)
	if s.has("arc"):
		var a := Shots.arc(s, float(tuning.katana.arc), up)
		a.position = Vector3(x + face * 0.3, high, 0.4)
		a.scale = Vector3(float(face), wide, 1.0)
		a.sorting_offset = 25.0
		a.visible = false
		add_child(a)
		fx.append({"node": a, "t": -0.1, "life": 0.34, "arc": true})
		fxl.sweep(x, high, float(face), float(tuning.katana.arc), s)
		return
	var m := MeshInstance3D.new()
	m.mesh = _slash_arc(float(tuning.katana.arc), up)
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(1.0, 0.95, 0.96)
	mm.vertex_color_use_as_albedo = true
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material_override = mm
	m.position = Vector3(x + face * 0.3, high, 0.3)
	m.scale = Vector3(float(face), wide, 1.0)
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
			if g.vy < -2.0:
				sfx.play("tink", 1.0 + 0.1 * rng_fx.randf())
			g.vx *= 0.9
			g.vy = 0.0
		if g.t <= 0.0:
			if g.get("kind", "grenade") == "cryo":
				_freeze(g.x, g.get("fake", false))
			else:
				_explode(g.x, g.get("fake", false))
		else:
			keep.append(g)
	nades = keep


## `fake`: the grenade of the other player, whose phone counts the damage.
func _explode(x: float, fake := false) -> void:
	sfx.play("boom")
	shake = 1.0
	var gd: Dictionary = tuning.grenade
	buzz(60)
	var wide := float(gd.radius) * (1.0 + _axis("grenade", 2) / 100.0)
	for e in enemies.duplicate():
		if not fake and e.hp > 0.0 and absf(e.x - x) < wide + maxf(0.0, float(e.get("hit", 0.6)) - 0.6):
			_damage(e, float(gd.dmg) * dmg_mult("grenade"), "grenade", "grenade")
	elements.knock(x - wide, x + wide, 999.0)
	fxl.boom(x, wide)
	bg_pic.flare(x, 1.0, Color(1.0, 0.6, 0.2), 14.0, 6.0, 4.0)
	bg_pic.startle()


## The frost grenade: little harm, but whoever stands near turns to ice.
func _freeze(x: float, fake := false) -> void:
	var cd: Dictionary = tuning.cryo
	var wide := float(cd.radius) * (1.0 + _axis("cryo", 2) / 100.0)
	sfx.play("ice", 0.8)
	sfx.play("void", 1.6, -4.0)
	shake = maxf(shake, 0.5)
	for e in enemies.duplicate():
		if not fake and e.hp > 0.0 and absf(e.x - x) < wide:
			_damage(e, float(cd.dmg) * dmg_mult("cryo"), "cryo", "cryo")
	fxl.frost(x, wide)
	shots.burst(x, 0.5, Shots.style("cryo"), 12, 0.6, 0.3, 1.2)
	bg_pic.flare(x, 1.0, Color(0.4, 0.8, 1.0), 12.0, 5.0, 3.0)


## The material of a dressed weapon clings to whoever it hits.
func _paint_hit(e: Dictionary, look: String) -> void:
	e.look = look if Shots.style(look).has("coat") else ""
	e.coat_t = 0.4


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


## Music and the sounds of the place for the current screen.
func _sound_scene() -> void:
	if not mode in ["play", "pause", "perk", "win", "over"]:
		sfx.scene({"mus_menu": 0.0})
		return
	var place: String = Place3D.places()[bg].sound
	var want := {place: 0.0}
	if mode == "play" or mode == "pause":
		var boss := enemies.any(func(e: Dictionary) -> bool: return is_boss(e.kind))
		want["mus_boss" if boss else "mus_fight"] = 0.0 if mode == "play" else -12.0
	sfx.scene(want)


## The dead are never quiet: every few seconds one of them growls, big ones deeper.
func _voices(dt: float) -> void:
	voice_t -= dt
	if voice_t > 0.0 or enemies.is_empty():
		return
	voice_t = rng.randf_range(1.6, 3.8)
	var e: Dictionary = enemies[rng.randi() % enemies.size()]
	var big: bool = is_big(e.kind) or e.kind == "hooded"
	var kd: Dictionary = tuning[e.kind]
	sfx.play(kd.get("cry", "bark" if e.kind == "hound" else "big" if big else "growl"), float(kd.get("cry_pitch", 1.25 if e.kind == "runner" else 1.0)), -clampf(absf(e.x - hero_x) - 3.0, 0.0, 8.0))


func _pause_update() -> void:
	if ui.consume("resume"):
		mode = "play"
	elif ui.consume("quit"):                         # asked once: a second consume() would find the press gone
		match game_mode:
			"rogue": trail.fled()
			"royale":
				royale.leave()
				mode = "royale"
			"coop":
				mode = "map"
				coop.leave()
			"tower": ui.screens.spire.open()
			"bosses": ui.screens.board.open()
			_: mode = "missions"
	elif ui.consume("settings"):
		ui.screens.back_to = "pause"
		mode = "settings"


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		AudioServer.set_bus_mute(0, true)
		if mode == "play" and fall_t <= 0.0:
			mode = "pause"
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		AudioServer.set_bus_mute(0, false)


func _menu_update() -> void:
	if mode == "perk":
		for i in range(perk_choices.size()):
			if ui.consume("perk_%d" % i):
				_take_perk(perk_choices[i])
				sfx.play("level")
				mode = "play"
		return
	if mode != "loadout":
		ui.screens.act()
		return
	if ui.consume("back"):
		mode = "coop" if game_mode == "coop" else "spire" if game_mode == "tower" else "hunt" if game_mode == "bosses" else "missions"
		return
	if ui.consume("ability"):
		gear.turn()
		_write_save()
	if ui.consume("mod") and game_mode == "campaign" and won("metro_train"):
		var ids: Array = [""] + meta.d.mods.keys()
		mod = ids[(ids.find(mod) + 1) % ids.size()]
	for id in ITEM_NAMES:
		if ui.consume("pick_" + id):
			if loadout.has(id):
				loadout.erase(id)
			elif loadout.size() < int(tuning.loadout_max) and is_owned(id):
				loadout.append(id)
	if ui.consume("go") and not loadout.is_empty():
		launch()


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
				use_slot(maxi(loadout.find("grenade"), loadout.find("cryo")))
			KEY_ENTER:
				match mode:
					"title": ui._edges["play"] = true
					"over", "win": ui._edges["retry"] = true
					"scene": ui._edges["scene"] = true
					"loadout": ui._edges["go"] = true


func _wave_update(dt: float) -> void:
	match phase:
		"banner":
			phase_t -= dt
			if phase_t <= 0.0:
				if not endless() and wave >= cur_waves.size():
					wave += 1
					_win()
					return
				_next_wave()
				phase = "fight"
				spawn_t = 0.3
		"fight" when flows():
			_flow_update(dt)
		"fight":
			spawn_t -= dt
			if not queue.is_empty() and spawn_t <= 0.0 and enemies.size() < stage.crowd():
				_spawn(queue.pop_back())
				spawn_t = float(tuning.spawn_interval) * (float(meta.d.timed.spawn_mult) if game_mode == "timed" else stage.pace())
			if queue.is_empty() and enemies.is_empty() and not hunt.busy():
				if is_last_wave():
					_win()
					return
				phase = "gap"
				phase_t = 2.4
		"gap":
			phase_t -= dt
			if phase_t <= 0.0:
				phase = "banner"
				phase_t = 2.2
				sfx.play("wave")


## The endless crowd: a stream, a lull, a horde, and again; near the end of the task a horde comes in any case.
func _flow_update(dt: float) -> void:
	var f: Dictionary = tuning.flow
	tide.t -= dt
	tide.age += dt
	var last: bool = not tide.last and task_done() >= float(f.last)
	if tide.t <= 0.0 or last:
		tide.n += 1
		tide.last = tide.last or last
		tide.k = "horde" if last else String(f.order[tide.n % f.order.size()])
		tide.t = rng.randf_range(f[tide.k].time[0], f[tide.k].time[1])
		tide.age = 0.0
		if tide.k == "horde":
			sfx.play("wave")
	if queue.is_empty():
		_next_wave()
	spawn_t -= dt
	var now: Dictionary = f[tide.k]
	var many: float = float(now.crowd) * lerpf(float(f.early), 1.0, minf(1.0, task_done() / float(f.last))) * float(f.soft.get(goal, 1.0))
	if spawn_t <= 0.0 and enemies.size() < int(ceil(float(stage.m.get("crowd", tuning.max_alive)) * many)):
		_spawn(queue.pop_back())
		spawn_t = float(tuning.spawn_interval) * (float(meta.d.timed.spawn_mult) if game_mode == "timed" else stage.pace()) * float(now.pace) / float(f.soft.get(goal, 1.0)) * rng.randf_range(0.6, 1.4)


## The next lot of enemies, and what the radio says with it.
func _next_wave() -> void:
	wave += 1
	queue = _wave_queue(wave)
	if game_mode == "campaign":
		var say: Array = meta.story.radio.get(tuning.missions[cur_mission].id, {}).get(str(wave), [])
		if not say.is_empty():
			radio = say
			radio_t = 5.0
			sfx.play("radio")


func _win() -> void:
	_finish(true)


func _bullets_update(dt: float) -> void:
	for b in bullets:
		if not b.get("fake", false):
			elements.knock(b.x, b.x + b.v * dt, b.dmg)
		b.x += b.v * dt
		b.life -= dt
		b.age += dt
		var way: float = maxf(0.0, (b.x - b.x0) * signf(b.v))
		b.y = maxf(0.25 + float(b.get("floor", 0.0)), b.base + b.slope * way + float(b.get("off", 0.0)) * (1.0 - exp(-7.0 * b.age)) + (0.3 * (1.0 - exp(-2.0 * b.age)) if b.gun == "flamer" else 0.0))
		for e in enemies.duplicate():
			if e.hp > 0.0 and not b.hit.has(e) and absf(b.x - e.x) < float(e.get("hit", tuning[e.kind].get("hit", 0.6))):
				_paint_hit(e, b.look)
				if not b.get("fake", false):
					_damage(e, b.dmg, {"shotgun": "shotgun", "flamer": "fire"}.get(b.gun, "bullet"), b.gun)
				b.hit.append(e)
				b.pierce -= 1
				fxl.strike(e.x - signf(b.v) * 0.3, b.y, signf(b.v), b.look)
				if b.pierce <= 0:
					b.life = 0.0
					break
	var keep: Array = []
	for b in bullets:
		if b.life > 0.0:
			keep.append(b)
	bullets = keep


## `how` is what hit: bullet, shotgun, katana or grenade (tuning.gore decides what comes off).
## `weapon` is the item it came from: the bestiary knows weak spots.
func _damage(e: Dictionary, d: float, how := "bullet", weapon := "") -> void:
	var theirs: bool = coop.landing              # already counted on the phone of the one who hit
	if not theirs:
		d *= meta.hunt_mult(e.kind, weapon)
	d *= coop.cross(e, theirs, how) * (1.0 if theirs else stage.trait_v(e, "armor") * omens.wound(e) * moves.wound(e) * gear.wound() * coop.even())
	if not coop.guest():
		d = elements.strike(e, how, weapon, d)
		if e.hp <= 0.0:                          # the steam it let out was too much for it
			return
	var kd: Dictionary = tuning[e.kind]
	if not theirs and kd.has("armor") and how in ["bullet", "shotgun"]:
		d *= float(kd.armor)                     # thick plates: blasts, blades and fire do not care
		if rng_fx.randf() < 0.3:
			fxl.clang(e.x + e.face * 0.3, minf(1.6, elements.tall(e) * 0.5), float(e.face))
	if not theirs and kd.has("shield") and not e.get("crawl", false) and how in ["bullet", "shotgun"] and weapon != "tesla" and signf(hero_x - e.x) == float(e.face):
		d *= float(kd.shield)                    # rounds from the front ring on the shield
		fxl.clang(e.x + e.face * 0.6, gun.muzzle.y, float(e.face))
		sfx.play("shell", 1.5)
	if not theirs:
		d *= trail.strike(e, how, weapon)
	var luck: float = (meta.skill("crit") if meta.rank("crit") > 0 else 0.0) + trail.v("crit")
	var lucky := not theirs and weapon != "" and luck > 0.0 and rng.randf() * 100.0 < luck
	if lucky:
		d *= 2.0
	if hunt.owns(e):
		d = hunt.strike(d, how)
	if coop.guest():                             # the host decides who dies
		coop.tell(["hit", e.id, snappedf(d, 0.1), how, weapon])
		e.hp = maxf(0.5, e.hp - d)
	else:
		coop.score(theirs, minf(d, e.hp), e.hp > 0.0 and e.hp <= d)
		e.hp -= d
	var soft := how in ["burn", "fire"]          # flames gnaw, they do not strike
	if hunt.owns(e):                             # too huge to flinch: the part that is hit answers for itself
		pass
	elif not soft or e.hp <= 0.0:
		e.flash = 0.08
		var push := 0.04 if is_big(e.kind) else 0.15      # the giants hardly budge
		e.x = clampf(e.x + float(sign(e.x - (coop.lander.get("x", hero_x) if theirs else hero_x))) * push, minf(e.x, left_edge), maxf(e.x, lane + CAM_OVER))
		_blood(e.x, 1.2 if not is_boss(e.kind) else 2.2, 5 if e.hp > 0.0 else 14)
	# quick hits add up in one number instead of piling up
	var num: Dictionary = e.get("num", {})
	var hot := Color(1.0, 0.5, 1.0) if lucky else (Color(1.0, 0.9, 0.3) if e.hp > 0.0 else Color(1.0, 0.4, 0.3))
	if not meta.s.set.numbers:
		pass
	elif not num.is_empty() and num.t < 0.22 and is_instance_valid(num.node):
		num.sum += d
		num.t = 0.0
		num.node.text = str(int(round(num.sum)))
		num.node.modulate = hot
	else:
		var at := Vector2(e.x, 2.2 if not is_boss(e.kind) else 4.2) if not hunt.owns(e) else hunt.spot(hunt.aimed()) + Vector2(0.0, 0.35)
		num = _floater(at.x, at.y, str(int(round(d))), hot)
		num.sum = d
		e.num = num
	if (is_boss(e.kind) or e.get("marked", false)) and not coop.guest() and not hunt.owns(e) and not e.phase2 and e.hp > 0.0 and e.hp < e.hpmax * 0.5:
		e.phase2 = true                          # the progenitor enrages and calls its brood
		e.tone = Color(1.0, 0.3, 0.3) if e.kind != "third" else Color(1.0, 0.62, 0.95)
		e.node.set_tint(e.tone)
		shake = 1.0
		sfx.play("roar", 1.1)
		for k in range(3):
			_spawn("hound" if e.kind == "third" else "walker" if k < 2 else "runner")
		_floater(e.x, 5.0, Words.t("ЯРОСТЬ!"), Color(1.0, 0.3, 0.5))
	if e.hp > 0.0:
		if not coop.guest() and not soft and not hunt.owns(e):
			_maim(e, how)
		if not soft:
			sfx.play("hit")
	else:
		_killed(e, how, weapon)


## An enemy falls: pieces, sounds, score and loot.
func _killed(e: Dictionary, how: String, weapon: String) -> void:
	var kd: Dictionary = tuning[e.kind]
	coop.tell(["die", e.id, how, weapon])
	if hunt.vast() and hunt.owns(e):             # what is left of him sinks behind the arena
		sfx.play("gore")
	elif not _farewell(e, weapon):
		_dismember(e, how)
		sfx.play("gore")
	if is_boss(e.kind):
		sfx.play("roar", 0.75)
	else:
		sfx.play("zdie", {"runner": 1.2, "krasnukh": 0.72, "hooded": 0.78, "diver": 0.7, "hound": 1.45}.get(e.kind, clampf(float(kd.get("cry_pitch", 1.0)), 0.7, 1.5)))
	if kd.has("end"):
		sfx.later(0.08, kd.end, float(kd.end_pitch), -5.0)
	sfx.later(0.5, "fall", 0.8 if is_big(e.kind) or e.kind == "hooded" else 1.0)
	shake = maxf(shake, 0.35 if not is_boss(e.kind) else 1.0)
	kills += 1
	gear.killed(e)
	trail.killed(e)
	combo += 1
	meta.killed(e.kind, weapon if weapon != "" else "other", e.node.headless)
	if rage_t <= 0.0:
		rage = minf(1.0, rage + float(meta.d.rage.per_big if is_big(e.kind) else meta.d.rage.per_kill) * float(meta.hero().get("rage", 1.0)) * (1.0 + meta.skill("rage") / 100.0) * (1.0 + trail.v("rage")))
	combo_t = float(tuning.combo_window) + int(perks.get("combo", 0)) + meta.skill("combo") / 10.0
	best_combo = maxi(best_combo, combo)
	if combo % 10 == 0:
		sfx.play("combo", minf(1.9, 0.9 + combo * 0.01))
	if combo == int(tuning.barks.combo_at):
		_bark("combo")
	_drop_loot(e)
	_drop_gems(e)
	stage.fallen(e)
	if kd.has("blast"):
		blasts.append({"x": e.x, "t": 0.16, "r": float(kd.blast), "dmg": float(kd.blast_dmg)})
	if not coop.guest():
		if kd.has("hatch"):
			_hatch(e, kd.hatch)
		for i in range(int(kd.get("split_n", 0))):
			_hatch(e, kd.split, i + 1)
	fxl.gore(e.x, 5 if is_big(e.kind) else 2)
	var pay := int(round(int(tuning.coin_value) * (1 + mini(combo / 5, int(tuning.get("combo_cap", 4)) - 1)) * int(tuning[e.kind].get("coin_mult", 1)) * stage.purse(e) * (1.0 + 0.5 * mini(4, int(perks.get("coins", 0))))))
	coins += pay
	fxl.reward("coin", e.x, clampi(pay / 2, 1, 8))


## Elements and dressed weapons have endings of their own: ice bursts, flames leave ashes, the abyss swallows. False when
## the enemy simply falls.
func _farewell(e: Dictionary, weapon: String) -> bool:
	var look: String = weapon if weapon in ["flamer", "cryo", "tesla"] else e.look if e.coat_t > 0.0 else ""
	var s := Shots.style(look)
	var end: String = s.get("end", "")
	if end == "" or is_boss(e.kind) and end == "shatter":
		return false
	var tall: float = elements.tall(e)
	var rig: EnemyCast = e.node
	rig.end = end
	match end:
		"shatter":
			rig.burst = true
			shots.burst(e.x, tall * 0.5, s, 15, 0.5, tall * 0.4, 1.0)
			sfx.play("ice", 0.9)
		"splash": sfx.play("splash", 0.8)
		"zap": sfx.play("zap", 0.8)
		"void": sfx.play("void")
		"hearts", "bloom": sfx.play("pop", 0.8)
		"ash": sfx.play("fire", 0.8)
	fxl.shower(e.x, tall * 0.5, s, 12)
	fxl.cloud(e.x, tall * 0.45, s, 5, 1.1)
	return true


## The last blow: a blade takes the head, a blast leaves only pieces, a bullet does one or the other or just fells it.
func _dismember(e: Dictionary, how: String) -> void:
	if not adult():
		return
	var gr: Dictionary = tuning.gore
	var rig: EnemyCast = e.node
	if not rig.cfg.has("parts"):                 # the bosses of the stages stay in one piece
		return
	var dir := signf(e.x - hero_x) if e.x != hero_x else 1.0
	if gr.burst.has(how):
		rig.burst = true
		for part in EnemyCast.PARTS:
			_tear(e, part, dir, 1.35)
	elif how == "katana" or rng.randf() < float(gr.headshot):
		rig.headless = true
		_tear(e, "head", dir, 1.0)


## Is the 18+ mode on? It is asked for in the settings and has to be confirmed.
func adult() -> bool:
	return meta.s.set.get("adult", false)


## A wounded enemy may lose an arm, then crawl without legs, and still come on (18+).
func _maim(e: Dictionary, how: String) -> void:
	var gr: Dictionary = tuning.gore
	var rig: EnemyCast = e.node
	if not rig.can_tear() or is_boss(e.kind):
		return
	var f: float = e.hp / e.hpmax
	var dir := signf(e.x - hero_x) if e.x != hero_x else 1.0
	if f < float(gr.legs_at) and how in gr.legs_by and rng.randf() < float(gr.legs):
		rig.torn = "legs"
		e.crawl = true
		_tear(e, "leg_f", dir, 0.8)
		_tear(e, "leg_b", dir, 0.7)
	elif f < float(gr.arm_at) and rng.randf() < float(gr.arm):
		rig.torn = "arm"
		_tear(e, "arm_f", dir, 0.9)


func _tear(e: Dictionary, part: String, dir: float, force: float) -> void:
	var rig: EnemyCast = e.node
	if not rig.cfg.has("parts"):
		return
	var limb := rig.piece(part)
	if limbs.size() >= 24:
		limbs.pop_front().node.queue_free()
	var at: Vector3 = limb.get_meta("at")
	var pos := Vector3(e.x + at.x * rig.scale.x, at.y, float(e.z) + 0.1)
	var big: float = 1.25 if is_big(e.kind) else 1.0
	limb.position = pos
	limb.scale.x = rig.scale.x
	add_child(limb)
	limbs.append({"node": limb, "v": Vector2(dir * rng.randf_range(1.6, 5.2) * force, rng.randf_range(3.6, 6.8) * force / sqrt(big)), "spin": -dir * rng.randf_range(5.0, 13.0) / big,
		"t": 0.0, "life": float(tuning.gore.limb_life), "drip": 0.0, "low": float(limb.get_meta("size")), "head": part == "head", "up": limb.get_meta("upright")})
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
		if l.v == Vector2.ZERO:
			if not l.head:                               # arms and legs come to rest lying down
				var flat := PI / 2 if l.up else 0.0
				n.rotation.z = lerp_angle(n.rotation.z, roundf((n.rotation.z - flat) / PI) * PI + flat, minf(1.0, dt * 12.0))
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
		elements.sting(d, e.x)
	if not friend.is_empty() and absf(friend.x - e.x) < float(d.slam_radius):
		_hurt_friend(float(d.dmg))
	if not camp.is_empty() and e.x - camp.x < float(d.slam_radius):
		_hurt_camp(float(d.dmg))


## Damage to the hero (ignored while invulnerable or dashing).
func _hurt(dmg: float) -> void:
	if coop.down or inv > 0.0 or dash_t > 0.0 or gear.sheltered(hero_x):
		return
	if gear.riding():
		gear.take(dmg * stage.dmg())
		return
	hp -= dmg * stage.dmg() * trail.shield()
	trail.thorns()
	calm_t = 0.0
	buzz(45)
	inv = tuning.hero.hurt_inv
	sfx.play("hurt")
	shake = maxf(shake, 0.6)
	_blood(hero_x, 1.1, 8)


## What was shut in the coffin climbs out when it breaks.
## `n`: which of the small ones a big one falls apart into, 0 for the one that was shut in.
func _hatch(e: Dictionary, what: String, n := 0) -> void:
	_spawn(what)
	var out: Dictionary = enemies.back()
	out.x = clampf(e.x + (0.0 if n == 0 else 0.7 * (n - 1.5) * 2.0), left_edge, lane + CAM_OVER)
	out.px = out.x
	coop.tell(["at", out.id, snappedf(out.x, 0.01)])
	out.node.position = Vector3(out.x, 0.0, out.z)
	if n < 2:
		_floater(e.x, 3.4, Words.t("СЮРПРИЗ!") if n == 0 else Words.t("РАЗВАЛИЛСЯ!"), Color(0.8, 0.55, 1.0))


## A glob of acid the Плевун spits toward the hero, or the web of the Бабка.
## `look`: "" acid or web, "round" the bullet of the soldier, "shard" the crystal of the Third.
func _spit(e: Dictionary, speed: float, dmg: float, look := "") -> void:
	var x: float = e.x + e.face * float(tuning[e.kind].get("barrel", 0.0))
	coop.tell(["spit", snappedf(x, 0.01), float(e.face) * speed, dmg, float(tuning[e.kind].get("web", 0.0)), look, e.kind])
	spit_at(x, float(e.face) * speed, dmg, float(tuning[e.kind].get("web", 0.0)), look, e.kind)


## Something flies at the hero from x.
## `by`: the kind that threw it, for what else it does (assets/data/tuning.json: chill, pull, spit_life).
func spit_at(x: float, v: float, dmg: float, web: float, look: String, by := "") -> void:
	var y := 1.72 if look == "round" else 1.5
	match look:
		"round":
			sfx.play("rifle", 0.86, -5.0)
			fxl.flash(x, y, signf(v), "rifle")
		"shard": sfx.play("ice", 1.2, -3.0)
		_:
			var voice: Array = tuning.throws.get(look, {}).get("voice", ["spit", 1.0])
			sfx.play(voice[0], float(voice[1]), -3.0)
	spits.append({"x": x, "x0": x, "y": y, "age": 0.0, "v": v, "dmg": dmg, "life": float(tuning[by].get("spit_life", 3.0)) if tuning.has(by) else 3.0, "web": web, "look": look, "by": by})


func _spits_update(dt: float) -> void:
	var keep: Array = []
	for sp in spits:
		sp.x += sp.v * dt
		sp.age += dt
		sp.life -= dt
		if coop.standing().any(func(m: Dictionary) -> bool: return not m.dash and absf(sp.x - m.x) < 0.4):
			sp.life = 0.0                        # his phone counts what it did to him
		elif absf(sp.x - hero_x) < 0.45 and inv <= 0.0 and dash_t <= 0.0 and not coop.down:
			_hurt(sp.dmg)
			fxl.hit(hero_x, 1.5, signf(sp.v), Color(tuning.throws[sp.look].glow) if tuning.throws.has(sp.look) else {"round": Color(1.0, 0.8, 0.4), "shard": Color(0.85, 0.5, 1.0)}.get(sp.look, Color(0.45, 0.85, 1.0) if sp.web == 0.0 else Color(0.95, 0.95, 1.0)))
			if tuning.has(sp.get("by", "")):
				elements.sting(tuning[sp.by], sp.x0)
			if sp.web > 0.0 and not gear.riding():
				web_t = sp.web
				web_look = sp.look
				_floater(hero_x, 3.2, Words.t(tuning.throws.get(sp.look, {}).get("word", "ПАУТИНА!")), Color(tuning.throws.get(sp.look, {}).get("glow", "#f0f0ff")))
			sp.life = 0.0
		elif not friend.is_empty() and absf(sp.x - friend.x) < 0.4:
			_hurt_friend(sp.dmg)
			sp.life = 0.0
		elif not camp.is_empty() and sp.x < camp.x and sp.v < 0.0:
			_hurt_camp(sp.dmg)
			sp.life = 0.0
		if sp.life > 0.0:
			keep.append(sp)
	spits = keep


func _enemies_update(dt: float) -> void:
	if coop.guest():
		coop.follow(dt)
		_bury()
		return
	coop.lure(dt)
	for e in enemies:
		var d: Dictionary = tuning[e.kind]
		e.rush = maxf(0.0, float(e.get("rush", 0.0)) - dt)
		var pace := float(d.speed) * mod_v("speed", 1.0) * stage.trait_v(e, "speed") * (float(tuning.screamer.hurry) if e.rush > 0.0 else 1.0) * (float(tuning.gore.crawl) if e.get("crawl", false) else 1.0)
		e.flash = maxf(0.0, e.flash - dt)
		if elements.held(e) or omens.asleep(e) or gear.held(e):  # frozen, in a cramp or asleep
			e.moving = false
			continue
		pace *= elements.pace(e) * omens.pace()
		if hunt.owns(e):
			hunt.act(dt)
			continue
		e.cd = maxf(0.0, e.cd - dt)
		if e.volley > 0 and not d.has("rain_dmg"):   # the rest of a soldier's burst
			e.volley_t -= dt
			if e.volley_t <= 0.0:
				e.volley -= 1
				e.volley_t = float(d.burst_gap)
				e.atk = 0.4
				_spit(e, float(d.spit_speed), float(d.dmg), d.look)
		if e.spot != 0.0:                        # it is busy with the one who lies
			continue
		var prey := prey_of(e)
		var dx: float = prey[0] - e.x
		if moves.act(e, dx, dt):                 # a great one's own move
			continue
		if e.hop <= 0.0:
			e.face = 1 if dx >= 0.0 else -1
		if d.has("rain_dmg"):
			elements.queen(e, d, dx, dt)
			continue
		if elements.leap(e, d, dx, dt) or elements.tricks(e, d, dx, dt):
			continue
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
				coop.tell(["attack", e.id])
				if d.has("hurry"):
					_scream(e, d)
				else:
					_spit(e, float(d.spit_speed), float(d.dmg), d.get("look", ""))
					e.volley = int(d.get("burst", 1)) - 1
					e.volley_t = float(d.get("burst_gap", 0.0))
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
				coop.tell(["wind", e.id])
				e.cd = d.attack_cd
				e.tele = {"x": e.x, "r": float(d.slam_radius)}      # drawn on the floor by the effects layer
			continue
		e.moving = absf(dx) > d.reach * 0.8
		if e.moving:
			e.x += float(sign(dx)) * pace * dt
		if absf(dx) < d.reach and e.cd <= 0.0:
			e.cd = d.attack_cd
			e.atk = 0.4
			coop.tell(["attack", e.id])
			match prey[1]:
				"mate": coop.wound(prey, float(d.dmg), e)
				"hero":
					_hurt(float(d.dmg))
					elements.sting(d, e.x)
				"friend": _hurt_friend(float(d.dmg))
				"camp": _hurt_camp(float(d.dmg))
	for i in range(enemies.size()):
		for j in range(i + 1, enemies.size()):
			var gap: float = enemies[j].x - enemies[i].x
			if absf(gap) < 0.5 and enemies[i].spot == 0.0 and enemies[j].spot == 0.0:
				var push := (0.5 - absf(gap)) * 0.5 * (1.0 if gap >= 0.0 else -1.0)
				if not hunt.owns(enemies[i]):
					enemies[i].x -= push
				if not hunt.owns(enemies[j]):
					enemies[j].x += push
	_bury()


## Takes the fallen out of the fight; they lie a while before they crumble.
func _bury() -> void:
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
	var rig: EnemyCast = e.node
	rig.scale.x = float(e.face) * rig.squeeze
	if e.atk > 0.0:                              # set to 0.4 at the moment of the blow
		if e.atk == 0.4:
			rig.strike = 0.0
		e.atk = maxf(0.0, e.atk - dt)
	var wind := 0.0
	if d.has("slam_radius"):
		wind = smoothstep(0.0, 0.7, 1.0 - e.slam / float(d.windup)) if e.slam > 0.0 else 0.0
	else:
		var near: bool = absf(prey_of(e)[0] - e.x) < maxf(float(d.reach) * 1.15, float(d.get("range", 0.0)))
		wind = smoothstep(0.0, 1.0, 1.0 - e.cd / WINDUP) if near and e.cd < WINDUP else 0.0
	wind = maxf(wind, moves.rise(e))
	if hunt.owns(e):
		wind = hunt.rise()
	if e.flash > e.lit:
		rig.hurt = 1.0
	e.lit = e.flash
	rig.set_wounds(clampf(1.0 - e.hp / e.hpmax, 0.0, 1.0))
	rig.set_flash(clampf(e.flash / 0.08, 0.0, 1.0) * 0.42)
	var coat := elements.coat(e)
	if hunt.owns(e):
		var look := hunt.dress()
		rig.set_tint(look[0])
		if coat[1] <= 0.0:
			coat = [look[1], look[2]]
	rig.set_coat(coat[0], coat[1])
	var fwd: float = (e.x - e.px) * float(e.face) if e.moving else 0.0
	e.px = e.x
	rig.feed = e.feed
	var tugs: int = rig.tugs
	rig.animate(dt if e.ice <= 0.0 else dt * 0.0 if not is_boss(e.kind) else dt * 0.5, e.moving, fwd, wind if e.hop <= 0.0 else 0.0)
	if rig.tugs != tugs:
		_blood(e.x + e.face * 0.75, 0.45, 5)
		sfx.play("gore", rng_fx.randf_range(1.15, 1.35), -9.0)


func _animate_hero(dt: float) -> void:
	var fwd := (hero_x - hero_px) * float(hero_face)
	hero_px = hero_x
	var step := int(gun.phase * 2.0)
	if step != step_n:
		step_n = step
		if mode == "play" and moving and dash_t <= 0.0:
			sfx.play("step")
	_dress_gun()
	var armed := gun.id != ""
	slash_fx = maxf(0.0, slash_fx - dt)
	gun.cut = 1.0 - slash_fx / SLASH_TIME
	gun.bitten = gun.fallen >= 0.0 and gnawed(hero_x)
	gun.aim = move_toward(gun.aim, 1.0 if mode == "play" and (armed or coop.down) and (fire_held() or idle_t < 0.35) else 0.0, dt * 8.0)
	gun.dash = move_toward(gun.dash, 1.0 if dash_t > 0.0 else 0.0, dt * 9.0)
	if inv > hero_inv:
		gun.hurt = 1.0
	hero_inv = inv
	gun.reload = 1.0 - reload_t / reload_d if reload_t > 0.0 and armed else -1.0
	gun.tick(dt, moving and dash_t <= 0.0 and mode == "play", fwd)
	_gun_events()


## Brings the bodies in line with the game: once a picture, however many steps were counted for it.
func _sync_nodes(dt: float) -> void:
	_owed += dt
	if not _shown:
		return
	dt = _owed
	_owed = 0.0
	hero.position = Vector3(hero_x, royale.high() if game_mode == "royale" else 0.0, 0.0)
	hero.rotation.z = royale.lean_of(hero_face, royale._dash_t > 0.0, gun) if game_mode == "royale" else 0.0
	hero.scale.x = float(hero_face)
	_animate_hero(dt)
	coop.sync(dt)
	gear.sync(dt)
	hero.visible = not gear.riding() and not (inv > 0.0 and int(inv * 18.0) % 2 == 0)
	if game_mode != "royale":
		gun.stance = 0
		gun.busy = false
		gun.climb = false
		gun.slide = false
		gun.air = 0.0
		gun.tilt = 0.0
	var aura: Dictionary = tuning.skins.get(costume(), {}).get("aura", {})
	if not aura.is_empty() and mode == "play" and hero.visible and rng_fx.randf() < dt * float(aura.rate):
		fxl.aura(hero_x - hero_face * 0.12, 2.35, aura, -hero_face if moving else 0)
	for e in enemies:
		var jump: float = sin(clampf(e.hop / float(tuning[e.kind].leap_time), 0.0, 1.0) * PI) * 0.75 if e.hop > 0.0 else 0.0
		e.node.position = Vector3(e.x + (rng_fx.randf_range(-0.05, 0.05) if e.zap > 0.0 else 0.0), jump + float(e.get("lift", 0.0)) + float(e.get("y", 0.0)), e.z)
		_animate_enemy(e, dt)
	shots.show_rounds(bullets + spits, elements.falls)
	for f in fx:
		var k: float = f.t / f.life
		if f.has("arc"):
			f.node.visible = k >= 0.0
			f.node.rotation.z = -0.25 * k * f.node.scale.x
			if f.node.material_override is ShaderMaterial:
				f.node.material_override.set_shader_parameter("gone", clampf(k, 0.0, 1.0))
				f.node.material_override.set_shader_parameter("run", k * 0.7)
				continue
			(f.node.material_override as StandardMaterial3D).albedo_color.a = 1.0 - k * k
	if goal == "reach" and mode == "play":
		left_edge = maxf(left_edge, cam.position.x - cam_half_w())
	_sync_guests(dt)
	var target := cam_goal()
	cam.position.x = lerpf(cam.position.x, target, minf(1.0, dt * 6.0))
	shake = maxf(0.0, shake - dt * 3.0)
	if not meta.s.set.shake:
		shake = 0.0
	var jolt := maxf(shake, bg_pic.rumble * 0.16)
	if game_mode == "royale":
		cam_up = lerpf(cam_up, royale.view_up(), minf(1.0, dt * 5.0))
	elif cam_up != 0.0:
		cam_up = 0.0
	cam.position.y = CAM_Y + cam_up + sin(bg_pic.clock * 90.0) * jolt * 0.12
	cam.position.x += cos(bg_pic.clock * 70.0) * shake * 0.1
	_lean(dt)
	_place_pictures()


## The picture leans in on the boss and back; the canvases behind and before the figures grow with it.
func _lean(dt: float) -> void:
	var to := hunt.lean()
	if is_equal_approx(lean, to) and to == 1.0:
		return
	lean = lerpf(lean, to, minf(1.0, dt * 3.5)) if absf(lean - to) > 0.001 else to
	cam.size = CAM_SIZE / lean
	var vs := get_viewport().get_visible_rect().size
	for layer in [bg_layer, near_layer]:
		layer.transform = Transform2D(0.0, Vector2(lean, lean), 0.0, vs * 0.5 * (1.0 - lean))


# ---------------------------------------------------------------- journeys, the survivor and the camp
## Puts the survivor or the camp of this run on the lane.
func _place_guests() -> void:
	if friend.has("node"):
		friend.node.queue_free()
	friend = {}
	camp = {}
	if rule() == "escort":
		var rig := EnemyCast.new()
		rig.setup("survivor", float(meta.d.escort.height))
		_add_shadow(rig, 1.3)
		add_child(rig)
		friend = {"node": rig, "x": 3.4, "px": 3.4, "hp": float(meta.d.escort.hp) * (1.0 + (stage.dmg() - 1.0) * 0.8), "hpmax": float(meta.d.escort.hp) * (1.0 + (stage.dmg() - 1.0) * 0.8), "face": 1, "flash": 0.0, "moving": false, "calm": 0.0}
	elif rule() == "defend":
		var strong := float(meta.d.defend.hp) * (1.0 + (stage.dmg() - 1.0) * 0.8)
		camp = {"x": 3.0, "hp": strong, "hpmax": strong, "flash": 0.0}


## Whom an enemy goes for: [x, "hero" | "friend" | "camp"], the nearest one.
func prey_of(e: Dictionary) -> Array:
	if coop.active():
		return coop.prey(e.x)
	var best := [hero_x, "hero"]
	if not friend.is_empty() and absf(friend.x - e.x) < absf(hero_x - e.x):
		best = [friend.x, "friend"]
	if not camp.is_empty() and hero_x < camp.x + 0.5 or not camp.is_empty() and hero_x > e.x and e.x - camp.x < hero_x - e.x:
		best = [camp.x, "camp"]
	return best


func _hurt_friend(dmg: float) -> void:
	if friend.flash > 0.0:
		return
	friend.hp = maxf(0.0, friend.hp - dmg * float(meta.d.escort.soft))
	friend.flash = 0.5
	friend.calm = 0.0
	friend.node.hurt = 1.0
	sfx.play("hurt", 1.35)
	_floater(friend.x, 2.9, Words.t("АЙ!"), Color(1.0, 0.7, 0.4))


func _hurt_camp(dmg: float) -> void:
	camp.hp = maxf(0.0, camp.hp - dmg)
	camp.flash = 1.0
	shake = maxf(shake, 0.3)
	sfx.play("hit", 0.7)
	fxl.splinters(camp.x, 1.0)


## The survivor keeps close behind the hero, cowers when a monster is near and catches her breath in quiet moments.
func _friend_update(dt: float) -> void:
	if not camp.is_empty():
		camp.flash = maxf(0.0, camp.flash - dt * 4.0)
	if friend.is_empty():
		return
	var f := friend
	f.flash = maxf(0.0, f.flash - dt)
	f.calm += dt
	if f.calm > 5.0 and f.hp < f.hpmax:
		f.hp = minf(f.hpmax, f.hp + float(meta.d.escort.regen) * dt)
	var want := hero_x - 1.5
	var gap: float = want - f.x
	if f.moving:
		f.moving = absf(gap) > 0.15
	else:
		f.moving = absf(gap) > 0.7
	if f.moving:
		var v := float(meta.d.escort.speed) * (1.5 if absf(gap) > 3.5 else 1.0)
		f.x += clampf(gap, -v * dt, v * dt)
		f.face = 1 if gap > 0.0 else -1
	else:
		f.face = 1
	f.x = maxf(f.x, left_edge + EDGE * 0.6)


func _sync_guests(dt: float) -> void:
	if friend.is_empty():
		return
	var f := friend
	var scared: bool = not f.moving and enemies.any(func(e: Dictionary) -> bool: return absf(e.x - f.x) < 2.4)
	f.node.position = Vector3(f.x, 0.0, -0.02)
	f.node.scale.x = float(f.face)
	f.node.set_flash(clampf(f.flash * 2.0 - 0.6, 0.0, 0.4))
	f.node.animate(dt, f.moving, (f.x - f.px) * f.face, 1.0 if scared else 0.0)
	f.px = f.x


## The road to the plane: enemies trickle in, an ambush waits every so many metres, the last stretch is the hardest.
func _trip_update(dt: float) -> void:
	var t := trip()
	var done := clampf((hero_x - 5.0) / maxf(1.0, finish_x() - 5.0), 0.0, 1.0)
	phase = "fight"
	wave = 1 + int(done * 3.99)
	if rule() == "ride":
		_ride_update()
	for e in enemies.duplicate():                # those left far behind give up
		if e.x < left_edge - 9.0:
			e.node.queue_free()
			enemies.erase(e)
	if hero_x >= trip_next:
		trip_next += float(t.ambush) * rng.randf_range(0.8, 1.2)
		for i in range(2 + int(done * 3.0) + mini(mode_level(rule()) / 3, 2)):
			queue.append(_trip_kind(done))
		_floater(hero_x, 3.6, Words.t("ЗАСАДА!"), Color(1.0, 0.5, 0.3))
		sfx.play("wave")
	trip_t -= dt
	if trip_t <= 0.0 and enemies.size() < int(tuning.max_alive):
		if not queue.is_empty():
			_spawn(queue.pop_back())
			trip_t = 0.35
		else:
			_spawn(_trip_kind(done))
			trip_t = lerpf(float(t.every[0]), float(t.every[1]), done) / (1.0 + 0.05 * mini(mode_level(rule()) - 1, 10))
	if hero_x >= finish_x():
		if not friend.is_empty() and friend.x < finish_x() - 4.0:
			return
		lift_t = 0.0
		if rule() == "ride":
			sfx.play("level")
			sfx.play("chest", 0.6)
			return
		hero.visible = false
		if not friend.is_empty():
			friend.node.visible = false
		sfx.play("level")
		sfx.play("engine")
		fxl.sparkle(finish_x() + 1.0, 1.2, Color(1.0, 0.85, 0.4))


## An enemy for this part of the road: the further, the nastier.
func _trip_kind(done: float) -> String:
	var steps: Array = trip().crowd
	var list: Array = steps[mini(int(done * steps.size()), steps.size() - 1)]
	return list[rng.randi() % list.size()]


## The carriage he has reached, 1 for the first, and how many there are on this way.
func carriage() -> Array:
	var cars: Dictionary = Place3D.places()[bg].cars
	return [1 + Place3D.TrainCar.passed(cars, hero_x), 1 + Place3D.TrainCar.passed(cars, finish_x())]


## Walking through the train: every new carriage is called out, and near the last door the train slows down.
func _ride_update() -> void:
	var now := carriage()
	if now[0] != ride_car:
		ride_car = now[0]
		if ride_car > 1:
			_floater(hero_x, 4.2, Words.t("ВАГОН %d ИЗ %d") % now, Color(1.0, 0.85, 0.4))
			sfx.play("wave", 1.3)
	bg_pic.go = minf(bg_pic.go, clampf((finish_x() - hero_x) / float(trip().brake), 0.0, 1.0))


## The train stands, the door slides open and he steps out into the light.
func _step_out(dt: float) -> void:
	bg_pic.go = 0.0
	if bg_pic.car != null:
		bg_pic.car.open = smoothstep(0.0, 1.0, lift_t / 0.7)
	hero.visible = lift_t < 1.1
	shake = 0.0
	_fx_update(dt)
	_sync_nodes(dt)
	hero.visible = lift_t < 1.1
	if lift_t >= 1.1 and lift_t - dt < 1.1:
		fxl.sparkle(hero_x, 1.2, Color(1.0, 0.85, 0.4))
	if lift_t > 2.4:
		_win()


## The plane rolls, lifts off and the run is won.
func _lift_update(dt: float) -> void:
	lift_t += dt
	moving = false
	for e in enemies:
		e.moving = false
	if rule() == "ride":
		_step_out(dt)
		return
	shake = maxf(shake, 0.25 * clampf(1.5 - absf(lift_t - 1.0), 0.0, 1.0))
	if fmod(lift_t, 0.08) < dt:
		fxl.dust(finish_x() + plane_at().x + 2.0, 1.0, 3.0)
	_fx_update(dt)
	_sync_nodes(dt)
	hero.visible = false
	if lift_t > 2.8:
		_win()


## How far the plane has flown from where it stood, world units.
func plane_at() -> Vector2:
	var t := maxf(0.0, lift_t - 0.7)
	return Vector2(2.6 * t * t, 1.5 * pow(maxf(0.0, t - 0.7), 2.0))


## The singer's cry: the others hurry, and it hurts whoever stands close.
func _scream(e: Dictionary, d: Dictionary) -> void:
	coop.tell(["scream", e.get("id", 0)])
	sfx.play("roar", 1.7)
	fxl.wail(e.x + e.face * 0.9, 1.9, float(e.face))
	bg_pic.startle()
	for o in enemies:
		if o != e and absf(o.x - e.x) < 9.0:
			o.rush = 3.5
	if absf(hero_x - e.x) < float(d.near):
		_hurt(float(d.dmg))
	if not friend.is_empty() and absf(friend.x - e.x) < float(d.near):
		_hurt_friend(float(d.dmg))


## Gas cylinders go off a moment after their owner falls; the blast makes no difference between friend and foe.
func _blasts_update(dt: float) -> void:
	for b in blasts.duplicate():
		b.t -= dt
		if b.t > 0.0:
			continue
		blasts.erase(b)
		sfx.play("boom", 1.15)
		shake = maxf(shake, 0.8)
		fxl.boom(b.x, b.r)
		bg_pic.flare(b.x, 1.0, Color(1.0, 0.6, 0.2), 12.0, 5.0, 4.0)
		for e in enemies.duplicate():
			if not coop.guest() and e.hp > 0.0 and absf(e.x - b.x) < b.r:
				_damage(e, b.dmg, "grenade", "")
		if not b.get("ours", false) and absf(hero_x - b.x) < b.r * 0.8:
			_hurt(b.dmg * 0.3)
		if not b.get("ours", false) and not friend.is_empty() and absf(friend.x - b.x) < b.r * 0.7:
			_hurt_friend(b.dmg * 0.2)


## Chance of a medkit or ammo crate when a zombie dies (tuning.loot).
func _drop_loot(e: Dictionary) -> void:
	var lt: Dictionary = tuning.loot
	var chance := float(lt.drop) * (4.0 if is_big(e.kind) else 1.0) * mod_v("drop", 1.0)
	if randf() > chance:
		return
	var kind := "medkit" if randf() < float(lt.medkit_share) else "ammo"
	var lx := clampf(float(e.x), left_edge + 1.0, lane + CAM_OVER - 1.0)
	loot.append({"x": lx, "kind": kind, "t": 0.0})


## Bobbing pickups; walk over one to take it, they vanish after a while.
func _loot_update(dt: float) -> void:
	var lt: Dictionary = tuning.loot
	for l in loot.duplicate():
		l.t += dt
		var gone: bool = l.t > float(lt.life)
		if absf(l.x - hero_x) < reach() and not gone:
			if l.kind == "medkit":
				_bark("medkit")
				var heal := float(lt.heal) * (1.0 + (meta.skill("heal") + _axis("armor", 1)) / 100.0)
				hp = minf(hp + heal, hp_max)
				coop.share(heal)
				_floater(l.x, 2.2, "+%d HP" % int(heal), Color(0.4, 1.0, 0.5))
			else:
				for g in ammo.keys():
					if int(ammo[g]) >= 0:
						ammo[g] = int(ammo[g]) + int(ceil(gun_ammo(g) * float(lt.ammo_frac)))
				grenades += 1 if loadout.has("grenade") else 0
				cryos += 1 if loadout.has("cryo") else 0
				_floater(l.x, 2.2, Words.t("ПАТРОНЫ"), Color(1.0, 0.85, 0.3))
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
	return "+%d %s" % [n, Words.count(n, "кристалл", "кристалла", "кристаллов")]


## XP needed to climb from `level` to the next one (tuning.xp).
func xp_for_level(level: int) -> int:
	var first: Array = tuning.xp.level_first
	if level <= first.size():
		return int(first[level - 1])
	return int(tuning.xp.level_base) + int(tuning.xp.level_step) * (level - first.size() - 1)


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
	meta.s.pass_xp += amount
	var ups: int = level_info(total_xp).level - before
	total_gems += ups * int(tuning.xp.level_gems)
	meta.best("level", before + ups)
	return {"xp": amount, "ups": ups}


## Half the visible world width: the camera is orthographic with a fixed height, so wider phones see more.
func cam_half_w() -> float:
	var vs := get_viewport().get_visible_rect().size
	return CAM_SIZE * vs.x / vs.y * 0.5


## The hero says a short line (tuning.barks) over his head; one at a time unless forced.
func _bark(kind: String, force := false) -> void:
	if hunt.on():                                # the words over a hunt are advice, nothing lies on them
		return
	if bark_t > 0.0 and not force:
		return
	var lines: Array = tuning.barks.get(kind, [])
	if lines.is_empty():
		return
	bark_t = float(tuning.barks.cooldown)
	sfx.play("talk", float(meta.d.voices.get(meta.hero().id, 1.0)))
	_floater(hero_x, 3.6, String(lines[rng.randi() % lines.size()]), Color(1.0, 1.0, 0.85))
