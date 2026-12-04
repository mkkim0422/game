class_name EnemyBase
extends Node2D
## 맞을 수 있는 대상의 공통 동작: 피해, 하얀 플래시, 흔들림, 데미지 팝업, 5대 원소 상태이상.
## is_dummy면 죽지 않고 머리 위에 DPS를 보여 준다(훈련 허수아비).

signal hit_taken(amount: float, crit: bool)
signal died

const POPUP := Color(1.0, 0.86, 0.22)
const CRIT := Color(1.0, 0.45, 0.15)
const SHADER := preload("res://assets/shaders/hit_flash.gdshader")
const STATUS_NAME := {"burn": "화상", "poison": "중독", "chill": "한기", "frozen": "빙결", "shock": "감전", "curse": "저주", "slow": "감속"}
const TINT_ORDER := ["frozen", "burn", "poison", "shock", "curse", "chill", "slow"]

var display_name := "훈련 허수아비"
var is_dummy := true
var max_hp := 100.0
var hp := 100.0
var hit_radius := 13.0
var hit_offset := Vector2(0, -22)
var is_elite := false
var is_boss := false
var cc_immune := false           # 보스: 기절·빙결이 짧게만 걸린다
var stun_t := 0.0

var sprite: Sprite2D
var statuses: Dictionary = {}     # id -> {"t": 남은 시간, "stacks": n, "tick": 다음 틱까지, "attack": 건 사람 공격력, "echo": 저주 누적}

var _mat: ShaderMaterial
var _flash := 0.0
var _base_scale := Vector2.ONE
var _status: Dictionary = {}      # 상태이상 id -> 원소 정의(+ "element")
var _log: Array = []              # [시각, 피해]
var _streak_start := 0.0
var _last_hit := -99.0
var _best_dps := 0.0
var _t := 0.0
var _dps_l: Label
var _status_l: Label
var _popup_side := 1.0


func _ready() -> void:
	add_to_group("enemies")
	for id in Game.combat["elements"]:
		var e: Dictionary = Game.combat["elements"][id].duplicate()
		e["element"] = id
		_status[e["status"]] = e
	hp = max_hp
	_dps_l = Game.label("", 12, Color(1, 0.9, 0.4))
	_dps_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dps_l.size = Vector2(120, 30)
	_dps_l.position = hit_offset + Vector2(-60, -84)
	_dps_l.visible = false
	_dps_l.z_index = 20
	add_child(_dps_l)
	_status_l = Game.label("", 12, Color.WHITE)
	_status_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_l.size = Vector2(160, 14)
	_status_l.position = Vector2(-80, 3)
	_status_l.z_index = 20
	add_child(_status_l)


## tex_foot: 텍스처 안에서 발이 닿는 픽셀. 노드 원점(발)에 그 점이 오도록 놓는다.
func setup(tex: Texture2D, tex_scale: float, tex_foot: Vector2, linear := false) -> void:
	sprite = Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.offset = -tex_foot
	sprite.scale = Vector2.ONE * tex_scale
	if linear:
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_base_scale = sprite.scale
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	sprite.material = _mat
	add_child(sprite)
	move_child(sprite, 0)


func center() -> Vector2:
	return global_position + hit_offset


func hp_ratio() -> float:
	return hp / maxf(max_hp, 1.0)


func has_status(id: String) -> bool:
	return statuses.has(id)


func stun(seconds: float) -> void:
	stun_t = maxf(stun_t, seconds * (0.3 if cc_immune else 1.0))


## 기절·빙결 중에는 움직이지도 공격하지도 못한다
func is_disabled() -> bool:
	return stun_t > 0.0 or statuses.has("frozen")


# ---------------------------------------------------------------- 피해
## info: crit(bool), color(Color), text(String, 숫자 앞에 붙는 말), quiet(bool, 도트 피해처럼 흔들림 없이)
func take_hit(amount: float, info: Dictionary = {}) -> float:
	# 멈춰 둔 던전(귀환 포탈로 마을에 가 있는 동안) 안의 적은 맞지 않는다. 휘두르기·스킬은 '몇 초 뒤 판정' 타이머로 맞히는데
	# 이 타이머는 던전을 멈춰도 돌아가서, 포탈을 타기 직전에 휘두른 공격이 멈춘 뒤에 적을 쓰러뜨려 한 마리가 사라진 것처럼 보였다
	if not can_process():
		return 0.0
	if statuses.has("shock"):
		amount *= 1.0 + float(_status["shock"]["vulnerability"])
	if statuses.has("curse") and not info.get("echo", false):
		statuses["curse"]["echo"] += amount * float(_status["curse"]["echo_ratio"]) * float(statuses["curse"].get("echo_mult", 1.0))
	var crit: bool = info.get("crit", false)
	var quiet: bool = info.get("quiet", false)
	hp -= amount
	if _t - _last_hit > 3.0:
		_log.clear()
		_streak_start = _t
	_last_hit = _t
	_log.append([_t, amount])
	_popup(amount, crit, info)
	if not quiet:
		_flash = 1.0
		if sprite != null:
			var dir: Vector2 = info.get("dir", Vector2.RIGHT)
			sprite.scale = _base_scale * Vector2(1.22, 0.8)
			sprite.rotation = deg_to_rad(9.0) * signf(dir.x if dir.x != 0.0 else 1.0)
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(sprite, "scale", _base_scale, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(sprite, "rotation", 0.0, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	hit_taken.emit(amount, crit)
	if is_dummy:
		hp = max_hp
	elif hp <= 0.0:
		_die()
	return amount


func _popup(amount: float, crit: bool, info: Dictionary) -> void:
	if info.get("nopop", false):      # 번개 역장처럼 초당 수십 번 맞히는 지속 피해는 숫자를 띄우지 않는다(치명타만)
		return
	var color: Color = info.get("color", CRIT if crit else POPUP)
	var text := Game.big(amount)      # 1,250 → 12.5K → 3.45M → 1.20B → 4.50T
	if crit:
		text = "Crit! " + text
	if info.has("text"):
		text = "%s %s" % [info["text"], text]
	# 치명타·각성기 숫자는 1.4~1.7배 크게, 두꺼운 검은 외곽선, 흰색으로 번쩍였다가 황금색으로 물들며 탄성 있게 튀어나온다
	var big: bool = crit or info.get("big", false)
	var size := (20 if crit else 17) if big else 12
	var l := Game.label(text, size, Color.WHITE if big and not info.has("color") else color)
	l.add_theme_font_override("font", Game.BOLD)
	l.add_theme_constant_override("outline_size", 6 if big else 3)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95 if big else 0.75))
	l.size = Vector2(160, 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.pivot_offset = Vector2(80, 12)
	l.z_index = 41 if big else 40
	_popup_side = -_popup_side
	var start := center() + Vector2(-80 + _popup_side * randf_range(4, 14), -34 + randf_range(-4, 4))
	l.position = start
	get_parent().add_child(l)
	var rise := 30.0 if big else 22.0
	var tw := l.create_tween()
	tw.set_parallel(true)
	if big:
		l.scale = Vector2(1.9, 1.9)
		tw.tween_property(l, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		if not info.has("color"):
			tw.tween_property(l, "theme_override_colors/font_color", Color(1.0, 0.82, 0.25) if crit else Color(1.0, 0.92, 0.6), 0.3)
	tw.tween_property(l, "position:y", start.y - rise, 0.7).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:x", start.x + _popup_side * 10.0, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.3).set_delay(0.4)
	tw.chain().tween_callback(l.queue_free)


func say(text: String, color: Color) -> void:
	var l := Game.label(text, 12, color)
	l.add_theme_font_override("font", Game.BOLD)
	l.size = Vector2(120, 16)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = center() + Vector2(-60, -48)
	l.z_index = 41
	get_parent().add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 14, 0.6)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.25).set_delay(0.35)
	tw.tween_callback(l.queue_free)


func _die() -> void:
	died.emit()
	remove_from_group("enemies")
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.3)
	tw.tween_callback(queue_free)


# ---------------------------------------------------------------- 상태이상
func apply_element(element: String, stacks: int, attack: float) -> void:
	if Game.combat["elements"].has(element):
		apply_status(Game.combat["elements"][element]["status"], stacks, attack)


## opts: duration_mult, echo_mult
func apply_status(id: String, stacks: int = 1, attack: float = 0.0, opts: Dictionary = {}) -> void:
	if id == "slow":
		statuses["slow"] = {"t": float(opts.get("duration", 2.0)), "stacks": 1}
		return
	if not _status.has(id):
		return
	var d: Dictionary = _status[id]
	var dur := float(d["duration"]) * float(opts.get("duration_mult", 1.0))
	var fresh := not statuses.has(id)
	var s: Dictionary = statuses.get(id, {"t": 0.0, "stacks": 0, "tick": float(d.get("tick", 1.0)), "attack": attack, "echo": 0.0})
	s["t"] = maxf(float(s["t"]), dur)
	s["attack"] = maxf(float(s["attack"]), attack)
	if opts.has("echo_mult"):
		s["echo_mult"] = opts["echo_mult"]
	match id:
		"burn", "poison":
			s["stacks"] = mini(int(s["stacks"]) + stacks, int(d["max_stacks"]) + int(opts.get("extra_stacks", 0)))
		"chill":
			if statuses.has("frozen"):
				return
			s["stacks"] = int(s["stacks"]) + stacks
			if int(s["stacks"]) >= int(d["freeze_at_stacks"]):
				statuses.erase("chill")
				statuses["frozen"] = {"t": float(d["boss_freeze_duration" if cc_immune else "freeze_duration"]), "stacks": 1}
				say("빙결!", Color(d["color"]))
				Sfx.play("freeze")
				return
		_:
			s["stacks"] = 1
	statuses[id] = s
	if fresh:
		say(d["status_name"], Color(d["color"]))
		Sfx.play("status", 1.0, 0.08)


func _tick_statuses(delta: float) -> void:
	for id in statuses.keys():
		var s: Dictionary = statuses[id]
		s["t"] = float(s["t"]) - delta
		if id == "burn" or id == "poison":
			s["tick"] = float(s["tick"]) - delta
			if float(s["tick"]) <= 0.0:
				s["tick"] = float(_status[id]["tick"])
				var dmg := float(_status[id]["damage_per_tick"]) * int(s["stacks"]) * float(s["attack"])
				take_hit(dmg, {"quiet": true, "color": Color(_status[id]["color"])})
		if float(s["t"]) <= 0.0:
			statuses.erase(id)
			if id == "curse" and float(s["echo"]) > 0.5:
				take_hit(float(s["echo"]), {"echo": true, "color": Color(_status["curse"]["color"]), "text": "저주"})
				CombatFx.spawn(get_parent(), "ring", {"pos": center(), "r0": 6, "r1": 34, "color": Color(_status["curse"]["color"]), "dur": 0.35})
				Sfx.play("boom", 1.4)


func _process(delta: float) -> void:
	_t += delta
	stun_t = maxf(0.0, stun_t - delta)
	_tick_statuses(delta)
	_flash = maxf(0.0, _flash - delta / 0.12)
	if _mat != null:
		_mat.set_shader_parameter("flash", _flash)
		var tint_id := ""
		for id in TINT_ORDER:
			if statuses.has(id):
				tint_id = id
				break
		if tint_id == "":
			_mat.set_shader_parameter("tint_amount", 0.0)
		else:
			var key: String = "chill" if (tint_id == "frozen" or tint_id == "slow") else tint_id
			_mat.set_shader_parameter("tint", Color(_status[key]["color"]))
			_mat.set_shader_parameter("tint_amount", 0.75 if tint_id == "frozen" else 0.4 + 0.12 * sin(_t * 8.0))

	var parts: Array = []
	for id in statuses:
		var n := int(statuses[id]["stacks"])
		parts.append(STATUS_NAME[id] + ("x%d" % n if n > 1 else ""))
	if stun_t > 0.0:
		parts.append("기절")
	_status_l.text = " ".join(parts)

	if is_dummy:
		while not _log.is_empty() and _t - float(_log[0][0]) > 5.0:
			_log.pop_front()
		if _log.is_empty() or _t - _last_hit > 3.0:
			_dps_l.visible = false
		else:
			var total := 0.0
			for h in _log:
				total += float(h[1])
			var dps := total / clampf(_t - maxf(_streak_start, _t - 5.0), 1.0, 5.0)
			if _t - _streak_start >= 2.0:
				_best_dps = maxf(_best_dps, dps)
			_dps_l.visible = true
			_dps_l.text = "DPS %d\n최고 %d" % [int(dps), int(_best_dps)]
