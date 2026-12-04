extends "res://scripts/DungeonRun.gd"
## 방치형 전투 루프(아레나). 탁 트인 밝은 전장 한가운데로 사방에서 몬스터 웨이브가 끝없이 몰려온다.
##   - 스테이지 1-1 ~ 3-10 (Game.arena_stage). 일반 웨이브를 잡으면 위쪽 게이지가 찬다
##   - [보스 도전](또는 보스 자동 도전 ON + 게이지 가득) → WARNING! + 30초 제한시간 + 거대 보스
##       이기면 돌파 연출(주인공·펫이 오른쪽으로 질주 + 폭죽 + 보상) 후 다음 스테이지, 지면(시간 초과·사망) 페널티 없이 사냥으로 복귀
##   - 고양이 용사 자동 전투(Player.auto_battle): 가장 가까운 적/몹이 몰린 곳으로 걷고 대시하며 기본 공격,
##       각성기(하보크 쇼크·아케인 메테오·피어싱 스톰)는 쿨타임이 돌 때마다 무기를 바꿔 가며 우선순위대로 쓴다. 방향키·클릭 = 1.5초 수동 우선
##   - 보유한 펫이 전부 출격(Pet.squad), 떨어진 전리품은 0.8초 뒤 자석으로 날아온다(FieldDrop.auto_magnet)
##   - 골드·재료는 주우면 곧바로 지갑에 들어간다(정산 없음) → 하단 성장 카드(UpgradeBar)로 바로 강해진다
## 지형·타일·몬스터·보스·드랍·HUD 기본은 DungeonRun을 그대로 물려받는다(방 하나짜리 "arena" 배치).

var arena_n := 0
var mode := "hunt"            # hunt | boss | victory | revive
var kills_stage := 0          # 보스 게이지(이 스테이지에서 잡은 일반 몬스터)
var need := 30
var boss_left := 0.0
var upbar: UpgradeBar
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
var swept := 0                # 보스 도전 충격파로 정리한 잡몹 수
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
	need = int(_ic["kills_to_boss"][0]) + int(_ic["kills_to_boss"][1]) * arena_n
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
		if part == "2":
			_arena_selftest_part2.call_deferred()
		else:
			_arena_selftest_part3.call_deferred()


func _exit_tree() -> void:
	Save.save()
	FieldDrop.auto_magnet = -1.0
	Game.calm_fx = false


# ---------------------------------------------------------------- HUD
func _arena_hud() -> void:
	for n in [_title_l, _info_l, _keys_l, _minimap]:
		if n != null:
			n.visible = false
	# 아래: 성장 카드가 맨 아래 줄을 쓰므로 무기·기술 줄과 [스탯 +N]·로그를 위로 올린다
	_slot_row.position = Vector2(8, 284)
	_slot_l[2].get_parent().visible = false
	phud.move_stat_button(Vector2(564, 284))
	phud.log_bottom = 280.0
	upbar = UpgradeBar.new()
	upbar.player = player
	hud.add_child(upbar)
	# 위 가운데: 스테이지 · 처치 게이지(보스전에는 제한시간)
	var card := Panel.new()
	var cs := Game.panel_style(Game.GOLD_EDGE, Game.CREAM)
	cs.bg_color = Color(Game.CREAM, 0.92)
	cs.set_corner_radius_all(10)
	card.add_theme_stylebox_override("panel", cs)
	card.position = Vector2(210, 4)
	card.size = Vector2(218, 42)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(card)
	_stage_l = Game.label("%s  %s" % [_stage_code(), st["name"]], 12, Game.TEXT_DARK)
	_stage_l.add_theme_font_override("font", Game.BOLD)
	_stage_l.set_meta("ui_keep", true)
	_stage_l.position = Vector2(8, 3)
	_stage_l.size = Vector2(202, 14)
	_stage_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(_stage_l)
	var gb := ColorRect.new()
	gb.color = Color(0.36, 0.28, 0.22, 0.8)
	gb.position = Vector2(10, 21)
	gb.size = Vector2(198, 14)
	gb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(gb)
	_gauge_fill = ColorRect.new()
	_gauge_fill.color = Color(0.9, 0.62, 0.2)
	_gauge_fill.position = Vector2(11, 22)
	_gauge_fill.size = Vector2(0, 12)
	_gauge_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(_gauge_fill)
	_gauge_l = Game.label("", 12, Color(0.95, 0.93, 0.86))
	_gauge_l.set_meta("ui_keep", true)
	_gauge_l.add_theme_color_override("font_outline_color", Color(0.25, 0.16, 0.08))
	_gauge_l.add_theme_constant_override("outline_size", 3)
	_gauge_l.position = Vector2(10, 20)
	_gauge_l.size = Vector2(198, 14)
	_gauge_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(_gauge_l)
	_hunt_b = _button("", Rect2(210, 49, 107, 18), toggle_hunt, "plain")
	_autoboss_b = _button("", Rect2(321, 49, 107, 18), toggle_auto_boss, "plain")
	_boss_b = _button("보스 도전", Rect2(432, 4, 98, 42), func() -> void: challenge(), "primary")
	_boss_b.add_theme_font_override("font", Game.BOLD)
	_boss_b.add_theme_font_size_override("font_size", 16)
	# 오른쪽 위: 특수 던전·마을
	_side_b.append(_button("비룡 둥지", Rect2(534, 4, 102, 22), enter_lair, "plain"))
	_side_b.append(_button("황금 목장", Rect2(534, 31, 102, 22), enter_ranch, "plain"))
	_side_b.append(_button("마을로", Rect2(534, 58, 102, 22), go_town, "plain"))
	_boss_box.position = Vector2(0, 68)      # 보스 체력바는 위 카드 밑으로
	_refresh_buttons()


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
	_hunt_b.text = "자동 사냥 %s" % ("ON" if Game.auto_hunt else "OFF")
	_autoboss_b.text = "보스 자동 %s" % ("ON" if Game.auto_boss else "OFF")
	for pair in [[_hunt_b, Game.auto_hunt], [_autoboss_b, Game.auto_boss]]:
		for st_name in ["normal", "hover", "pressed"]:
			var sb := Game.button_style("on" if pair[1] else "plain", st_name)
			sb.content_margin_top = 0
			sb.content_margin_bottom = 1
			pair[0].add_theme_stylebox_override(st_name, sb)
	_boss_b.disabled = mode != "hunt"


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


func _update_arena_hud() -> void:
	if mode == "boss":
		_gauge_fill.color = Color(0.86, 0.22, 0.24)
		_gauge_fill.size.x = 196.0 * clampf(boss_left / float(_ic["boss_time"]), 0.0, 1.0)
		_gauge_l.text = "보스 제한시간 %.1f초" % maxf(0.0, boss_left)
	else:
		_gauge_fill.color = Color(0.9, 0.62, 0.2) if kills_stage < need else Color(0.95, 0.78, 0.25)
		_gauge_fill.size.x = 196.0 * clampf(float(kills_stage) / need, 0.0, 1.0)
		_gauge_l.text = ("처치 %d / %d" % [kills_stage, need]) if kills_stage < need else "보스 도전 준비 완료!"
		if mode == "victory":
			_gauge_l.text = "%s 돌파!" % _stage_code()
	if kills_stage >= need and mode == "hunt":      # 게이지가 차면 버튼이 숨 쉬듯 반짝인다
		_boss_b.modulate = Color(1, 1, 1).lerp(Color(1.0, 0.85, 0.6), 0.5 + 0.5 * sin(_t * 6.0))
	else:
		_boss_b.modulate = Color.WHITE


# ---------------------------------------------------------------- 매 프레임
func _process(delta: float) -> void:
	_cache_alive()
	super._process(delta)
	if _buff_l != null:
		_buff_l.position = Vector2(8, 60)      # 신단·물약 남은 시간: 프로필 카드 바로 밑
	_update_arena_hud()
	_mode_t -= delta
	match mode:
		"hunt":
			_waves(delta)
			_rush_t -= delta
			if _rush_t <= 0.0:
				rush()
			if Game.auto_boss and kills_stage >= need:
				challenge()
		"boss":
			boss_left -= delta
			if boss_left <= 0.0:
				_boss_fail("시간 초과")
		"revive":
			if _mode_t <= 0.0:
				player.revive()
				_clear_near(player.global_position, 110.0)
				mode = "hunt"
				_refresh_buttons()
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
		if is_instance_valid(m) and not m.is_boss and m.global_position.distance_to(player.global_position) > lim:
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
			_boss_win(m.global_position)
		return
	if mode == "victory":
		return
	_drop_kill(m)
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
## [보스 도전]: 일반 몬스터를 걷어내고 WARNING! + 30초 제한시간 + 스테이지 보스. 사냥 중일 때만
func challenge() -> bool:
	if mode != "hunt" or player.dead:
		return false
	mode = "boss"
	boss_left = float(_ic["boss_time"])
	_sweep_shockwave()
	_bosses.clear()
	_populate_boss(rooms[0])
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
	warning(String(_boss["name"]))
	_say_banner("WARNING!  %s" % _boss["name"], Color(1.0, 0.35, 0.3), 1.8)
	Sfx.play("door", 0.7)
	Game.add_shake(5.0)
	_refresh_buttons()
	Game.test("arena_boss_start", "%s %s 체력 %s 피해 %s 제한 %.0f초" % [_stage_code(), _boss["name"], Game.big(float(_boss["hp"])), Game.big(float(_boss["damage"])), boss_left])
	return true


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


## [보스 도전] WARNING 충격파: 주인공에게서 화면 끝까지 퍼지는 금빛 고리가 지나가며 잡몹을 펑 하고 정리한다(보상 없음)
func _sweep_shockwave() -> void:
	var at := player.global_position
	CombatFx.spawn($Fx, "ring", {"pos": at, "r0": 10, "r1": 520, "color": Color(1.6, 1.25, 0.5), "dur": 0.45, "width": 10.0})
	CombatFx.spawn($Fx, "ring", {"pos": at, "r0": 4, "r1": 380, "color": Color(1.4, 0.5, 0.4), "dur": 0.35, "width": 5.0})
	Game.add_shake(6.0, true)
	for m in _alive():
		if not m.is_boss:
			CombatFx.spawn($Fx, "ring", {"pos": m.center(), "r0": 2, "r1": 16, "color": Color(1.3, 1.1, 0.6), "dur": 0.25, "width": 2.0})
			swept += 1
	_clear_field()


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
	Game.test("arena_dead", "%s %s" % [_stage_code(), mode])
	if mode == "boss":
		_boss_fail("쓰러짐")
	mode = "revive"
	_mode_t = float(_ic["revive_time"])
	_say_banner("쓰러졌다… 곧 다시 일어납니다", Color(1.0, 0.6, 0.45), 1.4)
	_refresh_buttons()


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
		if e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_3:      # 1 대검 · 2 활 · 3 지팡이
			if Game.switch_class(Game.WEAPON_KEYS[e.physical_keycode - KEY_1]):
				Sfx.play("ui")
				player.refresh_loadout()
			else:
				Sfx.play("deny")
		elif e.physical_keycode == KEY_C:
			open_character()
		elif e.physical_keycode == KEY_B:
			challenge()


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
	_rotate_skills(delta, dist)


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


## 각성기 자동 순환: 든 무기의 우클릭이 쿨타임이면, 우선순위(대검 하보크 쇼크 → 지팡이 아케인 메테오 → 활 피어싱 스톰)에서
## 지금 쓸 수 있는 다른 무기로 바꿔 든다(시전이 끝난 뒤에만: 남은 충격파·유성이 끊기지 않게). 실제 시전은 Player가 적이 가까우면 한다
func _rotate_skills(delta: float, dist: float) -> void:
	_cast_wait -= delta
	if player.skill_casts != _last_casts:
		_last_casts = player.skill_casts
		_cast_wait = 0.9
		rot_log.append(String(Game.skill_def()["name"]))
		if rot_log.size() > 12:
			rot_log.pop_front()
	if _cast_wait > 0.0 or player._skill_lock > 0.0 or player._armor_t > 0.0 or player.skill_charges > 0 or dist > 260.0:
		return
	for cls in _ic["skill_priority"]:
		if cls != Game.weapon_class and player.skill_ready(String(cls)) and Game.switch_class(String(cls), false):
			player.refresh_loadout()
			rotations += 1
			if player.weapon_spr.texture == Game.weapon_icon() and player.pivot.visible:
				rot_visual += 1      # 손에 든 무기 그림도 그 자리에서 바뀌었다
			_cast_wait = 0.25
			Game.test("auto_rotate", "%s → %s" % [cls, Game.skill_def()["name"]])
			return


# ---------------------------------------------------------------- 자가 검사(--arenatest, --geartest의 마지막)
func _check(name: String, ok: bool, detail := "") -> void:
	print("TEST check %s %s %s" % ["PASS" if ok else "FAIL", name, detail])


func _wait_s(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _arena_selftest() -> void:
	await _wait_s(0.5)
	print("TEST arena selftest start %s" % _stage_code())
	# ⓪ 큰 숫자 표기
	var fmt := [Game.big(1250), Game.big(12500), Game.big(3450000), Game.big(1.2e9), Game.big(4.5e12)]
	_check("big_number_format", fmt == ["1,250", "12.5K", "3.45M", "1.20B", "4.50T"], " → ".join(fmt))
	# ④ 펫: 5종을 다 가져도 동행은 최대 2마리(지상 1 + 공중 1 자동), 나머지는 보유 패시브로만
	for id in Game.combat["pets"]["order"]:
		Game.unlock_pet(String(id))
	Game.pet_team = []
	await _wait_s(1.2)
	var owned := Game.pets_owned.size()
	var kinds: Array = pets.map(func(q) -> String: return q.kind)
	var air_n := kinds.filter(func(k) -> bool: return ["fairy", "drake_red", "drake_blue"].has(k)).size()
	_check("pet_team_two", owned == 5 and pets.size() == 2 and kinds == Game.pet_team_list() and air_n == 1 and pets.all(func(q) -> bool: return q.visible and q.dungeon == self),
		"보유 %d · 동행 %s" % [owned, ",".join(kinds)])
	var team0: Array = Game.pet_team_list()
	var third := "drake_blue" if not team0.has("drake_blue") else "drake_red"
	Game.toggle_team(third)
	var team1: Array = Game.pet_team_list()
	await _wait_s(1.2)
	_check("pet_team_swap", team1.size() == 2 and team1.has(third) and not team1.has(team0[0]) and pets.map(func(q) -> String: return q.kind) == team1,
		"%s + %s → %s" % [",".join(team0), third, ",".join(team1)])
	# 보유 패시브: 쉬고 있는 펫의 레벨을 올려도 공격력·체력·골드가 오른다
	var resting := ""
	for id in Game.combat["pets"]["order"]:
		if not team1.has(id):
			resting = id
			break
	var lv_r := int(Game.pets_owned[resting])
	Game.pets_owned[resting] = 1
	var a_c0 := Game.attack()
	var hp_c0 := Game.max_hp()
	var col0 := Game.pet_collection("atk")
	Game.pets_owned[resting] = 5
	var col1 := Game.pet_collection("atk")
	_check("pet_collection_passive", col1 > col0 and is_equal_approx(Game.attack() / a_c0, (1.0 + col1) / (1.0 + col0)) and Game.max_hp() > hp_c0 and Game.pet_collection("gold") > 0.0,
		"쉬는 %s Lv.1→5(원래 %d): 공격 +%d%% → +%d%% · 골드 +%d%%" % [resting, lv_r, int(round(col0 * 100)), int(round(col1 * 100)), int(round(Game.pet_collection("gold") * 100))])
	var spread := 0.0
	for q in pets:
		spread = maxf(spread, q.home().distance_to(player.global_position))
	var homes: Dictionary = {}
	for q in pets:
		homes[str(Vector2i(q.home().round()))] = true
	_check("pet_formation", homes.size() == pets.size() and spread < 80.0, "자리 %d곳 · 최대 %.0fpx" % [homes.size(), spread])
	# ① 자동 전투: 웨이브가 몰려오고, 손을 대지 않아도 이동·기본 공격으로 처치가 쌓인다
	var p0 := player.global_position
	var k0 := int(Game.run["kills"])
	await _wait_s(6.0)
	var moved := player.global_position.distance_to(p0)
	_check("wave_spawn", Game.test_count.get("wave_spawn", 0) >= 3 and _alive().size() > 0, "웨이브 %d회 · 살아 있는 적 %d" % [int(Game.test_count.get("wave_spawn", 0)), _alive().size()])
	_check("auto_move_attack", moved > 40.0 and int(Game.run["kills"]) > k0 and player.auto_battle, "이동 %.0fpx · 처치 %d" % [moved, int(Game.run["kills"]) - k0])
	# ② 화면 밖 360도 스폰: 새로 나온 적은 화면(반경 ~360) 밖에서, 사방에서
	for i in 12:      # 몇 번 더 불러 방향 표본을 모은다(상한에 막히지 않게 잠깐 비운다)
		_wave_t = 0.0
		var keep := _alive()
		for m in keep:
			if not m.is_boss:
				m.queue_free()
		await get_tree().process_frame
		_waves(0.0)
	_check("spawn_offscreen_360", spawn_min >= 330.0 and spawn_quads.size() == 4, "가장 가까운 스폰 %.0fpx(화면 밖) · 방향 %d/4" % [spawn_min, spawn_quads.size()])
	# ③ 무한 지속 스킬 3종: 회전검이 베고, 역장이 0.25초마다 지지고 느리게 하고, 드론이 쏘아 맞힌다
	var bh0 := skills.blade_hits
	var bprobe := spawn(String(st.get("enemy_pool", st.get("enemies", []))[0]), player.global_position, rooms[0], false)
	bprobe.max_hp = 1.0e9
	bprobe.hp = bprobe.max_hp
	var b_end := Time.get_ticks_msec() + 500
	while Time.get_ticks_msec() < b_end and skills.blade_hits == bh0:      # 공전하는 검 자리에 세워 두면 베인다
		if is_instance_valid(bprobe):
			bprobe.global_position = skills.blade_positions()[0] + Vector2(0, 12)
		await get_tree().process_frame
	if is_instance_valid(bprobe):
		bprobe.queue_free()
	_check("skill_blades", skills.blade_hits > bh0 and skills.blade_positions().size() == Game.skill_blades() and Game.skill_blades() == 2,
		"검 %d자루 · 벤 횟수 %d" % [Game.skill_blades(), skills.blade_hits])
	_check("skill_field", skills.field_ticks >= 20, "6.0초에 %d틱(0.25초마다)" % skills.field_ticks)
	_check("skill_drone", skills.drone_shots > 5 and skills.drone_hits > 0 and skills.lasers >= 1, "발사 %d · 명중 %d · 레이저 %d" % [skills.drone_shots, skills.drone_hits, skills.lasers])
	# 역장 안으로 끌어온 적은 0.25초 안에 느려지고 전격을 맞는다
	var probe := spawn(String(st.get("enemy_pool", st.get("enemies", []))[0]), player.global_position + Vector2(Game.skill_field_radius() * 0.5, 0), rooms[0], false)
	probe.max_hp = 1.0e9
	probe.hp = probe.max_hp
	var ph0 := probe.hp
	var slowed := false
	var t_end := Time.get_ticks_msec() + 450
	while Time.get_ticks_msec() < t_end:      # 0.45초 동안 역장 안에 붙잡아 두고(회전검에 밀려 나가지 않게) 느려지는지
		await get_tree().process_frame
		if is_instance_valid(probe):
			probe.global_position = player.global_position + Vector2(Game.skill_field_radius() * 0.5, 0)
			slowed = slowed or probe.statuses.has("slow")
	var zapped: bool = is_instance_valid(probe) and probe.hp < ph0
	_check("skill_field_slow", slowed and zapped, "역장 안 적: 느려짐 %s · 전격 %s" % [str(slowed), str(zapped)])
	if is_instance_valid(probe):
		probe.queue_free()
	var bl0 := Game.skill_blades()
	Game.upgrades["blade"] = 24
	var bl1 := Game.skill_blades()
	Game.upgrades["blade"] = 200
	var bl_max := Game.skill_blades()
	var awake := Game.skill_blade_awake() and is_equal_approx(Game.skill_blade_spin(), float(Game.skill_cfg("blade")["spin"][2]))
	Game.upgrades["blade"] = 0
	_check("skill_blade_growth", bl0 == 2 and bl1 == 6 and bl_max == 6 and awake, "%d → %d → 최대 %d자루 · 각성 %s" % [bl0, bl1, bl_max, str(awake)])
	var sm0 := Game.skill_mult("field")
	Game.upgrades["field"] = 10
	_check("skill_upgrade_card", Game.skill_mult("field") > sm0 and upbar.cards.size() == 8 and upbar.cards.has("drone"), "역장 ×%.2f → ×%.2f · 카드 %d장" % [sm0, Game.skill_mult("field"), upbar.cards.size()])
	Game.upgrades["field"] = 0
	# ① 무기 파지: 달리는 중에도·대시 중에도 무기를 쥐고 있다
	var run_frames := 0
	var run_held := 0
	for i in 60:
		await get_tree().process_frame
		if player._moving:
			run_frames += 1
			if player.pivot.visible:
				run_held += 1
	var held_run: bool = run_frames > 0 and run_held == run_frames
	player._dash_t = 0.1
	await get_tree().physics_frame
	await get_tree().process_frame
	var held_dash: bool = player.pivot.visible
	_check("weapon_always_held", held_run and held_dash and player.weapon_spr.texture == Game.weapon_icon(), "달리는 %d프레임 중 %d 쥠 · 대시 %s · %s" % [run_frames, run_held, str(held_dash), Game.weapon_class])
	# ② 돌발 러시 + 상한 90 + 멀어진 적 재배치
	var n_rush := rush()
	await get_tree().process_frame
	var rushers := _alive().filter(func(m) -> bool: return m.has_meta("rush"))
	_check("rush_event", n_rush >= 1 and rushes >= 1 and rushers.size() > 0 and rushers.all(func(m) -> bool: return m.speed > 60.0) and _alive().size() <= int(_ic["max_alive"]),
		"러시 %d마리 · 살아 있는 적 %d" % [n_rush, _alive().size()])
	for i in 4:
		rush()
	for i in 20:
		_wave_t = 0.0
		_waves(0.0)
	await get_tree().process_frame
	_check("spawn_cap_90", _alive().size() <= int(_ic["max_alive"]) and max_seen <= int(_ic["max_alive"]) and max_seen >= 60,
		"러시 5번 + 웨이브 20번 → 최대 %d마리 (상한 %d)" % [max_seen, int(_ic["max_alive"])])
	# 프레임 방어: 90마리가 살아 있는 동안 한 프레임 처리 시간(창 없는 헤드리스라 그림 그리기는 빠진 스크립트·물리 비용)
	var t_us := Time.get_ticks_usec()
	var fr := 0
	var worst := 0.0
	var last := t_us
	while fr < 60:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		fr += 1
	var avg_ms := (Time.get_ticks_usec() - t_us) / 1000.0 / fr
	_check("perf_90_enemies", avg_ms < 16.6, "적 %d마리 · 평균 %.1fms/프레임 · 최악 %.1fms (60FPS = 16.6ms)" % [_alive().size(), avg_ms, worst])
	var far_m: Monster = null
	for m in _alive():
		if not m.is_boss:
			far_m = m
			break
	var rc0 := recycled
	if far_m != null:
		far_m.global_position = player.global_position + Vector2(900, 0)
	await _wait_s(0.6)
	_check("far_recycle", far_m != null and recycled > rc0 and far_m.global_position.distance_to(player.global_position) < float(_ic["recycle_dist"]),
		"재배치 %d마리 · 지금 거리 %.0f" % [recycled - rc0, far_m.global_position.distance_to(player.global_position) if far_m != null else -1.0])
	_check("auto_calm_fx", Game.calm_fx and player.ai_on(), "역경직·흔들림 감쇠 %s" % str(Game.calm_fx))
	# 각성기 순환: 3직업 전직 상태에서 쿨타임마다 무기를 바꿔 가며 시전
	Game.cheat["god"] = true
	Game.cheat["no_cd"] = false      # 쿨타임 0 치트가 남아 있으면 바꿀 이유가 없어 순환하지 않는다
	Game.rune_form = ""
	for cls in Game.WEAPON_KEYS:      # 앞선 검사(일괄 분해 등)로 빠진 계열 무기가 있으면 채운다
		var has_cls := false
		for it in Game.inventory:
			if it["slot"] == "weapon" and it["cls"] == cls:
				has_cls = true
		if not has_cls:
			Game.add_item("weapon", "common", cls)
	var adv0 := Game.advanced
	Game.advanced = true
	player.refresh_loadout()
	var casts0: int = player.skill_casts
	var rot0 := rotations
	rot_log.clear()
	await _wait_s(9.0)
	var names: Dictionary = {}
	for nm in rot_log:
		names[nm] = true
	_check("auto_skill_rotation", player.skill_casts - casts0 >= 3 and rotations > rot0 and names.size() >= 3,
		"시전 %d · 무기 전환 %d · 쓴 각성기 %s" % [player.skill_casts - casts0, rotations - rot0, ",".join(names.keys())])
	_check("rotate_weapon_visual", rot_visual >= rotations - rot0 and rotations > rot0, "전환 %d번 모두 손의 무기 그림 즉시 교체 (%d)" % [rotations - rot0, rot_visual])
	# ① 활 장전 프레임: 쏠 때마다 시위가 풀리고(0) 다음 발까지 화살을 걸어 끝까지 당긴다(1). 지팡이는 구슬이 빛난다
	Game.cheat["no_cd"] = true      # 각성기로 바꾸지 않고 활만 쏘게
	Game.switch_class("bow", false)
	player.refresh_loadout()
	var full0: int = player.bow_full
	var rel0: int = player.bow_release
	var dmin := 1.0
	var dmax := 0.0
	rush()
	var bow_end := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < bow_end:
		player.res = player._res_max()      # 화살이 떨어져 재장전하느라 못 쏘는 일이 없게
		await get_tree().process_frame
		if player._since_attack < 1.0:
			dmin = minf(dmin, player.bow_draw)
			dmax = maxf(dmax, player.bow_draw)
	_check("bow_draw_frames", player._rig.visible and player.bow_full > full0 and player.bow_release > rel0 and dmin < 0.2 and dmax > 0.95,
		"장전(끝까지 당김) %d번 · 발사(시위 풀림) %d번 · 당김 %.2f~%.2f" % [player.bow_full - full0, player.bow_release - rel0, dmin, dmax])
	Game.switch_class("staff", false)
	player.refresh_loadout()
	await _wait_s(0.5)
	_check("staff_orb_glow", player._orb.visible and not player._rig.visible and player.staff_glow > 0.25, "구슬 밝기 %.2f" % player.staff_glow)
	Game.cheat["no_cd"] = false
	# 수동 입력 우선권: 방향키 → 1.5초 동안 자동이 멈추고, 손을 떼면 돌아온다
	Input.action_press("move_left")
	await _wait_s(0.3)
	var manual_on: bool = not player.ai_on() and player.manual_t > 1.0
	var px := player.global_position.x
	await _wait_s(0.3)
	var went_left: bool = player.global_position.x < px - 10.0
	Input.action_release("move_left")
	await _wait_s(0.8)
	var still_manual: bool = not player.ai_on()
	await _wait_s(1.0)
	_check("manual_override", manual_on and went_left and still_manual and player.ai_on() and Game.calm_fx,
		"수동 %s · 왼쪽 이동 %s · 0.8초 뒤 수동 유지 %s · 1.8초 뒤 자동 복귀 %s" % [str(manual_on), str(went_left), str(still_manual), str(player.ai_on())])
	# 자석 루팅: 멀리 떨어뜨린 골드·주문서·장비가 0.8초 뒤 날아와 들어온다
	var g0 := Game.gold
	var inv0 := Game.inventory.size()
	var sc0 := int(Game.materials.get("scroll_normal", 0))
	var far := player.global_position + Vector2(260, 0)
	_drop(far, {"kind": "gold", "amount": 5})
	_drop_scroll(far, "scroll_normal")
	var gear_it := Game.make_drop_item("rare", 1)
	_drop_item(far + Vector2(0, 30), gear_it)
	await _wait_s(0.6)
	var early := not Game.inventory.has(gear_it)
	for i in 20:      # 0.8초 뒤부터 날아온다. 역경직으로 시간이 늘어질 수 있어 최대 4초까지 기다린다
		await _wait_s(0.2)
		if Game.inventory.has(gear_it) and int(Game.materials.get("scroll_normal", 0)) > sc0:
			break
	_check("magnet_loot", early and Game.gold > g0 and Game.inventory.has(gear_it) and int(Game.materials.get("scroll_normal", 0)) >= sc0 + 1,
		"골드 +%d · 장비 +%d · 주문서 +%d (0.6초엔 아직 %s)" % [Game.gold - g0, Game.inventory.size() - inv0, int(Game.materials.get("scroll_normal", 0)) - sc0, str(early)])
	# ③ 골드 업그레이드 x1 / x10 / MAX, 곱연산, 치명타 넘침
	var save_up: Dictionary = Game.upgrades.duplicate()
	var save_gold := Game.gold
	Game.upgrades = {"atk": 0, "aspd": 0, "crit": 0, "critdmg": 0, "hp": 0, "blade": 0, "field": 0, "drone": 0}
	var atk0 := Game.attack()
	Game.gold = 1000000
	Game.buy_mode = 1
	var b1: int = upbar.buy("atk")
	Game.buy_mode = 10
	var b10: int = upbar.buy("atk")
	var gold_before_max := Game.gold
	Game.buy_mode = 0
	var bmax: int = upbar.buy("atk")
	var cost_ok := Game.gold >= 0 and Game.gold < Game.upg_cost("atk")
	var mult := Game.upg_value("atk")
	_check("upgrade_buy_modes", b1 == 1 and b10 == 10 and bmax > 10 and cost_ok and gold_before_max > Game.gold,
		"x1 %d · x10 %d · MAX %d → Lv.%d 남은 골드 %s (다음 %s)" % [b1, b10, bmax, Game.upg_level("atk"), Game.big(Game.gold), Game.big(Game.upg_cost("atk"))])
	_check("upgrade_attack_mult", is_equal_approx(Game.attack() / atk0, mult) and mult > 5.0, "공격 ×%.2f (카드 ×%.2f)" % [Game.attack() / atk0, mult])
	var w0 := Game.weapon_enhance
	Game.weapon_enhance = 0
	var with0 := Game.attack()
	Game.weapon_enhance = 15
	var with15 := Game.attack()
	Game.weapon_enhance = w0
	_check("upgrade_multiplies_enhance", with15 > with0 and is_equal_approx(with15 / with0, pow(float(Game.combat["player_progression"]["enhancement"]["mult_per_step"]), 15)),
		"+0 → +15 강화 ×%.2f (성장 카드 ×%.2f와 곱연산)" % [with15 / with0, mult])
	Game.gold = 9000000000000
	Game.buy_mode = 0
	upbar.buy("crit")
	_check("crit_cap_overflow", is_equal_approx(Game.crit_chance(), 1.0) and Game.crit_overflow() > 0.0 and Game.crit_mult() > 1.5 + Game.crit_overflow() * 0.99,
		"치명 %d%% · 넘친 %d%% → 치명 배율 ×%.2f" % [int(Game.crit_chance() * 100.0), int(Game.crit_overflow() * 100.0), Game.crit_mult()])
	var cm0 := Game.crit_mult()
	Game.buy_mode = 10
	upbar.buy("critdmg")
	_check("crit_damage_upgrade", Game.crit_mult() > cm0 + 0.45, "×%.2f → ×%.2f" % [cm0, Game.crit_mult()])
	var hp0 := Game.max_hp()
	var as0: float = player._attack_speed()
	var cd0 := Game.skill_cooldown()
	upbar.buy("hp")
	upbar.buy("aspd")
	_check("hp_regen_aspd_upgrade", Game.max_hp() > hp0 and Game.upg_regen() > 0.0 and player._attack_speed() > as0 and Game.skill_cooldown() < cd0,
		"체력 %s→%s 재생 %.1f%%/초 · 공속 %.2f→%.2f · 쿨 %.2f→%.2f" % [Game.big(hp0), Game.big(Game.max_hp()), Game.upg_regen() * 100.0, as0, player._attack_speed(), cd0, Game.skill_cooldown()])
	Game.buy_mode = 0
	for i in 3:
		upbar.buy("aspd")
	_check("aspd_cap", Game.upg_maxed("aspd") and is_equal_approx(Game.upg_value("aspd"), float(Game.upg_def("aspd")["cap"])) and upbar.buy("aspd") == 0, "공속 +%d%% MAX" % int(Game.upg_value("aspd") * 100.0))
	Game.buy_mode = 1
	upbar.cycle_mode()
	var m1: String = upbar.mode_text()
	upbar.cycle_mode()
	var m2: String = upbar.mode_text()
	upbar.cycle_mode()
	_check("buy_mode_toggle", m1 == "x10" and m2 == "MAX" and upbar.mode_text() == "x1", "%s → %s → %s" % [m1, m2, upbar.mode_text()])
	Game.gold = 100
	var b0: int = upbar.buy("atk") if Game.upg_cost("atk") > 100.0 else -1
	_check("upgrade_poor", b0 == 0 and Game.gold == 100, "골드 100으로 %s짜리" % Game.big(Game.upg_cost("atk")))
	var big_gold := 4500000000000
	Game.gold = big_gold
	phud.refresh(true)
	_check("gold_hud_big", phud._gold_l.text == "4.50T", phud._gold_l.text)
	var saved := Game.to_save()
	Game.upgrades = {"atk": 1, "aspd": 1, "crit": 1, "critdmg": 1, "hp": 1, "blade": 1, "field": 1, "drone": 1}
	var stage0 := Game.arena_stage
	var run0 := Game.run
	Game.from_save(saved)
	Game.run = run0
	_check("arena_save_roundtrip", Game.upgrades == saved["arena"]["upgrades"] and Game.arena_stage == stage0 and Game.gold == big_gold, "%s · 스테이지 %d/%d · 골드 %s/%s" % [str(Game.upgrades), Game.arena_stage, stage0, str(Game.gold), str(big_gold)])
	Game.upgrades = save_up
	Game.gold = save_gold
	Game.weapon_enhance = w0
	# ④ 보스 도전: 시간 초과 → 페널티 없이 복귀 / 처치 → 다음 스테이지(앞선 검사로 강해진 주인공이 보스를 바로 잡지 않게 잠깐 약하게)
	Game.cheat["atk"] = 0.000001
	kills_stage = 5
	var started := challenge()
	await get_tree().process_frame
	var warn := int(Game.test_count.get("warning", 0)) > 0
	_check("boss_sweep", swept > 0, "WARNING 충격파로 잡몹 %d마리 정리" % swept)
	var boss_ok: bool = _bosses.size() == 1 and is_instance_valid(_bosses[0]) and _bosses[0].awake and _alive().all(func(m) -> bool: return m.is_boss or m.is_add)
	_check("boss_challenge_start", started and mode == "boss" and warn and boss_ok and is_equal_approx(boss_left, float(_ic["boss_time"])) and not challenge(),
		"%s · 제한 %.0f초 · WARNING %s" % [String(_boss.get("name", "")), boss_left, str(warn)])
	boss_left = 0.05
	await _wait_s(0.3)
	_check("boss_timeout_fail", mode == "hunt" and fails == 1 and _bosses.is_empty() and Game.arena_stage == stage0 and kills_stage == 0 and not player.dead,
		"실패 후 %s 스테이지 %s" % [mode, Game.arena_code()])
	# 보스 자동 도전: 게이지가 차면 저절로
	Game.auto_boss = true
	kills_stage = need
	await _wait_s(0.2)
	_check("auto_boss_challenge", mode == "boss", "게이지 가득 + 자동 → %s" % mode)
	Game.auto_boss = false
	# F1 관리자: 스테이지 보스 즉시 소환은 이미 보스전이면 무시 / 업그레이드 +100 / 스테이지 이동
	var ad: AdminPanel = Game.toggle_admin()
	var dup := ad.summon_stage_boss()
	var lv0 := Game.upg_level("hp")
	var added := ad.upgrade_all(100)
	_check("admin_upgrade_100", added == 100 * Game.UPG_IDS.size() and Game.upg_level("hp") == lv0 + 100 and Game.skill_level("drone") >= 101,
		"%d종 +100 → 체력 Lv.%d · 드론 Lv.%d" % [Game.UPG_IDS.size(), Game.upg_level("hp"), Game.skill_level("drone")])
	_check("admin_boss_dup", dup.contains("이미"), dup)
	ad.close()
	await get_tree().process_frame
	# 처치 → 승리 연출 → 다음 스테이지
	Game.cheat["atk"] = 1000000.0
	var hit_ok := false
	for b in _bosses:
		if is_instance_valid(b):
			b.take_hit(b.max_hp * 2.0, {})
			hit_ok = true
	await _wait_s(0.4)
	_check("boss_win_advance", hit_ok and mode == "victory" and wins == 1 and Game.arena_stage == stage0 + 1 and player.forced_move == Vector2.RIGHT,
		"%s → %s · 질주 %s" % [Game.arena_code(stage0), Game.arena_code(), str(player.forced_move)])
	Game.cheat["atk"] = 1.0
	Game.cheat["god"] = false
	Game.advanced = adv0
	player.refresh_loadout()
	# 다음 장면(다음 스테이지)에서 2부를 잇는다
	Game.dev["arenatest_part"] = "2"
	Game.dev["arenatest_stage"] = str(stage0)
	Game.dev["arenatest_gold"] = str(Game.gold)


## 다음 스테이지에서: 관리자 스테이지 이동·보스 즉시 소환, 사망 → 부활, 끝
func _arena_selftest_part2() -> void:
	await _wait_s(0.6)
	var st0 := int(Game.dev.get("arenatest_stage", "0"))
	var gold_w := int(Game.dev.get("arenatest_gold", "0"))
	_check("next_stage_loaded", arena_n == st0 + 1 and Game.arena_stage == st0 + 1 and Game.gold > gold_w and mode == "hunt",
		"%s 장면 · 보상 골드 +%s" % [Game.arena_code(), Game.big(Game.gold - gold_w)])
	var ad: AdminPanel = Game.toggle_admin()
	var msg := ad.summon_stage_boss()
	_check("admin_summon_boss", mode == "boss" and msg.contains("소환"), msg)
	ad.close()
	await get_tree().process_frame
	# 사망 → 보스전 실패 + 부활(페널티 없음)
	var stage0 := Game.arena_stage
	player.take_damage(Game.max_hp() * 1000.0, {"true": true})
	if not player.dead:
		player.hp = 0.0
		player._die()
	await _wait_s(0.2)
	var failed := mode == "revive" and _bosses.is_empty()
	await _wait_s(float(_ic["revive_time"]) + 0.4)
	_check("death_revive", failed and not player.dead and player.hp >= Game.max_hp() * 0.99 and mode == "hunt" and Game.arena_stage == stage0,
		"실패→부활 %s · 체력 %s/%s" % [str(failed), Game.big(player.hp), Game.big(Game.max_hp())])
	Game.dev["arenatest_part"] = "3"
	ad = Game.toggle_admin()
	ad.goto_stage(29)


func _arena_selftest_part3() -> void:
	await _wait_s(0.6)
	_check("admin_stage_warp", arena_n == 29 and Game.arena_code() == "3-10" and ["act_boss", "final_boss"].has(String(st["boss"].get("kind", ""))) and int(st["act"]) == 3,
		"%s %s 보스 %s 체력 %s" % [Game.arena_code(), String(st.get("name", "")), String(st["boss"]["name"]), Game.big(float(st["boss"]["hp"]))])
	print("TEST arena selftest done")
	if Game.dev.has("arenatest_on"):
		Game.dev.erase("arenatest_on")
		print("TEST geartest done")
		get_tree().quit()
