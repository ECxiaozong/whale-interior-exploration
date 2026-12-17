extends RefCounted
## 心脏谱页与房间共享的唱片收藏、演奏成绩。沿用永久奖励记录，旧档不必重打闸门。
const PREFIX := "perm_music_"
const PEARL := "perm_music_pearl"
const FLIPS := ["perm_music_hat", "perm_music_flower", "perm_music_feather"]
const COLORS := [Color("#ff8399"), Color("#ffd06c"), Color("#87faff")]
const STAR := ["0001000","0011100","1111111","0111110","0011100","0110110","0100010"]
const TIGHT := 0.045

static func unlocked(records: Dictionary, key: String) -> bool:
	for id: String in records:
		if id.ends_with(":" + key):
			return true
	return false

static func grade_key(score: String, remix: bool, stars: int) -> String:
	return PREFIX + score + ("_b_" if remix else "_a_") + str(stars)

static func best(records: Dictionary, room_id: String, score: String, remix: bool) -> int:
	for stars in [3,2,1]:
		if records.has(room_id + ":" + grade_key(score, remix, stars)):
			return stars
	return 0

static func draw_stars(canvas: CanvasItem, pos: Vector2, count: int, tint: Color, spacing := 9) -> void:
	for i in 3:
		var ink := tint if i < count else Color("#445365")
		for y in STAR.size():
			for x in 7:
				if STAR[y][x] == "1":
					canvas.draw_rect(Rect2(pos + Vector2(i*spacing+x, y), Vector2.ONE), ink)
