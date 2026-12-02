extends CharacterBody2D
## 주인공: 8방향 이동, 마우스 조준, 좌클릭 연속 공격, 우클릭 무기 스킬, Space 무적 대시.
## 무기는 WeaponPivot에 붙어 조준 방향으로 360도 돈다.
## 공격 수치는 전부 data/combat_build_master.json에서 읽는다(무기, 3슬롯 룬, 원소).

signal loadout_changed

const HERO := "res://assets/sprites/hero/hero_%s_r%d_c%d.png"
const ICON_ANGLE := PI / 4.0          # 무기 아이콘 원본은 오른쪽 위(-45도)를 본다
const SKILL_COLOR := Color(1.0, 0.9, 0.55)

@onready var spr: Sprite2D = $Sprite
@onready var pivot: Node2D = $WeaponPivot
@onready var weapon_spr: Sprite2D = $WeaponPivot/Weapon
@onready var offhand: Sprite2D = $WeaponPivot/Offhand

var can_move := true          # 패널이 열려 있으면 false (이동·전투 모두 멈춤)
var hp := 100.0
var shield := 0.0
var aim := Vector2.RIGHT
var facing := "down"          # down | up | side
var facing_left := false

var dash_cd := 0.0
var skill_cd := 0.0
var skill_charges := 1
var guarding := false

var _frames: Dictionary = {}
var _single := false          # 특수 갑옷 4종은 정면 그림 한 장뿐
var _walk_t := 0.0
var _moving := false
var _squash: Tween
var _pose_t := 0.0            # 공격 포즈 유지 시간
var _since_attack := 99.0

var _atk_cd := 0.0
var _combo := 0
var _combo_reset := 0.0
var _swing := 0.0             # 무기 휘두르기 각도(조준 기준)
var _swing_dir := 1.0
var _spin := false
var _kick := 0.0              # 활·지팡이 반동
var _basic_hits := 0
var _next_crit := false
var _impact := 0.0            # 이번 프레임에 낼 타격감 세기(0이면 없음)
var _impact_crit := false

var _dash_t := 0.0
var _dash_dir := Vector2.ZERO
var _dash_speed := 0.0
var _ghost_t := 0.0
var _invuln := 0.0

var _skill_lock := 0.0        # 스킬 시전 중에는 기본 공격을 막는다
var _speed_mult := 1.0
var _skill_seen: Dictionary = {}   # 이번 시전에서 부여 룬 효과를 이미 받은 적
var _zone: Dictionary = {}    # 연막 등 내가 깔아 둔 장판
var _orbs: Array = []
var _orb_t := 0.0
var _orb_tick := 0.0
var _orb_def: Dictionary = {}
var _auto_t := 0.0


func _ready() -> void:
	refresh_look()
	refresh_loadout()


func fx_root() -> Node:
	var n := get_parent().get_node_or_null("Fx")
	return n if n != null else get_parent()


func center() -> Vector2:
	return global_position + Vector2(0, -13)


# ---------------------------------------------------------------- 외형·무기
func refresh_look() -> void:
	var g := Game.gender
	_single = Game.armor_look != "wanderer"
	if _single:
		var tex: Texture2D = load(Game.look_info(Game.armor_look)[g])
		_frames = {"down": [tex, tex], "up": [tex, tex], "side": [tex, tex], "attack": [tex, tex], "dash": [tex, tex]}
	else:
		_frames = {
			"down": [load(HERO % [g, 0, 0]), load(HERO % [g, 0, 1])],
			"up": [load(HERO % [g, 0, 2]), load(HERO % [g, 0, 3])],
			"side": [load(HERO % [g, 0, 4]), load(HERO % [g, 0, 5])],
			"dash": [load(HERO % [g, 1, 0]), load(HERO % [g, 1, 1])],
			"attack": [load(HERO % [g, 0, 4]), load(HERO % [g, 0, 5])],
		}
	spr.texture = _frames["down"][0]
	spr.scale = Vector2.ONE


func refresh_loadout() -> void:
	var tex := Game.weapon_icon()
	weapon_spr.texture = tex
	offhand.visible = Game.weapon_class == "daggers"
	offhand.texture = tex
	if Game.weapon_class == "bow":
		# 활은 가운데를 쥐고, 시위 반대쪽(그림의 왼쪽 위)이 조준 방향을 보게 돌린다
		weapon_spr.offset = Vector2(-16, -16)
		weapon_spr.rotation = 3.0 * PI / 4.0
		weapon_spr.position = Vector2(9, 0)
	else:
		# 손잡이(그림의 왼쪽 아래)가 피벗에 오도록
		weapon_spr.offset = Vector2(-5, -27)
		weapon_spr.rotation = ICON_ANGLE
		weapon_spr.position = Vector2(5, 3 if Game.weapon_class == "daggers" else 0)
	weapon_spr.scale = Vector2(0.72, 0.72)
	offhand.offset = weapon_spr.offset
	offhand.rotation = ICON_ANGLE
	offhand.scale = weapon_spr.scale
	offhand.position = Vector2(5, -5)
	var glow := Game.element_color(Game.weapon_element) if Game.weapon_element != "" else Color.WHITE
	weapon_spr.modulate = Color.WHITE.lerp(glow, 0.35)
	offhand.modulate = weapon_spr.modulate
	_combo = 0
	skill_charges = Game.skill_max_charges()
	skill_cd = 0.0
	_clear_orbs()
	hp = minf(hp, Game.max_hp()) if hp < Game.max_hp() else Game.max_hp()
	loadout_changed.emit()


# ---------------------------------------------------------------- 매 프레임
func _physics_process(delta: float) -> void:
	_tick(delta)
	_update_aim()
	var input := Vector2.ZERO
	if can_move:
		input = Input.get_vector("move_left", "move_right", "move_up", "move_down")

	if _dash_t > 0.0:
		_dash_t -= delta
		velocity = _dash_dir * _dash_speed
		_ghost_t -= delta
		if _ghost_t <= 0.0:
			_ghost_t = 0.03
			_ghost()
	else:
		velocity = input * float(Game.combat["player_base"]["move_speed"]) * _speed_mult
	move_and_slide()

	if can_move:
		var auto := Game.dev.has("autoplay")
		if auto:
			_auto_t += delta
		if Input.is_action_just_pressed("dash") or (auto and Game.dev.has("dash") and fmod(_auto_t, 1.5) < delta):
			_dash(input)
		if (Input.is_action_pressed("attack") or (auto and not Game.dev.has("noattack"))) and _atk_cd <= 0.0 and _skill_lock <= 0.0 and _dash_t <= 0.0:
			_basic()
		if Input.is_action_just_pressed("skill") or (auto and Game.dev.has("skill") and _auto_t > 0.5 and skill_charges > 0 and _skill_lock <= 0.0):
			_skill()

	_update_visual(delta, input)
	if _impact > 0.0:
		Game.hitstop(0.04)
		Game.add_shake(_impact)
		Sfx.play("crit" if _impact_crit else "hit")
		_impact = 0.0
		_impact_crit = false


func _tick(delta: float) -> void:
	_atk_cd = maxf(0.0, _atk_cd - delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	_invuln = maxf(0.0, _invuln - delta)
	_skill_lock = maxf(0.0, _skill_lock - delta)
	_pose_t = maxf(0.0, _pose_t - delta)
	_kick = move_toward(_kick, 0.0, 40.0 * delta)
	_since_attack += delta
	_combo_reset -= delta
	if _combo_reset <= 0.0:
		_combo = 0
	if skill_charges < Game.skill_max_charges():
		skill_cd -= delta
		if skill_cd <= 0.0:
			skill_charges += 1
			skill_cd = Game.skill_cooldown() if skill_charges < Game.skill_max_charges() else 0.0
	if not _zone.is_empty():
		_zone["t"] = float(_zone["t"]) - delta
		if float(_zone["t"]) <= 0.0:
			_zone = {}
	_tick_orbs(delta)


func _attack_speed() -> float:
	if not _zone.is_empty() and _zone.has("attack_speed") and global_position.distance_to(_zone["pos"]) <= float(_zone["radius"]):
		return 1.0 + float(_zone["attack_speed"])
	return 1.0


func _update_aim() -> void:
	var target := get_global_mouse_position()
	if Game.dev.has("autoplay"):
		var e := _nearest_enemy(center(), 400.0)
		if e != null:
			target = e.center()
	var d := target - center()
	if d.length() > 2.0:
		aim = d.normalized()


func _update_visual(delta: float, input: Vector2) -> void:
	# 방금 공격했으면 조준 방향을, 아니면 걷는 방향을 본다
	var look := aim if _since_attack < 0.8 else input
	if look != Vector2.ZERO:
		if absf(look.x) >= absf(look.y) * 0.8:
			facing = "side"
			facing_left = look.x < 0.0
		else:
			facing = "down" if look.y > 0.0 else "up"

	var moving := input != Vector2.ZERO and _dash_t <= 0.0
	_walk_t = _walk_t + delta if moving else 0.0
	var step := int(_walk_t / 0.16) % 2
	if _dash_t > 0.0:
		spr.texture = _frames["dash"][0]
		spr.flip_h = _dash_dir.x < 0.0
	elif _pose_t > 0.0 and not _single:
		spr.texture = _frames["attack"][1]
		spr.flip_h = aim.x < 0.0
	else:
		spr.texture = _frames[facing][step]
		spr.flip_h = facing_left if (facing == "side" or _single) else false

	if _single:
		# 한 장짜리 갑옷: 좌우 반전 + 스쿼시 앤 스트레치로 걷는 느낌을 낸다
		if moving and not _moving:
			_start_squash()
		elif not moving and _moving:
			_stop_squash()
		spr.position.y = 0.0
	else:
		spr.position.y = -1.0 if (moving and step == 1) else 0.0
	_moving = moving

	# 무기: 조준 방향 + 휘두르기 각도. 왼쪽을 볼 때는 뒤집어 날이 위로 오게 한다
	if _spin:
		_swing += 26.0 * delta
	pivot.rotation = aim.angle() + _swing * (-1.0 if aim.x < 0.0 else 1.0)
	pivot.scale = Vector2(1, -1) if aim.x < 0.0 else Vector2(1, 1)
	# 위쪽을 겨눌 때는 무기를 몸 뒤에 그린다
	var want := 0 if aim.y < -0.35 else 1
	if pivot.get_index() != want:
		move_child(pivot, want)
	var reach := 9.0 if Game.weapon_class == "bow" else 5.0
	weapon_spr.position.x = reach - _kick
	pivot.visible = _dash_t <= 0.0
	spr.modulate = Color(1, 1, 1, 0.75) if _invuln > 0.0 else Color.WHITE


func _start_squash() -> void:
	_stop_squash()
	_squash = create_tween().set_loops()
	_squash.tween_property(spr, "scale", Vector2(1.1, 0.88), 0.11).set_trans(Tween.TRANS_SINE)
	_squash.tween_property(spr, "scale", Vector2(0.92, 1.1), 0.11).set_trans(Tween.TRANS_SINE)


func _stop_squash() -> void:
	if _squash != null and _squash.is_valid():
		_squash.kill()
	_squash = create_tween()
	_squash.tween_property(spr, "scale", Vector2.ONE, 0.08)


# ---------------------------------------------------------------- 대시
func _dash(input: Vector2) -> void:
	if dash_cd > 0.0 or _dash_t > 0.0:
		return
	var d: Dictionary = Game.combat["player_base"]["dash"]
	_dash_dir = input.normalized() if input != Vector2.ZERO else aim
	_dash_t = float(d["duration"])
	_dash_speed = float(d["distance"]) / float(d["duration"])
	_invuln = float(d["invulnerable"])
	dash_cd = float(d["cooldown"])
	_ghost_t = 0.0
	Sfx.play("dash")
	# 기세의 촉매: 대시할 때마다 스킬 재사용 대기시간 단축
	if skill_charges < Game.skill_max_charges():
		skill_cd += Game.cat("skill_cooldown_on_dash")


func _lunge(dir: Vector2, distance: float, time: float, invuln := 0.0) -> void:
	_dash_dir = dir
	_dash_t = time
	_dash_speed = distance / maxf(time, 0.01)
	_invuln = maxf(_invuln, invuln)
	_ghost_t = 0.0


func _ghost() -> void:
	CombatFx.spawn(fx_root(), "ghost", {"pos": global_position + Vector2(0, -19), "texture": spr.texture, "flip": spr.flip_h,
		"color": Color(0.45, 0.85, 1.0), "dur": 0.26, "z": 0})


# ---------------------------------------------------------------- 공통: 대상 찾기·피해
func _enemies() -> Array:
	return get_tree().get_nodes_in_group("enemies")


func _nearest_enemy(from: Vector2, max_dist: float, skip: Array = []) -> EnemyBase:
	var best: EnemyBase = null
	var best_d := max_dist
	for e in _enemies():
		if skip.has(e):
			continue
		var d: float = e.center().distance_to(from) - e.hit_radius
		if d < best_d:
			best_d = d
			best = e
	return best


func _in_circle(pos: Vector2, radius: float) -> Array:
	var out: Array = []
	for e in _enemies():
		if e.center().distance_to(pos) <= radius + e.hit_radius:
			out.append(e)
	return out


func _in_arc(pos: Vector2, dir: Vector2, radius: float, arc_deg: float) -> Array:
	var out: Array = []
	for e in _in_circle(pos, radius):
		var to: Vector2 = e.center() - pos
		# 붙어 있는 적은 각도와 상관없이 맞는다
		if arc_deg >= 360.0 or to.length() <= e.hit_radius + 4.0 or absf(dir.angle_to(to)) <= deg_to_rad(arc_deg) * 0.5 + 0.2:
			out.append(e)
	return out


func _in_line(pos: Vector2, dir: Vector2, length: float, width: float) -> Array:
	var out: Array = []
	for e in _enemies():
		var to: Vector2 = e.center() - pos
		var along := to.dot(dir)
		if along >= -e.hit_radius and along <= length + e.hit_radius and absf(to.dot(dir.orthogonal())) <= width * 0.5 + e.hit_radius:
			out.append(e)
	return out


func _area() -> float:
	return 1.0 + Game.cat("area")


## 적 하나에게 피해를 준다. kind: basic | skill
func _deal(e: EnemyBase, mult: float, kind: String, opts: Dictionary = {}) -> void:
	if not is_instance_valid(e):
		return
	var attack := Game.attack()
	var crit: bool = opts.get("crit", false) or randf() < Game.crit_chance()
	if kind == "basic" and _next_crit:
		crit = true
		_next_crit = false
	var dmg := attack * mult * randf_range(0.93, 1.07)
	if crit:
		dmg *= Game.crit_mult()
	if kind == "skill":
		dmg *= 1.0 + Game.cat("skill_damage")
	var mod := Game.modifier()
	if kind == "basic" and e.has_status("curse") and mod.get("on_basic", {}).has("damage_vs_cursed"):
		dmg *= 1.0 + float(mod["on_basic"]["damage_vs_cursed"])
	if opts.has("execute_below") and not e.is_dummy and e.hp_ratio() <= float(opts["execute_below"]):
		dmg *= float(opts.get("execute_mult", 2.0))
	e.take_hit(dmg, {"crit": crit, "dir": e.center() - center()})
	CombatFx.spawn(fx_root(), "burst", {"pos": e.center(), "radius": 16.0 if crit else 11.0, "count": 8 if crit else 5,
		"color": Color(1, 0.9, 0.6), "dur": 0.16, "spin": randf() * TAU})
	_impact = maxf(_impact, float(opts.get("shake", 2.2)) + (2.0 if crit else 0.0))
	_impact_crit = _impact_crit or crit
	if opts.has("stun"):
		e.say("기절", Color(1, 0.95, 0.5))

	# 무기 원소: 맞을 때마다 상태이상 축적 (지팡이는 2배)
	if Game.weapon_element != "":
		var stacks := int(Game.combat["element_rules"]["buildup_per_hit"])
		stacks = int(stacks * float(Game.weapon().get("passive", {}).get("element_buildup_mult", 1.0)))
		var o: Dictionary = {}
		if mod.get("element", "") == Game.weapon_element:
			stacks = int(ceil(stacks * 1.5))     # 부여 룬과 같은 원소면 축적 +50%
		e.apply_status(Game.combat["elements"][Game.weapon_element]["status"], stacks, attack, o)
	_apply_modifier(e, kind, dmg, attack)


## 슬롯 2 부여 룬: 기본 공격(on_basic)과 스킬(on_skill)에 공통으로 얹힌다
func _apply_modifier(e: EnemyBase, kind: String, dmg: float, attack: float) -> void:
	var mod := Game.modifier()
	if mod.is_empty():
		return
	var on: Dictionary = mod.get("on_" + kind, {})
	if on.is_empty():
		return
	if kind == "basic":
		_basic_hits += 1
		if on.has("every_n_hits") and _basic_hits % int(on["every_n_hits"]) != 0:
			return
		if on.has("chance") and randf() > float(on["chance"]):
			return
	else:
		# 여러 번 때리는 스킬도 적 하나당 시전 1번만
		if _skill_seen.has(e.get_instance_id()):
			return
		_skill_seen[e.get_instance_id()] = true
	var color := Game.element_color(mod.get("element", "")) if mod.get("element") != null else Color(0.6, 1.0, 0.8)
	# 무기 원소와 다른 원소면 룬 쪽 상태이상은 지속시간 절반
	var o := {"duration_mult": 0.5} if (Game.weapon_element != "" and mod.get("element") != null and mod["element"] != Game.weapon_element) else {}
	if on.has("apply"):
		e.apply_status(on["apply"], int(on.get("stacks", 1)), attack, o)
	if on.has("slow"):
		e.apply_status("slow", 1, attack, {"duration": float(on.get("duration", 2.0))})
		e.say("감속", color)
	if on.has("explosion_damage"):
		var r := float(on["radius"]) * _area()
		CombatFx.spawn(fx_root(), "ring", {"pos": e.center(), "r0": 6, "r1": r, "color": color, "dur": 0.3, "width": 4.0})
		Sfx.play("boom", 1.2, 0.08)
		for other in _in_circle(e.center(), r):
			other.take_hit(attack * float(on["explosion_damage"]), {"color": color, "text": "폭발"})
	if on.has("chain_targets"):
		var from := e
		var hit: Array = [e]
		for i in int(on["chain_targets"]):
			var next := _nearest_enemy(from.center(), float(on.get("chain_range", 90.0)), hit)
			if next == null:
				break
			CombatFx.spawn(fx_root(), "bolt", {"pos": from.center(), "to": next.center(), "color": color, "dur": 0.18})
			next.take_hit(attack * float(on["chain_damage"]), {"color": color, "text": "전이"})
			hit.append(next)
			from = next
		if hit.size() == 1:
			CombatFx.spawn(fx_root(), "bolt", {"pos": e.center() + Vector2(0, -34), "to": e.center(), "color": color, "dur": 0.18})
		Sfx.play("zap", 1.0, 0.08)
	if on.has("shield_max_hp_ratio"):
		var cap := Game.max_hp() * float(mod.get("on_skill", {}).get("max_shield_ratio", 0.2))
		var gain := Game.max_hp() * float(on["shield_max_hp_ratio"])
		shield = minf(cap, shield + gain)
		_say("+보호막 %d" % int(gain), Color(0.5, 0.9, 1.0))
	if on.has("leech_ratio"):
		var heal := dmg * float(on["leech_ratio"])
		hp = minf(Game.max_hp(), hp + heal)
		_say("+%d" % maxi(1, int(heal)), Color(0.5, 1.0, 0.5))


func _say(text: String, color: Color) -> void:
	var l := Game.label(text, 12, color)
	l.size = Vector2(120, 14)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = global_position + Vector2(-60, -50)
	l.z_index = 42
	fx_root().add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 14, 0.6)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.25).set_delay(0.35)
	tw.tween_callback(l.queue_free)


func _wait(seconds: float) -> Signal:
	return get_tree().create_timer(maxf(seconds, 0.001)).timeout


func _weapon_color() -> Color:
	return Game.element_color(Game.weapon_element) if Game.weapon_element != "" else Color(0.9, 0.95, 1.0)


func _swing_anim(arc_deg: float, time: float) -> void:
	_swing_dir = -_swing_dir
	var half := deg_to_rad(minf(arc_deg, 200.0)) * 0.5
	_swing = -half * _swing_dir
	var tw := create_tween()
	tw.tween_property(self, "_swing", half * _swing_dir, maxf(time, 0.05)).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "_swing", 0.0, 0.14)


# ---------------------------------------------------------------- 기본 공격 (좌클릭 꾹)
func _basic() -> void:
	var b: Dictionary = Game.weapon()["basic_attack"]
	var speed := _attack_speed()
	_since_attack = 0.0
	if b["type"] == "melee_arc":
		var combo: Array = b["combo"]
		var hit: Dictionary = combo[_combo % combo.size()]
		_combo += 1
		_combo_reset = 0.9
		var windup := float(hit["windup"]) / speed
		_atk_cd = (float(hit["windup"]) + float(hit["recover"])) / speed
		_pose_t = _atk_cd
		_swing_anim(float(hit["arc"]), windup)
		if Game.weapon_class == "daggers":
			offhand.position.x = 5.0 + (6.0 if _combo % 2 == 0 else 0.0)
		await _wait(windup)
		if not is_inside_tree():
			return
		_melee(hit)
	else:
		# 활·지팡이: 꾹 누르면 interval마다 한 발
		var shot: Dictionary = b.get("tap", b)
		_atk_cd = float(shot["interval"]) / speed
		_pose_t = 0.15
		_kick = 4.0
		_shoot(float(shot["damage"]), float(shot["speed"]), float(shot["range"]), aim, "basic",
			{"splash": float(b.get("splash_radius", 0.0)), "homing": Game.weapon_class == "staff"})


func _melee(hit: Dictionary) -> void:
	var arc := float(hit["arc"])
	var radius := float(hit["range"]) * _area()
	var origin := center()
	var targets := _in_arc(origin, aim, radius, arc)
	var color := _weapon_color()
	if arc >= 360.0:
		# 전투 해머 2타: 사방으로 퍼지는 충격파
		CombatFx.spawn(fx_root(), "ring", {"pos": global_position, "r0": 8, "r1": radius + 8, "color": color, "dur": 0.32, "width": 5.0})
		CombatFx.spawn(fx_root(), "ring", {"pos": global_position, "r0": 4, "r1": radius * 0.6, "color": Color.WHITE, "dur": 0.22, "width": 2.0})
		Sfx.play("hammer")
		Game.add_shake(4.5)
	else:
		CombatFx.spawn(fx_root(), "arc", {"pos": origin, "radius": radius, "angle": aim.angle(), "arc": arc, "dir": _swing_dir,
			"color": color, "dur": 0.16})
		Sfx.play("hammer" if Game.weapon_class == "hammer" else "swing", 1.5 if Game.weapon_class == "daggers" else 1.0)
	var o := {"shake": 4.0 if Game.weapon_class == "hammer" else (1.4 if Game.weapon_class == "daggers" else 2.6)}
	if hit.has("stun"):
		o["stun"] = hit["stun"]
	for e in targets:
		_deal(e, float(hit["damage"]), "basic", o)
	if hit.has("lunge"):
		_lunge(aim, float(hit["lunge"]), 0.08)


## 투사체 한 발. opts: splash(착탄 폭발 반경), homing, pierce, texture, size
func _shoot(mult: float, speed: float, max_range: float, dir: Vector2, kind: String, opts: Dictionary = {}) -> void:
	var pr := Projectile.new()
	pr.velocity = dir * speed
	pr.max_range = max_range
	pr.pierce = int(opts.get("pierce", 0))
	pr.color = _weapon_color()
	pr.radius = float(opts.get("size", 5.0)) * (1.0 + Game.cat("projectile_size"))
	if opts.has("texture"):
		pr.texture = opts["texture"]
	elif Game.weapon_class == "bow":
		pr.texture = load(Game.weapon()["projectile_icons"][Game.weapon_grade])
	if opts.get("homing", false):
		pr.homing = 5.0
	var splash := float(opts.get("splash", 0.0)) * _area()
	pr.on_hit = func(e: EnemyBase) -> void:
		_deal(e, mult, kind, {"shake": 1.8})
		if splash > 0.0:
			CombatFx.spawn(fx_root(), "ring", {"pos": e.center(), "r0": 3, "r1": splash, "color": pr.color, "dur": 0.2})
			for other in _in_circle(e.center(), splash):
				if other != e:
					_deal(other, mult * 0.5, kind, {"shake": 1.0})
	fx_root().add_child(pr)
	pr.global_position = center() + dir * 12.0
	Sfx.play("magic" if Game.weapon_class == "staff" else "arrow", 1.0, 0.04)


# ---------------------------------------------------------------- 우클릭 스킬
func _skill() -> void:
	if _skill_lock > 0.0 or _dash_t > 0.0:
		return
	if skill_charges <= 0:
		Sfx.play("deny", 1.0, 0.2)
		return
	var s := Game.skill_def()
	if skill_charges == Game.skill_max_charges():
		skill_cd = Game.skill_cooldown()
	skill_charges -= 1
	_skill_seen.clear()
	_since_attack = 0.0
	Sfx.play("skill")
	_cast(s)


func _mouse_point(max_range: float) -> Vector2:
	var target := get_global_mouse_position()
	if Game.dev.has("autoplay"):
		var e := _nearest_enemy(center(), 400.0)
		if e != null:
			target = e.global_position
	var d := target - global_position
	return global_position + d.limit_length(max_range)


func _aoe(pos: Vector2, radius: float, mult: float, color: Color, opts: Dictionary = {}) -> void:
	CombatFx.spawn(fx_root(), "ring", {"pos": pos, "r0": radius * 0.25, "r1": radius, "color": color, "dur": 0.26, "width": 4.0})
	for e in _in_circle(pos + Vector2(0, -13), radius):
		_deal(e, mult, "skill", opts)


func _cast(s: Dictionary) -> void:
	var color := _weapon_color().lerp(SKILL_COLOR, 0.4)
	var area := _area()
	var dur_mult := 1.0 + Game.cat("skill_duration")
	match String(s["type"]):
		"channel_spin", "channel_pull":
			var dur := float(s["duration"]) * dur_mult
			var ticks := int(s["ticks"])
			_skill_lock = dur
			_speed_mult = float(s.get("move_speed_mult", 0.25))
			_spin = true
			for i in ticks:
				_aoe(global_position, float(s["radius"]) * area, float(s["damage"]), color, {"shake": 1.6})
				Sfx.play("swing", 1.2)
				await _wait(dur / ticks)
				if not is_inside_tree():
					return
			_spin = false
			_swing = 0.0
			_speed_mult = 1.0
			if s.has("finisher_damage"):
				_aoe(global_position, float(s["radius"]) * area * 1.25, float(s["finisher_damage"]), Color.WHITE, {"shake": 5.0})
				Sfx.play("boom")
		"self_aoe":
			_skill_lock = float(s.get("windup", 0.3)) + 0.1
			CombatFx.spawn(fx_root(), "zone", {"pos": global_position, "radius": float(s["radius"]) * area, "color": color, "dur": _skill_lock})
			await _wait(float(s.get("windup", 0.3)))
			if not is_inside_tree():
				return
			_aoe(global_position, float(s["radius"]) * area, float(s["damage"]), color, {"shake": 5.0})
			Sfx.play("boom")
		"ground_target_aoe":
			var pos := _mouse_point(float(s.get("cast_range", 240.0)))
			var radius := float(s["radius"]) * area
			var ticks2 := int(s.get("ticks", 1)) if s.has("duration") else 1
			var dur2 := float(s.get("duration", 0.0)) * dur_mult
			var delay := float(s.get("delay", 0.0))
			_skill_lock = 0.25
			CombatFx.spawn(fx_root(), "zone", {"pos": pos, "radius": radius, "color": color, "dur": delay + dur2 + 0.25})
			if delay > 0.0:
				await _wait(delay)
			for i in ticks2:
				if not is_inside_tree():
					return
				_aoe(pos, radius, float(s["damage"]), color, {"shake": 5.0 if ticks2 == 1 else 1.4})
				Sfx.play("boom" if ticks2 == 1 else "arrow", 1.0, 0.05)
				if ticks2 > 1:
					await _wait(dur2 / ticks2)
		"leap_back_volley":
			var origin := global_position
			_lunge(-aim, float(s["leap_back"]), 0.2, float(s["invulnerable"]))
			Sfx.play("dash")
			var radius2 := float(s["radius"]) * area
			var n := int(s["ticks"])
			var dur3 := float(s.get("duration", 1.5)) * dur_mult
			CombatFx.spawn(fx_root(), "zone", {"pos": origin, "radius": radius2, "color": color, "dur": dur3 + 0.2})
			for i in n:
				await _wait(dur3 / n)
				if not is_inside_tree():
					return
				_aoe(origin, radius2, float(s["damage"]), color, {"shake": 1.4})
				Sfx.play("arrow", 1.0, 0.05)
		"blink_strike":
			_blink_to(_nearest_enemy(center(), float(s["blink_range"])), float(s["blink_range"]), float(s["damage"]))
			_next_crit = true
		"blink_chain":
			var done: Array = []
			_skill_lock = 0.14 * int(s["targets"])
			for i in int(s["targets"]):
				var t := _nearest_enemy(center(), float(s["blink_range"]), done)
				if t == null:
					if i == 0:
						_blink_to(null, float(s["blink_range"]), 0.0)
					break
				done.append(t)
				_blink_to(t, float(s["blink_range"]), float(s["damage"]))
				await _wait(0.14)
				if not is_inside_tree():
					return
		"melee_arc":
			_skill_lock = 0.35
			_pose_t = 0.35
			_swing_anim(float(s["arc"]), 0.16)
			await _wait(0.16)
			if not is_inside_tree():
				return
			var r3 := float(s["range"]) * area
			CombatFx.spawn(fx_root(), "arc", {"pos": center(), "radius": r3, "angle": aim.angle(), "arc": float(s["arc"]), "dir": _swing_dir,
				"color": color, "dur": 0.24})
			Sfx.play("hammer", 1.3)
			for e in _in_arc(center(), aim, r3, float(s["arc"])):
				_deal(e, float(s["damage"]), "skill", {"shake": 6.0, "execute_below": s.get("execute_below", 0.0), "execute_mult": s.get("execute_mult", 1.0)})
		"ground_line":
			var hits := int(s.get("hits", 1))
			var dir := aim
			var from := center()
			var seg := float(s["length"]) * area / hits
			_skill_lock = 0.14 * hits + 0.1
			_swing_anim(140.0, 0.1)
			for i in hits:
				var a := from + dir * seg * i
				CombatFx.spawn(fx_root(), "line", {"pos": a, "dir": dir, "length": seg, "width": float(s["width"]), "color": color, "dur": 0.3})
				Sfx.play("hammer", 1.0 + 0.15 * i, 0.02)
				Game.add_shake(3.5)
				var o2 := {"shake": 4.0}
				if s.has("stun"):
					o2["stun"] = s["stun"]
				for e in _in_line(a, dir, seg, float(s["width"])):
					_deal(e, float(s["damage"]), "skill", o2)
				await _wait(0.14)
				if not is_inside_tree():
					return
		"piercing_line":
			var wind := float(s["windup"])
			_skill_lock = wind + 0.1
			_speed_mult = 0.3
			var guide := CombatFx.spawn(fx_root(), "line", {"pos": center(), "dir": aim, "length": 600.0, "width": 2.0, "color": Color(1, 0.4, 0.3), "dur": wind})
			await _wait(wind)
			if not is_inside_tree():
				return
			if is_instance_valid(guide):
				guide.queue_free()
			_speed_mult = 1.0
			_kick = 7.0
			CombatFx.spawn(fx_root(), "line", {"pos": center(), "dir": aim, "length": 600.0, "width": float(s["width"]) * area, "color": color, "dur": 0.28})
			Sfx.play("arrow", 0.6)
			Sfx.play("boom", 1.5)
			for e in _in_line(center(), aim, 600.0, float(s["width"]) * area):
				_deal(e, float(s["damage"]), "skill", {"shake": 6.0})
		"channel_beam":
			var dur4 := float(s["duration"]) * dur_mult
			var n2 := int(s["ticks"])
			_skill_lock = dur4
			_speed_mult = float(s.get("move_speed_mult", 0.4))
			for i in n2:
				var len2 := float(s["length"]) * area
				CombatFx.spawn(fx_root(), "line", {"pos": center(), "dir": aim, "length": len2, "width": float(s["width"]), "color": color, "dur": dur4 / n2 + 0.06})
				Sfx.play("magic", 1.4, 0.1)
				for e in _in_line(center(), aim, len2, float(s["width"])):
					_deal(e, float(s["damage"]), "skill", {"shake": 1.2})
				await _wait(dur4 / n2)
				if not is_inside_tree():
					return
			_speed_mult = 1.0
		"projectile_fan":
			var count := int(s["count"])
			var spread := deg_to_rad(float(s["spread"]))
			_kick = 6.0
			for i in count:
				var ang := aim.angle() + lerpf(-spread * 0.5, spread * 0.5, float(i) / maxi(count - 1, 1))
				_shoot(float(s["damage"]), 420.0, 300.0, Vector2.from_angle(ang), "skill")
		"projectile_ring":
			var count2 := int(s["count"])
			for i in count2:
				_shoot(float(s["damage"]), 360.0, float(s["range"]), Vector2.from_angle(TAU * i / count2), "skill", {"texture": Game.weapon_icon(), "size": 4.0})
			Sfx.play("swing", 1.6)
		"zone_buff":
			var r4 := float(s["radius"]) * area
			var dur5 := float(s["duration"]) * dur_mult
			_zone = {"pos": global_position, "radius": r4, "t": dur5, "attack_speed": float(s.get("attack_speed", 0.0))}
			CombatFx.spawn(fx_root(), "zone", {"pos": global_position, "radius": r4, "color": Color(0.7, 0.72, 0.8), "dur": dur5, "add": false, "z": 0})
			_say("공격 속도 +%d%%" % int(float(s.get("attack_speed", 0.0)) * 100.0), Color(0.85, 0.85, 1.0))
			Sfx.play("blink", 0.7)
		"zone_guard":
			var r5 := float(s["radius"]) * area
			var dur6 := float(s["duration"]) * dur_mult
			var pos2 := global_position
			guarding = true
			CombatFx.spawn(fx_root(), "zone", {"pos": pos2, "radius": r5, "color": Color(1.0, 0.85, 0.4), "dur": dur6})
			_say("성역 — 받는 피해 -%d%%" % int(float(s["damage_reduction"]) * 100.0), Color(1.0, 0.9, 0.5))
			await _wait(dur6)
			if not is_inside_tree():
				return
			guarding = false
			_aoe(pos2, r5, float(s.get("release_min_damage", 1.5)), Color(1.0, 0.85, 0.4), {"shake": 5.5})
			Sfx.play("boom")
		"guard_counter":
			var g := float(s["guard_duration"])
			_skill_lock = g + 0.15
			_speed_mult = 0.3
			guarding = true
			CombatFx.spawn(fx_root(), "zone", {"pos": global_position, "radius": 20.0, "color": Color(0.6, 0.85, 1.0), "dur": g, "follow": self})
			_say("방어", Color(0.6, 0.85, 1.0))
			await _wait(g)
			if not is_inside_tree():
				return
			guarding = false
			_speed_mult = 1.0
			# 방어 중 맞지 않았으면 약한 강타(피해 1.0)로 마무리
			_swing_anim(200.0, 0.05)
			var c: Dictionary = s["counter"]
			_aoe(global_position, float(c["radius"]) * area, 1.0, color, {"shake": 5.0, "stun": c["stun"]})
			Sfx.play("hammer")
		"orbitals":
			_clear_orbs()
			_orb_def = s
			_orb_t = float(s["duration"]) * dur_mult
			_orb_tick = 0.0
			for i in int(s["count"]):
				var orb := Projectile.new()
				orb.color = _weapon_color()
				orb.radius = 5.0
				orb.velocity = Vector2.RIGHT
				fx_root().add_child(orb)
				orb.set_physics_process(false)     # 날아가지 않고 내 주위를 돈다(트리에 들어간 뒤에 꺼야 유지됨)
				_orbs.append(orb)
			Sfx.play("magic", 0.8)
		"leap_slam":
			var dest := _mouse_point(float(s["leap_range"]))
			var d := dest - global_position
			_skill_lock = 0.4
			_lunge(d.normalized(), d.length(), 0.24, 0.3)
			Sfx.play("dash", 0.8)
			await _wait(0.26)
			if not is_inside_tree():
				return
			_aoe(global_position, float(s["radius"]) * area, float(s["damage"]), color, {"shake": 6.5, "stun": s.get("stun", 0.5)})
			Sfx.play("hammer")
		_:
			push_warning("구현되지 않은 스킬 형태: %s" % s["type"])


func _blink_to(target: EnemyBase, max_range: float, mult: float) -> void:
	_ghost()
	Sfx.play("blink")
	if target == null:
		_lunge(aim, max_range * 0.6, 0.08, 0.15)
		return
	var dir := (target.global_position - global_position).normalized()
	if dir == Vector2.ZERO:
		dir = aim
	# 적의 등 뒤로. 벽에 끼면 앞쪽에 선다
	var behind := target.global_position + dir * (target.hit_radius + 14.0)
	var front := target.global_position - dir * (target.hit_radius + 14.0)
	global_position = front if test_move(Transform2D(0.0, behind), Vector2.ZERO) else behind
	aim = (target.center() - center()).normalized()
	_ghost()
	_swing_anim(120.0, 0.05)
	CombatFx.spawn(fx_root(), "arc", {"pos": center(), "radius": 34.0, "angle": aim.angle(), "arc": 150.0, "dir": _swing_dir, "color": Color(0.8, 0.6, 1.0), "dur": 0.18})
	_deal(target, mult, "skill", {"shake": 4.5})


func _clear_orbs() -> void:
	for o in _orbs:
		if is_instance_valid(o):
			o.queue_free()
	_orbs.clear()
	_orb_t = 0.0


func _tick_orbs(delta: float) -> void:
	if _orbs.is_empty():
		return
	_orb_t -= delta
	if _orb_t <= 0.0:
		_clear_orbs()
		return
	_orb_tick -= delta
	var hit_now := _orb_tick <= 0.0
	if hit_now:
		_orb_tick = float(_orb_def["hit_interval"])
		_skill_seen.clear()
	var r := float(_orb_def["orbit_radius"]) * _area()
	for i in _orbs.size():
		var o: Projectile = _orbs[i]
		var ang := _orb_t * 4.5 + TAU * i / _orbs.size()
		o.global_position = center() + Vector2.from_angle(ang) * r
		o.velocity = Vector2.from_angle(ang + PI * 0.5)
		o.queue_redraw()
		if hit_now:
			for e in _in_circle(o.global_position, 9.0):
				_deal(e, float(_orb_def["damage"]), "skill", {"shake": 1.2})
