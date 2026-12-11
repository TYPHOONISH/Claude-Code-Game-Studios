extends Node3D
## Vesperrot, first slice in Godot: one lane, 3D look with thick outlines, played like 2D.
## The hero walks left and right only; walkers come in waves; the pistol auto-aims.
## All numbers come from res://assets/data/tuning.json (data-driven, never hardcoded here).

const TUNING_PATH := "res://assets/data/tuning.json"
const OUTLINE_SHADER := preload("res://assets/shaders/outline.gdshader")
const WORLD_W := 30.0                 # world units; one unit is 80 px of the browser prototype
const MUZZLE_Y := 1.3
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
var combo := 0
var combo_t := 0.0
var best_combo := 0
var play_time := 0.0
var mode := "loadout"       # loadout | play | over | win
var loadout: Array = []     # up to loadout_max items: pistol rifle shotgun katana grenade
var sel := "pistol"         # the gun the fire button uses
var ammo := {}
var grenades := 0
var slash_cd := 0.0
var slash_fx := 0.0
var slash_node: MeshInstance3D
var nades: Array = []       # {node, x, y, vx, vy, t}
var fx: Array = []          # {node, t, life}
const GUNS := ["pistol", "rifle", "shotgun"]
const HELD := ["pistol", "rifle", "shotgun", "katana"]   # items the fire button uses once selected
const ITEM_NAMES := {"pistol": "Пистолет", "rifle": "Автомат", "shotgun": "Дробовик", "katana": "Катана", "grenade": "Граната"}
var end_t := 0.0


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
	loadout = (tuning.loadout_default as Array).duplicate()
	_start_run()
	mode = "loadout"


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
	cam.size = 9.0
	cam.position = Vector3(8.0, 2.8, 14.0)
	cam.current = true
	add_child(cam)
	var world := Node3D.new()
	add_child(world)
	_part(world, _box(WORLD_W + 20.0, 2.0, 8.0), Vector3(WORLD_W * 0.5, -1.0, 0.0), Color(0.11, 0.06, 0.12))
	var moon := _part(world, _sphere(2.0), Vector3(20.0, 6.5, -8.0), Color(1.0, 0.16, 0.29))
	moon.scale = Vector3.ONE
	for i in range(-2, 20):                   # skyline behind the lane
		var h := 3.0 + float((i * 7) % 5)
		_part(world, _box(1.6, h, 1.0), Vector3(i * 2.0 + 0.5, h * 0.5, -4.0), Color(0.16, 0.04, 0.14))
	for i in range(0, 8):                     # perimeter wall panels with a neon strip
		_part(world, _box(3.8, 3.0, 0.4), Vector3(i * 4.2 + 1.0, 1.5, -1.8), Color(0.17, 0.09, 0.15))
		_part(world, _box(3.6, 0.08, 0.1), Vector3(i * 4.2 + 1.0, 2.2, -1.55), Color(1.0, 0.16, 0.35))
	hero = _make_hero()
	add_child(hero)


## The hero is a model made in Blender (assets/models/hero/hero.glb): 61 parts, no skeleton, Z-up,
## facing -Y, one arm on the +X side. Parts are regrouped under hip and shoulder pivots so the legs
## and the arm can swing; the whole model is turned to Y-up, faced to +X and mirrored so the arm
## is on the camera side.
const HERO_LEGS_L := ["L_sneaker_red", "L_sneaker_toe", "L_sole", "L_lace_0", "L_lace_1", "L_cargo_leg", "L_knee_panel", "L_cargo_pocket", "L_pocket_flap"]
const HERO_LEGS_R := ["R_sneaker_red", "R_sneaker_toe", "R_sole", "R_lace_0", "R_lace_1", "R_cargo_leg", "R_knee_panel", "R_cargo_pocket", "R_pocket_flap"]
const HERO_ARM := ["upper_sleeve", "fore_sleeve", "red_cuff", "hand", "thumb"]
var hero_leg_l: Node3D
var hero_leg_r: Node3D
var hero_arm: Node3D
var outline_cache := {}


func _outline_for(t: float) -> ShaderMaterial:
	if not outline_cache.has(t):
		var m := ShaderMaterial.new()
		m.shader = OUTLINE_SHADER
		m.set_shader_parameter("thickness", t)
		outline_cache[t] = m
	return outline_cache[t]


func _style_model(n: Node) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		var size := mi.get_aabb().get_longest_axis_size()
		var th := 0.0 if size < 0.12 else (0.012 if size < 0.3 else (0.025 if size < 0.6 else 0.04))
		for i in range(mi.mesh.get_surface_count()):
			var m := (mi.mesh.surface_get_material(i) as StandardMaterial3D).duplicate() as StandardMaterial3D
			m.vertex_color_use_as_albedo = true
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			if th > 0.0:
				m.next_pass = _outline_for(th)
			mi.set_surface_override_material(i, m)
	for c in n.get_children():
		_style_model(c)


func _pivot(world: Node3D, pos: Vector3, names: Array) -> Node3D:
	var p := Node3D.new()
	p.position = pos
	world.add_child(p)
	for nm in names:
		var part: Node3D = world.get_node(nm)
		world.remove_child(part)
		p.add_child(part)
		part.position = -pos
	return p


func _make_hero() -> Node3D:
	var n := Node3D.new()                       # mirrored with hero_face
	var yaw := Node3D.new()
	yaw.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	yaw.scale = Vector3.ONE * float(tuning.hero.model_scale)
	n.add_child(yaw)
	var orient := Node3D.new()                  # Z-up to Y-up
	orient.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	yaw.add_child(orient)
	var flip := Node3D.new()                    # arm to the camera side
	flip.scale = Vector3(-1.0, 1.0, 1.0)
	orient.add_child(flip)
	var inst: Node3D = (load("res://assets/models/hero/hero.glb") as PackedScene).instantiate()
	var world: Node3D = inst.get_node("world")
	inst.remove_child(world)
	inst.free()
	flip.add_child(world)
	_style_model(world)
	hero_leg_l = _pivot(world, Vector3(-0.27, 0.0, 1.1), HERO_LEGS_L)
	hero_leg_r = _pivot(world, Vector3(0.27, 0.0, 1.1), HERO_LEGS_R)
	hero_arm = _pivot(world, Vector3(0.6, 0.0, 1.85), HERO_ARM)
	_part(hero_arm, _box(0.12, 0.14, 0.5), Vector3(0.06, -0.04, -1.15), Color(0.55, 0.55, 0.62)).position += Vector3(0.0, 0.0, 0.0)
	return n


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
		e.node.queue_free()
	for b in bullets:
		b.node.queue_free()
	for n in nades:
		n.node.queue_free()
	for f in fx:
		f.node.queue_free()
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
	var th: Dictionary = tuning.hero
	hp_max = th.hp_max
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
	combo = 0
	combo_t = 0.0
	best_combo = 0
	play_time = 0.0
	mode = "play"
	rng.seed = 1


func _wave_queue(n: int) -> Array:
	var q: Array = []
	var def: Dictionary = tuning.waves[n - 1]
	for kind in def:
		for i in int(def[kind]):
			q.append(kind)
	return q


func _spawn(kind: String) -> void:
	var left := rng.randf() < 0.5
	var x := cam.position.x + (-9.5 if left else 9.5)
	var node := _make_walker()
	add_child(node)
	var d: Dictionary = tuning[kind]
	enemies.append({"node": node, "x": clampf(x, -1.0, WORLD_W + 1.0), "hp": float(d.hp), "cd": 1.0 + rng.randf(),
		"face": 1, "flash": 0.0, "kind": kind, "seed": rng.randf() * 10.0})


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
	if mode == "loadout":
		_loadout_update()
		_sync_nodes(dt)
		return
	if mode != "play":
		end_t += dt
		if end_t > 0.6 and (ui.consume("tap") or Input.is_physical_key_pressed(KEY_ENTER)):
			end_t = 0.0
			mode = "loadout"
		_sync_nodes(dt)
		return
	play_time += dt
	_hero_update(dt)
	_wave_update(dt)
	_bullets_update(dt)
	_nades_update(dt)
	_fx_update(dt)
	_enemies_update(dt)
	if combo > 0:
		combo_t -= dt
		if combo_t <= 0.0:
			combo = 0
	if hp <= 0.0:
		mode = "over"
		end_t = 0.0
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
		hero_x += a * th.speed * dt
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
		elif fire_cd <= 0.0 and ammo.has(sel) and ammo[sel] != 0:
			_shoot(sel)


func _shoot(gun: String) -> void:
	var p: Dictionary = tuning[gun]
	fire_cd = p.rate
	if ammo[gun] > 0:
		ammo[gun] -= 1
	var n := int(p.get("pellets", 1))
	for i in range(n):
		var b := MeshInstance3D.new()
		b.mesh = _sphere(0.09)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.95, 0.66)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b.material_override = m
		add_child(b)
		var v := float(p.bullet_speed) * (1.0 + (rng.randf() - 0.5) * 0.25 if n > 1 else 1.0)
		bullets.append({"node": b, "x": hero_x + hero_face * 0.9, "y": MUZZLE_Y + ((rng.randf() - 0.5) * 0.5 if n > 1 else 0.0),
			"v": hero_face * v, "life": float(p.range) / float(p.bullet_speed), "dmg": float(p.dmg)})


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
	slash_fx = 0.2
	var target := _nearest_enemy()
	if not target.is_empty() and absf(target.x - hero_x) < k.range + 1.5:
		hero_face = 1 if target.x >= hero_x else -1
	for e in enemies:
		var dx: float = (e.x - hero_x) * hero_face
		if e.hp > 0.0 and dx > -0.3 and dx < k.range:
			_damage(e, k.dmg)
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
	var gd: Dictionary = tuning.grenade
	for e in enemies:
		if e.hp > 0.0 and absf(e.x - x) < gd.radius:
			_damage(e, gd.dmg)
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


func _fx_update(dt: float) -> void:
	var keep: Array = []
	for f in fx:
		f.t += dt
		if f.t >= f.life:
			f.node.queue_free()
		else:
			keep.append(f)
	fx = keep


func _loadout_update() -> void:
	for id in ITEM_NAMES:
		if ui.consume("pick_" + id):
			if loadout.has(id):
				loadout.erase(id)
			elif loadout.size() < int(tuning.loadout_max):
				loadout.append(id)
	if ui.consume("go") and not loadout.is_empty():
		_start_run()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1: use_slot(0)
			KEY_2: use_slot(1)
			KEY_3: use_slot(2)
			KEY_H:
				use_slot(loadout.find("katana"))
			KEY_L:
				use_slot(loadout.find("grenade"))
			KEY_ENTER:
				if mode == "loadout":
					ui._edges["go"] = true


func _wave_update(dt: float) -> void:
	match phase:
		"banner":
			phase_t -= dt
			if phase_t <= 0.0:
				wave += 1
				if wave > tuning.waves.size():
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
				phase = "gap"
				phase_t = 2.4
		"gap":
			phase_t -= dt
			if phase_t <= 0.0:
				phase = "banner"
				phase_t = 2.2


func _win() -> void:
	mode = "win"
	end_t = 0.0


func _bullets_update(dt: float) -> void:
	for b in bullets:
		b.x += b.v * dt
		b.life -= dt
		for e in enemies:
			if e.hp > 0.0 and absf(b.x - e.x) < 0.6:
				_damage(e, b.dmg)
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
	if e.hp <= 0.0:
		kills += 1
		combo += 1
		combo_t = tuning.combo_window
		best_combo = maxi(best_combo, combo)
		coins += int(tuning.coin_value) * (1 + combo / 5)


func _enemies_update(dt: float) -> void:
	for e in enemies:
		var d: Dictionary = tuning[e.kind]
		e.flash = maxf(0.0, e.flash - dt)
		e.cd = maxf(0.0, e.cd - dt)
		var dx: float = hero_x - e.x
		e.face = 1 if dx >= 0.0 else -1
		if absf(dx) > d.reach * 0.8:
			e.x += float(sign(dx)) * d.speed * dt
		if absf(dx) < d.reach and e.cd <= 0.0:
			e.cd = d.attack_cd
			if inv <= 0.0 and dash_t <= 0.0:
				hp -= d.dmg
				inv = tuning.hero.hurt_inv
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
			e.node.queue_free()
	enemies = alive


func _animate_hero(dt: float) -> void:
	var swing := sin(walk_t * 11.0) * 0.75 if moving else 0.0
	hero_leg_l.rotation.x = lerpf(hero_leg_l.rotation.x, -swing, minf(1.0, dt * 25.0))
	hero_leg_r.rotation.x = lerpf(hero_leg_r.rotation.x, swing, minf(1.0, dt * 25.0))
	var target := -0.2 + swing * 0.35
	if mode == "play" and sel != "katana" and fire_held():
		target = -1.5
	if slash_fx > 0.0:
		slash_fx = maxf(0.0, slash_fx - dt)
		target = -2.7 + 2.3 * (1.0 - slash_fx / 0.2)
	hero_arm.rotation.x = lerpf(hero_arm.rotation.x, target, minf(1.0, dt * 22.0))


func _sync_nodes(dt: float) -> void:
	hero.position = Vector3(hero_x, 0.0, 0.0)
	hero.scale.x = float(hero_face)
	_animate_hero(dt)
	hero.position.y = absf(sin(walk_t * 12.0)) * 0.08 if moving else 0.0
	hero.visible = not (inv > 0.0 and int(inv * 18.0) % 2 == 0)
	for e in enemies:
		e.node.position = Vector3(e.x, absf(sin(play_time * 5.0 + e.seed)) * 0.05, 0.0)
		e.node.rotation_degrees.y = 0.0 if e.face > 0 else 180.0
	for g in nades:
		g.node.position = Vector3(g.x, g.y, 0.0)
	for f in fx:
		var k: float = f.t / f.life
		if f.node.mesh is SphereMesh:
			f.node.scale = Vector3.ONE * (0.4 + k * 0.6)
	for b in bullets:
		b.node.position = Vector3(b.x, b.y, 0.0)
	var target := clampf(hero_x, 8.0, WORLD_W - 8.0)
	cam.position.x = lerpf(cam.position.x, target, minf(1.0, dt * 6.0))
