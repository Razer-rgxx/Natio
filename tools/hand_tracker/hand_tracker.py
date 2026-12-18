"""웹캠 손동작 트래커 -> Godot (UDP 127.0.0.1:4242)

MediaPipe 손동작 인식기로 웹캠 속 손을 읽어서, 한 프레임마다 JSON 한 줄을 보낸다.
    {"hand": 1, "g": "Closed_Fist", "s": 0.93, "x": 0.52, "y": 0.40}
hand = 손이 보이면 1, g = 손동작 이름, s = 확신도, x/y = 손바닥 가운데 (0~1, 거울처럼 좌우 반전)

손동작 이름 (MediaPipe 기본 모델):
    None, Closed_Fist, Open_Palm, Pointing_Up, Victory, Thumb_Up, Thumb_Down, ILoveYou

실행:
    python hand_tracker.py --show          카메라 창을 띄워서 손 인식 상태를 같이 본다
    python hand_tracker.py --demo          카메라 없이 가짜 손동작을 보낸다 (연결 확인용)
    python hand_tracker.py --camera 1      두 번째 카메라 사용
"""

from __future__ import annotations

import argparse
import json
import math
import os
import socket
import sys
import time
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
MODEL_PATH = os.path.join(HERE, "gesture_recognizer.task")
MODEL_URL = (
    "https://storage.googleapis.com/mediapipe-models/gesture_recognizer/"
    "gesture_recognizer/float16/latest/gesture_recognizer.task"
)

GESTURES = ["None", "Closed_Fist", "Open_Palm", "Pointing_Up", "Victory", "Thumb_Up", "Thumb_Down", "ILoveYou"]
LABELS = {  # 카메라 창에 띄울 이름 (OpenCV 글꼴은 한글이 안 되므로 영어)
    "None": "-",
    "Closed_Fist": "FIST  charge fireball (open = fire)",
    "Open_Palm": "PALM  gust",
    "Pointing_Up": "POINT  lightning",
    "Victory": "V  reveal AI",
    "Thumb_Up": "THUMB UP  start / pick / archive photo",
    "Thumb_Down": "THUMB DOWN  Regenerate",
    "ILoveYou": "ROCK  grab (release = throw)",
}

# 손가락 뼈대 (그리기용)
HAND_CONNECTIONS = [
    (0, 1), (1, 2), (2, 3), (3, 4),
    (0, 5), (5, 6), (6, 7), (7, 8),
    (5, 9), (9, 10), (10, 11), (11, 12),
    (9, 13), (13, 14), (14, 15), (15, 16),
    (13, 17), (17, 18), (18, 19), (19, 20),
    (0, 17),
]
PALM_POINTS = (0, 5, 9, 13, 17)  # 손목 + 손가락 뿌리 네 개의 평균 = 손바닥 가운데


def log(msg: str) -> None:
    print("[hand_tracker] " + msg, flush=True)


class Sender:
    def __init__(self, host: str, port: int) -> None:
        self.addr = (host, port)
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

    def send(self, hand: bool, gesture: str = "None", score: float = 0.0, x: float = 0.5, y: float = 0.5) -> None:
        msg = {"hand": 1 if hand else 0, "g": gesture, "s": round(score, 3), "x": round(x, 4), "y": round(y, 4)}
        try:
            self.sock.sendto(json.dumps(msg).encode("utf-8"), self.addr)
        except OSError:
            pass  # 게임이 아직 안 켜져 있어도 그냥 계속 보낸다


def ensure_model() -> str:
    if os.path.exists(MODEL_PATH) and os.path.getsize(MODEL_PATH) > 1_000_000:
        return MODEL_PATH
    log("손동작 모델 내려받는 중 (약 8MB, 처음 한 번만)...")
    tmp = MODEL_PATH + ".part"
    urllib.request.urlretrieve(MODEL_URL, tmp)
    os.replace(tmp, MODEL_PATH)
    log("모델 준비 완료")
    return MODEL_PATH


def create_recognizer():
    import mediapipe as mp
    from mediapipe.tasks import python as mp_python
    from mediapipe.tasks.python import vision

    # 경로에 한글이 있어도 되도록 파일을 직접 읽어서 넘긴다
    with open(ensure_model(), "rb") as f:
        model = f.read()
    options = vision.GestureRecognizerOptions(
        base_options=mp_python.BaseOptions(model_asset_buffer=model),
        running_mode=vision.RunningMode.VIDEO,
        num_hands=1,
        min_hand_detection_confidence=0.5,
        min_hand_presence_confidence=0.5,
        min_tracking_confidence=0.5,
    )
    return mp, vision.GestureRecognizer.create_from_options(options)


def palm_center(landmarks) -> tuple[float, float]:
    xs = [landmarks[i].x for i in PALM_POINTS]
    ys = [landmarks[i].y for i in PALM_POINTS]
    return sum(xs) / len(xs), sum(ys) / len(ys)


def read_result(result) -> tuple[bool, str, float, float, float, list]:
    """인식 결과 -> (손 보임, 손동작, 확신도, x, y, 랜드마크)"""
    if not result.hand_landmarks:
        return False, "None", 0.0, 0.5, 0.5, []
    lms = result.hand_landmarks[0]
    x, y = palm_center(lms)
    gesture, score = "None", 0.0
    if result.gestures and result.gestures[0]:
        top = result.gestures[0][0]
        gesture, score = top.category_name or "None", float(top.score)
    if gesture not in GESTURES:
        gesture = "None"
    return True, gesture, score, x, y, lms


def open_camera(index: int):
    import cv2

    cap = None
    if sys.platform.startswith("win"):
        cap = cv2.VideoCapture(index, cv2.CAP_DSHOW)  # 윈도우에서 훨씬 빨리 열린다
        if not cap.isOpened():
            cap.release()
            cap = None
    if cap is None:
        cap = cv2.VideoCapture(index)
    if not cap.isOpened():
        return None
    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 640)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 480)
    return cap


def draw_overlay(frame, hand: bool, gesture: str, score: float, x: float, y: float, lms, fps: float) -> None:
    import cv2

    h, w = frame.shape[:2]
    # 게임 화면으로 쓰이는 영역 (가장자리 15%는 잘라서 늘려 쓴다)
    m = 0.15
    cv2.rectangle(frame, (int(w * m), int(h * m)), (int(w * (1 - m)), int(h * (1 - m))), (90, 90, 90), 1)
    if hand:
        pts = [(int(p.x * w), int(p.y * h)) for p in lms]
        for a, b in HAND_CONNECTIONS:
            cv2.line(frame, pts[a], pts[b], (230, 230, 230), 2, cv2.LINE_AA)
        for p in pts:
            cv2.circle(frame, p, 3, (60, 160, 255), -1, cv2.LINE_AA)
        cv2.circle(frame, (int(x * w), int(y * h)), 10, (80, 220, 120), 2, cv2.LINE_AA)
    text = LABELS.get(gesture, gesture) if hand else "show your hand"
    cv2.rectangle(frame, (0, 0), (w, 34), (30, 20, 40), -1)
    cv2.putText(frame, text, (10, 24), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 255, 255), 2, cv2.LINE_AA)
    info = "%.0f%%  %d fps  q: quit" % (score * 100, fps) if hand else "%d fps  q: quit" % fps
    cv2.putText(frame, info, (10, h - 12), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (200, 200, 200), 1, cv2.LINE_AA)


def run_camera(args, sender: Sender) -> int:
    import cv2

    log("MediaPipe 불러오는 중...")
    mp, recognizer = create_recognizer()
    cap = open_camera(args.camera)
    if cap is None:
        log("카메라 %d 번을 열 수 없어요. 다른 프로그램이 카메라를 쓰고 있지 않은지 확인하거나 --camera 1 로 해 보세요." % args.camera)
        return 1
    log("손 인식 시작! 게임으로 보내는 곳: %s:%d  (창에서 q 또는 Esc로 종료)" % sender.addr)

    window = "Natio hand tracker"
    last_ts = -1
    fps, fps_n, fps_t = 0.0, 0, time.monotonic()
    fails = 0
    try:
        while True:
            ok, frame = cap.read()
            if not ok:
                fails += 1
                if fails > 60:
                    log("카메라에서 영상이 안 들어와요.")
                    return 1
                time.sleep(0.01)
                continue
            fails = 0
            frame = cv2.flip(frame, 1)  # 거울처럼 (손을 오른쪽으로 옮기면 커서도 오른쪽)
            rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
            image = mp.Image(image_format=mp.ImageFormat.SRGB, data=rgb)
            ts = int(time.monotonic() * 1000)
            if ts <= last_ts:
                ts = last_ts + 1
            last_ts = ts
            result = recognizer.recognize_for_video(image, ts)
            hand, gesture, score, x, y, lms = read_result(result)
            sender.send(hand, gesture, score, x, y)

            fps_n += 1
            now = time.monotonic()
            if now - fps_t >= 1.0:
                fps, fps_n, fps_t = fps_n / (now - fps_t), 0, now
            if args.show:
                draw_overlay(frame, hand, gesture, score, x, y, lms, fps)
                cv2.imshow(window, frame)
                key = cv2.waitKey(1) & 0xFF
                if key in (ord("q"), 27):
                    break
                if cv2.getWindowProperty(window, cv2.WND_PROP_VISIBLE) < 1:
                    break
    except KeyboardInterrupt:
        pass
    finally:
        sender.send(False)
        cap.release()
        recognizer.close()
        if args.show:
            cv2.destroyAllWindows()
    return 0


def run_demo(args, sender: Sender) -> int:
    """카메라 없이 손동작을 차례로 보낸다. 게임 쪽 연결 확인용."""
    order = ["Open_Palm", "Pointing_Up", "Closed_Fist", "Open_Palm", "Victory", "Thumb_Up", "None"]
    log("데모 모드: 가짜 손동작을 보냅니다 (Ctrl+C로 종료)")
    start = time.monotonic()
    last = ""
    try:
        while args.seconds <= 0 or time.monotonic() - start < args.seconds:
            t = time.monotonic() - start
            gesture = order[int(t / 2.0) % len(order)]
            x = 0.5 + 0.25 * math.sin(t * 0.9)
            y = 0.5 + 0.15 * math.sin(t * 1.3)
            sender.send(True, gesture, 0.9, x, y)
            if gesture != last:
                log("-> " + gesture)
                last = gesture
            time.sleep(1 / 30)
    except KeyboardInterrupt:
        pass
    sender.send(False)
    return 0


def main() -> int:
    p = argparse.ArgumentParser(description="웹캠 손동작 -> Godot UDP")
    p.add_argument("--show", action="store_true", help="카메라 창 띄우기")
    p.add_argument("--demo", action="store_true", help="카메라 없이 가짜 손동작 보내기")
    p.add_argument("--seconds", type=float, default=0, help="데모 모드 실행 시간 (0 = 계속)")
    p.add_argument("--camera", type=int, default=0, help="카메라 번호 (기본 0)")
    p.add_argument("--host", default="127.0.0.1")
    p.add_argument("--port", type=int, default=4242)
    args = p.parse_args()
    try:  # 콘솔 글꼴/인코딩 때문에 한글 출력이 죽지 않게
        sys.stdout.reconfigure(errors="replace")
    except Exception:
        pass

    sender = Sender(args.host, args.port)
    if args.demo:
        return run_demo(args, sender)
    return run_camera(args, sender)


if __name__ == "__main__":
    sys.exit(main())
