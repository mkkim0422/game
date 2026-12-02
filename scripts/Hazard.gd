class_name Hazard
extends Node2D
## 바이옴 함정. 플레이어 발이 범위 안에 있으면 최대 체력 비율로 피해를 준다(방어력 무시, 대시 무적은 통함).
## poison: 독 웅덩이(원) — 서 있으면 0.5초마다 피해 + 감속
## lava: 용암 해자(사각형) — 0.35초마다 큰 피해
## void: 공허 균열(원) — 3초마다 예고 후 폭발
## spike: 가시 바닥(사각형) — 주기적으로 솟아오름

const LAVA := preload("res://assets/tiles/biome_prop_r0_c4.png")
const RIFT := preload("res://assets/tiles/biome_prop_r1_c11.png")

var kind := "poison"
var radius := 30.0
var rect := Rect2()           # lava·spike: 이 노드 기준 사각형
var target: Node2D = null
var _t := 0.0
var _tick := 0.0
var _armed := false


func _ready() -> void:
	z_index = -2
	_t = randf() * 2.0
	if kind == "void":
		var s := Sprite2D.new()
		s.texture = RIFT
		s.scale = Vector2(1.5, 1.5)
		add_child(s)


func _inside(p: Vector2) -> bool:
	var to := p - global_position
	if kind == "lava" or kind == "spike":
		return rect.has_point(to)
	return to.length() <= radius


func _hurt(ratio: float, text: String, color: Color) -> void:
	target.take_damage(Game.max_hp() * ratio, {"true_damage": true, "iframe": 0.0, "text": text, "color": color, "quiet": kind == "poison"})


func _process(delta: float) -> void:
	_t += delta
	_tick -= delta
	queue_redraw()
	if target == null or not is_instance_valid(target):
		return
	var on := _inside(target.global_position)
	match kind:
		"poison":
			if on:
				target.hazard_slow = 0.25
				if _tick <= 0.0:
					_tick = 0.5
					_hurt(0.03, "독", Color(0.5, 1.0, 0.35))
		"lava":
			if on and _tick <= 0.0:
				_tick = 0.35
				_hurt(0.06, "용암", Color(1.0, 0.5, 0.2))
		"void":
			# 3초 주기: 마지막 0.9초 동안 예고, 끝에 폭발
			var phase := fmod(_t, 3.0)
			if phase > 2.1 and not _armed:
				_armed = true
				Telegraph.spawn(get_parent(), {"pos": global_position, "shape": "circle", "radius": radius, "dur": 0.9,
					"color": Color(0.7, 0.35, 1.0), "on_fire": _burst})
			elif phase < 1.0:
				_armed = false
		"spike":
			var phase2 := fmod(_t, 1.8)
			if phase2 > 1.2 and not _armed:
				_armed = true
				Sfx.play("swing", 1.8, 0.2)
				if on:
					_hurt(0.12, "가시", Color(0.9, 0.9, 1.0))
			elif phase2 < 1.0:
				_armed = false


func _burst(t: Telegraph) -> void:
	Sfx.play("boom", 1.3, 0.1)
	if is_instance_valid(target) and t.contains(target.global_position, 0.0):
		_hurt(0.14, "공허", Color(0.75, 0.45, 1.0))


func _draw() -> void:
	match kind:
		"poison":
			for i in 3:
				var wob := 1.0 + 0.05 * sin(_t * 2.0 + i)
				draw_circle(Vector2(sin(i * 2.1) * 4.0, cos(i * 1.7) * 3.0), (radius - i * 6.0) * wob, Color(0.16 + i * 0.07, 0.42 + i * 0.12, 0.12, 0.42 + i * 0.1))
			draw_arc(Vector2.ZERO, radius, 0, TAU, 32, Color(0.6, 1.0, 0.4, 0.7), 1.0)
			for i in 5:
				var a := i * 1.3 + 0.5
				var life := fmod(_t * 0.8 + i * 0.37, 1.0)
				draw_circle(Vector2(cos(a), sin(a)) * radius * 0.6 + Vector2(0, -life * 8.0), 2.0 * (1.0 - life), Color(0.8, 1.0, 0.6, 0.9 * (1.0 - life)))
		"lava":
			draw_rect(rect.grow(3.0), Color(0.12, 0.05, 0.03))
			var x := rect.position.x
			while x < rect.end.x:
				var y := rect.position.y
				while y < rect.end.y:
					var w := minf(32.0, rect.end.x - x)
					var h := minf(32.0, rect.end.y - y)
					draw_texture_rect_region(LAVA, Rect2(x, y, w, h), Rect2(0, 8, w, minf(h, 16.0)))
					y += 32.0
				x += 32.0
			draw_rect(rect, Color(1.0, 0.75, 0.2, 0.12 + 0.1 * sin(_t * 3.0)))
			draw_rect(rect.grow(1.0), Color(1.0, 0.6, 0.2, 0.9), false, 1.0)
		"void":
			draw_arc(Vector2.ZERO, radius, 0, TAU, 40, Color(0.7, 0.4, 1.0, 0.25 + 0.15 * sin(_t * 4.0)), 1.0)
		"spike":
			var up := fmod(_t, 1.8) > 1.2
			draw_rect(rect, Color(0.08, 0.08, 0.1, 0.75))
			draw_rect(rect, Color(0.6, 0.6, 0.7, 0.8), false, 1.0)
			var x2 := rect.position.x + 6.0
			while x2 < rect.end.x - 2.0:
				var y2 := rect.position.y + 8.0
				while y2 < rect.end.y:
					if up:
						draw_colored_polygon(PackedVector2Array([Vector2(x2 - 3, y2), Vector2(x2, y2 - 9), Vector2(x2 + 3, y2)]), Color(0.9, 0.92, 1.0))
					else:
						draw_circle(Vector2(x2, y2 - 2), 1.2, Color(0.5, 0.5, 0.6))
					y2 += 12.0
				x2 += 12.0
