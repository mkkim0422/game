extends Camera2D
## 타격 시 화면 흔들림 + 방향 반동 + 공격 전진 스텝 완충.
##   Game.add_shake(세기): 사방으로 떤다. 전투 중에는 1.5~2.5px로 제한되고 0.12초 안에 사라진다(player_base.camera).
##   Game.add_kick(벡터): 그 방향으로 밀렸다가 부드럽게 돌아온다(기본 공격에는 쓰지 않는다).
##   부모(플레이어)의 cam_lag: 공격 전진 스텝으로 순간 이동한 만큼 카메라를 뒤에 남겨 두었다가 천천히 따라잡게 한다.

var _kick := Vector2.ZERO


func _ready() -> void:
	# 시야 확장: 줌 0.82(더 넓게 본다). 마을 캡처용 --zoom 은 TownPlaza가 나중에 덮어쓴다
	zoom = Vector2.ONE * float(Game.combat["player_base"]["camera"].get("zoom", 1.0))


func _process(delta: float) -> void:
	# 히트스톱 중에도 줄어들도록 실제 시간 기준으로 감쇠
	var rt := delta / maxf(Engine.time_scale, 0.05)
	_kick = _kick.lerp(Game.kick, minf(1.0, rt * 45.0))          # 2~3프레임에 걸쳐 밀린다
	Game.kick = Game.kick.lerp(Vector2.ZERO, minf(1.0, rt * 11.0))  # 그리고 서서히 복귀
	var o := _kick
	var p := get_parent()
	if p != null and p.get("cam_lag") != null:
		o += p.cam_lag
	if Game.shake > 0.05:
		o += Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * Game.shake
		# 처음 세기가 얼마든 decay_time초 안에 0이 된다
		Game.shake = move_toward(Game.shake, 0.0, maxf(Game.shake_from, 0.5) / float(Game.combat["player_base"]["camera"]["decay_time"]) * rt)
	else:
		Game.shake = 0.0
	offset = o
