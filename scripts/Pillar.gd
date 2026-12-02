class_name Pillar
extends Node2D
## 기둥 엄폐 투기장의 엄폐물 하나. 원점은 바닥 중심이고 위로 솟게 그려, 발밑 기준 Y-정렬로 플레이어가 뒤로 돌아가면 가려진다.
## 충돌과 투사체 차단은 DungeonRun이 geo["blocked"] / geo["cover"]로 처리한다(여기는 그림만).

const CRYSTALS := [preload("res://assets/tiles/biome_prop_r1_c8.png"), preload("res://assets/tiles/biome_prop_r1_c9.png")]
const STONE := [Color(0.5, 0.56, 0.52), Color(0.5, 0.36, 0.31), Color(0.42, 0.36, 0.56)]

var type := "column"      # column | chunk | crystal
var act := 1
var tex: Texture2D        # chunk: 벽 타일
var region := Rect2()
var variant := 0


func _draw() -> void:
	var base: Color = STONE[act - 1]
	var lit := base.lightened(0.28)
	var dark := base.darkened(0.45)
	var line := Color(0.05, 0.04, 0.06)
	match type:
		"chunk":
			# 부서진 벽 조각: 벽 타일 윗부분을 세운다
			_shadow(Vector2(4, 8), Vector2(36, 9))
			draw_rect(Rect2(-31, -39, 62, 50), line)
			draw_texture_rect_region(tex, Rect2(-30, -38, 60, 48), Rect2(region.position, Vector2(region.size.x, region.size.y * 0.62)))
			draw_rect(Rect2(-30, -38, 60, 3), Color(1, 1, 1, 0.22))
			draw_rect(Rect2(-30, 2, 60, 8), Color(0, 0, 0, 0.4))
		"crystal":
			_shadow(Vector2(3, 5), Vector2(18, 7))
			draw_circle(Vector2(0, -24), 26.0, Color(0.6, 0.3, 1.0, 0.1))
			draw_texture_rect(CRYSTALS[variant % 2], Rect2(-32, -56, 64, 64), false)
		_:
			var tall := 44.0 if variant % 3 != 0 else 28.0      # 셋 중 하나는 부러진 기둥
			_shadow(Vector2(5, 4), Vector2(20, 8))
			draw_rect(Rect2(-15, -7, 30, 15), line)
			draw_rect(Rect2(-14, -6, 28, 13), dark)
			draw_rect(Rect2(-14, -6, 28, 3), base)
			draw_rect(Rect2(-11, -tall - 1, 22, tall - 4), line)
			draw_rect(Rect2(-10, -tall, 20, tall - 6), base)
			draw_rect(Rect2(-10, -tall, 5, tall - 6), lit)
			draw_rect(Rect2(4, -tall, 6, tall - 6), dark)
			if act == 2:
				draw_rect(Rect2(-10, -tall * 0.5, 20, 3), Color(1.0, 0.55, 0.15))
			if tall > 30.0:
				draw_rect(Rect2(-15, -tall - 9, 30, 10), line)
				draw_rect(Rect2(-14, -tall - 8, 28, 8), lit)
				draw_rect(Rect2(-14, -tall - 2, 28, 2), base)
			else:
				draw_colored_polygon(PackedVector2Array([Vector2(-10, -tall), Vector2(-4, -tall - 7), Vector2(2, -tall - 2), Vector2(10, -tall - 5), Vector2(10, -tall)]), base)


func _shadow(at: Vector2, radius: Vector2) -> void:
	var pts := PackedVector2Array()
	for i in 14:
		pts.append(at + Vector2(cos(TAU * i / 14.0) * radius.x, sin(TAU * i / 14.0) * radius.y))
	draw_colored_polygon(pts, Color(0, 0, 0, 0.42))
