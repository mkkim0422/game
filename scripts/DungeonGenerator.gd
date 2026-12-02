class_name DungeonGenerator
extends RefCounted
## 96px 블록 격자 위에 방과 복도를 놓아 던전 한 판의 구조를 만든다.
## 시작 방 → 전투 방들 → 보스 방(보스 스테이지) 또는 보상 방. 방은 오른쪽·아래·위로 이어진다.
##
## 결과: {
##   "cells": {Vector2i: true}   바닥 칸
##   "rooms": [{"kind": start|combat|trap|boss|reward, "rect": Rect2i(칸), "doors": [Vector2i], "hazards": [...],
##              "terrace": {"kind": dais|pit, "cells": Rect2i, "stairs": n}}]   ← 단차 방에만 있다
## 단차 방: 방 가운데가 한 단 높은 제단(dais)이거나 한 단 낮은 투기장(pit)이고, 계단으로만 오르내린다.
##   "act": 1~3
## }

const CELL := 96
const GAP := 2                # 방 사이 복도 길이(칸)
const HAZARD_BY_ACT := {1: "poison", 2: "lava", 3: "void"}
const TERRACE_CHANCE := 0.55  # 전투 방이 단차 방이 될 확률
const STEP := 32              # 단차 절벽 면의 높이(px)


static func generate(st: Dictionary, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var act := int(st["act"])
	var treasure: bool = st.get("mode", "") == "treasure"
	var kinds: Array = ["start"]
	for i in int(st["rooms"]):
		kinds.append("trap" if treasure else "combat")
	kinds.append("boss" if st.has("boss") else "reward")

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
				var dir: String = ["right", "right", "right", "down", "up"][rng.randi() % 5] if attempt < 24 else "right"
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
		var forced: String = Game.dev.get("terrace", "")      # --terrace=dais|pit|none (테스트용)
		if kind == "combat" and forced != "none" and (forced != "" or rng.randf() < TERRACE_CHANCE):
			# 가장자리 한두 칸은 평지로 남겨 문과 계단 앞이 막히지 않게 한다
			var mx := 1 if size.x <= 5 else 2
			var inner := Rect2i(rect.position + Vector2i(mx, 1), size - Vector2i(mx * 2, 2))
			room["terrace"] = {"kind": forced if forced != "" else ("dais" if rng.randf() < 0.5 else "pit"), "cells": inner,
				"stairs": 1 if inner.size.x <= 3 else 2}
		if not path.is_empty():
			room["doors"].append(path[-1])
			rooms[-1]["doors"].append(path[0])
		rooms.append(room)

	for room in rooms:
		if room["kind"] == "combat" or room["kind"] == "trap" or room["kind"] == "boss":
			room["hazards"] = _hazards(room, act, treasure, rng)
	return {"cells": cells, "rooms": rooms, "act": act}


static func _room_size(kind: String, rng: RandomNumberGenerator) -> Vector2i:
	match kind:
		"start", "reward":
			return Vector2i(4, 3)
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
static func _is_free(rect: Rect2i, path: Array, rooms: Array, corridor: Dictionary) -> bool:
	var grown := rect.grow(1)
	for i in rooms.size():
		var other: Rect2i = rooms[i]["rect"]
		if grown.intersects(other):
			return false
		# 복도는 바로 앞 방(출발점)을 빼고는 어떤 방 옆도 스치면 안 된다
		if i < rooms.size() - 1:
			for c in path:
				if other.grow(1).has_point(c):
					return false
	for c in corridor:
		if grown.has_point(c):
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
			if room.has("terrace"):
				# 단차 경계·계단 근처에는 함정을 두지 않는다
				var t: Rect2i = room["terrace"]["cells"]
				var plat := Rect2(Vector2(t.position) * CELL, Vector2(t.size) * CELL)
				var pad := float(h["radius"]) + 34.0
				var roomy := plat.size.x > pad * 2.0 and plat.size.y > pad * 2.0     # 구역이 좁으면 안쪽에도 두지 않는다
				if plat.grow(pad + STEP).has_point(p) and not (roomy and plat.grow(-pad).has_point(p)):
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
