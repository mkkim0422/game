class_name CharacterUI
extends UiPanel
## 캐릭터 창(C). 두 탭:
##   스탯 — 레벨업 포인트를 힘·민첩·체력·지혜에 +1씩 찍는다(1~4 키 또는 버튼). 초기화하면 모두 돌려받는다
##   펫   — 가진 수호 펫 중 하나를 데리고 다니고(Enter), 골드(G)나 부서진 에테르 결정(F)을 먹여 레벨을 올린다
## Q 탭 바꾸기 · W/S 펫 고르기 · Esc/C 닫기. 마을과 던전 모두에서 열린다(던전에서는 여는 동안 시간이 멈춘다)

const STAT_IDS := ["str", "agi", "vit", "wis"]

var tab := 0
var sel := 0          # 펫 탭에서 고른 줄
var _body: Control
var _tab_b: Array = []


func build() -> void:
	box(Rect2(60, 20, 520, 320))
	text(root, "캐릭터 — %s  Lv.%d" % [Game.class_title(), Game.level], Vector2(74, 28), Game.GOLD)
	text(root, "Q 탭 · Esc 닫기", Vector2(380, 28), Color(1, 1, 1, 0.6), 186, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 2:
		var b := button(root, ["스탯", "수호 펫"][i], Rect2(74 + i * 84, 46, 80, 18), func() -> void: set_tab(i))
		_tab_b.append(b)
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_body)


func set_tab(i: int) -> void:
	tab = i
	Sfx.play("ui")
	refresh()


func refresh() -> void:
	for i in _tab_b.size():
		paint(_tab_b[i], false, i == tab)
	clear(_body)
	if tab == 0:
		_stats_page()
	else:
		_pets_page()


# ---------------------------------------------------------------- 스탯
func _stats_page() -> void:
	var cfg: Dictionary = Game.stat_cfg()
	text(_body, "남은 포인트  %d" % Game.stat_points, Vector2(74, 72), Game.GOLD if Game.stat_points > 0 else Color.WHITE)
	text(_body, "레벨마다 %d점 · 1~4 키로 +1" % int(cfg["points_per_level"]), Vector2(300, 72), Color(1, 1, 1, 0.55), 266, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in STAT_IDS.size():
		var id: String = STAT_IDS[i]
		var d: Dictionary = cfg["defs"][id]
		var y := 92 + i * 46
		box(Rect2(70, y, 500, 42), Color(0.36, 0.37, 0.46), Color(0.05, 0.05, 0.09, 0.9), _body)
		text(_body, "%d  %s (%s)" % [i + 1, d["name"], d["sub"]], Vector2(80, y + 4), Color.WHITE)
		text(_body, "%d" % int(Game.stats[id]), Vector2(220, y + 4), Game.GOLD, 40, HORIZONTAL_ALIGNMENT_RIGHT)
		text(_body, d["desc"], Vector2(80, y + 22), Color(0.75, 0.85, 1.0), 400)
		var b := button(_body, "+1", Rect2(520, y + 10, 40, 20), func() -> void: add_stat(id), true)
		b.disabled = Game.stat_points <= 0
	var y2 := 280
	text(_body, _summary(), Vector2(74, y2), Color(0.8, 0.95, 0.8), 380)
	var r := button(_body, "초기화 (R)", Rect2(470, y2 + 22, 96, 20), reset_stats)
	r.disabled = Game.stat_spent() <= 0
	text(_body, "전투력 %s" % PlayerHud.commas(Game.combat_power()), Vector2(74, y2 + 24), Game.GOLD)


func _summary() -> String:
	return "공격 +%d%%  공속 +%.1f%%  치명 +%.1f%%  이속 +%.1f%%  HP +%d  방어 +%.1f  스킬 +%d%%  마나 +%d" % [
		int(round(Game.stat("attack_pct") * 100)), Game.stat("attack_speed") * 100, Game.stat("crit_chance") * 100,
		Game.stat("move_speed") * 100, int(Game.stat("max_hp")), Game.stat("armor"), int(round(Game.stat("skill_damage") * 100)), int(Game.stat("max_mana"))]


func add_stat(id: String) -> void:
	if Game.stat_add(id):
		Sfx.play("coin", 1.4)
		Save.save()
	else:
		Sfx.play("deny")
	refresh()


func reset_stats() -> void:
	if Game.stat_reset() > 0:
		Sfx.play("bless", 1.2)
		Save.save()
	refresh()


# ---------------------------------------------------------------- 펫
func _pets_page() -> void:
	var order: Array = Game.combat["pets"]["order"]
	sel = clampi(sel, 0, order.size() - 1)
	var team := Game.pet_team_list()
	text(_body, "동행 %d/%d: %s · 보유 패시브 공격 +%d%% 체력 +%d%% 골드 +%d%%" % [team.size(), Game.pet_team_max(), ", ".join(team.map(func(i) -> String: return String(Game.pet_def(i)["name"]))) if not team.is_empty() else "없음",
		int(round(Game.pet_collection("atk") * 100.0)), int(round(Game.pet_collection("hp") * 100.0)), int(round(Game.pet_collection("gold") * 100.0))], Vector2(74, 72), Game.GOLD, 300)
	text(_body, "골드 %s · 부서진 결정 %d" % [PlayerHud.commas(Game.gold), int(Game.materials.get("broken_crystal", 0))], Vector2(300, 72), Color(1, 1, 1, 0.7), 266, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in order.size():
		var id: String = order[i]
		var d: Dictionary = Game.pet_def(id)
		var own := Game.pets_owned.has(id)
		var y := 90 + i * 40
		var border := Game.GOLD if i == sel else Color(0.36, 0.37, 0.46)
		box(Rect2(70, y, 500, 37), border, Color(0.05, 0.05, 0.09, 0.9), _body)
		var ic := icon(_body, Pet.texture(id), Vector2(76, y + 4), 28.0)
		ic.modulate = Color.WHITE if own else Color(0, 0, 0, 0.6)
		var title := "%s  Lv.%d" % [d["name"], Game.pet_level(id)] if own else "??? — %s" % d["unlock_text"]
		text(_body, title + ("  [동행 중]" if team.has(id) else ""), Vector2(110, y + 2), Color.WHITE if own else Color(0.6, 0.6, 0.65))
		text(_body, "[%s] %s" % [d["type_name"], d["desc"]], Vector2(110, y + 19), Color(0.75, 0.85, 1.0) if own else Color(0.5, 0.5, 0.55), 280)
		if own:
			var go := button(_body, "동행" if not team.has(id) else "쉬게", Rect2(396, y + 9, 40, 20), func() -> void: take_pet(id))
			paint(go, false, team.has(id))
			var cg := Game.pet_feed_cost(id, "gold")
			var cc := Game.pet_feed_cost(id, "crystal")
			if cg < 0:
				text(_body, "최대 레벨", Vector2(440, y + 11), Game.GOLD, 124, HORIZONTAL_ALIGNMENT_RIGHT)
			else:
				var bg := button(_body, "%sG" % PlayerHud.commas(cg), Rect2(440, y + 9, 62, 20), func() -> void: feed(id, "gold"))
				bg.disabled = Game.gold < cg
				var bc := button(_body, "결정 %d" % cc, Rect2(506, y + 9, 58, 20), func() -> void: feed(id, "crystal"))
				bc.disabled = int(Game.materials.get("broken_crystal", 0)) < cc
	text(_body, "W/S 고르기 · Enter 동행 · G 골드 먹이 · F 결정 먹이 — 레벨마다 능력 +15%, 몸집이 커지고 빛이 난다", Vector2(74, 294), Color(1, 1, 1, 0.55), 500)


## 동행 넣기/빼기(최대 2마리 — 꽉 차면 먼저 들어온 쪽이 쉰다)
func take_pet(id: String) -> void:
	Game.toggle_team(id)
	Sfx.play("ui")
	Save.save()
	refresh()


func feed(id: String, kind: String) -> void:
	if Game.feed_pet(id, kind):
		Sfx.play("bless", 1.5)
		Game.feed.emit("%s Lv.%d!" % [Game.pet_def(id)["name"], Game.pet_level(id)], Color(1.0, 0.85, 0.45))
		Save.save()
	else:
		Sfx.play("deny")
	refresh()


func on_key(e: InputEvent) -> bool:
	if key(e, [KEY_C]):
		close()
	elif key(e, [KEY_Q]):
		set_tab(1 - tab)
	elif tab == 0 and key(e, [KEY_1, KEY_2, KEY_3, KEY_4]):
		add_stat(STAT_IDS[e.physical_keycode - KEY_1])
	elif tab == 0 and key(e, [KEY_R]):
		reset_stats()
	elif tab == 1 and (e.is_action_pressed("move_up") or e.is_action_pressed("move_down")):
		sel += -1 if e.is_action_pressed("move_up") else 1
		refresh()
	elif tab == 1:
		var id: String = Game.combat["pets"]["order"][sel]
		if not Game.pets_owned.has(id):
			return false
		if key(e, [KEY_ENTER, KEY_KP_ENTER]) or e.is_action_pressed("interact"):
			take_pet(id)
		elif key(e, [KEY_G]):
			feed(id, "gold")
		elif key(e, [KEY_F]):
			feed(id, "crystal")
		else:
			return false
	else:
		return false
	return true
