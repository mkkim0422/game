class_name Boss
extends Monster
## 중간·액트·최종 보스. 천천히 따라오다가 패턴을 하나씩 쓴다. 모든 공격은 바닥 예고가 먼저 나온다.
##   cone / cone3   부채꼴 내려찍기 (3연속)
##   charge         직선 예고 후 돌진
##   slam / slam3   플레이어 발밑 원형 장판 (3연속 추적)
##   lines3         세 갈래 직선 균열
##   shockwave3     보스 중심에서 바깥으로 번지는 고리 3단
##   fan / barrage  조준 부채 탄 / 전방위 탄막
##   summon         하수인 소환
##   lava           바닥에 용암 지대를 새로 만든다(0.9초 예고 뒤 피해, 8초 뒤 사라진다)
## 체력이 줄면 페이즈가 올라가 패턴이 빨라지고 2페이즈 전용 패턴이 섞인다.

const PATTERNS := {
	"elite_grave_captain": [["cone3", "charge"], ["cone3", "charge", "slam"]],
	"elite_goblin_chief": [["fan", "charge", "summon"], ["fan", "charge", "summon", "barrage"]],
	"drowned_king": [["cone", "charge", "summon"], ["cone3", "charge", "shockwave3", "summon"]],
	"forge_warden": [["slam", "lines3", "summon"], ["slam3", "lines3", "lava", "summon"]],
	"dragon_red": [["breath", "slam", "charge"], ["breath3", "slam3", "lava", "charge"]],
	"dragon_blue": [["breath", "lines3", "shockwave3"], ["breath3", "lines3", "shockwave3", "slam3"]],
	"dragon_storm": [["breath", "barrage", "lines3", "slam3"], ["breath3", "barrage", "lines3", "slam3", "shockwave3"]],
	"spire_eye": [["lines3", "slam", "barrage"], ["lines3", "slam3", "barrage", "fan"], ["lines3", "slam3", "barrage", "summon", "shockwave3"]],
}
const BY_BASE := {
	"melee": [["cone", "charge", "slam"], ["cone3", "charge", "slam3"]],
	"ranged": [["fan", "barrage", "slam"], ["fan", "barrage", "slam3", "summon"]],
}

var boss: Dictionary = {}
var phase := 1
var phases := 1
var _busy := false
var _last := ""


func configure_boss(boss_def: Dictionary, hp_value: float, damage_value: float, base_def: Dictionary) -> void:
	boss = boss_def
	def = base_def.duplicate()
	def["sprites"] = boss["sprites"]
	def["name"] = boss["name"]
	if boss.has("visual"):
		def["scale"] = boss["visual"]["scale"]
		def["modulate"] = boss["visual"]["modulate"]
		def["aura"] = boss["visual"]["aura"]["color"]
	# 막 최종 보스·네임드 비룡은 그림과 피격 판정을 1.3배(Monster._ready가 scale로 hit_radius도 키운다)
	def["scale"] = float(def.get("scale", 1.0)) * float(boss.get("size_mult", 1.0))
	ai = "boss"
	is_dummy = false
	is_boss = true
	cc_immune = true
	display_name = boss["name"]
	max_hp = hp_value
	damage = damage_value
	speed = float(base_def.get("speed", 45.0)) * 0.75 * (1.0 + Game.contract("enemy_speed"))
	phases = maxi(2, int(boss.get("phases", 2)))
	if boss.has("element"):
		element_color = Game.element_color(boss["element"])
	_cd = 1.6


func _patterns() -> Array:
	var sets: Array = PATTERNS.get(boss["id"], [])
	if sets.is_empty():
		var ranged: bool = def.get("ai", "") in ["ranged_kite", "caster_summon"]
		sets = BY_BASE["ranged" if ranged else "melee"]
	return sets[mini(phase, sets.size()) - 1]


func _think(delta: float, to: Vector2, dist: float) -> void:
	# 페이즈: 체력을 phases 등분한 선을 넘을 때마다 올라간다
	var want := mini(phases, 1 + int((1.0 - hp_ratio()) * phases))
	if want > phase:
		phase = want
		say("%d페이즈!" % phase, Color(1.0, 0.4, 0.3))
		Sfx.play("skill", 0.6)
		Game.add_shake(5.0)
		CombatFx.spawn(fx(), "ring", {"pos": global_position, "r0": 10, "r1": 120, "color": Color(1.0, 0.4, 0.3), "dur": 0.5, "width": 5.0})
	if _busy:
		return
	if dist > hit_radius + 26.0:
		_move(to, delta)
	if _cd <= 0.0:
		var list := _patterns()
		var pick: String = list[randi() % list.size()]
		if pick == _last:
			pick = list[(list.find(pick) + 1) % list.size()]
		_last = pick
		_run(pick)


func _alive() -> bool:
	return is_inside_tree() and hp > 0.0 and _alive_player()


func _wait(seconds: float) -> Signal:
	return get_tree().create_timer(seconds).timeout


func _strike(t: Telegraph, mult: float) -> void:
	if not _alive():
		return
	Sfx.play("hammer", 0.75, 0.05)
	if t.contains(player.global_position):
		_hit_player(mult)


func _run(pattern: String) -> void:
	_busy = true
	var quick := 1.0 - 0.15 * (phase - 1)       # 페이즈가 오를수록 예고가 짧아진다
	var to: Vector2 = (player.global_position - global_position).normalized()
	match pattern:
		"cone", "cone3":
			for i in (3 if pattern == "cone3" else 1):
				if not _alive():
					break
				to = (player.global_position - global_position).normalized()
				Telegraph.spawn(fx(), {"caster": self, "pos": global_position, "shape": "cone", "dir": to, "arc": 100.0, "radius": hit_radius + 75.0,
					"dur": (0.75 if i == 0 else 0.45) * quick, "color": element_color, "on_fire": _strike.bind(1.0 if pattern == "cone" else 0.7)})
				await _wait((0.75 if i == 0 else 0.45) * quick + 0.2)
		"breath", "breath3":
			# 비룡의 브레스: 길고 좁은 부채꼴. 2페이즈는 좌우로 쓸며 세 번 뿜고, 끝난 자리에 불·서리 장판이 남는다
			say("브레스!", element_color)
			var sweep: Array = [-0.55, 0.0, 0.55] if pattern == "breath3" else [0.0]
			if randf() < 0.5:
				sweep.reverse()
			for a in sweep:
				if not _alive():
					break
				Telegraph.spawn(fx(), {"caster": self, "pos": global_position, "shape": "cone", "dir": to.rotated(a), "arc": 48.0, "radius": hit_radius + 210.0,
					"dur": 0.8 * quick, "color": element_color, "on_fire": _strike.bind(1.15)})
				await _wait((0.8 if pattern == "breath" else 0.5) * quick)
			await _wait(0.5)
			if _alive() and dungeon != null and pattern == "breath3":
				Telegraph.spawn(fx(), {"caster": self, "pos": player.global_position, "shape": "circle", "radius": 70.0, "dur": 0.9 * quick,
					"color": element_color, "on_fire": _strike.bind(0.9)})
				await _wait(0.9 * quick)
		"charge":
			var length := 230.0
			Telegraph.spawn(fx(), {"caster": self, "pos": global_position, "shape": "line", "dir": to, "length": length, "width": hit_radius * 2.0 + 8.0,
				"dur": 0.7 * quick, "color": element_color, "on_fire": _strike.bind(1.0)})
			await _wait(0.7 * quick)
			if _alive():
				var dest := global_position
				for step in range(1, 11):      # 벽·절벽에 닿기 전까지만 돌진한다
					var cand: Vector2 = global_position + to * length * step / 10.0
					if dungeon != null and dungeon.walk_solid(cand):
						break
					dest = cand
				Sfx.play("dash", 0.6)
				create_tween().tween_property(self, "global_position", dest, 0.16)
			await _wait(0.5)
		"slam", "slam3":
			for i in (3 if pattern == "slam3" else 1):
				if not _alive():
					break
				Telegraph.spawn(fx(), {"caster": self, "pos": player.global_position, "shape": "circle", "radius": 58.0, "dur": 0.85 * quick,
					"color": element_color, "on_fire": _strike.bind(1.0)})
				await _wait(0.45 if pattern == "slam3" else 0.85 * quick)
			await _wait(0.6)
		"lines3":
			for a in [-0.45, 0.0, 0.45]:
				Telegraph.spawn(fx(), {"caster": self, "pos": global_position, "shape": "line", "dir": to.rotated(a), "length": 320.0, "width": 22.0,
					"dur": 0.85 * quick, "color": element_color, "on_fire": _strike.bind(0.9)})
			await _wait(0.85 * quick + 0.4)
		"shockwave3":
			for i in 3:
				if not _alive():
					break
				Telegraph.spawn(fx(), {"caster": self, "pos": global_position, "shape": "ring", "inner": 20.0 + i * 55.0, "radius": 75.0 + i * 55.0,
					"dur": 0.7 * quick, "color": Color(0.4, 0.75, 1.0), "on_fire": _strike.bind(0.9)})
				await _wait(0.5)
			await _wait(0.5)
		"fan":
			for volley in 3:
				if not _alive():
					break
				_flash = 0.5
				var d: Vector2 = player.center() - center()
				for a in [-0.5, -0.25, 0.0, 0.25, 0.5]:
					_shoot(d.rotated(a), 0.5, 170.0)
				await _wait(0.45)
		"barrage":
			for wave in (2 if phase > 1 else 1):
				if not _alive():
					break
				var n := 14
				for i in n:
					_shoot(Vector2.from_angle(TAU * (i + 0.5 * wave) / n), 0.5, 120.0)
				Sfx.play("magic", 0.6)
				await _wait(0.55)
		"summon":
			say("소환", element_color)
			Sfx.play("skill", 0.7)
			if dungeon != null and dungeon.add_count() < 5:
				for i in (3 if phase > 1 else 2):
					dungeon.spawn_add(String(boss.get("summon", "")), global_position + Vector2.from_angle(randf() * TAU) * 60.0)
			await _wait(0.7)
		"lava":
			say("과열", Color(1.0, 0.5, 0.2))
			if dungeon != null:
				for i in 2:
					# 보스가 만든 용암은 0.9초 동안 깜빡이며 달아오른 뒤에야 피해를 주고(발밑에 생겨도 피할 틈), 8초 뒤 식어 사라진다.
					# 전에는 예고 없이 곧바로 피해를 주고 끝까지 남아 쌓여서 싸울 자리가 없어졌다
					dungeon.add_hazard({"kind": "lava", "rect": Rect2(-64, -16, 128, 32) if i == 0 else Rect2(-16, -64, 32, 128),
						"pos": player.global_position + Vector2.from_angle(randf() * TAU) * 50.0, "life": 8.0, "warm": 0.9, "ratio": 0.035}, room)
			await _wait(0.8)
	_busy = false
	_cd = randf_range(1.0, 1.5) * quick
