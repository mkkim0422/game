class_name TownNpc
extends Node2D
## 마을 주민의 생활 모션(그림은 기존 캐릭터 스프라이트를 색만 바꿔 쓴다). 충돌·대화는 없다.
##   smith: 제자리에서 주기적으로 모루를 내리치고 불꽃을 튀긴다.
##   herb : 두 지점 사이를 천천히 오가다 멈춰 서서 머리 위에 말풍선 이모티콘을 띄운다.

var role := "smith"
var frames: Array = []        # [서 있는 그림, 걷는 그림]
var tint := Color.WHITE
var a := Vector2.ZERO         # herb: 오가는 두 지점
var b := Vector2.ZERO
var player: Node2D = null
var fx: Node = null

var _spr: Sprite2D
var _t := 0.0
var _phase := 0.0             # smith: 망치질 한 번의 진행(0~1)
var _struck := false
var _goal := Vector2.ZERO
var _wait := 0.0
var _bubble := 0.0            # 말풍선이 떠 있는 남은 시간
var _emote := 0


func _ready() -> void:
	_spr = Sprite2D.new()
	_spr.texture = frames[0]
	_spr.offset = Vector2(0, -19)
	_spr.modulate = tint
	_spr.z_index = 0
	add_child(_spr)
	_goal = b
	_t = randf() * 3.0


func _process(delta: float) -> void:
	_t += delta
	if role == "smith":
		_phase += delta / 1.15
		if _phase >= 0.55 and not _struck:
			_struck = true
			var at := global_position + Vector2(13, -9)
			CombatFx.shards(fx, at, [Color(1.0, 0.75, 0.2), Color(1.0, 0.95, 0.6), Color(1.0, 0.45, 0.1)], 6, 0.7)
			_spr.scale = Vector2(1.08, 0.92)
			create_tween().tween_property(_spr, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			if player != null and player.global_position.distance_to(global_position) < 130.0:
				Sfx.play("anvil", 1.0, 0.3)
		if _phase >= 1.0:
			_phase = 0.0
			_struck = false
			if randf() < 0.3:
				_phase = -1.2          # 가끔 숨을 고른다
	else:
		if _wait > 0.0:
			_wait -= delta
			_spr.texture = frames[0]
			_spr.position.y = 0.0
		else:
			var to := _goal - position
			if to.length() < 2.0:
				_goal = a if _goal == b else b
				_wait = randf_range(2.2, 4.0)
				_bubble = 2.0
				_emote = randi() % 3
			else:
				position += to.normalized() * 13.0 * delta
				_spr.flip_h = to.x < 0.0
				_spr.texture = frames[0]          # 걷는 그림을 번갈아 쓰면 두 장의 얼굴이 달라 눈이 깜빡거린다. 한 장으로 두고 위아래 바운스만 준다
				_spr.position.y = -1.0 * absf(sin(_t / 0.3 * PI))
		_bubble = maxf(0.0, _bubble - delta)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-8, -1, 16, 4), Color(0, 0, 0, 0.3))
	if role == "smith":
		# 모루와 받침 그루터기
		draw_rect(Rect2(7, -6, 12, 8), Color(0.3, 0.2, 0.12))
		draw_rect(Rect2(5, -11, 16, 5), Color(0.2, 0.2, 0.24))
		draw_rect(Rect2(3, -11, 20, 2), Color(0.42, 0.43, 0.48))
		draw_rect(Rect2(21, -10, 3, 2), Color(0.2, 0.2, 0.24))
		# 망치: 들어 올렸다가(0~0.55) 내리친다
		var lift := sin(clampf(_phase, 0.0, 0.55) / 0.55 * PI * 0.5) if _phase < 0.55 else maxf(0.0, 1.0 - (_phase - 0.55) * 14.0)
		var hand := Vector2(8, -16)
		var head := hand + Vector2(6, -2).rotated(-lift * 1.5)
		draw_line(hand, head, Color(0.45, 0.3, 0.15), 2.0)
		draw_rect(Rect2(head - Vector2(3, 3), Vector2(6, 5)), Color(0.55, 0.56, 0.62))
		if _struck and _phase < 0.68:
			draw_circle(Vector2(13, -11), 5.0, Color(1.0, 0.85, 0.4, 0.7))
	elif _bubble > 0.0:
		# 픽셀 말풍선 + 이모티콘(새싹 · 하트 · 음표)
		var o := Vector2(-8, -56 - sin(_t * 3.0))
		var alpha := minf(1.0, _bubble * 3.0)
		draw_rect(Rect2(o + Vector2(-1, 1), Vector2(18, 13)), Color(0.08, 0.07, 0.1, alpha))
		draw_rect(Rect2(o + Vector2(1, -1), Vector2(14, 17)), Color(0.08, 0.07, 0.1, alpha))
		draw_rect(Rect2(o, Vector2(16, 15)), Color(1, 1, 0.96, alpha))
		draw_rect(Rect2(o + Vector2(6, 15), Vector2(4, 2)), Color(1, 1, 0.96, alpha))
		draw_rect(Rect2(o + Vector2(7, 17), Vector2(2, 2)), Color(1, 1, 0.96, alpha))
		var c := o + Vector2(8, 8)
		match _emote:
			0:
				var g := Color(0.3, 0.7, 0.3, alpha)
				draw_rect(Rect2(c + Vector2(-1, -1), Vector2(2, 6)), g)
				draw_rect(Rect2(c + Vector2(-5, -4), Vector2(4, 3)), g)
				draw_rect(Rect2(c + Vector2(1, -5), Vector2(4, 3)), g)
			1:
				var r := Color(0.9, 0.3, 0.4, alpha)
				draw_rect(Rect2(c + Vector2(-5, -4), Vector2(4, 4)), r)
				draw_rect(Rect2(c + Vector2(1, -4), Vector2(4, 4)), r)
				draw_rect(Rect2(c + Vector2(-4, 0), Vector2(8, 2)), r)
				draw_rect(Rect2(c + Vector2(-2, 2), Vector2(4, 2)), r)
			_:
				var n := Color(0.25, 0.35, 0.75, alpha)
				draw_rect(Rect2(c + Vector2(1, -5), Vector2(2, 8)), n)
				draw_rect(Rect2(c + Vector2(3, -5), Vector2(3, 2)), n)
				draw_rect(Rect2(c + Vector2(-3, 1), Vector2(5, 4)), n)
