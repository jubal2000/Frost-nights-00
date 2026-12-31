#!/usr/bin/env python3
"""로컬 LLM 테스터 4명의 두뇌와 모니터링 대시보드.

  python3 tools/testers.py                 켜 두고, Studio 에서 여러 명 테스트(Server & Clients, 4명)를 시작
  python3 tools/testers.py --model 이름     다른 ollama 모델을 씀
  python3 tools/testers.py --count 2       테스터 수 (1~4)

대시보드: http://localhost:34875   (테스트가 끝난 뒤에도 지난 기록을 골라 볼 수 있음)
기록: tools/tester_logs/시작한시각.jsonl   한 줄에 사건 하나. 저절로 지워지지 않음

게임(서버의 TesterService)이 테스터가 본 것을 보내면, ollama 에 물어 다음 행동 하나를 돌려줌.
LLM 이 답하지 못하면 간단한 규칙으로 대신 골라 테스트가 멈추지 않게 함. 이 컴퓨터 안에서만 통신함.
"""
import argparse, json, random, re, threading, time, urllib.request
from collections import deque
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

PORT = 34875  # GameConfig.Testers.Port 와 같아야 함
SIGNAL = "frost-nights-testers"
OLLAMA = "http://localhost:11434"
MODEL = "qwen4:35b-a3b-nvfp4"
HERE = Path(__file__).resolve().parent
LOGS = HERE / "tester_logs"
PAGE = HERE / "tester_dashboard.html"
SESSION_NAME = re.compile(r"^\d{8}-\d{6}(-\d+)?$")

# 테스터 4명. Start: 시작할 임무 번호 (1 처음부터, 0 건너뛰고 바로 시작. GameConfig.Tutorial.Skip 이 켜져 있으면 임무가 없어서 쓰이지 않음)
TESTERS = [
    {"Name": "하나", "Role": "불·요리 담당", "Start": 0,
     "Style": "처음 하는 초보자다. 나무토막을 모아 불을 피우고, 버섯을 따서 요리해 먹고, 불 앞에서 쉬며 체온과 기력을 지킨다. 헷갈리거나 막히는 곳을 찾는다."},
    {"Name": "도윤", "Role": "벌목·건축 담당", "Start": 0,
     "Style": "도끼로 나무를 베어 나무토막을 모으고, 망치로 바닥을 짓고 부숴 본다. 동료에게 필요한 나무토막을 불에 넣는다."},
    {"Name": "서아", "Role": "채집·제작 담당", "Start": 0,
     "Style": "나무토막과 나뭇가지, 음식을 모으고, 상자를 열고, 만들 수 있는 것은 모두 만들어 본다. 밤이 오기 전에 불을 준비한다."},
    {"Name": "지호", "Role": "탐험·사냥·낚시 담당", "Start": 0,
     "Style": "멀리 탐험하고 동물을 사냥하고, 낚싯대를 마련해 낚시한다. 아직 해 보지 않은 상호작용을 골라서 해 보며 이상한 점을 찾는다."},
]

# 게임의 Tester.client.luau 의 ACTIONS 와 같아야 함
ACTIONS = {
    "interact": "p 번호로 걸어가 상호작용(줍기, 열기, 심폐소생술 등). target 에 p 번호, 기절한 동료는 m 번호",
    "goto": "그 번호가 있는 곳으로 걸어감. 임무의 목적지는 target 을 mission 으로",
    "explore": "80 스터드 걸어가며 탐색. target 에 동, 남동, 남, 남서, 서, 북서, 북, 북동 중 하나",
    "use": "가방의 아이템을 먹기·사용·장착. item 에 아이템 Id",
    "craft": "제작이나 요리. item 에 제작법 Id (만들 수 있는 것 목록에서)",
    "make_fire": "지금 자리에 모닥불 피우기 (나무토막 필요, 집과 비행기에서 떨어진 눈밭). 꺼진 난로 가까이에서 하면 그 난로를 피움",
    "add_wood": "불에 나무토막 넣기. target 에 f 번호 (꺼진 난로는 넣어도 안 타고 make_fire 로 피워야 함)",
    "rest": "타는 불 앞에서 15초 쉬며 기력과 체온 회복. target 에 f 번호",
    "cook": "타는 불에서 가방의 날것을 모두 굽기. target 에 f 번호",
    "chop": "장착한 도끼로 나무 베기. target 에 t 번호",
    "attack": "장착한 무기로 동물 공격. target 에 a 번호",
    "fish": "낚시. 낚싯대가 있어야 하고 한 마리를 낚거나 놓칠 때까지 기다림. target 에 w 번호 (얼음이면 도끼나 망치로 구멍부터 저절로 뚫음)",
    "put_down": "두 손에 든 창문이나 가구를 바닥에 내려놓기. 들고 있는 동안에는 다른 일을 거의 할 수 없음",
    "throw": "돌을 동물에게 던지기. target 에 a 번호",
    "build_floor": "망치로 앞에 바닥 하나 짓기 (나무토막 3개)",
    "demolish_floor": "가까운 바닥 부수기 (망치)",
    "open_bag": "가방 창 열기 (임무가 시킬 때만)",
    "check_gear": "장비 창 확인하고 닫기 (임무가 시킬 때만)",
    "wait": "잠깐 기다리기 (꼭 필요할 때만)",
}

DIRECTIONS = ["동", "남동", "남", "남서", "서", "북서", "북", "북동"]
ANSWER_KEYS = ("thought", "action", "target", "item", "say", "issue")


def has_rod(view):
    return any(e["Id"].startswith("FishingRod") for key in ("Gear", "Bag") for e in as_list(view.get(key)))


# 행동마다 고를 수 있는 target 이나 item. 적지 않은 행동은 아무것도 고르지 않아도 됨
def get_choices(view, action):
    """(답의 어느 칸인지, 고를 수 있는 값들). 정해진 것이 없는 행동이면 (None, [])"""
    def ids(key, is_ok=lambda entry: True):
        return [e["Id"] for e in as_list(view.get(key)) if is_ok(e)]

    if action == "interact":  # 동료는 심폐소생술을 할 수 있을 때만
        return "target", ids("Things") + ids("Mates", lambda e: "안에 interact" in (e.get("Note") or ""))
    if action == "goto":
        mission = ["mission"] if (view.get("Mission") or {}).get("TargetDistance") is not None else []
        return "target", mission + [i for key in ("Things", "Fires", "Animals", "Trees", "Waters", "Mates") for i in ids(key)]
    if action == "explore":
        return "target", DIRECTIONS
    if action == "use":
        return "item", ids("Bag", lambda e: e.get("Use"))
    if action == "craft":
        return "item", ids("Recipes")
    if action == "add_wood":
        return "target", ids("Fires")
    if action in ("rest", "cook"):
        return "target", ids("Fires", lambda e: e.get("Note") == "타는 중")
    if action == "chop":
        return "target", ids("Trees")
    if action in ("attack", "throw"):
        return "target", ids("Animals")
    if action == "fish":
        return "target", ids("Waters")
    return None, []


def count_item(view, item):
    return sum(e.get("Count", 0) for e in as_list(view.get("Bag")) if e["Id"] == item)


def get_actions(view, blocked=None):
    """지금 고를 수 있는 행동. 고를 것이나 재료가 없는 행동은 빼서, 할 수 없는 일을 되풀이하지 않게 함
    blocked: 방금 잇달아 실패해서 이번에는 뺄 행동"""
    hidden = {name for name in ACTIONS if get_choices(view, name)[0] and not get_choices(view, name)[1]}
    if blocked:
        hidden.add(blocked)
    if not view.get("Carrying"):
        hidden.add("put_down")
    if view.get("Carrying") or not has_rod(view):
        hidden.add("fish")
    if not any(e.get("CanCook") for e in as_list(view.get("Bag"))):
        hidden.add("cook")
    if not count_item(view, "Wood"):
        hidden |= {"add_wood", "make_fire"}
    elif count_item(view, "Wood") < 2 and not any(e.get("Note") == "꺼짐" and e.get("Distance", 99) <= 10 for e in as_list(view.get("Fires"))):
        hidden.add("make_fire")  # 새 모닥불은 나무토막 2개. 꺼진 불은 1개로도 다시 피울 수 있음
    if not count_item(view, "Stone"):
        hidden.add("throw")
    if not any(e["Id"].startswith("Axe") for e in as_list(view.get("Gear"))):
        hidden.add("chop")
    if not view.get("Mission"):
        hidden |= {"open_bag", "check_gear"}
    return {name: about for name, about in ACTIONS.items() if name not in hidden}


def make_schema(view, actions, only=None):
    """지금 보이는 번호와 가진 아이템, 할 수 있는 행동만 답할 수 있게 함. only: 이 행동의 대상만 다시 물을 때"""
    targets = ["", *DIRECTIONS] + [e["Id"] for key in ("Things", "Fires", "Animals", "Trees", "Waters", "Mates") for e in as_list(view.get(key))]
    if (view.get("Mission") or {}).get("TargetDistance") is not None:
        targets.append("mission")
    items = {""} | {e["Id"] for key in ("Bag", "Recipes") for e in as_list(view.get(key))}
    names, items = list(actions), sorted(items)
    if only:
        field, choices = get_choices(view, only)
        names, targets, items = [only], choices if field == "target" else [""], choices if field == "item" else [""]
    properties = {
        "thought": {"type": "string", "maxLength": 90},
        "action": {"type": "string", "enum": names},
        "target": {"type": "string", "enum": targets},
        "item": {"type": "string", "enum": items},
        "say": {"type": "string", "maxLength": 50},
        "issue": {"type": "string", "maxLength": 120},
    }
    return {"type": "object", "properties": properties, "required": list(ANSWER_KEYS)}


RULES = """너는 협동 생존 게임 "Frost Nights"의 테스터 {name}({role})이다. {style}
눈 덮인 섬에 비행기가 추락했고, 동료 테스터들과 같은 방에서 추위와 배고픔을 이기며 최대한 많은 밤을 버틴다.

게임의 규칙
- HP, 체온, 포만감, 기력은 모두 100이 가장 좋다. 체온 30 이하나 포만감 10 이하면 HP가 줄고, HP가 0이면 기절한다.
- 체감온도가 0보다 낮으면 체온이 줄어든다. 타는 불 곁이나 집 안이 따뜻하다. 밤은 훨씬 춥다.
- 불을 피우려면 나무토막이 필요하다. 나무 아래의 나뭇가지와 눈밭의 나무토막을 줍거나, 도끼로 나무를 벤다.
- 낚싯대가 있으면 물이나 언 호수에서 낚시(fish)로 식량을 얻는다. 낚싯대는 나뭇가지 3개와 건조한 힘줄끈 5개로 만들거나 보관함에서 찾는다. 날생선은 불에 구워(cook) 먹는다.
- 골절은 부목, 출혈은 붕대, HP는 구급상자로 회복한다. 늑대와 곰은 위험하니 무기가 없으면 피한다.
- 동료가 기절하면 60초 안에 가서 심폐소생술(interact)을 해야 한다. 가장 급한 일이다. 늦거나 모두 기절하면 마지막으로 누운 침대 옆에서 깨어나지만 가방에 든 것을 모두 잃는다.

행동 (한 번에 하나)
{actions}

답하는 법: JSON 하나만.
- thought: 왜 이 행동을 고르는지 한국어로 짧게 한 문장(40자 안팎). target 과 item 은 필요 없으면 빈 문자열. 목록에 있는 번호와 Id 만 쓴다.
- say: 동료에게 할 말이 있을 때만 짧게, 없으면 빈 문자열.
- issue: 거의 항상 빈 문자열. 게임이 규칙이나 화면 안내와 다르게 움직인 것이 방금 결과에 뚜렷이 보일 때만 무엇을 했고 무엇이 잘못됐는지 한 문장으로 적는다.
  위의 행동 이름, 번호, 목록은 너를 움직이는 도구일 뿐 게임이 아니므로 그것에 대한 불평, 추측, 질문, 동료 이야기는 적지 않는다.
- craft 는 "만들 수 있는 것"에 있는 것만 된다. 거기에 없으면 재료부터 모은다.
- 방금 실패한 행동을 똑같이 되풀이하지 않는다. 임무가 있으면 임무의 할 일을 먼저 한다."""


def log_line(text):
    print(datetime.now().strftime("%H:%M:%S"), text, flush=True)


class Session:
    """테스트 한 번의 기록. 사건은 파일에 한 줄씩 적고, 지금 상태는 메모리에 둠"""

    def __init__(self):
        LOGS.mkdir(exist_ok=True)
        base = name = datetime.now().strftime("%Y%m%d-%H%M%S")
        number = 1
        while (LOGS / f"{name}.jsonl").exists():
            number += 1
            name = f"{base}-{number}"
        self.name = name
        self.path = LOGS / f"{name}.jsonl"
        self.lock = threading.Lock()
        self.saved_at = 0
        self.memory = {n: Memory() for n in range(1, len(TESTERS) + 1)}
        self.talks = deque(maxlen=6)
        self.write("start", Model=options.model, Testers=[{k: t[k] for k in ("Name", "Role", "Start")} for t in TESTERS[:options.count]])

    def write(self, kind, **data):
        line = json.dumps({"T": round(time.time(), 2), "Kind": kind, **data}, ensure_ascii=False)
        with self.lock, self.path.open("a", encoding="utf-8") as file:
            file.write(line + "\n")


class Memory:
    """테스터 한 명이 기억하는 것"""

    def __init__(self):
        self.history = deque(maxlen=8)
        self.fails = 0
        self.fail_key = None
        self.fail_action = None
        self.step = None
        self.step_at = 0
        self.is_reported = False
        self.issue_at = 0


session = None
session_lock = threading.Lock()


def get_session(is_new=False):
    global session
    with session_lock:
        if is_new or not session:
            session = Session()
            log_line(f"새 테스트 기록: tools/tester_logs/{session.name}.jsonl")
        return session


# 판단 ------------------------------------------------------------------------
def number(value):
    return round(value) if isinstance(value, (int, float)) else "?"


def as_list(value):
    return value if isinstance(value, list) else []  # Roblox 는 빈 표를 [] 로도 {} 로도 보낼 수 있음


def describe(view, memory, talks, me):
    """게임이 보낸 상황을 LLM 이 읽을 글로"""
    lines = []
    phase = {"Day": "낮", "Night": "밤"}.get(view.get("Phase"), "?")
    lines.append(f"{phase} (끝나기까지 {number(view.get('PhaseLeft'))}초), 버틴 밤 {number(view.get('Nights'))}, 날씨 {view.get('Weather', '?')}")
    lines.append(f"HP {number(view.get('HP'))}, 체온 {number(view.get('Warmth'))}, 체감온도 {number(view.get('FeelsLike'))}도, 포만감 {number(view.get('Hunger'))}, 기력 {number(view.get('Stamina'))}")
    if as_list(view.get("Injuries")):
        lines.append("부상: " + ", ".join(view["Injuries"]))
    if view.get("Carrying"):
        lines.append(f"두 손에 {view['Carrying']}을(를) 들고 있음. 다른 일을 하려면 먼저 put_down")
    if view.get("Resting"):
        lines.append("지금 쉬는 중")
    mission = view.get("Mission")
    if mission:
        lines.append(f"\n[임무 {mission['Number']}-{mission['Step']}] {mission['Title']}: {mission['Text']}\n방법: {mission.get('Hint', '')}")
        if mission.get("Detail"):
            lines.append(f"진행: {mission['Detail']}")
        if mission.get("TargetDistance") is not None:
            lines.append(f"목적지(mission): {mission.get('TargetName')}, 거리 {mission['TargetDistance']}")
    gear = [g["Name"] + (" (손에 듦)" if g.get("IsHeld") else "") for g in as_list(view.get("Gear"))]
    lines.append("\n장비: " + (", ".join(gear) or "없음"))
    bag = [f"{i['Name']} {i['Count']}개 [item {i['Id']}{', ' + i['Use'] if i.get('Use') else ''}{', 구울 수 있음' if i.get('CanCook') else ''}]" for i in as_list(view.get("Bag"))]
    lines.append("가방: " + (", ".join(bag) or "비어 있음"))
    recipes = [f"{r['Name']} [item {r['Id']}{', 불 필요' if r.get('NeedsFire') else ''}]" for r in as_list(view.get("Recipes"))]
    if recipes:
        lines.append("만들 수 있는 것: " + ", ".join(recipes))
    for key, title in (("Things", "근처의 상호작용"), ("Fires", "불"), ("Animals", "동물"), ("Trees", "나무"), ("Waters", "낚시할 곳"), ("Mates", "동료")):
        entries = [f"{e['Id']} {mate_name(e['Name'])}{' (' + e['Note'] + ')' if e.get('Note') else ''} {e['Direction']}쪽 {e['Distance']}" for e in as_list(view.get(key))]
        if entries:
            lines.append(f"{title}: " + " / ".join(entries))
    if as_list(view.get("Notices")):
        lines.append("\n화면 알림: " + " / ".join(view["Notices"]))
    if memory.history:
        lines.append("\n지금까지 한 일 (오래된 것부터):\n" + "\n".join(memory.history))
    heard = [f"{name}: {text}" for name, text in talks if name != me]
    if heard:
        lines.append("동료의 말: " + " / ".join(heard))
    lines.append("\n다음 행동 하나를 JSON 으로 답해라.")
    return "\n".join(lines)


def mate_name(name):
    """Studio 의 가짜 이름(Player1)을 테스터 이름으로"""
    match = re.fullmatch(r"Player(\d)", name)
    index = int(match.group(1)) if match else 0
    return TESTERS[index - 1]["Name"] if 1 <= index <= len(TESTERS) else name


def ask_llm(tester, text, schema, actions):
    rules = RULES.format(name=tester["Name"], role=tester["Role"], style=tester["Style"],
                         actions="\n".join(f"- {name}: {about}" for name, about in actions.items()))
    body = {
        "model": options.model, "stream": False, "think": False, "keep_alive": "15m", "format": schema,
        "options": {"num_ctx": 8192, "num_predict": 300, "temperature": 0.6},
        "messages": [{"role": "system", "content": rules}, {"role": "user", "content": text}],
    }
    request = urllib.request.Request(OLLAMA + "/api/chat", json.dumps(body).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=50) as response:  # Roblox 의 HTTP 제한 시간보다 짧게
        answer = json.loads(json.load(response)["message"]["content"])
    if answer.get("action") not in actions:
        raise ValueError("모르는 행동: " + str(answer.get("action")))
    return {key: str(answer.get(key) or "").strip() for key in ANSWER_KEYS}


def fallback(view):
    """LLM 이 답하지 못했을 때의 간단한 규칙"""
    things = as_list(view.get("Things"))
    choice = {"action": "explore", "target": random.choice(["동", "남", "서", "북"]), "item": ""}
    if view.get("Carrying"):
        choice = {"action": "put_down", "target": "", "item": ""}
    elif (view.get("Mission") or {}).get("TargetDistance", 0) > 8:
        choice = {"action": "goto", "target": "mission", "item": ""}
    elif things and random.random() < 0.7:
        choice = {"action": "interact", "target": random.choice(things)["Id"], "item": ""}
    return {**choice, "thought": "(LLM 이 답하지 못해 규칙으로 고름)", "say": "", "issue": ""}


def remember(now, index, memory, view):
    """방금 한 행동의 결과를 기억하고, 되풀이되는 실패와 멈춘 임무를 문제로 적음"""
    last = view.get("Last")
    if last:
        result = "성공" if last.get("IsOk") else "실패"
        memory.history.append(f"- {last.get('Action')} {last.get('Target') or ''}{last.get('Item') or ''} → {result}: {last.get('Text')}")
        now.write("result", Tester=index, **last)
        key = (last.get("Action"), last.get("Text"))
        memory.fails = 0 if last.get("IsOk") else memory.fails + 1 if key == memory.fail_key else 1
        memory.fail_key = key
        memory.fail_action = last.get("Action") if memory.fails >= 2 else None  # 두 번 잇달아 실패한 행동은 다음 판단에서 뺌
        if memory.fails == 4:
            now.write("issue", Tester=index, Source="반복 실패", Text=f"같은 행동이 4번 잇달아 실패: {last.get('Text')}", Position=view.get("Position"))
    mission = view.get("Mission")
    step = (mission["Number"], mission["Step"]) if mission else None
    if step != memory.step:
        memory.step, memory.step_at, memory.is_reported = step, time.time(), False
        if step:
            now.write("mission", Tester=index, Number=step[0], Step=step[1], Title=mission["Title"], Text=mission["Text"])
    elif step and not memory.is_reported and time.time() - memory.step_at > 240:
        memory.is_reported = True
        now.write("issue", Tester=index, Source="임무 정체", Text=f"임무 {step[0]}-{step[1]} '{mission['Text']}' 에서 4분 넘게 나아가지 못함", Position=view.get("Position"))


def name_target(view, answer):
    """대시보드에 번호와 Id 대신 보일 이름"""
    if answer["target"] == "mission":
        return (view.get("Mission") or {}).get("TargetName") or "임무 목적지"
    for key in ("Things", "Fires", "Animals", "Trees", "Waters", "Mates", "Bag", "Recipes"):
        for entry in as_list(view.get(key)):
            if entry["Id"] in (answer["target"], answer["item"]):
                return mate_name(entry["Name"])
    return answer["target"] or answer["item"]


def decide(view):
    now = get_session()
    index = int(view.get("Tester") or 0)
    if not 1 <= index <= len(TESTERS):
        raise ValueError("모르는 테스터")
    tester, memory = TESTERS[index - 1], now.memory[index]
    remember(now, index, memory, view)
    started = time.time()
    try:
        text, actions = describe(view, memory, list(now.talks), tester["Name"]), get_actions(view, memory.fail_action)
        answer = ask_llm(tester, text, make_schema(view, actions), actions)
        field, choices = get_choices(view, answer["action"])
        if field and answer[field] not in choices and not (answer["action"] == "goto" and answer["target"] in DIRECTIONS):
            # 행동과 맞지 않는 번호를 고름: 행동은 그대로 두고 대상만 다시 물음
            action = answer["action"]
            hint = f"\n{action} 을(를) 하기로 했다. {field} 은(는) 다음 중 하나다: {', '.join(choices)}"
            answer = ask_llm(tester, text + hint, make_schema(view, actions, action), {action: ACTIONS[action]})
    except Exception as error:  # 시간 초과, 잘린 JSON, ollama 꺼짐
        now.write("log", Source="두뇌", Level="Error", Message=f"LLM 응답 실패 ({tester['Name']}): {error}")
        answer = fallback(view)
    if answer["action"] == "goto" and answer["target"] in DIRECTIONS:
        answer["action"] = "explore"
    if answer["say"]:
        now.talks.append((tester["Name"], answer["say"]))
    if answer["issue"] and time.time() - memory.issue_at > 60:  # 같은 이야기를 되풀이해서 적지 않게
        memory.issue_at = time.time()
        now.write("issue", Tester=index, Source="테스터 제보", Text=answer["issue"], Position=view.get("Position"))
    now.write("decide", Tester=index, Thought=answer["thought"], Action=answer["action"], Target=answer["target"], Item=answer["item"], Name=name_target(view, answer),
              Say=answer["say"], Seconds=round(time.time() - started, 1), Notices=as_list(view.get("Notices")))
    log_line(f"{tester['Name']}: {answer['action']} {answer['target']}{answer['item']} - {answer['thought']}")
    return {"Action": answer["action"], "Target": answer["target"], "Item": answer["item"]}


def start_session(_):
    """게임이 새로 시작됨. 오래 기다리는 동안 내려간 모델도 다시 올려 둠"""
    threading.Thread(target=check_model, daemon=True).start()
    return {"Session": get_session(True).name}


def save_status(body):
    now = get_session()
    if time.time() - now.saved_at >= 2:  # 게임이 보내는 간격 그대로
        now.saved_at = time.time()
        now.write("status", **body)
    return {}


def save_logs(body):
    now = get_session()
    for entry in as_list(body.get("Logs")):
        now.write("log", Source=entry.get("Source"), Level=entry.get("Level"), Message=entry.get("Message"))
    return {}


# 대시보드에 주는 것 ------------------------------------------------------------
def read_events(name, offset):
    """기록 파일의 offset 바이트 뒤에 새로 적힌 사건들"""
    if not SESSION_NAME.match(name) or not (LOGS / f"{name}.jsonl").is_file():
        return None
    with (LOGS / f"{name}.jsonl").open("rb") as file:
        file.seek(max(0, offset))
        data = file.read(4_000_000)
    data = data[:data.rfind(b"\n") + 1]  # 쓰다 만 줄은 다음에
    events = []
    for line in data.splitlines():
        try:
            events.append(json.loads(line))
        except ValueError:
            pass
    return {"Offset": max(0, offset) + len(data), "Events": events}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def reply(self, code, body, kind="application/json; charset=utf-8"):
        data = body if isinstance(body, bytes) else json.dumps(body, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def is_local(self):
        """다른 웹사이트가 브라우저를 통해 읽거나 쓰지 못하게"""
        hosts = (f"localhost:{PORT}", f"127.0.0.1:{PORT}")
        origin = self.headers.get("Origin")
        return self.headers.get("Host") in hosts and (not origin or urlparse(origin).netloc in hosts)

    def do_GET(self):
        url = urlparse(self.path)
        query = parse_qs(url.query)
        if not self.is_local():
            self.reply(403, {})
        elif url.path == "/ping":
            self.reply(200, {"Signal": SIGNAL, "Count": options.count, "Starts": [t["Start"] for t in TESTERS[:options.count]]})
        elif url.path == "/":
            self.reply(200, PAGE.read_bytes(), "text/html; charset=utf-8")
        elif url.path == "/api/sessions":
            names = sorted((p.stem for p in LOGS.glob("*.jsonl")), reverse=True)
            self.reply(200, {"Sessions": names, "Live": session.name if session else None})
        elif url.path == "/api/events":
            offset = query.get("offset", ["0"])[0]
            events = read_events(query.get("session", [""])[0], int(offset) if offset.isdigit() else 0)
            self.reply(200 if events else 404, events or {})
        else:
            self.reply(404, {})

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        routes = {"/decide": decide, "/status": save_status, "/log": save_logs, "/session": start_session}
        run = routes.get(self.path)
        if not self.is_local() or not run:
            self.reply(403 if run else 404, {})
            return
        try:
            self.reply(200, run(json.loads(body)))
        except (ValueError, KeyError, TypeError, AttributeError) as error:
            log_line(f"잘못된 요청 {self.path}: {error!r}")
            self.reply(400, {"Error": str(error)})

    def log_message(self, *args):
        pass


def check_model():
    """모델이 있는지 확인하고, 첫 판단이 늦지 않게 미리 올려 둠"""
    try:
        with urllib.request.urlopen(OLLAMA + "/api/tags", timeout=5) as response:
            names = [m["name"] for m in json.load(response)["models"]]
    except OSError:
        log_line("⚠️ ollama 가 꺼져 있습니다. 켤 때까지 테스터는 간단한 규칙으로만 움직입니다. (ollama serve)")
        return
    if options.model not in names and options.model + ":latest" not in names:
        log_line(f"⚠️ {options.model} 모델이 없습니다. 있는 모델: {', '.join(names) or '없음'}  (--model 로 고르세요)")
        return
    log_line(f"{options.model} 모델을 올리는 중...")
    body = {"model": options.model, "keep_alive": "15m", "options": {"num_ctx": 8192}}
    try:
        urllib.request.urlopen(urllib.request.Request(OLLAMA + "/api/generate", json.dumps(body).encode()), timeout=180).read()
        log_line("모델 준비 완료")
    except OSError as error:
        log_line(f"⚠️ 모델을 올리지 못했습니다: {error}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="로컬 LLM 테스터와 대시보드")
    parser.add_argument("--model", default=MODEL)
    parser.add_argument("--count", type=int, default=len(TESTERS), choices=range(1, len(TESTERS) + 1))
    options = parser.parse_args()
    LOGS.mkdir(exist_ok=True)
    try:
        server = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)  # 이 컴퓨터 안에서만 받음
    except OSError:
        raise SystemExit(f"포트 {PORT} 을 이미 쓰고 있습니다. 이 프로그램이 다른 터미널에 켜져 있는지 확인해 주세요.")
    threading.Thread(target=check_model, daemon=True).start()
    log_line(f"대시보드 http://localhost:{PORT}")
    log_line(f"Studio 에서 여러 명 테스트(Server & Clients, {options.count}명)를 시작하세요. 끝내려면 Ctrl+C")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
