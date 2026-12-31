-- ReplicatedStorage -> ItemCatalog (ModuleScript)
-- 로컬 파일: src/replicated/ItemCatalog.luau
--
-- 게임의 모든 아이템 목록 (서버와 클라이언트가 함께 사용)
-- 여기에 한 줄 추가하면 가방에 담거나 가구에 넣고 꺼낼 수 있음
--   Id: 영어와 숫자만 사용
--   Stack: 한 칸에 겹칠 수 있는 개수
--   Weight: 한 개의 무게 (kg). 무거울수록 바닥에서 줍는 데 오래 걸림 (GameConfig.Pickup). 옷은 부피(Volume)로 계산
--   Hunger: 먹을 수 있음. 먹으면 채워지는 포만감 (베리는 자연지식 스킬만큼 더 채움)
--     같은 단계(날것, 구이, 요리)끼리 채소·농작물·베리 < 생선·해산물 < 육류 순서로 많이 채움
--   IsRaw: 날것이라 먹으면 확률로 감염 (코드 이름은 Parasite. 확률은 GameConfig.Parasite)
--   CooksTo: 타고 있는 불 옆에서 구우면 바뀌는 아이템. IsHeated: 굽는 것이 아니라 데우는 음식 (버튼과 알림의 글자만 다름)
--   FoodEnergy: 먹으면 포만감과 함께 회복하는 기력 (Energy 는 먹는 것이 아닌 아이템에만 씀)
--   Uses: 여러 번 나눠 쓰는 아이템의 설명 (음식이면 여러 번 나눠 먹고, Hunger 는 한 번에 채워지는 양). 남은 횟수는 내구도(Durability)로 저장
--   UseText: 가방의 오른쪽 클릭 메뉴에서 사용하기를 고를 수 있음 (하는 일은 MainGameServer 의 useItem)
--   Cures: 사용하면 낫는 부상 ("Fracture" 골절 / "Bleeding" 출혈 / "Infection" 상처 감염과 심각한 상처 / "Parasite" 날것을 먹고 걸린 감염)
--   Heal: 사용하면 회복하는 HP. 쓰는 데 걸리는 시간은 GameConfig.FirstAid. 바꾸면 UseText 의 숫자도 고칠 것
--   Energy: 사용하면 바로 회복하는 기력. 바꾸면 UseText 의 숫자도 고칠 것
--   Vitamin: 하나를 먹거나 쓰면 회복하는 비타민 (ScurvyService). 먹는 것이 아니면 UseText 의 숫자도 고칠 것. 날것과 말린 것에만 있고, 굽거나 요리한 음식에는 없음. IsMeat: 고기라서 먹으면 비타민이 줄어듦 (양은 GameConfig.Scurvy)
--   Effects: 먹으면 잠시 얻는 특수 효과 (FoodEffects). 보통 요리는 5~8%, 고급요리는 10~15%. EffectSeconds: 이어지는 시간 (초)
--   Teaches: 읽으면 배우는 고급요리의 제작법 Id. 읽으면 없어짐. Source: 얻는 곳 ("World" 판마다 섬의 보관함에 하나씩 / "Fishing" 낚시로 건져 올린 상자)
--   IsSewTool: 바느질도구. 가지고 있으면 옷을 수선할 때 재료가 절반만 들고(RecipeCatalog 의 GetRepairCost), 수선할 때마다 닳아 내구도가 0이 되면 없어짐
--   IsCookTool: 요리 도구. 가지고 있기만 하면 되고 요리해도 줄지 않음 (RecipeCatalog 의 Tool)
--   IsWaist: 허리나 등 칸에 차는 것. 능력치와 내구도가 없고 종류마다 하나만 찰 수 있음. BagSlots: 차고 있는 동안 늘어나는 가방 칸, IsHolster: 권총을 넣는 장비 칸(Gear4)이 생김
--   Salvage: 분해할 수 있음. { Id = 나오는 재료, Count = 하나에서 나오는 개수, Chance = 하나마다 재료가 나올 확률 (생략하면 항상) }. 겹치는 아이템은 칸에 든 것을 한꺼번에 분해함
--   Fresh: 시간이 지나면 상하는 음식의 종류 ("Meat" / "Fish" / "Dish". 날은 GameConfig.Spoil). 남은 내구도는 Durability 와 따로 저장 (Inventory 의 GetFreshness)
--   DriesTo: 건조대에 걸어 말리면 되는 아이템, DriesCount: 하나를 말려서 나오는 개수 (생략하면 1). 걸리는 날은 GameConfig.Drying
--   IsWet: 건조대에서 말려야 쓸 수 있는 재료
--   IsProp: 두 손으로 드는 창문과 가구. 가방에는 못 넣고 공용상자에만 들어감 (떼고 드는 것은 PropService)
--   BedTier: 침대의 등급 (1~5), BedWarmth: 누워 있는 동안 오르는 체감온도 (도). 침대 종류는 Id 가 "Bed" 로 시작하고, 1등급이 "Bed"
--   MainStat: 장착 아이템의 주 스탯 이름. 옷은 "Warmth"(방한), 손에 드는 장비는 "Attack"(공격력)
-- 옷은 ClothingCatalog, 손에 드는 장비는 GearCatalog 에 있고 여기서 뒤에 붙임

local ClothingCatalog = require(script.Parent:WaitForChild("ClothingCatalog"))
local GearCatalog = require(script.Parent:WaitForChild("GearCatalog"))

local items: { any } = {
	{ Id = "Wood", Name = "나무토막", Weight = 3, Icon = "🪵", Stack = 5, UseText = "불에 넣기" },
	{ Id = "Coal", Name = "석탄", Weight = 2, Icon = "⚫", Stack = 10, UseText = "불에 넣기" }, -- 동굴 바닥에서 주움. 나무토막보다 오래 타고 뜨거운 연료 (GameConfig.Fuels)
	{ Id = "Branch", Name = "나뭇가지", Weight = 1, Icon = "🎋", Stack = 10 }, -- 나무를 베거나 나무 아래에서 주움. 부목, 화살, 활의 재료
	{ Id = "Stone", Name = "돌", Weight = 4, Icon = "🪨", Stack = 10 }, -- 설원에서 주움. 돌벽과 벽난로의 재료이고, H 키로 던질 수 있음 (GameConfig.Throwing)
	{ Id = "Granite", Name = "화강암", Weight = 5, Icon = "🗿", Stack = 10 }, -- 화강암 덩어리를 곡괭이로 캐서 얻음 (GraniteService). 화강암 벽의 재료
	{ Id = "Soda", Name = "탄산음료", Weight = 0.5, Icon = "🥤", Stack = 1, Hunger = 15 },
	{ Id = "Snack", Name = "과자", Weight = 0.2, Icon = "🍪", Stack = 1, Hunger = 5, Durability = 4, Uses = "먹기" },
	{ Id = "Cracker", Name = "크래커", Weight = 0.2, Icon = "🍘", Stack = 1, Hunger = 13, Durability = 2, Uses = "먹기" },
	{ Id = "EnergyBar", Name = "에너지바", Weight = 0.1, Icon = "🍫", Stack = 1, Hunger = 35 },
	{ Id = "Cheese", Name = "치즈", Weight = 0.5, Icon = "🧀", Stack = 1, Hunger = 40 },
	{ Id = "CannedFood", Name = "통조림", Weight = 0.8, Icon = "🥫", Stack = 1, Hunger = 50 },
	-- 밀봉 보존식: 가볍거나, 나눠 먹거나, 불 옆에서 데우면 더 채워짐. 나올 비중은 GameConfig.FoodWeights
	{ Id = "TunaCan", Name = "참치캔", Weight = 0.3, Icon = "🍥", Stack = 1, Hunger = 35 },
	{ Id = "BeanCan", Name = "콩 통조림", Weight = 0.6, Icon = "🌰", Stack = 1, Hunger = 45, CooksTo = "HotBeans", IsHeated = true },
	{ Id = "FruitCan", Name = "과일 통조림", Weight = 0.6, Icon = "🍑", Stack = 1, Hunger = 30, FoodEnergy = 10 },
	{ Id = "HamCan", Name = "햄 통조림", Weight = 0.5, Icon = "🐷", Stack = 1, Hunger = 55, CooksTo = "HotHam", IsHeated = true },
	{ Id = "Jerky", Name = "진공포장 육포", Weight = 0.1, Icon = "🥓", Stack = 1, Hunger = 25, Vitamin = 5 },
	{ Id = "Hardtack", Name = "건빵", Weight = 0.3, Icon = "🧇", Stack = 1, Hunger = 15, Durability = 3, Uses = "먹기" },
	{ Id = "JamJar", Name = "딸기잼 병", Weight = 0.5, Icon = "🍓", Stack = 1, Hunger = 12, Durability = 4, Uses = "먹기" },
	{ Id = "PeanutButter", Name = "땅콩버터 병", Weight = 0.5, Icon = "🥜", Stack = 1, Hunger = 20, Durability = 3, Uses = "먹기" },
	{ Id = "RetortStew", Name = "레토르트 스튜", Weight = 0.4, Icon = "🛍️", Stack = 1, Hunger = 40, CooksTo = "HotStew", IsHeated = true },
	{ Id = "FieldRation", Name = "전투식량", Weight = 1, Icon = "🎖️", Stack = 1, Hunger = 50, Durability = 2, Uses = "먹기" }, -- 두 번 나눠 먹어 모두 100
	{ Id = "HotBeans", Name = "데운 콩 통조림", Weight = 0.6, Icon = "🌰", Stack = 1, Hunger = 65 },
	{ Id = "HotHam", Name = "데운 햄 통조림", Weight = 0.5, Icon = "🐷", Stack = 1, Hunger = 75 },
	{ Id = "HotStew", Name = "데운 레토르트 스튜", Weight = 0.4, Icon = "🍲", Stack = 1, Hunger = 70 },
	{ Id = "Meat", Name = "날고기", Weight = 2, Icon = "🥩", Stack = 3, DriesTo = "DriedMeat", Fresh = "Meat", Hunger = 50, IsRaw = true, CooksTo = "CookedMeat" },
	{ Id = "CookedMeat", Name = "구운 고기", Weight = 2, Icon = "🍖", Stack = 3, Fresh = "Meat", Hunger = 80, IsMeat = true },
	-- 건조대에서 말린 음식: 상하지 않음
	{ Id = "DriedMeat", Name = "말린 고기", Weight = 0.8, Icon = "🥓", Stack = 5, Hunger = 60, Vitamin = 5 },
	{ Id = "DriedFish", Name = "말린 생선", Weight = 0.2, Icon = "🐟", Stack = 10, Hunger = 25, Vitamin = 8 },
	{ Id = "Berry", Name = "베리", Weight = 0.1, Icon = "🫐", Stack = 5, Hunger = 5 },
	-- 밭에서 거두는 작물 (FieldService). 날로 먹으면 조금만 채워지고, 굽거나 요리하면 많이 채워짐
	{ Id = "Corn", Name = "옥수수", Weight = 0.4, Icon = "🌽", Stack = 5, Hunger = 8, CooksTo = "RoastedCorn" },
	{ Id = "Potato", Name = "감자", Weight = 0.3, Icon = "🥔", Stack = 5, Hunger = 5, CooksTo = "BakedPotato" },
	{ Id = "Carrot", Name = "당근", Weight = 0.2, Icon = "🥕", Stack = 5, Hunger = 8 },
	{ Id = "RoastedCorn", Name = "구운 옥수수", Weight = 0.4, Icon = "🌽", Stack = 5, Hunger = 16 },
	{ Id = "BakedPotato", Name = "구운 감자", Weight = 0.3, Icon = "🍠", Stack = 5, Hunger = 18 },
	-- 요리 (RecipeCatalog 의 Cook)
	{ Id = "Salad", Name = "베리 당근 샐러드", Weight = 0.5, Icon = "🥗", Stack = 2, Fresh = "Dish", Hunger = 40, Effects = { Stamina = 0.05 }, EffectSeconds = 180 },
	{ Id = "CornPorridge", Name = "옥수수죽", Weight = 0.8, Icon = "🥣", Stack = 2, Fresh = "Dish", Hunger = 55, Effects = { Hunger = 0.05 }, EffectSeconds = 180 },
	{ Id = "VegetableSoup", Name = "채소 수프", Weight = 0.8, Icon = "🍲", Stack = 2, Fresh = "Dish", Hunger = 55, Effects = { Warmth = 0.05 }, EffectSeconds = 180 },
	{ Id = "MeatStew", Name = "고기 스튜", Weight = 1.5, Icon = "🥘", Stack = 1, Fresh = "Dish", Hunger = 85, IsMeat = true, Durability = 2, Uses = "먹기", Effects = { Aim = 0.07 }, EffectSeconds = 180 }, -- 포만감은 100 이 최대라서, 두 번 나눠 먹게 해 모두 170
	-- 물고기 (FishingService). 어디서 무엇이 낚이는지는 GameConfig.Fishing. 날로 먹으면 감염 위험 (해초는 괜찮음)
	{ Id = "Smelt", Name = "빙어", Weight = 0.1, Icon = "🐟", Stack = 5, DriesTo = "DriedFish", Fresh = "Fish", Hunger = 12, Vitamin = 10, IsRaw = true, CooksTo = "GrilledFish" },
	{ Id = "Herring", Name = "청어", Weight = 0.4, Icon = "🐟", Stack = 5, DriesTo = "DriedFish", Fresh = "Fish", Hunger = 15, Vitamin = 10, IsRaw = true, CooksTo = "GrilledFish" },
	{ Id = "Trout", Name = "송어", Weight = 1.5, Icon = "🐠", Stack = 3, DriesTo = "DriedFish", DriesCount = 2, Fresh = "Fish", Hunger = 28, Vitamin = 10, IsRaw = true, CooksTo = "GrilledBigFish" },
	{ Id = "Cod", Name = "대구", Weight = 2, Icon = "🐠", Stack = 3, DriesTo = "DriedFish", DriesCount = 2, Fresh = "Fish", Hunger = 28, Vitamin = 10, IsRaw = true, CooksTo = "GrilledBigFish" },
	{ Id = "Crucian", Name = "붕어", Weight = 0.4, Icon = "🐟", Stack = 5, DriesTo = "DriedFish", Fresh = "Fish", Hunger = 15, Vitamin = 10, IsRaw = true, CooksTo = "GrilledFish" },
	{ Id = "Carp", Name = "잉어", Weight = 2, Icon = "🎏", Stack = 3, DriesTo = "DriedFish", DriesCount = 2, Fresh = "Fish", Hunger = 28, Vitamin = 10, IsRaw = true, CooksTo = "GrilledBigFish" },
	{ Id = "Eel", Name = "민물장어", Weight = 1, Icon = "🐍", Stack = 3, DriesTo = "DriedFish", DriesCount = 2, Fresh = "Fish", Hunger = 25, Vitamin = 10, IsRaw = true, CooksTo = "GrilledEel" },
	{ Id = "Octopus", Name = "문어", Weight = 2, Icon = "🐙", Stack = 3, DriesTo = "DriedFish", DriesCount = 2, Fresh = "Fish", Hunger = 25, Vitamin = 10, IsRaw = true, CooksTo = "GrilledOctopus" },
	{ Id = "Lobster", Name = "바닷가재", Weight = 1, Icon = "🦞", Stack = 3, DriesTo = "DriedFish", DriesCount = 2, Fresh = "Fish", Hunger = 25, Vitamin = 10, IsRaw = true, CooksTo = "GrilledLobster" },
	{ Id = "Yellowtail", Name = "방어", Weight = 3, Icon = "🐠", Stack = 3, DriesTo = "DriedFish", DriesCount = 2, Fresh = "Fish", Hunger = 28, Vitamin = 10, IsRaw = true, CooksTo = "GrilledBigFish" },
	{ Id = "Tuna", Name = "다랑어", Weight = 10, Icon = "🐟", Stack = 1, DriesTo = "DriedFish", DriesCount = 5, Fresh = "Fish", Hunger = 40, Vitamin = 10, IsRaw = true, CooksTo = "TunaSteak" },
	{ Id = "Marlin", Name = "청새치", Weight = 15, Icon = "🐟", Stack = 1, DriesTo = "DriedFish", DriesCount = 7, Fresh = "Fish", Hunger = 40, Vitamin = 10, IsRaw = true, CooksTo = "MarlinSteak" },
	{ Id = "ClamMeat", Name = "조갯살", Weight = 0.1, Icon = "🐚", Stack = 5, DriesTo = "DriedFish", Fresh = "Fish", Hunger = 10, Vitamin = 2, IsRaw = true, CooksTo = "GrilledClam" }, -- 바닷가의 조개를 확인하면 나옴 (GameConfig.Seaside)
	{ Id = "Seaweed", Name = "해초", Weight = 0.2, Icon = "🥬", Stack = 5, Hunger = 5, Vitamin = 5 },
	{ Id = "GrilledFish", Name = "생선구이", Weight = 0.3, Icon = "🍢", Stack = 5, Fresh = "Fish", Hunger = 28 },
	{ Id = "GrilledBigFish", Name = "큰 생선구이", Weight = 1.5, Icon = "🍣", Stack = 3, Fresh = "Fish", Hunger = 45 },
	{ Id = "GrilledEel", Name = "장어구이", Weight = 1, Icon = "🍱", Stack = 3, Fresh = "Fish", Hunger = 50 },
	{ Id = "GrilledOctopus", Name = "문어구이", Weight = 1.5, Icon = "🍡", Stack = 3, Fresh = "Fish", Hunger = 45 },
	{ Id = "GrilledClam", Name = "조개구이", Weight = 0.1, Icon = "🐚", Stack = 5, Fresh = "Fish", Hunger = 22 },
	{ Id = "GrilledLobster", Name = "바닷가재구이", Weight = 1, Icon = "🍤", Stack = 3, Fresh = "Fish", Hunger = 48 },
	{ Id = "TunaSteak", Name = "다랑어 스테이크", Weight = 6, Icon = "🍣", Stack = 1, Fresh = "Fish", Hunger = 50, Durability = 3, Uses = "먹기" }, -- 세 번 나눠 먹어 모두 150
	{ Id = "MarlinSteak", Name = "청새치 스테이크", Weight = 8, Icon = "🍢", Stack = 1, Fresh = "Fish", Hunger = 50, Durability = 4, Uses = "먹기" }, -- 네 번 나눠 먹어 모두 200
	{ Id = "TroutSoup", Name = "송어 수프", Weight = 1, Icon = "🍜", Stack = 2, Fresh = "Dish", Hunger = 80, Effects = { Fishing = 0.05 }, EffectSeconds = 180 },
	{ Id = "CodStew", Name = "대구탕", Weight = 1.5, Icon = "🫕", Stack = 1, Fresh = "Dish", Hunger = 60, Durability = 2, Uses = "먹기", Effects = { Warmth = 0.07 }, EffectSeconds = 180 }, -- 두 번 나눠 먹어 모두 120
	{ Id = "CarpStew", Name = "잉어 조림", Weight = 1.5, Icon = "🍚", Stack = 2, Fresh = "Dish", Hunger = 75, Effects = { Hunger = 0.07 }, EffectSeconds = 180 },
	{ Id = "EelStew", Name = "장어탕", Weight = 1.5, Icon = "🍲", Stack = 1, Fresh = "Dish", Hunger = 65, Durability = 2, Uses = "먹기", Effects = { Stamina = 0.08 }, EffectSeconds = 180 }, -- 두 번 나눠 먹어 모두 130
	{ Id = "SeaweedSoup", Name = "해초국", Weight = 0.8, Icon = "🍵", Stack = 2, Fresh = "Dish", Hunger = 45, Effects = { Fishing = 0.06 }, EffectSeconds = 180 },
	{ Id = "OctopusSalad", Name = "문어 해초무침", Weight = 1.5, Icon = "🥡", Stack = 2, Fresh = "Dish", Hunger = 75, Effects = { Aim = 0.06 }, EffectSeconds = 180 },
	{ Id = "LobsterStew", Name = "바닷가재 스튜", Weight = 1.5, Icon = "🍛", Stack = 1, Fresh = "Dish", Hunger = 65, Durability = 2, Uses = "먹기", Effects = { Fishing = 0.08 }, EffectSeconds = 180 }, -- 두 번 나눠 먹어 모두 130
	{ Id = "Bait", Name = "고기 미끼", Weight = 0.05, Icon = "🥓", Stack = 10, IsBait = true }, -- 있으면 입질이 빨리 옴
	{ Id = "FancyBait", Name = "화려한 미끼", Weight = 0.05, Icon = "✨", Stack = 10, IsBait = true, FishingBonus = 2 }, -- FishingBonus: 달고 있는 동안 낚시기술에 더하는 레벨. Robux 로 삼. 가방에 들어가지 않고 BaitService 가 따로 세어 저장함
	{ Id = "Shrimp", Name = "민물새우", Weight = 0.05, Icon = "🦐", Stack = 10, IsBait = true }, -- 바다낚시용 미끼. 큰 물고기가 잘 낚임 (GameConfig.Fishing.Shrimp)
	{ Id = "EdibleMushroom", Name = "식용버섯", Weight = 0.2, Icon = "🍄", Stack = 5, Hunger = 5 }, -- 나무숲에서 채집. 버섯볶음의 재료
	{ Id = "MushroomStirFry", Name = "버섯볶음", Weight = 0.6, Icon = "🥘", Stack = 2, Fresh = "Dish", Hunger = 45, Effects = { Stamina = 0.05 }, EffectSeconds = 180 },
	{ Id = "FryingPan", Name = "후라이팬", Weight = 1.5, Icon = "🍳", Stack = 1, IsCookTool = true }, -- 볶음 요리에 필요
	{ Id = "Pot", Name = "냄비", Weight = 2, Icon = "🫕", Stack = 1, IsCookTool = true }, -- 국물 요리에 필요
	{ Id = "SewingKit", Name = "바느질도구", Weight = 0.3, Icon = "🪡", Stack = 1, Durability = 100, IsSewTool = true }, -- 옷을 수선할 때 재료가 절반만 듦. 쓸 때마다 닳음 (SkillCatalog 의 GetSewToolWear)
	-- 고급요리: 조리법을 읽어서 배워야 만들 수 있음
	{ Id = "HunterStew", Name = "사냥꾼 전골", Weight = 2, Icon = "🍲", Stack = 1, Fresh = "Dish", Hunger = 90, IsMeat = true, Durability = 2, Uses = "먹기", Effects = { Aim = 0.12 }, EffectSeconds = 300 },
	{ Id = "MushroomCream", Name = "버섯 크림수프", Weight = 1, Icon = "🥣", Stack = 2, Fresh = "Dish", Hunger = 85, Effects = { Warmth = 0.12 }, EffectSeconds = 300 },
	{ Id = "CheesePotato", Name = "치즈 감자볶음", Weight = 1, Icon = "🧀", Stack = 2, Fresh = "Dish", Hunger = 85, Effects = { Hunger = 0.12 }, EffectSeconds = 300 },
	{ Id = "BerrySteak", Name = "베리 소스 스테이크", Weight = 1.5, Icon = "🥩", Stack = 2, Fresh = "Dish", Hunger = 95, IsMeat = true, Effects = { Stamina = 0.12 }, EffectSeconds = 300 },
	{ Id = "GinsengSoup", Name = "산삼 고기탕", Weight = 1.5, Icon = "🍵", Stack = 2, Fresh = "Dish", Hunger = 95, IsMeat = true, Effects = { Stamina = 0.1, Warmth = 0.1 }, EffectSeconds = 300 },
	{ Id = "CornChowder", Name = "옥수수 차우더", Weight = 1, Icon = "🌽", Stack = 2, Fresh = "Dish", Hunger = 85, Effects = { Fishing = 0.12 }, EffectSeconds = 300 },
	{ Id = "SeafoodHotpot", Name = "해물탕", Weight = 2, Icon = "🦀", Stack = 1, Fresh = "Dish", Hunger = 90, Durability = 2, Uses = "먹기", Effects = { Warmth = 0.15, Hunger = 0.1 }, EffectSeconds = 300 },
	{ Id = "ShrimpStirFry", Name = "새우 볶음", Weight = 1, Icon = "🍤", Stack = 2, Fresh = "Dish", Hunger = 85, Effects = { Fishing = 0.15 }, EffectSeconds = 300 },
	{ Id = "TunaStew", Name = "다랑어 조림", Weight = 4, Icon = "🍛", Stack = 1, Fresh = "Dish", Hunger = 80, Durability = 3, Uses = "먹기", Effects = { Stamina = 0.15 }, EffectSeconds = 300 },
	{ Id = "YellowtailStirFry", Name = "방어 버섯볶음", Weight = 1.5, Icon = "🍱", Stack = 2, Fresh = "Dish", Hunger = 95, Effects = { Hunger = 0.15 }, EffectSeconds = 300 },
	{ Id = "SpicyEel", Name = "장어 양념볶음", Weight = 1.5, Icon = "🍢", Stack = 2, Fresh = "Dish", Hunger = 95, Effects = { Aim = 0.15 }, EffectSeconds = 300 },
	{ Id = "MarlinFeast", Name = "청새치 만찬", Weight = 6, Icon = "🍽️", Stack = 1, Fresh = "Dish", Hunger = 80, Durability = 4, Uses = "먹기", Effects = { Fishing = 0.14, Aim = 0.14 }, EffectSeconds = 300 },
	-- 고급요리의 조리법
	{ Id = "RecipeHunterStew", Name = "조리법: 사냥꾼 전골", Weight = 0.1, Icon = "📜", Stack = 1, UseText = "읽기", Teaches = "HunterStew", Source = "World" },
	{ Id = "RecipeMushroomCream", Name = "조리법: 버섯 크림수프", Weight = 0.1, Icon = "📜", Stack = 1, UseText = "읽기", Teaches = "MushroomCream", Source = "World" },
	{ Id = "RecipeCheesePotato", Name = "조리법: 치즈 감자볶음", Weight = 0.1, Icon = "📜", Stack = 1, UseText = "읽기", Teaches = "CheesePotato", Source = "World" },
	{ Id = "RecipeBerrySteak", Name = "조리법: 베리 소스 스테이크", Weight = 0.1, Icon = "📜", Stack = 1, UseText = "읽기", Teaches = "BerrySteak", Source = "World" },
	{ Id = "RecipeGinsengSoup", Name = "조리법: 산삼 고기탕", Weight = 0.1, Icon = "📜", Stack = 1, UseText = "읽기", Teaches = "GinsengSoup", Source = "World" },
	{ Id = "RecipeCornChowder", Name = "조리법: 옥수수 차우더", Weight = 0.1, Icon = "📜", Stack = 1, UseText = "읽기", Teaches = "CornChowder", Source = "World" },
	{ Id = "RecipeSeafoodHotpot", Name = "조리법: 해물탕", Weight = 0.1, Icon = "🍾", Stack = 1, UseText = "읽기", Teaches = "SeafoodHotpot", Source = "Fishing" },
	{ Id = "RecipeShrimpStirFry", Name = "조리법: 새우 볶음", Weight = 0.1, Icon = "🍾", Stack = 1, UseText = "읽기", Teaches = "ShrimpStirFry", Source = "Fishing" },
	{ Id = "RecipeTunaStew", Name = "조리법: 다랑어 조림", Weight = 0.1, Icon = "🍾", Stack = 1, UseText = "읽기", Teaches = "TunaStew", Source = "Fishing" },
	{ Id = "RecipeYellowtailStirFry", Name = "조리법: 방어 버섯볶음", Weight = 0.1, Icon = "🍾", Stack = 1, UseText = "읽기", Teaches = "YellowtailStirFry", Source = "Fishing" },
	{ Id = "RecipeSpicyEel", Name = "조리법: 장어 양념볶음", Weight = 0.1, Icon = "🍾", Stack = 1, UseText = "읽기", Teaches = "SpicyEel", Source = "Fishing" },
	{ Id = "RecipeMarlinFeast", Name = "조리법: 청새치 만찬", Weight = 0.1, Icon = "🍾", Stack = 1, UseText = "읽기", Teaches = "MarlinFeast", Source = "Fishing" },
	{ Id = "Hide", Name = "가죽", Weight = 1.5, Icon = "🟫", Stack = 5, DriesTo = "DriedHide" },
	{ Id = "Sinew", Name = "힘줄", Weight = 0.2, Icon = "〰️", Stack = 10, DriesTo = "DriedSinew", IsWet = true }, -- 사슴과 순록에게서 얻음. 건조대에 걸어 말림 (DryingService)
	{ Id = "DriedSinew", Name = "건조한 힘줄끈", Weight = 0.1, Icon = "🪢", Stack = 10 }, -- 활과 낚싯대의 재료
	{ Id = "DriedHide", Name = "말린 가죽", Weight = 1, Icon = "🟤", Stack = 5 }, -- 수제 가죽 옷과 가죽 가방의 재료
	-- 전설의 동물의 특수 가죽 (GameConfig.Legends). 모양은 가죽과 같고 색은 ItemLooks 의 RECOLORED
	{ Id = "YetiHide", Name = "예티 가죽", Weight = 2, Icon = "❄️", Stack = 5 },
	{ Id = "PolarBearHide", Name = "백곰 가죽", Weight = 2, Icon = "🐻‍❄️", Stack = 5 },
	{ Id = "RainbowWolfHide", Name = "무지개 늑대 가죽", Weight = 1.5, Icon = "🌈", Stack = 5 },
	{ Id = "RedNoseHide", Name = "루돌프 가죽", Weight = 1.5, Icon = "🦌", Stack = 5 },
	{ Id = "Feather", Name = "깃털", Weight = 0.1, Icon = "🪶", Stack = 10 },
	{ Id = "Match", Name = "성냥", Weight = 0.1, Icon = "🧨", Stack = 1, Durability = 8, Uses = "불 붙이기", UseText = "불 붙이기" },
	{ Id = "Cloth", Name = "천", Weight = 0.3, Icon = "🧶", Stack = 5, UseText = "출혈 치료", Cures = "Bleeding" },
	{ Id = "Bandage", Name = "붕대", Weight = 0.1, Icon = "🩹", Stack = 5, UseText = "출혈 치료", Cures = "Bleeding" },
	{ Id = "Splint", Name = "부목", Weight = 0.8, Icon = "🥢", Stack = 3, UseText = "골절 치료", Cures = "Fracture" },
	{ Id = "Disinfectant", Name = "소독약", Weight = 0.4, Icon = "🧴", Stack = 3, UseText = "상처 감염 치료", Cures = "Infection" },
	{ Id = "Moss", Name = "소독이끼", Weight = 0.2, Icon = "🌿", Stack = 5, UseText = "상처 감염 치료", Cures = "Infection" }, -- 동굴에서만 채집
	{ Id = "Antibiotic", Name = "항생제", Weight = 0.1, Icon = "💊", Stack = 3, UseText = "감염 치료", Cures = "Parasite" },
	{ Id = "Mushroom", Name = "항생버섯", Weight = 0.2, Icon = "🍄", Stack = 5, UseText = "감염 치료", Cures = "Parasite" }, -- 나무숲에서 채집
	{ Id = "FirstAidKit", Name = "구급상자", Weight = 1, Icon = "⛑️", Stack = 1, UseText = "HP 50 회복", Heal = 50 }, -- 보관함에서 드물게 나오거나 약초로 만듦
	{ Id = "Tonic", Name = "피로회복제", Weight = 0.2, Icon = "🧪", Stack = 3, UseText = "기력 50 회복", Energy = 50 }, -- 기력 임무의 보상이거나 약초로 만듦
	-- 약의 재료가 되는 약초 (GameConfig.Herbs). 나무숲에서 채집
	{ Id = "Yarrow", Name = "지혈초", Weight = 0.1, Icon = "🌼", Stack = 10 },
	{ Id = "Vine", Name = "질긴 덩굴", Weight = 0.3, Icon = "🌱", Stack = 10 }, -- 천 대신 묶는 데 씀
	{ Id = "Resin", Name = "송진", Weight = 0.2, Icon = "🟠", Stack = 10 },
	{ Id = "Ginseng", Name = "산삼", Weight = 0.2, Icon = "🫚", Stack = 5 }, -- 드묾
	-- 만들지 않고 바로 써서 치료하는 약초 (GameConfig.Herbs). 나무숲에서 채집
	{ Id = "Mugwort", Name = "쑥", Weight = 0.1, Icon = "🍃", Stack = 5, UseText = "출혈 치료", Cures = "Bleeding" },
	{ Id = "Fishwort", Name = "어성초", Weight = 0.1, Icon = "☘️", Stack = 5, UseText = "상처 감염 치료", Cures = "Infection" },
	{ Id = "Comfrey", Name = "접골초", Weight = 0.2, Icon = "🪻", Stack = 3, UseText = "골절 치료", Cures = "Fracture" }, -- 조금 드묾
	-- 비타민을 회복해 괴혈병을 막고 치료함 (ScurvyService)
	{ Id = "ScurvyGrass", Name = "괴혈초", Weight = 0.1, Icon = "🍀", Stack = 5, UseText = "비타민 15 회복", Vitamin = 15 }, -- 마른풀밭에서만 채집 (GameConfig.Fields.Herb)
	{ Id = "VitaminCapsule", Name = "비타민캡슐", Weight = 0.1, Icon = "🍊", Stack = 3, UseText = "비타민 30 회복", Vitamin = 30 }, -- 보관함에서 나옴
	-- 허리에 차는 것
	{ Id = "WaistBag", Name = "작은 가방", Weight = 1, Icon = "👝", Stack = 1, Slots = { "Waist1", "Waist2" }, IsWaist = true, BagSlots = 5 },
	{ Id = "LeatherPack", Name = "가죽 가방", Weight = 2, Icon = "🎒", Stack = 1, Slots = { "Back" }, IsWaist = true, BagSlots = 10 }, -- 말린 가죽으로 만들어 등에 멤
	{ Id = "Holster", Name = "권총 홀스터", Weight = 0.8, Icon = "🔫", Stack = 1, Slots = { "Waist1", "Waist2" }, IsWaist = true, IsHolster = true },
	{ Id = "CrystalShard", Name = "수정 조각", Weight = 1, Icon = "💎", Stack = 10 }, -- 동굴의 수정 광석을 곡괭이나 망치로 깨서 얻음. 벽 조명의 재료
	{ Id = "WallLamp", Name = "벽 조명", Weight = 1.5, Icon = "💡", Stack = 5 }, -- 제작으로 만들고, 건축 메뉴에서 지은 집의 벽에 설치함 (BuildCatalog)
	{ Id = "Scrap", Name = "고철", Weight = 2, Icon = "⚙️", Stack = 5 },
	{ Id = "Arrow", Name = "화살", Weight = 0.1, Icon = "➵", Stack = 10 }, -- 빗맞은 것은 바닥에 떨어져 다시 주울 수 있음
	{ Id = "BrokenArrow", Name = "부러진 화살", Weight = 0.1, Icon = "🪃", Stack = 10, Salvage = { Id = "Feather", Count = 1, Chance = 0.5 } }, -- 쏜 뒤 부러진 화살. 쏠 수 없음 (확률은 SkillCatalog 의 GetArrowBreakChance)
	{ Id = "Bullet", Name = "탄약", Weight = 0.05, Icon = "🔸", Stack = 20 }, -- 소총과 권총이 함께 씀
	{ Id = "Window", Name = "창문", Icon = "🪟", Stack = 1, IsProp = true }, -- 창문 달린 벽의 재료
	{ Id = "Table", Name = "테이블", Icon = "🍽️", Stack = 1, IsProp = true },
	{ Id = "Chair", Name = "의자", Icon = "🪑", Stack = 1, IsProp = true },
	-- 침대: 누워서 쉬면 기력이 차고 등급만큼 덜 추움 (StaminaService). 어떤 등급이 놓일지는 GameConfig.Beds
	{ Id = "Bed", Name = "침대", Icon = "🛏️", Stack = 1, IsProp = true, BedTier = 1, BedWarmth = 2 },
	{ Id = "Bed2", Name = "솜 침대", Icon = "🛏️", Stack = 1, IsProp = true, BedTier = 2, BedWarmth = 4 },
	{ Id = "Bed3", Name = "양털 침대", Icon = "🛏️", Stack = 1, IsProp = true, BedTier = 3, BedWarmth = 6 },
	{ Id = "Bed4", Name = "모피 침대", Icon = "🛏️", Stack = 1, IsProp = true, BedTier = 4, BedWarmth = 8 },
	{ Id = "Bed5", Name = "극지 침대", Icon = "🛏️", Stack = 1, IsProp = true, BedTier = 5, BedWarmth = 10 },
	{ Id = "Cabinet", Name = "캐비닛", Icon = "🗄️", Stack = 1, IsProp = true },
	{ Id = "Drawers", Name = "서랍장", Icon = "🗃️", Stack = 1, IsProp = true },
	{ Id = "Chest", Name = "상자", Icon = "🧰", Stack = 1, IsProp = true },
	{ Id = "DryingRack", Name = "건조대", Icon = "🎋", Stack = 1, IsProp = true }, -- 제작으로 만듦
}
for _, clothing in ClothingCatalog do
	clothing.Weight = clothing.Volume * 0.5
	table.insert(items, clothing)
end
for _, gear in GearCatalog do
	table.insert(items, gear)
end
return items
