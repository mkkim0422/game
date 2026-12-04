extends UiPanel
## 고대 연금술 제단. 재료 3칸 + 특수 룬 1칸을 올려 무기·갑옷·장신구를 연성한다.
## 조작: 1·2·3 재료 바꾸기(칸 클릭도 가능), 4 룬, Q 연성 종류, Enter 연성, Esc 닫기.

signal mythic

const PANEL := preload("res://assets/ui/alchemy_panel_sunny.png")      # 낮 햇살 톤(tools/build_sunny_tiles.py)
const S := 0.242                      # 패널 그림(1246x1363)을 화면에 놓는 배율
const ORIGIN := Vector2(8, 15)
const SLOTS := [Vector2(622, 268), Vector2(250, 662), Vector2(995, 662)]   # 그림 속 재료 칸 3곳
const RUNE_SLOT := Vector2(622, 1030)
const CENTER := Vector2(622, 662)
const TARGETS := ["weapon", "armor", "trinket"]

var mats: Array = ["scrap", "scrap", "scrap"]
var rune := ""
var target := "weapon"
var last: Dictionary = {}             # 방금 연성한 장비
var _busy := false

var _slot_icons: Array = []
var _slot_counts: Array = []
var _rune_icon: TextureRect
var _result_box: Panel
var _result_icon: TextureRect
var _target_btns: Array = []
var _have: Control
var _score_l: Label
var _odds: Array = []                 # [{"bar", "pct"}]
var _pity_fill: ColorRect
var _pity_l: Label
var _craft_btn: Button
var _result_l: Label
var _buff_l: Label
var _rune_l: Label
var _fx: Control


func build() -> void:
	var img := TextureRect.new()
	img.texture = PANEL
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.position = ORIGIN
	img.size = Vector2(PANEL.get_width(), PANEL.get_height()) * S
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(img)
	for i in 3:
		var b := _slot(SLOTS[i], _cycle.bind(i))
		_slot_icons.append(icon(b, null, Vector2(5, 3), 24))
		var l := text(b, "", Vector2(0, 21), Color.WHITE, 34, HORIZONTAL_ALIGNMENT_RIGHT)
		_slot_counts.append(l)
		text(root, str(i + 1), ORIGIN + SLOTS[i] * S + Vector2(-26, -26), Color(1, 1, 1, 0.55))
	var rb := _slot(RUNE_SLOT, _cycle_rune)
	_rune_icon = icon(rb, Game.material_icon("rune"), Vector2(5, 5), 24)
	text(root, "4", ORIGIN + RUNE_SLOT * S + Vector2(-26, -26), Color(1, 1, 1, 0.55))
	_rune_l = text(root, "", ORIGIN + RUNE_SLOT * S + Vector2(-130, 20), Color(0.85, 0.6, 1.0), 260, HORIZONTAL_ALIGNMENT_CENTER)
	# 가운데 결과 칸: 그림에 그려진 예시 검을 덮는다
	_result_box = box(Rect2(ORIGIN + CENTER * S - Vector2(22, 22), Vector2(44, 44)), Game.GOLD, Color(0.07, 0.07, 0.11))
	_result_box.pivot_offset = Vector2(22, 22)
	_result_icon = icon(_result_box, null, Vector2(6, 6), 32)

	var x := 322.0
	box(Rect2(x - 10, 4, 640 - x + 4, 352))      # 오른쪽 크림 창(맨 위 로열 블루 제목 띠)
	text(root, "에테르 연금 마법진", Vector2(x, 9), Game.GOLD)
	text(root, "재료 3칸 + 룬 1칸 → 일반~신화 장비 연성", Vector2(x, 28), Color(0.55, 0.9, 1.0))
	for i in 3:
		_target_btns.append(button(root, {"weapon": "무기", "armor": "갑옷", "trinket": "장신구"}[TARGETS[i]], Rect2(x + i * 104, 48, 98, 20), _set_target.bind(TARGETS[i])))
	_have = Control.new()
	_have.position = Vector2(x, 74)
	root.add_child(_have)
	_score_l = text(root, "", Vector2(x, 94), Color(1, 0.9, 0.5))
	for i in Game.GRADES.size():
		var g: String = Game.GRADES[i]
		var y := 112.0 + i * 15.0
		text(root, Game.combat["grades"][g]["name"], Vector2(x, y), Game.GRADE_COLOR[g])
		var fill := bar(root, Rect2(x + 36, y + 4, 190, 8), Game.GRADE_COLOR[g])
		_odds.append({"bar": fill, "pct": text(root, "", Vector2(x + 232, y), Game.GRADE_COLOR[g], 76, HORIZONTAL_ALIGNMENT_RIGHT)})
	text(root, "천장 게이지", Vector2(x, 192), Color(1, 0.85, 0.4))
	_pity_l = text(root, "", Vector2(x + 76, 192), Color.WHITE, 232, HORIZONTAL_ALIGNMENT_RIGHT)
	_pity_fill = bar(root, Rect2(x, 210, 308, 9), Color(1.0, 0.8, 0.25))
	_craft_btn = button(root, "연성하기 (Enter)", Rect2(x, 228, 308, 26), craft, true)
	_result_l = text(root, "재료를 올리고 연성하세요.", Vector2(x, 262), Color(0.85, 0.87, 0.93))
	_result_l.size = Vector2(308, 34)
	_result_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_buff_l = text(root, "", Vector2(x, 302), Color(1.0, 0.85, 0.4))
	text(root, "1·2·3 재료  4 룬  Q 종류  Enter 연성  Esc 닫기", Vector2(x, 340), Color(1, 1, 1, 0.55))
	_fx = Control.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fx)


## 그림 속 둥근 칸 위에 얹는 버튼(그려진 예시 아이콘을 가린다)
func _slot(at: Vector2, on_press: Callable) -> Button:
	var b := Button.new()
	b.position = ORIGIN + at * S - Vector2(17, 17)
	b.size = Vector2(34, 34)
	b.focus_mode = Control.FOCUS_NONE
	var st := StyleBoxFlat.new()
	st.bg_color = Game.CREAM
	st.set_corner_radius_all(17)
	var hover: StyleBoxFlat = st.duplicate()
	hover.bg_color = Color(0.2, 0.2, 0.28)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.pressed.connect(on_press)
	root.add_child(b)
	return b


func _cycle(i: int) -> void:
	var keys: Array = Game.stages["materials"].keys()
	mats[i] = keys[(keys.find(mats[i]) + 1) % keys.size()]
	Sfx.play("ui")
	refresh()


func _rune_options() -> Array:
	var out: Array = [""]
	for r in Game.rune_choices("modifier"):
		out.append(r["id"])
	return out


func _cycle_rune() -> void:
	var opts := _rune_options()
	rune = opts[(opts.find(rune) + 1) % opts.size()]
	Sfx.play("ui" if opts.size() > 1 else "deny")
	refresh()


func _set_target(t: String) -> void:
	target = t
	Sfx.play("ui")
	refresh()


func refresh() -> void:
	var need := Game.alchemy_need(mats)
	for i in 3:
		_slot_icons[i].texture = Game.material_icon(mats[i])
		_slot_counts[i].text = "x%d" % Game.slot_cost(mats[i])
		var enough: bool = int(Game.materials.get(mats[i], 0)) >= int(need[mats[i]])
		_slot_icons[i].modulate = Color.WHITE if enough else Color(1, 0.4, 0.4, 0.7)
	_rune_icon.modulate = Color.WHITE if rune != "" else Color(1, 1, 1, 0.25)
	var mod: Dictionary = Game._find(Game.combat["skill_runes"]["modifier_pool"], rune)
	if rune == "":
		_rune_l.text = "룬 없음 (4로 고르기)" if _rune_options().size() > 1 else "룬 없음 · 보유한 부여 룬 0개"
	else:
		_rune_l.text = "%s · 전설·신화 ×%.2f" % [mod["name"], float(Game.alchemy()["rune_high_grade_mult"])]
	for i in 3:
		paint(_target_btns[i], false, TARGETS[i] == target)
	clear(_have)
	var hx := 0.0
	for id in Game.stages["materials"]:
		icon(_have, Game.material_icon(id), Vector2(hx, -1), 16)
		var short := int(Game.materials.get(id, 0)) < int(need.get(id, 0))
		text(_have, str(int(Game.materials.get(id, 0))), Vector2(hx + 18, 0), Color(1, 0.45, 0.45) if short else Color.WHITE)
		hx += 76.0
	var range_hi := int(Game.alchemy()["score_range"][1])
	_score_l.text = "투입 점수 %d / %d — 점수가 높을수록 높은 등급" % [Game.alchemy_score(mats), range_hi]
	var odds := Game.alchemy_odds(mats, rune)
	for i in Game.GRADES.size():
		var p := float(odds[Game.GRADES[i]])
		_odds[i]["bar"].size.x = maxf(1.0, 190.0 * p)
		_odds[i]["pct"].text = "%.1f%%" % (p * 100.0) if p < 0.9995 else "100%"
	_pity_fill.size.x = 308.0 * Game.pity / 100.0
	if Game.pity >= 100.0:
		_pity_l.text = "100% — 다음 연성 신화 확정!"
		_pity_l.add_theme_color_override("font_color", Game.GRADE_COLOR["mythic"])
	else:
		_pity_l.text = "%.0f%%  (이번 연성 +%.1f%%)" % [Game.pity, Game.pity_gain(mats)]
		_pity_l.add_theme_color_override("font_color", Color.WHITE)
	_craft_btn.disabled = _busy
	_craft_btn.text = "연성하기 (Enter)" if Game.alchemy_ready(mats) else "재료 부족 — " + cost_text(need, true)
	paint(_craft_btn, Game.alchemy_ready(mats))
	if Game.plaza_buff > 0:
		var mb: Dictionary = Game.alchemy()["mythic_blessing"]
		_buff_l.text = "%s: 남은 원정 %d회 · 공격력 +%d%%" % [mb["name"], Game.plaza_buff, int(float(mb["attack_mult"]) * 100.0)]
	else:
		_buff_l.text = ""


func on_key(e: InputEvent) -> bool:
	if key(e, [KEY_1]):
		_cycle(0)
	elif key(e, [KEY_2]):
		_cycle(1)
	elif key(e, [KEY_3]):
		_cycle(2)
	elif key(e, [KEY_4]):
		_cycle_rune()
	elif key(e, [KEY_Q]):
		_set_target(TARGETS[(TARGETS.find(target) + 1) % 3])
	elif key(e, [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]):
		craft()
	else:
		return false
	return true


## 연성 한 번. 끝나면 만든 장비(실패하면 빈 사전)를 돌려준다
func craft() -> Dictionary:
	if _busy:
		return {}
	if not Game.alchemy_ready(mats):
		Sfx.play("deny")
		_result_l.text = "재료가 모자랍니다: " + cost_text(Game.alchemy_need(mats), true)
		_result_l.add_theme_color_override("font_color", Color(1, 0.5, 0.45))
		return {}
	_busy = true
	_craft_btn.disabled = true
	Sfx.play("craft")
	_result_icon.texture = null
	_result_l.text = "연성 중…"
	var spin := create_tween()
	spin.tween_property(_result_box, "rotation", TAU, 0.42).from(0.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	spin.parallel().tween_property(_result_box, "scale", Vector2(0.6, 0.6), 0.42)
	await spin.finished
	last = Game.alchemy_craft(mats, rune, target)
	_busy = false
	if last.is_empty():
		refresh()
		return {}
	var color: Color = Game.GRADE_COLOR[last["grade"]]
	_result_box.rotation = 0.0
	_result_icon.texture = Game.item_icon(last)
	_result_box.add_theme_stylebox_override("panel", Game.panel_style(color, Color(0.07, 0.07, 0.11)))
	var pop := create_tween()
	pop.tween_property(_result_box, "scale", Vector2(1.35, 1.35), 0.1)
	pop.tween_property(_result_box, "scale", Vector2.ONE, 0.16)
	_result_l.text = "%s 획득! 가방(I)에서 장착할 수 있습니다." % Game.item_name(last)
	_result_l.add_theme_color_override("font_color", color)
	_flash(color, 0.25 + 0.12 * Game.GRADES.find(last["grade"]))
	if last["grade"] == "mythic":
		_jackpot()
	else:
		Sfx.play("bless" if Game.GRADES.find(last["grade"]) >= 2 else "coin")
	refresh()
	return last


func _flash(color: Color, strength: float) -> void:
	var f := ColorRect.new()
	f.color = Color(color, strength)
	f.set_anchors_preset(Control.PRESET_FULL_RECT)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.add_child(f)
	var tw := f.create_tween()
	tw.tween_property(f, "color:a", 0.0, 0.35)
	tw.tween_callback(f.queue_free)


## 신화 당첨: 황금 빛기둥 + 잭팟 효과음 + 떠오르는 금가루 + 광장의 축복 안내
func _jackpot() -> void:
	Sfx.play("jackpot")
	Game.add_shake(8.0, true)
	var cx := ORIGIN.x + CENTER.x * S
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	for i in 3:      # 겹쳐서 가운데가 가장 밝은 기둥
		var beam := ColorRect.new()
		beam.material = add
		beam.color = Color(1.0, 0.82 - i * 0.08, 0.3 + i * 0.2, 0.34)
		beam.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var wide := 120.0 - i * 40.0
		beam.position = Vector2(cx, 0)
		beam.size = Vector2(0, 360)
		_fx.add_child(beam)
		var tw := beam.create_tween()
		tw.tween_property(beam, "size:x", wide, 0.18).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(beam, "position:x", cx - wide * 0.5, 0.18).set_ease(Tween.EASE_OUT)
		tw.tween_interval(1.5)
		tw.tween_property(beam, "color:a", 0.0, 0.8)
		tw.tween_callback(beam.queue_free)
	for i in 36:
		var p := ColorRect.new()
		p.material = add
		p.color = Color(1.0, 0.9, 0.5, 0.95)
		p.size = Vector2(2, 2) if i % 3 else Vector2(3, 3)
		p.position = Vector2(cx + randf_range(-70, 70), randf_range(200, 360))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx.add_child(p)
		var tw2 := p.create_tween().set_parallel()
		var life := randf_range(1.2, 2.4)
		tw2.tween_property(p, "position:y", p.position.y - randf_range(160, 320), life)
		tw2.tween_property(p, "color:a", 0.0, life).set_ease(Tween.EASE_IN)
		tw2.chain().tween_callback(p.queue_free)
	var mb: Dictionary = Game.alchemy()["mythic_blessing"]
	var banner := box(Rect2(60, 150, 520, 46), Game.GRADE_COLOR["mythic"], Color(0.1, 0.03, 0.05, 0.95), _fx)
	text(banner, "신화 탄생!  %s" % Game.item_name(last), Vector2(0, 6), Color(1.0, 0.9, 0.5), 520, HORIZONTAL_ALIGNMENT_CENTER)
	text(banner, "%s — 다음 원정 %d회 동안 공격력 +%d%%" % [mb["name"], int(mb["runs"]), int(float(mb["attack_mult"]) * 100.0)],
		Vector2(0, 24), Color.WHITE, 520, HORIZONTAL_ALIGNMENT_CENTER)
	banner.modulate.a = 0.0
	var tb := banner.create_tween()
	tb.tween_property(banner, "modulate:a", 1.0, 0.2)
	tb.tween_interval(2.2)
	tb.tween_property(banner, "modulate:a", 0.0, 0.5)
	tb.tween_callback(banner.queue_free)
	mythic.emit()
