class_name AutoSkills
extends Node2D
## 사냥터의 무한 지속 스킬 3종. 켜고 끌 것 없이 늘 돈다(레벨 = 하단 성장 카드 + 1).
##   수호의 회전검 — 빛나는 검 2~6자루가 주인공 둘레를 공전하며 닿는 적을 베고 밀어낸다. 각성 레벨이면 최고 속도 + 발광 궤적 링
##   번개 역장 오라 — 발밑 원형 전기 장판. 안의 적은 느려지고 0.25초마다 전격 피해(숫자는 치명타만 띄운다: 수십 마리 × 초당 4번이라)
##   연사 정령 드론 — 어깨 위에 떠서 유도 에너지탄을 쉴 새 없이 쏘고, 2.4초마다 관통 미니 레이저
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
		_blades(delta)
		_field(delta)
		_drone(delta)
	_move_bolts(delta)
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
	var r := float(Game.skill_cfg("blade")["radius"])
	var c := player.global_position + Vector2(0, -12)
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
				_hit(e, mult, {"dir": push, "color": Color(1.0, 0.92, 0.55)})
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
			_hit(e, mult, {"quiet": true, "nopop": true, "color": Color(0.6, 0.85, 1.0)})


# ---------------------------------------------------------------- 연사 정령 드론
func drone_pos() -> Vector2:
	var side := -1.0 if player.get("facing_left") == true else 1.0
	return player.global_position + Vector2(-15.0 * side, -42.0 + sin(_t * 3.2) * 3.0)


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
	var from := drone_pos()
	_drone_t -= delta
	if _drone_t <= 0.0:
		var e := _nearest(from, float(c["range"]))
		if e != null:
			_drone_t = Game.skill_drone_interval()
			drone_shots += 1
			var dir := (e.center() - from).normalized().rotated(randf_range(-0.5, 0.5))
			_bolts.append({"pos": from, "vel": dir * float(c["bolt_speed"]), "target": e, "life": 1.4})
		else:
			_drone_t = 0.1
	_laser_t -= delta
	if _laser_t <= 0.0:
		var e2 := _nearest(from, float(c["range"]))
		if e2 != null:
			_laser_t = float(c["laser_every"])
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


# ---------------------------------------------------------------- 그림
func _draw_under() -> void:
	if not visible:
		return
	var r := Game.skill_field_radius()
	var c := player.global_position
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	_under.draw_set_transform(c, 0.0, Vector2(1.0, 0.72))      # 바닥에 누운 타원
	_under.draw_circle(Vector2.ZERO, r, Color(0.25, 0.5, 0.95, 0.12 + 0.04 * pulse))
	_under.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, Color(0.55, 0.85, 1.5, 0.7), 2.0)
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
	var rr := float(Game.skill_cfg("blade")["radius"])
	if Game.skill_blade_awake():
		_over.draw_set_transform(c, 0.0, Vector2(1.0, 0.8))
		_over.draw_arc(Vector2.ZERO, rr, 0.0, TAU, 56, Color(1.4, 1.15, 0.5, 0.5), 3.0)
		_over.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in _trail.size():
		for p in _trail[i]:
			_over.draw_circle(p, 3.0, Color(1.2, 1.0, 0.4, 0.08 * (i + 1)))
	# 검·드론 둘레 후광(몸체는 _draw_body)
	for p: Vector2 in blade_positions():
		_over.draw_circle(p, 9.0, Color(1.0, 0.8, 0.3, 0.22))
		_over.draw_circle(p + (p - c).normalized() * 5.0, 3.0, Color(1.6, 1.4, 0.8, 0.8))
	var d := drone_pos()
	_over.draw_circle(d, 10.0, Color(0.75, 0.45, 1.0, 0.25))
	_over.draw_circle(d, 3.0, Color(1.5, 1.2, 1.9))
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
		_body.draw_colored_polygon(blade, Color(0.9, 0.94, 1.0))
		var ring := blade.duplicate()
		ring.append(blade[0])
		_body.draw_polyline(ring, ink, 1.0)
		_body.draw_line(base, tip - out * 2.0, Color(0.6, 0.75, 0.95), 1.0)      # 칼날 가운데 홈
		_body.draw_line(base - tang * 5.0, base + tang * 5.0, ink, 3.5)
		_body.draw_line(base - tang * 4.5, base + tang * 4.5, Color(0.95, 0.72, 0.2), 2.0)
		_body.draw_line(base, base - out * 5.0, ink, 3.5)
		_body.draw_line(base, base - out * 4.5, Color(0.6, 0.35, 0.15), 2.0)
	var d := drone_pos()
	var flap := sin(_t * 18.0) * 2.0
	for sx: float in [-1.0, 1.0]:
		var wing := PackedVector2Array([d + Vector2(3 * sx, 0), d + Vector2(12 * sx, -5 - flap), d + Vector2(10 * sx, 2)])
		_body.draw_colored_polygon(wing, Color(0.85, 0.92, 1.0, 0.95))
		var wr := wing.duplicate()
		wr.append(wing[0])
		_body.draw_polyline(wr, ink, 1.0)
	_body.draw_circle(d, 5.5, ink)
	_body.draw_circle(d, 4.5, Color(0.62, 0.38, 0.92))
	_body.draw_circle(d + Vector2(-1.2, -1.2), 1.8, Color(0.95, 0.9, 1.0))
