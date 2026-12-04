class_name EnemyBullet
extends Node2D
## 적 투사체. 플레이어 몸에 닿으면 피해를 주고, 방 밖으로 나가면 사라진다.

var velocity := Vector2.ZERO
var damage := 5.0
var radius := 4.0
var color := Color(1.0, 0.45, 0.3)
var bounds := Rect2()         # 이 사각형을 벗어나면 사라진다
var target: Node2D = null     # 플레이어
var source: Node2D = null
var _t := 0.0


func _ready() -> void:
	z_index = 12
	add_to_group("enemy_bullets")


## 근접 무기로 베어 낼 수 있는 탄인가(보스가 쏜 탄은 벨 수 없다)
func sliceable() -> bool:
	return not (is_instance_valid(source) and source.get("is_boss") == true)


## 근접 휘두르기에 베였다: 불꽃을 튀기며 사라진다
func slice() -> void:
	CombatFx.spawn(get_parent(), "burst", {"pos": global_position, "radius": 9.0, "count": 6, "color": Color(1.0, 0.85, 0.45), "dur": 0.16, "spin": randf() * TAU})
	Sfx.play("clang", 1.0, 0.12)
	Game.test("bullet_sliced", "")
	queue_free()


func _physics_process(delta: float) -> void:
	_t += delta
	position += velocity * delta
	if _t > 6.0 or (bounds.size != Vector2.ZERO and not bounds.has_point(global_position)):
		queue_free()
		return
	var dg := get_tree().get_first_node_in_group("dungeon")
	if dg != null and (dg.shot_blocked(global_position) or dg.wall_at(global_position)):      # 기둥 뒤에 숨으면 탄이 기둥에서 터진다. 벽도 뚫지 못한다
		CombatFx.spawn(get_parent(), "burst", {"pos": global_position, "radius": 8.0, "count": 4, "color": color, "dur": 0.12})
		queue_free()
		return
	if target != null and is_instance_valid(target) and target.center().distance_to(global_position) <= radius + (target.hurt_radius() if target.has_method("hurt_radius") else 7.0):
		if target.take_damage(damage, {"from": source if is_instance_valid(source) else null}):
			CombatFx.spawn(get_parent(), "burst", {"pos": global_position, "radius": 10.0, "count": 5, "color": color, "dur": 0.15})
			queue_free()
	queue_redraw()


func _draw() -> void:
	var back := -velocity.normalized()
	for i in 3:
		draw_circle(back * (i * 3.0 + 3.0), radius * (0.8 - i * 0.2), Color(color, 0.4 - i * 0.1))
	draw_circle(Vector2.ZERO, radius + 1.5, Color(0.1, 0.0, 0.0, 0.8))
	draw_circle(Vector2.ZERO, radius, color)
	draw_circle(Vector2.ZERO, radius * 0.45, Color(1, 1, 0.9))
