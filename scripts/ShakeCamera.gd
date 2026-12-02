extends Camera2D
## 타격 시 화면 흔들림 + 방향 반동. Game.add_shake(세기)는 사방으로 떨고, Game.add_kick(벡터)는 그 방향으로 밀렸다가 부드럽게 돌아온다.

var _kick := Vector2.ZERO


func _process(delta: float) -> void:
	# 히트스톱 중에도 줄어들도록 실제 시간 기준으로 감쇠
	var rt := delta / maxf(Engine.time_scale, 0.05)
	_kick = _kick.lerp(Game.kick, minf(1.0, rt * 45.0))          # 2~3프레임에 걸쳐 밀린다
	Game.kick = Game.kick.lerp(Vector2.ZERO, minf(1.0, rt * 11.0))  # 그리고 서서히 복귀
	var o := _kick
	if Game.shake > 0.05:
		o += Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * Game.shake
		Game.shake = move_toward(Game.shake, 0.0, 28.0 * rt)
	else:
		Game.shake = 0.0
	offset = o
