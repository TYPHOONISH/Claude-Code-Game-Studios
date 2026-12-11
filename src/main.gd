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
var mode := "play"          # play | over | win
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
	_start_run()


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


func _make_hero() -> Node3D:
	var n := Node3D.new()
	_part(n, _capsule(0.38, 1.3), Vector3(0, 1.0, 0), Color(0.18, 0.18, 0.22))            # jacket
	_part(n, _box(0.8, 0.12, 0.6), Vector3(0, 0.95, 0), Color(0.55, 0.55, 0.6))            # grey band
	_part(n, _sphere(0.42), Vector3(0, 1.85, 0), Color(0.96, 0.84, 0.75))                   # head
	_part(n, _sphere(0.45), Vector3(-0.04, 2.0, -0.04), Color(0.09, 0.09, 0.11), Vector3(1.0, 0.6, 1.0))  # hair
	_part(n, _box(0.12, 0.3, 0.1), Vector3(0.12, 2.15, 0.2), Color(0.97, 0.97, 0.97))      # white streak
	_part(n, _box(0.3, 0.12, 0.6), Vector3(0.12, 0.08, 0), Color(0.88, 0.14, 0.18))        # shoes
	_part(n, _box(0.3, 0.12, 0.6), Vector3(-0.12, 0.08, 0), Color(0.88, 0.14, 0.18))
	_part(n, _box(0.28, 0.7, 0.5), Vector3(-0.5, 1.1, 0), Color(0.3, 0.3, 0.36))           # backpack
	_part(n, _box(0.7, 0.14, 0.14), Vector3(0.55, 1.2, 0), Color(0.55, 0.55, 0.62))        # pistol
	_part(n, _box(0.2, 0.2, 0.2), Vector3(0.35, 1.2, 0), Color(0.88, 0.14, 0.18))          # red cuff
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
	enemies.clear()
	bullets.clear()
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
	if mode != "play":
		end_t += dt
		if end_t > 0.6 and (ui.consume("tap") or Input.is_physical_key_pressed(KEY_ENTER)):
			end_t = 0.0
			_start_run()
		_sync_nodes(dt)
		return
	play_time += dt
	_hero_update(dt)
	_wave_update(dt)
	_bullets_update(dt)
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
	if fire_held() and not target.is_empty():
		hero_face = 1 if target.x >= hero_x else -1
	if fire_held() and fire_cd <= 0.0 and dash_t <= 0.0:
		var p: Dictionary = tuning.pistol
		fire_cd = p.rate
		var b := MeshInstance3D.new()
		b.mesh = _sphere(0.09)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1.0, 0.95, 0.66)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b.material_override = m
		add_child(b)
		bullets.append({"node": b, "x": hero_x + hero_face * 0.9, "v": hero_face * float(p.bullet_speed),
			"life": float(p.range) / float(p.bullet_speed), "dmg": float(p.dmg)})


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


func _sync_nodes(dt: float) -> void:
	hero.position = Vector3(hero_x, 0.0, 0.0)
	hero.rotation_degrees.y = 0.0 if hero_face > 0 else 180.0
	hero.position.y = absf(sin(walk_t * 12.0)) * 0.08 if moving else 0.0
	hero.visible = not (inv > 0.0 and int(inv * 18.0) % 2 == 0)
	for e in enemies:
		e.node.position = Vector3(e.x, absf(sin(play_time * 5.0 + e.seed)) * 0.05, 0.0)
		e.node.rotation_degrees.y = 0.0 if e.face > 0 else 180.0
	for b in bullets:
		b.node.position = Vector3(b.x, MUZZLE_Y, 0.0)
	var target := clampf(hero_x, 8.0, WORLD_W - 8.0)
	cam.position.x = lerpf(cam.position.x, target, minf(1.0, dt * 6.0))
