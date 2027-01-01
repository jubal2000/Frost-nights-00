-- ReplicatedStorage -> TutorialSteps (ModuleScript)
-- 로컬 파일: src/replicated/TutorialSteps.luau
--
-- 임무(튜토리얼) 9개의 순서와 문구, 보상. 서버(TutorialService)와 클라이언트(TutorialUI)가 함께 사용
--   Summary: 왼쪽 임무 카드의 제목 아래에 나오는 한 줄 요약 (짧게)
--   Todo: 임무가 시작될 때 한 번 나오는 "할 일" 패널의 문구. 임무 전체를 한 문장으로. 단계에도 적으면 그 단계가 시작될 때 한 번 더 나옴
--   Warning: 임무의 설명보다 먼저 나오는 경고 패널 (Head 제목, Text 큰 글씨, Hint 작은 글씨). 확인을 눌러야 넘어감
--   Ending: 임무의 보상 뒤에 나오는 마침 패널 (Warning 과 같은 모양). 마지막 임무에만 있고, 마치는 순간 열린 창과 건축 모드도 닫음
--   Shows: 이 임무를 마치면 화면에 나타나는 게이지와 버튼 (클라이언트의 MissionReveal). 그 전에는 감춰 두고, 임무를 하는 데 눌러야 하는 버튼은 그 단계에서 미리 보임
--     Craft 제작, Warmth 체온, Equip 장비, Weather 위쪽의 시간과 날씨, Skills 스킬, Sew 재봉, Hunger 포만감, GearBar 장비 칸, Stamina 기력, Build 건설, Market 마켓, Members 멤버 관리
--   Intro: 임무가 시작될 때 나오는 설명, Steps: 단계마다 할 일(Text, 왼쪽 임무 카드에 나옴)과 방법(Hint). Touch: 터치 기기에서 Hint 대신 보일 말
--   Why: 이 일이 왜 필요한지, Terms: 처음 나오는 용어의 뜻 (방법과 함께 "설명 보기" 창에 나옴)
--   Guide: 버튼 안내. 위에서부터 보고, 조건이 맞고 화면에 보이는 첫 번째 것을 강조하고 화살표로 가리킴
--     Target: 가리킬 버튼의 이름표 (클라이언트의 GuideTarget), Key: 버튼 대신 화면 아래에 크게 보여 줄 키 (Touch 가 없으면 터치 기기에서는 안 나옴), Icon: 누를 것이 없는 안내의 그림
--     Target 에 단축키가 있으면 말풍선에 "단축키는 B입니다" 처럼 저절로 붙으므로 Text 에는 적지 않음 (클라이언트의 TutorialUI 의 SHORTCUTS)
--     조건 - Has: 가방에 이 아이템이 있을 때, Held: 이 장비를 손에 들었을 때, Sees: 이 이름표의 버튼이 보일 때, TargetName: 가야 할 곳의 이름이 이것일 때, Aiming: 돌을 겨누는 중일 때("Menu" 가방 메뉴로, "Key" H 키로. 클라이언트의 ThrowAim), Farther: 가야 할 곳이 이 거리(스터드)보다 멀 때,
--            NoTarget: 가야 할 곳이 없을 때(재료를 다 모았을 때), Without: 이번 임무에서 아직 하지 않은 일, TouchOnly: 터치 기기에서만
--     Confirm: 말풍선에 "확인" 버튼이 나오고, 누르면 다음 안내로 넘어감 (이름은 단계 안에서 서로 다르게)
--     IsAbove: 옆이 아니라 위에서 가리킴
--   Items: Guide 가 가리키지 않아도 이 단계에서 누를 수 있는 아이템 (클라이언트의 ButtonLock. 옷은 입는 칸, 장비는 종류)
--   Reward: 임무를 마치면 받는 것. 손에 드는 장비는 빈 장비 칸이 있으면 바로 장착됨
-- 단계를 마쳤는지는 TutorialService 의 LOGIC 이 같은 순서로 판정하므로, 단계를 더하거나 빼면 함께 고칠 것
-- 문구를 바꾸면 tools/make_translations.py 의 TUTORIAL 도 고칠 것

-- 여러 단계에서 함께 쓰는 버튼 안내
local function openBag(item: string?): any
	return { Target = "OpenBag", Has = item, Text = "이 버튼을 눌러 가방을 여세요" }
end
local CLOSE_BAG = { Target = "CloseBag", NoTarget = true, Text = "먼저 가방을 닫으세요" }
local CRAFT_TAB = { Target = "Tab:Craft", NoTarget = true, IsAbove = true, Text = "제작 탭을 누르세요" }
local OPEN_CRAFT = { Target = "OpenCraft", NoTarget = true, Text = "제작 창을 여세요" }
local CLOSE_CRAFT = { Target = "CloseCraft", Text = "다 만들었으면 제작 창을 닫으세요" }
local OPEN_BUILD = { Target = "OpenBuild", NoTarget = true, Text = "이 버튼을 눌러 건축을 시작하세요" }
local WOOD_PAGE = { Target = "Build:Wood", Text = "나무 건축을 고르세요" }
local BACK_PAGE = { Target = "Build:Back", Text = "뒤로 가서 나무 건축을 고르세요" }

-- 불을 (다시) 피워야 할 때(가야 할 곳이 없을 때)는 스킬 창에서 불 피우기를 안내
-- 꺼진 모닥불이 근처에 있으면: 멀면 가까이 가기 → "불 다루기" → "불 피우기"
-- 불이 타고 있으면: 멀면 가까이 가기 → "불 다루기" 누르기 → others (불 메뉴에서 고를 것과 그 뒤에 할 일)
local FIRE_NAME, BURNT_NAME = "모닥불", "꺼진 모닥불" -- 서버(TutorialService)의 findFire 가 알려 주는 이름
local function withFire(others: { any }): { any }
	local list: { any } = {
		{ Target = "Skill:Fire", NoTarget = true, Text = "'불 피우기'를 누르세요" },
		{ Target = "Tab:Skills", NoTarget = true, IsAbove = true, Text = "스킬 탭을 누르세요" },
		{ Target = "OpenSkills", NoTarget = true, Text = "비행기에서 떨어진 눈밭에서 스킬 창을 여세요" },
		{ Target = "Fire:Ignite", TargetName = BURNT_NAME, Text = "'불 피우기'를 누르세요" },
		{ Icon = "🔥", TargetName = BURNT_NAME, Farther = 8, Text = "꺼진 모닥불에 더 가까이 가세요" },
		{ Target = "Prompt:BurntFire", TargetName = BURNT_NAME, IsAbove = true, Text = "'불 다루기'를 누르세요" },
		{ Icon = "🔥", TargetName = BURNT_NAME, Text = "꺼진 모닥불을 바라보세요" },
	}
	for _, entry in others do -- 열려 있는 불 메뉴는 가장 먼저
		if string.match(entry.Target, "^Fire:") then
			table.insert(list, entry)
		end
	end
	table.insert(list, { Icon = "🔥", TargetName = FIRE_NAME, Farther = 8, Text = "모닥불에 더 가까이 가세요" }) -- 8: 안내가 나오는 거리 (CampBuilder)
	for _, entry in others do
		if not string.match(entry.Target, "^Fire:") then
			entry.TargetName = FIRE_NAME -- 불이 꺼져 있으면 다시 피우는 것부터
			table.insert(list, entry)
		end
	end
	table.insert(list, { Target = "Prompt:Fire", TargetName = FIRE_NAME, IsAbove = true, Text = "'불 다루기'를 누르세요" })
	table.insert(list, { Icon = "🔥", TargetName = FIRE_NAME, Text = "모닥불을 바라보세요" })
	return list
end

-- 장비를 장착하고 손에 든 다음 쓰기까지. use: 손에 들었을 때의 안내
local function withGear(kind: string, use: any): { any }
	return {
		CLOSE_CRAFT,
		{ Target = "Menu:Equip:" .. kind, Text = "'장착하기'를 누르세요" },
		use,
		{ Target = "Gear:" .. kind, Text = "이 칸을 눌러 손에 드세요" },
		{ Target = "Bag:" .. kind, Text = "눌러서 장착하세요" },
		openBag(kind),
	}
end

return {
	{
		Title = "추락", Icon = "✈️",
		Summary = "구급상자로 HP를 회복해요.",
		Todo = "가방을 열고 구급상자를 사용하세요.",
		Intro = "비행기가 추락하면서 크게 다쳤어요. HP가 절반밖에 없고 다리는 골절됐어요.\nHP가 0이 되면 기절해요. 가방에 있는 구급상자부터 써 보세요.",
		Steps = {
			{
				Text = "가방 열기", Hint = "B 키를 누르면 가방이 열려요.", Touch = "오른쪽 아래의 가방 버튼을 누르세요.",
				Why = "주운 물건은 모두 가방에 들어가요. 먹고, 입고, 치료하는 일은 모두 가방에서 시작해요.",
				Terms = { "가방: 물건을 30칸까지 담아요. 같은 물건은 한 칸에 겹쳐져요." },
				Guide = { openBag() },
			},
			{
				Text = "구급상자 사용하기", Hint = "가방의 구급상자를 오른쪽 클릭하고 '사용하기'를 고르세요.", Touch = "가방의 구급상자를 누르고 '사용하기'를 고르세요.",
				Why = "HP가 낮으면 추위나 동물에게 금방 쓰러져요. 구급상자는 HP를 바로 회복하는 유일한 물건이에요.",
				Terms = { "HP: 생명력이에요. 0이 되면 기절하고, 60초 안에 동료가 살려 줘야 해요.", "구급상자: 5초 뒤 HP를 50 회복해요. 보관함에서 드물게 나와요." },
				Guide = {
					{ Target = "Menu:UseSlot:FirstAidKit", Text = "'사용하기'를 누르세요" },
					{ Target = "Bag:FirstAidKit", Text = "구급상자를 오른쪽 클릭하세요", Touch = "구급상자를 누르세요" },
					openBag("FirstAidKit"),
				},
			},
		},
		Reward = { { Id = "Cloth", Count = 2 } },
	},
	{
		Title = "부러진 다리", Icon = "🦴",
		Summary = "부목을 만들어 골절을 치료해요.",
		Shows = { "Craft" },
		Todo = "나뭇가지 2개를 주워 부목을 만들고 사용하세요.",
		Intro = "골절되면 걷는 속도가 느려져요. 나뭇가지와 천으로 부목을 만들어 치료할 수 있어요.\n부상은 화면 왼쪽 아래의 아이콘으로 알 수 있어요.",
		Steps = {
			{
				Text = "나뭇가지 2개 줍기", Hint = "표시를 따라가 눈밭에 떨어진 나뭇가지에 다가가 E 키를 꾹 눌러 주우세요.", Touch = "표시를 따라가 눈밭에 떨어진 나뭇가지에 다가가 안내 버튼을 꾹 누르세요.",
				Why = "부목에는 뼈를 받쳐 줄 단단한 나뭇가지가 필요해요. 천은 앞 임무의 보상으로 받았어요.",
				Terms = { "나뭇가지: 부목과 활, 화살을 만드는 재료예요. 나무 아래에 떨어져 있고, 나무를 베어도 나와요." },
				Guide = {
					{ Target = "Prompt:Branch", IsAbove = true, Text = "주울 때까지 E 키를 꾹 누르고 있으세요", Touch = "주울 때까지 이 버튼을 꾹 누르고 있으세요" },
				},
			},
			{
				Text = "부목 만들기", Hint = "K 키를 누르고 제작 탭에서 부목을 만드세요. 주운 나뭇가지 2개와 보상으로 받은 천 1장이 들어가요.", Touch = "오른쪽 아래의 제작 버튼을 누르고 부목을 만드세요. 주운 나뭇가지 2개와 보상으로 받은 천 1장이 들어가요.",
				Why = "다리가 부러진 채로는 느려서 동물에게서 도망칠 수 없어요. 붕대와 부목은 재료만 있으면 직접 만들 수 있어요.",
				Terms = { "골절: 뼈가 부러진 부상이에요. 치료할 때까지 느리게 걸어요.", "제작: 모은 재료로 도구와 약을 만드는 일이에요." },
				Guide = { { Target = "Recipe:Splint", Text = "부목의 '만들기'를 누르세요" }, CRAFT_TAB, CLOSE_BAG, OPEN_CRAFT },
			},
			{
				Text = "부목 사용하기", Hint = "가방의 부목을 오른쪽 클릭하고 '사용하기'를 고르세요.", Touch = "가방의 부목을 누르고 '사용하기'를 고르세요.",
				Why = "부상마다 치료하는 물건이 달라요. 골절은 부목, 출혈은 붕대, 상처 감염은 소독약으로 치료해요.",
				Terms = { "부목: 부러진 뼈를 고정하는 막대예요. 골절을 치료해요." },
				Guide = {
					CLOSE_CRAFT,
					{ Target = "Menu:UseSlot:Splint", Text = "'사용하기'를 누르세요" },
					{ Target = "Bag:Splint", Text = "부목을 오른쪽 클릭하세요", Touch = "부목을 누르세요" },
					openBag("Splint"),
				},
			},
		},
		Reward = { { Id = "VegetableSoup", Count = 1 } },
	},
	{
		Title = "추위와 체온", Icon = "🧥",
		Summary = "따뜻한 옷을 입어 추위를 막아요.",
		Shows = { "Warmth", "Equip", "Weather" },
		Todo = "내 여행가방을 찾아 점퍼를 꺼내 입고, 장비 창에서 확인하세요.",
		Intro = "추우면 체온이 줄고, 체온이 30 아래로 내려가면 HP도 줄어요.\n옷의 방한은 추위를, 방풍은 바람을 막아 줘요. 비행기 근처에 내 여행가방이 떨어져 있어요.",
		Steps = {
			{
				Text = "내 여행가방 찾아서 열기", Hint = "표시를 따라가 E 키를 누르고 있으면 열려요.", Touch = "표시를 따라가 안내 버튼을 누르고 있으면 열려요.",
				Why = "지금 옷으로는 밤을 버틸 수 없어요. 여행가방에 점퍼와 모자, 장갑이 들어 있어요.",
				Terms = { "체온: 추우면 줄고 따뜻하면 올라요. 30 아래면 HP가 계속 줄어요.", "체감온도: 0도보다 낮으면 체온이 줄고, 높으면 올라요." },
				Guide = {},
			},
			{
				Text = "옷을 꺼내 점퍼 입기", Hint = "옷을 가방으로 꺼낸 다음, 가방에서 점퍼를 누르면 입어요. 모자와 장갑도 잊지 마세요.",
				Why = "옷을 여러 벌 입을수록 체온이 천천히 줄어요. 밤에는 낮보다 훨씬 추워져요.",
				Terms = { "방한: 1마다 1도의 추위를 막아요.", "방풍: 바람의 추위와 느려짐을 막아요. 100이면 모두 막아요." },
				Items = { "Hat", "Gloves" },
				Guide = {
					{ Target = "Menu:Equip:Jumper", Text = "'장착하기'를 누르세요" },
					{ Target = "Bag:Jumper", Text = "점퍼를 오른쪽 클릭하세요", Touch = "점퍼를 누르세요" },
					{ Target = "CloseBag", Has = "Jumper", TouchOnly = true, Text = "창을 닫고 가방을 다시 여세요" },
					{ Target = "TakeAll:MySuitcase", Text = "'모두 획득'으로 옷을 꺼내세요" },
					openBag("Jumper"),
				},
			},
			{
				Text = "장비 창에서 점퍼 확인하기", Hint = "C 키로 장비 창을 열어 점퍼 칸과 맨 아래의 방한 합계를 확인하고, 창을 닫으세요.", Touch = "장비 버튼으로 장비 창을 열어 점퍼 칸과 맨 아래의 방한 합계를 확인하고, 창을 닫으세요.",
				Why = "지금 옷으로 얼마나 추운 곳까지 버틸 수 있는지 알아야 더 따뜻한 옷이 필요한지 알 수 있어요.",
				Terms = { "장비 창: 입은 옷과 장비를 보고 바꾸는 창이에요.", "합계: 입은 옷의 방한과 방풍, 방어력을 모두 더한 값이에요." },
				Guide = {
					{ Target = "EquipSlot:Jumper", Confirm = "Slot", Text = "입은 점퍼는 이 칸에 보여요. 마우스를 올리면 점퍼의 방한도 나와요", Touch = "입은 점퍼는 이 칸에 보여요" },
					{ Target = "EquipTotals", Confirm = "Totals", IsAbove = true, Text = "노란 글자가 방한 합계예요. 높을수록 더 추운 곳에서 버텨요" },
					{ Target = "CloseEquip", IsAbove = true, Text = "확인했으면 장비 창을 닫으세요" },
					CLOSE_BAG,
					{ Target = "OpenEquip", Text = "이 버튼을 눌러 장비 창을 여세요" },
				},
			},
		},
		Reward = { { Id = "Match", Count = 1 } },
	},
	{
		Title = "첫 모닥불", Icon = "🔥",
		Summary = "불을 피워 체온을 올려요.",
		Shows = { "Skills", "Sew" },
		Todo = "나무토막 2개를 모아 모닥불을 피우세요.",
		Intro = "불 옆에서는 체온이 올라요. 나무토막 2개로 모닥불을 피워 보세요.\n바람에 꺼진 불은 성냥으로 다시 붙일 수 있어요.",
		Steps = {
			{
				Text = "나무토막 모으기", Hint = "눈밭에 떨어진 나무토막을 주우세요. 모닥불을 피우려면 2개가 필요해요.",
				Why = "옷만으로는 밤을 넘기기 어려워요. 불이 있어야 줄어든 체온을 다시 올릴 수 있어요.",
				Terms = { "나무토막: 불을 피우고 집을 지을 때 쓰는 나무예요. 가장 많이 필요해요." },
				Guide = {},
			},
			{
				Text = "모닥불 피우기", Hint = "비행기에서 조금 떨어진 눈밭에서 K 키로 스킬 창을 열고 '불 피우기'를 누르세요. 다음부터는 Y 키로 바로 피울 수 있어요.", Touch = "비행기에서 조금 떨어진 눈밭에서 스킬 버튼을 누르고 '불 피우기'를 누르세요.",
				Why = "부서진 비행기는 추위를 막아 주지 못해요. 따뜻한 곳은 직접 만들어야 해요.",
				Terms = { "모닥불: 나무토막 2개로 피우는 작은 불이에요. 시간이 지나면 꺼져요." },
				Guide = withFire({}),
			},
		},
		Reward = { { Id = "FryingPan", Count = 1 } },
	},
	{
		Title = "포만감과 요리", Icon = "🍳",
		Summary = "요리를 먹어 배를 채워요.",
		Shows = { "Hunger", "GearBar", "Stamina" }, -- 기력은 다음 임무에서 쓰므로 시작할 때부터 보이게
		Todo = "식용버섯 3개를 따서 모닥불에서 버섯볶음을 만들어 먹으세요.",
		Intro = "시간이 지나면 포만감이 줄고, 너무 배고프면 HP도 줄어요.\n요리하면 재료를 그냥 먹을 때보다 배가 훨씬 불러요. 후라이팬으로 버섯볶음을 만들어 보세요.",
		Steps = {
			{
				Text = "식용버섯 모으기", Hint = "표시를 따라가 식용버섯을 3개 따세요. 숲에서도 자라요.",
				Why = "가지고 온 음식은 곧 떨어져요. 섬에서 먹을 것을 직접 구할 줄 알아야 해요.",
				Terms = { "포만감: 배부른 정도예요. 10 아래면 HP가 계속 줄어요." },
				Guide = {},
			},
			{
				Text = "모닥불에서 버섯볶음 만들기", Hint = "타고 있는 모닥불 옆에서 불을 누르고 '요리하기'를 고르세요. 불이 꺼졌으면 나무토막 2개로 다시 피우세요.",
				Why = "같은 재료도 요리하면 배가 더 불러요. 재료를 아끼면 더 오래 버틸 수 있어요.",
				Terms = { "요리: 불 옆에서 재료를 섞어 만들어요. 실패하지 않아요.", "후라이팬: 버섯볶음에 필요한 도구예요. 써도 없어지지 않아요." },
				Guide = withFire({
					{ Target = "Recipe:MushroomStirFry", Text = "버섯볶음의 '만들기'를 누르세요" },
					{ Target = "Tab:Cook", IsAbove = true, Text = "요리 탭을 누르세요" },
					{ Target = "Fire:Recipes", Text = "'요리하기'를 누르세요" },
				}),
			},
			{
				Text = "버섯볶음 먹기", Hint = "가방의 버섯볶음을 오른쪽 클릭하고 '먹기'를 고르세요.", Touch = "가방의 버섯볶음을 누르고 '먹기'를 고르세요.",
				Why = "배고프면 기력이 두 배로 빨리 줄어요. 배고픔 표시가 나오기 전에 먹는 것이 좋아요.",
				Terms = { "배고픔: 포만감이 20 아래인 상태예요. 화면 왼쪽 아래에 표시돼요." },
				Guide = {
					CLOSE_CRAFT,
					{ Target = "Menu:EatSlot:MushroomStirFry", Text = "'먹기'를 누르세요" },
					{ Target = "Bag:MushroomStirFry", Text = "버섯볶음을 오른쪽 클릭하세요", Touch = "버섯볶음을 누르세요" },
					openBag("MushroomStirFry"),
				},
			},
		},
		Reward = { { Id = "Axe", Count = 1 } },
	},
	{
		Title = "기력", Icon = "⚡",
		Summary = "나무를 베고, 쉬면서 기력을 채워요.",
		Todo = "나무토막은 나무를 직접 베어서 구할 수도 있어요. 도끼로 나무를 베어 모닥불에 나무토막을 넣고, 불 앞에서 쉬세요.",
		Intro = "나무토막은 나무를 직접 베어서 구할 수도 있어요. 하지만 걷거나 일하면 기력이 줄고, 20 아래로 내려가면 점점 느려져요.\n침대나 불 앞, 의자에서 쉬면 다시 차요. 침대와 불 앞이 가장 빨라요.",
		Steps = {
			{
				Text = "도끼로 나무 베기", Hint = "숫자 키로 도끼를 들고, 나무 앞에서 쓰러질 때까지 클릭하세요.", Touch = "장비 칸을 눌러 도끼를 들고, 나무 앞에서 쓰러질 때까지 화면을 누르세요.",
				Why = "떨어진 나무토막만으로는 모자라요. 나무를 베면 나무토막과 나뭇가지를 한 번에 많이 얻어요.",
				Terms = { "기력: 걷고 일할 때 쓰는 힘이에요. 20 아래면 느려져요.", "내구도: 도구의 수명이에요. 쓸 때마다 줄고 0이 되면 부서져요." },
				Guide = withGear("Axe", { Key = "🖱️", Held = "Axe", Text = "나무 앞에서 쓰러질 때까지 클릭하세요", Touch = "나무 앞에서 쓰러질 때까지 화면을 누르세요" }),
			},
			{
				Text = "모닥불에 나무토막 넣기", Hint = "쓰러진 나무에서 나온 나무토막을 줍고, 모닥불을 눌러 '나무토막 추가'를 고르세요. 불이 꺼졌으면 다시 피우세요.",
				Why = "불은 나무토막이 다 타면 꺼져요. 어두워지기 전에 넉넉히 넣어 두세요.",
				Terms = { "성냥: 바람에 꺼진 불을 다시 붙여요. 1갑으로 8번 쓸 수 있어요." },
				Guide = withFire({ { Target = "Fire:Wood", Text = "'나무토막 추가'를 누르세요" } }),
			},
			{
				Text = "모닥불 앞에서 쉬기", Hint = "나무를 하면서 기력이 감소했어요. 타고 있는 모닥불을 누르고 '앉아서 쉬기'를 고르세요. 불이 꺼졌으면 나무토막 2개로 다시 피우세요.",
				Why = "지친 채로는 동물에게서 도망칠 수 없어요. 일한 다음에는 꼭 쉬세요.",
				Terms = { "쉬기: 움직이면 바로 일어나요. 불 앞에서는 체온도 함께 올라요." },
				Guide = withFire({ { Target = "Fire:Rest", Text = "'앉아서 쉬기'를 누르세요" } }),
			},
		},
		Reward = { { Id = "Tonic", Count = 1 }, { Id = "DriedSinew", Count = 3 } }, -- 힘줄끈은 다음 임무의 활 재료
	},
	{
		Title = "활 만들기", Icon = "🏹",
		Summary = "재료를 모아 활과 화살을 만들어요.",
		Todo = "나뭇가지를 주워서 활을 만드세요.",
		Intro = "도구는 재료를 모아 직접 만들 수 있어요.\n활에는 나뭇가지 3개와 건조한 힘줄끈 3개, 화살에는 나뭇가지와 깃털이 필요해요. 깃털은 꿩을 잡아 얻어요.",
		Steps = {
			{
				Text = "나뭇가지 3개 줍기", Hint = "표시를 따라가 눈밭에 떨어진 나뭇가지를 주우세요. 활에는 나뭇가지 3개와 보상으로 받은 건조한 힘줄끈 3개가 들어가요.",
				Why = "활이 있으면 멀리서 안전하게 사냥할 수 있어요.",
				Terms = { "나뭇가지: 나무 밑에 떨어져 있어요. 나무를 베어도 나와요." },
				Guide = {},
			},
			{
				Text = "활 만들기", Hint = "K 키를 누르고 제작 탭에서 활을 만드세요.", Touch = "오른쪽 아래의 제작 버튼을 누르고 활을 만드세요.",
				Why = "도구는 쓰다 보면 부서져요. 만드는 방법을 알아 두면 언제든 다시 만들 수 있어요.",
				Terms = { "성공률: 제작에 성공할 확률이에요. 제작기술 레벨이 오르면 높아져요." },
				Guide = {
					{ Target = "Recipe:Bow", Without = { "Craft_Bow" }, Text = "활의 '만들기'를 누르세요" },
					CRAFT_TAB, CLOSE_BAG, OPEN_CRAFT,
				},
			},
			{
				Todo = "이제 돌로 꿩을 잡아 깃털을 얻고 화살을 만드세요.",
				Text = "화살의 재료 모으기", Hint = "돌을 줍고, 가방의 돌을 오른쪽 클릭해 '던지기'를 고른 다음 꿩을 겨누고 오른쪽 클릭하세요. H 키를 누른 채 겨눠도 돼요. 잡은 꿩을 확인하면 깃털이 있어요.", Touch = "돌을 주워 가방에서 누르고 '던지기'를 고르세요. 꿩을 바라보다가 표시가 초록색이 되면 '던지기' 버튼을 누르세요. 잡은 꿩을 확인하면 깃털이 있어요.",
				Why = "화살이 있어야 활을 쏠 수 있어요. 아직 화살이 없으니 돌을 던져 작은 동물을 잡아요.",
				Terms = { "깃털: 꿩에게서 나오는 화살 재료예요.", "화살: 나뭇가지 1개와 깃털 1개로 1개를 만들어요." },
				Guide = {
					{ Target = "TakeAll:Pheasant", Text = "'모두 획득'으로 깃털을 꺼내세요" },
					{ Target = "Throw", IsAbove = true, Text = "꿩에 맞춘 표시가 초록색이 되면 누르세요" },
					{ Key = "🖱️", Aiming = "Menu", Text = "꿩에 표시를 맞추고 오른쪽 클릭하세요" },
					{ Key = "H", Aiming = "Key", Text = "H 키를 누른 채 표시를 맞추고 오른쪽 클릭하세요" },
					{ Icon = "🪶", TargetName = "쓰러진 꿩", Text = "쓰러진 꿩에게 다가가 확인하세요" },
					{ Icon = "🐦", Has = "Stone", TargetName = "꿩", Farther = 45, Text = "꿩에게 조금 더 다가가세요" }, -- 돌이 닿는 거리(GameConfig.Throwing 의 Range)보다 조금 짧게
					{ Target = "Menu:Throw:Stone", TargetName = "꿩", Text = "'던지기'를 누르세요" },
					{ Target = "Bag:Stone", TargetName = "꿩", Text = "돌을 오른쪽 클릭하세요", Touch = "돌을 누르세요" },
					{ Target = "OpenBag", Has = "Stone", TargetName = "꿩", Text = "이 버튼을 눌러 가방을 여세요" },
				},
			},
			{
				Text = "화살 만들기", Hint = "K 키를 누르고 제작 탭에서 화살을 만드세요.", Touch = "오른쪽 아래의 제작 버튼을 누르고 화살을 만드세요.",
				Why = "화살은 쏠 때마다 하나씩 줄어요. 떨어지기 전에 미리 만들어 두세요.",
				Terms = { "제작: 모은 재료로 도구와 약을 만드는 일이에요." },
				Guide = {
					{ Target = "Recipe:Arrow", Without = { "Craft_Arrow" }, Text = "화살의 '만들기'를 누르세요" },
					CRAFT_TAB, CLOSE_BAG, OPEN_CRAFT,
				},
			},
		},
		Reward = {},
	},
	{
		Title = "토끼 사냥", Icon = "🐇",
		Summary = "활로 사냥해 고기를 구워 먹어요.",
		Todo = "활로 토끼를 잡아 얻은 고기를 모닥불에서 구우세요.",
		Intro = "고기는 배를 가장 많이 채워 줘요. 하지만 날로 먹으면 감염될 수 있으니 꼭 구워 드세요.\n활은 조용해서 동물이 놀라지 않아요. 가까이 가면 달아나요.",
		Steps = {
			{
				Text = "활로 토끼 잡기", Hint = "가방에서 활을 장착하고, 왼쪽 버튼을 누른 채 토끼에 표시를 맞춘 다음 오른쪽 클릭으로 쏘세요.", Touch = "가방에서 활을 장착하고, 화면을 눌러 겨눈 다음 '발사'를 누르세요.",
				Why = "버섯과 통조림은 금방 떨어져요. 사냥을 할 수 있으면 먹을 것이 끊기지 않아요.",
				Terms = { "장착: 장비를 1, 2, 3번 칸에 넣는 일이에요. 숫자 키로 손에 들어요.", "화살: 활을 쏠 때마다 하나씩 써요." },
				Guide = withGear("Bow", { Key = "🖱️", Held = "Bow", Text = "왼쪽 버튼을 누른 채 토끼에 표시를 맞추고, 오른쪽 클릭으로 쏘세요", Touch = "화면을 눌러 토끼를 겨누고 '발사'를 누르세요" }),
			},
			{
				Text = "토끼에게서 고기 얻기", Hint = "잡은 토끼에게 다가가 확인하고 날고기를 꺼내세요.",
				Why = "잡은 동물은 시간이 지나면 사라져요. 고기와 가죽을 바로 챙기세요.",
				Terms = { "날고기: 익히지 않은 고기예요. 그냥 먹으면 감염될 수 있어요." },
				Guide = { { Target = "TakeAll:Rabbit", Text = "'모두 획득'으로 고기를 꺼내세요" } },
			},
			{
				Text = "모닥불에서 고기 굽기", Hint = "타고 있는 모닥불을 누르고 '굽기'를 고르세요. 불이 꺼졌으면 나무토막 2개로 다시 피우세요.",
				Why = "구운 고기는 감염될 걱정이 없고 배도 더 불러요.",
				Terms = { "감염: 포만감이 빨리 줄어드는 병이에요. 항생제나 항생버섯으로 치료해요." },
				Guide = withFire({ { Target = "Fire:Cook", Text = "'굽기'를 누르세요" } }),
			},
		},
		Reward = { { Id = "Hammer", Count = 1 } },
	},
	{
		Title = "집 짓기", Icon = "🏠",
		Summary = "바닥을 하나 놓아 보고 다시 부숴요.",
		Warning = {
			Head = "⚠️ 늑대와 곰을 조심하세요!",
			Text = "늑대는 무리를 부르고, 곰은 아주 세게 돌진해요.",
			Hint = "가까이 가면 으르렁거리며 위협하다가 10초 뒤에 공격해요. 그사이에 물러나세요.\n늑대는 숲 근처, 곰은 동굴 근처에 있어요. 다치면 출혈이나 골절, 상처 감염이 생길 수 있어요.\n위험할 때 총을 쏘면 동물이 놀라 잠깐 달아나요.",
		},
		Shows = { "Build", "Market", "Members" },
		Todo = "나무토막을 모아 바닥을 하나 놓아 보고, 다시 부수세요.",
		Intro = "밤이 지날수록 더 추워져요. 망치를 들고 나무토막과 돌로 집을 지을 수 있어요.\n바닥을 깔고 벽과 문, 지붕으로 사방을 막으면 바람이 들어오지 않아요. 지금은 바닥 하나로 연습해요.",
		Steps = {
			{
				Text = "건축 재료 모으기", Hint = "나무토막을 모으세요. 도끼로 나무를 베면 한 번에 많이 얻어요.",
				Why = "하루가 지날 때마다 5도씩 추워져요. 옷과 모닥불만으로는 곧 버틸 수 없어요.",
				Terms = { "버틴 밤: 이 게임의 기록이에요. 최대한 많은 밤을 버티는 것이 목표예요." },
				Items = { "Axe", "Hammer" },
				Guide = {},
			},
			{
				Text = "바닥 1개 놓기", Hint = "망치를 들고 X 키를 눌러 나무 건축에서 바닥을 고르세요. 비행기에서 떨어진 평평한 곳이 좋아요.", Touch = "망치를 들고 건설 버튼을 눌러 나무 건축에서 바닥을 고르세요. 비행기에서 떨어진 평평한 곳이 좋아요.",
				Why = "벽과 지붕은 바닥이 있어야 세울 수 있어요. 바닥의 크기가 집의 크기가 돼요.",
				Terms = { "미리보기: 초록색이면 지을 수 있고, 빨간색이면 지을 수 없어요.", "방: 사방이 막힌 공간이에요. 나무집은 +5도, 모두 돌벽이면 +10도예요." },
				Items = { "Axe", "Hammer" },
				Guide = {
					{ Key = "🖱️", Sees = "Selected:Floor", NoTarget = true, Text = "초록색 자리를 클릭해서 바닥을 놓으세요", Touch = "초록색 자리에서 '하기' 버튼을 누르세요" },
					{ Target = "Build:Floor", IsAbove = true, Text = "바닥을 고르세요" },
					WOOD_PAGE, BACK_PAGE, CLOSE_BAG, OPEN_BUILD,
				},
			},
			{
				Text = "바닥 부수기", Hint = "망치를 들고 X 키를 눌러 철거를 고른 다음, 놓은 바닥을 클릭하세요.", Touch = "망치를 들고 건설 버튼을 눌러 철거를 고른 다음, 놓은 바닥을 바라보고 '하기' 버튼을 누르세요.",
				Why = "잘못 놓았거나 필요 없어진 것은 부수고 다시 지을 수 있어요.",
				Terms = { "철거: 지은 것을 부수는 일이에요. 쓴 재료의 3분의 2를 돌려받아요." },
				Items = { "Axe", "Hammer" },
				Guide = {
					{ Key = "🖱️", Sees = "Selected:Demolish", NoTarget = true, Text = "놓은 바닥을 클릭해서 부수세요", Touch = "놓은 바닥을 바라보고 '하기' 버튼을 누르세요" },
					{ Target = "Build:Demolish", NoTarget = true, IsAbove = true, Text = "철거를 고르세요" },
					CLOSE_BAG, OPEN_BUILD,
				},
			},
		},
		Reward = {},
		Ending = {
			Head = "🎉 튜토리얼을 모두 마쳤어요!",
			Text = "정말 잘했어요!\n구조될 때까지 꼭 살아남으세요. 응원할게요! 💪",
			Hint = "연습한 대로 바닥 위에 벽과 문, 지붕을 올리면 집이 돼요. 벽을 모두 돌벽으로 바꾸면 훨씬 따뜻해요(+10도).\n\n다음 게임부터는 시작할 때 나오는 패널에서 '바로 시작'을 눌러 튜토리얼을 건너뛸 수 있어요.",
		},
	},
}
