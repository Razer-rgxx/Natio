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

`--look cine`을 주면 노을·안개·창문 불빛이 들어간 시네마틱 모드가 되고, `--shot`으로 컷 카메라를 고를 수 있어요. 다만 코드로 그린 건물이라 실사처럼 보이지는 않아요.

## 실사 투영 (`projection/`)

코드로 그린 건물 대신 **실제 사진 픽셀**을 3D 위에 입히는 방식이에요. 영화 VFX의 카메라 프로젝션과 같은 원리예요.

1. `upscale.py`: 홈페이지 사진(1400×420)을 웹 사진용 ESRGAN(4xNomosWebPhoto)으로 4배 확대해요.
2. `segment.py`: 하늘과 건물을 GrabCut으로 나눠요. 모델 실루엣을 씨앗으로 쓰고, 배너 글씨와 꽃 그림은 뺍니다.
3. `camfit.py`: 모델 실루엣과 운동장 경계가 사진에 겹치도록 사진 카메라를 최적화해요(현재 실루엣 91%, 운동장 89%). 그다음 픽셀마다 깊이를 뽑아요.
4. `depthfix.py`: 슈퍼픽셀마다 평면을 맞춰 깊이 경계를 사진 경계에 붙여요. 나무는 화단에, 울타리 위는 울타리 뒤에, 아래는 운동장 바닥에 둡니다.
5. `prep_tex.py`: 건물 텍스처(AI 확대 72% + 일반 확대 28%), 건물을 지운 하늘, 4배 해상도 실루엣 알파를 만들어요.
6. `projscene.py`: 깊이 메쉬에 사진을 그대로 입히고(조명 없음), 컷 카메라로 렌더해요.
7. `make_video.sh`: 컷들을 이어 2.39:1 레터박스 영상으로 만들어요.

원래 사진 각도에서 렌더하면 건물 부분이 사진과 색 97.4%, 구조 유사도(SSIM) 0.961로 일치해요. 사진은 한 장(정면 한쪽)이라 카메라는 그 주변에서만 움직일 수 있어요(좌우 몇 m, 앞으로 10 m 안팎, 위아래 화각 약 21°).

```bash
BPY=…/bpy-python PY=…/opencv-python ./projection/run_all.sh 작업폴더
```

## 출처

- 지도 데이터: © OpenStreetMap contributors, ODbL (`data/plan.json`)
- 글꼴: 나눔고딕 ExtraBold, SIL Open Font License (`fonts/NanumGothicEB.ttf`)
- 확대 모델: 4xNomosWebPhoto ESRGAN (Hugging Face `nesaorg/4xNomosWebPhoto_esrgan_fp32_opset17`), 저장소에는 넣지 않음
