# 전주여울초등학교 3D 모델 (작업 중)

장기자랑용으로 만드는 전주여울초등학교 3D 장면이에요. Blender 5.x를 Python(`bpy`)으로 돌려 만듭니다.

- 목표 그림: 학교 홈페이지(school.jbedu.kr/yeoul) 첫 화면의 전경 사진. 사진 자체는 저장소에 넣지 않았어요.
- 건물 배치: OpenStreetMap 윤곽을 바탕으로 했고, 서쪽 동(노란 원통, 주황 타워)은 사진에 맞게 옮겼어요.

## 실행

```bash
pip install bpy==5.3.1          # Python 3.13
python build_school.py --view photo --out renders/photo.png --w 1400 --h 420 --samples 64
python build_school.py --view hero  --out renders/hero.png  --w 1920 --h 1080 --samples 64
python build_school.py --view air   --out renders/air.png   --w 1920 --h 1080 --samples 64 --blend yeoul.blend
```

`--view`: `photo`(홈페이지 사진과 같은 구도), `hero`(16:9 지상), `air`(드론), `front`

## 출처

- 지도 데이터: © OpenStreetMap contributors, ODbL (`data/plan.json`)
- 글꼴: 나눔고딕 ExtraBold, SIL Open Font License (`fonts/NanumGothicEB.ttf`)
