#!/bin/bash
# 20초 졸업식 영상: 아침 학교 전경에서 등교(walkin) → 제자리에서 노을로 → 마지막 하교(leave) → 학교 전경 + 문구.
# 사용: ./make_grad.sh 프레임폴더 교가.mp3 출력.mp4
#   TITLE / SUB : 문구 (기본 "졸업을 축하합니다" / "전주여울초등학교")
#   FONT        : 글꼴 파일 (기본 $S/fonts_dl/NanumMyeongjo-Bold.ttf, 나눔명조 OFL)
#   SONG_AT     : 교가에서 쓸 시작 위치(초). 60.45초가 소절 시작이고 20초 뒤 노래가 자연스럽게 끝난다.
# 시간표 (초):  0~8 등교, 8~8.75 멈춤, 7.25~8.75 멈춘 채 낮→노을, 8.75~20 하교, 16.3~ 문구
# (간판 클로즈업은 AI 확대로 교명 글자가 뭉개져 뺐다)
set -e
FR=$(cd "$1" && pwd); SONG=$2; OUT=$3
S=${S:-/tmp/claude-0/s/501561820626/scratchpad}
FONT=${FONT:-$S/fonts_dl/NanumMyeongjo-Bold.ttf}
SONG_AT=${SONG_AT:-60.45}
TMP=$(mktemp -d)
printf '%s' "${TITLE:-졸업을 축하합니다}" > "$TMP/title.txt"
printf '%s' "${SUB:-전주여울초등학교}" > "$TMP/sub.txt"
FPS=24
NW=$(ls "$FR" | grep -c '^walkin_[0-9]*\.png$'); NL=$(ls "$FR" | grep -c '^leave_[0-9]*\.png$')
X2=1.5             # 낮→노을 겹치는 시간 (두 컷 모두 이 동안 멈춰 있음)
OFF2=$(python3 -c "print($NW/$FPS-$X2)")
TOTAL=$(python3 -c "print($OFF2+$NL/$FPS)")
T0=${T0:-16.3}     # 문구 들어오는 시각
FO=$(python3 -c "print($TOTAL-0.7)")
P="fps=$FPS,settb=1/$FPS,format=rgb24"
# 문구 뒤 어두운 띠 (위아래로 부드럽게 사라짐) + 화면 전체 살짝 어둡게
python3 - "$TMP/band.png" "${DIM:-0.12}" "${BAND:-0.42}" <<'PY'
import sys, numpy as np
from PIL import Image
y = np.arange(804)[:, None]
a = float(sys.argv[2]) + float(sys.argv[3]) * np.exp(-((y - 383) / 140.0) ** 2)
img = np.zeros((804, 1920, 4), np.uint8)
img[..., 3] = np.clip(a * 255, 0, 255).astype(np.uint8)
Image.fromarray(img, 'RGBA').save(sys.argv[1])
PY
ffmpeg -y -loglevel error \
  -framerate $FPS -i "$FR/walkin_%04d.png" \
  -framerate $FPS -i "$FR/leave_%04d.png" \
  -ss $SONG_AT -t $TOTAL -i "$SONG" \
  -loop 1 -framerate $FPS -t $TOTAL -i "$TMP/band.png" \
  -filter_complex "
[0:v]$P[w];
[1:v]$P[l];
[w][l]xfade=transition=fade:duration=$X2:offset=$OFF2,
  vignette=angle=PI/7,noise=alls=${GRAIN:-3}:allf=t,
  pad=1920:1080:0:138:black,
  fade=t=in:st=0:d=0.8,format=yuv444p[v00];
[3:v]format=yuva444p,fade=t=in:st=$T0:d=1.2:alpha=1[dim];
[v00][dim]overlay=0:138:shortest=1[v0];
[v0]drawtext=fontfile=$FONT:textfile=$TMP/title.txt:fontsize=92:fontcolor=0xFFF6E8:
  x=(w-text_w)/2:y=h/2-text_h-14:shadowx=0:shadowy=3:shadowcolor=black@0.6:borderw=1:bordercolor=black@0.25:
  alpha='clip((t-$T0-0.2)/1.2,0,1)',
  drawtext=fontfile=$FONT:textfile=$TMP/sub.txt:fontsize=46:fontcolor=0xFFF6E8:
  x=(w-text_w)/2:y=h/2+26:shadowx=0:shadowy=2:shadowcolor=black@0.55:
  alpha='clip((t-$T0-0.9)/1.2,0,1)',
  fade=t=out:st=$FO:d=0.7,format=yuv420p[v];
[2:a]afade=t=in:st=0:d=0.25,afade=t=out:st=$(python3 -c "print($TOTAL-0.8)"):d=0.8[au]" \
  -map "[v]" -map "[au]" -c:v libx264 -preset slow -crf ${CRF:-17} -c:a aac -b:a 192k \
  -t $TOTAL -movflags +faststart "$OUT"
rm -rf "$TMP"
echo "video $OUT dur=${TOTAL}s"
