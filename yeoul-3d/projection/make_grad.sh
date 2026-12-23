#!/bin/bash
# 20초 졸업식 영상 (확대 연출): 아침 학교 전경에서 현관 쪽으로 천천히 다가가며 확대(gradzoom)
# → 교가 절정 뒤 숨 쉬는 자리에서 문 안으로 돌진 → 검은 화면에 문구 → 교가 끝과 함께 끝.
# CUT=gradout 이면 거꾸로: 현관 안에서 빠져나와 천천히 멀어지고, 어두워진 학교 위에 문구 (졸업하고 나가는 느낌).
# 사용: ./make_grad.sh 프레임폴더 교가.mp3 출력.mp4
#   TITLE / SUB : 문구 (기본 "졸업을 축하합니다" / "전주여울초등학교")
#   FONT        : 글꼴 파일 (기본 $S/fonts_dl/NanumMyeongjo-Bold.ttf, 나눔명조 OFL)
#   SONG_AT     : 교가에서 쓸 시작 위치(초). 60.45초가 소절 시작이고 20초 뒤 노래가 자연스럽게 끝난다.
#   LEN         : 전체 길이(초, 기본 20)
#   CUT         : 쓸 컷 이름 (기본 gradzoom, 거미줄 스윙은 swing)
#   SFX         : 효과음 wav (sfx.py, 영상 0초에 맞춤). 있으면 교가와 섞는다
#   END         : black = 문 앞에서 검게 한 뒤 검은 화면에 문구 (gradzoom·swing 기본)
#                 dim   = 마지막 학교 전경을 어둡게 깔고 그 위에 문구 (gradout 기본, 컷이 20초 전체를 덮음)
#   TITLE_AT    : dim 일 때 문구 들어오는 시각(초, 기본 15.6). 학교는 0.6초 먼저 어두워지기 시작
# (노을 버전은 노을 느낌이 안 나서 접었다. 이전 버전은 git 기록에 있음)
set -e
FR=$(cd "$1" && pwd); SONG=$2; OUT=$3
S=${S:-/tmp/claude-0/s/501561820626/scratchpad}
FONT=${FONT:-$S/fonts_dl/NanumMyeongjo-Bold.ttf}
SONG_AT=${SONG_AT:-60.45}
LEN=${LEN:-20}
TMP=$(mktemp -d)
printf '%s' "${TITLE:-졸업을 축하합니다}" > "$TMP/title.txt"
printf '%s' "${SUB:-전주여울초등학교}" > "$TMP/sub.txt"
FPS=24
CUT=${CUT:-gradzoom}
if [ "$CUT" = gradout ]; then END=${END:-dim}; else END=${END:-black}; fi
N=$(ls "$FR" | grep -c "^${CUT}_[0-9]*\.png$")
CLIP=$(python3 -c "print($N/$FPS)")
CF=$(python3 -c "print($CLIP-0.9)")          # 문 앞에서 검게
T0=$(python3 -c "print($CLIP-0.2)")          # 문구 들어오는 시각
FO=$(python3 -c "print($LEN-0.8)")
AIN=(); AMIX=""
if [ -n "$SFX" ]; then   # 효과음: 교가는 조금 줄이고 위에 얹는다
  AIN=(-i "$SFX"); AMIX=",volume=${SONG_VOL:-0.8}[song];[2:a]volume=${SFX_VOL:-1.0}[fx];[song][fx]amix=inputs=2:normalize=0:duration=first,alimiter=limit=0.95"
fi
if [ "$END" = dim ]; then
  # 빠져나오기(gradout): 현관 안 어둠에서 천천히 밝아지며(빨리 지나갈 때 다 보이게) 시작,
  # 끝에는 멀어진 학교 전경을 65% 어둡게 (DIM) 깔고 문구를 얹는다
  T0=${TITLE_AT:-15.6}; DM=$(python3 -c "print($T0-0.6)")
  ffmpeg -y -loglevel error \
    -framerate $FPS -i "$FR/${CUT}_%04d.png" \
    -ss $SONG_AT -t $LEN -i "$SONG" "${AIN[@]}" \
    -filter_complex "
[0:v]fps=$FPS,format=rgb24,
  vignette=angle=PI/7,noise=alls=${GRAIN:-3}:allf=t,
  fade=t=in:st=0.25:d=1.0,
  tpad=stop_mode=clone:stop_duration=$(python3 -c "print(max($LEN-$CLIP,0)+0.1)"),format=rgba[base];
color=c=black:s=1920x804:r=$FPS:d=$LEN,format=rgba,colorchannelmixer=aa=${DIM:-0.65},fade=t=in:st=$DM:d=1.4:alpha=1[dim];
[base][dim]overlay=shortest=1,format=rgb24,
  pad=1920:1080:0:138:black,
  drawtext=fontfile=$FONT:textfile=$TMP/title.txt:fontsize=92:fontcolor=0xFFF6E8:
  shadowcolor=0x000000@0.45:shadowx=0:shadowy=3:
  x=(w-text_w)/2:y=h/2-text_h-14:
  alpha='clip((t-$T0)/1.2,0,1)',
  drawtext=fontfile=$FONT:textfile=$TMP/sub.txt:fontsize=46:fontcolor=0xFFF6E8:
  shadowcolor=0x000000@0.45:shadowx=0:shadowy=2:
  x=(w-text_w)/2:y=h/2+26:
  alpha='clip((t-$T0-0.7)/1.2,0,1)',
  fade=t=out:st=$FO:d=0.8,format=yuv420p[v];
[1:a]afade=t=in:st=0:d=0.25,afade=t=out:st=$(python3 -c "print($LEN-0.8)"):d=0.8$AMIX[au]" \
    -map "[v]" -map "[au]" -c:v libx264 -preset slow -crf ${CRF:-17} -c:a aac -b:a 192k \
    -t $LEN -movflags +faststart "$OUT"
  rm -rf "$TMP"
  echo "video $OUT dur=${LEN}s (clip ${CLIP}s, end=dim)"
  exit 0
fi
ffmpeg -y -loglevel error \
  -framerate $FPS -i "$FR/${CUT}_%04d.png" \
  -ss $SONG_AT -t $LEN -i "$SONG" "${AIN[@]}" \
  -filter_complex "
[0:v]fps=$FPS,format=rgb24,
  vignette=angle=PI/7,noise=alls=${GRAIN:-3}:allf=t,
  fade=t=in:st=0:d=0.8,fade=t=out:st=$CF:d=0.8,
  tpad=stop_mode=add:stop_duration=$(python3 -c "print($LEN-$CLIP+0.1)"):color=black,
  pad=1920:1080:0:138:black,
  drawtext=fontfile=$FONT:textfile=$TMP/title.txt:fontsize=92:fontcolor=0xFFF6E8:
  x=(w-text_w)/2:y=h/2-text_h-14:
  alpha='clip((t-$T0)/1.2,0,1)',
  drawtext=fontfile=$FONT:textfile=$TMP/sub.txt:fontsize=46:fontcolor=0xFFF6E8:
  x=(w-text_w)/2:y=h/2+26:
  alpha='clip((t-$T0-0.7)/1.2,0,1)',
  fade=t=out:st=$FO:d=0.8,format=yuv420p[v];
[1:a]afade=t=in:st=0:d=0.25,afade=t=out:st=$(python3 -c "print($LEN-0.8)"):d=0.8$AMIX[au]" \
  -map "[v]" -map "[au]" -c:v libx264 -preset slow -crf ${CRF:-17} -c:a aac -b:a 192k \
  -t $LEN -movflags +faststart "$OUT"
rm -rf "$TMP"
echo "video $OUT dur=${LEN}s (clip ${CLIP}s)"
