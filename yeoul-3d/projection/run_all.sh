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
$BPY "$HERE/projscene.py" -- "$S" check "$S/proj/check.png"         # 원래 각도 확인
for sh in wide bwing cylinder entrance sign outro; do
  $BPY "$HERE/projscene.py" -- "$S" shot $sh "$S/proj/frames" 1920 804
done
"$HERE/make_video.sh" "$S/proj/frames" "$S/yeoul_real.mp4"
