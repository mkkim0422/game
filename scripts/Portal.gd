class_name Portal
extends Node2D
## 귀환 포탈: 바닥에 열리는 푸른 차원문 소용돌이. 던전(마을로)과 마을(던전으로) 양쪽에서 같은 그림을 쓴다.

var _t := 0.0


func _ready() -> void:
	z_index = -1
	scale = Vector2(0.2, 0.2)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var l := PointLight2D.new()
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	l.texture = tex
	l.color = Color(0.4, 0.7, 1.0)
	l.energy = 0.9
	l.position = Vector2(0, -8)
	add_child(l)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	# 위에서 비스듬히 본 타원 소용돌이
	draw_set_transform(Vector2(0, -4), 0.0, Vector2(1.0, 0.55))
	draw_circle(Vector2.ZERO, 20.0, Color(0.05, 0.12, 0.3, 0.75))
	for ring in 3:
		var r := 19.0 - ring * 5.5
		var pts := PackedVector2Array()
		for i in 25:
			var a := _t * (2.2 + ring * 0.9) + i * TAU / 32.0
			pts.append(Vector2.from_angle(a) * r)
		draw_polyline(pts, Color(0.45 + ring * 0.2, 0.75 + ring * 0.08, 1.0, 0.95), 2.5 - ring * 0.5)
	draw_circle(Vector2.ZERO, 3.5 + sin(_t * 5.0), Color(0.85, 0.95, 1.0))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in 5:      # 위로 피어오르는 빛가루
		var k := fmod(_t * 0.6 + i * 0.2, 1.0)
		draw_rect(Rect2(Vector2(sin(i * 2.4 + _t) * 14.0, -6.0 - k * 26.0), Vector2(2, 2)), Color(0.6, 0.85, 1.0, 1.0 - k))
