class_name Torch
extends Node2D
## 벽에 걸린 횃불(3지역은 에테르 화로). 그림은 코드로 그리고, 빛은 DungeonRun이 PointLight2D로 따로 단다.

var color := Color(1.0, 0.6, 0.2)
var _t := 0.0


func _ready() -> void:
	z_index = -5
	_t = randf() * 10.0


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-2, 0, 4, 9), Color(0.16, 0.12, 0.1))
	draw_rect(Rect2(-4, -1, 8, 3), Color(0.32, 0.27, 0.24))
	var f := sin(_t * 11.0) * 0.5 + sin(_t * 17.3) * 0.5        # 불꽃이 일렁이는 정도(-1~1)
	draw_circle(Vector2(0, -4), 9.0 + f, Color(color, 0.16))
	draw_rect(Rect2(-3, -7 - f, 6, 7 + f), color.darkened(0.15))
	draw_rect(Rect2(-2, -10 - f * 1.5, 4, 6), color)
	draw_rect(Rect2(-1, -12 - f * 2.0, 2, 4), color.lightened(0.5))
	draw_rect(Rect2(-1, -5, 2, 3), Color(1, 1, 0.85))
