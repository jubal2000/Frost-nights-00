#!/usr/bin/env python3
"""맵 에디터에서 "저장"한 배치를 프로젝트 파일(src/server/MapLayouts/스테이지.json)로 옮깁니다.

  python3 tools/save_map.py --watch         켜 두면 저장할 때마다 자동으로 옮김 (Ctrl+C 로 끝냄)
  python3 tools/save_map.py                 가장 최근에 저장한 배치를 한 번 옮김
  python3 tools/save_map.py --list          백업 목록을 보여 줌
  python3 tools/save_map.py --restore Island 20261225-012001-123   그 백업으로 되돌림 (이름을 빼면 지금 것의 바로 전 백업)
  python3 tools/save_map.py --reset Island  그 스테이지를 자동 배치로 되돌림

에디터는 배치를 Studio 출력 창에 남기고, Studio 는 출력 창의 내용을 로그 파일에도 적습니다. 그 로그를 읽습니다.
로그에서 찾은 저장은 하나도 빠짐없이 tools/map_backups/스테이지/저장한시각.json 으로 남깁니다.
스테이지 파일을 덮어쓰기 전에도 지금 내용이 백업에 없으면 먼저 남깁니다. 백업은 저절로 지워지지 않습니다.
"""
import json, os, re, sys, threading, time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

LOGS = Path.home() / "Library/Logs/Roblox"
LAYOUTS = Path(__file__).resolve().parent.parent / "src/server/MapLayouts"
BACKUPS = Path(__file__).resolve().parent / "map_backups"
MARK = Path(__file__).resolve().parent / ".map_saved"  # 마지막으로 옮긴 저장 번호 (저장한 시각, 밀리초)
LINE = re.compile(r"\[MapSave\] (\w+) (\d+) (\d+)/(\d+) \|(.*)\|\s*$")

PORT = 34874  # 켜져 있다고 맵 에디터에 알리는 포트 (GameConfig.MapEditor.WatcherPort 와 같아야 함)
SIGNAL = "frost-nights-save-map"


class Signal(BaseHTTPRequestHandler):
    """맵 에디터가 물어보면 켜져 있다고 대답만 함"""
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/plain")
        self.end_headers()
        self.wfile.write(SIGNAL.encode())

    def log_message(self, *args):
        pass


def start_signal():
    try:
        server = HTTPServer(("127.0.0.1", PORT), Signal)  # 이 컴퓨터 안에서만 받음
    except OSError:
        sys.exit(f"포트 {PORT} 을 이미 쓰고 있습니다. 이 프로그램이 다른 터미널에 켜져 있는지 확인해 주세요.")
    threading.Thread(target=server.serve_forever, daemon=True).start()


def replace(path, text):
    """쓰다가 멈춰도 원래 파일이 망가지지 않게, 옆에 다 쓴 뒤 바꿈"""
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_name(path.name + ".tmp")
    temp.write_text(text + "\n", encoding="utf-8")
    os.replace(temp, path)


def list_backups(stage):
    """오래된 것부터"""
    return sorted((BACKUPS / stage).glob("*.json"))


def back_up(stage, text, number):
    """number: 저장한 시각(밀리초). 이미 있으면 그대로 둠"""
    name = time.strftime("%Y%m%d-%H%M%S", time.localtime(number / 1000)) + f"-{number % 1000:03d}"
    path = BACKUPS / stage / f"{name}.json"
    if not path.exists():
        replace(path, text)
        print(f"백업했습니다: {path.relative_to(BACKUPS.parent.parent)}", flush=True)


def write(stage, text):
    path = LAYOUTS / f"{stage}.json"
    if path.exists():  # 덮어쓰기 전에 지금 내용을 남김. 백업에 실패하면 여기서 멈추므로 덮어쓰지 않음
        now = path.read_text(encoding="utf-8").strip()
        if now not in ("", "{}") and all(old.read_text(encoding="utf-8").strip() != now for old in list_backups(stage)):
            back_up(stage, now, int(path.stat().st_mtime * 1000))
    replace(path, text)
    return path


def back_up_saves(saves):
    """로그에서 찾은 저장을 모두 백업. 짧은 사이에 여러 번 저장해도 빠지지 않게"""
    for (number, stage), save in sorted(saves.items()):
        if is_complete(save) and not save.get("isBackedUp"):
            text = join(save)
            json.loads(text)  # 깨진 내용이면 여기서 멈춤
            back_up(stage, text, number)
            save["isBackedUp"] = True


def find_logs(folder):
    return sorted(folder.glob("*.log"), key=lambda path: path.stat().st_mtime)[-20:]


def read_saves(logs, saves, offsets):
    """로그에서 지난번에 읽은 곳(offsets) 다음부터 읽어 saves 에 더함.
    saves: (저장 번호, 스테이지) → {"total": 전체 줄 수, "parts": {순서: 내용}}"""
    for log in logs:
        with open(log, "rb") as file:
            file.seek(offsets.get(log, 0))
            for raw in file:
                if not raw.endswith(b"\n"):
                    break  # 아직 다 적히지 않은 줄은 다음에
                offsets[log] = offsets.get(log, 0) + len(raw)
                line = raw.decode("utf-8", errors="replace")
                match = "[MapSave]" in line and LINE.search(line)
                if match:
                    stage, number, index, total, text = match.groups()
                    save = saves.setdefault((int(number), stage), {"total": int(total), "parts": {}})
                    save["parts"][int(index)] = text


def is_complete(save):
    return len(save["parts"]) == save["total"]


def join(save):
    return "".join(save["parts"][i] for i in range(1, save["total"] + 1))


def move(key, save):
    """저장 하나를 스테이지 파일로 옮김"""
    text = join(save)
    layout = json.loads(text)
    path = write(key[1], text)
    MARK.write_text(str(key[0]))
    trees = len(layout["Trees"].split(";")) if layout["Trees"] else 0
    print(f"옮겼습니다: {path}")
    print(f"  집 {len(layout['Houses'])}, 컨테이너 {len(layout['Homes'])}, 가구 {len(layout['Props'])}, 부두 {len(layout.get('Piers', []))}, 여행가방 {len(layout['Suitcases'])}, 화강암 덩어리 {len(layout.get('Granites', []))}, 야외시설 {len(layout.get('Facilities', []))}, 밭 {len(layout.get('Fields', []))}, 지형 {len(layout.get('Terrains', []))}, 동굴 {len(layout.get('Caves', []))}, 동굴 입구 {len(layout.get('CaveMouths', []))}, 나무 {trees}", flush=True)


def watch(folder):
    start_signal()
    print("맵 에디터의 저장을 기다리는 중... (끝내려면 Ctrl+C)", flush=True)
    saves, offsets = {}, {}
    while True:
        read_saves(find_logs(folder), saves, offsets)
        back_up_saves(saves)
        done = int(MARK.read_text()) if MARK.exists() else 0
        ready = [key for key, save in saves.items() if key[0] > done and is_complete(save)]
        if ready:
            key = max(ready)
            move(key, saves[key])
            saves = {other: save for other, save in saves.items() if other[0] > key[0]}
        time.sleep(0.3)


def main():
    args = sys.argv[1:]
    if args[:1] == ["--reset"]:
        if len(args) != 2 or not re.fullmatch(r"\w+", args[1]):
            sys.exit("되돌릴 스테이지 이름을 적어 주세요. 예: python3 tools/save_map.py --reset Island")
        MARK.write_text(str(int(time.time() * 1000)))  # 그 전의 저장을 --watch 가 다시 옮기지 않게
        print("자동 배치로 되돌렸습니다:", write(args[1], "{}"))
        return
    if args[:1] == ["--list"]:
        for path in sorted(BACKUPS.glob("*/*.json")):
            layout = json.loads(path.read_text(encoding="utf-8"))
            trees = len(layout["Trees"].split(";")) if layout.get("Trees") else 0
            print(f"{path.parent.name} {path.stem}   집 {len(layout.get('Houses', []))}, 가구 {len(layout.get('Props', []))}, 나무 {trees}")
        return
    if args[:1] == ["--restore"]:
        if len(args) not in (2, 3) or not all(re.fullmatch(r"[\w-]+", arg) for arg in args[1:]):
            sys.exit("스테이지 이름을 적어 주세요. 예: python3 tools/save_map.py --restore Island")
        stage, path = args[1], LAYOUTS / f"{args[1]}.json"
        if len(args) == 3:
            source = BACKUPS / stage / f"{args[2]}.json"
        else:
            backups = list_backups(stage)
            now = path.read_text(encoding="utf-8").strip() if path.exists() else ""
            same = [i for i, old in enumerate(backups) if old.read_text(encoding="utf-8").strip() == now]
            earlier = backups[: same[-1]] if same else backups
            source = earlier[-1] if earlier else None
        if not source or not source.exists():
            sys.exit("그 백업이 없습니다. --list 로 목록을 확인해 주세요.")
        text = source.read_text(encoding="utf-8").strip()
        json.loads(text)
        MARK.write_text(str(int(time.time() * 1000)))  # 그 전의 저장을 --watch 가 다시 옮기지 않게
        write(stage, text)
        print(f"되돌렸습니다: {stage} ← {source.stem}")
        return
    is_watching = args[:1] == ["--watch"]
    args = args[1:] if is_watching else args
    folder = Path(args[0]) if args else LOGS
    if is_watching:
        try:
            watch(folder)
        except KeyboardInterrupt:
            print("끝냅니다.")
        return
    saves = {}
    read_saves(find_logs(folder), saves, {})
    if not saves:
        sys.exit("저장한 배치를 찾지 못했습니다. 맵 에디터에서 [저장]을 먼저 눌러 주세요.")
    back_up_saves(saves)
    key = max(saves)
    save = saves[key]
    if not is_complete(save):
        sys.exit(f"저장 내용이 덜 적혔습니다 ({len(save['parts'])}/{save['total']}줄). 몇 초 뒤에 다시 실행해 주세요.")
    move(key, save)


if __name__ == "__main__":
    main()
