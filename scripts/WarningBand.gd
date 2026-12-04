class_name WarningBand
extends RefCounted
## 화면 위·아래 붉은 반투명 WARNING! 띠. 1.6초 동안 글씨가 흘러가고(위는 왼쪽, 아래는 오른쪽) 사라진다.
## 던전(막 최종 보스·네임드 비룡)과 관리자 패널의 미리보기가 같이 쓴다. 소리는 부르는 쪽에서 낸다.


static func make(parent: Node) -> Control:
	var box := Control.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.modulate.a = 0.0
	parent.add_child(box)
	for y in [0.0, 334.0]:
		var band := ColorRect.new()
		band.color = Color(0.85, 0.05, 0.05, 0.55)
		band.position = Vector2(0, y)
		band.size = Vector2(640, 26)
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		band.clip_contents = true
		box.add_child(band)
		var l := Game.label("WARNING!   ".repeat(12), 16, Color(1.0, 0.92, 0.85))
		l.add_theme_font_override("font", Game.BOLD)
		l.add_theme_constant_override("outline_size", 4)
		l.add_theme_color_override("font_outline_color", Color(0.25, 0, 0))
		l.position = Vector2(-320.0 if y > 0.0 else 0.0, 3)
		band.add_child(l)
		var tw := l.create_tween()
		tw.tween_property(l, "position:x", l.position.x + (320.0 if y > 0.0 else -320.0), 1.6)
	var t := box.create_tween()
	t.tween_property(box, "modulate:a", 1.0, 0.15)
	t.tween_interval(1.2)
	t.tween_property(box, "modulate:a", 0.0, 0.25)
	t.tween_callback(box.queue_free)
	return box
