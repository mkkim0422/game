class_name RanchGate
extends Node2D
## 관리자 패널로 소환하는 비밀 황금 목장 직통 황금 차원문. 마을과 던전 어디든 플레이어 근처 빈 바닥에 열린다.
## 플레이어가 한 번 떨어졌다가(또는 0.8초 뒤) 차원문 안으로 들어서면 열쇠 없이 황금 목장으로 들어간다.

var player: Node2D
var _t := 0.0
var _armed := false
var used := false


func _ready() -> void:
	add_to_group("ranch_gate")
	z_index = -1
	scale = Vector2(0.2, 0.2)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 플레이어 근처의 빈 바닥 한 곳(벽·장애물에 겹치지 않는 곳). 없으면 플레이어 자리
static func safe_spot(p: CharacterBody2D, dungeon: Node) -> Vector2:
	var origin := p.global_position
	for dist in [48.0, 64.0, 36.0, 80.0]:
		for i in 8:
			var cand: Vector2 = origin + Vector2.from_angle(TAU * i / 8.0 + 0.3) * dist
			if p.test_move(Transform2D(0.0, cand), Vector2.ZERO):
				continue
			if dungeon != null and dungeon.has_method("wall_at") and (dungeon.wall_at(cand) or dungeon.wall_at(cand + Vector2(0, -12))):
				continue
			if dungeon != null and dungeon.has_method("is_blocked") and dungeon.is_blocked(Rect2(), cand, 14.0):
				continue
			return cand
	return origin


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if used or player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	var d := player.global_position.distance_to(global_position)
	if not _armed and (d > 26.0 or _t > 0.8):
		_armed = true
	if _armed and d < 14.0 and _t > 0.4:
		used = true
		Sfx.play("door", 0.8)
		Game.test("ranch_gate_enter", "")
		Game.start_ranch(true)


func _draw() -> void:
	draw_set_transform(Vector2(0, -4), 0.0, Vector2(1.0, 0.55))
	draw_circle(Vector2.ZERO, 26.0, Color(0.3, 0.2, 0.02, 0.85))
	for ring in 3:
		var r := 24.0 - ring * 7.0
		var pts := PackedVector2Array()
		for i in 25:
			pts.append(Vector2.from_angle(-_t * (2.0 + ring) + i * TAU / 32.0) * r)
		draw_polyline(pts, Color(1.0, 0.85 + ring * 0.05, 0.3 + ring * 0.2), 3.0 - ring * 0.6)
	draw_circle(Vector2.ZERO, 4.0 + sin(_t * 5.0), Color(1.0, 0.97, 0.8))
	draw_set_transform(Vector2.ZERO)
	for i in 8:      # 솟아오르는 금빛 반짝이
		var k := fmod(_t * 0.6 + i * 0.13, 1.0)
		draw_rect(Rect2(sin(i * 2.3 + _t) * 18.0, -6.0 - k * 34.0, 2, 2), Color(1.0, 0.88, 0.35, 1.0 - k))
	# 위에 뜬 소 머리 표식
	var b := sin(_t * 3.0) * 2.0
	draw_rect(Rect2(-5, -44 + b, 10, 7), Color(1.0, 0.82, 0.25))
	draw_rect(Rect2(-7, -46 + b, 2, 3), Color(0.95, 0.95, 0.95))
	draw_rect(Rect2(5, -46 + b, 2, 3), Color(0.95, 0.95, 0.95))
	draw_rect(Rect2(-3, -42 + b, 1, 1), Color(0.1, 0.1, 0.1))
	draw_rect(Rect2(2, -42 + b, 1, 1), Color(0.1, 0.1, 0.1))
