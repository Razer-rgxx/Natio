class_name Recipes
extends RefCounted
## 앱 조합표. 부품 2개가 맞으면 그 앱, 거기에 아무 부품 하나를 더 넣으면 강화(power 1.5).
## 순서는 안 따진다. 같은 부품들로 두 가지가 다 되면 아래쪽(드문 것)이 이긴다.
## 찾은 앱은 도감(Game.dex)에 남아서 다음 판에도 이름이 보인다. 못 찾은 건 "???".

const LIST := [
	{"id": "sword", "name": "팝업 대검", "parts": ["strip", "x"]},
	{"id": "virus", "name": "무한 대기 바이러스", "parts": ["check", "ring"]},
	{"id": "bomb", "name": "스피커 폭탄", "parts": ["slider", "warn"]},
	{"id": "zip", "name": "압축기", "parts": ["folder", "scroll"]},
	{"id": "taskkill", "name": "작업 끝내기", "parts": ["kill", "x"]},
]
const POWER_UP := 1.5


## {"recipe": 조합, "power": 세기} / 안 맞으면 빈 사전
static func find(kinds: Array) -> Dictionary:
	var best := {}
	for r in LIST:
		var left := kinds.duplicate()
		var ok := true
		for k in r["parts"]:
			var i := left.find(k)
			if i < 0:
				ok = false
				break
			left.remove_at(i)
		if ok and left.size() <= 1:
			best = {"recipe": r, "power": 1.0 if left.is_empty() else POWER_UP}
	return best


static func by_id(id: String) -> Dictionary:
	for r in LIST:
		if r["id"] == id:
			return r
	return {}


## 앱 물체를 만든다 (월드에 넣는 건 부른 쪽이)
static func make(id: String, power := 1.0) -> UiBody:
	if id == "sword":
		var s := AdStrip.new()
		s.uses = 3 if power > 1.0 else 2
		return s
	var a := AppItem.new()
	a.kind = id
	a.power = power
	return a
