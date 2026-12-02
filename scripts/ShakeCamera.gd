extends Camera2D
## 타격 시 화면 흔들림. Game.add_shake(세기)로 요청하면 여기서 흔들고 서서히 줄인다.

func _process(delta: float) -> void:
	if Game.shake > 0.05:
		offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * Game.shake
		# 히트스톱 중에도 줄어들도록 실제 시간 기준으로 감쇠
		Game.shake = move_toward(Game.shake, 0.0, 28.0 * delta / maxf(Engine.time_scale, 0.05))
	else:
		Game.shake = 0.0
		offset = Vector2.ZERO
