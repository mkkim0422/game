extends UiPanel
## 대장간. [강화] 무기·갑옷을 +0 ~ +15까지 올린다(한 단계마다 공격력 또는 체력·방어도 ×1.12 복리).
## [룬] 스킬 룬 3슬롯(형태·부여·촉매)을 끼우고 바꾼다.
## 조작: Q 탭, W/S 고르기, Enter 강화, 룬 탭에서는 A/D로 룬 바꾸기, Esc 닫기.

const ROWS := 11
const TABS := ["강화", "스킬 룬"]
const RUNE_SLOTS := ["form", "modifier", "catalyst"]

var tab := 0
var sel := 0
var _scroll := 0
var _tab_btns: Array = []
var _body: Control
var _msg := ""
var _msg_color := Color.WHITE


func build() -> void:
	box(Rect2(8, 8, 624, 344))
	text(root, "대장간", Vector2(16, 14), Game.GOLD)
	for i in TABS.size():
		_tab_btns.append(button(root, TABS[i], Rect2(70 + i * 104, 12, 98, 20), set_tab.bind(i)))
	_body = Control.new()
	root.add_child(_body)
	text(root, "Q 탭  W/S 고르기  Enter 강화  A/D 룬 바꾸기  Esc 닫기", Vector2(16, 334), Color(1, 1, 1, 0.55))


func set_tab(i: int) -> void:
	tab = i
	sel = 0
	_scroll = 0
	_msg = ""
	Sfx.play("ui")
	refresh()


## 강화할 수 있는 장비: 장착한 것 먼저, 그다음 높은 등급 순
func items() -> Array:
	var list: Array = Game.inventory.filter(func(it) -> bool: return it["slot"] != "trinket")
	list.sort_custom(func(a, b) -> bool:
		var ka := [0 if Game.is_equipped(a) else 1, -Game.GRADES.find(a["grade"]), -int(a["enhance"]), int(a["uid"])]
		var kb := [0 if Game.is_equipped(b) else 1, -Game.GRADES.find(b["grade"]), -int(b["enhance"]), int(b["uid"])]
		return ka < kb)
	return list


func refresh() -> void:
	for i in TABS.size():
		paint(_tab_btns[i], false, i == tab)
	clear(_body)
	if tab == 0:
		_draw_enhance()
	else:
		_draw_runes()


func _row(i: int, y: float, width: float, on_press: Callable) -> Button:
	var b := Button.new()
	b.position = Vector2(14, y)
	b.size = Vector2(width, 23)
	b.focus_mode = Control.FOCUS_NONE
	var st := Game.panel_style(Game.GOLD if i == sel else Color(0, 0, 0, 0), Color(0.2, 0.16, 0.08, 0.95) if i == sel else Color(0.07, 0.07, 0.11, 0.6))
	st.set_content_margin_all(0)
	for state in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, st)
	b.pressed.connect(on_press)
	_body.add_child(b)
	return b


func _pick(i: int) -> void:
	sel = i
	_msg = ""
	Sfx.play("ui")
	refresh()


func _draw_enhance() -> void:
	var list := items()
	sel = clampi(sel, 0, maxi(0, list.size() - 1))
	_scroll = clampi(_scroll, maxi(0, sel - ROWS + 1), sel)
	for row in mini(ROWS, list.size() - _scroll):
		var i := _scroll + row
		var it: Dictionary = list[i]
		var b := _row(i, 40.0 + row * 24.0, 300.0, _pick.bind(i))
		icon(b, Game.item_icon(it), Vector2(3, 1), 20)
		text(b, Game.item_name(it), Vector2(28, 3), Game.GRADE_COLOR[it["grade"]], 206)
		if Game.is_equipped(it):
			text(b, "장착 중", Vector2(236, 3), Game.GOLD, 60, HORIZONTAL_ALIGNMENT_RIGHT)
	if list.is_empty():
		return
	var it2: Dictionary = list[sel]
	var x := 328.0
	var step := int(it2["enhance"])
	var mult := float(Game.combat["player_progression"]["enhancement"]["mult_per_step"])
	icon(_body, Game.item_icon(it2), Vector2(x, 40), 32)
	text(_body, Game.item_name(it2), Vector2(x + 40, 42), Game.GRADE_COLOR[it2["grade"]], 256)
	var what := "공격력" if it2["slot"] == "weapon" else "최대 체력·방어도"
	text(_body, "한 단계마다 %s ×%.2f (복리)" % [what, mult], Vector2(x + 40, 58), Color(0.7, 0.72, 0.8), 256)
	# 강화 단계 눈금 15칸
	for i in Game.enhance_max():
		var pip := ColorRect.new()
		pip.position = Vector2(x + i * 19.5, 86)
		pip.size = Vector2(17, 8)
		pip.color = Color(1.0, 0.8, 0.25) if i < step else Color(0.2, 0.2, 0.26)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(pip)
	if step >= Game.enhance_max():
		text(_body, "+%d — 최대 강화입니다." % step, Vector2(x, 104), Game.GOLD)
	else:
		text(_body, "+%d  →  +%d" % [step, step + 1], Vector2(x, 104), Game.GOLD)
		text(_body, "%s 배율  ×%.2f  →  ×%.2f" % [what, pow(mult, step), pow(mult, step + 1)], Vector2(x, 122), Color.WHITE)
		if Game.is_equipped(it2):
			var now := Game.combat_power()
			it2["enhance"] = step + 1
			Game.apply_equipped()
			var after := Game.combat_power()
			it2["enhance"] = step
			Game.apply_equipped()
			text(_body, "전투력  %d  →  %d  (+%d)" % [now, after, after - now], Vector2(x, 140), Color(0.5, 1.0, 0.55))
		else:
			text(_body, "장착하지 않은 장비입니다.", Vector2(x, 140), Color(0.7, 0.7, 0.78))
		var cost := Game.enhance_cost(it2)
		text(_body, "필요 재료", Vector2(x, 166), Color(1, 0.9, 0.5))
		var y := 184.0
		for k in cost:
			var have: int = Game.gold if k == "gold" else int(Game.materials.get(k, 0))
			var ok := have >= int(cost[k])
			if k != "gold":
				icon(_body, Game.material_icon(k), Vector2(x, y - 1), 16)
			text(_body, "%s %d   (보유 %d)" % ["골드" if k == "gold" else Game.material_name(k), int(cost[k]), have], Vector2(x + 20, y),
				Color.WHITE if ok else Color(1, 0.45, 0.45))
			y += 18.0
		var b2 := button(_body, "강화 (Enter)" if Game.can_enhance(it2) else "재료 부족", Rect2(x, 250, 296, 26), enhance_selected, Game.can_enhance(it2))
		b2.disabled = not Game.can_enhance(it2)
	if _msg != "":
		text(_body, _msg, Vector2(x, 286), _msg_color, 296)


func enhance_selected() -> bool:
	var list := items()
	if tab != 0 or list.is_empty():
		return false
	var it: Dictionary = list[sel]
	if not Game.enhance(int(it["uid"])):
		Sfx.play("deny")
		_msg = "강화할 수 없습니다 — 재료가 모자라거나 최대 단계입니다."
		_msg_color = Color(1, 0.5, 0.45)
		refresh()
		return false
	Sfx.play("anvil")
	Game.add_shake(3.0)
	_msg = "강화 성공!  %s" % Game.item_name(it)
	_msg_color = Color(0.5, 1.0, 0.55)
	sel = items().find(it)
	refresh()
	return true


# ---------------------------------------------------------------- 룬
func _rune_value(slot: String) -> String:
	return {"form": Game.rune_form, "modifier": Game.rune_modifier, "catalyst": Game.rune_catalyst}[slot]


func _draw_runes() -> void:
	sel = clampi(sel, 0, 2)
	var slots: Dictionary = Game.combat["skill_runes"]["slots"]
	text(_body, "지금 무기: %s — 우클릭 스킬 '%s'" % [Game.weapon()["name"], Game.skill_def()["name"]], Vector2(16, 40), Color(0.55, 0.9, 1.0), 600)
	for i in 3:
		var slot: String = RUNE_SLOTS[i]
		var y := 64.0 + i * 82.0
		var on := i == sel
		box(Rect2(14, y, 612, 76), Game.GOLD if on else Color(0.3, 0.3, 0.38), Color(0.2, 0.16, 0.08, 0.95) if on else Color(0.07, 0.07, 0.11, 0.8), _body)
		var hit := _row(-1, y, 612.0, _pick.bind(i))
		hit.size = Vector2(612, 76)
		hit.modulate.a = 0.0
		text(_body, "%d슬롯 · %s" % [i + 1, slots[slot]["name"]], Vector2(24, y + 6), Game.GOLD)
		if not Game.rune_slot_open(slot):
			text(_body, "잠김 — %s 클리어 후 열립니다" % slots[slot]["unlocked_at"], Vector2(24, y + 28), Color(1, 0.55, 0.5))
			continue
		var choices := Game.rune_choices(slot)
		var cur := Game._find(choices, _rune_value(slot))
		button(_body, "<", Rect2(180, y + 4, 22, 20), _cycle.bind(i, -1))
		text(_body, cur.get("name", "없음"), Vector2(206, y + 6), Color(0.85, 0.6, 1.0) if not cur.is_empty() else Color(0.7, 0.7, 0.78), 250, HORIZONTAL_ALIGNMENT_CENTER)
		button(_body, ">", Rect2(460, y + 4, 22, 20), _cycle.bind(i, 1))
		text(_body, "선택지 %d개" % choices.size(), Vector2(490, y + 6), Color(0.7, 0.72, 0.8), 126, HORIZONTAL_ALIGNMENT_RIGHT)
		var desc := text(_body, cur.get("effect", "끼운 룬이 없습니다." if not choices.is_empty() else "보유한 룬이 없습니다 — 중간 보스 첫 클리어 보상으로 얻습니다."),
			Vector2(24, y + 30), Color(0.9, 0.9, 0.95))
		desc.size = Vector2(592, 40)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _cycle(i: int, dir: int) -> void:
	sel = i
	var slot: String = RUNE_SLOTS[i]
	if not Game.rune_slot_open(slot):
		Sfx.play("deny")
		return
	var ids: Array = [""]
	for r in Game.rune_choices(slot):
		ids.append(r["id"])
	var next: String = ids[posmod(ids.find(_rune_value(slot)) + dir, ids.size())]
	match slot:
		"form":
			Game.rune_form = next
		"modifier":
			Game.rune_modifier = next
		"catalyst":
			Game.rune_catalyst = next
	Sfx.play("ui" if ids.size() > 1 else "deny")
	Game.test("rune", "%s = %s" % [slot, next])
	Save.save()
	refresh()


func on_key(e: InputEvent) -> bool:
	if key(e, [KEY_Q]):
		set_tab((tab + 1) % TABS.size())
	elif e.is_action_pressed("move_down"):
		sel += 1
		_msg = ""
		refresh()
	elif e.is_action_pressed("move_up"):
		sel = maxi(0, sel - 1)
		_msg = ""
		refresh()
	elif tab == 1 and e.is_action_pressed("move_left"):
		_cycle(sel, -1)
	elif tab == 1 and e.is_action_pressed("move_right"):
		_cycle(sel, 1)
	elif key(e, [KEY_ENTER, KEY_KP_ENTER]) or e.is_action_pressed("interact"):
		if tab == 0:
			enhance_selected()
		else:
			_cycle(sel, 1)
	else:
		return false
	return true
