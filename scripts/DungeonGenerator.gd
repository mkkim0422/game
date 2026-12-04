class_name DungeonGenerator
extends RefCounted
## 96px 블록 격자 위에 방과 복도를 놓아 던전 한 판의 구조를 만든다.
## 시작 방 → 전투 방들 → 보스 방(보스 스테이지) 또는 보상 방. 방은 오른쪽·아래·위로 이어진다.
##
## 결과: {
##   "cells": {Vector2i: true}   바닥 칸
##   "rooms": [{"kind": start|combat|trap|boss|reward, "rect": Rect2i(칸), "doors": [Vector2i], "hazards": [...],
##              "geo": {...}}]   ← 입체 방에만 있다 (_geo 참고, 전부 픽셀 좌표)
## 입체 방 4종: dais(계단 단상) · moat(해자와 다리) · gallery(외곽 회랑) · pillars(기둥 엄폐 투기장).
## 한 판 안에서 4종을 섞은 주머니에서 차례로 꺼내 고르게 나오게 한다.
##   "act": 1~3
## }

const CELL := 96
const GAP := 2                # 방 사이 복도 길이(칸)
const HAZARD_BY_ACT := {1: "poison", 2: "lava", 3: "void"}
const TEMPLATES := ["dais", "moat", "gallery", "pillars"]
const FLAT_CHANCE := 0.12     # 전투 방이 그냥 평지 방으로 남을 확률
const STEP := 32              # 단차 절벽 면의 높이(px)


static func generate(st: Dictionary, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var act := int(st["act"])
	var treasure: bool = st.get("mode", "") == "treasure"
	var plain: bool = not st.has("mode")
	var floor_n := int(Game.run.get("floor", 1))
	var kinds: Array = ["start"]
	# 한 층: 본길(시작 → 전투 방 4개 → 계단 방, 3층은 보스 방) + 위아래로 갈라진 특수 방 7~8개 = 13~14개
	var n_rooms := int(st["rooms"]) if st.has("mode") else 4
	for i in n_rooms:
		kinds.append("trap" if treasure else "combat")
	if plain:
		kinds.append("boss" if floor_n >= 3 else "stairs")
	else:
		kinds.append("boss" if st.has("boss") else "reward")
	if st.get("mode", "") == "ranch":      # 비밀 목장: 탁 트인 큰 방 하나
		kinds = ["ranch"]
	if st.get("mode", "") == "arena":      # 방치형 사냥터: 장애물 없는 넓은 전장 하나
		kinds = ["arena"]

	var cells: Dictionary = {}
	var corridor: Dictionary = {}
	var rooms: Array = []
	for kind in kinds:
		var size := _room_size(kind, rng)
		var rect := Rect2i(Vector2i.ZERO, size)
		var path: Array = []
		if not rooms.is_empty():
			var prev: Rect2i = rooms[-1]["rect"]
			var placed := false
			for attempt in 40:
				var dir: String = ["right", "right", "right", "down", "up"][rng.randi() % 5] if attempt < 24 and not plain else "right"
				var cand := _place(prev, size, dir, rng)
				rect = cand["rect"]
				path = cand["path"]
				if _is_free(rect, path, rooms, corridor):
					placed = true
					break
			if not placed:
				# 마지막 수단: 지금까지의 모든 방보다 오른쪽에 놓는다
				var far := prev.end.x
				for r in rooms:
					far = maxi(far, r["rect"].end.x)
				var row := prev.position.y + rng.randi() % prev.size.y
				rect = Rect2i(Vector2i(far + GAP, row - size.y / 2), size)
				path = []
				for x in range(prev.end.x, rect.position.x):
					path.append(Vector2i(x, row))
		for c in path:
			corridor[c] = true
			cells[c] = true
		for x in range(rect.position.x, rect.end.x):
			for y in range(rect.position.y, rect.end.y):
				cells[Vector2i(x, y)] = true
		var room := {"kind": kind, "rect": rect, "doors": [], "hazards": []}
		if not path.is_empty():
			room["doors"].append(path[-1])
			rooms[-1]["doors"].append(path[0])
		rooms.append(room)

	# 측면 방: 본길 방에서 위·아래로 갈라져 나온 방. 비룡 둥지(2~3층) · 피의 석상 · 보물 방 · 타로 제단 2 · 필드 신단 2 · 정화의 샘
	if plain:
		var main_n := rooms.size()
		var want: Array = []
		if floor_n >= 2 or Game.dev.has("lair") or String(Game.run.get("warp", "")).begins_with("lair_"):
			want.append("lair")
		want.append_array(["statue", "treasure", "shrine", "shrine", "fshrine", "fshrine", "fountain"])
		var slots: Array = []
		for i in range(0, main_n - 1):
			slots.append([i, "up"])
			slots.append([i, "down"])
		for kind in want:
			for i in range(slots.size() - 1, 0, -1):
				var j := rng.randi() % (i + 1)
				var tmp = slots[i]
				slots[i] = slots[j]
				slots[j] = tmp
			var done := false
			for s in slots:
				if kind == "lair" and int(s[0]) < 2:      # 둥지는 입구에서 먼 외곽에
					continue
				for attempt in 4:
					var cand := _place(rooms[s[0]]["rect"], _room_size(kind, rng), s[1], rng)
					if not _is_free(cand["rect"], cand["path"], rooms, corridor, s[0]):
						continue
					for c in cand["path"]:
						corridor[c] = true
						cells[c] = true
					var sr: Rect2i = cand["rect"]
					for x in range(sr.position.x, sr.end.x):
						for y in range(sr.position.y, sr.end.y):
							cells[Vector2i(x, y)] = true
					rooms.append({"kind": kind, "rect": sr, "doors": [cand["path"][-1]], "hazards": [], "parent": s[0]})
					rooms[s[0]]["doors"].append(cand["path"][0])
					done = true
					break
				if done:
					slots.erase(s)
					break

	# 방 구조는 문 위치가 다 정해진 뒤에 고른다(해자가 문 앞을 가로막지 않게)
	var forced: String = Game.dev.get("room", Game.dev.get("terrace", ""))      # --room=dais|moat|gallery|pillars|flat (테스트용)
	forced = {"pit": "gallery", "none": "flat"}.get(forced, forced)
	var bag: Array = []
	for room in rooms:
		if room["kind"] == "combat":
			var pick := forced
			if pick == "":
				if bag.is_empty():
					bag = TEMPLATES.duplicate()
					for i in range(bag.size() - 1, 0, -1):
						var j := rng.randi() % (i + 1)
						var tmp = bag[i]
						bag[i] = bag[j]
						bag[j] = tmp
				pick = bag.pop_back()
				if rng.randf() < FLAT_CHANCE:
					pick = "flat"
			if pick != "flat":
				room["geo"] = _geo(pick, room, act, rng)
		if room["kind"] == "combat" or room["kind"] == "trap" or room["kind"] == "boss":
			room["hazards"] = _hazards(room, act, treasure, rng)
	return {"cells": cells, "rooms": rooms, "act": act, "corridor": corridor}


static func _room_size(kind: String, rng: RandomNumberGenerator) -> Vector2i:
	match kind:
		"start", "reward", "stairs", "treasure":
			return Vector2i(4, 3)
		"shrine", "fshrine", "fountain":
			return Vector2i(3, 3)
		"statue":
			return Vector2i(5, 4)
		"lair":
			return Vector2i(10, 8)        # 보스 방의 1.5배쯤 되는 투기장
		"ranch":
			return Vector2i(16, 11)
		"arena":
			return Vector2i(26, 18)      # 화면 밖 360도에서 몰려오도록 넓게
		"boss":
			return Vector2i(8, 6)
		"trap":
			return Vector2i(rng.randi_range(6, 7), 3)
	return Vector2i(rng.randi_range(5, 7), rng.randi_range(4, 5))


## prev 옆에 size 크기 방을 놓을 자리와 둘을 잇는 직선 복도 칸들
static func _place(prev: Rect2i, size: Vector2i, dir: String, rng: RandomNumberGenerator) -> Dictionary:
	var rect := Rect2i()
	var path: Array = []
	if dir == "right":
		var y := rng.randi_range(prev.position.y - size.y + 1, prev.end.y - 1)
		rect = Rect2i(Vector2i(prev.end.x + GAP, y), size)
		var row := rng.randi_range(maxi(prev.position.y, y), mini(prev.end.y, y + size.y) - 1)
		for x in range(prev.end.x, rect.position.x):
			path.append(Vector2i(x, row))
	else:
		var x2 := rng.randi_range(prev.position.x - size.x + 1, prev.end.x - 1)
		var col := rng.randi_range(maxi(prev.position.x, x2), mini(prev.end.x, x2 + size.x) - 1)
		if dir == "down":
			rect = Rect2i(Vector2i(x2, prev.end.y + GAP), size)
			for y2 in range(prev.end.y, rect.position.y):
				path.append(Vector2i(col, y2))
		else:
			rect = Rect2i(Vector2i(x2, prev.position.y - GAP - size.y), size)
			for y3 in range(prev.position.y - 1, rect.end.y - 1, -1):
				path.append(Vector2i(col, y3))
	return {"rect": rect, "path": path}


## 새 방과 복도가 기존 방·복도와 한 칸 이상 떨어져 있는가
static func _is_free(rect: Rect2i, path: Array, rooms: Array, corridor: Dictionary, from := -1) -> bool:
	var grown := rect.grow(1)
	if from < 0:
		from = rooms.size() - 1
	for i in rooms.size():
		var other: Rect2i = rooms[i]["rect"]
		if grown.intersects(other):
			return false
		# 복도는 출발한 방을 빼고는 어떤 방 옆도 스치면 안 된다
		if i != from:
			for c in path:
				if other.grow(1).has_point(c):
					return false
	for c in corridor:
		if grown.has_point(c):
			return false
		for pc in path:      # 새 복도가 기존 복도와 나란히 붙어도 안 된다
			if absi(pc.x - c.x) <= 1 and absi(pc.y - c.y) <= 1:
				return false
	return true


static func _hazards(room: Dictionary, act: int, treasure: bool, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var rect: Rect2i = room["rect"]
	var area := Rect2(Vector2(rect.position) * CELL, Vector2(rect.size) * CELL)
	var mid := area.get_center()
	var kind: String = HAZARD_BY_ACT[act]
	var count := rng.randi_range(2, 3) if room["kind"] != "boss" else 2
	if treasure:
		count = 5
	for i in count:
		for attempt in 20:
			var h := {"kind": kind}
			if treasure and i % 2 == 0:
				h["kind"] = "spike"
			var p := Vector2(rng.randf_range(area.position.x + 70, area.end.x - 70), rng.randf_range(area.position.y + 70, area.end.y - 70))
			if h["kind"] == "lava" or h["kind"] == "spike":
				var long := rng.randf_range(96, 176) if h["kind"] == "lava" else 72.0
				var size := Vector2(long, 32) if rng.randf() < 0.5 else Vector2(32, long)
				if h["kind"] == "spike":
					size = Vector2(48, 96) if treasure else Vector2(72, 48)
				h["rect"] = Rect2(-size * 0.5, size)
				h["radius"] = size.length() * 0.5
			else:
				h["radius"] = rng.randf_range(26, 34) if h["kind"] == "poison" else 42.0
			h["pos"] = p
			# 방 한가운데(석상·보스 자리)와 다른 함정, 문 앞은 피한다
			var ok := p.distance_to(mid) > float(h["radius"]) + 60.0 or treasure
			if room.has("geo"):
				# 절벽·구덩이·기둥 안이나 계단·다리 위, 석상 자리에는 함정을 두지 않는다
				var g: Dictionary = room["geo"]
				var pad := float(h["radius"]) + 22.0
				var keep: Array = g["blocked"].duplicate()
				for sdef in g["stairs"]:
					keep.append(sdef["rect"])
				for bdef in g["bridges"]:
					keep.append(bdef["rect"])
				for k in keep:
					if k.grow(pad).has_point(p):
						ok = false
				if p.distance_to(g["spot"]) < float(h["radius"]) + 50.0:
					ok = false
			for other in out:
				if p.distance_to(other["pos"]) < float(h["radius"]) + float(other["radius"]) + 24.0:
					ok = false
			for d in room["doors"]:
				if p.distance_to((Vector2(d) + Vector2(0.5, 0.5)) * CELL) < float(h["radius"]) + 110.0:
					ok = false
			if ok:
				out.append(h)
				break
	return out


# ---------------------------------------------------------------- 입체 방 구조
## 한 줄(절벽 면·턱·구덩이)을 gaps([시작, 끝] 축 좌표) 자리만 비우고 막는다. 비운 자리는 gates에 적는다(계단·다리가 놓이는 통로).
static func _split(g: Dictionary, line: Rect2, gaps: Array, vertical: bool, rim: bool) -> void:
	var a := line.position.y if vertical else line.position.x
	var end := line.end.y if vertical else line.end.x
	gaps.sort_custom(func(m, n) -> bool: return m[0] < n[0])
	var pieces: Array = []
	for gap in gaps:
		pieces.append([a, gap[0]])
		g["gates"].append(Rect2(line.position.x, gap[0], line.size.x, gap[1] - gap[0]) if vertical else Rect2(gap[0], line.position.y, gap[1] - gap[0], line.size.y))
		a = gap[1]
	pieces.append([a, end])
	for pc in pieces:
		if pc[1] - pc[0] < 1.0:
			continue
		var r := Rect2(line.position.x, pc[0], line.size.x, pc[1] - pc[0]) if vertical else Rect2(pc[0], line.position.y, pc[1] - pc[0], line.size.y)
		g["blocked"].append(r)
		if rim:
			g["rims"].append(r)


## 방 하나의 입체 구조. 전부 픽셀 좌표.
##   blocked: 걸어서 못 지나가는 곳(절벽 면·턱·구덩이·기둥)   cover: 그중 투사체도 막는 곳(기둥)
##   high / low: 한 단 높은/낮은 바닥   faces: 남쪽으로 보이는 절벽 면   rims: 얇은 턱   rail: 턱 위에 난간을 그린다
##   stairs: [{rect, dir: v|h}]   chasm: 구덩이   bridges: [{rect, dir: h|v}]   pillars: [{pos, type, rect}]
##   gates: 계단·다리 통로(누수 검사용)   probes: 구역마다 대표 지점 하나   spot: 석상이 서는 자리
static func _geo(kind: String, room: Dictionary, act: int, rng: RandomNumberGenerator) -> Dictionary:
	var rect: Rect2i = room["rect"]
	var R := Rect2(Vector2(rect.position) * CELL, Vector2(rect.size) * CELL)
	var g := {"kind": kind, "blocked": [], "cover": [], "high": [], "low": [], "faces": [], "rims": [], "rail": false, "stairs": [],
		"chasm": [], "bridges": [], "pillars": [], "gates": [], "probes": [], "spot": R.get_center()}
	if kind == "moat" and not _moat(g, room, R, rng):
		kind = "pillars"          # 문 때문에 해자를 팔 줄이 없으면 기둥 방으로
		g["kind"] = kind
	match kind:
		"dais":
			var mx := 1 if rect.size.x <= 5 else 2
			var plat := Rect2(R.position + Vector2(mx * CELL, CELL), R.size - Vector2(mx * 2 * CELL, 2 * CELL))
			var face := Rect2(plat.position.x, plat.end.y, plat.size.x, STEP)
			var n := 1 if plat.size.x <= 288.0 else 2
			var gaps: Array = []
			for i in n:
				var cx := plat.position.x + plat.size.x * (i + 1.0) / (n + 1.0)
				gaps.append([cx - 24.0, cx + 24.0])
				g["stairs"].append({"rect": Rect2(cx - 24.0, face.position.y, 48.0, STEP), "dir": "v"})
			_split(g, face, gaps, false, false)
			_split(g, Rect2(plat.position.x - 4, plat.position.y - 4, plat.size.x + 8, 8), [], false, true)
			var cy := plat.get_center().y
			_split(g, Rect2(plat.position.x - 4, plat.position.y, 8, plat.size.y + STEP), [[cy - 24.0, cy + 24.0]], true, true)
			_split(g, Rect2(plat.end.x - 4, plat.position.y, 8, plat.size.y + STEP), [[cy - 24.0, cy + 24.0]], true, true)
			g["stairs"].append({"rect": Rect2(plat.position.x - 34, cy - 24.0, 34, 48), "dir": "h"})
			g["stairs"].append({"rect": Rect2(plat.end.x, cy - 24.0, 34, 48), "dir": "h"})
			g["high"].append(plat)
			g["faces"].append(face)
			g["probes"] = [plat.get_center(), R.position + Vector2(40, 40)]
			g["spot"] = plat.get_center()
		"gallery":
			var low := R.grow(-80.0)
			var face2 := Rect2(low.position, Vector2(low.size.x, STEP))
			var n2 := 1 if low.size.x <= 330.0 else 2
			var gaps2: Array = []
			for i in n2:
				var cx2 := low.position.x + low.size.x * (i + 1.0) / (n2 + 1.0)
				gaps2.append([cx2 - 24.0, cx2 + 24.0])
				g["stairs"].append({"rect": Rect2(cx2 - 24.0, low.position.y, 48.0, STEP), "dir": "v"})
			_split(g, face2, gaps2, false, false)
			_split(g, Rect2(low.position.x - 4, low.end.y - 4, low.size.x + 8, 8), [], false, true)
			var cy2 := low.position.y + STEP + (low.size.y - STEP) * 0.5
			_split(g, Rect2(low.position.x - 4, low.position.y, 8, low.size.y), [[cy2 - 24.0, cy2 + 24.0]], true, true)
			_split(g, Rect2(low.end.x - 4, low.position.y, 8, low.size.y), [[cy2 - 24.0, cy2 + 24.0]], true, true)
			g["stairs"].append({"rect": Rect2(low.position.x, cy2 - 24.0, 34, 48), "dir": "h"})
			g["stairs"].append({"rect": Rect2(low.end.x - 34, cy2 - 24.0, 34, 48), "dir": "h"})
			g["low"].append(low)
			g["faces"].append(face2)
			g["rail"] = true
			g["spot"] = Vector2(low.get_center().x, cy2)
			g["probes"] = [g["spot"], R.position + Vector2(40, 40)]
		"pillars":
			_pillars(g, room, R, act, rng)
	return g


## 해자: 방을 끝에서 끝까지 가르는 폭 64px 구덩이와 그 위의 다리 2개. 문이 난 줄은 피한다. 팔 자리가 없으면 false
static func _moat(g: Dictionary, room: Dictionary, R: Rect2, rng: RandomNumberGenerator) -> bool:
	var rect: Rect2i = room["rect"]
	var cols: Array = []
	for x in range(rect.position.x + 2, rect.end.x - 2):
		var ok := true
		for d in room["doors"]:
			if d.x == x and (d.y < rect.position.y or d.y >= rect.end.y):
				ok = false
		if ok:
			cols.append(x)
	var rows: Array = []
	for y in range(rect.position.y + 1, rect.end.y - 1):
		var ok2 := true
		for d in room["doors"]:
			if d.y == y and (d.x < rect.position.x or d.x >= rect.end.x):
				ok2 = false
		if ok2:
			rows.append(y)
	if cols.is_empty() and rows.is_empty():
		return false
	var mid := R.get_center()
	if not cols.is_empty() and (rows.is_empty() or rng.randf() < 0.65):
		# 세로 해자. 7칸 방은 가끔 양옆 두 줄로 파서 가운데를 섬으로 만든다
		var picks: Array = [cols[cols.size() / 2]]
		if rect.size.x >= 7 and cols.has(rect.position.x + 2) and cols.has(rect.end.x - 3) and rng.randf() < 0.45:
			picks = [rect.position.x + 2, rect.end.x - 3]
		var edges: Array = [R.position.x]
		for i in picks.size():
			var ch := Rect2(picks[i] * CELL + 16.0, R.position.y, 64.0, R.size.y)
			var ys: Array = [R.position.y + R.size.y * 0.27, R.position.y + R.size.y * 0.73]
			if picks.size() == 2 and i == 1:
				ys = [mid.y]          # 두 번째 해자는 다리를 가운데 하나만: 지그재그로 건너게 된다
			var gaps: Array = []
			for by in ys:
				gaps.append([by - 24.0, by + 24.0])
				g["bridges"].append({"rect": Rect2(ch.position.x - 6, by - 24.0, ch.size.x + 12, 48), "dir": "h"})
			_split(g, ch, gaps, true, false)
			g["chasm"].append(ch)
			edges.append(ch.position.x)
			edges.append(ch.end.x)
		edges.append(R.end.x)
		var best := 0.0
		for i in range(0, edges.size(), 2):
			var w: float = edges[i + 1] - edges[i]
			g["probes"].append(Vector2(edges[i] + w * 0.5, mid.y))
			if w > best:
				best = w
				g["spot"] = Vector2(edges[i] + w * 0.5, mid.y)
	else:
		var row: int = rows[rng.randi() % rows.size()]
		var ch2 := Rect2(R.position.x, row * CELL + 16.0, R.size.x, 64.0)
		var gaps2: Array = []
		for bx in [R.position.x + R.size.x * 0.25, R.position.x + R.size.x * 0.75]:
			gaps2.append([bx - 24.0, bx + 24.0])
			g["bridges"].append({"rect": Rect2(bx - 24.0, ch2.position.y - 6, 48, ch2.size.y + 12), "dir": "v"})
		_split(g, ch2, gaps2, false, false)
		g["chasm"].append(ch2)
		var top := ch2.position.y - R.position.y
		var bot := R.end.y - ch2.end.y
		g["probes"] = [Vector2(mid.x, R.position.y + top * 0.5), Vector2(mid.x, ch2.end.y + bot * 0.5)]
		g["spot"] = g["probes"][0] if top >= bot else g["probes"][1]
	return true


## 기둥 엄폐 투기장: 대칭 4개·6개 또는 비대칭 배치. 기둥은 이동과 투사체를 모두 막는다
static func _pillars(g: Dictionary, room: Dictionary, R: Rect2, act: int, rng: RandomNumberGenerator) -> void:
	var c := R.get_center()
	var w := R.size.x
	var h := R.size.y
	var upright := "crystal" if act == 3 else "column"
	var want: Array = []      # [위치, 종류]
	match rng.randi() % 3:
		0:
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					want.append([c + Vector2(sx * w * 0.24, sy * h * 0.2), upright])
			want.append([c + Vector2(0, -h * 0.3), "chunk"])
			want.append([c + Vector2(0, h * 0.3), "chunk"])
		1:
			for sx in [-1.0, 0.0, 1.0]:
				for sy in [-1.0, 1.0]:
					want.append([c + Vector2(sx * w * 0.3, sy * h * 0.21), "chunk" if sx == 0.0 else upright])
		_:
			for i in rng.randi_range(5, 7):
				for attempt in 30:
					var p := Vector2(rng.randf_range(R.position.x + 90, R.end.x - 90), rng.randf_range(R.position.y + 90, R.end.y - 90))
					var ok := p.distance_to(c) > 70.0
					for o in want:
						if p.distance_to(o[0]) < 96.0:
							ok = false
					if ok:
						want.append([p, "chunk" if rng.randf() < 0.35 else upright])
						break
	for it in want:
		var p2: Vector2 = it[0].round()
		var near_door := false
		for d in room["doors"]:
			if p2.distance_to((Vector2(d) + Vector2(0.5, 0.5)) * CELL) < 135.0:
				near_door = true
		if near_door:
			continue
		var base := Rect2(p2 - Vector2(30, 10), Vector2(60, 20)) if it[1] == "chunk" else Rect2(p2 - Vector2(13, 9), Vector2(26, 18))
		g["pillars"].append({"pos": p2, "type": it[1], "rect": base})
		g["blocked"].append(base)
		g["cover"].append(base)
