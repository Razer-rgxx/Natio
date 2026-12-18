extends Node2D
## 마우스 커서 (픽셀). 평소 화살표, 잡을 수 있는 것 위에서는 편 손, 들고 있으면 쥔 손.

const ARROW := [
	"X.........",
	"XX........",
	"XWX.......",
	"XWWX......",
	"XWWWX.....",
	"XWWWWX....",
	"XWWWWWX...",
	"XWWWWWWX..",
	"XWWWWWWWX.",
	"XWWWWXXXXX",
	"XWWXWX....",
	"XWX.XWX...",
	"XX..XWX...",
	"X....XWX..",
	".....XX...",
]
const OPEN := [
	"....XX......",
	"...XWWXXX...",
	"...XWWXWWX..",
	".XXXWWXWWXX.",
	"XWWXWWXWWXWX",
	"XWWXWWXWWXWX",
	"XWWWWWWWWWWX",
	".XWWWWWWWWWX",
	".XWWWWWWWWX.",
	"..XWWWWWWWX.",
	"..XWWWWWWX..",
	"...XWWWWWX..",
	"...XXXXXXX..",
]
const CLOSED := [
	"....XXXXX...",
	"..XXWWXWWXX.",
	".XWWXWWXWWWX",
	".XWWWWWWWWWX",
	"XWXWWWWWWWWX",
	"XWWWWWWWWWWX",
	".XWWWWWWWWX.",
	"..XWWWWWWWX.",
	"..XWWWWWWX..",
	"...XWWWWWX..",
	"...XXXXXXX..",
]

const POINT := [
	"....XX......",
	"...XWWX.....",
	"...XWWX.....",
	"...XWWXXX...",
	"...XWWXWWXX.",
	".XXXWWXWWXWX",
	"XWWXWWWWWXWX",
	"XWWWWWWWWWWX",
	".XWWWWWWWWWX",
	"..XWWWWWWWX.",
	"..XWWWWWWWX.",
	"...XWWWWWX..",
	"...XXXXXXX..",
]

## 사람이 팝업 조각 검을 쥐고 있을 때: 벨 방향을 겨누는 십자
const AIM := [
	"....XXX....",
	"....XWX....",
	"....XWX....",
	"....XWX....",
	"XXXXX.XXXXX",
	"XWWW...WWWX",
	"XXXXX.XXXXX",
	"....XWX....",
	"....XWX....",
	"....XWX....",
	"....XXX....",
]

var shape := "arrow"   # arrow 화살표 / open 잡을 수 있음 / closed 잡는 중 / point 누를 수 있는 버튼 / fling 방금 던짐 / blade 조각 검으로 겨눔
var vel := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	var tm = Game.hand.test_mouse if is_instance_valid(Game.hand) else null
	position = (tm if tm != null else get_viewport().get_mouse_position()).floor()
	if Game.state == Game.State.RESULT or get_tree().paused:
		shape = "arrow"
	queue_redraw()


func _draw() -> void:
	var art: Array = ARROW
	var hot := Vector2.ZERO
	if shape == "open":
		art = OPEN
		hot = Vector2(6, 6)
	elif shape == "closed":
		art = CLOSED
		hot = Vector2(6, 5)
	elif shape == "point":
		art = POINT
		hot = Vector2(4, 0)
	elif shape == "fling":
		art = OPEN
		hot = Vector2(6, 6)
		# 던진 쪽 반대로 바람 줄 세 가닥
		var d := vel.normalized() if vel.length() > 1.0 else Vector2.RIGHT
		var n := Vector2(-d.y, d.x)
		for i in 3:
			var o := (-d * 9.0 + n * (i - 1) * 4.0).round()
			for k in 4:
				var p := (o - d * k * 1.5).round()
				draw_rect(Rect2(p, Vector2(1, 1)), Color(Game.TEXT, 0.8 - k * 0.18))
	elif shape == "blade":
		art = AIM
		hot = Vector2(5, 5)
	var white := Game.TEXT if shape != "blade" else Game.PINK
	var black := Color(0.05, 0.04, 0.08)
	for y in art.size():
		var row: String = art[y]
		for x in row.length():
			var c := row[x]
			if c == "X":
				draw_rect(Rect2(x - hot.x, y - hot.y, 1, 1), black)
			elif c == "W":
				draw_rect(Rect2(x - hot.x, y - hot.y, 1, 1), white)
