class_name AutoSkills
extends Node2D
## 사냥터의 판 한정 보조 무기(3지선다 카드로 얻는다, Game.build). 가진 것만 늘 돈다. 진화(Game.evo)하면 모양·색·수치가 바뀐다.
##   수호의 회전검 — 빛나는 검 2~6자루가 주인공 둘레를 공전하며 닿는 적을 베고 밀어낸다. 각성 레벨이면 최고 속도 + 발광 궤적 링
##   번개 역장 오라 — 발밑 원형 전기 장판. 안의 적은 느려지고 0.25초마다 전격 피해(숫자는 치명타만 띄운다: 수십 마리 × 초당 4번이라)
##   연사 정령 드론 — 어깨 위에 떠서 유도 에너지탄을 쉴 새 없이 쏘고, 2.4초마다 관통 미니 레이저(진화: 두 대 + 1초마다 레이저)
##   화염병 투척 — 몹이 몰린 곳에 병을 던져 불바다(잠깐 남아 0.3초마다 피해). 진화: 여섯 병 지옥불
##   회전 부메랑 — 날아갔다 돌아오며 길 위의 적을 관통. 진화: 다섯 개가 사방으로
## 그림은 전부 코드로 그린다. 빛나는 부분은 가산 혼합 + 1을 넘는 HDR 색이라 2D 글로우가 번진다(바탕·캐릭터는 0.95 이하 규칙 그대로).
## 수치는 data/combat_build_master.json의 idle.skills, 계산은 Game.skill_*.

var player: Node2D
var arena: Node              # ArenaRun: 살아 있는 적 목록(alive_cache)을 준다
var blade_hits := 0          # 자가 검사용 집계
var field_ticks := 0
var field_hits := 0
var drone_shots := 0
var drone_hits := 0
var lasers := 0
var _under: Node2D           # 역장(캐릭터 밑)
var _over: Node2D           # 빛(가산 혼합): 검·드론 후광, 탄, 레이저, 궤적(캐릭터 위)
var _body: Node2D           # 몸체(보통 혼합 + 진한 테두리): 밝은 바닥에서도 검·드론 모양이 또렷하게
var _t := 0.0
var _ang := 0.0
var _blade_cd: Dictionary = {}   # 적 id -> 다음에 같은 적을 벨 수 있는 시각
var _field_t := 0.0
var _arcs: Array = []        # 역장 번개 갈래(한 틱마다 새로 그린다)
var _drone_t := 0.0
var _laser_t := 0.0
var _bolts: Array = []       # {"pos", "vel", "target", "life"}
var _beam: Dictionary = {}   # {"a", "b", "t"}
var _atk := 0.0
var _trail: Array = []       # 각성 회전검 궤적(검 끝 위치 기록)
var molotov_throws := 0
var molotov_hits := 0
var boomerang_throws := 0
var boomerang_hits := 0
var _mol_t := 0.6
var _bottles: Array = []     # 날아가는 병 {"from", "to", "t", "dur"}
var _fires: Array = []       # 불바다 {"pos", "r", "t", "tick"}
var _boom_t := 0.8
var _booms: Array = []       # 부메랑 {"pos", "dir", "out"(나가는 중), "dist", "hit": {id: 다음 시각}}


func _ready() -> void:
	top_level = true
	_under = Node2D.new()
	_under.z_index = -2
	_under.top_level = true
	_under.material = _add_mat()
	_under.draw.connect(_draw_under)
	add_child(_under)
	_over = Node2D.new()
	_over.z_index = 6
	_over.top_level = true
	_over.material = _add_mat()
	_over.draw.connect(_draw_over)
	add_child(_over)
	_body = Node2D.new()
	_body.z_index = 7
	_body.top_level = true
	_body.draw.connect(_draw_body)
	add_child(_body)
	_laser_t = float(Game.skill_cfg("drone")["laser_every"]) * 0.5


func _add_mat() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m


func _enemies() -> Array:
	return arena.alive_cache if arena != null and arena.get("alive_cache") != null else []


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_t += delta
	var dead: bool = player.get("dead") == true
	visible = not dead
	_atk = Game.attack()
	if not dead:
		if Game.skill_level("blade") > 0:
			_blades(delta)
		if Game.skill_level("field") > 0:
			_field(delta)
		if Game.skill_level("drone") > 0:
			_drone(delta)
		if Game.skill_level("molotov") > 0:
			_molotov(delta)
		if Game.skill_level("boomerang") > 0:
			_boomerang(delta)
	_move_bolts(delta)
	_move_fire(delta)
	_move_booms(delta)
	if not _beam.is_empty():
		_beam["t"] = float(_beam["t"]) - delta
		if float(_beam["t"]) <= 0.0:
			_beam = {}
	_under.queue_redraw()
	_over.queue_redraw()
	_body.queue_redraw()


## 피해 한 번: 공격력 × 배율, 치명타 굴림
func _hit(e: EnemyBase, mult: float, info: Dictionary) -> void:
	var dmg := _atk * mult
	var crit := randf() < Game.crit_chance()
	if crit:
		dmg *= Game.crit_mult()
	info["crit"] = crit
	if info.get("nopop", false) and crit:
		info.erase("nopop")
	e.take_hit(dmg, info)


# ---------------------------------------------------------------- 수호의 회전검
func blade_positions() -> Array:
	var out: Array = []
	var n := Game.skill_blades()
	var r := Game.skill_blade_radius()
	var c := player.global_position + Vector2(0, -12)
	if Game.skill_level("blade") <= 0:
		return out
	for i in n:
		var a := _ang + TAU * i / n
		out.append(c + Vector2(cos(a), sin(a) * 0.8) * r)
	return out


func _blades(delta: float) -> void:
	var c := Game.skill_cfg("blade")
	_ang = fmod(_ang + Game.skill_blade_spin() * delta, TAU)
	var reach := float(c["hit_r"])
	var mult := Game.skill_mult("blade")
	var pos := blade_positions()
	if Game.skill_blade_awake():
		_trail.append(pos.duplicate())
		if _trail.size() > 6:
			_trail.pop_front()
	else:
		_trail.clear()
	for e in _enemies():
		if not is_instance_valid(e) or e.hp <= 0.0:
			continue
		var id: int = e.get_instance_id()
		if float(_blade_cd.get(id, -1.0)) > _t:
			continue
		var ec: Vector2 = e.center()
		for p in pos:
			if p.distance_to(ec) <= reach + e.hit_radius:
				_blade_cd[id] = _t + float(c["hit_cd"])
				blade_hits += 1
				var push: Vector2 = (ec - player.global_position).normalized() * float(c["knockback"])
				_hit(e, mult, {"dir": push, "color": Color(1.0, 0.35, 0.3) if Game.evo.has("blade") else Color(1.0, 0.92, 0.55)})
				if e.hp > 0.0 and not e.is_boss and e.has_method("stagger"):
					e.stagger(0.12, push)
				break
	if fmod(_t, 2.0) < delta:      # 쓰러진 적 기록 정리
		for k in _blade_cd.keys():
			if float(_blade_cd[k]) < _t - 1.0:
				_blade_cd.erase(k)


# ---------------------------------------------------------------- 번개 역장 오라
func _field(delta: float) -> void:
	_field_t -= delta
	if _field_t > 0.0:
		return
	var c := Game.skill_cfg("field")
	_field_t = float(c["tick"])
	field_ticks += 1
	var r := Game.skill_field_radius()
	var mult := Game.skill_mult("field")
	var at := player.global_position
	_arcs.clear()
	for i in 5:      # 장판 위를 기어 다니는 번개 갈래
		var a0 := randf() * TAU
		var pts: Array = [at + Vector2.from_angle(a0) * r * randf_range(0.1, 0.3)]
		for k in 4:
			pts.append(at + Vector2.from_angle(a0 + randf_range(-0.5, 0.5) * (k + 1) * 0.4) * r * (0.3 + 0.17 * (k + 1)))
		_arcs.append(pts)
	for e in _enemies():
		if is_instance_valid(e) and e.hp > 0.0 and e.global_position.distance_to(at) <= r + e.hit_radius * 0.5:
			field_hits += 1
			e.apply_status("slow", 1, 0.0, {"duration": float(c["tick"]) + 0.15})
			_hit(e, mult, {"quiet": true, "nopop": true, "color": Color(0.85, 0.6, 1.0) if Game.evo.has("field") else Color(0.6, 0.85, 1.0)})


# ---------------------------------------------------------------- 연사 정령 드론
func drone_pos(i := 0) -> Vector2:
	var side := -1.0 if player.get("facing_left") == true else 1.0
	if i == 1:      # 진화: 반대쪽 어깨에 쌍둥이
		side = -side
	return player.global_position + Vector2(-15.0 * side, -42.0 + sin(_t * 3.2 + i * PI) * 3.0)


func drone_count() -> int:
	return int(Game.skill_cfg("drone")["evo"]["drones"]) if Game.evo.has("drone") else 1


func _nearest(from: Vector2, max_d: float) -> EnemyBase:
	var best: EnemyBase = null
	var bd := max_d
	for e in _enemies():
		if is_instance_valid(e) and e.hp > 0.0:
			var d: float = e.global_position.distance_to(from)
			if d < bd:
				bd = d
				best = e
	return best


func _drone(delta: float) -> void:
	var c := Game.skill_cfg("drone")
	var from := drone_pos(drone_shots % drone_count())
	_drone_t -= delta
	if _drone_t <= 0.0:
		var e := _nearest(from, float(c["range"]))
		if e != null:
			_drone_t = Game.skill_drone_interval() / drone_count()
			drone_shots += 1
			var dir := (e.center() - from).normalized().rotated(randf_range(-0.5, 0.5))
			_bolts.append({"pos": from, "vel": dir * float(c["bolt_speed"]), "target": e, "life": 1.4})
		else:
			_drone_t = 0.1
	_laser_t -= delta
	if _laser_t <= 0.0:
		var e2 := _nearest(from, float(c["range"]))
		if e2 != null:
			_laser_t = Game.skill_interval(float(c["evo"]["laser_every"] if Game.evo.has("drone") else c["laser_every"]))
			lasers += 1
			var dir2 := (e2.center() - from).normalized()
			var b := from + dir2 * float(c["laser_len"])
			_beam = {"a": from, "b": b, "t": 0.16}
			for e in _enemies():
				if is_instance_valid(e) and e.hp > 0.0 and Geometry2D.get_closest_point_to_segment(e.center(), from, b).distance_to(e.center()) <= 8.0 + e.hit_radius:
					_hit(e, Game.skill_mult("drone") * float(c["laser_mult"]), {"color": Color(1.0, 0.6, 1.0), "dir": dir2})
		else:
			_laser_t = 0.2


func _move_bolts(delta: float) -> void:
	var mult := Game.skill_mult("drone")
	for b in _bolts.duplicate():
		b["life"] = float(b["life"]) - delta
		var t = b["target"]
		var speed: float = (b["vel"] as Vector2).length()
		if t != null and is_instance_valid(t) and t.hp > 0.0:
			var want: Vector2 = (t.center() - b["pos"]).normalized() * speed
			b["vel"] = (b["vel"] as Vector2).lerp(want, minf(1.0, delta * 9.0))
		b["pos"] = b["pos"] + b["vel"] * delta
		var done := float(b["life"]) <= 0.0
		if not done:
			for e in _enemies():
				if is_instance_valid(e) and e.hp > 0.0 and e.center().distance_to(b["pos"]) <= 5.0 + e.hit_radius:
					drone_hits += 1
					_hit(e, mult, {"color": Color(0.85, 0.7, 1.0), "dir": b["vel"]})
					done = true
					break
		if done:
			_bolts.erase(b)


# ---------------------------------------------------------------- 화염병 투척
## 가장 몹이 많이 몰린 곳(가까운 적 중)으로 병을 던진다. 떨어진 자리에 불바다가 burn_time초 남아 tick마다 피해
func _molotov(delta: float) -> void:
	_mol_t -= delta
	if _mol_t > 0.0:
		return
	var c := Game.skill_cfg("molotov")
	var lv := Game.skill_level("molotov")
	var iv: Array = c["interval"]
	_mol_t = Game.skill_interval(maxf(0.6, float(iv[0]) - float(iv[1]) * (lv - 1)))
	var n := int(c["evo"]["bottles"]) if Game.evo.has("molotov") else int(float(c["bottles"][0]) + float(c["bottles"][1]) * (lv - 1))
	var near: Array = _enemies().filter(func(e) -> bool: return is_instance_valid(e) and e.hp > 0.0 and e.global_position.distance_to(player.global_position) <= float(c["range"]))
	if near.is_empty():
		_mol_t = 0.3
		return
	molotov_throws += 1
	for i in n:
		var e: EnemyBase = near[randi() % near.size()]
		var to: Vector2 = e.global_position + Vector2(randf_range(-10, 10), randf_range(-8, 8))
		_bottles.append({"from": player.global_position + Vector2(0, -16), "to": to, "t": 0.0, "dur": 0.45 + 0.05 * i})
	Sfx.play("swing", 1.3, 0.1)


func _move_fire(delta: float) -> void:
	if _bottles.is_empty() and _fires.is_empty():
		return
	var c := Game.skill_cfg("molotov")
	for b in _bottles.duplicate():
		b["t"] = float(b["t"]) + delta
		if float(b["t"]) >= float(b["dur"]):
			_bottles.erase(b)
			var r := float(c["evo"]["radius"] if Game.evo.has("molotov") else c["radius"]) * (1.0 + Game.run_mod("explosive"))
			_fires.append({"pos": b["to"], "r": r, "t": float(c["burn_time"]), "tick": 0.0})
			Sfx.play("boom", 1.5, 0.15)
	var mult := Game.skill_mult("molotov")
	for f in _fires.duplicate():
		f["t"] = float(f["t"]) - delta
		f["tick"] = float(f["tick"]) - delta
		if float(f["tick"]) <= 0.0:
			f["tick"] = float(c["tick"])
			for e in _enemies():
				if is_instance_valid(e) and e.hp > 0.0 and e.global_position.distance_to(f["pos"]) <= float(f["r"]) + e.hit_radius * 0.5:
					molotov_hits += 1
					_hit(e, mult, {"quiet": true, "nopop": true, "color": Color(1.0, 0.5, 0.2)})
		if float(f["t"]) <= 0.0:
			_fires.erase(f)


# ---------------------------------------------------------------- 회전 부메랑
func _boomerang(delta: float) -> void:
	_boom_t -= delta
	if _boom_t > 0.0:
		return
	var c := Game.skill_cfg("boomerang")
	var lv := Game.skill_level("boomerang")
	var iv: Array = c["interval"]
	_boom_t = Game.skill_interval(maxf(0.6, float(iv[0]) - float(iv[1]) * (lv - 1)))
	var e := _nearest(player.global_position, float(c["range"]) * 1.3)
	if e == null:
		_boom_t = 0.3
		return
	var n := int(c["evo"]["count"]) if Game.evo.has("boomerang") else int(float(c["count"][0]) + float(c["count"][1]) * (lv - 1))
	var from := player.global_position + Vector2(0, -10)
	var base_dir := (e.center() - from).normalized()
	var reach := e.center().distance_to(from) + 40.0      # 겨눈 적 너머까지 날아갔다 돌아온다
	boomerang_throws += 1
	for i in n:
		var dir := base_dir.rotated((i - (n - 1) * 0.5) * (TAU / n if Game.evo.has("boomerang") else 0.35))
		_booms.append({"pos": from, "dir": dir, "out": true, "dist": 0.0, "hit": {}, "spin": 0.0, "reach": reach})


func _move_booms(delta: float) -> void:
	if _booms.is_empty():
		return
	var c := Game.skill_cfg("boomerang")
	var rng := float(c["evo"]["range"] if Game.evo.has("boomerang") else c["range"]) * (1.0 + Game.run_mod("explosive") * 0.5)
	var spd := float(c["speed"])
	var mult := Game.skill_mult("boomerang")
	for b in _booms.duplicate():
		b["spin"] = float(b["spin"]) + delta * 20.0
		var home := player.global_position + Vector2(0, -10)
		if bool(b["out"]):
			b["pos"] = b["pos"] + b["dir"] * spd * delta
			b["dist"] = float(b["dist"]) + spd * delta
			if float(b["dist"]) >= maxf(rng, float(b.get("reach", 0.0))):
				b["out"] = false
				b["hit"] = {}      # 돌아오는 길에 한 번 더 벤다
		else:
			var to: Vector2 = home - b["pos"]
			if to.length() < 14.0:
				_booms.erase(b)
				continue
			b["pos"] = b["pos"] + to.normalized() * spd * 1.15 * delta
		for e in _enemies():
			if is_instance_valid(e) and e.hp > 0.0 and e.center().distance_to(b["pos"]) <= 10.0 + e.hit_radius:
				var id: int = e.get_instance_id()
				if not (b["hit"] as Dictionary).has(id):
					b["hit"][id] = true
					boomerang_hits += 1
					_hit(e, mult, {"color": Color(0.5, 1.0, 0.7), "dir": b["dir"]})


# ---------------------------------------------------------------- 그림
func _draw_under() -> void:
	if not visible:
		return
	for f in _fires:      # 불바다: 주황 타원 + 일렁이는 불꽃 점
		var fp: Vector2 = f["pos"]
		var fr := float(f["r"])
		var fade := clampf(float(f["t"]) / 0.4, 0.0, 1.0)
		var hell := Game.evo.has("molotov")
		_under.draw_set_transform(fp, 0.0, Vector2(1.0, 0.6))
		_under.draw_circle(Vector2.ZERO, fr, Color(1.0, 0.35 if not hell else 0.15, 0.1, 0.22 * fade))
		_under.draw_arc(Vector2.ZERO, fr, 0.0, TAU, 28, Color(1.6, 0.8, 0.3, 0.6 * fade), 1.5)
		_under.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		for k in 6:
			var a := _t * 3.0 + k * 1.7
			var q := fp + Vector2(cos(a) * fr * 0.6, sin(a * 1.3) * fr * 0.35)
			_under.draw_circle(q + Vector2(0, -3.0 - 2.0 * sin(_t * 9.0 + k)), 2.5, Color(1.6, 0.9 if not hell else 0.4, 0.3, 0.8 * fade))
	if Game.skill_level("field") <= 0:
		return
	var r := Game.skill_field_radius()
	var c := player.global_position
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	_under.draw_set_transform(c, 0.0, Vector2(1.0, 0.72))      # 바닥에 누운 타원
	var plasma := Game.evo.has("field")      # 진화: 보랏빛 플라즈마
	_under.draw_circle(Vector2.ZERO, r, Color(0.6, 0.3, 0.95, 0.16 + 0.05 * pulse) if plasma else Color(0.25, 0.5, 0.95, 0.12 + 0.04 * pulse))
	_under.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(1.3, 0.7, 1.7, 0.8) if plasma else Color(0.55, 0.85, 1.5, 0.7), 2.5 if plasma else 2.0)
	_under.draw_arc(Vector2.ZERO, r * (0.55 + 0.35 * fmod(_t * 0.8, 1.0)), 0.0, TAU, 40, Color(0.5, 0.8, 1.3, 0.35 * (1.0 - fmod(_t * 0.8, 1.0))), 1.5)
	_under.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for pts in _arcs:
		var flat := PackedVector2Array()
		for p in pts:
			flat.append(c + (p - c) * Vector2(1.0, 0.72))
		_under.draw_polyline(flat, Color(0.8, 1.2, 1.8, 0.85), 1.2)


func _draw_over() -> void:
	if not visible:
		return
	# 각성 회전검: 지나간 자리에 금빛 궤적 링
	var c := player.global_position + Vector2(0, -12)
	var rr := Game.skill_blade_radius()
	if Game.skill_blade_awake():      # 진화: 붉은 심연 궤적 링
		_over.draw_set_transform(c, 0.0, Vector2(1.0, 0.8))
		_over.draw_arc(Vector2.ZERO, rr, 0.0, TAU, 56, Color(1.6, 0.35, 0.3, 0.55), 3.0)
		_over.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in _trail.size():
		for p in _trail[i]:
			_over.draw_circle(p, 3.0, Color(1.4, 0.3, 0.25, 0.1 * (i + 1)))
	# 검·드론 둘레 후광(몸체는 _draw_body)
	for p: Vector2 in blade_positions():
		_over.draw_circle(p, 9.0, Color(1.0, 0.8, 0.3, 0.22))
		_over.draw_circle(p + (p - c).normalized() * 5.0, 3.0, Color(1.6, 1.4, 0.8, 0.8))
	if Game.skill_level("drone") > 0:
		for i in drone_count():
			var d := drone_pos(i)
			_over.draw_circle(d, 10.0, Color(0.75, 0.45, 1.0, 0.25))
			_over.draw_circle(d, 3.0, Color(1.5, 1.2, 1.9))
	for b in _bottles:      # 포물선으로 나는 병
		var k := float(b["t"]) / float(b["dur"])
		var bp: Vector2 = (b["from"] as Vector2).lerp(b["to"], k) + Vector2(0, -60.0 * 4.0 * k * (1.0 - k))
		_over.draw_circle(bp, 4.0, Color(1.4, 0.6, 0.2, 0.5))
	for b in _booms:
		_over.draw_circle(b["pos"], 9.0, Color(0.4, 1.2, 0.6, 0.25))
	for b in _bolts:
		var bp: Vector2 = b["pos"]
		var bv: Vector2 = (b["vel"] as Vector2).normalized()
		_over.draw_line(bp - bv * 7.0, bp, Color(0.9, 0.6, 1.5, 0.7), 2.5)
		_over.draw_circle(bp, 2.5, Color(1.4, 1.1, 1.8))
	if not _beam.is_empty():
		var k := float(_beam["t"]) / 0.16
		_over.draw_line(_beam["a"], _beam["b"], Color(1.0, 0.5, 1.4, 0.5 * k), 7.0 * k)
		_over.draw_line(_beam["a"], _beam["b"], Color(1.6, 1.3, 1.8, k), 2.0)


## 검: 진한 남색 테두리 + 은빛 칼날 + 금빛 코등이·손잡이(칼끝이 바깥을 본다). 드론: 테두리 있는 보라 구슬 + 날갯짓
func _draw_body() -> void:
	if not visible:
		return
	var c := player.global_position + Vector2(0, -12)
	var ink := Color(0.12, 0.12, 0.28)
	for p: Vector2 in blade_positions():
		var out: Vector2 = (p - c).normalized()
		var tang: Vector2 = out.orthogonal()
		var tip: Vector2 = p + out * 11.0
		var base: Vector2 = p - out * 3.0
		var w: Vector2 = tang * 3.0
		var blade := PackedVector2Array([base + w, base + w * 0.8 + out * 9.0, tip, base - w * 0.8 + out * 9.0, base - w])
		_body.draw_colored_polygon(blade, Color(0.95, 0.3, 0.3) if Game.evo.has("blade") else Color(0.9, 0.94, 1.0))
		var ring := blade.duplicate()
		ring.append(blade[0])
		_body.draw_polyline(ring, ink, 1.0)
		_body.draw_line(base, tip - out * 2.0, Color(0.6, 0.75, 0.95), 1.0)      # 칼날 가운데 홈
		_body.draw_line(base - tang * 5.0, base + tang * 5.0, ink, 3.5)
		_body.draw_line(base - tang * 4.5, base + tang * 4.5, Color(0.95, 0.72, 0.2), 2.0)
		_body.draw_line(base, base - out * 5.0, ink, 3.5)
		_body.draw_line(base, base - out * 4.5, Color(0.6, 0.35, 0.15), 2.0)
	var flap := sin(_t * 18.0) * 2.0
	if Game.skill_level("drone") > 0:
		for i in drone_count():
			var d := drone_pos(i)
			for sx: float in [-1.0, 1.0]:
				var wing := PackedVector2Array([d + Vector2(3 * sx, 0), d + Vector2(12 * sx, -5 - flap), d + Vector2(10 * sx, 2)])
				_body.draw_colored_polygon(wing, Color(0.85, 0.92, 1.0, 0.95))
				var wr := wing.duplicate()
				wr.append(wing[0])
				_body.draw_polyline(wr, ink, 1.0)
			_body.draw_circle(d, 5.5, ink)
			_body.draw_circle(d, 4.5, Color(0.92, 0.3, 0.55) if Game.evo.has("drone") else Color(0.62, 0.38, 0.92))
			_body.draw_circle(d + Vector2(-1.2, -1.2), 1.8, Color(0.95, 0.9, 1.0))
	for b in _bottles:      # 화염병: 초록 병 + 불붙은 심지
		var k := float(b["t"]) / float(b["dur"])
		var bp: Vector2 = (b["from"] as Vector2).lerp(b["to"], k) + Vector2(0, -60.0 * 4.0 * k * (1.0 - k))
		_body.draw_rect(Rect2(bp + Vector2(-3, -2), Vector2(6, 7)), ink)
		_body.draw_rect(Rect2(bp + Vector2(-2, -1), Vector2(4, 5)), Color(0.35, 0.7, 0.4))
		_body.draw_rect(Rect2(bp + Vector2(-1, -5), Vector2(2, 3)), Color(0.95, 0.85, 0.7))
		_body.draw_circle(bp + Vector2(0, -6), 1.6, Color(1.0, 0.6, 0.15))
	for b in _booms:      # 부메랑: 빙글 도는 'ㄱ'자 날
		var bp2: Vector2 = b["pos"]
		var a := float(b["spin"])
		var p1 := bp2 + Vector2.from_angle(a) * 7.0
		var p2 := bp2 + Vector2.from_angle(a + 2.2) * 7.0
		_body.draw_line(p1, bp2, ink, 4.0)
		_body.draw_line(bp2, p2, ink, 4.0)
		_body.draw_line(p1, bp2, Color(0.4, 0.85, 0.5), 2.0)
		_body.draw_line(bp2, p2, Color(0.95, 0.8, 0.3) if Game.evo.has("boomerang") else Color(0.4, 0.85, 0.5), 2.0)
