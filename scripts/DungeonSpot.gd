class_name DungeonSpot
extends Node2D
## 던전 바닥에 서 있는, E로 쓰는 것들. 그림은 전부 코드로 그린다.
##   fshrine  필드 신단(45초 버프)      fountain  정화의 샘        treasure  보물 상자
##   blood    피의 도전 석상(정예 웨이브) stairs    다음 층 계단     exit      마을 귀환 차원문
##   sign     비룡 둥지 경고 팻말(쓸 수 없다)

var kind := "fshrine"
var color := Color.WHITE
var used := false
var data: Dictionary = {}
var room := -1
var _t := 0.0


func _ready() -> void:
	if kind == "stairs" or kind == "exit":
		z_index = -1
	_t = randf() * 3.0


func usable() -> bool:
	return not used and kind != "sign"


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _box(r: Rect2, c: Color, edge := Color(0.07, 0.06, 0.08)) -> void:
	draw_rect(r.grow(1.0), edge)
	draw_rect(r, c)


func _draw() -> void:
	var dim := 0.45 if used else 1.0
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	if kind != "stairs" and kind != "exit":
		draw_circle(Vector2.ZERO, 13.0, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO)
	match kind:
		"fshrine":
			_box(Rect2(-9, -6, 18, 6), Color(0.42, 0.4, 0.44) * dim)
			_box(Rect2(-5, -26, 10, 20), Color(0.55, 0.53, 0.58) * dim)
			_box(Rect2(-8, -30, 16, 4), Color(0.42, 0.4, 0.44) * dim)
			if not used:
				var bob := sin(_t * 3.0) * 2.0
				draw_circle(Vector2(0, -40 + bob), 7.0, Color(color, 0.35))
				draw_circle(Vector2(0, -40 + bob), 4.5, color)
				draw_circle(Vector2(-1, -41 + bob), 1.5, Color.WHITE)
				for i in 4:
					var k := fmod(_t * 0.7 + i * 0.25, 1.0)
					draw_rect(Rect2(sin(i * 2.1 + _t) * 9.0, -30.0 - k * 22.0, 2, 2), Color(color, 1.0 - k))
		"fountain":
			_box(Rect2(-14, -8, 28, 8), Color(0.45, 0.46, 0.5))
			_box(Rect2(-11, -11, 22, 4), Color(0.2, 0.55, 0.85) if not used else Color(0.2, 0.22, 0.26))
			_box(Rect2(-3, -24, 6, 13), Color(0.55, 0.56, 0.6))
			if not used:
				for i in 5:
					var k2 := fmod(_t * 0.9 + i * 0.2, 1.0)
					draw_rect(Rect2(-1.0 + sin(i * 1.7) * 7.0 * k2, -26.0 + k2 * 14.0, 2, 2), Color(0.6, 0.9, 1.0, 1.0 - k2 * 0.6))
		"treasure":
			_box(Rect2(-11, -12, 22, 12), Color(0.5, 0.3, 0.14) * dim)
			_box(Rect2(-11, -18 - (5 if used else 0), 22, 6), Color(0.62, 0.38, 0.18) * dim)
			draw_rect(Rect2(-11, -8, 22, 2), Color(0.95, 0.78, 0.25) * dim)
			draw_rect(Rect2(-2, -11, 4, 5), Color(1.0, 0.86, 0.3) * dim)
			if not used and int(_t * 2.0) % 3 == 0:
				draw_rect(Rect2(7, -22, 2, 2), Color.WHITE)
		"blood":
			_box(Rect2(-10, -6, 20, 6), Color(0.3, 0.26, 0.28) * dim)
			_box(Rect2(-6, -28, 12, 22), Color(0.4, 0.36, 0.38) * dim)
			_box(Rect2(-9, -22, 18, 5), Color(0.4, 0.36, 0.38) * dim)
			_box(Rect2(-4, -36, 8, 8), Color(0.46, 0.42, 0.44) * dim)
			if not used:
				draw_rect(Rect2(-3, -34, 2, 2), Color(1.0, 0.15, 0.15))
				draw_rect(Rect2(1, -34, 2, 2), Color(1.0, 0.15, 0.15))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
				draw_arc(Vector2.ZERO, 18.0 + sin(_t * 4.0) * 2.0, 0, TAU, 24, Color(0.9, 0.1, 0.12, 0.8), 2.0)
				draw_set_transform(Vector2.ZERO)
		"stairs":
			for i in 5:
				var w := 34.0 - i * 4.0
				draw_rect(Rect2(-w * 0.5, -14.0 + i * 6.0, w, 6.0), Color(0.5, 0.48, 0.44).darkened(i * 0.17))
			draw_rect(Rect2(-18, -15, 36, 31), Color(0.07, 0.06, 0.08), false, 1.5)
			var bob2 := sin(_t * 4.0) * 2.0
			draw_colored_polygon(PackedVector2Array([Vector2(-5, -26 + bob2), Vector2(5, -26 + bob2), Vector2(0, -19 + bob2)]), Color(1.0, 0.9, 0.5))
		"exit":
			draw_set_transform(Vector2(0, -4), 0.0, Vector2(1.0, 0.55))
			draw_circle(Vector2.ZERO, 26.0, Color(0.25, 0.16, 0.02, 0.8))
			for ring in 3:
				var r := 24.0 - ring * 7.0
				var pts := PackedVector2Array()
				for i in 25:
					pts.append(Vector2.from_angle(-_t * (2.0 + ring) + i * TAU / 32.0) * r)
				draw_polyline(pts, Color(1.0, 0.8 + ring * 0.07, 0.3 + ring * 0.2), 3.0 - ring * 0.6)
			draw_circle(Vector2.ZERO, 4.0 + sin(_t * 5.0), Color(1.0, 0.97, 0.8))
			draw_set_transform(Vector2.ZERO)
			for i in 6:
				var k3 := fmod(_t * 0.6 + i * 0.17, 1.0)
				draw_rect(Rect2(sin(i * 2.4 + _t) * 18.0, -6.0 - k3 * 34.0, 2, 2), Color(1.0, 0.9, 0.5, 1.0 - k3))
		"sign":
			_box(Rect2(-2, -18, 4, 18), Color(0.4, 0.28, 0.16))
			_box(Rect2(-12, -32, 24, 15), Color(0.55, 0.4, 0.22))
			draw_colored_polygon(PackedVector2Array([Vector2(0, -30), Vector2(7, -20), Vector2(-7, -20)]), color)
			draw_rect(Rect2(-1, -27, 2, 4), Color(0.07, 0.06, 0.08))
			draw_rect(Rect2(-1, -22, 2, 1), Color(0.07, 0.06, 0.08))
