#!/bin/sh
# 개발할 때 켜 두는 것을 한 번에: Rojo 와, 맵 에디터의 저장을 프로젝트로 옮기는 프로그램
#   sh tools/dev.sh      끝내려면 Ctrl+C (둘 다 꺼짐)
cd "$(dirname "$0")/.." || exit 1
python3 tools/save_map.py --watch &
WATCHER=$!
trap 'kill $WATCHER 2>/dev/null' EXIT
trap 'exit 0' INT TERM
rojo serve
