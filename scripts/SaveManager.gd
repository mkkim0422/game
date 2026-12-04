extends Node
## 로컬 세이브/로드(자동 로드 이름: Save). user://savegame.json 한 파일에 진행 상황을 통째로 적는다.
## - 저장은 임시 파일에 먼저 쓰고 이름을 바꿔치기한다(쓰다가 꺼져도 기존 저장이 남는다). 직전 저장은 .bak 으로 남긴다.
## - 읽을 때 본 파일이 깨졌으면 .bak 을 읽는다.
## - 개발용 인자(-- --shot=… 등)로 실행한 자동 테스트는 실제 저장을 건드리지 않는다. --save=이름 을 줄 때만 user://이름.json 에 쓴다.

const DEFAULT := "savegame"

var last_error := ""
var loaded := false          # 이번 실행에서 저장을 불러왔는가


func path() -> String:
	return "user://%s.json" % Game.dev.get("save", DEFAULT)


func enabled() -> bool:
	return Game.dev.is_empty() or Game.dev.has("save")


## 지금 저장 파일에 써도 되는가. 관리자 패널의 '본캐 세이브 보호'가 켜져 있으면 쓰지 않는다(읽기는 그대로)
func write_allowed() -> bool:
	return enabled() and not Game.admin_save_guard


func has_save() -> bool:
	return enabled() and (FileAccess.file_exists(path()) or FileAccess.file_exists(path() + ".bak"))


func save() -> bool:
	var in_arena: bool = String(Game.run.get("stage", {}).get("mode", "")) == "arena"
	if not write_allowed() or (not Game.run.is_empty() and not in_arena):
		return false         # 던전 한 판 도중에는 저장하지 않는다(귀환하면 저장). 사냥터는 끝이 없는 판이라 언제든 저장한다
	var data := Game.to_save()
	data["saved_at"] = Time.get_datetime_string_from_system()
	var tmp := path() + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		last_error = "저장 파일을 열 수 없음 (%d)" % FileAccess.get_open_error()
		push_warning(last_error)
		return false
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	# 직전 저장을 .bak 으로 남긴 뒤 임시 파일을 본 파일 자리로 옮긴다. 도중에 꺼져도 .bak 이 남아 있어 읽을 수 있다
	if FileAccess.file_exists(path()):
		DirAccess.copy_absolute(path(), path() + ".bak")
		DirAccess.remove_absolute(path())
	var err := DirAccess.rename_absolute(tmp, path())
	if err != OK:
		last_error = "저장 파일 교체 실패 (%d)" % err
		push_warning(last_error)
		return false
	return true


func _read(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


## 저장 파일의 요약(타이틀 화면 표시용). 없으면 빈 사전
func peek() -> Dictionary:
	if not enabled():
		return {}
	var d := _read(path())
	return d if not d.is_empty() else _read(path() + ".bak")


func load_game() -> bool:
	var d := peek()
	if d.is_empty():
		return false
	Game.from_save(d)
	loaded = true
	return true


## 새 게임을 시작하기 전에 기존 저장을 따로 보관한다(덮어써도 되돌릴 수 있게)
func backup_before_new_game() -> void:
	if not enabled():
		return
	if FileAccess.file_exists(path()):
		DirAccess.copy_absolute(path(), path().replace(".json", ".before_new_game.json"))
