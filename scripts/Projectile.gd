class_name Projectile
extends Node2D
## 화살·단검·마법탄. 적에게 닿으면 on_hit(enemy)을 부르고, 사거리를 다 가면 사라진다.

var velocity := Vector2.ZERO
var max_range := 300.0
var radius := 5.0
var pierce := 0               # 추가로 꿰뚫는 적 수
var homing := 0.0             # 초당 꺾을 수 있는 각도(라디안). 0이면 직선
var color := Color.WHITE
var texture: Texture2D = null # 없으면 빛나는 구체로 그린다
var on_hit: Callable
var on_end: Callable          # 끝날 때 한 번(폭발 등)

var _travelled := 0.0
var _seen: Dictionary = {}
var _spr: Sprite2D
var _t := 0.0


func _ready() -> void:
	z_index = 12
	if texture != null:
		_spr = Sprite2D.new()
		_spr.texture = texture
		_spr.scale = Vector2(0.7, 0.7)
		add_child(_spr)
	else:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m


func _nearest_enemy(max_dist: float) -> EnemyBase:
	var best: EnemyBase = null
	var best_d := max_dist
	for e in get_tree().get_nodes_in_group("enemies"):
		if _seen.has(e.get_instance_id()):
			continue
		var to: Vector2 = e.center() - global_position
		# 앞쪽 120도 안에 있는 적만 쫓는다
		if to.length() < best_d and absf(velocity.angle_to(to)) < deg_to_rad(60.0):
			best_d = to.length()
			best = e
	return best


func _physics_process(delta: float) -> void:
	_t += delta
	if homing > 0.0:
		var target := _nearest_enemy(170.0)
		if target != null:
			var want := (target.center() - global_position).angle()
			var cur := velocity.angle()
			velocity = Vector2.from_angle(cur + clampf(angle_difference(cur, want), -homing * delta, homing * delta)) * velocity.length()
	var step := velocity * delta
	global_position += step
	_travelled += step.length()
	if _spr != null:
		_spr.rotation = velocity.angle() + PI / 4.0      # 아이콘 원본은 오른쪽 위(-45도)를 본다
	queue_redraw()

	for e in get_tree().get_nodes_in_group("enemies"):
		if _seen.has(e.get_instance_id()):
			continue
		if e.center().distance_to(global_position) <= e.hit_radius + radius:
			_seen[e.get_instance_id()] = true
			if on_hit.is_valid():
				on_hit.call(e)
			if pierce <= 0:
				_finish()
				return
			pierce -= 1
	if _travelled >= max_range:
		_finish()
		return
	# 기둥 같은 엄폐물에 닿으면 거기서 끝난다
	for b in get_tree().get_nodes_in_group("breakables"):      # 지나가며 소품을 부순다(투사체는 멈추지 않는다)
		if b.center().distance_to(global_position) <= b.radius + radius:
			b.smash()
	var dg := get_tree().get_first_node_in_group("dungeon")
	if dg != null and dg.shot_blocked(global_position):
		_finish()


func _finish() -> void:
	if on_end.is_valid():
		on_end.call(global_position)
	queue_free()


func _draw() -> void:
	var back := -velocity.normalized()
	if texture != null:
		# 화살·단검은 뒤로 옅은 꼬리를 그려 날아가는 방향이 보이게 한다
		draw_line(back * 6.0, back * 22.0, Color(color, 0.45), 2.0)
		draw_line(back * 6.0, back * 14.0, Color(1, 1, 1, 0.6), 1.0)
		return
	for i in 4:
		draw_circle(back * (i * 3.5), radius * (1.0 - i * 0.2), Color(color, 0.5 - i * 0.11))
	draw_circle(Vector2.ZERO, radius * (0.9 + 0.15 * sin(_t * 30.0)), color)
	draw_circle(Vector2.ZERO, radius * 0.5, Color.WHITE)
