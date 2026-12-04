extends Camera2D
## 타격 시 화면 흔들림 + 방향 반동 + 공격 전진 스텝 완충.
##   Game.add_shake(세기): 사방으로 떤다. 전투 중에는 1.5~2.5px로 제한되고 0.12초 안에 사라진다(player_base.camera).
##   Game.add_kick(벡터): 그 방향으로 밀렸다가 부드럽게 돌아온다(기본 공격에는 쓰지 않는다).
##   부모(플레이어)의 cam_lag: 공격 전진 스텝으로 순간 이동한 만큼 카메라를 뒤에 남겨 두었다가 천천히 따라잡게 한다.

var _kick := Vector2.ZERO
var _punch_base := Vector2.ONE      # 펀치를 시작할 때의 줌(0.80/0.90/1.00 무엇이든). 끝나면 정확히 여기로 돌아온다
var _punch_k := 0.0
var _punch_tw: Tween
var punching := false


## 줌 펀치: 지금 줌의 (1+k)배로 갔다가 돌아온다. 줌 설정 자체는 바꾸지 않는다
func punch(k: float, time: float) -> void:
	if not punching:
		_punch_base = zoom
	punching = true
	if _punch_tw != null:
		_punch_tw.kill()
	_punch_tw = create_tween()
	_punch_tw.tween_method(_set_punch, _punch_k, k, maxf(time * 0.4, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_punch_tw.tween_method(_set_punch, k, 0.0, maxf(time * 0.6, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_punch_tw.tween_callback(_end_punch)


func _set_punch(v: float) -> void:
	_punch_k = v
	zoom = _punch_base * (1.0 + v)


func _end_punch() -> void:
	_punch_k = 0.0
	zoom = _punch_base
	punching = false


## 관리자 줌 버튼: 펀치 중이어도 기준 줌을 바꾼다
func set_base_zoom(z: float) -> void:
	_punch_base = Vector2.ONE * z
	zoom = _punch_base * (1.0 + _punch_k)


func _ready() -> void:
	# 시야: 기본 줌 0.90(관리자 패널에서 0.80/1.00로 바꿀 수 있다). 마을 캡처용 --zoom 은 TownPlaza가 나중에 덮어쓴다
	zoom = Vector2.ONE * Game.camera_zoom()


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
