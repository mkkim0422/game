class_name GearIcons
## [장비 · 성장]의 새 부위(투구·목걸이·장갑·신발) 아이콘. 그림 파일이 없어서 16×16 픽셀을 코드로 찍는다.
## 글자 지도: # 진한 테두리 · o 등급 색 · h 밝은 하이라이트 · d 어두운 등급 색 · g 금색 · . 투명. 등급이 오를수록 테두리 안쪽이 밝게 빛난다.

const MAPS := {
	"helm": [
		"................",
		"......####......",
		"....##oooo##....",
		"...#oohhoooo#...",
		"..#oohoooooood#.",
		"..#ohooooooood#.",
		"..#oooggggoood#.",
		"..#oo#gddg#ood#.",
		"..#oo#dddd#ood#.",
		"..#ooo####oood#.",
		"..#oood..dooo#..",
		"...#ood..doo#...",
		"....##....##....",
		"................",
		"................",
		"................"],
	"neck": [
		"................",
		"...##......##...",
		"..#gg#....#gg#..",
		"..#g#......#g#..",
		"...#g#....#g#...",
		"....#g#..#g#....",
		".....#g##g#.....",
		"......#gg#......",
		".....##oo##.....",
		"....#ohooo#.....",
		"...#ohhoood#....",
		"...#oooooodd#...",
		"....#ooood#.....",
		".....#ood#......",
		"......##........",
		"................"],
	"gloves": [
		"................",
		".....#.#.#......",
		"....#o#o#o#.....",
		"....#o#o#o#.....",
		"...##o#o#o#.....",
		"..#o#ooooo#.....",
		"..#ohoooooo#....",
		"..#ohooooood#...",
		"...#oooooood#...",
		"....#ooooodd#...",
		"....#gggggg#....",
		"....#gddddg#....",
		"....#gggggg#....",
		".....######.....",
		"................",
		"................"],
	"boots": [
		"................",
		"....######......",
		"....#ohoo#......",
		"....#ohoo#......",
		"....#oooo#......",
		"....#gggg#......",
		"....#oooo#......",
		"....#oooo#......",
		"....#ooood###...",
		"...#ohooooood#..",
		"...#oooooooodd#.",
		"...#oooooooodd#.",
		"...############.",
		"................",
		"................",
		"................"],
}

static var _cache: Dictionary = {}


static func icon(slot: String, grade: String) -> Texture2D:
	var key := slot + "|" + grade
	if _cache.has(key):
		return _cache[key]
	var base: Color = Game.GRADE_COLOR.get(grade, Color(0.8, 0.8, 0.85))
	var order: int = maxi(0, Game.GRADES.find(grade))
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var rows: Array = MAPS.get(slot, MAPS["helm"])
	for y in 16:
		var row: String = rows[y]
		for x in 16:
			var ch := row[x] if x < row.length() else "."
			var c := Color(0, 0, 0, 0)
			match ch:
				"#":
					c = Color(0.13, 0.11, 0.2)
				"o":
					c = base.darkened(0.1)
				"h":
					c = base.lightened(0.55)
				"d":
					c = base.darkened(0.45)
				"g":
					c = Color(0.95, 0.75, 0.25) if order < 3 else Color(1.0, 0.92, 0.55)
			img.set_pixel(x, y, c)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex
