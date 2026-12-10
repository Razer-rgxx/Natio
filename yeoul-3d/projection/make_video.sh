#!/bin/bash
# 컷별 프레임(PNG)을 순서대로 이어 붙여 영상으로 만든다.
# 2.39:1 화면을 1920x1080 안에 레터박스로 넣고, 살짝 비네팅·필름 그레인, 시작/끝 페이드.
# 사용: ./make_video.sh 프레임폴더 출력.mp4
set -e
FR=$(cd "$1" && pwd); OUT=$2
ORDER=${ORDER:-"wide bwing cylinder entrance sign outro"}
TMP=$(mktemp -d)
i=0
for sh in $ORDER; do
  for f in $(ls "$FR" | grep "^${sh}_[0-9]*\.png$" | sort); do
    ln -s "$FR/$f" "$TMP/$(printf 'seq_%05d.png' $i)"; i=$((i+1))
  done
done
N=$i; FPS=24
DUR=$(python3 -c "print($N/$FPS)")
FO=$(python3 -c "print(max(0,$N/$FPS-1.2))")
ffmpeg -y -loglevel error -framerate $FPS -i "$TMP/seq_%05d.png" \
  -vf "vignette=angle=PI/7,noise=alls=${GRAIN:-3}:allf=t,pad=1920:1080:0:138:black,fade=t=in:st=0:d=0.8,fade=t=out:st=$FO:d=1.2,format=yuv420p" \
  -c:v libx264 -preset slow -crf ${CRF:-17} -movflags +faststart "$OUT"
rm -rf "$TMP"
echo "video $OUT frames=$N dur=${DUR}s"
