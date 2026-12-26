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
    "식용버섯": "Edible Mushroom", "버섯볶음": "Mushroom Stir-Fry", "후라이팬": "Frying Pan",
    "베리": "Berries", "가죽": "Hide", "깃털": "Feather", "성냥": "Matches", "천": "Cloth", "붕대": "Bandage", "부목": "Splint",
    "소독약": "Disinfectant", "구급상자": "First Aid Kit", "소독이끼": "Healing Moss", "항생제": "Antibiotics", "항생버섯": "Healing Mushroom",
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
    "여행가방": "Suitcase", "내 여행가방": "My Suitcase", "썰매": "Sled", "공용상자": "Shared Chest", "건져 올린 상자": "Salvaged Chest", "화려한 상자": "Fancy Chest",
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
    "문": "Door", "꺼진 벽난로": "Unlit Fireplace", "꺼진 난로": "Unlit Stove", "꺼진 불": "Unlit Fire",
    "버섯": "Mushroom", "베리 덤불": "Berry Bush",
}
FIRES = {"작은 모닥불": "Small Campfire", "난로": "Stove", "벽난로": "Fireplace", "불": "Fire"}

# 메뉴와 창의 글자. 화면에 나오는 그대로
MENUS = {
    "🦴 부상을 입어서 움직임이 느려졌습니다.": "🦴 You are injured and move more slowly.",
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
    # 로비 (LobbyUI)
    "방 목록": "Rooms", "➕ 방 만들기": "➕ Create Room", "↩️ 하던 판으로 돌아가기": "↩️ Return to your run", "아직 방이 없어요. 새로 만들어 보세요!": "No rooms yet. Create one!",
    "방 제목": "Room name", "비워 두면 이름으로 정해요": "Leave empty to use your name", "최대 인원": "Max players", "암호": "Password", "비워 두면 누구나 들어올 수 있어요": "Leave empty to let anyone join",
    "초대한 친구는 암호 없이 들어와요": "Invited friends join without the password", "취소": "Cancel", "저장": "Save", "만들기": "Make",
    "🔒 암호를 입력하세요": "🔒 Enter the password", "참여하기": "Join", "가득 참": "Full", "⚙️ 방 설정": "⚙️ Settings", "🚪 나가기": "🚪 Leave", "👋 친구 초대": "👋 Invite Friends",
    "▶️ 시작하기": "▶️ Start", "👍 OK": "👍 OK", "OK 취소": "Cancel OK", "✅ OK": "✅ OK", "빈자리": "Empty seat", "기다리는 중": "Waiting", "✈️ 이동하는 중이에요...": "✈️ Traveling...",
    "내보내기": "Kick", "밴": "Ban", "정말요?": "Sure?", "👥 멤버 관리 (P)": "👥 Members (P)", "👥 멤버 관리": "👥 Members", "함께 있는 멤버가 없어요": "No other members here",
    "방장이 이 방에서 밴했어요.": "The host banned you from this room.", "방장이 방에서 내보냈어요.": "The host removed you from the room.", "방장이 밴해서 이 방에는 들어갈 수 없어요.": "The host banned you from this room.",
    "혼자 시작하려면 OK 를 누르세요": "Press OK to play alone", "모두 OK 하면 시작해요": "Starts when everyone is OK",
    "이미 없어진 방이에요.": "That room no longer exists.", "방의 자리가 모두 찼어요.": "The room is full.", "암호가 달라요.": "Wrong password.",
    "암호를 여러 번 틀렸어요. 잠시 뒤 다시 시도해 주세요.": "Too many wrong tries. Please wait a moment.",
    # 임무 (TutorialUI)
    "보상": "Reward", "설명 보기": "Show Info", "모두 건너뛰기": "Skip All", "확인": "OK", "✅ 임무 완료!": "✅ Mission Complete!",
    "🍗 포만감": "🍗 Fullness", "⚡ 기력": "⚡ Stamina", "모닥불": "Campfire", "나무": "Tree",
    "요리 도구 · 요리해도 줄지 않음": "Cooking tool · Never used up",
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
    "🍴 먹기": "🍴 Eat", "🍴 먹기 · ⚠️ 감염 주의": "🍴 Eat · ⚠️ Infection risk", "👕 장착하기": "👕 Equip", "🔥 굽기 · 불 옆에서": "🔥 Cook · Near a fire", "🗑️ 버리기": "🗑️ Drop", "🪨 던지기": "🪨 Throw", "🪨 던지기 (H)": "🪨 Throw (H)",
    "✋ 사용하기 · 불에 넣기": "✋ Use · Add to fire", "✋ 사용하기 · 불 붙이기": "✋ Use · Light a fire", "✋ 사용하기 · HP 50 회복": "✋ Use · Restore 50 HP", "✋ 사용하기 · 출혈 치료": "✋ Use · Treat bleeding",
    "✋ 사용하기 · 골절 치료": "✋ Use · Treat fracture", "✋ 사용하기 · 상처 감염 치료": "✋ Use · Treat wound infection", "✋ 사용하기 · 감염 치료": "✋ Use · Treat infection",
}
# 불 메뉴 (앞에 빈칸 세 개)
FIRE_MENU = {
    "😌 앉아서 쉬기 · 기력 회복": "😌 Sit and rest · Recover stamina", "🔥 횃불 빼기 · 땔감 1개만큼 씀": "🔥 Take a torch · Uses 1 firewood",
    "🍲 요리하기 · 요리법 보기": "🍲 Cook · See recipes", "💨 끄기": "💨 Put out", "🧨 불 붙이기 · 성냥": "🧨 Light · Matches",
}
# 직접 쓰는 스킬의 버튼. 키보드에서는 뒤에 " (키)" 가 붙음
SKILL_BUTTONS = {"불 피우기": "Light Fire", "건축하기": "Build", "추적하기": "Track"}

# 임무 (TutorialSteps 의 문구. 화면에 나오는 그대로)
TUTORIAL = {
    "가방을 열고 구급상자를 사용하세요.": "Open your bag and use the first aid kit.",
    "나뭇가지 2개를 주워 부목을 만들고 사용하세요.": "Pick up 2 branches, then make a splint and use it.",
    "내 여행가방을 찾아 점퍼를 꺼내 입고, 장비 창에서 확인하세요.": "Find your suitcase, put on the jumper, and check it in the equipment window.",
    "땔감 3개를 모아 모닥불을 피우고 땔감을 넣으세요.": "Gather 3 firewood, light a campfire, and add wood to it.",
    "식용버섯 3개를 따서 모닥불에서 버섯볶음을 만들어 먹으세요.": "Pick 3 edible mushrooms, cook a mushroom stir-fry at the campfire, and eat it.",
    "도끼로 나무를 베고 모닥불 앞에서 쉬세요.": "Chop down a tree with your axe, then rest by the campfire.",
    "돌로 꿩을 잡아 깃털을 얻고 활과 화살을 만드세요.": "Hunt a pheasant with stones for feathers, then make a bow and an arrow.",
    "활로 토끼를 잡아 얻은 고기를 모닥불에서 구우세요.": "Hunt a rabbit with your bow and grill its meat at the campfire.",
    "소총으로 조준해 멀리 있는 늑대와 곰을 찾으세요.": "Aim your rifle to spot a wolf and a bear from far away.",
    "재료를 모아 바닥 4개와 벽, 문, 지붕으로 집을 지으세요.": "Gather materials and build a house with 4 floors, a wall, a door and a roof.",
    "나뭇가지 2개 줍기": "Pick up 2 branches",
    "표시를 따라가 눈밭에 떨어진 나뭇가지에 다가가 E 키로 주우세요.": "Follow the marker to a branch lying in the snow and press E to pick it up.",
    "표시를 따라가 눈밭에 떨어진 나뭇가지에 다가가 안내 버튼을 누르세요.": "Follow the marker to a branch lying in the snow and tap the prompt.",
    "부목에는 뼈를 받쳐 줄 단단한 나뭇가지가 필요해요. 천은 앞 임무의 보상으로 받았어요.": "A splint needs sturdy branches to hold the bone in place. You got the cloth as a reward for the last mission.",
    "나뭇가지: 부목과 활, 화살을 만드는 재료예요. 나무 아래에 떨어져 있고, 나무를 베어도 나와요.": "Branch: Used to make splints, bows and arrows. Found under trees, or by chopping them down.",
    "장비 창에서 점퍼 확인하기": "Check your jacket in the gear window",
    "C 키로 장비 창을 열어 점퍼 칸과 맨 아래의 방한 합계를 확인하고, 창을 닫으세요.": "Press C to open the gear window, check the jacket slot and the total warmth at the bottom, then close it.",
    "장비 버튼으로 장비 창을 열어 점퍼 칸과 맨 아래의 방한 합계를 확인하고, 창을 닫으세요.": "Tap the gear button, check the jacket slot and the total warmth at the bottom, then close the window.",
    "지금 옷으로 얼마나 추운 곳까지 버틸 수 있는지 알아야 더 따뜻한 옷이 필요한지 알 수 있어요.": "Knowing how much cold your clothes can handle tells you when you need warmer ones.",
    "장비 창: 입은 옷과 장비를 보고 바꾸는 창이에요.": "Gear window: Where you see and change your clothes and gear.",
    "합계: 입은 옷의 방한과 방풍, 방어력을 모두 더한 값이에요.": "Total: The warmth, windproofing and defense of everything you wear, added up.",
    "입은 점퍼는 이 칸에 보여요. 마우스를 올리면 점퍼의 방한도 나와요": "Your jacket shows up in this slot. Hover over it to see its warmth",
    "입은 점퍼는 이 칸에 보여요": "Your jacket shows up in this slot",
    "노란 글자가 방한 합계예요. 높을수록 더 추운 곳에서 버텨요": "The yellow text is your total warmth. The higher it is, the more cold you can take",
    "확인했으면 장비 창을 닫으세요": "Now close the gear window",
    "C 키나 이 버튼으로 장비 창을 여세요": "Press C or this button to open the gear window",
    "이 버튼을 눌러 장비 창을 여세요": "Tap this button to open the gear window",
    "구급상자로 HP를 회복해요.": "Restore your HP with the first aid kit.",
    "부목을 만들어 골절을 치료해요.": "Make a splint to treat your fracture.",
    "따뜻한 옷을 입어 추위를 막아요.": "Put on warm clothes to keep out the cold.",
    "불을 피워 체온을 올려요.": "Light a fire to warm up.",
    "요리를 먹어 배를 채워요.": "Cook a meal and fill up.",
    "일하고 쉬면서 기력을 관리해요.": "Work, rest and manage your stamina.",
    "재료를 모아 활과 화살을 만들어요.": "Gather materials to make a bow and arrows.",
    "활로 사냥해 고기를 구워 먹어요.": "Hunt with your bow and cook the meat.",
    "위험한 동물을 멀리서 먼저 찾아요.": "Spot dangerous animals from afar.",
    "바람을 막아 줄 집을 지어요.": "Build a house to keep out the wind.",
    "추락": "The Crash",
    "비행기가 추락하면서 크게 다쳤어요. HP가 절반밖에 없고 다리는 골절됐어요.\nHP가 0이 되면 기절해요. 가방에 있는 구급상자부터 써 보세요.": "You were badly hurt when the plane went down. Your HP is at half and your leg is fractured.\nIf your HP hits 0, you pass out. Start with the first aid kit in your bag.",
    "가방 열기": "Open your bag",
    "B 키를 누르면 가방이 열려요.": "Press B to open your bag.",
    "오른쪽 아래의 가방 버튼을 누르세요.": "Tap the bag button at the bottom right.",
    "구급상자 사용하기": "Use the first aid kit",
    "가방의 구급상자를 오른쪽 클릭하고 '사용하기'를 고르세요.": "Right-click the first aid kit in your bag and choose 'Use'.",
    "가방의 구급상자를 누르고 '사용하기'를 고르세요.": "Tap the first aid kit in your bag and choose 'Use'.",
    "부러진 다리": "Broken Leg",
    "골절되면 걷는 속도가 느려져요. 나뭇가지와 천으로 부목을 만들어 치료할 수 있어요.\n부상은 화면 왼쪽 아래의 아이콘으로 알 수 있어요.": "A fracture slows you down. Treat it with a splint made from branches and cloth.\nIcons at the bottom left show your injuries.",
    "부목 만들기": "Make a splint",
    "K 키를 누르고 제작 탭에서 부목을 만드세요. 주운 나뭇가지 2개와 보상으로 받은 천 1장이 들어가요.": "Press K and make a splint in the Craft tab. It takes the 2 branches you picked up and 1 cloth from your reward.",
    "오른쪽 아래의 제작 버튼을 누르고 부목을 만드세요. 주운 나뭇가지 2개와 보상으로 받은 천 1장이 들어가요.": "Tap the craft button at the bottom right and make a splint. It takes the 2 branches you picked up and 1 cloth from your reward.",
    "부목 사용하기": "Use the splint",
    "가방의 부목을 오른쪽 클릭하고 '사용하기'를 고르세요.": "Right-click the splint in your bag and choose 'Use'.",
    "가방의 부목을 누르고 '사용하기'를 고르세요.": "Tap the splint in your bag and choose 'Use'.",
    "추위와 체온": "Cold and Body Warmth",
    "추우면 체온이 줄고, 체온이 30 아래로 내려가면 HP도 줄어요.\n옷의 방한은 추위를, 방풍은 바람을 막아 줘요. 비행기 근처에 내 여행가방이 떨어져 있어요.": "Cold drains your warmth, and below 30 warmth you lose HP too.\nWarmth on clothes fights the cold, and windproofing blocks the wind. Your suitcase landed near the plane.",
    "내 여행가방 찾아서 열기": "Find and open your suitcase",
    "표시를 따라가 E 키를 누르고 있으면 열려요.": "Follow the marker and hold E to open it.",
    "표시를 따라가 안내 버튼을 누르고 있으면 열려요.": "Follow the marker and hold the prompt button to open it.",
    "옷을 꺼내 점퍼 입기": "Take the clothes and wear the jacket",
    "옷을 가방으로 꺼낸 다음, 가방에서 점퍼를 누르면 입어요. 모자와 장갑도 잊지 마세요.": "Move the clothes to your bag, then click the jacket in your bag to wear it. Don't forget the hat and gloves.",
    "첫 모닥불": "First Campfire",
    "불 옆에서는 체온이 올라요. 땔감 2개로 모닥불을 피우고, 땔감을 더 넣으면 오래 타요.\n바람에 꺼진 불은 성냥으로 다시 붙일 수 있어요.": "Your warmth rises next to a fire. Light a campfire with 2 firewood, and add more to keep it burning.\nIf the wind blows it out, relight it with matches.",
    "땔감 모으기": "Gather firewood",
    "눈밭에 떨어진 땔감을 주우세요. 불을 피울 것과 넣을 것까지 3개가 필요해요.": "Pick up firewood lying in the snow. You need 3: some to light the fire and some to feed it.",
    "모닥불 피우기": "Light a campfire",
    "비행기에서 조금 떨어진 눈밭에서 Z 키를 누르세요.": "Press Z on the snow a little away from the plane.",
    "비행기에서 조금 떨어진 눈밭에서 불 피우기 버튼을 누르세요.": "Tap the Light Fire button on the snow a little away from the plane.",
    "모닥불에 땔감 넣기": "Add firewood to the campfire",
    "모닥불을 눌러 '땔감 추가'를 고르세요. 불이 꺼졌으면 다시 피우세요.": "Click the campfire and choose 'Add firewood'. If it went out, light it again.",
    "포만감과 요리": "Food and Cooking",
    "시간이 지나면 포만감이 줄고, 너무 배고프면 HP도 줄어요.\n요리하면 재료를 그냥 먹을 때보다 배가 훨씬 불러요. 후라이팬으로 버섯볶음을 만들어 보세요.": "You get hungrier over time, and if you get too hungry you lose HP.\nCooked meals fill you up far more than raw ingredients. Make a mushroom stir-fry with your frying pan.",
    "식용버섯 모으기": "Gather edible mushrooms",
    "표시를 따라가 식용버섯을 3개 따세요. 숲에서도 자라요.": "Follow the marker and pick 3 edible mushrooms. They also grow in the forest.",
    "모닥불에서 버섯볶음 만들기": "Cook a mushroom stir-fry at the campfire",
    "타고 있는 모닥불 옆에서 불을 누르고 '요리하기'를 고르세요. 불이 꺼졌으면 땔감 2개로 다시 피우세요.": "Next to a burning campfire, click the fire and choose 'Cook'. If it went out, light it again with 2 firewood.",
    "버섯볶음 먹기": "Eat the mushroom stir-fry",
    "가방의 버섯볶음을 오른쪽 클릭하고 '먹기'를 고르세요.": "Right-click the mushroom stir-fry in your bag and choose 'Eat'.",
    "가방의 버섯볶음을 누르고 '먹기'를 고르세요.": "Tap the mushroom stir-fry in your bag and choose 'Eat'.",
    "기력": "Stamina",
    "걷거나 일하면 기력이 줄고, 20 아래로 내려가면 점점 느려져요.\n침대나 불 앞, 의자에서 쉬면 다시 차요. 침대가 가장 빨라요.": "Walking and working use stamina, and below 20 you slow down.\nRest in a bed, by a fire or in a chair to recover. Beds are the fastest.",
    "도끼로 나무 베기": "Chop down a tree with the axe",
    "숫자 키로 도끼를 들고, 나무 앞에서 쓰러질 때까지 클릭하세요.": "Hold the axe with a number key, then keep clicking in front of a tree until it falls.",
    "장비 칸을 눌러 도끼를 들고, 나무 앞에서 쓰러질 때까지 화면을 누르세요.": "Tap the gear slot to hold the axe, then keep tapping in front of a tree until it falls.",
    "모닥불 앞에서 쉬기": "Rest by the campfire",
    "타고 있는 모닥불을 누르고 '앉아서 쉬기'를 고르세요. 불이 꺼졌으면 땔감 2개로 다시 피우세요.": "Click a burning campfire and choose 'Sit and rest'. If it went out, light it again with 2 firewood.",
    "활 만들기": "Making a Bow",
    "도구는 재료를 모아 직접 만들 수 있어요.\n활에는 나뭇가지 3개와 천 1장, 화살에는 나뭇가지와 깃털이 필요해요. 깃털은 꿩을 잡아 얻어요.": "You can gather materials and craft your own tools.\nA bow takes 3 branches and 1 cloth. Arrows take a branch and a feather. Hunt a pheasant for feathers.",
    "활과 화살의 재료 모으기": "Gather materials for a bow and arrows",
    "돌을 주워 꿩을 가리키고 H 키로 던지세요. 잡은 꿩을 열면 깃털이 있어요.": "Pick up stones, point at a pheasant and press H to throw. Open the pheasant you caught to get feathers.",
    "돌을 주워 꿩을 바라보고, 가방의 돌을 눌러 '던지기'를 고르세요. 잡은 꿩을 열면 깃털이 있어요.": "Pick up stones, face a pheasant, tap a stone in your bag and choose 'Throw'. Open the pheasant you caught to get feathers.",
    "활과 화살 만들기": "Make a bow and arrows",
    "K 키를 누르고 제작 탭에서 활과 화살을 하나씩 만드세요.": "Press K and make a bow and some arrows in the Craft tab.",
    "오른쪽 아래의 제작 버튼을 누르고 활과 화살을 하나씩 만드세요.": "Tap the Craft button at the bottom right and make a bow and some arrows.",
    "토끼 사냥": "Rabbit Hunt",
    "고기는 배를 가장 많이 채워 줘요. 하지만 날로 먹으면 감염될 수 있으니 꼭 구워 드세요.\n활은 조용해서 동물이 놀라지 않아요. 가까이 가면 달아나요.": "Meat fills you up the most. Raw meat can make you sick, so always cook it.\nA bow is quiet and doesn't scare animals. They run if you get close.",
    "활로 토끼 잡기": "Hunt a rabbit with the bow",
    "가방에서 활을 장착하고, 왼쪽 버튼을 길게 눌러 조준한 채 오른쪽 클릭으로 쏘세요.": "Equip the bow from your bag. Hold the left button to aim, then right-click to shoot.",
    "가방에서 활을 장착하고, 토끼를 눌러 쏘세요.": "Equip the bow from your bag, then tap a rabbit to shoot.",
    "토끼에게서 고기 얻기": "Get meat from the rabbit",
    "잡은 토끼에게 다가가 열고 날고기를 꺼내세요.": "Walk up to the rabbit, open it and take the raw meat.",
    "모닥불에서 고기 굽기": "Cook the meat at the campfire",
    "타고 있는 모닥불을 누르고 '굽기'를 고르세요. 불이 꺼졌으면 땔감 2개로 다시 피우세요.": "Click a burning campfire and choose 'Grill'. If it went out, light it again with 2 firewood.",
    "늑대와 곰": "Wolves and Bears",
    "늑대는 무리를 부르고, 곰은 아주 세게 돌진해요. 가까이 가면 위협하다가 10초 뒤에 공격해요.\n멀리서 먼저 발견하고 피하는 것이 가장 안전해요. 소총으로 조준하면 멀리 볼 수 있어요.": "Wolves call their pack, and bears charge hard. If you get close they warn you, then attack after 10 seconds.\nThe safest way is to spot them first and stay away. Aim a rifle to see far.",
    "소총으로 조준해 늑대 발견하기": "Aim the rifle and spot a wolf",
    "소총을 들고 왼쪽 버튼을 길게 눌러 조준한 채 표시된 늑대를 가리키세요. 쏘지 않아도 돼요.": "Hold the rifle, hold the left button to aim, and point at the marked wolf. You don't have to shoot.",
    "소총을 들고 멀리서 표시된 늑대를 눌러 쏘세요.": "Hold the rifle and tap the marked wolf from far away to shoot.",
    "소총으로 조준해 곰 발견하기": "Aim the rifle and spot a bear",
    "이번에는 곰을 찾아 조준하세요. 가까이 가지 마세요!": "Now find a bear and aim at it. Don't get close!",
    "이번에는 곰을 찾아 멀리서 눌러 쏘세요. 가까이 가지 마세요!": "Now find a bear and tap it from far away to shoot. Don't get close!",
    "집 짓기": "Building a House",
    "밤이 지날수록 더 추워져요. 망치를 들고 땔감과 돌로 집을 지을 수 있어요.\n바닥을 깔고 벽과 문, 지붕으로 사방을 막으면 바람이 들어오지 않아요.": "Every night gets colder. Hold a hammer to build a house from firewood and stone.\nLay floors, then close every side with walls, a door and a roof to keep the wind out.",
    "건축 재료 모으기": "Gather building materials",
    "땔감을 모으세요. 도끼로 나무를 베면 한 번에 많이 얻어요.": "Gather firewood. Chopping trees with an axe gives you a lot at once.",
    "바닥 4개 놓기": "Lay 4 floors",
    "망치를 들고 X 키를 눌러 나무 건축에서 바닥을 고르세요. 비행기에서 떨어진 평평한 곳이 좋아요.": "Hold the hammer, press X and choose Floor under Wood. Pick flat ground away from the plane.",
    "망치를 들고 건설 버튼을 눌러 나무 건축에서 바닥을 고르세요. 비행기에서 떨어진 평평한 곳이 좋아요.": "Hold the hammer, tap the Build button and choose Floor under Wood. Pick flat ground away from the plane.",
    "벽, 문, 지붕 만들기": "Build a wall, a door and a roof",
    "바닥 가장자리에 벽과 문 달린 벽을, 위에 지붕을 하나씩 만드세요.": "Add a wall and a door wall on the edges of the floors, and a roof on top.",
    "나무집은 조금 따뜻할 뿐이에요(+5도). 벽을 모두 돌벽으로 업그레이드해야 추위를 제대로 막을 수 있어요(+10도).\n벽 앞에서 돌 건축의 돌 벽을 고르면 업그레이드돼요. 이제 최대한 많은 밤을 버티세요!": "A wooden house is only a little warm (+5°). Upgrade every wall to stone to really keep out the cold (+10°).\nFace a wall and choose Stone Wall under Stone to upgrade it. Now survive as many nights as you can!",
    # 필요한 이유와 용어, 버튼 안내
    "B 키나 이 버튼으로 가방을 여세요": "Open your bag with B or this button",
    "이 버튼을 눌러 가방을 여세요": "Tap here to open your bag",
    "먼저 가방을 닫으세요": "Close your bag first",
    "제작 탭을 누르세요": "Click the Craft tab",
    "제작 창을 여세요": "Open the Craft window",
    "X 키나 이 버튼으로 건축을 시작하세요": "Start building with X or this button",
    "이 버튼을 눌러 건축을 시작하세요": "Tap here to start building",
    "나무 건축을 고르세요": "Choose Wood",
    "뒤로 가서 나무 건축을 고르세요": "Go back and choose Wood",
    "비행기에서 떨어진 눈밭에서 모닥불 피우기": "Light a campfire on the snow away from the plane",
    "눈밭에서 이 버튼을 누르세요": "Tap this button on the snow",
    "스킬 탭을 누르세요": "Tap the Skills tab",
    "스킬 창을 여세요": "Open the Skills window",
    "'장착하기'를 누르세요": "Choose 'Equip'",
    "이 칸의 숫자 키를 눌러 손에 드세요": "Press this slot's number key to hold it",
    "이 칸을 눌러 손에 드세요": "Tap this slot to hold it",
    "눌러서 장착하세요": "Click to equip it",
    "주운 물건은 모두 가방에 들어가요. 먹고, 입고, 치료하는 일은 모두 가방에서 시작해요.": "Everything you pick up goes into your bag. Eating, dressing and healing all start there.",
    "가방: 물건을 20칸까지 담아요. 같은 물건은 한 칸에 겹쳐져요.": "Bag: Holds up to 20 slots. Identical items stack in one slot.",
    "HP가 낮으면 추위나 동물에게 금방 쓰러져요. 구급상자는 HP를 바로 회복하는 유일한 물건이에요.": "With low HP, cold and animals take you down fast. A first aid kit is the only item that restores HP.",
    "HP: 생명력이에요. 0이 되면 기절하고, 60초 안에 동료가 살려 줘야 해요.": "HP: Your health. At 0 you pass out, and a teammate must revive you within 60 seconds.",
    "구급상자: 5초 뒤 HP를 50 회복해요. 보관함에서 드물게 나와요.": "First aid kit: Restores 50 HP after 5 seconds. Rarely found in storage.",
    "'사용하기'를 누르세요": "Choose 'Use'",
    "구급상자를 오른쪽 클릭하세요": "Right-click the first aid kit",
    "구급상자를 누르세요": "Tap the first aid kit",
    "다리가 부러진 채로는 느려서 동물에게서 도망칠 수 없어요. 붕대와 부목은 재료만 있으면 직접 만들 수 있어요.": "With a broken leg you are too slow to escape animals. You can make bandages and splints yourself from materials.",
    "골절: 뼈가 부러진 부상이에요. 치료할 때까지 느리게 걸어요.": "Fracture: A broken bone. You walk slowly until it is treated.",
    "제작: 모은 재료로 도구와 약을 만드는 일이에요.": "Crafting: Making tools and medicine from materials you gather.",
    "부목의 '만들기'를 누르세요": "Click 'Make' for the splint",
    "부상마다 치료하는 물건이 달라요. 골절은 부목, 출혈은 붕대, 상처 감염은 소독약으로 치료해요.": "Each injury needs its own treatment: splints for fractures, bandages for bleeding, antiseptic for infected wounds.",
    "부목: 부러진 뼈를 고정하는 막대예요. 골절을 치료해요.": "Splint: A support that holds a broken bone in place. Treats fractures.",
    "부목을 오른쪽 클릭하세요": "Right-click the splint",
    "부목을 누르세요": "Tap the splint",
    "지금 옷으로는 밤을 버틸 수 없어요. 여행가방에 점퍼와 모자, 장갑이 들어 있어요.": "You can't last the night in these clothes. Your suitcase has a jacket, a hat and gloves.",
    "체온: 추우면 줄고 따뜻하면 올라요. 30 아래면 HP가 계속 줄어요.": "Warmth: Drops in the cold and rises when warm. Below 30 you keep losing HP.",
    "체감온도: 0도보다 낮으면 체온이 줄고, 높으면 올라요.": "Feels-like temperature: Below 0° your warmth drops, above 0° it rises.",
    "옷을 여러 벌 입을수록 체온이 천천히 줄어요. 밤에는 낮보다 훨씬 추워져요.": "The more clothes you wear, the slower you lose warmth. Nights are much colder than days.",
    "방한: 1마다 1도의 추위를 막아요.": "Warmth rating: Each point blocks 1° of cold.",
    "방풍: 바람의 추위와 느려짐을 막아요. 100이면 모두 막아요.": "Windproofing: Blocks wind chill and wind slowdown. 100 blocks all of it.",
    "점퍼를 오른쪽 클릭하세요": "Right-click the jacket",
    "점퍼를 누르세요": "Tap the jacket",
    "창을 닫고 가방을 다시 여세요": "Close this and open your bag again",
    "'모두 획득'으로 옷을 꺼내세요": "Take the clothes with 'Take All'",
    "옷만으로는 밤을 넘기기 어려워요. 불이 있어야 줄어든 체온을 다시 올릴 수 있어요.": "Clothes alone won't get you through the night. You need a fire to win back lost warmth.",
    "땔감: 불을 피우고 집을 지을 때 쓰는 나무예요. 가장 많이 필요해요.": "Firewood: Used for fires and for building. You will need it more than anything else.",
    "부서진 비행기는 추위를 막아 주지 못해요. 따뜻한 곳은 직접 만들어야 해요.": "The broken plane doesn't keep out the cold. You have to make your own warm place.",
    "모닥불: 땔감 2개로 피우는 작은 불이에요. 시간이 지나면 꺼져요.": "Campfire: A small fire made with 2 firewood. It burns out over time.",
    "불은 땔감이 다 타면 꺼져요. 어두워지기 전에 넉넉히 넣어 두세요.": "A fire goes out when its firewood is used up. Add plenty before dark.",
    "성냥: 바람에 꺼진 불을 다시 붙여요. 1갑으로 8번 쓸 수 있어요.": "Matches: Relight a fire blown out by the wind. One box works 8 times.",
    "'땔감 추가'를 누르세요": "Choose 'Add firewood'",
    "가지고 온 음식은 곧 떨어져요. 섬에서 먹을 것을 직접 구할 줄 알아야 해요.": "The food you brought won't last. You need to know how to find food on the island.",
    "포만감: 배부른 정도예요. 10 아래면 HP가 계속 줄어요.": "Fullness: How full you are. Below 10 you keep losing HP.",
    "같은 재료도 요리하면 배가 더 불러요. 재료를 아끼면 더 오래 버틸 수 있어요.": "The same ingredients fill you more when cooked. Saving food helps you survive longer.",
    "요리: 불 옆에서 재료를 섞어 만들어요. 실패하지 않아요.": "Cooking: Combine ingredients next to a fire. It never fails.",
    "후라이팬: 버섯볶음에 필요한 도구예요. 써도 없어지지 않아요.": "Frying pan: The tool for mushroom stir-fry. It isn't used up.",
    "버섯볶음의 '만들기'를 누르세요": "Click 'Make' for the mushroom stir-fry",
    "요리 탭을 누르세요": "Click the Cook tab",
    "'요리하기'를 누르세요": "Choose 'Cook'",
    "배고프면 기력이 두 배로 빨리 줄어요. 배고픔 표시가 나오기 전에 먹는 것이 좋아요.": "When you are hungry, stamina drains twice as fast. Eat before the hunger icon appears.",
    "배고픔: 포만감이 20 아래인 상태예요. 화면 왼쪽 아래에 표시돼요.": "Hunger: When fullness is below 20. Shown at the bottom left.",
    "'먹기'를 누르세요": "Choose 'Eat'",
    "버섯볶음을 오른쪽 클릭하세요": "Right-click the mushroom stir-fry",
    "버섯볶음을 누르세요": "Tap the mushroom stir-fry",
    "떨어진 땔감만으로는 모자라요. 나무를 베면 땔감과 나뭇가지를 한 번에 많이 얻어요.": "Loose firewood isn't enough. Chopping a tree gives you lots of firewood and branches at once.",
    "기력: 걷고 일할 때 쓰는 힘이에요. 20 아래면 느려져요.": "Stamina: The energy for walking and working. Below 20 you slow down.",
    "내구도: 도구의 수명이에요. 쓸 때마다 줄고 0이 되면 부서져요.": "Durability: A tool's lifespan. It drops with each use, and at 0 the tool breaks.",
    "나무 앞에서 쓰러질 때까지 클릭하세요": "Keep clicking in front of a tree until it falls",
    "나무 앞에서 쓰러질 때까지 화면을 누르세요": "Keep tapping in front of a tree until it falls",
    "지친 채로는 동물에게서 도망칠 수 없어요. 일한 다음에는 꼭 쉬세요.": "You can't escape animals when exhausted. Always rest after working.",
    "쉬기: 움직이면 바로 일어나요. 불 앞에서는 체온도 함께 올라요.": "Resting: Moving makes you stand up. By a fire your warmth rises too.",
    "'앉아서 쉬기'를 누르세요": "Choose 'Sit and rest'",
    "활이 있으면 멀리서 안전하게 사냥할 수 있어요. 활이 없을 때는 돌을 던져 작은 동물을 잡아요.": "A bow lets you hunt safely from afar. Without one, throw stones at small animals.",
    "깃털: 꿩에게서 나오는 화살 재료예요.": "Feather: An arrow material you get from pheasants.",
    "나뭇가지: 나무 밑에 떨어져 있어요. 나무를 베어도 나와요.": "Branch: Found under trees. Chopping trees gives them too.",
    "'모두 획득'으로 깃털을 꺼내세요": "Take the feathers with 'Take All'",
    "'던지기'를 누르세요": "Choose 'Throw'",
    "돌을 누르세요": "Tap the stone",
    "살아 있는 꿩을 가리키고 돌 던지기": "Point at a live pheasant and throw a stone",
    "도구는 쓰다 보면 부서져요. 만드는 방법을 알아 두면 언제든 다시 만들 수 있어요.": "Tools break with use. Once you know how to craft, you can always make more.",
    "성공률: 제작에 성공할 확률이에요. 제작기술 레벨이 오르면 높아져요.": "Success rate: The chance that crafting works. It rises with your Crafting level.",
    "활의 '만들기'를 누르세요": "Click 'Make' for the bow",
    "화살의 '만들기'를 누르세요": "Click 'Make' for the arrows",
    "버섯과 통조림은 금방 떨어져요. 사냥을 할 수 있으면 먹을 것이 끊기지 않아요.": "Mushrooms and cans run out fast. If you can hunt, you won't run out of food.",
    "장착: 장비를 1, 2, 3번 칸에 넣는 일이에요. 숫자 키로 손에 들어요.": "Equip: Put gear into slot 1, 2 or 3. Hold it with the number keys.",
    "화살: 활을 쏠 때마다 하나씩 써요.": "Arrow: Each bow shot uses one.",
    "왼쪽 버튼을 누른 채 조준하고, 오른쪽 클릭으로 쏘세요": "Hold the left button to aim, then right-click to shoot",
    "토끼를 눌러 쏘세요": "Tap the rabbit to shoot",
    "잡은 동물은 시간이 지나면 사라져요. 고기와 가죽을 바로 챙기세요.": "Animals you catch disappear after a while. Take the meat and hide right away.",
    "날고기: 익히지 않은 고기예요. 그냥 먹으면 감염될 수 있어요.": "Raw meat: Uncooked meat. Eating it can infect you.",
    "'모두 획득'으로 고기를 꺼내세요": "Take the meat with 'Take All'",
    "구운 고기는 감염될 걱정이 없고 배도 더 불러요.": "Cooked meat is safe from infection and more filling.",
    "감염: 포만감이 빨리 줄어드는 병이에요. 항생제나 항생버섯으로 치료해요.": "Infection: An illness that makes you hungry faster. Treat it with antibiotics or antibiotic mushrooms.",
    "'굽기'를 누르세요": "Choose 'Grill'",
    "늑대는 한 마리를 만나도 무리가 몰려와요. 먼저 발견하면 피해서 돌아갈 수 있어요.": "Meet one wolf and the pack comes. Spot them first and you can go around.",
    "위협: 공격하기 전에 으르렁거리는 행동이에요. 이때 물러나면 안전해요.": "Warning: Growling before an attack. Back away now and you are safe.",
    "출혈: 물리면 생기는 부상이에요. HP가 계속 줄고 붕대로 치료해요.": "Bleeding: An injury from bites. You keep losing HP until you use a bandage.",
    "왼쪽 버튼을 누른 채 표시된 동물을 조준하세요": "Hold the left button and aim at the marked animal",
    "표시된 동물을 눌러 쏘세요": "Tap the marked animal to shoot",
    "곰은 섬에서 가장 위험한 동물이에요. 동굴 근처에 살아서 동굴에 갈 때 조심해야 해요.": "Bears are the most dangerous animals here. They live near caves, so be careful around them.",
    "총소리: 넓은 곳의 동물이 모두 놀라 잠깐 달아나요. 위험할 때도 쓸 수 있어요.": "Gunshot: Scares off all animals in a wide area for a moment. Useful in danger too.",
    "하루가 지날 때마다 5도씩 추워져요. 옷과 모닥불만으로는 곧 버틸 수 없어요.": "It gets 5° colder every day. Clothes and campfires soon won't be enough.",
    "버틴 밤: 이 게임의 기록이에요. 최대한 많은 밤을 버티는 것이 목표예요.": "Nights survived: Your record. The goal is to survive as many nights as you can.",
    "벽과 지붕은 바닥이 있어야 세울 수 있어요. 바닥의 크기가 집의 크기가 돼요.": "Walls and roofs need a floor. The size of the floor is the size of the house.",
    "미리보기: 초록색이면 지을 수 있고, 빨간색이면 지을 수 없어요.": "Preview: Green means you can build there, red means you can't.",
    "초록색 자리를 클릭해서 바닥을 놓으세요": "Click a green spot to lay a floor",
    "초록색 자리에서 '하기' 버튼을 누르세요": "Tap the build button on a green spot",
    "바닥을 고르세요": "Choose Floor",
    "사방과 지붕이 모두 막혀야 방이 돼요. 한 곳이라도 뚫려 있으면 바람이 들어와요.": "A room needs every side and the roof closed. A single gap lets the wind in.",
    "방: 사방이 막힌 공간이에요. 나무집은 +5도, 모두 돌벽이면 +10도예요.": "Room: A closed space. A wooden house gives +5°, all stone walls give +10°.",
    "바닥 가장자리를 클릭해서 벽을 세우세요": "Click the edge of a floor to build a wall",
    "바닥 가장자리에서 '하기' 버튼을 누르세요": "Tap the build button at the edge of a floor",
    "벽을 고르세요": "Choose Wall",
    "바닥 가장자리를 클릭해서 문을 세우세요": "Click the edge of a floor to build a door",
    "문 달린 벽을 고르세요": "Choose Door Wall",
    "벽이 있는 바닥을 클릭해서 지붕을 올리세요": "Click a floor with walls to add a roof",
    "벽이 있는 바닥에서 '하기' 버튼을 누르세요": "Tap the build button on a floor with walls",
    "지붕을 고르세요": "Choose Roof",
    "목록을 움직여서 찾으세요": "Scroll the list to find it",
    "💡 왜 필요할까요?": "💡 Why do this?",
    "📖 용어": "📖 Terms",
    "👉 방법": "👉 How to", "👉 할 일": "👉 To Do",
    "✅ 튜토리얼 보기": "✅ Show tutorial",
    "⬜ 튜토리얼 보기": "⬜ Show tutorial",
    "끄면 눌러야 할 버튼을 알려 주는 표시가 나오지 않아요.": "When off, the markers that point to buttons won't appear.",
}

read = lambda path: (ROOT / "src" / path).read_text(encoding="utf-8")
table, missing = {}, []


def add(source, english):
    if table.setdefault(source, english) != english:
        sys.exit(f"같은 글자에 번역이 두 가지입니다: {source!r} → {table[source]!r}, {english!r}")


def translate(name):
    if name not in NAMES:
        missing.append(name)
    return NAMES.get(name, "")


for group in (SIGNS, MENUS, ACTIONS, OBJECTS, FIRES, TUTORIAL):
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
for name in re.findall(r'^\t\t(?:Cabinet|Drawers|Suitcase|MySuitcase|Chest|Sled|SharedChest|FishedChest|FancyChest) = \{.*?Name = "([^"]+)"', config, re.M):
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

# 임무의 문구가 모두 들어 있는지
for text in re.findall(r'\b(?:Title|Summary|Todo|Intro|Text|Hint|Touch|Outro|Why) = "((?:[^"\\]|\\.)*)"', read("replicated/TutorialSteps.luau")):
    if text.replace("\\n", "\n") not in TUTORIAL:
        missing.append(text)
for terms in re.findall(r'\bTerms = \{ (.*) \}', read("replicated/TutorialSteps.luau")):
    for text in re.findall(r'"([^"]*)"', terms):
        if text not in TUTORIAL:
            missing.append(text)

# 패널에 나오는 임무 제목 ("미션1 - 추락", TutorialUI 의 getTitle)
for number, title in enumerate(re.findall(r'\bTitle = "([^"]+)"', read("replicated/TutorialSteps.luau")), 1):
    add(f"미션{number} - {title}", f"Mission {number} - {TUTORIAL.get(title, '')}")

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
