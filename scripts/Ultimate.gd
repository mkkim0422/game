class_name Ultimate
extends Node2D
## 장착한 주무기 하나의 초대형 필살 궁극기(사냥터). 쿨타임(11초)마다 자동(자동 전투 ON) 또는 R 키·하단 버튼.
##   대검 「패왕의 참격」 — 조준 방향으로 폭 280px 초승달 검기가 화면 끝까지 관통. 길 위의 모든 적에게 공격력 ×12 한 번 + 강한 넉백
##   활   「천공 집중사격」 — 보스·정예(없으면 가장 가까운 적)를 겨눈 채 1.1초 동안 관통 황금 화살 24발(발당 ×0.5, 합 ×12). 쏘는 동안에도 걷는다
##   지팡이 「종말의 뇌전·유성 폭풍」 — 1.2초 동안 화면 전체에 유성·낙뢰 4번. 화면 안 모든 적이 맞는 대신 적 1마리당 합이 ×4(= 대검·활의 정확히 1/3)
## 합성으로 무기 등급이 오르면 고유 옵션: 대검 검기 폭 +15%/등급 · 활 화살 +4/등급 · 지팡이 범위 +15%/등급.
## 수치는 data/combat_build_master.json의 idle.ultimate, 쿨타임·배율은 Game.ult_*. 빛은 가산 혼합 + HDR 색(2D 글로우).

var player: Node2D
var arena: Node
var cd := 0.0                 # 남은 쿨타임
var casts := 0                # 자가 검사용
var last_cls := ""
var dealt: Dictionary = {}    # 이번 시전에서 적(instance id)마다 준 피해 합(자가 검사: 지팡이 1/3 비율)
var dealt_x: Dictionary = {}  # 같은 것을 공격력 배율로(치명타 전) — 공격력이 도중에 바뀌어도 비율 검사가 흔들리지 않게
var last_shots := 0           # 활: 이번에 쏜 화살 수
var no_crit := false          # 자가 검사용: 치명타 없이 배율만
var _slash: Dictionary = {}   # 대검 검기 {"o", "dir", "t", "dur", "len", "w", "hit"}
var _volley: Dictionary = {}  # 활 연사 {"t", "next", "left", "target", "every"}
var _arrows: Array = []       # {"pos", "dir", "dist", "hit"}
var _storm: Dictionary = {}   # 지팡이 폭풍 {"t", "pulses_done"}
var _meteors: Array = []      # 그림: {"to", "t", "dur"}
var _bolts: Array = []        # 그림: 낙뢰 {"x", "top", "bot", "t"}
var _debris: Array = []       # 그림: 지면 파쇄 조각 {"pos", "vel", "t"}
var _t := 0.0


func _ready() -> void:
	top_level = true
	z_index = 8
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = m
	cd = 3.0      # 판을 시작하고 3초 뒤 첫 궁극기


func ready_now() -> bool:
	return cd <= 0.0 and active() == false


func active() -> bool:
	return not _slash.is_empty() or not _volley.is_empty() or not _storm.is_empty()


func cls_name(cls := "") -> String:
	return String(Game.ult_def(cls)["name"])


func _enemies() -> Array:
	return arena.alive_cache if arena != null else []


## 발동. 쿨타임 중이거나 이미 쓰는 중이면 false. force는 관리자 버튼(쿨타임 무시)
func fire(force := false) -> bool:
	if (cd > 0.0 and not force) or active() or player == null or player.get("dead") == true:
		return false
	cd = Game.ult_cooldown()
	casts += 1
	dealt.clear()
	dealt_x.clear()
	last_cls = Game.weapon_class
	var d := Game.ult_def()
	var o := Game.weapon_grade_order()
	var mult := Game.ult_mult()
	match Game.weapon_class:
		"greatsword":
			var dir: Vector2 = _aim()
			_slash = {"o": player.global_position + Vector2(0, -12), "dir": dir, "t": 0.0, "dur": float(d["time"]), "len": float(d["length"]),
				"w": float(d["width"]) * (1.0 + float(d["width_per_grade"]) * o), "hit": {}, "mult": float(d["mult"]) * mult}
			if player.has_method("_swing_anim"):
				player._swing_anim(220.0, 0.28)
			Game.add_shake(7.0, true)
			Sfx.play("boom", 0.7)
		"bow":
			var n := int(d["arrows"]) + int(d["arrows_per_grade"]) * o
			last_shots = n
			_volley = {"t": 0.0, "next": 0.0, "left": n, "every": float(d["time"]) / n, "mult": float(d["per_arrow"]) * mult, "target": _focus()}
			Sfx.play("skill", 1.3)
		"staff":
			_storm = {"t": 0.0, "done": 0, "pulses": int(d["pulses"]), "every": float(d["time"]) / int(d["pulses"]),
				"mult": float(d["total"]) / int(d["pulses"]) * mult, "area": 1.0 + float(d["area_per_grade"]) * o}
			player.set("_skill_lock", float(d["time"]))      # 영창 자세(구슬이 크게 빛난다)
			Sfx.play("skill", 0.8)
	if arena != null and arena.has_method("_say_banner"):
		arena._say_banner(cls_name(), Color(1.0, 0.85, 0.4), 0.8)
	Game.test("ultimate", "%s %s" % [Game.weapon_class, cls_name()])
	return true


func _aim() -> Vector2:
	var a: Vector2 = player.get("aim") if player.get("aim") != null else Vector2.RIGHT
	var t := _focus()
	if t != null:
		a = (t.center() - player.global_position).normalized()
	return a if a != Vector2.ZERO else Vector2.RIGHT


## 겨눌 적: 보스·정예가 있으면 그쪽, 없으면 가장 가까운 적
func _focus() -> EnemyBase:
	var best: EnemyBase = null
	var bd := INF
	for e in _enemies():
		if not is_instance_valid(e) or e.hp <= 0.0:
			continue
		var d: float = e.global_position.distance_to(player.global_position) - (100000.0 if e.is_boss or e.is_elite else 0.0)
		if d < bd:
			bd = d
			best = e
	return best


func _hit(e: EnemyBase, mult: float, info: Dictionary) -> void:
	var dmg := Game.attack() * mult
	var crit := not no_crit and randf() < Game.crit_chance()
	if crit:
		dmg *= Game.crit_mult()
	info["crit"] = crit
	var id := e.get_instance_id()
	dealt[id] = float(dealt.get(id, 0.0)) + dmg
	dealt_x[id] = float(dealt_x.get(id, 0.0)) + mult
	e.take_hit(dmg, info)


func _process(delta: float) -> void:
	_t += delta
	if player == null or not is_instance_valid(player):
		return
	if not active():
		cd = maxf(0.0, cd - delta)
	_tick_slash(delta)
	_tick_volley(delta)
	_tick_storm(delta)
	for list in [_meteors, _bolts, _debris]:
		for x in list.duplicate():
			x["t"] = float(x["t"]) + delta
			if x.has("vel"):
				x["pos"] = x["pos"] + x["vel"] * delta
				x["vel"] = x["vel"] * 0.9
			if float(x["t"]) >= float(x.get("dur", 0.45)):
				list.erase(x)
	queue_redraw()


# ---------------------------------------------------------------- 대검: 초승달 검기
func _tick_slash(delta: float) -> void:
	if _slash.is_empty():
		return
	_slash["t"] = float(_slash["t"]) + delta
	var k := minf(1.0, float(_slash["t"]) / float(_slash["dur"]))
	var front := float(_slash["len"]) * (1.0 - pow(1.0 - k, 2.0))
	var o: Vector2 = _slash["o"]
	var dir: Vector2 = _slash["dir"]
	var half := float(_slash["w"]) * 0.5
	for e in _enemies():
		if not is_instance_valid(e) or e.hp <= 0.0:
			continue
		var id: int = e.get_instance_id()
		if (_slash["hit"] as Dictionary).has(id):
			continue
		var v: Vector2 = e.center() - o
		var along := v.dot(dir)
		if along >= -20.0 and along <= front and absf(v.cross(dir)) <= half + e.hit_radius:
			_slash["hit"][id] = true
			_hit(e, float(_slash["mult"]), {"dir": dir, "color": Color(1.0, 0.85, 0.4), "text": "패왕의 참격"})
			if e.hp > 0.0 and not e.is_boss and e.has_method("stagger"):
				e.stagger(0.4, dir * float(Game.ult_def("greatsword")["knockback"]))
	if randf() < 0.9:      # 지면 파쇄 조각: 검기 앞머리 아래에서 튄다
		for i in 3:
			var side := randf_range(-half, half) * 0.8
			_debris.append({"pos": o + dir * front + dir.orthogonal() * side, "vel": (dir * randf_range(40, 140) + Vector2(0, -randf_range(30, 90))), "t": 0.0, "dur": 0.5})
	if k >= 1.0:
		_slash = {}


# ---------------------------------------------------------------- 활: 집중사격
func _tick_volley(delta: float) -> void:
	if not _volley.is_empty():
		_volley["t"] = float(_volley["t"]) + delta
		while int(_volley["left"]) > 0 and float(_volley["t"]) >= float(_volley["next"]):
			_volley["next"] = float(_volley["next"]) + float(_volley["every"])
			_volley["left"] = int(_volley["left"]) - 1
			var t = _volley["target"]
			if t == null or not is_instance_valid(t) or t.hp <= 0.0:
				t = _focus()
				_volley["target"] = t
			var from: Vector2 = player.global_position + Vector2(0, -14)
			var dir: Vector2 = ((t.center() - from).normalized() if t != null else Vector2.from_angle(player.aim.angle())).rotated(deg_to_rad(randf_range(-0.5, 0.5) * float(Game.ult_def("bow")["spread_deg"])))
			_arrows.append({"pos": from, "dir": dir, "dist": 0.0, "hit": {}, "mult": float(_volley["mult"])})
			player.set("_since_attack", 0.0)
			player.set("_atk_cd", 0.04)
			Sfx.play("swing", 1.8, 0.1)
		if int(_volley["left"]) <= 0:
			_volley = {}
	var d := Game.ult_def("bow")
	var spd := float(d["speed"])
	for a in _arrows.duplicate():
		var step: float = spd * delta
		var p0: Vector2 = a["pos"]
		var p1: Vector2 = p0 + a["dir"] * step
		a["pos"] = p1
		a["dist"] = float(a["dist"]) + step
		for e in _enemies():
			if is_instance_valid(e) and e.hp > 0.0 and not (a["hit"] as Dictionary).has(e.get_instance_id()):
				if Geometry2D.get_closest_point_to_segment(e.center(), p0, p1).distance_to(e.center()) <= 6.0 + e.hit_radius:
					a["hit"][e.get_instance_id()] = true
					_hit(e, float(a["mult"]), {"dir": a["dir"], "color": Color(1.0, 0.85, 0.3)})
		if float(a["dist"]) >= float(d["range"]):
			_arrows.erase(a)


# ---------------------------------------------------------------- 지팡이: 화면 전체 유성·낙뢰
## 지금 카메라가 비추는 세계 영역(등급 보너스만큼 넓게)
func screen_rect(area := 1.0) -> Rect2:
	var cam := get_viewport().get_camera_2d()
	var vs := get_viewport().get_visible_rect().size
	var center: Vector2 = cam.get_screen_center_position() if cam != null else player.global_position
	var size := vs / (cam.zoom if cam != null else Vector2.ONE) * area
	return Rect2(center - size * 0.5, size)


func _tick_storm(delta: float) -> void:
	if _storm.is_empty():
		return
	_storm["t"] = float(_storm["t"]) + delta
	var r := screen_rect(float(_storm["area"]))
	if randf() < 0.6:      # 유성은 쉴 새 없이 떨어진다(그림)
		_meteors.append({"to": Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y)), "t": 0.0, "dur": 0.35})
	var every := float(_storm["every"])
	while int(_storm["done"]) < int(_storm["pulses"]) and float(_storm["t"]) >= every * (int(_storm["done"]) + 0.5):
		_storm["done"] = int(_storm["done"]) + 1
		var hit := 0
		for e in _enemies():
			if is_instance_valid(e) and e.hp > 0.0 and r.has_point(e.global_position):
				_hit(e, float(_storm["mult"]), {"color": Color(0.75, 0.8, 1.0), "quiet": hit > 12})
				hit += 1
				if hit <= 14:
					_bolts.append({"x": e.center().x, "top": r.position.y - 20.0, "bot": e.center().y, "t": 0.0, "dur": 0.22})
		Game.add_shake(4.0, true)
		Sfx.play("boom", 1.0 + 0.1 * int(_storm["done"]))
	if float(_storm["t"]) >= every * int(_storm["pulses"]):
		_storm = {}


# ---------------------------------------------------------------- 그림(가산 혼합, HDR)
func _draw() -> void:
	if not _slash.is_empty():
		var k := minf(1.0, float(_slash["t"]) / float(_slash["dur"]))
		var front := float(_slash["len"]) * (1.0 - pow(1.0 - k, 2.0))
		var dir: Vector2 = _slash["dir"]
		var c: Vector2 = _slash["o"] + dir * front
		var half := float(_slash["w"]) * 0.5
		var fade := 1.0 - k * 0.6
		# 초승달: 진행 방향으로 볼록한 호를 여러 겹(바깥 금빛 → 안쪽 흰 코어)
		for layer in 4:
			var thick: float = [26.0, 16.0, 9.0, 4.0][layer]
			var col: Color = [Color(1.0, 0.55, 0.15, 0.25), Color(1.4, 0.95, 0.4, 0.45), Color(1.7, 1.5, 0.9, 0.7), Color(2.2, 2.1, 1.8, 0.95)][layer]
			col.a *= fade
			var pts := PackedVector2Array()
			for i in 17:
				var u := -1.0 + 2.0 * i / 16.0
				var bulge := (1.0 - u * u) * half * 0.35
				pts.append(c + dir.orthogonal() * u * half + dir * bulge - dir * layer * 3.0)
			draw_polyline(pts, col, thick * (0.6 + 0.4 * fade))
		draw_line(_slash["o"], c, Color(1.3, 1.0, 0.5, 0.25 * fade), half * 0.4)      # 지나간 자리 잔광
	for dbr in _debris:
		var kk := float(dbr["t"]) / float(dbr["dur"])
		draw_rect(Rect2(dbr["pos"] - Vector2(2, 2), Vector2(4, 4)), Color(1.2, 0.9, 0.5, 1.0 - kk))
	for a in _arrows:
		var p: Vector2 = a["pos"]
		var dv: Vector2 = a["dir"]
		draw_line(p - dv * 26.0, p, Color(1.2, 0.85, 0.3, 0.45), 4.0)
		draw_line(p - dv * 16.0, p, Color(2.0, 1.7, 0.8), 1.6)
		draw_circle(p, 2.2, Color(2.2, 2.0, 1.4))
	for m in _meteors:
		var k2 := float(m["t"]) / float(m["dur"])
		var to: Vector2 = m["to"]
		var from := to + Vector2(90, -170)
		var mp := from.lerp(to, minf(1.0, k2 * 1.25))
		if k2 < 0.8:
			draw_line(mp + Vector2(30, -56), mp, Color(1.4, 0.6, 0.25, 0.5), 7.0)
			draw_circle(mp, 6.0, Color(1.8, 0.9, 0.35))
			draw_circle(mp, 3.0, Color(2.2, 1.9, 1.3))
		else:
			var rr := 8.0 + 30.0 * (k2 - 0.8) / 0.2
			draw_arc(to, rr, 0.0, TAU, 20, Color(1.6, 0.8, 0.3, 1.0 - (k2 - 0.8) / 0.2), 3.0)
	for b in _bolts:
		var k3 := float(b["t"]) / float(b["dur"])
		var x := float(b["x"])
		var pts2 := PackedVector2Array()
		var y := float(b["top"])
		var bot := float(b["bot"])
		var i2 := 0
		while y < bot:
			pts2.append(Vector2(x + (randf_range(-7, 7) if i2 % 2 == 1 else 0.0), y))
			y += 24.0
			i2 += 1
		pts2.append(Vector2(x, bot))
		draw_polyline(pts2, Color(0.8, 1.0, 1.8, 0.5 * (1.0 - k3)), 6.0)
		draw_polyline(pts2, Color(1.8, 1.9, 2.2, 1.0 - k3), 2.0)
		draw_circle(Vector2(x, bot), 10.0 * (1.0 - k3), Color(1.2, 1.4, 2.0, 0.6))
