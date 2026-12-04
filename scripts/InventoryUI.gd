extends UiPanel
## 가방·장비창. 보유한 무기·갑옷·장신구를 바로 바꿔 끼우고 재료·룬·능력치·전투력을 본다.
## 조작: W/S 고르기, Enter 장착, Q 탭 바꾸기, I·Tab·Esc 닫기. 마우스 클릭도 가능(한 번 고르고 한 번 더 누르면 장착).
## 염색약 탭: 던전에서 주운 염색약이 색깔별로 쌓여 있다. Enter 머리에 사용, C 의상에 사용, X 남는 병 팔기.
## 처음 쓰는 색은 한 병을 써서 옷장에 영구 해금하고 그 자리에서 캐릭터에 입힌다.

const ROWS := 12
const TABS := ["장비", "재료 · 룬", "염색약"]

var tab := 0
var sel := 0
var _scroll := 0
var _tab_btns: Array = []
var _list: Control
var _stats: Control
var _detail: Control


func build() -> void:
	box(Rect2(8, 8, 366, 344))
	box(Rect2(380, 8, 252, 344))
	for i in TABS.size():
		_tab_btns.append(button(root, TABS[i], Rect2(16 + i * 104, 14, 98, 20), _set_tab.bind(i)))
	_list = Control.new()
	root.add_child(_list)
	_stats = Control.new()
	_stats.position = Vector2(390, 14)
	root.add_child(_stats)
	_detail = Control.new()
	_detail.position = Vector2(390, 246)
	root.add_child(_detail)
	text(root, "W/S 고르기  Enter 장착·사용  Q 탭  I 닫기", Vector2(16, 334), Color(1, 1, 1, 0.55))


## 화면에 보일 순서: 슬롯(무기·갑옷·장신구) → 높은 등급 → 높은 강화
func items() -> Array:
	var order := {"weapon": 0, "armor": 1, "ring": 2, "earring": 3}
	var list: Array = Game.inventory.duplicate()
	list.sort_custom(func(a, b) -> bool:
		var ka := [order[a["slot"]], -Game.GRADES.find(a["grade"]), -int(a["enhance"]), int(a["uid"])]
		var kb := [order[b["slot"]], -Game.GRADES.find(b["grade"]), -int(b["enhance"]), int(b["uid"])]
		return ka < kb)
	return list


func _set_tab(i: int) -> void:
	tab = i
	sel = 0
	_scroll = 0
	Sfx.play("ui")
	refresh()


func refresh() -> void:
	for i in TABS.size():
		paint(_tab_btns[i], false, i == tab)
	_tab_btns[0].text = "장비 %d" % Game.inventory.size()
	clear(_list)
	clear(_detail)
	_tab_btns[2].text = "염색약 %d" % _dye_total()
	if tab == 0:
		_draw_items()
	elif tab == 1:
		_draw_materials()
	else:
		_draw_dyes()
	_draw_stats()


func _draw_items() -> void:
	var list := items()
	sel = clampi(sel, 0, maxi(0, list.size() - 1))
	_scroll = clampi(_scroll, maxi(0, sel - ROWS + 1), sel)
	var now := Game.combat_power()
	for row in mini(ROWS, list.size() - _scroll):
		var i := _scroll + row
		var it: Dictionary = list[i]
		var y := 40.0 + row * 24.0
		var b := Button.new()
		b.position = Vector2(14, y)
		b.size = Vector2(354, 23)
		b.focus_mode = Control.FOCUS_NONE
		var st := Game.panel_style(Game.GOLD if i == sel else Color(0, 0, 0, 0), Color(0.2, 0.16, 0.08, 0.95) if i == sel else Color(0.07, 0.07, 0.11, 0.6))
		st.set_content_margin_all(0)
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, st)
		b.pressed.connect(_click.bind(i))
		_list.add_child(b)
		icon(b, Game.item_icon(it), Vector2(3, 1), 20)
		text(b, Game.item_name(it), Vector2(28, 3), Game.item_color(it), 232)
		if Game.is_equipped(it):
			text(b, "장착 중", Vector2(262, 3), Game.GOLD, 86, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			var diff := Game.power_with(it) - now
			text(b, "전투력 %s%d" % ["+" if diff >= 0 else "", diff], Vector2(242, 3), Color(0.5, 1.0, 0.55) if diff > 0 else (Color(1, 0.5, 0.45) if diff < 0 else Color(0.7, 0.7, 0.75)),
				106, HORIZONTAL_ALIGNMENT_RIGHT)
	if list.size() > ROWS:
		text(_list, "%d / %d" % [sel + 1, list.size()], Vector2(280, 334), Color(1, 1, 1, 0.55), 86, HORIZONTAL_ALIGNMENT_RIGHT)
	if list.is_empty():
		return
	var it2: Dictionary = list[sel]
	text(_detail, Game.item_name(it2), Vector2(0, 0), Game.item_color(it2), 236)
	var lines: Array = []
	if _effect(it2) != "":
		lines.append(_effect(it2))
	lines.append_array(Game.option_text(it2))
	para(_detail, " · ".join(lines), Rect2(0, 15, 236, 42), Color(0.85, 0.87, 0.93))
	if Game.is_equipped(it2):
		text(_detail, "지금 장착 중입니다.", Vector2(0, 64), Game.GOLD)
	else:
		var where: String = Game.EQUIP_NAME[Game.equip_slot(it2)]
		button(_detail, "장착 → %s (Enter)" % where, Rect2(0, 60, 236, 22), equip_selected, true)


func _effect(it: Dictionary) -> String:
	var g := Game.grade_mult(it["grade"]) * pow(float(Game.combat["player_progression"]["enhancement"]["mult_per_step"]), int(it["enhance"]))
	match it["slot"]:
		"weapon":
			return "공격력 배율 ×%.2f" % g
		"armor":
			return "체력·방어도 배율 ×%.2f" % g
	return ""


func _draw_materials() -> void:
	var y := 40.0
	for group in [Game.stages["materials"], Game.stages["keys"]]:
		for id in group:
			icon(_list, Game.material_icon(id) if group == Game.stages["materials"] else Game.material_icon("rune"), Vector2(18, y), 18)
			text(_list, group[id]["name"], Vector2(42, y + 2), Color.WHITE, 200)
			text(_list, "%d" % int(Game.materials.get(id, 0)), Vector2(250, y + 2), Color(1, 0.9, 0.5), 110, HORIZONTAL_ALIGNMENT_RIGHT)
			y += 21.0
	var extra: Array = []
	for id in Game.combat["gear"]["scrolls"].keys() + Game.combat["gear"]["items"].keys():
		if int(Game.materials.get(id, 0)) > 0:
			extra.append("%s %d" % [Game.material_name(id), int(Game.materials[id])])
	if not extra.is_empty():
		para(_list, " · ".join(extra), Rect2(18, y + 2, 340, 34), Color(0.8, 0.9, 1.0))
		y += 36.0
	for egg in Game.combat["pets"]["eggs"]:      # 비룡의 알: 눌러서 부화(이미 그 펫이 있으면 부서진 결정 5개)
		if int(Game.materials.get(egg, 0)) > 0:
			var pid := String(Game.combat["pets"]["eggs"][egg]["pet"])
			var label := "%s 부화" % Game.material_name(egg) if not Game.pets_owned.has(pid) else "%s → 결정 5개" % Game.material_name(egg)
			button(_list, label, Rect2(18, y, 200, 18), use_egg.bind(egg), true)
			y += 22.0
	y += 6.0
	text(_list, "보유 룬 %d" % Game.runes_owned.size(), Vector2(18, y), Game.GOLD)
	y += 18.0
	var names: Array = []
	for pool in [Game.combat["skill_runes"]["modifier_pool"], Game.combat["skill_runes"]["catalyst_pool"]]:
		for r in pool:
			if Game.runes_owned.has(r["id"]):
				names.append(r["name"])
	for w in Game.combat["weapon_classes"].values():
		for r in w["form_runes"]:
			if Game.runes_owned.has(r["id"]):
				names.append(r["name"])
	if names.is_empty():
		text(_list, "아직 없습니다 — 중간 보스를 처음 쓰러뜨리면 얻습니다.", Vector2(18, y), Color(0.7, 0.7, 0.78))
	for i in names.size():
		text(_list, names[i], Vector2(18 + (i % 2) * 176, y + (i / 2) * 17), Color(0.85, 0.6, 1.0), 170)
	text(_detail, "룬은 서쪽 대장간에서 끼웁니다.", Vector2(0, 0), Color(0.7, 0.7, 0.78))


func use_egg(egg: String) -> String:
	var r := Game.use_egg(egg)
	if r == "hatched":
		Sfx.play("bless", 1.2)
		var pid := String(Game.combat["pets"]["eggs"][egg]["pet"])
		Game.feed.emit("%s 부화! (C 캐릭터 → 펫)" % Game.pet_def(pid)["name"], Color(1.0, 0.85, 0.45))
		Save.save()
	elif r == "crystal":
		Sfx.play("coin")
		Save.save()
	refresh()
	return r


func _dye_total() -> int:
	var n := 0
	for id in Game.dyes_in_bag():
		n += int(Game.materials[id])
	return n


func _draw_dyes() -> void:
	var list: Array = Game.dyes_in_bag()
	sel = clampi(sel, 0, maxi(0, list.size() - 1))
	_scroll = clampi(_scroll, maxi(0, sel - ROWS + 1), sel)
	if list.is_empty():
		para(_list, "가진 염색약이 없습니다. 던전의 몬스터가 떨어뜨리고, 특수 색은 비룡 둥지와 황금 목장에서 나옵니다.", Rect2(18, 44, 340, 40), Color(0.7, 0.7, 0.78))
		text(_detail, "염색약은 주우면 여기에 쌓입니다.", Vector2(0, 0), Color(0.7, 0.7, 0.78))
		return
	for row in mini(ROWS, list.size() - _scroll):
		var i := _scroll + row
		var id: String = list[i]
		var dd: Dictionary = Game.combat["gear"]["dyes"][id]
		var b := Button.new()
		b.position = Vector2(14, 40.0 + row * 24.0)
		b.size = Vector2(354, 23)
		b.focus_mode = Control.FOCUS_NONE
		var st := Game.panel_style(Game.GOLD if i == sel else Color(0, 0, 0, 0), Color(0.2, 0.16, 0.08, 0.95) if i == sel else Color(0.07, 0.07, 0.11, 0.6))
		st.set_content_margin_all(0)
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, st)
		b.pressed.connect(_click_dye.bind(i))
		_list.add_child(b)
		var sw := ColorRect.new()
		sw.color = Wardrobe.dye_color(id)
		sw.position = Vector2(6, 5)
		sw.size = Vector2(14, 13)
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(sw)
		text(b, String(dd["name"]), Vector2(28, 3), Color(1.0, 0.8, 0.5) if dd["special"] else Color.WHITE, 190)
		text(b, "해금됨" if Game.dyes_owned.has(id) else "미해금", Vector2(214, 3), Color(0.6, 0.6, 0.68) if Game.dyes_owned.has(id) else Color(0.5, 1.0, 0.55), 70, HORIZONTAL_ALIGNMENT_RIGHT)
		text(b, "×%d" % int(Game.materials[id]), Vector2(292, 3), Color(1, 0.9, 0.5), 56, HORIZONTAL_ALIGNMENT_RIGHT)
	var cur: String = list[sel]
	var owned: bool = Game.dyes_owned.has(cur)
	text(_detail, String(Game.combat["gear"]["dyes"][cur]["name"]), Vector2(0, 0), Wardrobe.dye_color(cur), 236)
	text(_detail, "색만 바꿉니다(병은 줄지 않음)." if owned else "한 병을 써서 옷장에 영구 해금합니다.", Vector2(0, 15), Color(0.85, 0.87, 0.93), 236)
	button(_detail, "머리에 사용 (Enter)", Rect2(0, 34, 116, 22), use_dye.bind("hair"), true)
	button(_detail, "의상에 사용 (C)", Rect2(120, 34, 116, 22), use_dye.bind("cloth"), true)
	if owned:
		button(_detail, "남는 병 팔기 (X)  골드 +%d" % int(Game.combat["gear"]["drops"]["dye_sell_gold"]), Rect2(0, 60, 236, 22), sell_dye)


func _click_dye(i: int) -> void:
	sel = i
	Sfx.play("ui")
	refresh()


## 고른 염색약을 머리(hair) 또는 의상(cloth)에 쓴다
func use_dye(part: String) -> void:
	var list: Array = Game.dyes_in_bag()
	if tab != 2 or list.is_empty():
		return
	var id: String = list[clampi(sel, 0, list.size() - 1)]
	var result := Game.use_dye(id, part)
	if result == "":
		Sfx.play("deny")
		return
	Sfx.play("bless", 1.4 if result == "unlock" else 1.8)
	var pl := get_tree().current_scene.get_node_or_null("Player") if get_tree().current_scene != null else null
	if pl != null and pl.has_method("refresh_wardrobe"):
		pl.refresh_wardrobe()
	refresh()


func sell_dye() -> void:
	var list: Array = Game.dyes_in_bag()
	if tab != 2 or list.is_empty():
		return
	if Game.sell_dye(list[clampi(sel, 0, list.size() - 1)]) > 0:
		Sfx.play("coin")
	else:
		Sfx.play("deny")
	refresh()


func _draw_stats() -> void:
	clear(_stats)
	var lines: Array = [
		["전투력 %d" % Game.combat_power(), Game.GOLD],
		["에테르 레벨 %d   (경험치 %d / %d)" % [Game.level, Game.xp, Game.xp_to_next()], Color.WHITE],
		["골드 %d" % Game.gold, Color(1, 0.9, 0.5)],
		["", Color.WHITE],
		["공격력 %.1f" % Game.attack(), Color.WHITE],
		["최대 체력 %d" % int(Game.max_hp()), Color.WHITE],
		["방어도 %.1f  (피해 감소 %d%%)" % [Game.armor_value(), int(Game.damage_reduction() * 100.0)], Color.WHITE],
		["치명타 %d%% · 배율 ×%.1f" % [int(round(Game.crit_chance() * 100.0)), Game.crit_mult()], Color.WHITE],
		["", Color.WHITE],
	]
	for slot in Game.EQUIP_SLOTS:
		var it := Game.item(int(Game.equipped[slot]))
		lines.append(["%s: %s" % [Game.EQUIP_NAME[slot], Game.item_name(it) if not it.is_empty() else "없음"],
			Game.item_color(it) if not it.is_empty() else Color(0.6, 0.6, 0.68)])
	var runes: Array = []
	for r in [Game.form_rune(), Game.modifier(), Game.catalyst()]:
		if not r.is_empty():
			runes.append(r["name"])
	lines.append(["룬: %s" % (" · ".join(runes) if not runes.is_empty() else "없음"), Color(0.85, 0.6, 1.0)])
	lines[-1][0] += "   천장 %.0f%%" % Game.pity
	if Game.plaza_buff > 0:
		lines.append(["광장의 축복: 남은 원정 %d회" % Game.plaza_buff, Color(1, 0.85, 0.4)])
	var y := 0.0
	for l in lines:
		if l[0] != "":
			text(_stats, l[0], Vector2(0, y), l[1], 236)
		y += 16.0 if l[0] != "" else 6.0


func _click(i: int) -> void:
	if i == sel:
		equip_selected()
	else:
		sel = i
		Sfx.play("ui")
		refresh()


func equip_selected() -> void:
	var list := items()
	if tab != 0 or list.is_empty():
		return
	var it: Dictionary = list[sel]
	if Game.is_equipped(it):
		Sfx.play("deny")
		return
	Game.equip(int(it["uid"]))
	Sfx.play("coin")
	Game.test("equip", Game.item_name(it))
	sel = items().find(it)
	refresh()


## 슬롯마다 전투력이 가장 높아지는 장비를 끼운다(자동 검증용)
func equip_best() -> void:
	for slot in ["weapon", "armor", "ring", "ring", "earring"]:
		var best: Dictionary = {}
		var best_p := 0
		for it in Game.inventory:
			if it["slot"] == slot and not Game.is_equipped(it):
				var p := Game.power_with(it) - Game.combat_power()
				if p > best_p:
					best_p = p
					best = it
		if not best.is_empty() and not Game.is_equipped(best):
			Game.equip(int(best["uid"]))
			Game.test("equip", Game.item_name(best))
	refresh()


func on_key(e: InputEvent) -> bool:
	if e.is_action_pressed("inventory"):
		close()
	elif e.is_action_pressed("move_down"):
		sel += 1
		refresh()
	elif e.is_action_pressed("move_up"):
		sel = maxi(0, sel - 1)
		refresh()
	elif key(e, [KEY_Q]) or e.is_action_pressed("move_left") or e.is_action_pressed("move_right"):
		_set_tab((tab + 1) % TABS.size())
	elif tab == 2 and (key(e, [KEY_ENTER, KEY_KP_ENTER]) or e.is_action_pressed("interact")):
		use_dye("hair")
	elif tab == 2 and key(e, [KEY_C]):
		use_dye("cloth")
	elif tab == 2 and key(e, [KEY_X]):
		sell_dye()
	elif key(e, [KEY_ENTER, KEY_KP_ENTER]) or e.is_action_pressed("interact"):
		equip_selected()
	else:
		return false
	return true
