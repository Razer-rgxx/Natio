"""고도 웹 내보내기(build/web) → 아티팩트용 폴더(build/web_pub).
아티팩트 서버는 .pck 를 내주지 않으므로 pck 를 두 조각으로 나눠 .wasm 이름으로 올리고,
loader.html 이 받아서 합친 뒤 engine.preloadFile 로 넣는다."""
import json, os, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, '..', '..', 'build', 'web')
DST = os.path.join(HERE, '..', '..', 'build', 'web_pub')
shutil.rmtree(DST, ignore_errors=True)
os.makedirs(DST)
for f in ['index.js', 'index.wasm', 'index.audio.worklet.js', 'index.audio.position.worklet.js']:
    shutil.copy(os.path.join(SRC, f), DST)
pck = open(os.path.join(SRC, 'index.pck'), 'rb').read()
n = 2
step = (len(pck) + n - 1) // n
parts = []
for i in range(n):
    name = 'pck%d.wasm' % (i + 1)
    chunk = pck[i * step:(i + 1) * step]
    open(os.path.join(DST, name), 'wb').write(chunk)
    parts.append([name, len(chunk)])
html = open(os.path.join(HERE, '..', 'web', 'loader.html'), encoding='utf-8').read()
html = html.replace('__WASM__', str(os.path.getsize(os.path.join(SRC, 'index.wasm'))))
html = html.replace('__PARTS__', json.dumps(parts))
open(os.path.join(DST, 'index.html'), 'w', encoding='utf-8').write(html)
for f in sorted(os.listdir(DST)):
    print(f, os.path.getsize(os.path.join(DST, f)))
