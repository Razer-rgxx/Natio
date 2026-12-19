class_name Hint
extends Node2D
## 처음 한 번만 뜨는 조작 표시. 글로 설명하지 않고 마우스·키 그림만 그 물건 옆에 띄운다.
## 그 동작을 한 번 하면 다시는 안 뜬다 (저장됨).
##   kind = "lmb" / "rmb"  : 마우스 버튼 그림
##          "lmb2"         : 왼쪽 버튼이 톡톡 두 번 (더블클릭)
##          "aim"          : 들고 있는 것에서 광고창까지 점선 (던질 방향)
##          그 밖          : 키캡 (빈칸으로 나눔, 예 "A D")

var id := ""
var target: Node2D
var kind := "lmb"
var offset := Vector2(0, -20)
var done_check := Callable()   # true가 되면 다 배운 것: 저장하고 사라짐
var keep := Callable()         # false가 되면 그냥 사라짐 (다음에 또 뜸)
var t := 0.0


func _ready() -> void:
	z_index = 60
	top_level = true


func _process(delta: float) -> void:
	t += delta
	if done_check.is_valid() and done_check.call():
		Game.hint_done(id)
		queue_free()
		return
	if not is_instance_valid(target) or not target.is_inside_tree() or (keep.is_valid() and not keep.call()):
		queue_free()
		return
	global_position = target.global_position.round()
	queue_redraw()


func _draw() -> void:
	var on := int(t * 4.0) % 2 == 0
	var bob := Vector2(0, roundf(sin(t * 6.0) * 1.0))
	match kind:
		"lmb", "rmb":
			Px.mouse_icon(self, offset + bob, kind, on)
		"lmb2":
			var k := fmod(t, 0.9)
			var tap := k < 0.1 or (k > 0.2 and k < 0.3)
			Px.mouse_icon(self, offset + bob + Vector2(-5, 0), "lmb", tap)
			Px.text_outline(self, offset + bob + Vector2(1, -6), "×2", 10, Game.ACCENT if tap else Game.LINE, Game.font_small, Vector2(1, 1))
		"aim":
			if is_instance_valid(Game.boss) and Game.boss.is_open():
				var to: Vector2 = Game.boss.global_position - global_position
				var n := int(to.length() / 8.0)
				for i in range(1, n):
					if (i + int(t * 10.0)) % 2 == 0:
						var p := (to * float(i) / n).round()
						draw_rect(Rect2(p - Vector2(1, 1), Vector2(2, 2)), Color(Game.ACCENT, 0.8))
		_:
			Px.keycaps(self, offset + bob, kind.split(" ", false), on)
