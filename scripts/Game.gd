extends Node
## 전역 상태(자동 로드). 선택한 주인공, 마스터 데이터, 씬 전환, 개발용 캡처를 담당한다.

const TITLE := "res://scenes/Title.tscn"
const TOWN := "res://scenes/TownPlaza.tscn"
const GOLD := Color(0.93, 0.76, 0.36)
const INK := Color(0.06, 0.06, 0.1, 0.93)

var gender := "male"            # male | female
var armor_look := "wanderer"    # player_progression.armor.looks[].id
var level := 1
var weapon_class := "greatsword"
var weapon_grade := "common"
var armor_grade := "common"
var weapon_enhance := 0
var armor_enhance := 0
var unlocked: Dictionary = {}   # 마일스톤 해금 id -> true

var combat: Dictionary = {}
var stages: Dictionary = {}
var dev: Dictionary = {}        # `-- --key=value` 로 넘긴 개발용 인자

var _fade: ColorRect
var _busy := false


func _ready() -> void:
	combat = _load_json("res://data/combat_build_master.json")
	stages = _load_json("res://data/stages_master.json")
	_setup_input()
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	_read_dev_args()


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("데이터를 열 수 없음: " + path)
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


func _setup_input() -> void:
	var keys := {
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_up": [KEY_W, KEY_UP], "move_down": [KEY_S, KEY_DOWN],
		"interact": [KEY_E], "attack": [KEY_SPACE], "cancel": [KEY_ESCAPE],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for code in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = code
			InputMap.action_add_event(action, ev)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("attack", click)


func goto(scene: String) -> void:
	if _busy:
		return
	_busy = true
	var t := create_tween()
	t.tween_property(_fade, "color:a", 1.0, 0.35)
	await t.finished
	get_tree().change_scene_to_file(scene)
	await get_tree().process_frame
	t = create_tween()
	t.tween_property(_fade, "color:a", 0.0, 0.45)
	await t.finished
	_busy = false


# ---------------------------------------------------------------- 능력치 공식 (player_progression.formulas)
func grade_mult(grade: String) -> float:
	return float(combat["grades"][grade]["power_mult"])


func attack() -> float:
	var p: Dictionary = combat["player_progression"]
	var w: Dictionary = combat["weapon_classes"][weapon_class]
	return float(w["base_attack"]) * pow(float(p["aether_level"]["attack_growth_per_level"]), level - 1) \
		* grade_mult(weapon_grade) * pow(float(p["enhancement"]["mult_per_step"]), weapon_enhance)


func max_hp() -> float:
	var p: Dictionary = combat["player_progression"]
	return float(p["aether_level"]["base_max_hp"]) * pow(float(p["aether_level"]["max_hp_growth_per_level"]), level - 1) \
		* grade_mult(armor_grade) * pow(float(p["enhancement"]["mult_per_step"]), armor_enhance)


func armor_value() -> float:
	var p: Dictionary = combat["player_progression"]
	return float(p["armor"]["base_armor_value"]) * grade_mult(armor_grade) * pow(float(p["enhancement"]["mult_per_step"]), armor_enhance)


func effective_dps() -> float:
	var crit: Dictionary = combat["player_progression"]["crit"]
	var w: Dictionary = combat["weapon_classes"][weapon_class]
	return attack() * float(w["basic_dps_mult"]) * (1.0 + float(crit["base_chance"]) * (float(crit["base_mult"]) - 1.0))


func combat_power() -> int:
	return int((effective_dps() * 2.5) + (max_hp() * 0.4) + (armor_value() * 3.0))


func looks() -> Array:
	return combat["player_progression"]["armor"]["looks"]


func look_info(id: String) -> Dictionary:
	for l in looks():
		if l["id"] == id:
			return l
	return looks()[0]


# ---------------------------------------------------------------- UI 공용
func panel_style(border := GOLD, bg := INK) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(2)
	s.set_content_margin_all(7)
	return s


func label(text: String, size := 12, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 3)
	return l


# ---------------------------------------------------------------- 개발용: 화면 캡처
# 예) godot --path . -- --scene=town --at=800,400 --shot=C:/tmp/town.png --delay=1.5
func _read_dev_args() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		dev[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if dev.has("gender"):
		gender = dev["gender"]
	if dev.has("look"):
		armor_look = dev["look"]
	if dev.get("scene", "") == "town":
		get_tree().change_scene_to_file.call_deferred(TOWN)
	if dev.has("press"):
		for action in dev["press"].split(","):
			Input.action_press(action)
	if dev.has("shot"):
		_dev_shot()


func _dev_shot() -> void:
	await get_tree().create_timer(float(dev.get("delay", "1.5"))).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dev["shot"])
	get_tree().quit()
