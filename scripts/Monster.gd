class_name Monster
extends EnemyBase
## 던전 몬스터. stages_master.json의 monsters 정의(ai)에 따라 움직이고 플레이어를 공격한다.
##   melee_chase  근접 돌진형: 붙으면 베고, 조금 떨어져 있으면 직선 예고 후 돌진
##   swarm        빠르게 달라붙어 짧게 문다
##   hit_and_run  치고 빠진다
##   ranged_kite  거리를 두고 투사체를 쏜다
##   slow_slam    느리게 다가와 넓은 원형 강타
##   leap_ambush  플레이어 발밑에 예고 후 뛰어든다
##   caster_summon 3갈래 탄 + 하수인 소환
## 엘리트 변이(elite): 크고 단단하며 접두사 하나를 가진다 — 신속 / 폭발 / 분열

const AFFIX := {"swift": "신속", "volatile": "폭발", "splitter": "분열"}
const AFFIX_COLOR := {"swift": Color(0.5, 0.95, 1.0), "volatile": Color(1.0, 0.5, 0.25), "splitter": Color(0.75, 1.0, 0.45)}

var def: Dictionary = {}
var ai := "melee_chase"
var damage := 5.0
var speed := 55.0
var player: Node2D = null
var room := Rect2()           # 처음 놓인 방(픽셀). 깨어나면 방을 벗어나 복도 너머까지 쫓아간다
var awake := false            # 던전에서는 플레이어가 다가오거나 맞기 전까지 잠들어 있다
var _route_t := 0.0
var _via := Vector2.ZERO
var dungeon: Node = null      # 하수인 소환·처치 집계를 맡는 DungeonRun
var affix := ""
var is_add := false           # 소환된 하수인(보상·분열 없음)
var element_color := Color(1.0, 0.45, 0.3)

var _state := "spawn"
var _st := 0.6                # 현재 상태의 남은 시간
var _cd := 1.0                # 다음 공격까지
var _cd2 := 4.0               # 보조 행동(소환 등)
var _dir := Vector2.RIGHT
var _frames: Array = []
var _anim := 0.0
var _dash_hit := false
var _strafe := 1.0
var _stuck_t := 0.0
var _stuck_from := Vector2.ZERO
var _halt_from := Vector2.ZERO
var _wanted := false        # 이번 프레임에 걸으려고 했는가
var _unstick := 0.0         # 끼었을 때: 이 시간 동안은 질러가지 않고 길찾기 칸을 따라간다
var _halt_t := 0.0          # 걸으려는데 못 움직인 시간
var _flip_cd := 0.0
var _adds: Array = []
var _aim := Vector2.RIGHT     # 플레이어를 향한 실제 방향(조준용). _think의 to는 계단을 거치는 '걸어갈 방향'이다
var _same_level := true


func configure(monster_def: Dictionary, hp_value: float, damage_value: float, elite := false) -> void:
	def = monster_def
	ai = def.get("ai", "melee_chase")
	is_dummy = false
	display_name = def["name"]
	max_hp = hp_value
	damage = damage_value
	speed = float(def.get("speed", 55.0)) * (1.0 + Game.contract("enemy_speed"))
	if def.has("element"):
		element_color = Game.element_color(def["element"])
	if elite:
		is_elite = true
		affix = AFFIX.keys()[randi() % AFFIX.size()]
		max_hp *= 3.5
		damage *= 1.25
		display_name = "%s %s" % [AFFIX[affix], def["name"]]
		if affix == "swift":
			speed *= 1.35


func _ready() -> void:
	super._ready()
	for path in def.get("sprites", []):
		_frames.append(load(path))
	var big: float = 96.0 if _frames[0].get_width() >= 96 else 48.0
	var s := (1.3 if is_elite else 1.0) * float(def.get("scale", 1.0))
	setup(_frames[0], s, Vector2(big * 0.5, big * 0.92))
	hit_radius = big * 0.23 * s
	hit_offset = Vector2(0, -big * 0.38 * s)
	_dps_l.visible = false
	_status_l.position = Vector2(-80, 2)
	if def.has("modulate"):
		sprite.modulate = Color(def["modulate"])
	elif is_elite:
		sprite.modulate = Color.WHITE.lerp(AFFIX_COLOR[affix], 0.45)
	# 등장: 바닥에서 솟아오르듯 0.6초 동안 나타난다(그동안 공격하지 않음)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.5)
	_cd = randf_range(0.8, 1.8)
	_strafe = 1.0 if randf() < 0.5 else -1.0
	died.connect(_on_died)


func fx() -> Node:
	return get_parent()


func _alive_player() -> bool:
	return player != null and is_instance_valid(player) and not player.dead


func _speed() -> float:
	var m := 1.0
	if statuses.has("chill"):
		m *= 1.0 - float(_status["chill"].get("slow", 0.3))
	if statuses.has("slow"):
		m *= 0.6
	if statuses.has("poison"):
		m *= 1.0 - Game.bless("poison_slow")
	return speed * m


## 걸음을 옮긴다. 벽에 막혀 거의 못 움직였으면 false
func _move(dir: Vector2, delta: float, mult := 1.0) -> bool:
	if dir == Vector2.ZERO:
		return true
	_wanted = true
	var was := global_position
	var step := dir.normalized() * _speed() * mult * delta
	# 서로 겹치지 않게 살짝 밀어낸다(사냥터는 90마리라 근처 칸의 적만 본다)
	var others: Array = dungeon.near_enemies(global_position) if dungeon != null and dungeon.has_method("near_enemies") else get_tree().get_nodes_in_group("enemies")
	for other in others:
		if other != self and other.global_position.distance_to(global_position) < hit_radius + other.hit_radius:
			step += (global_position - other.global_position).normalized() * 30.0 * delta
	var next := global_position + step
	if _free(next):
		global_position = next
	elif _free(Vector2(next.x, global_position.y)):
		global_position.x = next.x
	elif _free(Vector2(global_position.x, next.y)):
		global_position.y = next.y
	_anim += delta
	return global_position.distance_to(was) > _speed() * mult * delta * 0.3


## 방 안이고 절벽 턱에 걸리지 않는 자리인가
func _free(p: Vector2) -> bool:
	if dungeon == null:
		return room.grow(-14.0).has_point(p)
	if not dungeon.walk_solid(p):
		return true
	# 밀려서 이미 막힌 곳 안에 들어와 있으면 빠져나올 수 있게 움직임을 허용한다(안 그러면 그 자리에 영영 갇힌다)
	return dungeon.walk_solid(global_position) and not dungeon.wall_at(p)


func _go(state: String, time: float) -> void:
	_state = state
	_st = time


## 경직: 짧게 멈추고 뒤로 밀린다. 공격을 예고하던 중이면 그 공격이 끊긴다(대검 기본 공격)
func stagger(seconds: float, push: Vector2) -> void:
	if cc_immune:
		seconds *= 0.3
		push *= 0.3
	stun(seconds)
	if _state == "windup":
		_go("recover", seconds + 0.2)
		say("끊김", Color(1.0, 0.85, 0.4))
		Game.test("interrupt", display_name)
	var steps := 4
	for i in steps:
		var next := global_position + push / steps
		if not _free(next):
			break
		global_position = next


func wake() -> void:
	if awake:
		return
	awake = true
	for other in get_tree().get_nodes_in_group("enemies"):
		if other is Monster and not other.awake and not other.is_boss and other.global_position.distance_to(global_position) < 150.0:
			other.wake.call_deferred()


func _hit_player(mult := 1.0) -> void:
	if _alive_player():
		player.take_damage(damage * mult, {"from": self, "melee": true})


func _shoot(dir: Vector2, mult := 1.0, bullet_speed := 150.0) -> void:
	var b := EnemyBullet.new()
	b.velocity = dir.normalized() * bullet_speed
	b.damage = damage * mult
	b.color = element_color
	b.bounds = dungeon.bounds() if dungeon != null else room.grow(40.0)
	b.target = player
	b.source = self
	fx().add_child(b)
	b.global_position = center()
	Sfx.play("arrow", 0.7, 0.08)


func _process(delta: float) -> void:
	super._process(delta)
	queue_redraw()
	if hp <= 0.0 or not _alive_player():
		return
	if _state == "spawn":
		_st -= delta
		if _st <= 0.0:
			_go("move", 0.0)
		return
	var to0: Vector2 = player.global_position - global_position
	if not awake:
		# 잠든 상태: 맞았거나, 플레이어가 가까이서 보이면 깨어나고 옆의 동료도 같이 깨운다
		var see: bool = to0.length() < 250.0 and (room.has_point(player.global_position) or to0.length() < 90.0 or dungeon.sees(global_position, player.global_position))
		if dungeon == null or not dungeon.has_method("sees") or hp < max_hp or (not is_boss and see):
			wake()
		else:
			return
	if is_disabled():
		return
	_cd -= delta
	_cd2 -= delta
	_st -= delta
	var to: Vector2 = player.global_position - global_position
	var dist := to.length()
	_aim = to
	if dungeon != null:
		_unstick = maxf(0.0, _unstick - delta)
		# 길찾기는 던전 전체 격자라 매 프레임 돌리지 않고 0.2초마다 새로 구한다(곧장 보이면 플레이어를 그대로 쫓는다)
		_route_t -= delta
		if _route_t <= 0.0 or global_position.distance_to(_via) < 6.0:
			_route_t = randf_range(0.18, 0.26)
			_via = dungeon.route(global_position, player.global_position, _unstick > 0.0)
			if _via.distance_to(player.global_position) < 1.0:
				_via = Vector2.INF
		var via: Vector2 = player.global_position if _via == Vector2.INF else _via
		_same_level = via.distance_to(player.global_position) < 1.0
		if not _same_level:
			to = via - global_position
	_flip_cd -= delta
	if sprite != null and _state != "dash":
		if absf(to.x) > 4.0 and sprite.flip_h != (to.x < 0.0) and _flip_cd <= 0.0:
			sprite.flip_h = to.x < 0.0
			_flip_cd = 0.25          # 좌우를 너무 자주 뒤집지 않는다(모서리에서 떠는 것처럼 보인다)
		if _frames.size() > 1:
			sprite.texture = _frames[int(_anim / 0.22) % 2]
	_think(delta, to, dist)
	# 끼임 감지(자동 테스트용 기록): 1.5초 동안 계속 걸으려 했는데 제자리(순이동 6px 미만)면 남긴다. 제자리에서 떠는 것도 잡힌다
	# 끼임 복구: 걸으려는데 0.35초 동안 거의 못 움직였으면 1초 동안 길찾기 칸을 그대로 따라가고, 옆걸음 방향도 바꾼다
	if _wanted and global_position.distance_to(_halt_from) < 1.5:
		_halt_t += delta
		if _halt_t > 0.35:
			_halt_t = 0.0
			_unstick = 1.0
			_strafe = -_strafe
			if _state == "retreat":
				_go("move", 0.0)
	else:
		_halt_t = 0.0
		_halt_from = global_position
	if (_state == "move" or _state == "retreat") and _wanted:
		_stuck_t += delta
		if _stuck_t >= 1.5:
			if global_position.distance_to(_stuck_from) < 6.0 and dist > hit_radius + 20.0:
				Game.test("stuck", "%s %s 위치 (%.0f, %.0f) 플레이어 (%.0f, %.0f) 거리 %.0f 같은층 %s 방향 (%.0f, %.0f) 상태 %s" % [display_name, ai, global_position.x - room.position.x, global_position.y - room.position.y, player.global_position.x - room.position.x, player.global_position.y - room.position.y, dist, _same_level, to.x, to.y, _state])
			_stuck_t = 0.0
			_stuck_from = global_position
	else:
		_stuck_t = 0.0
		_stuck_from = global_position
	_wanted = false


## 상태별 행동. Boss가 덮어쓴다
func _think(delta: float, to: Vector2, dist: float) -> void:
	match _state:
		"windup", "recover":
			if _st <= 0.0:
				_go("move", 0.0)
		"dash":
			var next := global_position + _dir * 300.0 * delta
			if _free(next):
				global_position = next
			else:
				_st = 0.0
			if not _dash_hit and dist < hit_radius + 12.0:
				_dash_hit = true
				_hit_player(1.2)
			if _st <= 0.0:
				_go("recover", 0.6)
		"retreat":
			_move(-to, delta, 1.2)
			if _st <= 0.0:
				_go("move", 0.0)
		"move":
			match ai:
				"ranged_kite", "caster_summon":
					_think_ranged(delta, to, dist)
				"slow_slam":
					if dist < 46.0 and _cd <= 0.0:
						_slam(global_position, 54.0, 0.8, 1.0)
						_cd = 2.6
					elif dist > 30.0:
						_move(to, delta)
				"leap_ambush":
					if dist > 50.0 and dist < 180.0 and _cd <= 0.0:
						_leap()
					elif dist < 26.0 and _cd <= 0.0:
						_swing(0.3)
					else:
						_move(to.rotated(0.5 * _strafe) if dist < 120.0 else to, delta)
				_:
					var reach := hit_radius + 15.0
					if dist < reach and _cd <= 0.0:
						_swing(0.22 if ai == "swarm" else 0.35)
					elif ai == "melee_chase" and _same_level and dist > 55.0 and dist < 125.0 and _cd <= 0.0:
						_charge(_aim)
					elif dist > reach - 6.0:
						_move(to, delta)


func _think_ranged(delta: float, to: Vector2, dist: float) -> void:
	if dist < 85.0:
		if not _move(-_aim, delta):
			_move(_aim.orthogonal() * _strafe, delta)        # 등 뒤가 벽이면 옆으로 빠진다
	elif dist > 165.0 or not _same_level:
		_move(to, delta)
	else:
		if not _move(to.orthogonal() * _strafe, delta, 0.6):
			_strafe = -_strafe
		if randf() < delta * 0.4:
			_strafe = -_strafe
	if _cd <= 0.0 and dist < 230.0:
		_cd = 2.0 if ai == "ranged_kite" else 2.6
		if affix == "swift":
			_cd *= 0.7
		_go("windup", 0.4)
		_flash = 0.6
		var aim := _aim
		get_tree().create_timer(0.38).timeout.connect(func() -> void:
			if hp > 0.0 and not is_disabled() and _alive_player():
				var d: Vector2 = player.center() - center()
				if ai == "caster_summon":
					for a in [-0.3, 0.0, 0.3]:
						_shoot(d.rotated(a), 0.7, 130.0)
				else:
					_shoot(d if d != Vector2.ZERO else aim))
	if ai == "caster_summon" and _cd2 <= 0.0:
		_cd2 = 8.0
		_adds = _adds.filter(func(a) -> bool: return is_instance_valid(a) and a.hp > 0.0)
		if _adds.size() < 2 and dungeon != null:
			say("소환", element_color)
			_adds.append(dungeon.spawn_add(String(def.get("summon", "")), global_position + Vector2(randf_range(-30, 30), randf_range(-30, 30))))


## 붙어서 베기: 짧은 예고 뒤, 아직 가까이 있으면 맞는다
func _swing(windup: float) -> void:
	_cd = (1.3 if ai == "swarm" else 1.6) * (0.7 if affix == "swift" else 1.0)
	_go("windup", windup + 0.15)
	var reach := hit_radius + 22.0
	Telegraph.spawn(fx(), {"caster": self, "pos": global_position, "shape": "circle", "radius": reach, "dur": windup, "follow": self,
		"on_fire": func(t: Telegraph) -> void:
			if hp > 0.0 and not is_disabled() and _alive_player() and t.contains(player.global_position):
				_hit_player()
				Sfx.play("swing", 0.8, 0.05)
			if ai == "hit_and_run":
				_go("retreat", 0.9)})


## 직선 예고 후 돌진
func _charge(to: Vector2) -> void:
	_cd = 3.2
	_dir = to.normalized()
	_dash_hit = false
	_go("windup", 0.55)
	Telegraph.spawn(fx(), {"caster": self, "pos": global_position, "shape": "line", "dir": _dir, "length": 115.0, "width": 18.0, "dur": 0.5,
		"on_fire": func(_t: Telegraph) -> void:
			if hp > 0.0 and not is_disabled():
				_go("dash", 0.36)
				Sfx.play("dash", 0.7, 0.05)})


func _slam(pos: Vector2, radius: float, windup: float, mult: float) -> void:
	_go("windup", windup + 0.25)
	Telegraph.spawn(fx(), {"caster": self, "pos": pos, "shape": "circle", "radius": radius, "dur": windup, "color": element_color,
		"on_fire": func(t: Telegraph) -> void:
			if hp <= 0.0:
				return
			Sfx.play("hammer", 0.8, 0.05)
			if _alive_player() and t.contains(player.global_position):
				_hit_player(mult)})


func _leap() -> void:
	_cd = 3.4
	var dest: Vector2 = player.global_position
	if dungeon != null and dungeon.walk_solid(dest):
		dest = global_position
	elif dungeon == null:
		dest = dest.clamp(room.position + Vector2(16, 16), room.end - Vector2(16, 16))
	_go("windup", 1.0)
	Telegraph.spawn(fx(), {"caster": self, "pos": dest, "shape": "circle", "radius": 32.0, "dur": 0.65, "color": element_color,
		"on_fire": func(t: Telegraph) -> void:
			if hp <= 0.0 or is_disabled():
				return
			global_position = dest
			Sfx.play("blink", 0.7, 0.05)
			CombatFx.spawn(fx(), "ring", {"pos": dest, "r0": 6, "r1": 34, "color": element_color, "dur": 0.25})
			if _alive_player() and t.contains(player.global_position):
				_hit_player(1.2)})


func _on_died() -> void:
	if statuses.has("burn") and Game.bless("burn_spread_radius") > 0.0:
		for other in get_tree().get_nodes_in_group("enemies"):
			if other != self and other.center().distance_to(center()) <= Game.bless("burn_spread_radius"):
				other.apply_status("burn", 2, float(statuses["burn"]["attack"]))
	if affix == "volatile":
		var p := global_position
		var dmg := damage
		var target := player
		Telegraph.spawn(fx(), {"caster": self, "pos": p, "shape": "circle", "radius": 50.0, "dur": 0.7, "color": Color(1.0, 0.55, 0.2),
			"on_fire": func(t: Telegraph) -> void:
				Sfx.play("boom", 1.0, 0.05)
				if is_instance_valid(target) and t.contains(target.global_position):
					target.take_damage(dmg * 1.5, {})})
	elif affix == "splitter" and dungeon != null:
		for i in 2:
			dungeon.spawn_add(String(def.get("id", "")), global_position + Vector2(-14 + 28 * i, 6), 0.3)


func _draw() -> void:
	if hp <= 0.0:
		return
	if is_elite or is_boss:
		var c: Color = AFFIX_COLOR.get(affix, Color(def.get("aura", "#ffd27a")))
		var r := hit_radius * 1.5 + 2.0 * sin(_t * 5.0)
		draw_arc(Vector2(0, -2), r, 0, TAU, 28, Color(c, 0.75), 1.5)
		draw_circle(Vector2(0, -2), r, Color(c, 0.13))
	# 체력 바: 한 대라도 맞은 뒤부터 보인다 (보스는 화면 위 HUD)
	if not is_boss and hp < max_hp:
		var w := 22.0 if not is_elite else 30.0
		var top := hit_offset.y - hit_radius - 12.0
		draw_rect(Rect2(-w * 0.5 - 1, top - 1, w + 2, 5), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(-w * 0.5, top, w * clampf(hp / max_hp, 0.0, 1.0), 3), Color(0.95, 0.25, 0.25) if not is_elite else Color(1.0, 0.7, 0.2))
