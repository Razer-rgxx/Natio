#!/usr/bin/env bash
# Natio hand tracker launcher (macOS / Linux)
# First run: makes a Python venv here and installs MediaPipe (1-2 minutes).
set -e
cd "$(dirname "$0")"
if [ ! -x .venv/bin/python ]; then
  echo "[Natio] First run: setting up the hand tracker. This takes 1-2 minutes..."
  PY=""
  for v in python3.12 python3.13 python3.11 python3.10 python3; do
    if command -v "$v" >/dev/null 2>&1; then PY="$v"; break; fi
  done
  if [ -z "$PY" ]; then
    echo "[Natio] Python 3 was not found. Install Python 3.12 and run this again."
    exit 1
  fi
  "$PY" -m venv .venv
  .venv/bin/python -m pip install --upgrade pip >/dev/null
  .venv/bin/python -m pip install -r requirements.txt
fi
exec .venv/bin/python hand_tracker.py --show "$@"
