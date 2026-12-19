class_name BladeArt
extends RefCounted
## 팝업 조각 검 그림 (픽셀). 바닥에 떨어진 조각과 손에 쥔 검이 같은 그림이다.
## 팝업 맨 위가 뜯겨 나온 것: × 버튼이 칼코등이(손잡이 앞 가로막이), 분홍 제목 띠가 칼날,
## 손잡이는 창 테두리 선. 날 끝은 비스듬히 부러져 뾰족하다.
## 오른쪽을 겨눈 모양으로 한 번 그려 두고, 돌려서 그린다.

const K := Color(0.08, 0.07, 0.12)          # 테두리
const W := Color(0.9, 0.86, 0.78)           # 창 테두리 선 (Game.LINE)
const W2 := Color(0.72, 0.68, 0.6)
const P := Color(0.98, 0.5, 0.74)           # 분홍 (Game.PINK)
const PL := Color(1.0, 0.72, 0.86)
const PD := Color(0.66, 0.27, 0.46)
const GRIP := Vector2(3, 6)                 # 쥐는 점 (그림 안 좌표)

const CHIP := 5.0                           # 한 번 쓰고 떨어진 조각은 칼끝이 이만큼 이가 빠져 있다

static var _tex := {}


## chipped = 한 번 쓰고 떨어진 조각 (칼끝 이빠짐, 금 하나 더)
static func tex(chipped := false) -> ImageTexture:
	if not _tex.has(chipped):
		var img := _paint()
		if chipped:
			_chip(img)
		_outline(img)
		_tex[chipped] = ImageTexture.create_from_image(img)
	return _tex[chipped]


## 쥐는 점에서 칼끝까지
static func reach(chipped := false) -> float:
	return tex().get_width() - GRIP.x - 2.0 - (CHIP if chipped else 0.0)


static func _chip(img: Image) -> void:
	var ends := [36, 35, 37, 34, 33]   # 날 줄마다 새로 끝나는 칸 (들쭉날쭉)
	for i in 5:
		for x in range(ends[i] + 1, img.get_width()):
			img.set_pixel(x, 4 + i, Color(0, 0, 0, 0))
	img.set_pixel(27, 5, PD)
	img.set_pixel(28, 6, PD)
	img.set_pixel(28, 7, PD)


static func _paint() -> Image:
	var img := Image.create(44, 13, false, Image.FORMAT_RGBA8)
	# 손잡이: 창 테두리 선
	for y in range(5, 8):
		for x in range(1, 6):
			img.set_pixel(x, y, W if (x + y) % 3 != 0 else W2)
	# × 버튼: 9칸 정사각, 모서리 따냄
	for y in range(2, 11):
		for x in range(6, 15):
			var corner := (x == 6 or x == 14) and (y == 2 or y == 10)
			if not corner:
				img.set_pixel(x, y, W)
	for d in 5:
		img.set_pixel(8 + d, 4 + d, K)
		img.set_pixel(12 - d, 4 + d, K)
	# 날: 위에서부터 테두리 선 / 밝은 분홍 / 분홍 / 분홍 / 어두운 분홍. 끝은 아랫줄부터 짧아진다
	var ends := [41, 41, 40, 38, 36]
	var cols := [W, PL, P, P, PD]
	for i in 5:
		for x in range(15, ends[i] + 1):
			img.set_pixel(x, 4 + i, cols[i])
	# 부러진 끝에 금 한 줄
	img.set_pixel(33, 6, PD)
	img.set_pixel(34, 7, PD)
	return img


## 비어 있는 칸 중 그림에 붙은 칸을 테두리 색으로
static func _outline(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var add: Array[Vector2i] = []
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and img.get_pixel(q.x, q.y).a > 0.0:
					add.append(Vector2i(x, y))
					break
	for p in add:
		img.set_pixel(p.x, p.y, K)
