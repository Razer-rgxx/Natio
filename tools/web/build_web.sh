#!/usr/bin/env bash
# 웹판 만들기 (리눅스·맥·Git Bash).
#   tools/web/build_web.sh [godot 실행 파일]
#
# 1) export_presets.cfg 의 "Web" 설정으로 build/web/ 에 내보낸다.
#    (Godot 4.6.1 웹 내보내기 템플릿 web_nothreads_release.zip 이 설치되어 있어야 한다)
# 2) build/web_pub/ 에 올릴 파일을 모은다. 엔진(index.wasm, 약 37MB)이 파일 하나 한도(32MiB)를 넘어서
#    index.wasm.gz / index.pck.gz 로 줄이고, tools/web/shell.html 이 브라우저에서 풀어 쓴다.
# build/web_pub/ 폴더를 그대로 아무 정적 호스팅에 올리면 된다.
set -euo pipefail
GODOT="${1:-godot}"
cd "$(dirname "$0")/../.."

rm -rf build/web build/web_pub
mkdir -p build/web build/web_pub
touch build/.gdignore   # 내보낸 파일을 Godot가 다시 가져오지 않게
"$GODOT" --headless --path . --export-release "Web" build/web/index.html

OUT=build/web_pub
cp build/web/index.js build/web/index.audio.worklet.js build/web/index.audio.position.worklet.js \
   build/web/index.icon.png build/web/index.apple-touch-icon.png "$OUT/"
gzip -9 -c build/web/index.wasm > "$OUT/index.wasm.gz"
gzip -9 -c build/web/index.pck > "$OUT/index.pck.gz"
cp tools/web/splash.jpg "$OUT/splash.jpg"
cp assets/fonts/DoHyeon-Regular.ttf assets/fonts/DoHyeon-OFL.txt "$OUT/"

PCK_SIZE=$(wc -c < build/web/index.pck | tr -d ' ')
WASM_SIZE=$(wc -c < build/web/index.wasm | tr -d ' ')
sed -e "s/__PCK_SIZE__/$PCK_SIZE/" -e "s/__WASM_SIZE__/$WASM_SIZE/" tools/web/shell.html > "$OUT/index.html"

echo "웹판 준비 완료: $OUT"
ls -la "$OUT"
