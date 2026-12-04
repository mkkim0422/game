extends UiPanel
## 분해 용광로. 장착하지 않은 장비를 등급별로 한꺼번에 녹여 강화 재료와 연금 천장 게이지를 얻는다.
## 조작: W/S 고르기, Space/E 등급 체크, Enter 분해, R 일반~희귀 일괄 분해, Esc 닫기. 전설·신화가 섞이면 한 번 더 확인한다.
## R(일반~희귀 일괄 분해)은 등급 체크와 상관없이 +0짜리 일반·고급·희귀만 녹인다. +1 이상 강화한 장비와 전설·신화·고유는 손대지 않는다.

var checked: Dictionary = {"common": true, "uncommon": true}
var sel := 0
var _body: Control
var _confirm := false
var _msg := ""


func build() -> void:
	box(Rect2(60, 16, 520, 330), Color(1.0, 0.55, 0.25))
	text(root, "분해 용광로", Vector2(72, 24), Color(1.0, 0.7, 0.35))
	text(root, "남는 장비를 녹여 강화 재료와 천장 게이지로 바꿉니다.", Vector2(72, 40), Color(0.55, 0.9, 1.0))
	_body = Control.new()
	root.add_child(_body)
	text(root, "W/S 고르기  Space 체크  Enter 분해  R 일반~희귀 일괄  Esc 닫기", Vector2(72, 328), Color(1, 1, 1, 0.55))


func _grades() -> Array:
	return Game.GRADES.filter(func(g) -> bool: return checked.get(g, false))


func refresh() -> void:
	clear(_body)
	for i in Game.GRADES.size():
		var g: String = Game.GRADES[i]
		var n := Game.dismantle_targets([g]).size()
		var y := 60.0 + i * 24.0
		var on := i == sel
		var b := Button.new()
		b.position = Vector2(72, y)
		b.size = Vector2(496, 22)
		b.focus_mode = Control.FOCUS_NONE
		var st := Game.panel_style(Game.GOLD if on else Color(0, 0, 0, 0), Color(0.2, 0.16, 0.08, 0.95) if on else Color(0.07, 0.07, 0.11, 0.6))
		st.set_content_margin_all(0)
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, st)
		b.pressed.connect(toggle.bind(i))
		_body.add_child(b)
		text(b, "[v]" if checked.get(g, false) else "[  ]", Vector2(6, 3), Game.GOLD if checked.get(g, false) else Color(0.6, 0.6, 0.68))
		text(b, Game.combat["grades"][g]["name"], Vector2(36, 3), Game.GRADE_COLOR[g])
		text(b, "%d점" % n, Vector2(90, 3), Color.WHITE if n > 0 else Color(0.5, 0.5, 0.56), 50, HORIZONTAL_ALIGNMENT_RIGHT)
		text(b, "개당 " + cost_text(Game.alchemy()["dismantle"][g]), Vector2(144, 3), Color(0.7, 0.72, 0.8), 350)
	var grades := _grades()
	var count := Game.dismantle_targets(grades).size()
	var gain := Game.dismantle_preview(grades)
	text(_body, "분해 대상 %d점  (장착 중인 장비는 분해되지 않습니다)" % count, Vector2(72, 184), Color(1, 0.9, 0.5))
	text(_body, "획득: " + (cost_text(gain) if count > 0 else "없음"), Vector2(72, 200), Color.WHITE, 496)
	text(_body, "천장 게이지 %.0f%%" % Game.pity, Vector2(72, 218), Color(1, 0.85, 0.4))
	var fill := bar(_body, Rect2(190, 223, 378, 8), Color(1.0, 0.8, 0.25))
	fill.size.x = 378.0 * Game.pity / 100.0
	var label := "일괄 분해 (Enter)"
	if _confirm:
		label = "전설·신화가 포함됩니다 — 한 번 더 누르면 분해"
	var btn := button(_body, label if count > 0 else "분해할 장비가 없습니다", Rect2(72, 236, 496, 24), dismantle_now, count > 0)
	btn.disabled = count == 0
	# 일반~희귀 일괄 분해: 강화한 장비와 전설·신화·고유는 빼고 한 번에
	var bulk := Game.bulk_dismantle_targets().size()
	var kept := Game.dismantle_targets(Game.BULK_GRADES).size() - bulk
	var bulk_label := "[일반~희귀 일괄 분해] (R)  %d점" % bulk
	if kept > 0:
		bulk_label += "  ·  강화한 장비 %d점은 보호" % kept
	var bbtn := button(_body, bulk_label if bulk > 0 else "[일반~희귀 일괄 분해] — 대상 없음", Rect2(72, 264, 496, 24), bulk_now, bulk > 0)
	bbtn.disabled = bulk == 0
	text(_body, "+1 이상 강화한 장비와 전설·신화·고유 장비는 일괄 분해에서 항상 빠집니다.", Vector2(72, 292), Color(0.7, 0.72, 0.8), 496)
	if _msg != "":
		text(_body, _msg, Vector2(72, 308), Color(0.5, 1.0, 0.55), 496)


func toggle(i: int) -> void:
	sel = i
	var g: String = Game.GRADES[i]
	checked[g] = not checked.get(g, false)
	_confirm = false
	_msg = ""
	Sfx.play("ui")
	refresh()


func dismantle_now() -> Dictionary:
	var grades := _grades()
	var targets := Game.dismantle_targets(grades)
	if targets.is_empty():
		Sfx.play("deny")
		return {}
	var precious := targets.any(func(it) -> bool: return Game.GRADES.find(it["grade"]) >= 3)
	if precious and not _confirm:
		_confirm = true
		Sfx.play("deny")
		refresh()
		return {}
	_confirm = false
	var gain := Game.dismantle(grades)
	Sfx.play("melt")
	Game.add_shake(3.0, true)
	_msg = "%d점 분해 → %s" % [int(gain["count"]), cost_text(gain)]
	refresh()
	return gain


func bulk_now() -> Dictionary:
	if Game.bulk_dismantle_targets().is_empty():
		Sfx.play("deny")
		return {}
	_confirm = false
	var gain := Game.bulk_dismantle()
	Sfx.play("melt")
	Game.add_shake(3.0, true)
	_msg = "일반~희귀 %d점 분해 → %s" % [int(gain["count"]), cost_text(gain)]
	refresh()
	return gain


func on_key(e: InputEvent) -> bool:
	if e.is_action_pressed("move_down"):
		sel = mini(Game.GRADES.size() - 1, sel + 1)
		refresh()
	elif e.is_action_pressed("move_up"):
		sel = maxi(0, sel - 1)
		refresh()
	elif key(e, [KEY_SPACE]) or e.is_action_pressed("interact"):
		toggle(sel)
	elif key(e, [KEY_ENTER, KEY_KP_ENTER]):
		dismantle_now()
	elif key(e, [KEY_R]):
		bulk_now()
	else:
		return false
	return true
