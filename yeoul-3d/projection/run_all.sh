#!/bin/bash
# 실사 투영 파이프라인 전체 실행.
# 사용: ./run_all.sh 작업폴더
#   작업폴더/school/main_img.png  : 학교 홈페이지 전경 사진 (저장소에는 넣지 않음)
#   작업폴더/models/nomos.onnx    : 4xNomosWebPhoto ESRGAN (Hugging Face nesaorg/4xNomosWebPhoto_esrgan_fp32_opset17)
# 필요: BPY (bpy 가 깔린 파이썬), PY (opencv-contrib-python-headless, onnxruntime, pillow, numpy)
set -e
S=$(cd "$1" && pwd)
HERE=$(cd "$(dirname "$0")" && pwd)
BPY=${BPY:-python}
PY=${PY:-python}
mkdir -p "$S/proj"
$BPY "$HERE/../build_school.py" --view photo --w 1400 --h 420 --norender --blend "$S/proj/school_day.blend"
NOMOS_ONNX="$S/models/nomos.onnx" $PY "$HERE/upscale.py" "$S/school/main_img.png" "$S/proj/photo_x4_ai.png"
$BPY "$HERE/camfit.py" -- "$S/proj/school_day.blend" "$S" p0      # 첫 카메라로 실루엣 씨앗용 깊이
cp "$S/proj/cast_p0.npz" "$S/proj/cast_full.npz"
$PY "$HERE/segment.py" "$S"                                         # 하늘/건물 분리
$BPY "$HERE/camfit.py" -- "$S/proj/school_day.blend" "$S" fit       # 카메라 최적화 (실루엣 + 운동장 경계)
$BPY "$HERE/camfit.py" -- "$S/proj/school_day.blend" "$S" cast      # 최적 카메라로 깊이
$PY "$HERE/depthfix.py" "$S"                                        # 깊이 다듬기
$PY "$HERE/prep_tex.py" "$S"                                        # 텍스처 (사진, 하늘, 알파)
$PY "$HERE/entrance.py" "$S"                                        # 현관 층 분리 (진입 컷용)
NOMOS_ONNX="$S/models/nomos.onnx" $PY "$HERE/upscale.py" "$S/proj/photo_x4_ai.png" "$S/proj/entr_x16_ai.png" 3040,960,4440,1620
$PY "$HERE/tex8.py" "$S"                                            # 현관 주변 16배 → 8배 텍스처
$BPY "$HERE/projscene.py" -- "$S" check "$S/proj/check.png"         # 원래 각도 확인
$BPY "$HERE/projscene.py" -- "$S" anim "$S/proj/frames" 1920 804 wide,bwing,cylinder,sign
ENTR=1 SPP=4 MB=0.5 $BPY "$HERE/projscene.py" -- "$S" anim "$S/proj/frames" 1920 804 enter   # 현관 안으로
TEX8=1 ENTR=1 SPP=4 MB=0.5 $BPY "$HERE/projscene.py" -- "$S" anim "$S/proj/frames" 1920 804 enter4  # 20초 영상 첫 컷
$PY "$HERE/gold_alpha.py" "$S"                                      # 지붕 위 흰 하늘 조각 지운 알파
# 졸업식 20초 (확대 연출)
TEX8=1 ENTR=1 SPP=4 MB=0.5 ALPHATEX="$S/proj/tex_alpha_gold.png" \
  $BPY "$HERE/projscene.py" -- "$S" anim "$S/proj/frames" 1920 804 gradzoom
# 거미줄 스윙
$PY "$HERE/sky_clean.py" "$S"                                       # 하늘 위쪽 세로 줄 정리
TEX8=1 ENTR=1 SPP=4 MB=0.5 ALPHATEX="$S/proj/tex_alpha_gold.png" SKYTEX="$S/proj/tex_sky_clean.png" \
  $BPY "$HERE/projscene.py" -- "$S" anim "$S/proj/frames" 1920 804 swing
$PY "$HERE/sfx.py" "$S" "$HERE/projscene.py" "$S/sfx_swing.wav" 20
ORDER="wide bwing cylinder sign enter" FADE_OUT=0.45 FADE_HOLD=0.6 \
  "$HERE/make_video.sh" "$S/proj/frames" "$S/yeoul_real.mp4"
"$HERE/make_grad.sh" "$S/proj/frames" "$S/school/media/song.mp3" "$S/yeoul_graduation20.mp4"   # 교가는 학교 홈페이지에서
CUT=swing SFX="$S/sfx_swing.wav" "$HERE/make_grad.sh" "$S/proj/frames" "$S/school/media/song.mp3" "$S/yeoul_swing20.mp4"
