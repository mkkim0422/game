class_name Destructible
extends Node2D
## 부서지는 던전 소품(나무 상자·항아리·해골 더미·작은 에테르 수정). 원점은 바닥 중심.
## 충돌이 없어 길을 막지 않는다. 무기 공격·스킬·투사체·대시가 닿으면 파편을 튀기며 부서지고, 낮은 확률로 동전이나 작은 회복 구슬을 떨군다.

const SKULL := preload("res://assets/tiles/biome_prop_r1_c1.png")
const CRYSTAL := preload("res://assets/tiles/biome_prop_r1_c7.png")
const BITS := {
	"crate": [Color(0.55, 0.36, 0.18), Color(0.4, 0.25, 0.12), Color(0.7, 0.5, 0.28)],
	"jar": [Color(0.72, 0.45, 0.3), Color(0.55, 0.32, 0.22), Color(0.85, 0.62, 0.45)],
	"skulls": [Color(0.86, 0.82, 0.7), Color(0.6, 0.56, 0.46), Color(0.95, 0.93, 0.85)],
	"crystal": [Color(0.7, 0.45, 1.0), Color(0.9, 0.75, 1.0), Color(0.45, 0.25, 0.8)],
}

var kind := "crate"
var radius := 9.0
var dungeon: Node = null
var _dead := false


func _ready() -> void:
	add_to_group("breakables")


func center() -> Vector2:
	return global_position + Vector2(0, -7)


func _draw() -> void:
	var line := Color(0.07, 0.05, 0.05)
	draw_rect(Rect2(-9, -2, 20, 5), Color(0, 0, 0, 0.35))
	match kind:
		"crate":
			draw_rect(Rect2(-9, -17, 18, 18), line)
			draw_rect(Rect2(-8, -16, 16, 16), Color(0.55, 0.36, 0.18))
			draw_rect(Rect2(-8, -16, 16, 3), Color(0.72, 0.5, 0.27))
			draw_rect(Rect2(-8, -3, 16, 3), Color(0.4, 0.25, 0.12))
			draw_rect(Rect2(-8, -9, 16, 1), Color(0.36, 0.22, 0.1))
			draw_rect(Rect2(-3, -13, 1, 10), Color(0.36, 0.22, 0.1))
			draw_rect(Rect2(3, -13, 1, 10), Color(0.36, 0.22, 0.1))
			draw_rect(Rect2(-8, -16, 2, 2), Color(0.8, 0.8, 0.82))
			draw_rect(Rect2(6, -16, 2, 2), Color(0.8, 0.8, 0.82))
		"jar":
			draw_colored_polygon(PackedVector2Array([Vector2(-4, -17), Vector2(4, -17), Vector2(5, -14), Vector2(8, -10), Vector2(8, -4), Vector2(5, 0), Vector2(-5, 0), Vector2(-8, -4), Vector2(-8, -10), Vector2(-5, -14)]), line)
			draw_colored_polygon(PackedVector2Array([Vector2(-3, -16), Vector2(3, -16), Vector2(4, -13), Vector2(7, -10), Vector2(7, -4), Vector2(4, -1), Vector2(-4, -1), Vector2(-7, -4), Vector2(-7, -10), Vector2(-4, -13)]), Color(0.72, 0.45, 0.3))
			draw_rect(Rect2(-4, -17, 8, 2), Color(0.86, 0.6, 0.42))
			draw_rect(Rect2(-6, -9, 12, 2), Color(0.5, 0.28, 0.2))
			draw_rect(Rect2(-5, -12, 2, 6), Color(0.9, 0.68, 0.5))
		"skulls":
			draw_texture_rect(SKULL, Rect2(-14, -23, 28, 28), false)
		"crystal":
			draw_circle(Vector2(0, -10), 11.0, Color(0.6, 0.3, 1.0, 0.12))
			draw_texture_rect(CRYSTAL, Rect2(-13, -25, 26, 26), false)


func smash() -> void:
	if _dead:
		return
	_dead = true
	CombatFx.shards(get_parent(), center(), BITS[kind], 11)
	CombatFx.spawn(get_parent(), "burst", {"pos": center(), "radius": 12.0, "count": 6, "color": BITS[kind][2], "dur": 0.16})
	Sfx.play("freeze" if kind == "crystal" or kind == "jar" else "hit", 1.6 if kind == "jar" else 0.75, 0.05)
	if dungeon != null:
		dungeon.on_break(self)
	queue_free()
