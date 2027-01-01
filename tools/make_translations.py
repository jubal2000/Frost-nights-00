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
    "정지": "STOP", "양보": "YIELD", "진입 금지": "NO ENTRY", "미끄럼 주의": "SLIPPERY", "야생동물 주의": "WILDLIFE", "마을 →": "VILLAGE →", "해변 →": "BEACH →", "버스 정류장": "BUS STOP",
    "사무실": "OFFICE", "소장실": "MANAGER", "당직실": "DUTY ROOM",
}

# 아이템, 장비, 가구, 건축 부품, 장착 칸, 동물, 스킬, 디버프의 이름
NAMES = {
    # 재료와 식량
    "나무토막": "Wood", "석탄": "Coal", "나뭇가지": "Branch", "돌": "Stone", "화강암": "Granite", "수정 조각": "Crystal Shard", "벽 조명": "Wall Lamp", "탄산음료": "Soda", "과자": "Chips", "크래커": "Crackers",
    "에너지바": "Energy Bar", "치즈": "Cheese", "통조림": "Canned Food",
    "참치캔": "Canned Tuna", "콩 통조림": "Canned Beans", "과일 통조림": "Canned Fruit", "햄 통조림": "Canned Ham", "진공포장 육포": "Sealed Jerky", "건빵": "Hardtack",
    "딸기잼 병": "Strawberry Jam", "땅콩버터 병": "Peanut Butter", "레토르트 스튜": "Pouch Stew", "전투식량": "Field Ration",
    "데운 콩 통조림": "Warm Beans", "데운 햄 통조림": "Warm Ham", "데운 레토르트 스튜": "Warm Pouch Stew",
    "날고기": "Raw Meat", "구운 고기": "Cooked Meat",
    "옥수수": "Corn", "감자": "Potato", "당근": "Carrot", "구운 옥수수": "Roasted Corn", "구운 감자": "Baked Potato",
    "베리 당근 샐러드": "Berry Carrot Salad", "옥수수죽": "Corn Porridge", "채소 수프": "Vegetable Soup", "고기 스튜": "Meat Stew",
    "빙어": "Smelt", "청어": "Herring", "송어": "Trout", "대구": "Cod", "생선구이": "Grilled Fish", "큰 생선구이": "Large Grilled Fish",
    "송어 수프": "Trout Soup", "대구탕": "Cod Stew", "미끼": "Bait",
    "붕어": "Crucian Carp", "잉어": "Carp", "민물장어": "Freshwater Eel", "문어": "Octopus", "조갯살": "Clam Meat", "조개구이": "Grilled Clam", "바닷가재": "Lobster", "해초": "Seaweed",
    "장어구이": "Grilled Eel", "문어구이": "Grilled Octopus", "바닷가재구이": "Grilled Lobster",
    "잉어 조림": "Braised Carp", "장어탕": "Eel Stew", "해초국": "Seaweed Soup", "문어 해초무침": "Octopus Seaweed Salad", "바닷가재 스튜": "Lobster Stew",
    "민물새우": "Freshwater Shrimp", "방어": "Yellowtail", "다랑어": "Tuna", "청새치": "Marlin", "다랑어 스테이크": "Tuna Steak", "청새치 스테이크": "Marlin Steak",
    "화려한 미끼": "Fancy Bait", "고기 미끼": "Meat Bait",
    # 고급요리와 조리법, 약초, 허리에 차는 것
    "사냥꾼 전골": "Hunter's Hot Pot", "버섯 크림수프": "Cream of Mushroom Soup", "치즈 감자볶음": "Cheesy Fried Potatoes", "베리 소스 스테이크": "Berry Sauce Steak", "산삼 고기탕": "Wild Ginseng Meat Soup", "옥수수 차우더": "Corn Chowder", "해물탕": "Seafood Hot Pot", "새우 볶음": "Shrimp Stir-Fry", "다랑어 조림": "Braised Tuna", "방어 버섯볶음": "Yellowtail & Mushroom Stir-Fry", "장어 양념볶음": "Spicy Stir-Fried Eel", "청새치 만찬": "Marlin Feast",
    "조리법: 사냥꾼 전골": "Recipe: Hunter's Hot Pot", "조리법: 버섯 크림수프": "Recipe: Cream of Mushroom Soup", "조리법: 치즈 감자볶음": "Recipe: Cheesy Fried Potatoes", "조리법: 베리 소스 스테이크": "Recipe: Berry Sauce Steak", "조리법: 산삼 고기탕": "Recipe: Wild Ginseng Meat Soup", "조리법: 옥수수 차우더": "Recipe: Corn Chowder", "조리법: 해물탕": "Recipe: Seafood Hot Pot", "조리법: 새우 볶음": "Recipe: Shrimp Stir-Fry", "조리법: 다랑어 조림": "Recipe: Braised Tuna", "조리법: 방어 버섯볶음": "Recipe: Yellowtail & Mushroom Stir-Fry", "조리법: 장어 양념볶음": "Recipe: Spicy Stir-Fried Eel", "조리법: 청새치 만찬": "Recipe: Marlin Feast",
    "냄비": "Cooking Pot", "지혈초": "Yarrow", "질긴 덩굴": "Tough Vine", "송진": "Resin", "산삼": "Wild Ginseng", "쑥": "Mugwort", "어성초": "Fishwort", "접골초": "Comfrey", "괴혈초": "Scurvy Grass", "비타민캡슐": "Vitamin Capsule", "작은 가방": "Small Pouch", "권총 홀스터": "Pistol Holster", "권총집": "Holster", "약초 붕대": "Herbal Bandage", "덩굴 부목": "Vine Splint",
    "식용버섯": "Edible Mushroom", "버섯볶음": "Mushroom Stir-Fry", "후라이팬": "Frying Pan", "바느질도구": "Sewing Kit",
    "베리": "Berries", "가죽": "Hide", "예티 가죽": "Yeti Hide", "백곰 가죽": "Polar Bear Hide", "무지개 늑대 가죽": "Rainbow Wolf Hide", "루돌프 가죽": "Red-Nosed Reindeer Hide", "깃털": "Feather", "힘줄": "Sinew", "건조한 힘줄끈": "Dried Sinew Cord", "말린 가죽": "Dried Hide", "말린 고기": "Dried Meat", "말린 생선": "Dried Fish", "가죽 가방": "Leather Backpack", "식중독": "Food Poisoning",
    "수제 가죽 장갑": "Handmade Leather Gloves", "수제 가죽 모자": "Handmade Leather Hat", "수제 가죽 신발": "Handmade Leather Boots", "수제 가죽 바지": "Handmade Leather Pants", "수제 가죽 외투": "Handmade Leather Coat", "건조대": "Drying Rack", "성냥": "Matches", "천": "Cloth", "붕대": "Bandage", "부목": "Splint",
    "소독약": "Disinfectant", "구급상자": "First Aid Kit", "피로회복제": "Energy Tonic", "소독이끼": "Healing Moss", "항생제": "Antibiotics", "항생버섯": "Healing Mushroom",
    "고철": "Scrap Metal", "화살": "Arrow", "부러진 화살": "Broken Arrow", "탄약": "Ammo",
    # 2~5등급 장비
    "사냥 소총": "Hunting Rifle", "정밀 소총": "Precision Rifle", "상급 소총": "Fine Rifle", "극지 소총": "Polar Rifle",
    "군용 권총": "Military Pistol", "강화 권총": "Reinforced Pistol", "상급 권총": "Fine Pistol", "극지 권총": "Polar Pistol",
    "사냥 활": "Hunting Bow", "강화 활": "Reinforced Bow", "상급 활": "Fine Bow", "극지 활": "Polar Bow",
    "벌목 도끼": "Logging Axe", "강철 도끼": "Steel Axe", "상급 도끼": "Fine Axe", "극지 도끼": "Polar Axe",
    "사냥 나이프": "Hunting Knife", "강철 나이프": "Steel Knife", "상급 나이프": "Fine Knife", "극지 나이프": "Polar Knife",
    "작업 망치": "Work Hammer", "강철 망치": "Steel Hammer", "상급 망치": "Fine Hammer", "극지 망치": "Polar Hammer",
    "작업 곡괭이": "Work Pickaxe", "강철 곡괭이": "Steel Pickaxe", "상급 곡괭이": "Fine Pickaxe", "극지 곡괭이": "Polar Pickaxe",
    "기름 횃불": "Oil Torch", "송진 횃불": "Resin Torch", "상급 횃불": "Fine Torch", "극지 횃불": "Polar Torch",
    "대나무 낚싯대": "Bamboo Fishing Rod", "강화 낚싯대": "Reinforced Fishing Rod", "상급 낚싯대": "Fine Fishing Rod", "극지 낚싯대": "Polar Fishing Rod",
    # 가구와 보관함
    "창문": "Window", "테이블": "Table", "의자": "Chair", "침대": "Bed", "솜 침대": "Padded Bed", "양털 침대": "Wool Bed", "모피 침대": "Fur Bed", "극지 침대": "Polar Bed", "캐비닛": "Cabinet", "서랍장": "Drawers", "상자": "Chest",
    "야외 보관함": "Outdoor Storage", "공구 창고": "Tool Shed", "장작더미": "Woodpile", "우체통": "Mailbox", "쓰레기통": "Trash Can", "드럼통": "Barrel", "개집": "Doghouse",
    "여행가방": "Suitcase", "내 여행가방": "My Suitcase", "썰매": "Sled", "공용상자": "Shared Chest", "건져 올린 상자": "Salvaged Chest", "화려한 상자": "Fancy Chest", "전설의 상자": "Legendary Chest",
    # 장비
    "소총": "Rifle", "권총": "Pistol", "활": "Bow", "도끼": "Axe", "곡괭이": "Pickaxe", "서바이벌 나이프": "Survival Knife",
    "망치": "Hammer", "횃불": "Torch", "낚싯대": "Fishing Rod",
    # 건축 부품
    "바닥": "Floor", "벽": "Wall", "문 달린 벽": "Door Wall", "창문 달린 벽": "Window Wall", "지붕": "Roof", "2층 계단": "Stairs",
    "2층 바닥": "Upper Floor", "벽난로": "Fireplace", "굴뚝": "Chimney", "돌 벽": "Stone Wall", "돌벽 문": "Stone Door Wall",
    "돌벽 창문": "Stone Window Wall", "화강암 벽": "Granite Wall", "화강암 문": "Granite Door Wall", "화강암 창문": "Granite Window Wall",
    # 장착 칸
    "모자": "Hat", "얼굴": "Face", "목": "Neck", "외투": "Coat", "점퍼": "Jacket", "셔츠": "Shirt", "장갑": "Gloves",
    "겉 바지": "Overpants", "바지": "Pants", "장비 1": "Gear 1", "장비 2": "Gear 2", "장비 3": "Gear 3", "등": "Back",
    "허리 1": "Waist 1", "허리 2": "Waist 2", "양말 1": "Socks 1", "양말 2": "Socks 2", "신발": "Shoes",
    # 동물
    "꿩": "Pheasant", "토끼": "Rabbit", "사슴": "Deer", "순록": "Reindeer", "늑대": "Wolf", "곰": "Bear", "거대 예티": "Giant Yeti", "거대 백곰": "Giant Polar Bear", "무지개 늑대": "Rainbow Wolf", "루돌프": "Red-Nosed Reindeer",
    "속도": "Speed", "공격력": "Attack", "방어력": "Defense", "선공": "Aggressive", "비선공": "Passive",
    # 단축 버튼이 있는 스킬
    "불피우기": "Fire Making", "건축기술": "Building", "던지기": "Throwing", "동물추적": "Tracking", "제작기술": "Crafting", "재봉기술": "Sewing",
    # 디버프
    "심각한 상처": "Severe Wound", "상처 감염": "Wound Infection", "감염": "Infection", "괴혈병": "Scurvy", "괴혈병 위험": "Scurvy Risk", "출혈": "Bleeding", "골절": "Fracture",
}

# 특수 가죽 옷의 종류 (앞에 가죽의 이름이 붙음)
LEGEND_PARTS = {"Hat": "Hat", "Face": "Mask", "Neck": "Scarf", "Coat": "Coat", "Jumper": "Jacket", "Shirt": "Shirt", "Gloves": "Gloves", "OuterPants": "Overpants", "Pants": "Pants", "Socks": "Socks", "Shoes": "Boots"}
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
    "뜯기": "Gather", "따기": "Pick", "베리 찾기": "Search for Berries", "수확하기": "Harvest", "캐기": "Dig Up", "잡기": "Catch",
}
OBJECTS = {
    "문": "Door", "꺼진 벽난로": "Unlit Fireplace", "꺼진 난로": "Unlit Stove", "꺼진 모닥불": "Burnt-out Campfire",
    "그네": "Swing", "야외 테이블": "Picnic Table", "야외 의자": "Outdoor Chair", "벤치": "Bench",
    "버섯": "Mushroom", "베리 덤불": "Berry Bush", "조개": "Clam",
}
FIRES = {"작은 모닥불": "Small Campfire", "난로": "Stove", "벽난로": "Fireplace", "불": "Fire"}

# 메뉴와 창의 글자. 화면에 나오는 그대로
MENUS = {
    "🦴 부상을 입어서 움직임이 느려졌습니다.": "🦴 You are injured and move more slowly.",
    "✅ 부상이 치료되어 정상적으로 걸을 수 있습니다.": "✅ Your injury has healed and you can walk normally.",
    # 설정 창 (SettingsUI)
    "⚙️ 설정": "⚙️ Settings", "저사양 모드": "Low-Spec Mode", "나무·풀·눈을 적게 그려요. 화면이 끊길 때 켜세요.": "Draws fewer trees, plants and snow. Turn on if the game stutters.", "오브젝트 수 (나무·밭)": "Object Count (trees, plants)", "켜짐": "On", "꺼짐": "Off",
    # 사물의 오른쪽 클릭 메뉴 (TargetMenu)
    "가까이 가면 할 수 있어요": "Move closer to do this",
    # 오른쪽 아래 버튼과 창 제목
    "장비": "Gear", "스킬": "Skills", "재봉": "Sew",
    "건설": "Build", "제작": "Craft", "가방": "Bag",
    "장비": "Gear", "비어 있음": "Empty", "바꾸기 (테스트용)": "Swap (test)", "⭐ 스킬": "⭐ Skills", "🛠️ 제작": "🛠️ Craft", "🧵 재봉": "🧵 Sewing", "🍲 요리": "🍲 Cooking",
    # 스킬·제작
    "🛏️ 마지막으로 잔 곳에서 깨어나는 중": "🛏️ Waking up where you last slept", "만들기": "Make", "수선": "Repair", "🔒 제작기술 레벨이 더 필요해요": "🔒 Needs a higher Crafting level", "🔒 재봉기술 레벨이 더 필요해요": "🔒 Needs a higher Sewing level",
    # 건축
    "나무 건축": "Wood", "돌 건축": "Stone", "화강암 건축": "Granite", "뒤로": "Back", "철거": "Remove", "돌리기": "Rotate",
    "돌리기 (R)": "Rotate (R)", "끝내기": "Done", "끝내기 (X)": "Done (X)", "🔨 하기": "🔨 Do It", "✖ 취소": "✖ Cancel",
    "망치를 손에 들어야 철거할 수 있어요": "Hold a hammer to remove parts", "철거할 부품을 가리키세요": "Point at a part to remove",
    "어떤 재료로 지을지 고르세요": "Choose a building material",
    "부수는 중 · 취소 버튼을 누르면 멈춰요": "Removing · Tap Cancel to stop", "부수는 중 · 오른쪽 클릭: 취소": "Removing · Right-click: cancel",
    "짓는 중 · 취소 버튼을 누르면 멈춰요": "Building · Tap Cancel to stop", "짓는 중 · 오른쪽 클릭: 취소": "Building · Right-click: cancel",
    # 가방
    "모두 획득": "Take All", "모두 획득 (E)": "Take All (E)", "정돈": "Sort", "최대": "Max", "그만": "Stop", "나누기": "Split", "몇 개를 떼어 낼까요?": "How many to split off?", "누르면 가방으로 꺼내기": "Click to take", "누르면 메뉴": "Click for menu",
    "누르면 넣기 (나무토막, 돌, 화강암만) · 오른쪽 클릭: 메뉴": "Click to store (wood, stone & granite only) · Right-click: menu",
    "누르면 건조대에 걸기 (힘줄·고기·생선·가죽) · 오른쪽 클릭: 메뉴": "Click to hang (sinew, meat, fish, hide) · Right-click: menu", "못쓰게됨": "Spoiled", "🤢 못쓰게됨 · 버리기만 가능": "🤢 Spoiled · Can only be discarded", "🎲 성능은 2~3등급 사이에서 무작위": "🎲 Random quality between tier 2 and 3", "⚡ 기력 5초당 -1": "⚡ Stamina -1 every 5s", "건조대에 걸어 말려야 쓸 수 있음": "Must be dried on a drying rack",
    "누르면 썰매에 싣기 · 오른쪽 클릭: 메뉴": "Click to load the sled · Right-click: menu",
    "누르면 가구에 넣기 · 오른쪽 클릭: 메뉴": "Click to store · Right-click: menu",
    "누르면 장착 · 오른쪽 클릭: 메뉴": "Click to equip · Right-click: menu",
    "누르면 꺼내기 · 창문과 가구는 손에 듦": "Click to take · Windows & furniture go in your hands",
    "⚠️ 곧 사라지는 상자예요!\n안에 남은 물건도 함께 없어져요.": "⚠️ This chest will vanish soon!\nAnything left inside is lost.",
    # 배고픔 디버프
    # 건축 미리보기가 빨간색일 때의 까닭과 해결 방법 (BuildUI 의 HINTS)
    "비행기와 너무 가까워요": "Too close to the plane",
    "비행기에서 더 떨어진 곳을 고르세요": "Pick a spot farther from the plane",
    "땅 위에만 지을 수 있어요": "You can only build on land",
    "물과 떨어진 땅을 고르세요": "Pick land away from water",
    "양옆 바닥의 높이가 서로 달라요": "Neighboring floors are at different heights",
    "한쪽 바닥에만 닿는 칸을 고르세요": "Pick a tile touching only one floor",
    "땅이 옆 바닥보다 높아요": "Ground is higher than the next floor",
    "땅이 더 낮은 쪽으로 바닥을 이으세요": "Extend toward lower ground",
    "땅이 옆 바닥보다 너무 낮아요": "Ground is too far below the next floor",
    "땅이 덜 낮은 쪽으로 바닥을 이으세요": "Extend toward higher ground",
    "땅이 너무 기울었어요": "The ground is too steep",
    "더 평평한 곳을 고르거나, 이미 지은 바닥 옆에 이으세요": "Pick flatter ground or extend an existing floor",
    "나무나 물건이 자리를 막고 있어요": "A tree or object is in the way",
    "나무는 도끼로 베고, 가구는 옮기거나 다른 칸을 고르세요": "Chop the tree, move furniture, or pick another tile",
    "먼저 바닥이 있어야 벽을 세울 수 있어요": "Walls need a floor first",
    "바닥을 먼저 짓고 그 가장자리를 가리키세요": "Build a floor, then aim at its edge",
    "아래에 바닥이 있어야 해요": "Needs a floor underneath",
    "바닥을 먼저 짓고 그 위를 가리키세요": "Build a floor, then aim on top of it",
    "받쳐 줄 벽이 있어야 해요": "Needs a wall for support",
    "이 칸이나 이어진 천장에 벽을 먼저 세우세요": "Build a wall here or under a connected ceiling",
    "문과 창문이 없는 벽에 붙여야 해요": "Must go against a wall with no door or window",
    "막힌 벽이 있는 쪽을 가리키세요": "Aim toward a solid wall",
    "벽난로나 아래층 굴뚝 위에 이어야 해요": "Must connect to a fireplace or chimney below",
    "벽난로가 있는 칸을 가리키세요": "Aim at the tile with the fireplace",
    "이미 지은 자리예요": "Already built here",
    "다른 자리를 가리키세요": "Aim at another spot",
    "계단이나 벽난로와 자리가 겹쳐요": "Overlaps stairs or a fireplace",
    "다른 벽 쪽이나 다른 칸을 가리키세요": "Aim at another wall or tile",
    "굴뚝과 자리가 겹쳐요": "Overlaps a chimney",
    "다른 벽 쪽을 가리키세요": "Aim at another wall",
    "공용상자와 자리가 겹쳐요": "Overlaps a shared chest",
    "아래층에서 올라온 굴뚝에 붙여야 해요": "Must join the chimney from below",
    "굴뚝이 있는 벽 쪽을 가리키세요": "Aim at the wall with the chimney",
    "계단 위는 비워 두어야 해요": "Leave the space above stairs open",
    "계단이 없는 칸을 가리키세요": "Aim at a tile without stairs",
    "계단 위에 천장이 없어야 해요": "Stairs can't have a ceiling above",
    "천장을 철거하거나 다른 칸을 가리키세요": "Remove the ceiling or aim at another tile",
    "망치를 손에 들어야 해요": "You need to hold a hammer",
    "망치를 장비 칸에 장착하고 손에 드세요": "Put a hammer in a gear slot and hold it",
    "공용상자에 창문이 없어요": "No window in a shared chest",
    "부서진 집에서 창문을 떼어 가까운 공용상자에 넣으세요": "Take a window from a ruined house and put it in a nearby shared chest",
    "재료가 모자라요": "Not enough materials",
    "동굴 안에는 지을 수 없어요": "You can't build inside a cave",
    "동굴 밖으로 나가서 지으세요": "Go outside the cave to build",
    "이 섬에는 더 지을 수 없어요": "This island can't hold any more parts",
    "필요 없는 부품을 철거하면 다시 지을 수 있어요": "Tear down parts you don't need to build again",
    "지은 벽에만 달 수 있어요": "It can only go on a wall you built", "직접 지은 집의 벽을 가리키세요": "Point at a wall of a house you built",
    "벽 조명과 자리가 겹쳐요": "It overlaps a wall lamp", "벽 조명을 철거하거나 다른 벽 쪽을 가리키세요": "Remove the wall lamp or point at another wall",
    "벽 조명이 없어요": "You have no wall lamp", "제작 창에서 수정 조각으로 만드세요": "Craft one from a crystal shard",
    "받치고 있는 벽 조명부터 철거하세요": "Remove the wall lamp on it first",
    "공용상자를 비워야 철거할 수 있어요": "Empty the shared chest first",
    "공용상자를 열어서 든 것을 모두 꺼내세요": "Open the shared chest and take everything out",
    "다른 부품을 받치고 있어요": "It's holding up another part",
    "받치고 있는 벽부터 철거하세요": "Tear down the wall it supports first",
    "받치고 있는 문 달린 벽부터 철거하세요": "Tear down the wall with door it supports first",
    "받치고 있는 창문 달린 벽부터 철거하세요": "Tear down the wall with window it supports first",
    "받치고 있는 지붕부터 철거하세요": "Tear down the roof it supports first",
    "받치고 있는 2층 계단부터 철거하세요": "Tear down the stairs it supports first",
    "받치고 있는 2층 바닥부터 철거하세요": "Tear down the upper floor it supports first",
    "받치고 있는 공용상자부터 철거하세요": "Tear down the shared chest it supports first",
    "받치고 있는 벽난로부터 철거하세요": "Tear down the fireplace it supports first",
    "받치고 있는 굴뚝부터 철거하세요": "Tear down the chimney it supports first",
    "받치고 있는 돌 벽부터 철거하세요": "Tear down the stone wall it supports first",
    "받치고 있는 돌벽 문부터 철거하세요": "Tear down the stone wall with door it supports first",
    "받치고 있는 돌벽 창문부터 철거하세요": "Tear down the stone wall with window it supports first",
    "받치고 있는 화강암 벽부터 철거하세요": "Tear down the granite wall it supports first",
    "받치고 있는 화강암 문부터 철거하세요": "Tear down the granite wall with door it supports first",
    "받치고 있는 화강암 창문부터 철거하세요": "Tear down the granite wall with window it supports first",
    "배고픔": "Starving", "⚡ 기력 소모 2배": "⚡ 2x stamina use", "⚡ 기력 회복 절반": "⚡ Half recovery", "❤️ HP 5초당 -1": "❤️ HP -1 per 5 sec", "❤️ HP 10초당 -1": "❤️ HP -1 per 10 sec", "⚡ 기력 10초당 -1": "⚡ Stamina -1/10 sec", "🍊 비타민 50 이상: 치료": "🍊 Cured at 50 vitamin", "🍖 고기만 먹으면 악화": "🍖 Meat makes it worse", "🐟 말린 생선·해초로 예방": "🐟 Dried fish/seaweed help", "🍊 비타민 감소": "🍊 Lowers vitamin", "오른클릭: 먹기": "Right-click: eat", "눌러서 먹기": "Tap to eat", "🍗 눌러서 바로 먹기": "🍗 Click to eat", "   가방에 먹을 것이 없어요": "   No food in your bag",
    # 아이템 정보
    "⚔️ 공격력": "⚔️ Attack", "⚙️ 효율": "⚙️ Efficiency", "📏 사거리": "📏 Range", "🔥 방한": "🔥 Warmth", "🌬️ 방풍": "🌬️ Windproof", "🛡️ 방어력": "🛡️ Defense", "🧵 내구도": "🧵 Durability",
    "0 (효과 없음)": "0 (no effect)", "누르면 두 손으로 들기": "Click to carry with both hands",
    # 낚시
    "🎣 입질을 기다리는 중": "🎣 Waiting for a bite", "❗ 지금 클릭!": "❗ Click now!",
    "나올 수 있는 물건": "Possible items", "종류": "Type", "확률": "Chance", "옷": "Clothing", "도구": "Tool", "음식": "Food", "조리법": "Recipe",
    "구입할 수 없는 계정": "Not available for this account", "미끼 선택": "Choose bait", "가진 미끼가 없어요": "You have no bait", "미끼 없이": "No bait",
    # 로비 (LobbyUI)
    "🏆 랭킹": "🏆 Rankings", "🏆 랭킹 (L)": "🏆 Rankings (L)", "4인": "4 Players", "3인": "3 Players", "2인": "2 Players", "1인": "Solo", "↩️ 방 목록": "↩️ Rooms",
    "랭킹을 불러오는 중이에요...": "Loading rankings...", "랭킹을 불러오지 못했어요. 잠시 뒤 다시 보여 줄게요.": "Couldn't load rankings. Trying again soon.",
    "아직 기록이 없어요. 첫 번째로 이름을 올려 보세요!": "No records yet. Be the first!", "아직 내 기록이 없어요": "You have no record yet",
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
    "폭설에 착륙하던 비행기가 추락했습니다.\n구조가 될 때까지 생존해야 합니다.": "Your plane crashed while landing in a snowstorm.\nSurvive until rescue arrives.",
    "보상": "Reward", "설명 보기": "Show Info", "튜토리얼 보기": "Play Tutorial", "바로 시작": "Start Now", "모두 건너뛰기": "Skip All", "확인": "OK", "✅ 임무 완료!": "✅ Mission Complete!",
    "🍗 포만감": "🍗 Fullness", "⚡ 기력": "⚡ Stamina", "모닥불": "Campfire", "나무": "Tree",
    "🪡 바느질도구 있음": "🪡 Sewing kit ready", "🪡 바느질도구가 있으면 재료가 절반만 들어요": "🪡 A sewing kit halves the materials",
    "요리 도구 · 요리해도 줄지 않음": "Cooking tool · Never used up",
    "안 배움": "Not learned", "📜 조리법이 있는 곳: 섬의 가구와 상자": "📜 Recipe found in: furniture and chests", "📜 조리법이 있는 곳: 낚시로 건진 상자": "📜 Recipe found in: fished-up chests",
    "고급요리 · 읽으면 배우고 사라짐": "Advanced dish · Read once to learn", "이미 배운 요리 · 동료에게 주세요": "Already learned · Give it to a teammate",
    "허리에 차면 가방 +5칸": "Worn on the waist: +5 bag slots", "등에 메면 가방 +10칸": "Wear on back: +10 bag slots", "허리에 차면 권총 칸 +1": "Worn on the waist: +1 pistol slot",
    # 조준
    "🎯 발사": "🎯 Fire",
    '🖱️ <font color="#FDE047">오른쪽 클릭: 던지기</font>   ·   H 키 놓기: 취소': '🖱️ <font color="#FDE047">Right-click: throw</font>   ·   Release H: cancel',
    '🖱️ <font color="#FDE047">오른쪽 클릭: 던지기</font>   ·   왼쪽 클릭: 취소': '🖱️ <font color="#FDE047">Right-click: throw</font>   ·   Left-click: cancel',
    '🖱️ <font color="#FDE047">오른쪽 클릭: 발사</font>   ·   왼쪽 버튼 놓기: 조준 해제': '🖱️ <font color="#FDE047">Right-click: fire</font>   ·   Release left button: stop aiming',
}
# 가방의 오른쪽 클릭 메뉴 (앞에 빈칸 두 개)
# 꾸미기 탭과 상점 (StyleTab, MarketUI, StyleCatalog)
STYLES = {
    "일반": "Normal", "👗 꾸미기 (V)": "👗 Style (V)", "🛒 마켓": "🛒 Market", "👗 꾸미기": "👗 Style", "✨ 아이템": "✨ Items",
    "꾸미기 보이기: 켜짐": "Show style: On", "꾸미기 보이기: 꺼짐": "Show style: Off", "모두 벗기": "Take All Off",
    "겉모습만 바뀌고\n방한과 방어력은\n일반 장비 그대로예요.": "Looks only.\nWarmth and defense\nstay with your gear.",
    "오른쪽 클릭:\n내 옷에서 고르기\n입은 칸 클릭: 벗기\n빈칸 클릭:\n일반 장비 감추기 🚫": "Right-click:\npick from my outfits\nClick worn: take off\nClick empty:\nhide regular gear 🚫",
    "  이 칸에 입을 옷이 아직 없어요": "  You own nothing for this slot yet", "  👕 벗기": "  👕 Take Off", "  👁️ 일반 장비 보이기": "  👁️ Show Normal Gear", "  🚫 일반 장비 감추기": "  🚫 Hide Normal Gear",
    "보유 중": "Owned", "무료": "Free", "준비 중": "Coming Soon", "아직 산 옷이 없어요.": "You don't own any outfits yet.",
    "옷의 모델을 아직 불러오지 못했어요.": "The outfit models haven't loaded yet.", "그만 입어보기": "Stop Trying On", "미리 입어보기": "Try On", "👀 미리보기 중 · 나에게만 보여요": "👀 Previewing · Only you can see this",
    "👀 미리보기": "👀 Preview", "칸을 누르면 하나씩\n끄고 켤 수 있어요.\n분홍: 입어 보는 옷\n회색: 원래 입은 것": "Tap a slot to turn\nit off or on.\nPink: trying on\nGray: already worn",
    "받거나 사는 것은\n오른쪽 마켓에서\n할 수 있어요.": "Get or buy it\nin the Market\non the right.",
    "아직 입어 보는 옷이 없어요.\n오른쪽 마켓에서 옷을 누르면 여기에 나와요.": "You're not trying anything on yet.\nPick an outfit in the Market on the right to see it here.",
    "입고 있어요": "Wearing", "한 벌 입기": "Wear Full Set", "무료로 받기": "Get Free",
    "전체": "All", "스트리트": "Street", "핑크": "Pink", "광대": "Jester", "내 옷": "Mine",
    "모자": "Hat", "헤어": "Hair", "👦 남": "👦 Male", "👧 여": "👧 Female", "안경": "Glasses", "목": "Neck", "윗옷": "Top", "팔": "Arms", "가방": "Bag", "아래옷": "Bottom", "다리": "Legs", "신발": "Shoes",
    "✨ 반짝이는 눈": "✨ Sparkling Eyes", "👁️ 진한 눈": "👁️ Bold Eyes", "👗 내 세트의 얼굴": "👗 Faces from My Sets",
    "보라": "Purple", "파랑": "Blue", "하늘": "Sky", "청록": "Teal", "초록": "Green", "호박": "Amber", "갈색": "Brown", "빨강": "Red", "분홍": "Pink", "회색": "Gray",
    "머리": "Hair", "눈": "Eyes", "입": "Mouth", "💇 머리": "💇 Hair", "👁️ 눈": "👁️ Eyes", "👄 입": "👄 Mouth", "달기": "Put On", "바지에 가려짐": "Under pants",
    "무료 헤어": "Free Hair", "🎨 무료 헤어의 색": "🎨 Free Hair Colors", "👗 꾸미기 세트의 헤어": "👗 Hair from Outfit Sets", "무료 입 모양": "Free Mouths",
    "덥수룩": "Shaggy", "짧은 머리": "Short", "가르마": "Parted", "긴 머리": "Long", "단발": "Bob", "묶은 머리": "Ponytail",
    "밤색": "Chestnut", "검정": "Black", "진갈색": "Dark Brown", "먹색": "Ink", "금발": "Blond",
    "미소": "Smile", "무표정": "Neutral", "활짝": "Laugh", "이 보이기": "Grin", "고양이": "Cat", "시무룩": "Sad", "깜짝": "Surprised", "메롱": "Tongue Out", "송곳니": "Fangs",
    "날개": "Wings", "오로라": "Aura", "날개·오로라": "Wings & Aura",
    "하얀 깃털 날개": "White Feather Wings", "겹겹이 포개진 하얀 깃털. 천천히 퍼덕여요": "Layered white feathers that flap slowly",
    "검은 깃털 날개": "Black Feather Wings", "밤처럼 검은 깃털. 천천히 퍼덕여요": "Night-black feathers that flap slowly",
    "보라 박쥐 날개": "Violet Bat Wings", "끝으로 갈수록 분홍빛이 도는 날개막": "Wing skin that fades to pink at the tips",
    "분홍 나비 날개": "Pink Butterfly Wings", "하얀 점무늬를 두른 분홍 나비": "A pink butterfly edged with white dots",
    "얼음 수정 날개": "Ice Crystal Wings", "부채처럼 펼쳐진 얼음 조각": "Shards of ice spread like a fan",
    "푸른 나비 날개": "Blue Butterfly Wings", "깊은 밤빛 테두리의 푸른 나비": "A blue butterfly with midnight edges",
    "초록 오로라": "Green Aurora", "몸을 감싸고 피어오르는 초록 빛의 장막": "A curtain of green light rising around you",
    "노을 오로라": "Sunset Aurora", "분홍과 주황이 섞인 빛의 장막": "A curtain of pink and orange light",
    "보랏빛 오로라": "Violet Aurora", "보라와 파랑이 섞인 빛의 장막": "A curtain of violet and blue light",
    "서리 결정": "Frost Crystals", "둘레를 떠다니는 차가운 얼음 가루": "Icy dust drifting around you",
    "금빛 별무리": "Golden Stars", "반짝이며 떠오르는 금빛 별가루": "Golden stardust that twinkles and rises",
    "잉걸불": "Embers", "발밑에서 피어오르는 붉은 불티": "Red sparks rising from your feet",
    "별밤 후드": "Starlit Hoodie", "작은 별을 단 검은 후드티와 카고 바지": "Black hoodie with a small star, cargo pants",
    "설원 대학": "Snowfield College", "글자를 새긴 크림색 스웨터와 청바지": "Cream lettered sweater and jeans",
    "검은 셔츠": "Black Shirt", "소매를 걷은 셔츠와 사슬을 단 카고 바지": "Rolled-sleeve shirt and cargo pants with a chain",
    "서리 낙서": "Frost Scribble", "붓글씨 후드티와 옆줄 바지, 목에 건 헤드폰": "Brush-lettered hoodie, striped pants, headphones",
    "숲지기 재킷": "Ranger Jacket", "올리브색 작업복과 베이지색 카고 바지": "Olive work jacket and beige cargo pants",
    "얼음 불꽃": "Ice Flame", "하얀 불꽃이 타오르는 티셔츠와 긴소매": "White flame tee over long sleeves",
    "잿빛 집업": "Ash Zip-Up", "깃을 세운 회색 상의와 검은 카고 바지": "Gray collared zip top and black cargo pants",
    "느슨한 넥타이": "Loose Tie", "하얀 셔츠에 느슨하게 맨 검은 넥타이": "White shirt with a loose black tie",
    "줄무늬 니트": "Striped Knit", "굵은 줄무늬 니트와 물 빠진 청바지": "Bold striped knit and washed jeans",
    "가시 서리": "Thorn Frost", "가시 글자 후드티와 사슬을 단 회색 바지": "Thorn-lettered hoodie and gray pants with a chain",
    "장미 안개": "Rose Mist", "장미 티셔츠, 주름치마, 분홍 레그워머": "Rose tee, pleated skirt, pink leg warmers",
    "분홍 소동": "Pink Riot", "짧은 집업과 분홍 버클 부츠, 곰 인형 고리": "Short zip-up, pink buckle boots, teddy charm",
    "밤 고양이": "Night Cat", "고양이 귀, 줄무늬 니트, 하트 가방": "Cat ears, striped knit, heart bag",
    "체크 리본": "Plaid Ribbon", "베레모, 리본 상의, 체크 주름치마": "Beret, ribbon top, plaid pleated skirt",
    "레이스 자락": "Lace Train", "검은 카디건과 뒤로 길게 끌리는 레이스": "Black cardigan with a long lace train",
    "하트 선글라스": "Heart Shades", "하트 티셔츠, 청치마, 분홍 선글라스": "Heart tee, denim skirt, pink sunglasses",
    "검은 장미": "Black Rose", "장미 다발 티셔츠와 사슬을 단 치마": "Rose bouquet tee and a skirt with chains",
    "반쪽 광대": "Split Jester", "두 뿔 두건과 얼굴을 가린 가면, 빨강과 검정이 갈린 나팔바지": "Horned hood, full mask, split flared pants",
    "서커스 소녀": "Circus Girl", "고깔모자와 주름 깃, 양쪽 무늬가 다른 스타킹": "Party hat, ruff collar, mismatched tights",
    "하트 인형": "Heart Doll", "하트를 단 작은 실크해트와 호박 치마, 긴 뒷자락": "Little heart top hat, balloon skirt, long tails",
    "세 뿔 광대": "Three-Horn Jester", "세 뿔 모자와 반쪽 가면, 마름모 풍선 바지와 코가 말린 신발": "Three-horned cap, half mask, diamond balloon pants, curled shoes",
    "서커스 소년": "Circus Boy", "데이지를 꽂은 중산모와 빨간 코, 물방울 셔츠와 통 넓은 바지": "Daisy bowler hat, red nose, dotted shirt, baggy pants",
    "하트 신사": "Heart Gentleman", "깃털 실크해트와 하트 외알 안경, 긴 뒷자락의 연미복": "Feathered top hat, heart monocle, long tailcoat",
    "분홍 봄버": "Pink Bomber", "분홍 재킷과 나팔바지, 모자와 헤드폰": "Pink jacket, flared pants, cap, headphones",
}

BAG_MENU = {
    # 장비 창의 오른쪽 클릭 메뉴
    "🔁 바꾸기 (테스트용)": "🔁 Swap (test)", "이 칸의 아이템이 아직 없어요": "No items for this slot yet",
    "🎒 해제하기": "🎒 Unequip", "🧵 수리하기 · 도구는 안 돼요": "🧵 Repair · Not for tools", "🧵 수리하기 · 멀쩡해요": "🧵 Repair · Not needed",
    "🧵 수리하기 · 🧶 천 1": "🧵 Repair · 🧶 Cloth 1", "🧵 수리하기 · 🧶 천 2": "🧵 Repair · 🧶 Cloth 2",
    "✋ 사용하기 · 읽기": "✋ Use · Read", "🎒 가방 +5칸": "🎒 +5 bag slots", "🎒 가방 +10칸": "🎒 +10 bag slots", "🍴 먹기 · ⚠️ 식중독 위험": "🍴 Eat · ⚠️ Food poisoning risk", "🗑️ 버리기 · 사라짐": "🗑️ Discard · Destroyed", "🔫 권총 칸 +1": "🔫 +1 pistol slot",
    "🎣 미끼 사용": "🎣 Use as bait", "🎣 미끼 사용 그만하기": "🎣 Stop using as bait",
    "🍴 먹기": "🍴 Eat", "🍴 먹기 · ⚠️ 감염 주의": "🍴 Eat · ⚠️ Infection risk", "👕 장착하기": "👕 Equip", "➗ 나누기": "➗ Split", "🔥 굽기 · 불 옆에서": "🔥 Cook · Near a fire", "🔥 데우기 · 불 옆에서": "🔥 Warm up · Near a fire", "🗑️ 버리기": "🗑️ Drop", "🪨 던지기": "🪨 Throw", "🪨 던지기 (H)": "🪨 Throw (H)",
    "✋ 사용하기 · 불에 넣기": "✋ Use · Add to fire", "✋ 사용하기 · 불 붙이기": "✋ Use · Light a fire", "✋ 사용하기 · HP 50 회복": "✋ Use · Restore 50 HP", "✋ 사용하기 · 기력 50 회복": "✋ Use · Restore 50 stamina", "✋ 사용하기 · 출혈 치료": "✋ Use · Treat bleeding",
    "✋ 사용하기 · 골절 치료": "✋ Use · Treat fracture", "✋ 사용하기 · 상처 감염 치료": "✋ Use · Treat wound infection", "✋ 사용하기 · 감염 치료": "✋ Use · Treat infection",
}
# 불 메뉴 (앞에 빈칸 세 개)
FIRE_MENU = {
    "😌 앉아서 쉬기 · 기력 회복": "😌 Sit and rest · Recover stamina", "🔥 횃불 빼기 · 나무토막 1개만큼 씀": "🔥 Take a torch · Uses 1 wood",
    "🍲 요리하기 · 요리법 보기": "🍲 Cook · See recipes", "💨 끄기": "💨 Put out", "🧨 불 붙이기 · 성냥": "🧨 Light · Matches",
}
# 직접 쓰는 스킬의 버튼. 키보드에서는 뒤에 " (키)" 가 붙음
SKILL_BUTTONS = {"불 피우기": "Light Fire", "건축하기": "Build", "추적하기": "Track", "제작하기": "Craft"}

# 임무 (TutorialSteps 의 문구. 화면에 나오는 그대로)
TUTORIAL = {
    "가방을 열고 구급상자를 사용하세요.": "Open your bag and use the first aid kit.",
    "나뭇가지 2개를 주워 부목을 만들고 사용하세요.": "Pick up 2 branches, then make a splint and use it.",
    "내 여행가방을 찾아 점퍼를 꺼내 입고, 장비 창에서 확인하세요.": "Find your suitcase, put on the jumper, and check it in the equipment window.",
    "나무토막 2개를 모아 모닥불을 피우세요.": "Gather 2 wood and light a campfire.",
    "식용버섯 3개를 따서 모닥불에서 버섯볶음을 만들어 먹으세요.": "Pick 3 edible mushrooms, cook a mushroom stir-fry at the campfire, and eat it.",
    "나무토막은 나무를 직접 베어서 구할 수도 있어요. 도끼로 나무를 베어 모닥불에 나무토막을 넣고, 불 앞에서 쉬세요.": "You can also get wood by chopping trees yourself. Chop one down with your axe, add the wood to the campfire, then rest by the fire.",
    "나뭇가지를 주워서 활을 만드세요.": "Pick up branches and make a bow.",
    "이제 돌로 꿩을 잡아 깃털을 얻고 화살을 만드세요.": "Now hunt a pheasant with stones for feathers and make arrows.",
    "나뭇가지 3개 줍기": "Pick up 3 branches",
    "표시를 따라가 눈밭에 떨어진 나뭇가지를 주우세요. 활에는 나뭇가지 3개와 보상으로 받은 건조한 힘줄끈 3개가 들어가요.": "Follow the marker and pick up branches lying in the snow. A bow takes 3 branches and the 3 dried sinew cords from your reward.",
    "활이 있으면 멀리서 안전하게 사냥할 수 있어요.": "A bow lets you hunt safely from afar.",
    "K 키를 누르고 제작 탭에서 활을 만드세요.": "Press K and make a bow in the Craft tab.",
    "오른쪽 아래의 제작 버튼을 누르고 활을 만드세요.": "Tap the Craft button at the bottom right and make a bow.",
    "화살: 나뭇가지 1개와 깃털 1개로 1개를 만들어요.": "Arrow: 1 branch and 1 feather make one.",
    "화살은 쏠 때마다 하나씩 줄어요. 떨어지기 전에 미리 만들어 두세요.": "Every shot uses one arrow. Make more before you run out.",
    "활로 토끼를 잡아 얻은 고기를 모닥불에서 구우세요.": "Hunt a rabbit with your bow and grill its meat at the campfire.",
    "나뭇가지 2개 줍기": "Pick up 2 branches",
    "표시를 따라가 눈밭에 떨어진 나뭇가지에 다가가 E 키를 꾹 눌러 주우세요.": "Follow the marker to a branch lying in the snow and hold E to pick it up.",
    "표시를 따라가 눈밭에 떨어진 나뭇가지에 다가가 안내 버튼을 꾹 누르세요.": "Follow the marker to a branch lying in the snow and hold the prompt.",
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
    "이 버튼을 눌러 장비 창을 여세요": "Press this button to open the gear window",
    "구급상자로 HP를 회복해요.": "Restore your HP with the first aid kit.",
    "부목을 만들어 골절을 치료해요.": "Make a splint to treat your fracture.",
    "따뜻한 옷을 입어 추위를 막아요.": "Put on warm clothes to keep out the cold.",
    "불을 피워 체온을 올려요.": "Light a fire to warm up.",
    "요리를 먹어 배를 채워요.": "Cook a meal and fill up.",
    "나무를 베고, 쉬면서 기력을 채워요.": "Chop wood, then rest to recover stamina.",
    "재료를 모아 활과 화살을 만들어요.": "Gather materials to make a bow and arrows.",
    "활로 사냥해 고기를 구워 먹어요.": "Hunt with your bow and cook the meat.",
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
    "불 옆에서는 체온이 올라요. 나무토막 2개로 모닥불을 피워 보세요.\n바람에 꺼진 불은 성냥으로 다시 붙일 수 있어요.": "Your warmth rises next to a fire. Light a campfire with 2 wood.\nIf the wind blows it out, relight it with matches.",
    "나무토막 모으기": "Gather wood",
    "눈밭에 떨어진 나무토막을 주우세요. 모닥불을 피우려면 2개가 필요해요.": "Pick up wood lying in the snow. You need 2 to light a campfire.",
    "모닥불 피우기": "Light a campfire",
    "비행기에서 조금 떨어진 눈밭에서 K 키로 스킬 창을 열고 '불 피우기'를 누르세요. 다음부터는 Y 키로 바로 피울 수 있어요.": "On the snow a little away from the plane, press K to open the Skills window and choose the campfire skill. Next time, just press Y.",
    "비행기에서 조금 떨어진 눈밭에서 스킬 버튼을 누르고 '불 피우기'를 누르세요.": "On the snow a little away from the plane, tap the Skills button and choose the campfire skill.",
    "모닥불에 나무토막 넣기": "Add wood to the campfire",
    "쓰러진 나무에서 나온 나무토막을 줍고, 모닥불을 눌러 '나무토막 추가'를 고르세요. 불이 꺼졌으면 다시 피우세요.": "Pick up the wood from the fallen tree, then click the campfire and choose 'Add wood'. If it went out, light it again.",
    "포만감과 요리": "Food and Cooking",
    "시간이 지나면 포만감이 줄고, 너무 배고프면 HP도 줄어요.\n요리하면 재료를 그냥 먹을 때보다 배가 훨씬 불러요. 후라이팬으로 버섯볶음을 만들어 보세요.": "You get hungrier over time, and if you get too hungry you lose HP.\nCooked meals fill you up far more than raw ingredients. Make a mushroom stir-fry with your frying pan.",
    "식용버섯 모으기": "Gather edible mushrooms",
    "표시를 따라가 식용버섯을 3개 따세요. 숲에서도 자라요.": "Follow the marker and pick 3 edible mushrooms. They also grow in the forest.",
    "모닥불에서 버섯볶음 만들기": "Cook a mushroom stir-fry at the campfire",
    "타고 있는 모닥불 옆에서 불을 누르고 '요리하기'를 고르세요. 불이 꺼졌으면 나무토막 2개로 다시 피우세요.": "Next to a burning campfire, click the fire and choose 'Cook'. If it went out, light it again with 2 wood.",
    "버섯볶음 먹기": "Eat the mushroom stir-fry",
    "가방의 버섯볶음을 오른쪽 클릭하고 '먹기'를 고르세요.": "Right-click the mushroom stir-fry in your bag and choose 'Eat'.",
    "가방의 버섯볶음을 누르고 '먹기'를 고르세요.": "Tap the mushroom stir-fry in your bag and choose 'Eat'.",
    "기력": "Stamina",
    "나무토막은 나무를 직접 베어서 구할 수도 있어요. 하지만 걷거나 일하면 기력이 줄고, 20 아래로 내려가면 점점 느려져요.\n침대나 불 앞, 의자에서 쉬면 다시 차요. 침대와 불 앞이 가장 빨라요.": "You can also get wood by chopping trees yourself. But walking and working use stamina, and below 20 you slow down.\nRest in a bed, by a fire or in a chair to recover. Beds and fires are the fastest.",
    "도끼로 나무 베기": "Chop down a tree with the axe",
    "숫자 키로 도끼를 들고, 나무 앞에서 쓰러질 때까지 클릭하세요.": "Hold the axe with a number key, then keep clicking in front of a tree until it falls.",
    "장비 칸을 눌러 도끼를 들고, 나무 앞에서 쓰러질 때까지 화면을 누르세요.": "Tap the gear slot to hold the axe, then keep tapping in front of a tree until it falls.",
    "모닥불 앞에서 쉬기": "Rest by the campfire",
    "나무를 하면서 기력이 감소했어요. 타고 있는 모닥불을 누르고 '앉아서 쉬기'를 고르세요. 불이 꺼졌으면 나무토막 2개로 다시 피우세요.": "Chopping wood used up your stamina. Click a burning campfire and choose 'Sit and rest'. If it went out, light it again with 2 wood.",
    "활 만들기": "Making a Bow",
    "도구는 재료를 모아 직접 만들 수 있어요.\n활에는 나뭇가지 3개와 건조한 힘줄끈 3개, 화살에는 나뭇가지와 깃털이 필요해요. 깃털은 꿩을 잡아 얻어요.": "You can gather materials and craft your own tools.\nA bow takes 3 branches and 3 dried sinew cords. Arrows take a branch and a feather. Hunt a pheasant for feathers.",
    "화살의 재료 모으기": "Gather materials for arrows",
    "돌을 줍고, 가방의 돌을 오른쪽 클릭해 '던지기'를 고른 다음 꿩을 겨누고 오른쪽 클릭하세요. H 키를 누른 채 겨눠도 돼요. 잡은 꿩을 확인하면 깃털이 있어요.": "Pick up stones, right-click one in your bag, choose 'Throw', then aim at a pheasant and right-click. You can also hold H to aim. Check the pheasant you caught to get feathers.",
    "돌을 주워 가방에서 누르고 '던지기'를 고르세요. 꿩을 바라보다가 표시가 초록색이 되면 '던지기' 버튼을 누르세요. 잡은 꿩을 확인하면 깃털이 있어요.": "Pick up stones, tap one in your bag and choose 'Throw'. Look at a pheasant and tap 'Throw' when the marker turns green. Check the pheasant you caught to get feathers.",
    "화살 만들기": "Make arrows",
    "K 키를 누르고 제작 탭에서 화살을 만드세요.": "Press K and make arrows in the Craft tab.",
    "오른쪽 아래의 제작 버튼을 누르고 화살을 만드세요.": "Tap the Craft button at the bottom right and make arrows.",
    "토끼 사냥": "Rabbit Hunt",
    "고기는 배를 가장 많이 채워 줘요. 하지만 날로 먹으면 감염될 수 있으니 꼭 구워 드세요.\n활은 조용해서 동물이 놀라지 않아요. 가까이 가면 달아나요.": "Meat fills you up the most. Raw meat can make you sick, so always cook it.\nA bow is quiet and doesn't scare animals. They run if you get close.",
    "활로 토끼 잡기": "Hunt a rabbit with the bow",
    "가방에서 활을 장착하고, 왼쪽 버튼을 누른 채 토끼에 표시를 맞춘 다음 오른쪽 클릭으로 쏘세요.": "Equip the bow from your bag. Hold the left button, line the marker up with the rabbit, and right-click to shoot.",
    "가방에서 활을 장착하고, 화면을 눌러 겨눈 다음 '발사'를 누르세요.": "Equip the bow from your bag, tap the screen to aim, then tap 'Fire'.",
    "토끼에게서 고기 얻기": "Get meat from the rabbit",
    "잡은 토끼에게 다가가 확인하고 날고기를 꺼내세요.": "Walk up to the rabbit, check it and take the raw meat.",
    "모닥불에서 고기 굽기": "Cook the meat at the campfire",
    "타고 있는 모닥불을 누르고 '굽기'를 고르세요. 불이 꺼졌으면 나무토막 2개로 다시 피우세요.": "Click a burning campfire and choose 'Grill'. If it went out, light it again with 2 wood.",
    "⚠️ 늑대와 곰을 조심하세요!": "⚠️ Beware of wolves and bears!",
    "늑대는 무리를 부르고, 곰은 아주 세게 돌진해요.": "Wolves call their pack, and bears charge hard.",
    "가까이 가면 으르렁거리며 위협하다가 10초 뒤에 공격해요. 그사이에 물러나세요.\n늑대는 숲 근처, 곰은 동굴 근처에 있어요. 다치면 출혈이나 골절, 상처 감염이 생길 수 있어요.\n위험할 때 총을 쏘면 동물이 놀라 잠깐 달아나요.": "If you get close they growl, then attack after 10 seconds. Back away before that.\nWolves live near forests and bears near caves. Their attacks can cause bleeding, fractures or infected wounds.\nIn danger, fire a gun to scare animals away for a moment.",
    "집 짓기": "Building a House",
    "밤이 지날수록 더 추워져요. 망치를 들고 나무토막과 돌로 집을 지을 수 있어요.\n바닥을 깔고 벽과 문, 지붕으로 사방을 막으면 바람이 들어오지 않아요. 지금은 바닥 하나로 연습해요.": "Every night gets colder. Hold a hammer to build a house from wood and stone.\nLay floors, then close every side with walls, a door and a roof to keep the wind out. For now, practice with one floor.",
    "바닥을 하나 놓아 보고 다시 부숴요.": "Lay one floor, then tear it down.",
    "나무토막을 모아 바닥을 하나 놓아 보고, 다시 부수세요.": "Gather wood, lay one floor, then tear it down.",
    "바닥 1개 놓기": "Lay 1 floor",
    "바닥 부수기": "Tear down the floor",
    "망치를 들고 X 키를 눌러 철거를 고른 다음, 놓은 바닥을 클릭하세요.": "Hold the hammer, press X, choose Demolish, then click the floor you laid.",
    "망치를 들고 건설 버튼을 눌러 철거를 고른 다음, 놓은 바닥을 바라보고 '하기' 버튼을 누르세요.": "Hold the hammer, tap the Build button, choose Demolish, then face the floor you laid and tap the build button.",
    "잘못 놓았거나 필요 없어진 것은 부수고 다시 지을 수 있어요.": "You can tear down anything misplaced or unneeded and build again.",
    "철거: 지은 것을 부수는 일이에요. 쓴 재료의 3분의 2를 돌려받아요.": "Demolish: Tearing down what you built. You get two thirds of the materials back.",
    "놓은 바닥을 클릭해서 부수세요": "Click the floor you laid to tear it down",
    "놓은 바닥을 바라보고 '하기' 버튼을 누르세요": "Face the floor you laid and tap the build button",
    "철거를 고르세요": "Choose Demolish",
    "건축 재료 모으기": "Gather building materials",
    "나무토막을 모으세요. 도끼로 나무를 베면 한 번에 많이 얻어요.": "Gather wood. Chopping trees with an axe gives you a lot at once.",
    "망치를 들고 X 키를 눌러 나무 건축에서 바닥을 고르세요. 비행기에서 떨어진 평평한 곳이 좋아요.": "Hold the hammer, press X and choose Floor under Wood. Pick flat ground away from the plane.",
    "망치를 들고 건설 버튼을 눌러 나무 건축에서 바닥을 고르세요. 비행기에서 떨어진 평평한 곳이 좋아요.": "Hold the hammer, tap the Build button and choose Floor under Wood. Pick flat ground away from the plane.",
    "🎉 튜토리얼을 모두 마쳤어요!": "🎉 Tutorial complete!",
    "정말 잘했어요!\n구조될 때까지 꼭 살아남으세요. 응원할게요! 💪": "Great job!\nStay alive until rescue comes. We're rooting for you! 💪",
    "연습한 대로 바닥 위에 벽과 문, 지붕을 올리면 집이 돼요. 벽을 모두 돌벽으로 바꾸면 훨씬 따뜻해요(+10도).\n\n다음 게임부터는 시작할 때 나오는 패널에서 '바로 시작'을 눌러 튜토리얼을 건너뛸 수 있어요.": "Add walls, a door and a roof on floors like you practiced, and you have a house. Change every wall to stone to make it much warmer (+10°).\n\nFrom your next game, you can skip the tutorial by pressing 'Start Now' on the panel shown at the start.",
    # 필요한 이유와 용어, 버튼 안내
    "이 버튼을 눌러 가방을 여세요": "Press this button to open your bag",
    "먼저 가방을 닫으세요": "Close your bag first",
    "다 만들었으면 제작 창을 닫으세요": "Done crafting? Close this window",
    "제작 탭을 누르세요": "Click the Craft tab",
    "제작 창을 여세요": "Open the Craft window",
    "이 버튼을 눌러 건축을 시작하세요": "Press this button to start building",
    "나무 건축을 고르세요": "Choose Wood",
    "뒤로 가서 나무 건축을 고르세요": "Go back and choose Wood",
    "'불 피우기'를 누르세요": "Choose the campfire skill",
    "모닥불에 더 가까이 가세요": "Move closer to the campfire",
    "'불 다루기'를 누르세요": "Press 'Use Fire'",
    "주울 때까지 E 키를 꾹 누르고 있으세요": "Hold E until you pick it up",
    "주울 때까지 이 버튼을 꾹 누르고 있으세요": "Hold this button until you pick it up",
    "모닥불을 바라보세요": "Face the campfire",
    "꺼진 모닥불에 더 가까이 가세요": "Move closer to the burnt-out campfire",
    "꺼진 모닥불을 바라보세요": "Face the burnt-out campfire",
    "스킬 탭을 누르세요": "Tap the Skills tab",
    "비행기에서 떨어진 눈밭에서 스킬 창을 여세요": "Open the Skills window on the snow away from the plane",
    "'장착하기'를 누르세요": "Choose 'Equip'",
    "이 칸을 눌러 손에 드세요": "Press this slot to hold it",
    "눌러서 장착하세요": "Click to equip it",
    "주운 물건은 모두 가방에 들어가요. 먹고, 입고, 치료하는 일은 모두 가방에서 시작해요.": "Everything you pick up goes into your bag. Eating, dressing and healing all start there.",
    "구매 아이템": "Purchased Items", "전체": "All", "이 종류의 아이템이 없어요.": "No items of this type.",
    "옷만 보는 중": "Showing: Clothing", "식량만 보는 중": "Showing: Food", "탄환만 보는 중": "Showing: Ammo", "도구만 보는 중": "Showing: Tools", "조리법만 보는 중": "Showing: Recipes", "제작 재료만 보는 중": "Showing: Crafting Materials", "약초만 보는 중": "Showing: Herbs", "미끼만 보는 중": "Showing: Bait", "치료만 보는 중": "Showing: Medicine",
    "가방: 물건을 30칸까지 담아요. 같은 물건은 한 칸에 겹쳐져요.": "Bag: Holds up to 30 slots. Identical items stack in one slot.",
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
    "나무토막: 불을 피우고 집을 지을 때 쓰는 나무예요. 가장 많이 필요해요.": "Wood: Used for fires and for building. You will need it more than anything else.",
    "부서진 비행기는 추위를 막아 주지 못해요. 따뜻한 곳은 직접 만들어야 해요.": "The broken plane doesn't keep out the cold. You have to make your own warm place.",
    "모닥불: 나무토막 2개로 피우는 작은 불이에요. 시간이 지나면 꺼져요.": "Campfire: A small fire made with 2 wood. It burns out over time.",
    "불은 나무토막이 다 타면 꺼져요. 어두워지기 전에 넉넉히 넣어 두세요.": "A fire goes out when its wood is used up. Add plenty before dark.",
    "성냥: 바람에 꺼진 불을 다시 붙여요. 1갑으로 8번 쓸 수 있어요.": "Matches: Relight a fire blown out by the wind. One box works 8 times.",
    "'나무토막 추가'를 누르세요": "Choose 'Add wood'",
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
    "떨어진 나무토막만으로는 모자라요. 나무를 베면 나무토막과 나뭇가지를 한 번에 많이 얻어요.": "Loose wood isn't enough. Chopping a tree gives you lots of wood and branches at once.",
    "기력: 걷고 일할 때 쓰는 힘이에요. 20 아래면 느려져요.": "Stamina: The energy for walking and working. Below 20 you slow down.",
    "내구도: 도구의 수명이에요. 쓸 때마다 줄고 0이 되면 부서져요.": "Durability: A tool's lifespan. It drops with each use, and at 0 the tool breaks.",
    "나무 앞에서 쓰러질 때까지 클릭하세요": "Keep clicking in front of a tree until it falls",
    "나무 앞에서 쓰러질 때까지 화면을 누르세요": "Keep tapping in front of a tree until it falls",
    "지친 채로는 동물에게서 도망칠 수 없어요. 일한 다음에는 꼭 쉬세요.": "You can't escape animals when exhausted. Always rest after working.",
    "쉬기: 움직이면 바로 일어나요. 불 앞에서는 체온도 함께 올라요.": "Resting: Moving makes you stand up. By a fire your warmth rises too.",
    "'앉아서 쉬기'를 누르세요": "Choose 'Sit and rest'",
    "화살이 있어야 활을 쏠 수 있어요. 아직 화살이 없으니 돌을 던져 작은 동물을 잡아요.": "A bow needs arrows. You have none yet, so throw stones at small animals.",
    "깃털: 꿩에게서 나오는 화살 재료예요.": "Feather: An arrow material you get from pheasants.",
    "나뭇가지: 나무 밑에 떨어져 있어요. 나무를 베어도 나와요.": "Branch: Found under trees. Chopping trees gives them too.",
    "'모두 획득'으로 깃털을 꺼내세요": "Take the feathers with 'Take All'",
    "'던지기'를 누르세요": "Choose 'Throw'",
    "돌을 누르세요": "Tap the stone",
    "꿩에 표시를 맞추고 오른쪽 클릭하세요": "Line the marker up with the pheasant, then right-click",
    "H 키를 누른 채 표시를 맞추고 오른쪽 클릭하세요": "Hold H, line up the marker, then right-click",
    "쓰러진 꿩에게 다가가 확인하세요": "Walk up to the fallen pheasant and check it",
    "꿩에게 조금 더 다가가세요": "Move a little closer to the pheasant",
    "돌을 오른쪽 클릭하세요": "Right-click the stone",
    "쓰러진 꿩": "Fallen pheasant", "쓰러진 토끼": "Fallen rabbit",
    "꿩에 맞춘 표시가 초록색이 되면 누르세요": "Tap when the marker on the pheasant turns green",
    "도구는 쓰다 보면 부서져요. 만드는 방법을 알아 두면 언제든 다시 만들 수 있어요.": "Tools break with use. Once you know how to craft, you can always make more.",
    "성공률: 제작에 성공할 확률이에요. 제작기술 레벨이 오르면 높아져요.": "Success rate: The chance that crafting works. It rises with your Crafting level.",
    "활의 '만들기'를 누르세요": "Click 'Make' for the bow",
    "화살의 '만들기'를 누르세요": "Click 'Make' for the arrows",
    "버섯과 통조림은 금방 떨어져요. 사냥을 할 수 있으면 먹을 것이 끊기지 않아요.": "Mushrooms and cans run out fast. If you can hunt, you won't run out of food.",
    "장착: 장비를 1, 2, 3번 칸에 넣는 일이에요. 숫자 키로 손에 들어요.": "Equip: Put gear into slot 1, 2 or 3. Hold it with the number keys.",
    "화살: 활을 쏠 때마다 하나씩 써요.": "Arrow: Each bow shot uses one.",
    "왼쪽 버튼을 누른 채 토끼에 표시를 맞추고, 오른쪽 클릭으로 쏘세요": "Hold the left button to aim at the rabbit, then right-click to shoot",
    "화면을 눌러 토끼를 겨누고 '발사'를 누르세요": "Tap the screen to aim at the rabbit, then tap 'Fire'",
    "잡은 동물은 시간이 지나면 사라져요. 고기와 가죽을 바로 챙기세요.": "Animals you catch disappear after a while. Take the meat and hide right away.",
    "날고기: 익히지 않은 고기예요. 그냥 먹으면 감염될 수 있어요.": "Raw meat: Uncooked meat. Eating it can infect you.",
    "'모두 획득'으로 고기를 꺼내세요": "Take the meat with 'Take All'",
    "구운 고기는 감염될 걱정이 없고 배도 더 불러요.": "Cooked meat is safe from infection and more filling.",
    "감염: 포만감이 빨리 줄어드는 병이에요. 항생제나 항생버섯으로 치료해요.": "Infection: An illness that makes you hungry faster. Treat it with antibiotics or antibiotic mushrooms.",
    "'굽기'를 누르세요": "Choose 'Grill'",
    "하루가 지날 때마다 5도씩 추워져요. 옷과 모닥불만으로는 곧 버틸 수 없어요.": "It gets 5° colder every day. Clothes and campfires soon won't be enough.",
    "버틴 밤: 이 게임의 기록이에요. 최대한 많은 밤을 버티는 것이 목표예요.": "Nights survived: Your record. The goal is to survive as many nights as you can.",
    "벽과 지붕은 바닥이 있어야 세울 수 있어요. 바닥의 크기가 집의 크기가 돼요.": "Walls and roofs need a floor. The size of the floor is the size of the house.",
    "미리보기: 초록색이면 지을 수 있고, 빨간색이면 지을 수 없어요.": "Preview: Green means you can build there, red means you can't.",
    "초록색 자리를 클릭해서 바닥을 놓으세요": "Click a green spot to lay a floor",
    "초록색 자리에서 '하기' 버튼을 누르세요": "Tap the build button on a green spot",
    "바닥을 고르세요": "Choose Floor",
    "방: 사방이 막힌 공간이에요. 나무집은 +5도, 모두 돌벽이면 +10도예요.": "Room: A closed space. A wooden house gives +5°, all stone walls give +10°.",
    "목록을 움직여서 찾으세요": "Scroll the list to find it",
    "💡 왜 필요할까요?": "💡 Why do this?",
    "📖 용어": "📖 Terms",
    "👉 방법": "👉 How to", "👉 할 일": "👉 To Do",
    "시작할 임무 고르기": "Choose a mission to start from",
    "앞 임무는 마친 것으로 하고 보상을 받아요.": "Earlier missions count as done and you get their rewards.",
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

# 전설의 동물의 특수 가죽 옷: 가죽마다 모든 종류
legend_icons = dict(re.findall(r'Id = "(\w+)", Volume = .*?Icon = "([^"]+)"', catalog))
part_names = dict(re.findall(r'(\w+) = "([^"]+)"', re.search(r"local LEGEND_NAMES = \{(.*?)\n\}", catalog, re.S).group(1)))
if set(part_names) != set(LEGEND_PARTS):
    sys.exit("특수 가죽 옷의 종류가 다릅니다: LEGEND_PARTS 를 확인하세요")
for hide in re.findall(r'\{ Hide = "\w+", Name = "([^"]+)"', catalog):
    for kind, part in part_names.items():
        name = hide + " " + part
        NAMES[name] = translate(hide) + " " + LEGEND_PARTS[kind]
        items.append((legend_icons[kind], name))

# 아이템과 장비: 이름만 나오는 칸과, 아이콘이 붙는 정보 창 제목
items += [(icon, name) for name, icon in re.findall(r'\{ Id = "\w+", Name = "([^"]+)",.*?Icon = "([^"]+)"', read("replicated/ItemCatalog.luau"))]
for kind, names, icon in re.findall(r'\{ Kind = "(\w+)", Names = \{ (.*?) \},.*?Icon = "([^"]+)"', read("replicated/GearCatalog.luau")):
    for tier, name in enumerate(re.findall(r'"([^"]+)"', names), 1):
        items.append(("🔭" if kind == "Rifle" and tier >= 4 else icon, name))
for icon, name in items:
    add(name, translate(name))
    add(f"{icon} {name}", f"{icon} {translate(name)}")

for name, icon in re.findall(r'\{ Id = "\w+", Name = "([^"]+)", Icon = "([^"]+)", Place', read("replicated/BuildCatalog.luau")):
    add(name, translate(name))
for name in re.findall(r'Name = "([^"]+)"', read("replicated/EquipmentSlots.luau")):
    add(name, translate(name))
    if name.startswith("장비 ") or name == "권총집":
        add(name + " ✋", translate(name) + " ✋")
for name in re.findall(r'Id = "\w+", Name = "([^"]+)", Icon = "[^"]+", Skill = "(?:Craft|Cook)"', read("replicated/RecipeCatalog.luau")):
    add(name, translate(name))
    add(name + "   완성!", translate(name) + "   Done!")
    add(name + "   실패", translate(name) + "   Failed")
config = read("server/GameConfig.luau")
for name in re.findall(r'^\t\t(?:Cabinet|Drawers|Suitcase|MySuitcase|Chest|Sled|SharedChest|DryingRack|FishedChest|FancyChest|OutdoorBox|ToolShed|WoodPile|Mailbox|TrashCan|Barrel|DogHouse) = \{.*?Name = "([^"]+)"', config, re.M):
    add(name, translate(name))
for name in ("꿩", "토끼", "사슴", "순록", "늑대", "곰", "거대 예티", "거대 백곰", "무지개 늑대", "루돌프", "속도", "공격력", "방어력", "선공", "비선공"):  # 뒤의 다섯은 동물을 클릭했을 때의 정보 (AnimalSelect)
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
for name in re.findall(r'Id = "\w+", Name = "([^"]+)".*?IsUsable = true', skills): # 장비 칸 왼쪽의 단축 버튼 (SkillShortcuts)
    add(name, translate(name))
for action, name in SKILL_BUTTONS.items():
    add(action, name)
for action, key in re.findall(r'Action = "([^"]+)".*?Key = "(\w+)"', skills):
    if action not in SKILL_BUTTONS:
        missing.append(action)
    add(f"{action} ({key})", f"{SKILL_BUTTONS.get(action, '')} ({key})")

# 임무의 문구가 모두 들어 있는지
for text in re.findall(r'\b(?:Title|Summary|Todo|Intro|Text|Hint|Touch|Why|Head) = "((?:[^"\\]|\\.)*)"', read("replicated/TutorialSteps.luau")):
    if text.replace("\\n", "\n") not in TUTORIAL:
        missing.append(text)
for terms in re.findall(r'\bTerms = \{ (.*) \}', read("replicated/TutorialSteps.luau")):
    for text in re.findall(r'"([^"]*)"', terms):
        if text not in TUTORIAL:
            missing.append(text)

# 패널에 나오는 임무 제목 ("미션1 - 추락", TutorialUI 의 getTitle)
for number, title in enumerate(re.findall(r'\bTitle = "([^"]+)"', read("replicated/TutorialSteps.luau")), 1):
    add(f"미션{number} - {title}", f"Mission {number} - {TUTORIAL.get(title, '')}")

# 버튼 안내의 단축키 (TutorialUI 의 SHORTCUTS 와 장비 칸 1~3)
shortcuts = re.search(r'local SHORTCUTS = \{(.*?)\n\}', read("client/TutorialUI.client.luau"), re.S).group(1)
for key in sorted(set(re.findall(r'= "(\w)"', shortcuts)) | {"1", "2", "3"}):
    add(f"단축키는 {key}입니다", f"Shortcut: {key}")

# 꾸미기의 세트·탭·칸 이름이 모두 들어 있는지. 이미 있는 이름은 그 번역을 그대로 씀
for source, english in STYLES.items():
    if source not in table:
        add(source, english)
for name in re.findall(r'\{ Id = "[SPJ]\d\d", Name = "([^"]+)"', read("replicated/StyleCatalog.luau")):  # 머리 고르기에서 아직 없는 세트의 헤어
    add("🔒 " + name, "🔒 " + STYLES[name])
for name in re.findall(r'\b(?:Name|Text) = "([^"]+)"', read("replicated/StyleCatalog.luau")):
    if name not in STYLES:
        missing.append(name)

# 간판이 모두 들어 있는지
for name in re.findall(r'\b(?:write|guideSign|warningSign)\([^\n]*?"([^"\n]*[가-힣][^"\n]*)"', read("server/FacilityShapes.luau")):
    if name not in SIGNS:
        missing.append(name)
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
