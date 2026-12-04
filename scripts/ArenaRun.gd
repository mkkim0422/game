extends "res://scripts/DungeonRun.gd"
## 방치형 전투 루프(아레나). 탁 트인 밝은 전장 한가운데로 화면 밖 사방에서 몬스터가 끝없이 몰려온다.
##   - 스테이지 1-1 ~ 3-10 (Game.arena_stage), 한 스테이지는 3단계:
##       1단계 웨이브 → 1차 중간 보스(황금 보급 상자) → 2단계 → 2차 중간 보스(상자) → 3단계 클라이맥스 러시 → WARNING! 최종 보스 → 돌파·다음 스테이지
##       보스 제한시간 없음. 쓰러지면 그 스테이지 1단계부터 다시(판 빌드 초기화). [보스직행] OFF면 게이지가 차도 B 키·게이지를 눌러야 보스가 나온다
##   - 장착한 주무기 하나(대검·활·지팡이)만 쓴다(전투 중 무기 바꾸기 없음). 무기는 [장비 · 성장] 창에서만 바꾼다
##   - 필살 궁극기(Ultimate): 11초마다 자동 또는 R 키·하단 버튼
##   - 판 한정 3지선다(DraftPopup): 경험치 보석으로 판 레벨이 오르거나 보급 상자를 먹으면 전투가 멈추고 카드 3장 → 보조 무기 6·패시브 6·초월 진화
##   - 깜짝 드랍: 초강력 자석·대폭발 폭탄·통구이 고기. 골드·주문서·장비는 0.6초 뒤 자석, 경험치 보석은 줍는 거리 안에서만
##   - 동행 펫 최대 2마리 + 미출격 보유 패시브. 영구 성장(골드 카드·스탯)·장비(6부위 레벨업·합성)·펫·옷장은 [장비 · 성장](GearHub)
## 지형·타일·몬스터·보스·드랍·HUD 기본은 DungeonRun을 그대로 물려받는다(방 하나짜리 "arena" 배치).

var arena_n := 0
var mode := "hunt"            # hunt | boss | victory | revive
var kills_stage := 0          # 보스 게이지(이 스테이지에서 잡은 일반 몬스터)
var need := 30
var boss_left := 0.0
var upbar: UpgradeBar = null   # 예전 하단 성장 카드(이제 [장비 · 성장] 창 안에만 있다)
var phase := 1                # 1·2·3단계
var boss_phase := 0           # 지금 싸우는 보스의 단계(0이면 보스전 아님)
var ult: Ultimate
var hub: GearHub
var draft: DraftPopup
var draft_queue := 0          # 쌓인 레벨업 카드
var chest_queue := 0          # 쌓인 보급 상자 카드
var run_lv := 1               # 판 레벨(경험치 보석)
var run_xp := 0
var mids_won := 0             # 자가 검사용
var restarts := 0
var gems := 0
var field_used: Dictionary = {}   # 깜짝 아이템 사용 횟수
var test_hold := false        # 자가 검사: 웨이브·러시·자동 보스를 잠깐 멈춘다
var _bar_ctrl: Control        # 하단 빌드 아이콘 12칸
var _ult_b: Button
var _ult_fill: ColorRect
var _hub_b: Button
var _card_b: Button
var _phase_l: Label
var _lv_l: Label
var _xp_fill: ColorRect
var _gold_l: Label
var wins := 0                 # 자가 검사용
var fails := 0
var rotations := 0            # 각성기 순환으로 무기를 바꾼 횟수
var rot_log: Array = []       # 순환하며 실제로 쓴 각성기 이름
var _ic: Dictionary = {}
var _wave_t := 0.0
var _mode_t := 0.0
var _gold_mult := 1.0
var _cast_wait := 0.0
var _last_casts := 0
var _target_t := 0.0
var _target: Monster = null
var _stage_l: Label
var _gauge_fill: ColorRect
var _gauge_l: Label
var _boss_b: Button
var _hunt_b: Button
var _autoboss_b: Button
var _side_b: Array = []
var _pending_next := -1
var skills: AutoSkills        # 무한 지속 스킬 3종(회전검·번개 역장·정령 드론)
var alive_cache: Array = []   # 이번 프레임 살아 있는 적(스킬·자동 AI·밀어내기가 같이 쓴다)
var _buckets: Dictionary = {} # 32px 칸 -> 그 칸의 적(서로 밀어내기용)
var rushes := 0               # 돌발 러시 횟수(자가 검사용)
var rush_last := 0
var recycled := 0             # 멀어져서 다시 화면 밖으로 옮긴 적 수
var max_seen := 0             # 동시에 살아 있던 적 최대 수
var _gauge_ctrl: Control      # 상단 진행 게이지(0~100%, 33%·66%·100% 보스 마커, 고양이 발바닥)
var _barrier: Control         # 최종 보스전: 화면 가장자리 은은한 결계 테두리
var _rush_t := 0.0
var rot_visual := 0               # 자동 순환으로 무기를 바꾼 순간 손의 무기 그림도 바뀐 횟수
var spawn_quads: Dictionary = {}   # 웨이브가 나온 방향(4분면) — 360도 확인용
var spawn_min := INF               # 가장 가까이 나온 거리
var _recycle_t := 0.5
var _save_t := 20.0
var _xp_bank := 0.0
var _xp_t := 1.5


func _stage_code() -> String:
	return Game.arena_code(int(st.get("arena", 0)))


func _ready() -> void:
	super._ready()
	_ic = Game.idle_cfg()["arena"]
	arena_n = int(st.get("arena", 0))
	get_tree().paused = false      # 안전장치: 앞 장면에서 멈춘 채로 넘어왔어도 풀고 시작
	Game.reset_build()             # 판 한정 빌드는 스테이지마다 새로
	need = phase_need(1)
	_gold_mult = pow(float(_ic["gold_growth"]), arena_n)
	FieldDrop.auto_magnet = float(_ic["magnet_delay"])
	if Game.dev.has("autoboss"):      # 밸런스 측정용
		Game.auto_boss = true
	player.auto_battle = Game.auto_hunt
	player.global_position = rooms[0]["rect"].get_center()
	for pt in pets:
		pt.snap()
	_arena_hud()
	_wave_t = 0.4
	_rush_t = float(_ic["rush"]["first_delay"])
	skills = AutoSkills.new()
	skills.player = player
	skills.arena = self
	player.get_parent().add_child(skills)
	ult = Ultimate.new()
	ult.player = player
	ult.arena = self
	player.get_parent().add_child(ult)
	Game.test("arena_start", "%s %s 게이지 %d 적 체력 ×%.2f 골드 ×%.2f 펫 %d" % [_stage_code(), st["name"], need, float(st["enemy_scale"]["hp"]), _gold_mult, pets.size()])
	if Game.dev.has("sidetest"):      # --sidetest=ranch|lair : 특수 던전에 들어갔다가 끝내고 사냥터로 돌아오는지(한 번). 장면이 바뀌므로 Game이 지켜본다
		var which := String(Game.dev["sidetest"])
		Game.dev.erase("sidetest")
		Game.side_test.call_deferred(which)
	if Game.dev.has("arenatest"):      # 자가 검사는 장면이 바뀌어도 이어진다(1부 → 다음 스테이지에서 2부 → 3-10에서 3부)
		Game.dev.erase("arenatest")
		Game.dev["arenatest_on"] = "1"
		_arena_selftest.call_deferred()
	elif Game.dev.has("arenatest_part"):
		var part := String(Game.dev["arenatest_part"])
		Game.dev.erase("arenatest_part")
		match part:
			"2":
				_arena_selftest_part2.call_deferred()
			"3":
				_arena_selftest_part3.call_deferred()
			_:
				_arena_selftest_part4.call_deferred()


func _exit_tree() -> void:
	Save.save()
	FieldDrop.auto_magnet = -1.0
	FieldDrop.gem_range = 0.0
	if get_tree() != null:
		get_tree().paused = false
	Game.calm_fx = false


# ---------------------------------------------------------------- HUD
## 깔끔한 전투 HUD: 위 가운데 스테이지·3단계 게이지·판 레벨·골드, 그 밑 토글 3개, 오른쪽 위 특수 던전.
## 아래는 슬림하게: 빌드 아이콘 12칸(보조 무기 6 + 패시브 6, 레벨 별) · 궁극기 버튼 · [장비 · 성장]
func _arena_hud() -> void:
	for n in [_title_l, _info_l, _keys_l, _minimap]:
		if n != null:
			n.visible = false
	_slot_row.visible = false      # 예전 무기 1~3·우클릭 줄
	phud.move_stat_button(Vector2(-400, -400))      # 스탯은 [장비 · 성장] 창에서
	phud.log_bottom = 300.0
	var card := Panel.new()
	var cs := Game.panel_style(Game.GOLD_EDGE, Game.CREAM)
	cs.bg_color = Color(Game.CREAM, 0.92)
	cs.set_corner_radius_all(10)
	card.add_theme_stylebox_override("panel", cs)
	card.position = Vector2(196, 4)
	card.size = Vector2(334, 56)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(card)
	_stage_l = _hl(card, "%s  %s" % [_stage_code(), st["name"]], Vector2(8, 2), Vector2(150, 14), Game.TEXT_DARK, true)
	_phase_l = _hl(card, "", Vector2(150, 2), Vector2(178, 14), Color(0.55, 0.4, 0.2), true, 11)
	_phase_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 진행 게이지: 굵은 바 + 보스 마커 3개(33% 1차 중간 · 66% 2차 중간 · 100% 최종 왕관) + 끝에 고양이 발바닥
	_gauge_ctrl = Control.new()
	_gauge_ctrl.position = Vector2(GAUGE_X, 17)
	_gauge_ctrl.size = Vector2(GAUGE_W, 20)
	_gauge_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge_ctrl.draw.connect(_draw_gauge)
	card.add_child(_gauge_ctrl)
	_gauge_l = _hl(card, "", Vector2(GAUGE_X, 19), Vector2(GAUGE_W, 14), Color(0.98, 0.96, 0.9), false, 11)
	_gauge_l.add_theme_color_override("font_outline_color", Color(0.25, 0.16, 0.08))
	_gauge_l.add_theme_constant_override("outline_size", 3)
	_gauge_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lv_l = _hl(card, "", Vector2(8, 37), Vector2(46, 14), Game.TEXT_DARK, true, 11)
	var xb := ColorRect.new()
	xb.color = Color(0.3, 0.3, 0.4, 0.5)
	xb.position = Vector2(54, 41)
	xb.size = Vector2(170, 7)
	xb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(xb)
	_xp_fill = ColorRect.new()
	_xp_fill.color = Color(0.35, 0.8, 0.45)
	_xp_fill.position = Vector2(55, 42)
	_xp_fill.size = Vector2(0, 5)
	_xp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(_xp_fill)
	_gold_l = _hl(card, "", Vector2(228, 37), Vector2(98, 14), Color(0.6, 0.4, 0.05), true, 11)
	_gold_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 게이지를 누르면(보스직행 OFF로 게이지가 찼을 때) 그 단계 보스를 부른다
	_boss_b = _button("", Rect2(196 + GAUGE_X, 21, GAUGE_W, 16), func() -> void: summon_phase_boss(), "plain")
	_boss_b.modulate = Color(1, 1, 1, 0.01)
	_hunt_b = _button("", Rect2(196, 63, 108, 16), toggle_hunt, "plain")
	_card_b = _button("", Rect2(309, 63, 108, 16), toggle_card, "plain")
	_autoboss_b = _button("", Rect2(422, 63, 108, 16), toggle_auto_boss, "plain")
	for b in [_hunt_b, _card_b, _autoboss_b]:
		b.add_theme_font_size_override("font_size", 11)
	# 오른쪽 위: 특수 던전·마을
	_side_b.append(_button("비룡 둥지", Rect2(534, 4, 102, 22), enter_lair, "plain"))
	_side_b.append(_button("황금 목장", Rect2(534, 31, 102, 22), enter_ranch, "plain"))
	_side_b.append(_button("마을로", Rect2(534, 58, 102, 22), go_town, "plain"))
	_boss_box.position = Vector2(0, 66)      # 보스 체력바는 토글 줄 밑으로
	_barrier = Control.new()      # 최종 보스전 결계 테두리(HUD 맨 아래, 클릭은 통과)
	_barrier.size = Vector2(640, 360)
	_barrier.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_barrier.visible = false
	_barrier.draw.connect(_draw_barrier)
	hud.add_child(_barrier)
	hud.move_child(_barrier, 0)
	# 아래: 빌드 아이콘 12칸 · 궁극기 · [장비 · 성장]
	_bar_ctrl = Control.new()
	_bar_ctrl.position = Vector2(6, 318)
	_bar_ctrl.size = Vector2(330, 34)
	_bar_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_ctrl.draw.connect(_draw_build_bar)
	hud.add_child(_bar_ctrl)
	_ult_b = _button("", Rect2(440, 316, 96, 36), func() -> void: ult.fire(), "primary")
	_ult_b.add_theme_font_override("font", Game.BOLD)
	_ult_fill = ColorRect.new()      # 쿨타임: 아래에서 위로 차오르는 어두운 막
	_ult_fill.color = Color(0.1, 0.1, 0.2, 0.55)
	_ult_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ult_b.add_child(_ult_fill)
	_hub_b = _button("장비 · 성장", Rect2(540, 316, 96, 36), open_hub, "plain")
	_hub_b.add_theme_font_override("font", Game.BOLD)
	_refresh_buttons()


func _hl(parent: Control, text: String, pos: Vector2, size: Vector2, col: Color, bold: bool, fs := 12) -> Label:
	var l := Game.label(text, fs, col)
	l.set_meta("ui_keep", true)
	if bold:
		l.add_theme_font_override("font", Game.BOLD)
	l.position = pos
	l.size = size
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## 빌드 아이콘: 보조 무기 6칸(금테) · 패시브 6칸(파란 테). 칸마다 색 보석 + 이름 첫 글자, 밑에 레벨 별(진화하면 붉은 왕관 테)
func _draw_build_bar() -> void:
	var weapons: Array = Game.build.keys().filter(func(id) -> bool: return Game.is_draft_weapon(String(id)))
	var passives: Array = Game.build.keys().filter(func(id) -> bool: return not Game.is_draft_weapon(String(id)))
	var font := Game.BOLD
	for row in 2:
		var list: Array = weapons if row == 0 else passives
		for i in 6:
			var r := Rect2(Vector2(i * 27 + row * 168, 0), Vector2(24, 24))
			_bar_ctrl.draw_rect(r, Color(1.0, 0.97, 0.88, 0.85))
			var edge := Color(0.85, 0.65, 0.2) if row == 0 else Color(0.35, 0.55, 0.85)
			if i < list.size():
				var id := String(list[i])
				if Game.evo.has(id):
					edge = Color(0.9, 0.2, 0.2)
				var col := _build_color(id)
				_bar_ctrl.draw_rect(r.grow(-4), col)
				_bar_ctrl.draw_string(font, r.position + Vector2(5, 17), Game.build_name(id).substr(0, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
				var lv := int(Game.build[id])
				for k in lv:
					_bar_ctrl.draw_rect(Rect2(r.position + Vector2(2 + k * 4.4, 26), Vector2(3, 3)), Color(1.0, 0.8, 0.2) if not Game.evo.has(id) else Color(1.0, 0.3, 0.25))
			_bar_ctrl.draw_rect(r, edge, false, 1.5)


func _build_color(id: String) -> Color:
	return {"blade": Color(0.85, 0.7, 0.25), "field": Color(0.3, 0.55, 0.95), "drone": Color(0.62, 0.38, 0.92), "molotov": Color(0.9, 0.4, 0.15),
		"boomerang": Color(0.3, 0.7, 0.4), "main": Color(0.85, 0.25, 0.3), "magnet": Color(0.8, 0.25, 0.25), "explosive": Color(0.5, 0.45, 0.4),
		"cube": Color(0.35, 0.75, 0.85), "shoes": Color(0.55, 0.8, 0.95), "gloves": Color(0.75, 0.5, 0.3), "armor": Color(0.4, 0.65, 0.4)}.get(id, Color.GRAY)


func _button(text: String, r: Rect2, f: Callable, kind: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.position = r.position
	b.size = r.size
	b.add_theme_font_size_override("font_size", 12)
	b.set_meta("ui_keep", true)
	var light := kind == "primary"
	for k in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(k, Color(0.95, 0.93, 0.84) if light else Game.TEXT_DARK)
	if light:
		b.add_theme_color_override("font_outline_color", Game.ROYAL_D)
		b.add_theme_constant_override("outline_size", 3)
	for st_name in ["normal", "hover", "pressed", "disabled"]:
		var sb := Game.button_style(kind, st_name)
		sb.content_margin_top = 0
		sb.content_margin_bottom = 1
		b.add_theme_stylebox_override(st_name, sb)
	b.pressed.connect(f)
	hud.add_child(b)
	return b


func _refresh_buttons() -> void:
	_hunt_b.text = "자동전투 %s" % ("ON" if Game.auto_hunt else "OFF")
	_card_b.text = "카드자동 %s" % ("ON" if Game.auto_card else "OFF")
	_autoboss_b.text = "보스직행 %s" % ("ON" if Game.auto_boss else "OFF")
	for pair in [[_hunt_b, Game.auto_hunt], [_card_b, Game.auto_card], [_autoboss_b, Game.auto_boss]]:
		for st_name in ["normal", "hover", "pressed"]:
			var sb := Game.button_style("on" if pair[1] else "plain", st_name)
			sb.content_margin_top = 0
			sb.content_margin_bottom = 1
			pair[0].add_theme_stylebox_override(st_name, sb)


func toggle_hunt() -> void:
	Game.auto_hunt = not Game.auto_hunt
	player.auto_battle = Game.auto_hunt
	player.auto_move = Vector2.ZERO
	Sfx.play("ui")
	Game.test("auto_hunt", "ON" if Game.auto_hunt else "OFF")
	_refresh_buttons()


func toggle_auto_boss() -> void:
	Game.auto_boss = not Game.auto_boss
	Sfx.play("ui")
	Game.test("auto_boss", "ON" if Game.auto_boss else "OFF")
	_refresh_buttons()


func toggle_card() -> void:
	Game.auto_card = not Game.auto_card
	Sfx.play("ui")
	_refresh_buttons()


## 단계마다 보스까지 잡아야 할 수: [기본, 스테이지당 증가]
const GAUGE_X := 8.0
const GAUGE_W := 318.0


func phase_need(ph: int) -> int:
	var k: Array = Game.idle_cfg()["phases"]["kills"][clampi(ph, 1, 3) - 1]
	return int(k[0]) + int(k[1]) * arena_n


## 스테이지 진행도 0~1. 단계마다 1/3씩: 1단계 처치가 차면 33%(1차 중간 보스), 2단계가 차면 66%(2차), 3단계가 차면 100%(최종 보스)
func progress() -> float:
	if mode == "victory":
		return 1.0
	if mode == "boss":
		return float(boss_phase) / 3.0
	return clampf((float(phase - 1) + clampf(float(kills_stage) / maxf(1.0, float(need)), 0.0, 1.0)) / 3.0, 0.0, 1.0)


## 마커 i(1·2·3)를 지났는가: 그 보스를 이미 잡았다
func marker_passed(i: int) -> bool:
	if i < 3:
		return mids_won >= i or phase > i
	return mode == "victory"


func _draw_gauge() -> void:
	var c := _gauge_ctrl
	var h := 14.0
	var y0 := 3.0
	var k := progress()
	c.draw_rect(Rect2(0, y0, GAUGE_W, h), Color(0.3, 0.22, 0.16, 0.9))
	var fw := (GAUGE_W - 2.0) * k
	if fw > 0.0:
		var col := Color(0.95, 0.62, 0.18) if mode != "boss" else Color(0.92, 0.3, 0.26)
		c.draw_rect(Rect2(1, y0 + 1, fw, h - 2), col)
		c.draw_rect(Rect2(1, y0 + 1, fw, 4), col.lightened(0.35))      # 위쪽 하이라이트
	for i in [1, 2]:      # 구간 눈금
		c.draw_line(Vector2(GAUGE_W * i / 3.0, y0), Vector2(GAUGE_W * i / 3.0, y0 + h), Color(0.2, 0.14, 0.1, 0.8), 1.0)
	c.draw_rect(Rect2(0, y0, GAUGE_W, h), Color(0.22, 0.15, 0.1), false, 1.5)
	# 고양이 발바닥: 지금 진행 끝
	var px := clampf(fw, 6.0, GAUGE_W - 6.0)
	_draw_paw(c, Vector2(px, y0 + h * 0.5 + 0.5))
	# 보스 마커
	for i in [1, 2, 3]:
		var at := Vector2(GAUGE_W * i / 3.0 - (8.0 if i == 3 else 0.0), y0 + h * 0.5)
		var r := 9.0 if i == 3 else 8.0
		if marker_passed(i):
			c.draw_circle(at, r, Color(0.3, 0.72, 0.36))
			c.draw_arc(at, r, 0, TAU, 20, Color(0.12, 0.3, 0.14), 1.5)
			c.draw_polyline(PackedVector2Array([at + Vector2(-4, 0), at + Vector2(-1, 3), at + Vector2(4, -3)]), Color.WHITE, 2.0)
			continue
		var live: bool = mode == "boss" and boss_phase == i
		var pulse := 0.5 + 0.5 * sin(_t * 8.0)
		if i == 3:      # 최종 보스: 금 왕관
			c.draw_circle(at, r, Color(0.45, 0.12, 0.12).lerp(Color(0.8, 0.2, 0.2), pulse if live else 0.0))
			c.draw_arc(at, r, 0, TAU, 20, Color(0.25, 0.08, 0.05), 1.5)
			var cr := PackedVector2Array([at + Vector2(-6, 4), at + Vector2(-6, -3), at + Vector2(-3, 0), at + Vector2(0, -5), at + Vector2(3, 0), at + Vector2(6, -3), at + Vector2(6, 4)])
			c.draw_colored_polygon(cr, Color(1.0, 0.82, 0.25))
			c.draw_polyline(cr + PackedVector2Array([cr[0]]), Color(0.45, 0.28, 0.05), 1.0)
		else:      # 중간 보스: 뿔 달린 해골 얼굴
			c.draw_circle(at, r, Color(0.32, 0.26, 0.4).lerp(Color(0.85, 0.35, 0.3), pulse if live else 0.0))
			c.draw_arc(at, r, 0, TAU, 20, Color(0.12, 0.08, 0.16), 1.5)
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(-5, -3), at + Vector2(-7, -8), at + Vector2(-2, -5)]), Color(0.95, 0.9, 0.8))
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(5, -3), at + Vector2(7, -8), at + Vector2(2, -5)]), Color(0.95, 0.9, 0.8))
			c.draw_circle(at + Vector2(0, 0.5), 4.5, Color(0.95, 0.92, 0.85))
			c.draw_circle(at + Vector2(-1.8, 0), 1.2, Color(0.15, 0.08, 0.1))
			c.draw_circle(at + Vector2(1.8, 0), 1.2, Color(0.15, 0.08, 0.1))


func _draw_paw(c: Control, at: Vector2) -> void:
	var ink := Color(0.3, 0.18, 0.12)
	var pad := Color(1.0, 0.72, 0.78)
	c.draw_circle(at + Vector2(0, 1.5), 4.2, ink)
	c.draw_circle(at + Vector2(0, 1.5), 3.2, pad)
	for o in [Vector2(-4.2, -2.6), Vector2(-1.4, -4.6), Vector2(1.4, -4.6), Vector2(4.2, -2.6)]:
		c.draw_circle(at + o, 1.9, ink)
		c.draw_circle(at + o, 1.2, pad)


## 최종 보스전 결계: 화면 가장자리에 붉은 금빛이 은은하게 숨 쉰다(가운데는 비워 두어 전투를 가리지 않는다)
func _draw_barrier() -> void:
	var b := _barrier
	var pulse := 0.75 + 0.25 * sin(_t * 2.6)
	for i in 6:
		var w := 2.0 + i * 3.0
		var a := (0.16 - i * 0.024) * pulse
		var col := Color(1.25, 0.5, 0.32, a)
		b.draw_rect(Rect2(w * 0.5, w * 0.5, 640 - w, 360 - w), col, false, 3.0)
	for cx in [Vector2(0, 0), Vector2(640, 0), Vector2(0, 360), Vector2(640, 360)]:      # 네 모서리 룬 빛
		b.draw_circle(cx, 18.0, Color(1.4, 0.8, 0.35, 0.12 * pulse))


func run_need(lv := -1) -> int:
	var c: Array = Game.draft_cfg()["xp_curve"]
	var l := run_lv if lv < 0 else lv
	return int(round((float(c[0]) + float(c[1]) * (l - 1)) * pow(float(c[2]), l - 1)))


## 경험치 보석: 판 레벨이 오르면 3지선다 카드가 쌓인다
func add_run_xp(n: int) -> int:
	run_xp += n
	var ups := 0
	while run_xp >= run_need():
		run_xp -= run_need()
		run_lv += 1
		ups += 1
	if ups > 0:
		draft_queue += ups
		Sfx.play("bless", 1.4)
		player._say("판 레벨 %d!" % run_lv, Color(0.6, 1.0, 0.6))
		Game.test("run_level", "Lv.%d" % run_lv)
	return ups


func _update_arena_hud() -> void:
	var full := kills_stage >= need
	var pct := progress() * 100.0
	_phase_l.text = "%d%%  ·  %d단계" % [int(floor(pct)), phase]
	if mode == "boss":
		_gauge_l.text = "%s 보스 등장!" % ("최종" if boss_phase == 3 else "%d차 중간" % boss_phase)
	elif mode == "victory":
		_gauge_l.text = "%s 돌파!" % _stage_code()
	elif full and not Game.auto_boss:
		_gauge_l.text = "게이지를 누르거나 B — 보스 소환"
	else:
		_gauge_l.text = ""
	_gauge_ctrl.queue_redraw()
	_barrier.visible = mode == "boss" and boss_phase == 3
	if _barrier.visible:
		_barrier.queue_redraw()
	_boss_b.visible = mode == "hunt" and full and not Game.auto_boss
	_lv_l.text = "Lv.%d" % run_lv
	_xp_fill.size.x = 168.0 * clampf(float(run_xp) / run_need(), 0.0, 1.0)
	_gold_l.text = "%s G" % Game.big(Game.gold)
	var left := ult.cd / maxf(0.01, Game.ult_cooldown())
	_ult_b.text = ("%s\n%.0f초" % [ult.cls_name(), ult.cd]) if ult.cd > 0.0 else ("%s\nR" % ult.cls_name())
	_ult_b.add_theme_font_size_override("font_size", 11)
	_ult_fill.position = Vector2(0, 36.0 * (1.0 - left))
	_ult_fill.size = Vector2(96, 36.0 * left)
	_ult_b.modulate = Color.WHITE if ult.cd > 0.0 else Color(1, 1, 1).lerp(Color(1.0, 0.9, 0.6), 0.5 + 0.5 * sin(_t * 6.0))
	_bar_ctrl.queue_redraw()


# ---------------------------------------------------------------- 매 프레임
func _process(delta: float) -> void:
	_cache_alive()
	super._process(delta)
	if _buff_l != null:
		_buff_l.position = Vector2(8, 60)      # 신단·물약 남은 시간: 프로필 카드 바로 밑
	_update_arena_hud()
	_mode_t -= delta
	FieldDrop.gem_range = float(Game.draft_cfg()["gem_range"]) * (1.0 + Game.run_mod("magnet"))
	match mode:
		"hunt":
			if not test_hold:
				_waves(delta)
				_rush_t -= delta
				if _rush_t <= 0.0:
					rush()
				if Game.auto_boss and kills_stage >= need:
					summon_phase_boss()
		"boss":      # 보스가 나와도 웨이브·러시는 계속 몰려온다(보스와 몹 떼를 같이 쓸어버리는 난전)
			if not test_hold:
				_waves(delta)
				_rush_t -= delta
				if _rush_t <= 0.0:
					rush()
		"revive":      # 쓰러짐: 잠깐 뒤 그 스테이지 1단계부터 다시(판 빌드 초기화)
			if _mode_t <= 0.0:
				restarts += 1
				Game.test("arena_restart", _stage_code())
				_collect_all()
				Game.start_arena(arena_n)
				_mode_t = 99.0
		"victory":
			if _mode_t <= 0.0 and _pending_next >= 0:
				var nxt := _pending_next
				_pending_next = -1
				_collect_all()
				Game.start_arena(nxt)
	if Game.dev.has("autobuy") and fmod(_t, 1.0) < delta:      # 밸런스 측정용: 1초마다 가장 싼 성장 카드를 산다
		var cheap := ""
		for id in Game.UPG_IDS:
			if not Game.upg_maxed(id) and (cheap == "" or Game.upg_cost(id) < Game.upg_cost(cheap)):
				cheap = id
		while cheap != "" and Game.upg_buy(cheap, 1) > 0:
			for id in Game.UPG_IDS:
				if not Game.upg_maxed(id) and Game.upg_cost(id) < Game.upg_cost(cheap):
					cheap = id
	if Game.dev.has("balancelog") and fmod(_t, 15.0) < delta:
		print("BAL t=%.0f %s 처치 %d 골드 %s Lv.%d 공격 %s 체력 %s 카드 %s" % [_t, _stage_code(), int(Game.run["kills"]), Game.big(Game.gold), Game.level, Game.big(Game.attack()), Game.big(Game.max_hp()), str(Game.upgrades.values())])
	# 3지선다: 쌓인 상자·레벨업 카드를 하나씩(허브가 열려 있으면 기다린다)
	if (draft == null or not is_instance_valid(draft)) and (hub == null or not is_instance_valid(hub)) and (mode == "hunt" or mode == "boss") and not player.dead and not test_hold:
		if chest_queue > 0:
			chest_queue -= 1
			open_draft(true)
		elif draft_queue > 0:
			draft_queue -= 1
			open_draft(false)
	# 궁극기 자동: 자동 전투 ON이고 쓸 만한 적이 화면 가까이 있으면
	if Game.auto_hunt and ult.ready_now() and not player.dead and mode != "victory" and not test_hold:
		var near := _bosses.any(func(b) -> bool: return is_instance_valid(b) and b.hp > 0.0) or alive_cache.any(func(m) -> bool: return m.global_position.distance_to(player.global_position) < 320.0)
		if near:
			ult.fire()
	_xp_t -= delta
	if _xp_t <= 0.0:
		_xp_t = 1.5
		var xp := int(_xp_bank)
		if xp > 0:
			_xp_bank -= xp
			if Game.add_xp(xp) > 0:
				Sfx.play("bless", 1.2)
				player._say("레벨 업! Lv.%d" % Game.level, Color(0.7, 1.0, 0.5))
	_save_t -= delta
	if _save_t <= 0.0:      # 사냥터는 끝이 없어서 20초마다 자동 저장(골드·성장 카드·장비)
		_save_t = 20.0
		Save.save()
	_recycle_t -= delta
	if _recycle_t <= 0.0:
		_recycle_t = 0.5
		_recycle()
	# 도중에 새로 얻은 펫(황금 송아지 등)이나 동행을 바꾸면 바로 반영
	var want: Array = Game.pet_team_list()
	if fmod(_t, 1.0) < delta and pets.map(func(q) -> String: return q.fixed) != want:
		for pt in pets:
			pt.queue_free()
		pets = Pet.squad(player, player.get_parent(), self)
		pet = pets[0] if not pets.is_empty() else null


## 살아 있는 일반 몬스터가 상한보다 적으면 플레이어 둘레 화면 밖(420~500px, 360도)에서 한 무리씩 몰려온다
func _waves(delta: float) -> void:
	_wave_t -= delta
	if _wave_t > 0.0:
		return
	_wave_t = float(_ic["wave_tick"])
	var cap := mini(int(_ic["max_alive"]), int(_ic["alive_cap"][0]) + int(float(_ic["alive_cap"][1]) * arena_n))
	var alive := _alive().size()
	if alive >= cap:
		return
	var pool: Array = st.get("enemy_pool", st.get("enemies", []))
	var rect: Rect2 = rooms[0]["rect"]
	var dist: Array = _ic["spawn_dist"]
	var hub := _spawn_spot(rect, dist)
	var swarm := randf() < float(_ic["swarm_chance"])
	var n := mini(cap - alive, int(_ic["batch"]) + (2 if swarm else 0))
	for i in n:
		var at := hub + Vector2(randf_range(-28, 28), randf_range(-22, 22))
		if is_blocked(rect, at, 14.0):
			at = hub
		var id: String = pool[randi() % pool.size()]
		var m: Monster = spawn_swarm(id, at, rooms[0]) if swarm else spawn(id, at, rooms[0], randf() < float(_ic["elite_chance"]))
		m.awake = true
		var pm := float(Game.idle_cfg()["phases"]["phase_enemy_mult"][phase - 1])      # 단계가 오를수록 질기다
		m.max_hp *= pm
		m.hp = m.max_hp
		var off := at - player.global_position
		spawn_min = minf(spawn_min, off.length())
		spawn_quads[int(floor((off.angle() + PI) / (PI / 2.0))) % 4] = true
	Game.test("wave_spawn", "%d마리%s (살아 있는 적 %d/%d)" % [n, " 무리" if swarm else "", alive + n, cap])


func _spawn_spot(rect: Rect2, dist: Array) -> Vector2:
	var p := player.global_position
	for attempt in 30:
		var q := p + Vector2.from_angle(randf() * TAU) * randf_range(float(dist[0]), float(dist[1]))
		if rect.grow(-40.0).has_point(q) and not is_blocked(rect, q, 14.0):
			return q
	return Vector2(randf_range(rect.position.x + 60, rect.end.x - 60), randf_range(rect.position.y + 60, rect.end.y - 60))


## 이번 프레임 살아 있는 적 목록과 32px 칸 묶음(몬스터끼리 밀어내기는 근처 9칸만 본다 → 90마리에서도 가볍다)
func _cache_alive() -> void:
	alive_cache = _alive()
	max_seen = maxi(max_seen, alive_cache.size())
	_buckets.clear()
	for m in alive_cache:
		var k := Vector2i((m.global_position / 32.0).floor())
		if not _buckets.has(k):
			_buckets[k] = []
		_buckets[k].append(m)


func near_enemies(p: Vector2) -> Array:
	var out: Array = []
	var k := Vector2i((p / 32.0).floor())
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var b = _buckets.get(k + Vector2i(dx, dy))
			if b != null:
				out.append_array(b)
	return out


## 사냥터는 장애물 없는 들판이라 길찾기 없이 곧장 쫓는다(90마리 × 길찾기를 아낀다)
func route(_from: Vector2, to: Vector2, _plain := false) -> Vector2:
	return to


func sees(_a: Vector2, _b: Vector2) -> bool:
	return true


## 돌발 러시: 체력 낮고 빠른 돌진 무리(25~35마리)가 화면 밖 사방에서 동시에 몰려온다. 상한 90을 넘지 않는다
func rush() -> int:
	var rc: Dictionary = _ic["rush"]
	_rush_t = float(rc["interval"])
	if mode != "hunt":
		return 0
	var room: Dictionary = rooms[0]
	var rect: Rect2 = room["rect"]
	var n := mini(randi_range(int(rc["count"][0]), int(rc["count"][1])), int(_ic["max_alive"]) - _alive().size())
	if n <= 0:
		return 0
	var pool: Array = st.get("enemy_pool", st.get("enemies", []))
	var dist: Array = _ic["spawn_dist"]
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * i / n + randf_range(-0.08, 0.08)
		var at := player.global_position + Vector2.from_angle(a) * randf_range(float(dist[0]), float(dist[1]))
		at = at.clamp(rect.position + Vector2(30, 30), rect.end - Vector2(30, 30))
		var m := spawn_swarm(String(pool[randi() % pool.size()]), at, room)
		m.max_hp *= float(rc["hp_mult"])
		m.hp = m.max_hp
		m.speed *= float(rc["speed_mult"])
		m.awake = true
		m.set_meta("rush", true)
	rushes += 1
	rush_last = n
	_say_banner("몹 러시!", Color(1.0, 0.55, 0.3), 1.0)
	Sfx.play("door", 1.2)
	Game.test("arena_rush", "%d마리 (살아 있는 적 %d)" % [n, _alive().size()])
	return n


## 주인공과 너무 멀어진 적(보스 제외)은 버리지 않고 화면 밖 가까운 자리로 다시 옮긴다(계속 몰려오게, 수는 그대로)
func _recycle() -> void:
	var lim := float(_ic["recycle_dist"])
	var rect: Rect2 = rooms[0]["rect"]
	for m in alive_cache:
		if is_instance_valid(m) and not m.is_boss and not m.has_meta("test_probe") and m.global_position.distance_to(player.global_position) > lim:
			m.global_position = _spawn_spot(rect, _ic["spawn_dist"])
			recycled += 1


# ---------------------------------------------------------------- 처치·전리품
func _on_kill(m: Monster) -> void:
	if Game.run.is_empty():
		return
	Game.run["kills"] = int(Game.run["kills"]) + 1
	_last_kill = m.global_position
	Game.test("enemy_killed", m.display_name)
	if m.is_boss:
		if mode == "boss" and _bosses.all(func(b) -> bool: return not is_instance_valid(b) or b.hp <= 0.0):
			if boss_phase >= 3:
				_boss_win(m.global_position)
			else:
				_mid_boss_win(m.global_position)
		return
	if mode == "victory":
		return
	_drop_kill(m)
	# 경험치 보석(판 레벨) · 장비 도면 · 깜짝 아이템
	_drop(m.global_position, {"kind": "gem", "amount": 5 if m.is_elite else (1 if m.has_meta("swarm") or m.has_meta("rush") else 2)})
	var g6: Dictionary = Game.gear6()["blueprint_drop"]
	if randf() < float(g6["kill_chance"]):
		_drop(m.global_position, {"kind": "material", "id": "blueprint", "amount": 1})
	var fi: Dictionary = Game.idle_cfg()["field_items"]
	for kind in ["magnet", "bomb", "meat"]:
		if randf() < float(fi[kind]["chance"]):
			_drop(m.global_position, {"kind": kind, "label": String(fi[kind]["name"])})
			break
	if m.is_add:
		return
	Game.bounty_kill(String(m.get_meta("mid", "")))
	# 경험치는 1.5초씩 모아 한 번에 넣는다(한 마리마다 "경험치 +1" 로그가 쏟아지지 않게)
	_xp_bank += float(st.get("xp_reward", {}).get("per_kill", 1)) * float(_ic["xp_per_kill_mult"]) * (1.0 + Game.gear("xp_gain")) * (0.4 if m.has_meta("swarm") else 1.0)
	if mode == "hunt":
		kills_stage = mini(need, kills_stage + 1)


## 골드·재료는 주우면 바로 지갑으로(정산 없음). 골드는 스테이지가 오를수록 지수로 불어난다
func _collect(d: FieldDrop) -> void:
	match d.kind:
		"gem":
			gems += d.amount
			add_run_xp(d.amount * int(Game.draft_cfg()["gem_xp"]))
		"supply":
			chest_queue += 1
			Sfx.play("bell", 1.3)
			Game.test("supply_chest", "")
		"magnet", "bomb", "meat":
			use_field_item(d.kind)
		"gold":
			var g := int(round(float(d.amount) * float(_ic["gold_per_coin"]) * _gold_mult * (1.0 + Game.pet_bonus("drop_rate")) * (1.0 + Game.pet_collection("gold")) * (1.0 + Game.gear("gold_gain"))))
			g = maxi(1, g)
			Game.gold += g
			_gold_burst += g
			_gold_burst_t = 0.35
			Sfx.play("coin", 1.2 + randf() * 0.4)
			Game.test("pickup_gold", Game.big(g))
		"material":
			Game.materials[d.id] = int(Game.materials.get(d.id, 0)) + d.amount
			Game.feed.emit("%s +%d" % [Game.material_name(d.id), d.amount], Color(0.75, 0.9, 1.0))
			Sfx.play("coin", 0.9)
			Game.test("pickup_material", d.id)
		_:
			super._collect(d)
			Game.gold += _gold_found      # (이미 가진 외형 → 골드 같은 몫)
			_gold_found = 0
	if _end_lines.size() > 40:
		_end_lines.clear()


## 바닥에 남은 전리품을 전부 줍는다(다음 스테이지로 넘어가기 직전)
func _collect_all() -> void:
	for d in get_tree().get_nodes_in_group("drops"):
		if d is FieldDrop and not d._done and is_ancestor_of(d):
			d._done = true
			_collect(d)
			d.queue_free()


# ---------------------------------------------------------------- 보스 도전
## 그 단계 보스를 부른다(게이지가 찼을 때 자동 또는 B 키·게이지 누르기, 관리자는 force로 아무 때나).
## 1·2단계는 중간 보스, 3단계는 WARNING! 배너와 최종 보스(화면 가장자리 결계 테두리). 잡몹은 지우지 않고 웨이브도 계속 온다. 제한시간은 없다
func summon_phase_boss(force := false, which := -1) -> bool:
	if player.dead or mode == "victory" or mode == "revive" or (mode == "boss" and not force):
		return false
	if not force and kills_stage < need:
		return false
	if mode == "boss":      # 관리자 강제 소환: 지금 보스를 치운다
		for b in _bosses:
			if is_instance_valid(b):
				b.queue_free()
	var ph := phase if which < 1 else which
	mode = "boss"
	boss_phase = ph
	_bosses.clear()
	var keep: Dictionary = st["boss"]
	if ph < 3:
		st["boss"] = st["mid_bosses"][ph - 1]
	_populate_boss(rooms[0])
	st["boss"] = keep
	var rect: Rect2 = rooms[0]["rect"]
	var at := (player.global_position + Vector2(0, -120)).clamp(rect.position + Vector2(80, 80), rect.end - Vector2(80, 80))
	if at.distance_to(player.global_position) < 90.0:
		at = (player.global_position + Vector2(0, 120)).clamp(rect.position + Vector2(80, 80), rect.end - Vector2(80, 80))
	for b in _bosses:
		b.global_position = at
		b.awake = true
	_bar = _bosses
	_boss_t0 = _t
	_boss_l.text = String(_boss["name"])
	_boss_box.visible = true
	if ph >= 3:
		warning(String(_boss["name"]))
		_say_banner("WARNING!  %s" % _boss["name"], Color(1.0, 0.35, 0.3), 1.8)
		Sfx.play("door", 0.7)
		Game.add_shake(5.0)
	else:
		_say_banner("%d단계 중간 보스!  %s" % [ph, _boss["name"]], Color(1.0, 0.65, 0.3), 1.4)
		Sfx.play("door", 1.0)
	_refresh_buttons()
	Game.test("arena_boss_start", "%s %d단계 %s 체력 %s" % [_stage_code(), ph, _boss["name"], Game.big(float(_boss["hp"]))])
	return true


## 예전 이름(관리자·B 키): 지금 단계 보스
func challenge() -> bool:
	return summon_phase_boss()


## 중간 보스 처치: 황금 보급 상자 + 장비 도면 + 골드, 다음 단계로(3단계에 들어서면 클라이맥스 러시)
func _mid_boss_win(at: Vector2) -> void:
	mids_won += 1
	mode = "hunt"
	_boss_box.visible = false
	_bar = []
	_bosses.clear()
	_drop(at, {"kind": "supply", "label": "황금 보급 상자"})
	_drop(at, {"kind": "material", "id": "blueprint", "amount": int(Game.gear6()["blueprint_drop"]["mid"])})
	for i in 6:
		_drop(at, {"kind": "gold", "amount": 2, "burst": 1.4})
	phase = mini(3, boss_phase + 1)
	boss_phase = 0
	kills_stage = 0
	need = phase_need(phase)
	_say_banner("%d단계!" % phase if phase < 3 else "3단계 — 클라이맥스 러시!", Game.GOLD, 1.4)
	Sfx.play("bless")
	if phase == 3 and int(Game.idle_cfg()["phases"]["climax_rush"]) > 0:
		rush()
	_refresh_buttons()
	Game.test("arena_mid_win", "%s → %d단계" % [_stage_code(), phase])


func _boss_win(at: Vector2) -> void:
	mode = "victory"
	_mode_t = float(_ic["victory_time"])
	wins += 1
	_boss_box.visible = false
	_clear_field()
	var last := arena_n >= Game.arena_count() - 1
	_say_banner("%s 돌파!%s" % [_stage_code(), "  모든 스테이지 정복!" if last else ""], Game.GOLD, 1.8)
	Sfx.play("bless")
	Sfx.play("bell", 1.2)
	# 보상: 골드 폭죽 + 장비 한 점(희귀 이상) + 주문서
	for i in int(_ic["boss_coins"]):
		_drop(at, {"kind": "gold", "amount": 3, "burst": 1.6})
	var grade := Game.roll_chest_grade()
	if Game.GRADES.find(grade) < Game.GRADES.find("rare"):
		grade = "rare"
	_drop_item(at, Game.make_drop_item(grade, int(st["act"])))
	_drop_scroll(at, "scroll_blessed" if randf() < 0.25 else "scroll_normal")
	_drop(at, {"kind": "material", "id": "blueprint", "amount": int(Game.gear6()["blueprint_drop"]["boss"])})
	_fireworks(at)
	# 돌파 연출: 주인공(과 따라오는 펫들)이 오른쪽으로 잠깐 질주
	player.forced_move = Vector2.RIGHT
	_record_clear()
	_pending_next = mini(arena_n + 1, Game.arena_count() - 1)
	Game.arena_stage = _pending_next
	Game.arena_best = maxi(Game.arena_best, Game.arena_stage)
	Save.save()
	_refresh_buttons()
	Game.test("arena_boss_win", "%s %.1f초 → 다음 %s" % [_stage_code(), _t - _boss_t0, Game.arena_code(_pending_next)])


## 막 n번째를 깨면 원래 스테이지 표의 그 깊이까지 클리어로 친다(전직 조건·황금 목장 깊이·마을 재건이 그대로 이어진다)
func _record_clear() -> void:
	var per := int(_ic["per_act"])
	var a: Dictionary = Game.stages["acts"][arena_n / per]
	var upto := ((arena_n % per) + 1) * 2
	for i in mini(upto, a["stages"].size()):
		var id := String(a["stages"][i])
		var first := not Game.cleared.has(id)
		if first:
			Game.cleared[id] = 1
			var s := Game.stage(id)
			if s.has("milestone"):
				for u in s["milestone"].get("unlock", []):
					Game.unlocked[u] = true
				if s["milestone"].get("npc_rescue") != null:
					Game.rescued[s["milestone"]["npc_rescue"]] = true


func _fireworks(at: Vector2) -> void:
	var cols := [Color(1.0, 0.85, 0.35), Color(1.0, 0.45, 0.55), Color(0.45, 0.85, 1.0), Color(0.6, 1.0, 0.5)]
	for i in 6:
		var p := at + Vector2(randf_range(-90, 90), randf_range(-70, 30))
		get_tree().create_timer(0.15 * i).timeout.connect(func() -> void:
			if is_inside_tree():
				CombatFx.spawn($Fx, "ring", {"pos": p, "r0": 4, "r1": 46, "color": cols[i % cols.size()], "dur": 0.5, "width": 3.0})
				Sfx.play("coin", 1.6 + i * 0.05))


## 시간 초과·사망: 페널티 없이 보스를 걷어내고 지금 스테이지 사냥으로 돌아간다(게이지는 처음부터)
func _boss_fail(reason: String) -> void:
	if mode != "boss":
		return
	fails += 1
	mode = "hunt"
	for b in _bosses:
		if is_instance_valid(b):
			b.queue_free()
	_bosses.clear()
	_bar = []
	_boss_box.visible = false
	_clear_field()
	kills_stage = 0
	if not player.dead:
		player.hp = Game.max_hp()
	_say_banner("보스 도전 실패 (%s) — 사냥으로 돌아갑니다" % reason, Color(1.0, 0.6, 0.45), 2.0)
	_refresh_buttons()
	Game.test("arena_boss_fail", "%s %s" % [_stage_code(), reason])


## 일반 몬스터·하수인·탄·예고 장판·용암을 보상 없이 걷어낸다
func _clear_field() -> void:
	for n in enemies.get_children():
		if n is Monster and not n.is_boss:
			n.queue_free()
		elif not (n is Monster):
			n.queue_free()
	for h in hazards.get_children():
		h.queue_free()


func _clear_near(p: Vector2, r: float) -> void:
	for m in _alive():
		if not m.is_boss and m.global_position.distance_to(p) < r:
			m.queue_free()


func _on_player_died() -> void:
	Game.test("arena_dead", "%s %s %d단계" % [_stage_code(), mode, phase])
	if draft != null and is_instance_valid(draft):      # 카드 창이 떠 있었으면 닫는다(멈춤도 풀린다)
		draft.close()
	get_tree().paused = false
	mode = "revive"
	_mode_t = float(_ic["revive_time"])
	_say_banner("쓰러졌다… %s 1단계부터 다시" % _stage_code(), Color(1.0, 0.6, 0.45), 1.4)
	_refresh_buttons()


# ---------------------------------------------------------------- 3지선다 · 허브 · 깜짝 아이템
func open_draft(chest := false) -> DraftPopup:
	if draft != null and is_instance_valid(draft):
		return draft
	draft = DraftPopup.open(self, chest)
	draft.picked.connect(func(_c: Dictionary) -> void: _bar_ctrl.queue_redraw())
	return draft


func open_hub() -> GearHub:
	if hub != null and is_instance_valid(hub):
		return hub
	if draft != null and is_instance_valid(draft):
		return null
	hub = GearHub.open(self, player, self)
	Sfx.play("ui")
	return hub


## 초강력 자석(바닥의 보석·골드 전부) · 대폭발 폭탄(화면 안 일반 몬스터 즉사) · 통구이 고기(최대 체력 35%)
func use_field_item(kind: String) -> void:
	field_used[kind] = int(field_used.get(kind, 0)) + 1
	var fi: Dictionary = Game.idle_cfg()["field_items"]
	match kind:
		"magnet":
			for d in get_tree().get_nodes_in_group("drops"):
				if d is FieldDrop and not d._done:
					d._all = true
					d._fast = true
			player._say("초강력 자석!", Color(1.0, 0.5, 0.5))
		"bomb":
			var r := ult.screen_rect()
			CombatFx.spawn($Fx, "ring", {"pos": player.global_position, "r0": 10, "r1": 420, "color": Color(1.8, 1.0, 0.4), "dur": 0.4, "width": 12.0})
			Game.add_shake(8.0, true)
			for m in _alive():
				if not m.is_boss and r.has_point(m.global_position) and not m.has_meta("test_probe"):
					m.take_hit(m.hp + 1.0, {"quiet": true, "nopop": true})
			player._say("대폭발!", Color(1.0, 0.7, 0.3))
		"meat":
			player.hp = minf(Game.max_hp(), player.hp + Game.max_hp() * float(fi["meat"]["heal"]))
			player._say("통구이! 체력 +35%", Color(0.6, 1.0, 0.5))
	Sfx.play("bless", 1.1)
	Game.test("field_item", kind)


# ---------------------------------------------------------------- 특수 던전·마을
func enter_lair() -> void:
	if mode == "victory":
		return
	Sfx.play("skill")
	Game.return_arena = true
	var a := int(st["act"])
	Game.warp(a, "lair_red" if a == 1 else "lair_blue", false)
	Game.run["arena_side"] = true
	Game.return_arena = true
	Game.test("arena_side", "비룡 둥지 %d막" % a)
	Game.goto(Game.DUNGEON)


func enter_ranch() -> void:
	if mode == "victory":
		return
	Sfx.play("bell")
	Game.start_ranch(true)
	Game.run["arena_side"] = true
	Game.return_arena = true
	Game.test("arena_side", "황금 목장")


func go_town() -> void:
	if mode == "victory":
		return
	Sfx.play("ui")
	Save.save()
	Game.run = {}
	Game.test("arena_town", "")
	Game.goto(Game.TOWN)


# ---------------------------------------------------------------- 입력
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_R:
				if not ult.fire():
					Sfx.play("deny")
			KEY_E:
				open_hub()
			KEY_C:
				open_hub()
			KEY_B:
				summon_phase_boss()


# ---------------------------------------------------------------- 자동 전투 AI
func _auto(delta: float) -> void:
	player.auto_battle = Game.auto_hunt
	if mode == "victory":
		player.forced_move = Vector2.RIGHT
		return
	player.forced_move = Vector2.ZERO
	if not (Game.auto_hunt or Game.dev.has("autoplay")) or player.dead:
		player.auto_move = Vector2.ZERO
		return
	player.auto_move = Vector2.ZERO
	var p := player.global_position
	# 예고 장판 피하기(보스 패턴)
	for t in enemies.get_children():
		if t is Telegraph and not t._fired and t.contains(p, 16.0):
			var away: Vector2 = p - t.global_position
			if t.shape == "line" or t.shape == "cone":
				var side: Vector2 = t.dir.orthogonal()
				away = side * (1.0 if side.dot(away) >= 0.0 else -1.0)
			player.auto_move = (away if away != Vector2.ZERO else Vector2.RIGHT).normalized()
			return
	for hz in hazards.get_children():
		if hz is Hazard:
			var out: Vector2 = hz.escape_dir(p)
			if out != Vector2.ZERO:
				player.auto_move = out
				return
	# 목표: 보스전이면 보스, 아니면 몹이 가장 많이 몰린 곳(가까울수록 가산). 0.25초마다 다시 고른다
	_target_t -= delta
	if _target_t <= 0.0 or _target == null or not is_instance_valid(_target) or _target.hp <= 0.0:
		_target_t = 0.25
		_target = _pick_target(p)
	if _target == null:
		return
	var to := _target.global_position - p
	var dist := to.length()
	if Game.weapon_class == "bow" or Game.weapon_class == "staff":
		if dist > 150.0:
			player.auto_move = to.normalized()
		elif dist < 80.0:
			player.auto_move = (-to).rotated(0.6).normalized()
	elif dist > _target.hit_radius + 18.0:
		player.auto_move = to.normalized()
	if dist > 170.0 and player.dash_cd <= 0.0:      # 멀면 대시로 파고든다
		player.auto_dash = true


func _pick_target(p: Vector2) -> Monster:
	var list := _alive()
	if mode == "boss":
		for b in _bosses:
			if is_instance_valid(b) and b.hp > 0.0:
				return b
	var best: Monster = null
	var score := -INF
	for m in list:
		var d: float = m.global_position.distance_to(p)
		if d > 520.0:
			continue
		var crowd := 0
		for o in list:
			if o != m and o.global_position.distance_squared_to(m.global_position) < 70.0 * 70.0:
				crowd += 1
		var sc := crowd * 1.0 - d / 120.0
		if sc > score:
			score = sc
			best = m
	if best == null:      # 멀리 있는 적뿐이면 가장 가까운 것
		var bd := INF
		for m in list:
			var d2: float = m.global_position.distance_to(p)
			if d2 < bd:
				bd = d2
				best = m
	return best


# ---------------------------------------------------------------- 자가 검사(--arenatest, --geartest의 마지막)
func _check(name: String, ok: bool, detail := "") -> void:
	print("TEST check %s %s %s" % ["PASS" if ok else "FAIL", name, detail])


func _wait_s(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _ensure_weapon(cls: String, grade := "common") -> Dictionary:
	for it in Game.inventory:
		if it["slot"] == "weapon" and it["cls"] == cls and it["grade"] == grade and String(it.get("unique", "")) == "":
			return it
	return Game.add_item("weapon", grade, cls)


func _equip_item(it: Dictionary) -> void:
	Game.equipped[Game.equip_slot(it)] = it["uid"]
	Game.apply_equipped()
	player.refresh_loadout()


func _probe(pos: Vector2) -> Monster:
	var pool: Array = st.get("enemy_pool", st.get("enemies", []))
	var m := spawn(String(pool[0]), pos, rooms[0], false)
	m.max_hp = 1.0e12
	m.hp = m.max_hp
	m.awake = false
	m.set_meta("test_probe", true)      # 검사 표적(우연히 주운 폭탄에 지워지지 않게)
	return m


## 궁극기 한 번: 표적 하나를 세우고 쏜 뒤 그 표적이 받은 배율 합(치명타 없이)
func _ult_once(cls: String, it: Dictionary = {}) -> Dictionary:
	_equip_item(it if not it.is_empty() else _ensure_weapon(cls))
	Game.reset_build()      # 주무기 강화 카드가 섞이면 배율이 달라진다
	_clear_field()
	await get_tree().process_frame
	await get_tree().process_frame
	var pr := _probe(player.global_position + Vector2(110, 0))
	var pid := pr.get_instance_id()
	await get_tree().process_frame
	_cache_alive()
	var p0 := pr.global_position
	ult.no_crit = true
	ult.cd = 0.0
	var fired := ult.fire()
	var cd_after := ult.cd
	var t_end := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < t_end and (ult.active() or not ult._arrows.is_empty()):
		await get_tree().process_frame
	await _wait_s(0.2)
	if not is_instance_valid(pr):
		print("TEST note probe gone during %s ult" % cls)
	var out := {"fired": fired, "x": float(ult.dealt_x.get(pid, 0.0)), "moved": pr.global_position.distance_to(p0) if is_instance_valid(pr) else -1.0,
		"cd": cd_after, "name": ult.cls_name(), "tex": player.weapon_spr.texture == Game.weapon_icon(), "shots": ult.last_shots}
	ult.no_crit = false
	if is_instance_valid(pr):
		pr.queue_free()
	return out


## 보스가 정말 쓰러질 때까지(무적 틈·단계 전환이 있어도) 최대 3초 동안 계속 큰 피해
func _kill_bosses() -> void:
	var t_end := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < t_end and _bosses.any(func(b) -> bool: return is_instance_valid(b) and b.hp > 0.0):
		for b in _bosses.duplicate():
			if is_instance_valid(b) and b.hp > 0.0:
				b.take_hit(maxf(b.hp, b.max_hp) * 2.0, {})
		await get_tree().process_frame


var _keep_ok := false
var _keep_n := [0, 0]


## 게이지를 i번째 마커까지 채우고(보스직행 ON) 보스가 나올 때까지 기다린 뒤, 나오기 직전 잡몹이 그대로 살아 있는지 본다
func _boss_at_marker(i: int) -> void:
	var t_end := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < t_end and (get_tree().paused or _alive().filter(func(m) -> bool: return not m.is_boss).size() < 5):
		if not get_tree().paused:
			_waves(99.0)
		await get_tree().process_frame
	var before: Array = _alive().filter(func(m) -> bool: return not m.is_boss)
	kills_stage = need
	var bt := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < bt and (get_tree().paused or mode != "boss"):
		await get_tree().process_frame
	await get_tree().process_frame
	var kept: Array = before.filter(func(m) -> bool: return is_instance_valid(m) and not m.is_queued_for_deletion())
	_keep_n = [before.size(), kept.size()]
	_keep_ok = mode == "boss" and boss_phase == i and before.size() >= 5 and kept.size() >= before.size() - 2      # 우연히 죽은 한두 마리는 봐준다
	Game.test("boss_marker", "%d번 마커: 잡몹 %d → %d" % [i, before.size(), kept.size()])


## 성별 구분이 완전히 없어졌는가: Game 변수·세이브·타이틀·옷장·그림 파일
func _gender_removed() -> Dictionary:
	var title_c: Dictionary = (load("res://scripts/Title.gd") as Script).get_script_constant_map()
	var ward_c: Dictionary = (load("res://scripts/WardrobeUI.gd") as Script).get_script_constant_map()
	var save_d: Dictionary = Game.to_save()
	var flat := JSON.stringify(save_d)
	var files_gone := not ResourceLoader.exists("res://assets/sprites/cat/cat_wanderer_female.png") and not ResourceLoader.exists("res://assets/sprites/cat/cat_ears_female.png")
	var ok: bool = not ("gender" in Game) and not flat.contains("\"gender\"") and not title_c.has("GENDERS") and not (ward_c["ROWS"] as Array).has("성별") and files_gone \
		and CatHero.frames(Game.armor_look)["down_idle"].size() > 0 and CatHero.ears()["down_idle"].size() > 0
	return {"ok": ok, "detail": "Game.gender 없음 %s · 세이브 gender 키 없음 %s · 타이틀 선택 없음 %s · 옷장 줄 %s · 암컷 그림 삭제 %s" % [str(not ("gender" in Game)), str(not flat.contains("\"gender\"")), str(not title_c.has("GENDERS")), str(ward_c["ROWS"]), str(files_gone)]}


func _arena_selftest() -> void:
	await _wait_s(0.5)
	print("TEST arena selftest start %s" % _stage_code())
	Game.cheat["god"] = true
	Game.cheat["no_cd"] = false
	Game.auto_card = true      # 검사 도중 레벨업 카드는 알아서 고른다(멈춘 채로 남지 않게)
	Game.auto_boss = false
	Game.rune_form = ""
	_refresh_buttons()
	# ⓪ 큰 숫자 표기
	var fmt := [Game.big(1250), Game.big(12500), Game.big(3450000), Game.big(1.2e9), Game.big(4.5e12)]
	var gr := _gender_removed()
	_check("gender_removed", gr["ok"], gr["detail"])
	_check("big_number_format", fmt == ["1,250", "12.5K", "3.45M", "1.20B", "4.50T"], " → ".join(fmt))
	# 펫: 동행 2마리(지상 1 + 공중 1 자동) + 미출격 보유 패시브
	for id in Game.combat["pets"]["order"]:
		Game.unlock_pet(String(id))
	Game.pet_team = []
	await _wait_s(1.2)
	var kinds: Array = pets.map(func(q) -> String: return q.kind)
	var air_n := kinds.filter(func(k) -> bool: return ["fairy", "drake_red", "drake_blue"].has(k)).size()
	_check("pet_team_two", Game.pets_owned.size() == 5 and pets.size() == 2 and kinds == Game.pet_team_list() and air_n == 1, "동행 %s" % ",".join(kinds))
	var resting := ""
	for id in Game.combat["pets"]["order"]:
		if not Game.pet_team_list().has(id):
			resting = id
			break
	var lv_r := int(Game.pets_owned[resting])
	Game.pets_owned[resting] = 1
	var a_c0 := Game.attack()
	var col0 := Game.pet_collection("atk")
	Game.pets_owned[resting] = 5
	_check("pet_collection_passive", Game.pet_collection("atk") > col0 and Game.attack() > a_c0, "쉬는 %s Lv.1→5: 공격 +%d%% → +%d%%" % [resting, int(round(col0 * 100)), int(round(Game.pet_collection("atk") * 100))])
	Game.pets_owned[resting] = maxi(lv_r, 1)
	# ② 깔끔한 전투 HUD: 하단 성장 카드 없음 · 빌드 12칸 · 궁극기 버튼 · [장비 · 성장] · 토글 3개
	var has_bar := false
	for c in hud.get_children():
		if c is UpgradeBar:
			has_bar = true
	_check("hud_clean", not has_bar and upbar == null and _bar_ctrl.visible and _ult_b.visible and _hub_b.text == "장비 · 성장" and not _slot_row.visible
		and _hunt_b.text.begins_with("자동전투") and _card_b.text.begins_with("카드자동") and _autoboss_b.text.begins_with("보스직행") and _phase_l.text.contains("1단계") and _phase_l.text.contains("%") and _gauge_ctrl.visible,
		"%s / %s / %s · %s" % [_hunt_b.text, _card_b.text, _autoboss_b.text, _phase_l.text])
	# 자동 전투 6초: 웨이브·자동 이동·처치·경험치 보석 → 판 레벨업 → 3지선다(자동 선택) · 무기는 바뀌지 않는다
	var cls0 := Game.weapon_class
	var uid0 := int(Game.equipped["weapon"])
	var sw0 := int(Game.test_count.get("weapon_switch", 0))
	var p0 := player.global_position
	var k0 := int(Game.run["kills"])
	await _wait_s(6.0)
	_check("wave_spawn", Game.test_count.get("wave_spawn", 0) >= 3 and _alive().size() > 0, "웨이브 %d회 · 살아 있는 적 %d" % [int(Game.test_count.get("wave_spawn", 0)), _alive().size()])
	_check("auto_move_attack", player.global_position.distance_to(p0) > 40.0 and int(Game.run["kills"]) > k0 and player.auto_battle, "처치 %d" % (int(Game.run["kills"]) - k0))
	_check("no_weapon_switch", Game.weapon_class == cls0 and int(Game.equipped["weapon"]) == uid0 and int(Game.test_count.get("weapon_switch", 0)) == sw0 and not has_method("_rotate_skills"),
		"6초 자동 전투 내내 %s 하나" % Game.combat["weapon_classes"][cls0]["name"])
	for i in 12:
		_wave_t = 0.0
		var keep := _alive()
		for m in keep:
			if not m.is_boss:
				m.queue_free()
		await get_tree().process_frame
		_waves(0.0)
	_check("spawn_offscreen_360", spawn_min >= 330.0 and spawn_quads.size() == 4, "가장 가까운 스폰 %.0fpx · 방향 %d/4" % [spawn_min, spawn_quads.size()])
	var natural := gems
	var gt0 := Time.get_ticks_msec() + 5000
	while run_lv < 2 and Time.get_ticks_msec() < gt0:      # 6초 동안 주운 보석이 모자라면(몹이 멀리서 죽은 경우) 발밑에 몇 개 더 떨어뜨린다
		for i in 4:
			_drop(player.global_position + Vector2(randf_range(-12, 12), randf_range(-12, 12)), {"kind": "gem", "amount": 2})
		await _wait_s(0.5)
	var dt := Time.get_ticks_msec() + 2000
	while Time.get_ticks_msec() < dt and (get_tree().paused or draft_queue > 0):
		await get_tree().process_frame
	_check("gem_level_draft", gems > 0 and run_lv >= 2 and not Game.build.is_empty() and int(Game.test_count.get("draft_open", 0)) > 0 and not get_tree().paused,
		"보석 %d(사냥 6초에 %d) · 판 Lv.%d · 빌드 %s" % [gems, natural, run_lv, str(Game.build)])
	# ① 주무기 파지 · 활 장전 · 지팡이 구슬
	_equip_item(_ensure_weapon("greatsword"))
	player._dash_t = 0.1
	await get_tree().physics_frame
	await get_tree().process_frame
	_check("weapon_always_held", player.pivot.visible and player.weapon_spr.texture == Game.weapon_icon(), "대시 중에도 %s" % Game.weapon_class)
	_equip_item(_ensure_weapon("bow"))
	var full0: int = player.bow_full
	var rel0: int = player.bow_release
	rush()
	var bow_end := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < bow_end:
		player.res = player._res_max()
		await get_tree().process_frame
	_check("bow_draw_frames", player._rig.visible and player.bow_full > full0 and player.bow_release > rel0, "장전 %d번 · 발사 %d번" % [player.bow_full - full0, player.bow_release - rel0])
	_equip_item(_ensure_weapon("staff"))
	await _wait_s(0.4)
	var ot := Time.get_ticks_msec() + 3000      # 레벨업 카드 창(자동 선택)이 떠 있으면 닫힐 때까지
	while Time.get_ticks_msec() < ot and (get_tree().paused or player.staff_glow <= 0.25):
		await get_tree().process_frame
	_check("staff_orb_glow", player._orb.visible and not player._rig.visible and player.staff_glow > 0.25, "구슬 밝기 %.2f" % player.staff_glow)
	# ① 주무기별 초대형 궁극기: 대검 ×12 + 넉백 · 활 24발 ×0.5 = ×12 · 지팡이 화면 전체 ×4 (= 정확히 1/3)
	test_hold = true
	draft_queue = 0
	chest_queue = 0
	Game.reset_build()
	_bar_ctrl.queue_redraw()
	var r_gs: Dictionary = await _ult_once("greatsword")
	var r_bow: Dictionary = await _ult_once("bow")
	var r_st: Dictionary = await _ult_once("staff")
	var ud := Game.ult_cfg()
	_check("ult_greatsword", r_gs["fired"] and is_equal_approx(r_gs["x"], float(ud["greatsword"]["mult"])) and r_gs["moved"] > 10.0 and r_gs["tex"] and r_gs["name"] == "패왕의 참격",
		"%s ×%.2f · 넉백 %.0fpx · 쿨 %.1f초" % [r_gs["name"], r_gs["x"], r_gs["moved"], r_gs["cd"]])
	_check("ult_bow", r_bow["fired"] and absf(float(r_bow["x"]) - 12.0) < 0.01 and int(r_bow["shots"]) == 24 and r_bow["tex"], "%s %d발 · 합 ×%.2f" % [r_bow["name"], int(r_bow["shots"]), r_bow["x"]])
	_check("ult_staff_third", r_st["fired"] and absf(float(r_st["x"]) - 4.0) < 0.01 and absf(float(r_st["x"]) / float(r_gs["x"]) - 1.0 / 3.0) < 0.001 and r_st["tex"],
		"%s 화면 전체 · 합 ×%.2f = 대검의 %.3f배" % [r_st["name"], r_st["x"], float(r_st["x"]) / maxf(0.001, float(r_gs["x"]))])
	_check("ult_cooldown_11", absf(float(r_gs["cd"]) - 11.0) < 0.01 and not ult.fire(), "쿨 %.1f초 · 쿨 중 재발동 막힘" % r_gs["cd"])
	# 지팡이 궁극기는 화면 안 모든 적, 화면 밖은 안 맞는다
	_clear_field()
	await get_tree().process_frame
	Game.auto_hunt = false      # 시전 중 주인공(카메라)이 움직이지 않게
	player.auto_battle = false
	player.auto_move = Vector2.ZERO
	var near_p := [_probe(player.global_position + Vector2(-120, 50)), _probe(player.global_position + Vector2(120, -60)), _probe(player.global_position + Vector2(20, 80))]
	var sr: Rect2 = ult.screen_rect(1.0 + float(Game.ult_def("staff")["area_per_grade"]) * Game.weapon_grade_order())
	var far_p := _probe(Vector2(sr.end.x + 420.0, player.global_position.y))
	await get_tree().process_frame
	_cache_alive()
	ult.cd = 0.0
	ult.no_crit = true
	ult.fire()
	await _wait_s(1.5)
	ult.no_crit = false
	var all_hit: bool = near_p.all(func(m) -> bool: return absf(float(ult.dealt_x.get(m.get_instance_id(), 0.0)) - 4.0) < 0.01)
	Game.auto_hunt = true
	player.auto_battle = true
	_check("ult_staff_fullscreen", all_hit and not ult.dealt_x.has(far_p.get_instance_id()), "화면 안 3마리 %s · 화면 밖 %s" % [str(near_p.map(func(m) -> float: return float(ult.dealt_x.get(m.get_instance_id(), 0.0)))), str(ult.dealt_x.get(far_p.get_instance_id(), 0.0))])
	for m in near_p + [far_p]:
		if is_instance_valid(m):
			m.queue_free()
	# ② 6부위 슬롯 레벨업(장비를 바꿔 껴도 레벨 유지)
	var ad: AdminPanel = Game.toggle_admin()
	var set_msg := ad.give_merge_set()
	ad.close()
	Game.gold += 1000000000
	var bp0 := int(Game.materials.get("blueprint", 0))
	var gl_a := Game.add_item("gloves", "common")
	var gl_b := Game.add_item("gloves", "uncommon")
	_equip_item(gl_a)
	var atk_a := Game.attack()
	var lv_g := Game.slot_level("gloves")
	var up_ok := Game.slot_level_up("gloves")
	var ratio := Game.attack() / atk_a
	_equip_item(gl_b)
	_check("gear6_slot_levelup", up_ok and Game.slot_level("gloves") == lv_g + 1 and is_equal_approx(ratio, float(Game.gear6()["growth"])) and int(Game.materials.get("blueprint", 0)) < bp0
		and Game.slot_level("gloves") == lv_g + 1 and Game.gear6()["slots"].size() == 6,
		"장갑 Lv.%d → %d · 공격 ×%.3f · 다른 장갑으로 바꿔도 Lv.%d · %s" % [lv_g, lv_g + 1, ratio, Game.slot_level("gloves"), set_msg])
	# ② 3개 합성: 일반 → 고급 → 희귀 + 고유 옵션 + 발광
	var commons := Game.inventory.filter(func(it) -> bool: return it["slot"] == "weapon" and it["cls"] == "bow" and it["grade"] == "common").size()
	for i in 9 - commons % 9:
		Game.add_item("weapon", "common", "bow")
	var made := Game.merge("weapon|bow|common")
	_check("merge_common_uncommon", not made.is_empty() and made["grade"] == "uncommon" and made["cls"] == "bow" and Game.merge_bonus_text(made) == "추가 화살 +4",
		"%s (%s)" % [Game.item_name(made), Game.merge_bonus_text(made)])
	var rare_before := Game.inventory.filter(func(it) -> bool: return it["slot"] == "weapon" and it["cls"] == "bow" and it["grade"] == "rare").size()
	var n_all := Game.merge_all()
	var rares: Array = Game.inventory.filter(func(it) -> bool: return it["slot"] == "weapon" and it["cls"] == "bow" and it["grade"] == "rare")
	_check("merge_all_to_rare", n_all >= 3 and rares.size() > rare_before and Game.merge_groups().is_empty(), "일괄 합성 %d번 → 희귀 활 %d개" % [n_all, rares.size()])
	_equip_item(rares[0])
	var glow: Color = player.weapon_spr.modulate
	var r_rare: Dictionary = await _ult_once("bow", rares[0])
	_check("merge_unique_option", int(r_rare["shots"]) == 24 + 8 and glow.r + glow.g + glow.b > 3.2 and Game.weapon_grade == "rare",
		"희귀 활: 집중사격 %d발(+8) · 무기 발광 %.2f" % [int(r_rare["shots"]), glow.r + glow.g + glow.b])
	var helms: Array = []
	for i in 3:
		helms.append(Game.add_item("helm", "common"))
	_equip_item(helms[0])
	var hp_h := Game.max_hp()
	var mh := Game.merge("helm||common")
	var worn := Game.item(int(Game.equipped["helm"]))
	_check("merge_equipped_helm", not mh.is_empty() and int(worn.get("uid", -1)) == int(mh["uid"]) and worn["grade"] == "uncommon" and Game.max_hp() > hp_h and Game.item_icon(worn) != null,
		"끼고 있던 투구 합성 → %s 그대로 장착 · 체력 %s → %s" % [Game.item_name(worn), Game.big(hp_h), Game.big(Game.max_hp())])
	_equip_item(_ensure_weapon("greatsword"))
	# 허브: 열면 멈추고, 무기 칸에서 바꾸면 손의 무기·궁극기가 바뀌고, 닫으면 풀린다
	var h := open_hub()
	await get_tree().process_frame
	var paused_open := get_tree().paused
	var slots_n := h._body.get_children().filter(func(c) -> bool: return c is Button and c.has_meta("slot")).size()
	h.equip(int(_ensure_weapon("staff")["uid"]))
	var swapped: bool = Game.weapon_class == "staff" and ult.cls_name() == String(Game.ult_def("staff")["name"]) and player.weapon_spr.texture == Game.weapon_icon()
	h.set_tab(1)
	await get_tree().process_frame
	var hub_bar: UpgradeBar = h.upbar
	_check("hub_open_pause_swap", paused_open and slots_n == 6 and swapped and hub_bar != null and hub_bar.cards.size() == 5, "멈춤 %s · 슬롯 %d칸 · 무기 교체 → %s" % [str(paused_open), slots_n, ult.cls_name()])
	# 영구 성장(허브 탭 2): x1 / x10 / MAX · 곱연산 · 치명 넘침
	var save_up: Dictionary = Game.upgrades.duplicate()
	var save_gold := Game.gold
	Game.upgrades = {"atk": 0, "aspd": 0, "crit": 0, "critdmg": 0, "hp": 0}
	var atk0 := Game.attack()
	Game.gold = 1000000
	Game.buy_mode = 1
	var b1: int = hub_bar.buy("atk")
	Game.buy_mode = 10
	var b10: int = hub_bar.buy("atk")
	Game.buy_mode = 0
	var bmax: int = hub_bar.buy("atk")
	_check("upgrade_buy_modes", b1 == 1 and b10 == 10 and bmax > 10 and is_equal_approx(Game.attack() / atk0, Game.upg_value("atk")), "x1 %d · x10 %d · MAX %d · 공격 ×%.2f" % [b1, b10, bmax, Game.attack() / atk0])
	Game.gold = 9000000000000
	hub_bar.buy("crit")
	_check("crit_cap_overflow", is_equal_approx(Game.crit_chance(), 1.0) and Game.crit_overflow() > 0.0, "치명 100%% · 넘친 %d%%" % int(Game.crit_overflow() * 100.0))
	var big_gold := 4500000000000
	Game.gold = big_gold
	var saved := Game.to_save()
	var slv: Dictionary = Game.slot_lv.duplicate()
	Game.slot_lv = {}
	var run0 := Game.run
	Game.from_save(saved)
	Game.run = run0
	_check("arena_save_roundtrip", Game.upgrades == saved["arena"]["upgrades"] and Game.slot_lv == slv and Game.gold == big_gold, "카드 %s · 슬롯 %s" % [str(Game.upgrades), str(Game.slot_lv)])
	Game.upgrades = save_up
	Game.gold = save_gold
	h.close()
	await get_tree().process_frame
	_check("hub_close_unpause", not get_tree().paused and (hub == null or not is_instance_valid(hub) or hub.is_queued_for_deletion()), "닫으면 전투 재개")
	# ④ 3지선다: 열면 멈춤 · 고르면 풀림 · Lv.5 · 진화 · 자동 선택
	Game.reset_build()
	Game.auto_card = false
	var d := open_draft(false)
	await get_tree().process_frame
	var p_open := get_tree().paused
	var kinds_ok: bool = d.cards.size() == 3 and d.cards.all(func(c) -> bool: return ["weapon", "passive"].has(String(c["kind"])))
	var bi := -1
	for i in d.cards.size():
		if String(d.cards[i]["kind"]) == "weapon":
			bi = i
	var pick_id := String(d.cards[maxi(0, bi)]["id"])
	var names_d := ", ".join(d.cards.map(func(c) -> String: return String(c["name"])))
	d.pick(maxi(0, bi))
	await get_tree().process_frame
	_check("draft_pause_pick", p_open and kinds_ok and not get_tree().paused and Game.build.get(pick_id, 0) == 1, "카드 %s → %s Lv.1 · 멈춤 %s → %s" % [names_d, pick_id, str(p_open), str(get_tree().paused)])
	Game.reset_build()
	Game.build["blade"] = 1
	await get_tree().process_frame
	var bl1: int = skills.blade_positions().size()
	Game.build["blade"] = 5
	var opts5 := Game.draft_options(12)
	var no_blade: bool = not opts5.any(func(c) -> bool: return String(c["id"]) == "blade")
	Game.build["gloves"] = 1
	var opts_evo := Game.draft_options(3)
	var evo_first: bool = String(opts_evo[0]["kind"]) == "evo" and String(opts_evo[0]["id"]) == "blade"
	Game.draft_pick(opts_evo[0])
	_check("draft_evo_blade", bl1 == 2 and no_blade and evo_first and Game.evo.has("blade") and Game.skill_blades() == 8 and Game.build_name("blade") == "붉은 심연의 무한 회전검",
		"Lv.1 검 %d자루 · Lv.5면 회전검 카드 없음 · 강화 장갑 → 진화 카드 맨 앞 → %s %d자루" % [bl1, Game.build_name("blade"), Game.skill_blades()])
	Game.build["drone"] = 5
	Game.build["cube"] = 2
	Game.build["field"] = 5
	Game.build["armor"] = 1
	var chest_opts := Game.draft_options(3, true)
	_check("draft_chest_two_evo", chest_opts.size() == 3 and String(chest_opts[0]["kind"]) == "evo" and String(chest_opts[1]["kind"]) == "evo", "상자 카드: %s" % ", ".join(chest_opts.map(func(c) -> String: return String(c["name"]))))
	Game.draft_pick(chest_opts[0])
	Game.draft_pick(chest_opts[1])
	_check("evo_field_drone", Game.evo.has("field") and Game.evo.has("drone") and skills.drone_count() == 2 and Game.skill_field_radius() >= 130.0, "플라즈마 역장 반경 %.0f · 드론 %d대" % [Game.skill_field_radius(), skills.drone_count()])
	Game.auto_card = true
	var picks0 := int(Game.test_count.get("draft_pick", 0))
	open_draft(false)
	await _wait_s(1.0)
	_check("draft_auto_pick", (draft == null or not is_instance_valid(draft)) and not get_tree().paused and int(Game.test_count.get("draft_pick", 0)) > picks0, "자동 선택 ON → 0.55초 뒤 저절로")
	# 보조 무기: 화염병·부메랑이 실제로 맞힌다
	Game.build["molotov"] = 3
	Game.build["boomerang"] = 3
	Game.auto_hunt = false
	player.auto_battle = false
	_clear_field()
	await get_tree().process_frame
	var mh0: int = skills.molotov_hits
	var bh0: int = skills.boomerang_hits
	var targets: Array = []
	for i in 3:      # 움직이지 않는 표적 셋(화염병·부메랑이 겨눌 곳)
		targets.append(_probe(player.global_position + Vector2.from_angle(i * TAU / 3.0) * 120.0))
	var mt := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < mt and (skills.molotov_hits <= mh0 or skills.boomerang_hits <= bh0):
		await get_tree().process_frame
	Game.auto_hunt = true
	player.auto_battle = true
	for m in targets:
		if is_instance_valid(m):
			m.queue_free()
	_check("molotov_boomerang", skills.molotov_hits > mh0 and skills.boomerang_hits > bh0 and skills.molotov_throws > 0, "화염병 %d타 · 부메랑 %d타" % [skills.molotov_hits - mh0, skills.boomerang_hits - bh0])
	# 깜짝 드랍: 초강력 자석(멀리 있는 보석까지) · 대폭발 폭탄(화면 안 일반 몹 즉사) · 통구이 고기(35%)
	test_hold = true
	Game.auto_hunt = false      # 주인공이 걸어가 보석을 줍지 않게 세워 둔다
	player.auto_battle = false
	for pt in pets:      # 강아지가 물어 오지 않게 펫도 잠깐 멈춘다
		pt.process_mode = Node.PROCESS_MODE_DISABLED
	_clear_field()
	await get_tree().process_frame
	var g0 := gems
	var used0: Dictionary = field_used.duplicate()
	var far_gems: Array = []
	for i in 3:
		far_gems.append(_drop(player.global_position + Vector2(-380, -60 + i * 50), {"kind": "gem", "amount": 1}))
	await _wait_s(1.2)
	var still: bool = far_gems.all(func(d) -> bool: return is_instance_valid(d) and not d._pull)
	_drop(player.global_position + Vector2(10, 0), {"kind": "magnet"})
	var gt := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < gt and far_gems.any(func(d) -> bool: return is_instance_valid(d)):
		await get_tree().process_frame
	_check("field_magnet", still and not far_gems.any(func(d) -> bool: return is_instance_valid(d)) and int(field_used.get("magnet", 0)) > int(used0.get("magnet", 0)),
		"380px 밖 보석 3개: 자석 전 %s · 자석 뒤 모두 흡수" % ["그대로" if still else "움직임"])
	var mobs: Array = []
	for i in 5:
		var mm := spawn(String(st.get("enemy_pool", st.get("enemies", []))[0]), player.global_position + Vector2(-120 + i * 60, 90), rooms[0], false)
		mm.awake = false
		mobs.append(mm)
	await get_tree().process_frame
	used0 = field_used.duplicate()
	_drop(player.global_position + Vector2(5, 0), {"kind": "bomb"})
	gt = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < gt and int(field_used.get("bomb", 0)) == int(used0.get("bomb", 0)):
		await get_tree().process_frame
	await get_tree().process_frame
	_check("field_bomb", mobs.all(func(m) -> bool: return not is_instance_valid(m) or m.hp <= 0.0), "화면 안 일반 몹 5마리 즉사")
	Game.cheat["god"] = false
	player.hp = Game.max_hp() * 0.3
	used0 = field_used.duplicate()
	_drop(player.global_position + Vector2(5, 0), {"kind": "meat"})
	gt = Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < gt and int(field_used.get("meat", 0)) == int(used0.get("meat", 0)):
		player.hp = Game.max_hp() * 0.3      # 다른 회복(재생·요정)이 섞이지 않게 먹기 직전까지 30%로 고정
		await get_tree().process_frame
	_check("field_meat", absf(player.hp / Game.max_hp() - 0.65) < 0.02, "체력 30%% → %d%%" % int(round(player.hp / Game.max_hp() * 100.0)))
	Game.cheat["god"] = true
	player.hp = Game.max_hp()
	Game.auto_hunt = true
	player.auto_battle = true
	for pt in pets:
		pt.process_mode = Node.PROCESS_MODE_INHERIT
	# 궁극기 자동 발동(자동 전투 ON, 적이 가까우면)
	test_hold = false
	var pr2 := _probe(player.global_position + Vector2(80, 0))
	ult.cd = 0.0
	var c0 := ult.casts
	await _wait_s(0.5)
	_check("ult_auto_fire", ult.casts > c0, "쿨이 차면 저절로 %s" % ult.cls_name())
	if is_instance_valid(pr2):
		pr2.queue_free()
	# ③ 진행 게이지 0→100%: 33% 1차 중간 보스 · 66% 2차 중간 보스 · 100% WARNING 최종 보스. 보스가 나와도 잡몹은 남고 웨이브는 계속 온다
	Game.cheat["atk"] = 0.000001      # 보스·잡몹이 바로 죽지 않게
	Game.auto_boss = true
	_refresh_buttons()
	kills_stage = need - 1
	await get_tree().process_frame
	_update_arena_hud()
	var p_before := progress()
	_check("gauge_fill_live", mode == "hunt" and p_before > 0.3 and p_before < 1.0 / 3.0 and not marker_passed(1) and _phase_l.text.begins_with("%d%%" % int(floor(p_before * 100.0))),
		"처치 %d/%d → 게이지 %.1f%% ('%s') · 아직 마커 전" % [kills_stage, need, p_before * 100.0, _phase_l.text])
	await _boss_at_marker(1)
	var b1_ok: bool = mode == "boss" and boss_phase == 1 and _bosses.size() == 1 and String(_boss.get("kind", "")) == "mid_boss" and _boss_box.visible
	_check("gauge_33_mid1", b1_ok and is_equal_approx(progress(), 1.0 / 3.0) and _phase_l.text.begins_with("33%") and _keep_ok, "33%% 도달 → %s 소환 · 잡몹 %d → %d마리 그대로" % [String(_boss.get("name", "")), _keep_n[0], _keep_n[1]])
	var warn0 := int(Game.test_count.get("warning", 0))
	var wv0 := int(Game.test_count.get("wave_spawn", 0))
	var thin := 0
	for m in _alive():      # 자리를 비워 줘야 새 웨이브가 들어온다
		if not m.is_boss and thin < 30:
			m.queue_free()
			thin += 1
	await _wait_s(3.0)
	_check("boss_waves_continue", mode == "boss" and boss_phase == 1 and int(Game.test_count.get("wave_spawn", 0)) > wv0 and _alive().filter(func(m) -> bool: return not m.is_boss).size() > 0 and warn0 == int(Game.test_count.get("warning", 0)),
		"보스전 3초 동안 웨이브 %d번 더 · 제한시간 없음 · 게이지 '%s'" % [int(Game.test_count.get("wave_spawn", 0)) - wv0, _gauge_l.text])
	var ch0 := int(Game.test_count.get("draft_open", 0))
	await _kill_bosses()
	gt = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < gt and (int(Game.test_count.get("supply_chest", 0)) == 0 or int(Game.test_count.get("draft_open", 0)) == ch0):
		await get_tree().process_frame
	await _wait_s(0.9)
	_check("mid_boss_chest_phase2", mids_won == 1 and phase == 2 and mode == "hunt" and int(Game.test_count.get("supply_chest", 0)) > 0 and int(Game.test_count.get("draft_open", 0)) > ch0 and not get_tree().paused
		and marker_passed(1) and not marker_passed(2) and progress() >= 1.0 / 3.0 - 0.001 and progress() < 0.4,
		"1차 중간 보스 처치 → 황금 보급 상자 → 카드 · %d단계 · 33%% 마커 체크 · 게이지 %.0f%%" % [phase, progress() * 100.0])
	var rush0 := rushes
	await _boss_at_marker(2)
	var b2_ok: bool = mode == "boss" and boss_phase == 2 and is_equal_approx(progress(), 2.0 / 3.0) and _phase_l.text.begins_with("66%") and _keep_ok
	_check("gauge_66_mid2", b2_ok, "66%% 도달 → %s 소환 · 잡몹 %d → %d마리 그대로" % [String(_boss.get("name", "")), _keep_n[0], _keep_n[1]])
	await _kill_bosses()
	await _wait_s(0.3)
	_check("phase3_climax", mids_won == 2 and phase == 3 and rushes > rush0 and marker_passed(2) and _phase_l.text.contains("3단계"), "2차 중간 보스 → 3단계 · 클라이맥스 러시 %d번" % (rushes - rush0))
	await _boss_at_marker(3)
	_check("gauge_100_final_warning", mode == "boss" and boss_phase == 3 and is_equal_approx(progress(), 1.0) and _phase_l.text.begins_with("100%") and int(Game.test_count.get("warning", 0)) > warn0
		and _keep_ok and _barrier.visible,
		"100%% 도달 → WARNING! %s · 잡몹 %d → %d마리 그대로 · 결계 테두리 %s" % [String(_boss.get("name", "")), _keep_n[0], _keep_n[1], str(_barrier.visible)])
	Game.dev["arenatest_part"] = "2"
	Game.dev["arenatest_stage"] = str(arena_n)
	Game.dev["arenatest_gold"] = str(Game.gold)
	Game.build["blade"] = 3
	Game.cheat["atk"] = 1.0
	await _kill_bosses()
	await _wait_s(0.3)
	_check("final_boss_win", mode == "victory" and wins == 1 and Game.arena_stage == arena_n + 1 and marker_passed(3) and not _barrier.visible, "%s 돌파 → %s" % [_stage_code(), Game.arena_code(Game.arena_stage)])


func _arena_selftest_part2() -> void:
	await _wait_s(0.6)
	var st0 := int(Game.dev.get("arenatest_stage", "0"))
	_check("next_stage_reset", arena_n == st0 + 1 and progress() < 0.05 and not marker_passed(1) and phase == 1 and mode == "hunt" and Game.build.is_empty() and Game.evo.is_empty() and not get_tree().paused and run_lv == 1,
		"%s 1단계 · 판 빌드 초기화 · 멈춤 없음" % Game.arena_code())
	Game.cheat["god"] = true
	Game.auto_card = true
	var ad: AdminPanel = Game.toggle_admin()
	var m_ult := ad.trigger_ult()
	var m1 := ad.summon_mid(1)
	var ok1: bool = mode == "boss" and boss_phase == 1
	var m2 := ad.summon_mid(2)
	var ok2: bool = mode == "boss" and boss_phase == 2 and _bosses.size() == 1
	var bp0 := int(Game.materials.get("blueprint", 0))
	var m_set := ad.give_merge_set()
	var lv0 := Game.upg_level("hp")
	var added := ad.upgrade_all(100)
	_check("admin_ult_mid_set", ult.casts >= 1 and m_ult.contains("필살") and ok1 and ok2 and m1.contains("1차") and m2.contains("2차") and int(Game.materials.get("blueprint", 0)) == bp0 + 500
		and added == 500 and Game.upg_level("hp") == lv0 + 100, "%s / %s / %s / %s" % [m_ult, m1, m2, m_set])
	var picks0 := int(Game.test_count.get("draft_pick", 0))
	var m_dr := ad.open_draft_now()
	await _wait_s(1.0)
	_check("admin_draft_now", m_dr.contains("3지선다") and int(Game.test_count.get("draft_pick", 0)) > picks0 and not get_tree().paused, m_dr)
	await get_tree().process_frame
	# 쓰러짐: 카드 창이 떠 있어도 멈춤이 풀리고, 그 스테이지 1단계부터 다시(빌드 초기화)
	Game.auto_card = false
	Game.build["drone"] = 2
	open_draft(false)
	await get_tree().process_frame
	var paused_before := get_tree().paused
	Game.cheat["god"] = false
	Game.dev["arenatest_part"] = "3"
	Game.dev["arenatest_stage"] = str(arena_n)
	player.take_damage(Game.max_hp() * 1000.0, {"true": true})
	if not player.dead:
		player.hp = 0.0
		player._die()
	await get_tree().process_frame
	_check("death_unpause", paused_before and not get_tree().paused and mode == "revive", "카드 창 중 사망 → 멈춤 풀림 %s" % str(not get_tree().paused))


func _arena_selftest_part3() -> void:
	await _wait_s(0.6)
	var st0 := int(Game.dev.get("arenatest_stage", "0"))
	_check("death_restart_phase1", arena_n == st0 and phase == 1 and Game.build.is_empty() and not get_tree().paused and int(Game.test_count.get("arena_restart", 0)) > 0 and mode == "hunt",
		"%s 1단계부터 다시 · 빌드 %s" % [Game.arena_code(), str(Game.build)])
	Game.cheat["god"] = true
	Game.dev["arenatest_part"] = "4"
	var ad: AdminPanel = Game.toggle_admin()
	ad.goto_stage(29)


func _arena_selftest_part4() -> void:
	await _wait_s(0.6)
	_check("admin_stage_warp", arena_n == 29 and Game.arena_code() == "3-10" and ["act_boss", "final_boss"].has(String(st["boss"].get("kind", ""))) and st["mid_bosses"].size() == 2 and int(st["act"]) == 3,
		"%s 최종 %s · 중간 %s, %s" % [Game.arena_code(), String(st["boss"]["name"]), String(st["mid_bosses"][0]["name"]), String(st["mid_bosses"][1]["name"])])
	print("TEST arena selftest done")
	if Game.dev.has("arenatest_on"):
		Game.dev.erase("arenatest_on")
		print("TEST geartest done")
		get_tree().quit()
