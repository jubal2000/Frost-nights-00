#!/usr/bin/env python3
"""간판·메뉴·아이템 이름의 영어 번역표(src/localization/GameText.csv)를 만듭니다.

  python3 tools/make_translations.py

문구나 아이템을 더하거나 바꾸면 아래 목록에 영어를 적고 다시 실행하세요. 빠진 이름이 있으면 알려 주고 멈춥니다.
Roblox 는 화면의 글자 전체가 표의 글자와 똑같을 때 바꿔 주므로, 아이콘이나 빈칸이 붙는 메뉴 글자도 붙은 그대로 넣습니다.
숫자가 바뀌는 문구("3초 남음")와 알림 문장은 넣지 않습니다.
"""
import csv, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "src/localization/GameText.csv"

SIGNS = {
    "생선 가공 공장": "FISH PROCESSING PLANT", "통조림 공장": "CANNERY", "등대 관리소": "LIGHTHOUSE OFFICE",
    "전파 송신소": "RADIO STATION", "수력 발전소": "HYDRO POWER PLANT",
    "사무실": "OFFICE", "소장실": "MANAGER", "당직실": "DUTY ROOM",
}

# 아이템, 장비, 가구, 건축 부품, 장착 칸, 동물, 스킬, 디버프의 이름
NAMES = {
    # 재료와 식량
    "땔감": "Firewood", "나뭇가지": "Branch", "돌": "Stone", "탄산음료": "Soda", "과자": "Chips", "크래커": "Crackers",
    "에너지바": "Energy Bar", "치즈": "Cheese", "통조림": "Canned Food", "날고기": "Raw Meat", "구운 고기": "Cooked Meat",
    "옥수수": "Corn", "감자": "Potato", "당근": "Carrot", "구운 옥수수": "Roasted Corn", "구운 감자": "Baked Potato",
    "베리 당근 샐러드": "Berry Carrot Salad", "옥수수죽": "Corn Porridge", "채소 수프": "Vegetable Soup", "고기 스튜": "Meat Stew",
    "빙어": "Smelt", "청어": "Herring", "송어": "Trout", "대구": "Cod", "생선구이": "Grilled Fish", "큰 생선구이": "Large Grilled Fish",
    "송어 수프": "Trout Soup", "대구탕": "Cod Stew", "미끼": "Bait",
    "붕어": "Crucian Carp", "잉어": "Carp", "민물장어": "Freshwater Eel", "문어": "Octopus", "바닷가재": "Lobster", "해초": "Seaweed",
    "장어구이": "Grilled Eel", "문어구이": "Grilled Octopus", "바닷가재구이": "Grilled Lobster",
    "잉어 조림": "Braised Carp", "장어탕": "Eel Stew", "해초국": "Seaweed Soup", "문어 해초무침": "Octopus Seaweed Salad", "바닷가재 스튜": "Lobster Stew",
    "민물새우": "Freshwater Shrimp", "방어": "Yellowtail", "다랑어": "Tuna", "청새치": "Marlin", "다랑어 스테이크": "Tuna Steak", "청새치 스테이크": "Marlin Steak",
    "화려한 미끼": "Fancy Bait", "베리 미끼": "Berry Bait", "고기 미끼": "Meat Bait",
    "베리": "Berries", "가죽": "Hide", "깃털": "Feather", "성냥": "Matches", "천": "Cloth", "붕대": "Bandage", "부목": "Splint",
    "소독약": "Disinfectant", "소독이끼": "Healing Moss", "항생제": "Antibiotics", "항생버섯": "Healing Mushroom",
    "고철": "Scrap Metal", "화살": "Arrow", "총알": "Bullet",
    # 2~5등급 장비
    "사냥 소총": "Hunting Rifle", "정밀 소총": "Precision Rifle", "상급 소총": "Fine Rifle", "극지 소총": "Polar Rifle",
    "군용 권총": "Military Pistol", "강화 권총": "Reinforced Pistol", "상급 권총": "Fine Pistol", "극지 권총": "Polar Pistol",
    "사냥 활": "Hunting Bow", "강화 활": "Reinforced Bow", "상급 활": "Fine Bow", "극지 활": "Polar Bow",
    "벌목 도끼": "Logging Axe", "강철 도끼": "Steel Axe", "상급 도끼": "Fine Axe", "극지 도끼": "Polar Axe",
    "사냥 나이프": "Hunting Knife", "강철 나이프": "Steel Knife", "상급 나이프": "Fine Knife", "극지 나이프": "Polar Knife",
    "작업 망치": "Work Hammer", "강철 망치": "Steel Hammer", "상급 망치": "Fine Hammer", "극지 망치": "Polar Hammer",
    "기름 횃불": "Oil Torch", "송진 횃불": "Resin Torch", "상급 횃불": "Fine Torch", "극지 횃불": "Polar Torch",
    "대나무 낚싯대": "Bamboo Fishing Rod", "강화 낚싯대": "Reinforced Fishing Rod", "상급 낚싯대": "Fine Fishing Rod", "극지 낚싯대": "Polar Fishing Rod",
    # 가구와 보관함
    "창문": "Window", "테이블": "Table", "의자": "Chair", "침대": "Bed", "솜 침대": "Padded Bed", "양털 침대": "Wool Bed", "모피 침대": "Fur Bed", "극지 침대": "Polar Bed", "캐비닛": "Cabinet", "서랍장": "Drawers", "상자": "Chest",
    "여행가방": "Suitcase", "썰매": "Sled", "공용상자": "Shared Chest", "건져 올린 상자": "Salvaged Chest", "화려한 상자": "Fancy Chest",
    # 장비
    "소총": "Rifle", "권총": "Pistol", "활": "Bow", "도끼": "Axe", "서바이벌 나이프": "Survival Knife",
    "망치": "Hammer", "횃불": "Torch", "낚싯대": "Fishing Rod",
    # 건축 부품
    "바닥": "Floor", "벽": "Wall", "문 달린 벽": "Door Wall", "창문 달린 벽": "Window Wall", "지붕": "Roof", "2층 계단": "Stairs",
    "2층 바닥": "Upper Floor", "벽난로": "Fireplace", "굴뚝": "Chimney", "돌 벽": "Stone Wall", "돌벽 문": "Stone Door Wall",
    "돌벽 창문": "Stone Window Wall",
    # 장착 칸
    "모자": "Hat", "얼굴": "Face", "목": "Neck", "외투": "Coat", "점퍼": "Jacket", "셔츠": "Shirt", "장갑": "Gloves",
    "겉 바지": "Overpants", "바지": "Pants", "장비 1": "Gear 1", "장비 2": "Gear 2", "장비 3": "Gear 3", "등": "Back",
    "허리 1": "Waist 1", "허리 2": "Waist 2", "양말 1": "Socks 1", "양말 2": "Socks 2", "신발": "Shoes",
    # 동물
    "꿩": "Pheasant", "토끼": "Rabbit", "사슴": "Deer", "순록": "Reindeer", "늑대": "Wolf", "곰": "Bear",
    # 디버프
    "심각한 상처": "Severe Wound", "상처 감염": "Wound Infection", "감염": "Infection", "출혈": "Bleeding", "골절": "Fracture",
}

# 옷 165종: ClothingCatalog 와 같은 순서 (종류마다 1~5등급, 등급마다 3종)
CLOTHES = """
Worn Knit Hat|Thin Hood Cap|Faded Work Cap|Thick Beanie|Earflap Hat|Canvas Hat|Wool Hat|Windproof Hood|Leather Winter Hat|Fur Winter Hat|Alpine Wind Hat|Reinforced Winter Hat|Polar Fur Hat|Polar Windproof Hood|Polar Explorer Hat
Cloth Mask|Worn Goggles|Work Mask|Knit Mask|Ski Goggles|Leather Mask|Fleece Balaclava|Windproof Mask|Reinforced Goggles|Wool Balaclava|Alpine Goggles|Reinforced Face Guard|Polar Balaclava|Polar Windproof Goggles|Polar Face Guard
Tattered Scarf|Thin Scarf|Cotton Bandana|Knit Scarf|Neck Gaiter|Canvas Neck Cover|Wool Scarf|Windproof Neck Warmer|Leather Neck Guard|Cashmere Scarf|Alpine Neck Warmer|Reinforced Neck Guard|Polar Fur Scarf|Polar Neck Warmer|Polar Neck Guard
Worn Wool Coat|Thin Windbreaker|Work Overcoat|Quilted Coat|Waterproof Windbreaker|Canvas Coat|Duck Down Coat|Windproof Parka|Leather Coat|Goose Down Coat|Alpine Parka|Reinforced Parka|Polar Fur Coat|Polar Windproof Parka|Polar Explorer Coat
Pilled Jacket|Thin Zip-Up|Work Jacket|Fleece Jacket|Windproof Zip-Up|Denim Jacket|Wool Jacket|Softshell Jacket|Leather Jacket|Duck Down Jacket|Alpine Jacket|Reinforced Jacket|Polar Down Jacket|Polar Windproof Jacket|Polar Explorer Jacket
Tattered Cotton Shirt|Thin Long Sleeve|Work Shirt|Flannel Shirt|Tight-Knit Long Sleeve|Denim Shirt|Brushed Shirt|Turtleneck|Thick Work Shirt|Merino Shirt|Alpine Turtleneck|Reinforced Shirt|Polar Thermal Shirt|Polar Turtleneck|Polar Explorer Shirt
Holey Wool Gloves|Thin Gloves|Cotton Work Gloves|Knit Gloves|Ski Gloves|Work Gloves|Wool Mittens|Windproof Gloves|Leather Gloves|Fur Gloves|Alpine Gloves|Reinforced Gloves|Polar Mittens|Polar Windproof Gloves|Polar Explorer Gloves
Worn Quilted Pants|Thin Waterproof Pants|Work Overpants|Padded Overpants|Ski Pants|Canvas Overpants|Duck Down Overpants|Windproof Overpants|Leather Overpants|Goose Down Overpants|Alpine Overpants|Reinforced Overpants|Polar Fur Overpants|Polar Windproof Overpants|Polar Explorer Overpants
Tattered Cotton Pants|Thin Sweatpants|Worn Jeans|Corduroy Pants|Tight-Knit Cotton Pants|Thick Jeans|Brushed Pants|Softshell Pants|Cargo Pants|Wool Pants|Alpine Pants|Reinforced Cargo Pants|Polar Thermal Pants|Polar Windproof Pants|Polar Explorer Pants
Holey Socks|Thin Socks|Cotton Socks|Knit Socks|Long Socks|Work Socks|Wool Socks|Windproof Socks|Hiking Socks|Merino Socks|Alpine Socks|Reinforced Socks|Polar Thermal Socks|Polar Windproof Socks|Polar Explorer Socks
Worn Fur Shoes|Tattered Sneakers|Work Shoes|Quilted Boots|Rubber Boots|Leather Boots|Wool Boots|Windproof Boots|Hiking Boots|Fur Boots|Alpine Boots|Reinforced Hiking Boots|Polar Fur Boots|Polar Windproof Boots|Polar Explorer Boots
"""

# 상호작용 안내의 동작 (꾹 누르는 것은 뒤에 " (꾹)" 이 붙음)
ACTIONS = {
    "열기": "Open", "닫기": "Close", "불 다루기": "Use Fire", "누워서 쉬기": "Lie Down", "앉아서 쉬기": "Sit Down",
    "심폐소생술": "CPR", "떼기": "Pry Off", "들기": "Pick Up", "끌기": "Pull", "놓기": "Let Go", "줍기": "Pick Up",
    "뜯기": "Gather", "따기": "Pick", "베리 찾기": "Search for Berries", "수확하기": "Harvest",
}
OBJECTS = {
    "문": "Door", "꺼진 벽난로": "Unlit Fireplace", "꺼진 난로": "Unlit Stove", "꺼진 불": "Unlit Fire", "꺼진 모닥불": "Unlit Campfire",
    "버섯": "Mushroom", "베리 덤불": "Berry Bush",
}
FIRES = {"모닥불": "Campfire", "작은 모닥불": "Small Campfire", "난로": "Stove", "벽난로": "Fireplace", "불": "Fire"}

# 메뉴와 창의 글자. 화면에 나오는 그대로
MENUS = {
    # 오른쪽 아래 버튼과 창 제목
    "🧥\n장비": "🧥\nGear", "🧥\n장비 (C)": "🧥\nGear (C)", "⭐\n스킬": "⭐\nSkills", "⭐\n스킬 (K)": "⭐\nSkills (K)",
    "🏗️\n건설": "🏗️\nBuild", "🏗️\n건설 (X)": "🏗️\nBuild (X)", "🛠️\n제작": "🛠️\nCraft",
    "장비": "Gear", "비어 있음": "Empty", "바꾸기 (테스트용)": "Swap (test)", "⭐ 스킬": "⭐ Skills", "🛠️ 제작": "🛠️ Craft", "🧵 재봉": "🧵 Sewing", "🍲 요리": "🍲 Cooking",
    # 스킬·제작
    "만들기": "Make", "수선": "Repair", "🔒 제작기술 레벨이 더 필요해요": "🔒 Needs a higher Crafting level",
    # 건축
    "🪵\n나무 건축": "🪵\nWood", "🪨\n돌 건축": "🪨\nStone", "◀\n뒤로": "◀\nBack", "🔨\n철거": "🔨\nRemove", "🔄\n돌리기": "🔄\nRotate",
    "🔄\n돌리기 (R)": "🔄\nRotate (R)", "✖\n끝내기": "✖\nDone", "✖\n끝내기 (X)": "✖\nDone (X)", "🔨 하기": "🔨 Do It", "✖ 취소": "✖ Cancel",
    "망치를 손에 들어야 철거할 수 있어요": "Hold a hammer to remove parts", "철거할 부품을 가리키세요": "Point at a part to remove",
    "어떤 재료로 지을지 고르세요": "Choose a building material",
    "짓는 중 · 취소 버튼을 누르면 멈춰요": "Building · Tap Cancel to stop", "짓는 중 · 오른쪽 클릭: 취소": "Building · Right-click: cancel",
    # 가방
    "모두 획득": "Take All", "누르면 가방으로 꺼내기": "Click to take", "누르면 메뉴": "Click for menu",
    "누르면 넣기 (땔감과 돌만) · 오른쪽 클릭: 메뉴": "Click to store (firewood & stone only) · Right-click: menu",
    "누르면 썰매에 싣기 · 오른쪽 클릭: 메뉴": "Click to load the sled · Right-click: menu",
    "누르면 가구에 넣기 · 오른쪽 클릭: 메뉴": "Click to store · Right-click: menu",
    "누르면 장착 · 오른쪽 클릭: 메뉴": "Click to equip · Right-click: menu",
    "누르면 꺼내기 · 창문과 가구는 손에 듦": "Click to take · Windows & furniture go in your hands",
    "⚠️ 곧 사라지는 상자예요!\n안에 남은 물건도 함께 없어져요.": "⚠️ This chest will vanish soon!\nAnything left inside is lost.",
    # 배고픔 디버프
    "배고픔": "Starving", "⚡ 기력 소모 2배": "⚡ 2x stamina use", "⚡ 기력 회복 절반": "⚡ Half recovery", "❤️ HP 초당 -1": "❤️ HP -1 per sec", "오른클릭: 먹기": "Right-click: eat", "눌러서 먹기": "Tap to eat", "🍗 눌러서 바로 먹기": "🍗 Click to eat", "   가방에 먹을 것이 없어요": "   No food in your bag",
    # 아이템 정보
    "⚔️ 공격력": "⚔️ Attack", "⚙️ 효율": "⚙️ Efficiency", "📏 사거리": "📏 Range", "🔥 방한": "🔥 Warmth", "🌬️ 방풍": "🌬️ Windproof", "🛡️ 방어력": "🛡️ Defense", "🧵 내구도": "🧵 Durability",
    "0 (효과 없음)": "0 (no effect)", "누르면 두 손으로 들기": "Click to carry with both hands",
    # 낚시
    "🎣 입질을 기다리는 중": "🎣 Waiting for a bite", "❗ 지금 클릭!": "❗ Click now!",
    "나올 수 있는 물건": "Possible items", "종류": "Type", "확률": "Chance", "옷": "Clothing", "도구": "Tool", "음식": "Food",
    "구입할 수 없는 계정": "Not available for this account", "미끼 선택": "Choose bait", "가진 미끼가 없어요": "You have no bait", "미끼 없이": "No bait",
    # 조준
    '🖱️ <font color="#FDE047">오른쪽 클릭: 발사</font>   ·   왼쪽 버튼 놓기: 조준 해제': '🖱️ <font color="#FDE047">Right-click: fire</font>   ·   Release left button: stop aiming',
}
# 가방의 오른쪽 클릭 메뉴 (앞에 빈칸 두 개)
BAG_MENU = {
    # 장비 창의 오른쪽 클릭 메뉴
    "🔁 바꾸기 (테스트용)": "🔁 Swap (test)", "이 칸의 아이템이 아직 없어요": "No items for this slot yet",
    "🎒 해제하기": "🎒 Unequip", "🧵 수리하기 · 도구는 안 돼요": "🧵 Repair · Not for tools", "🧵 수리하기 · 멀쩡해요": "🧵 Repair · Not needed",
    "🧵 수리하기 · 🧶 천 1": "🧵 Repair · 🧶 Cloth 1",
    "🎣 미끼 사용": "🎣 Use as bait", "🎣 미끼 사용 그만하기": "🎣 Stop using as bait",
    "🍴 먹기": "🍴 Eat", "🍴 먹기 · ⚠️ 감염 주의": "🍴 Eat · ⚠️ Infection risk", "👕 장착하기": "👕 Equip", "🔥 굽기 · 불 옆에서": "🔥 Cook · Near a fire", "🗑️ 버리기": "🗑️ Drop",
    "✋ 사용하기 · 불에 넣기": "✋ Use · Add to fire", "✋ 사용하기 · 불 붙이기": "✋ Use · Light a fire", "✋ 사용하기 · 출혈 치료": "✋ Use · Treat bleeding",
    "✋ 사용하기 · 골절 치료": "✋ Use · Treat fracture", "✋ 사용하기 · 상처 감염 치료": "✋ Use · Treat wound infection", "✋ 사용하기 · 감염 치료": "✋ Use · Treat infection",
}
# 불 메뉴 (앞에 빈칸 세 개)
FIRE_MENU = {
    "😌 앉아서 쉬기 · 기력 회복": "😌 Sit and rest · Recover stamina", "🔥 횃불 빼기 · 땔감 1개만큼 씀": "🔥 Take a torch · Uses 1 firewood",
    "🍲 요리하기 · 요리법 보기": "🍲 Cook · See recipes", "💨 끄기": "💨 Put out", "🧨 불 붙이기 · 성냥": "🧨 Light · Matches",
}
# 직접 쓰는 스킬의 버튼. 키보드에서는 뒤에 " (키)" 가 붙음
SKILL_BUTTONS = {"불 피우기": "Light Fire", "건축하기": "Build", "추적하기": "Track"}

read = lambda path: (ROOT / "src" / path).read_text(encoding="utf-8")
table, missing = {}, []


def add(source, english):
    if table.setdefault(source, english) != english:
        sys.exit(f"같은 글자에 번역이 두 가지입니다: {source!r} → {table[source]!r}, {english!r}")


def translate(name):
    if name not in NAMES:
        missing.append(name)
    return NAMES.get(name, "")


for group in (SIGNS, MENUS, ACTIONS, OBJECTS, FIRES):
    for source, english in group.items():
        add(source, english)
for source, english in ACTIONS.items():
    add(source + " (꾹)", english + " (hold)")
for source, english in BAG_MENU.items():
    add("  " + source, "  " + english)
for source, english in FIRE_MENU.items():
    add("   " + source, "   " + english)
for source, english in FIRES.items():
    add(source + " · 타는 중", english + " · Burning")
    add(source + " · 꺼짐", english + " · Out")

# 옷 이름과 아이콘 (ClothingCatalog 의 순서대로)
catalog = read("replicated/ClothingCatalog.luau")
korean, icons = [], []
for block in re.split(r'\n\t\tId = "', catalog)[1:]:
    icon = re.search(r'Icon = "([^"]+)"', block).group(1)
    names = [name for row in re.findall(r'^\t\t\t\{ (.*) \},$', block, re.M) for name in re.findall(r'"([^"]+)"', row)]
    korean += names
    icons += [icon] * len(names)
english = [name for line in CLOTHES.strip().splitlines() for name in line.split("|")]
if len(korean) != len(english):
    sys.exit(f"옷 이름의 개수가 다릅니다: 한국어 {len(korean)}, 영어 {len(english)}")
items = [(icon, name) for icon, name in zip(icons, korean)]
NAMES.update(zip(korean, english))

# 아이템과 장비: 이름만 나오는 칸과, 아이콘이 붙는 정보 창 제목
items += [(icon, name) for name, icon in re.findall(r'\{ Id = "\w+", Name = "([^"]+)",.*?Icon = "([^"]+)"', read("replicated/ItemCatalog.luau"))]
for kind, names, icon in re.findall(r'\{ Kind = "(\w+)", Names = \{ (.*?) \},.*?Icon = "([^"]+)"', read("replicated/GearCatalog.luau")):
    for tier, name in enumerate(re.findall(r'"([^"]+)"', names), 1):
        items.append(("🔭" if kind == "Rifle" and tier >= 4 else icon, name))
for icon, name in items:
    add(name, translate(name))
    add(f"{icon} {name}", f"{icon} {translate(name)}")

for name, icon in re.findall(r'\{ Id = "\w+", Name = "([^"]+)", Icon = "([^"]+)", Place', read("replicated/BuildCatalog.luau")):
    add(f"{icon}\n{name}", f"{icon}\n{translate(name)}")
for name in re.findall(r'Name = "([^"]+)"', read("replicated/EquipmentSlots.luau")):
    add(name, translate(name))
    if name.startswith("장비 "):
        add(name + " ✋", translate(name) + " ✋")
for name in re.findall(r'Id = "\w+", Name = "([^"]+)", Icon = "[^"]+", Skill = "(?:Craft|Cook)"', read("replicated/RecipeCatalog.luau")):
    add(name, translate(name))
    add(name + "   완성!", translate(name) + "   Done!")
    add(name + "   실패", translate(name) + "   Failed")
config = read("server/GameConfig.luau")
for name in re.findall(r'^\t\t(?:Cabinet|Drawers|Suitcase|Chest|Sled|SharedChest|FishedChest|FancyChest) = \{.*?Name = "([^"]+)"', config, re.M):
    add(name, translate(name))
for name in ("꿩", "토끼", "사슴", "순록", "늑대", "곰"):
    add(name, translate(name))

# 디버프 아이콘의 이름, 치료 창의 제목과 없는 약
item_icons = {item: (icon, name) for item, name, icon in re.findall(r'\{ Id = "(\w+)", Name = "([^"]+)",.*?Icon = "([^"]+)"', read("replicated/ItemCatalog.luau"))}
for name, icon, cures in re.findall(r'\{ Id = "\w+", Name = "([^"]+)", Icon = "([^"]+)", Color = .*?Cures = \{ (.*?) \}', read("client/SurvivalHUD.client.luau")):
    add(name, translate(name))
    add(f"{icon} {name} 치료", f"{icon} Treat {translate(name)}")
    for cure in re.findall(r'"(\w+)"', cures):
        cure_icon, cure_name = item_icons[cure]
        add(f"   {cure_icon} {cure_name} · 없음", f"   {cure_icon} {translate(cure_name)} · None")

skills = read("replicated/SkillCatalog.luau")
for action, name in SKILL_BUTTONS.items():
    add(action, name)
for action, key in re.findall(r'Action = "([^"]+)".*?Key = "(\w+)"', skills):
    if action not in SKILL_BUTTONS:
        missing.append(action)
    add(f"{action} ({key})", f"{SKILL_BUTTONS.get(action, '')} ({key})")

# 간판이 모두 들어 있는지
for path in ("server/CoastBuilder.luau", "server/RiverBuilder.luau"):
    for name in re.findall(r'\bsign\([^\n]*"([^"\n]*[가-힣][^"\n]*)"', read(path)):
        if name not in SIGNS:
            missing.append(name)

if missing:
    sys.exit("영어가 없는 이름이 있습니다. 이 파일의 목록에 적어 주세요: " + ", ".join(dict.fromkeys(missing)))
with open(OUT, "w", encoding="utf-8", newline="") as file:
    writer = csv.writer(file, lineterminator="\n")
    writer.writerow(["Key", "Source", "Context", "Example", "en"])
    for source, text in table.items():
        writer.writerow(["", source, "", "", text])
print(f"만들었습니다: {OUT} ({len(table)}개)")
