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
--   CooksTo: 타고 있는 불 옆에서 구우면 바뀌는 아이템
--   Uses: 여러 번 나눠 쓰는 아이템의 설명 (음식이면 여러 번 나눠 먹고, Hunger 는 한 번에 채워지는 양). 남은 횟수는 내구도(Durability)로 저장
--   UseText: 가방의 오른쪽 클릭 메뉴에서 사용하기를 고를 수 있음 (하는 일은 MainGameServer 의 useItem)
--   Cures: 사용하면 낫는 부상 ("Fracture" 골절 / "Bleeding" 출혈 / "Infection" 상처 감염과 심각한 상처 / "Parasite" 날것을 먹고 걸린 감염)
--   Heal: 사용하면 회복하는 HP. 쓰는 데 걸리는 시간은 GameConfig.FirstAid. 바꾸면 UseText 의 숫자도 고칠 것
--   Salvage: 분해할 수 있음. { Id = 나오는 재료, Count = 개수 }
--   IsProp: 두 손으로 드는 창문과 가구. 가방에는 못 넣고 공용상자에만 들어감 (떼고 드는 것은 PropService)
--   BedTier: 침대의 등급 (1~5), BedWarmth: 누워 있는 동안 오르는 체감온도 (도). 침대 종류는 Id 가 "Bed" 로 시작하고, 1등급이 "Bed"
--   MainStat: 장착 아이템의 주 스탯 이름. 옷은 "Warmth"(방한), 손에 드는 장비는 "Attack"(공격력)
-- 옷은 ClothingCatalog, 손에 드는 장비는 GearCatalog 에 있고 여기서 뒤에 붙임

local ClothingCatalog = require(script.Parent:WaitForChild("ClothingCatalog"))
local GearCatalog = require(script.Parent:WaitForChild("GearCatalog"))

local items: { any } = {
	{ Id = "Wood", Name = "땔감", Weight = 3, Icon = "🪵", Stack = 5, UseText = "불에 넣기" },
	{ Id = "Branch", Name = "나뭇가지", Weight = 1, Icon = "🎋", Stack = 10 }, -- 나무를 베거나 나무 아래에서 주움. 부목, 화살, 활의 재료
	{ Id = "Stone", Name = "돌", Weight = 4, Icon = "🪨", Stack = 10 }, -- 설원에서 주움. 돌벽과 벽난로의 재료이고, H 키로 던질 수 있음 (GameConfig.Throwing)
	{ Id = "Soda", Name = "탄산음료", Weight = 0.5, Icon = "🥤", Stack = 1, Hunger = 15 },
	{ Id = "Snack", Name = "과자", Weight = 0.2, Icon = "🍪", Stack = 1, Hunger = 5, Durability = 4, Uses = "먹기" },
	{ Id = "Cracker", Name = "크래커", Weight = 0.2, Icon = "🍘", Stack = 1, Hunger = 13, Durability = 2, Uses = "먹기" },
	{ Id = "EnergyBar", Name = "에너지바", Weight = 0.1, Icon = "🍫", Stack = 1, Hunger = 35 },
	{ Id = "Cheese", Name = "치즈", Weight = 0.5, Icon = "🧀", Stack = 1, Hunger = 40 },
	{ Id = "CannedFood", Name = "통조림", Weight = 0.8, Icon = "🥫", Stack = 1, Hunger = 50 },
	{ Id = "Meat", Name = "날고기", Weight = 2, Icon = "🥩", Stack = 3, Hunger = 50, IsRaw = true, CooksTo = "CookedMeat" },
	{ Id = "CookedMeat", Name = "구운 고기", Weight = 2, Icon = "🍖", Stack = 3, Hunger = 80 },
	{ Id = "Berry", Name = "베리", Weight = 0.1, Icon = "🫐", Stack = 5, Hunger = 5 },
	-- 밭에서 거두는 작물 (FieldService). 날로 먹으면 조금만 채워지고, 굽거나 요리하면 많이 채워짐
	{ Id = "Corn", Name = "옥수수", Weight = 0.4, Icon = "🌽", Stack = 5, Hunger = 8, CooksTo = "RoastedCorn" },
	{ Id = "Potato", Name = "감자", Weight = 0.3, Icon = "🥔", Stack = 5, Hunger = 5, CooksTo = "BakedPotato" },
	{ Id = "Carrot", Name = "당근", Weight = 0.2, Icon = "🥕", Stack = 5, Hunger = 8 },
	{ Id = "RoastedCorn", Name = "구운 옥수수", Weight = 0.4, Icon = "🌽", Stack = 5, Hunger = 16 },
	{ Id = "BakedPotato", Name = "구운 감자", Weight = 0.3, Icon = "🍠", Stack = 5, Hunger = 18 },
	-- 요리 (RecipeCatalog 의 Cook)
	{ Id = "Salad", Name = "베리 당근 샐러드", Weight = 0.5, Icon = "🥗", Stack = 2, Hunger = 40 },
	{ Id = "CornPorridge", Name = "옥수수죽", Weight = 0.8, Icon = "🥣", Stack = 2, Hunger = 55 },
	{ Id = "VegetableSoup", Name = "채소 수프", Weight = 0.8, Icon = "🍲", Stack = 2, Hunger = 55 },
	{ Id = "MeatStew", Name = "고기 스튜", Weight = 1.5, Icon = "🥘", Stack = 1, Hunger = 85, Durability = 2, Uses = "먹기" }, -- 포만감은 100 이 최대라서, 두 번 나눠 먹게 해 모두 170
	-- 물고기 (FishingService). 어디서 무엇이 낚이는지는 GameConfig.Fishing. 날로 먹으면 감염 위험 (해초는 괜찮음)
	{ Id = "Smelt", Name = "빙어", Weight = 0.1, Icon = "🐟", Stack = 5, Hunger = 12, IsRaw = true, CooksTo = "GrilledFish" },
	{ Id = "Herring", Name = "청어", Weight = 0.4, Icon = "🐟", Stack = 5, Hunger = 15, IsRaw = true, CooksTo = "GrilledFish" },
	{ Id = "Trout", Name = "송어", Weight = 1.5, Icon = "🐠", Stack = 3, Hunger = 28, IsRaw = true, CooksTo = "GrilledBigFish" },
	{ Id = "Cod", Name = "대구", Weight = 2, Icon = "🐠", Stack = 3, Hunger = 28, IsRaw = true, CooksTo = "GrilledBigFish" },
	{ Id = "Crucian", Name = "붕어", Weight = 0.4, Icon = "🐟", Stack = 5, Hunger = 15, IsRaw = true, CooksTo = "GrilledFish" },
	{ Id = "Carp", Name = "잉어", Weight = 2, Icon = "🎏", Stack = 3, Hunger = 28, IsRaw = true, CooksTo = "GrilledBigFish" },
	{ Id = "Eel", Name = "민물장어", Weight = 1, Icon = "🐍", Stack = 3, Hunger = 25, IsRaw = true, CooksTo = "GrilledEel" },
	{ Id = "Octopus", Name = "문어", Weight = 2, Icon = "🐙", Stack = 3, Hunger = 25, IsRaw = true, CooksTo = "GrilledOctopus" },
	{ Id = "Lobster", Name = "바닷가재", Weight = 1, Icon = "🦞", Stack = 3, Hunger = 25, IsRaw = true, CooksTo = "GrilledLobster" },
	{ Id = "Yellowtail", Name = "방어", Weight = 3, Icon = "🐠", Stack = 3, Hunger = 28, IsRaw = true, CooksTo = "GrilledBigFish" },
	{ Id = "Tuna", Name = "다랑어", Weight = 10, Icon = "🐟", Stack = 1, Hunger = 40, IsRaw = true, CooksTo = "TunaSteak" },
	{ Id = "Marlin", Name = "청새치", Weight = 15, Icon = "🐟", Stack = 1, Hunger = 40, IsRaw = true, CooksTo = "MarlinSteak" },
	{ Id = "Seaweed", Name = "해초", Weight = 0.2, Icon = "🥬", Stack = 5, Hunger = 5 },
	{ Id = "GrilledFish", Name = "생선구이", Weight = 0.3, Icon = "🍢", Stack = 5, Hunger = 28 },
	{ Id = "GrilledBigFish", Name = "큰 생선구이", Weight = 1.5, Icon = "🍣", Stack = 3, Hunger = 45 },
	{ Id = "GrilledEel", Name = "장어구이", Weight = 1, Icon = "🍱", Stack = 3, Hunger = 50 },
	{ Id = "GrilledOctopus", Name = "문어구이", Weight = 1.5, Icon = "🍡", Stack = 3, Hunger = 45 },
	{ Id = "GrilledLobster", Name = "바닷가재구이", Weight = 1, Icon = "🍤", Stack = 3, Hunger = 48 },
	{ Id = "TunaSteak", Name = "다랑어 스테이크", Weight = 6, Icon = "🍣", Stack = 1, Hunger = 50, Durability = 3, Uses = "먹기" }, -- 세 번 나눠 먹어 모두 150
	{ Id = "MarlinSteak", Name = "청새치 스테이크", Weight = 8, Icon = "🍢", Stack = 1, Hunger = 50, Durability = 4, Uses = "먹기" }, -- 네 번 나눠 먹어 모두 200
	{ Id = "TroutSoup", Name = "송어 수프", Weight = 1, Icon = "🍜", Stack = 2, Hunger = 80 },
	{ Id = "CodStew", Name = "대구탕", Weight = 1.5, Icon = "🫕", Stack = 1, Hunger = 60, Durability = 2, Uses = "먹기" }, -- 두 번 나눠 먹어 모두 120
	{ Id = "CarpStew", Name = "잉어 조림", Weight = 1.5, Icon = "🍚", Stack = 2, Hunger = 75 },
	{ Id = "EelStew", Name = "장어탕", Weight = 1.5, Icon = "🍲", Stack = 1, Hunger = 65, Durability = 2, Uses = "먹기" }, -- 두 번 나눠 먹어 모두 130
	{ Id = "SeaweedSoup", Name = "해초국", Weight = 0.8, Icon = "🍵", Stack = 2, Hunger = 45 },
	{ Id = "OctopusSalad", Name = "문어 해초무침", Weight = 1.5, Icon = "🥡", Stack = 2, Hunger = 75 },
	{ Id = "LobsterStew", Name = "바닷가재 스튜", Weight = 1.5, Icon = "🍛", Stack = 1, Hunger = 65, Durability = 2, Uses = "먹기" }, -- 두 번 나눠 먹어 모두 130
	{ Id = "Bait", Name = "미끼", Weight = 0.05, Icon = "🪱", Stack = 10, IsBait = true }, -- 있으면 입질이 빨리 옴
	{ Id = "FancyBait", Name = "화려한 미끼", Weight = 0.05, Icon = "✨", Stack = 10, IsBait = true, FishingBonus = 2 }, -- FishingBonus: 달고 있는 동안 낚시기술에 더하는 레벨. Robux 로 삼. 가방에 들어가지 않고 BaitService 가 따로 세어 저장함
	{ Id = "Shrimp", Name = "민물새우", Weight = 0.05, Icon = "🦐", Stack = 10, IsBait = true }, -- 바다낚시용 미끼. 큰 물고기가 잘 낚임 (GameConfig.Fishing.Shrimp)
	{ Id = "EdibleMushroom", Name = "식용버섯", Weight = 0.2, Icon = "🍄", Stack = 5, Hunger = 5 }, -- 나무숲에서 채집. 버섯볶음의 재료
	{ Id = "MushroomStirFry", Name = "버섯볶음", Weight = 0.6, Icon = "🥘", Stack = 2, Hunger = 45 },
	{ Id = "FryingPan", Name = "후라이팬", Weight = 1.5, Icon = "🍳", Stack = 1 }, -- 요리 도구. 가지고 있기만 하면 되고 요리해도 줄지 않음 (RecipeCatalog 의 Tool)
	{ Id = "Hide", Name = "가죽", Weight = 1.5, Icon = "🟫", Stack = 5 },
	{ Id = "Feather", Name = "깃털", Weight = 0.1, Icon = "🪶", Stack = 10 },
	{ Id = "Match", Name = "성냥", Weight = 0.1, Icon = "🧨", Stack = 1, Durability = 8, Uses = "불 붙이기", UseText = "불 붙이기" },
	{ Id = "Cloth", Name = "천", Weight = 0.3, Icon = "🧶", Stack = 5, UseText = "출혈 치료", Cures = "Bleeding" },
	{ Id = "Bandage", Name = "붕대", Weight = 0.1, Icon = "🩹", Stack = 5, UseText = "출혈 치료", Cures = "Bleeding" },
	{ Id = "Splint", Name = "부목", Weight = 0.8, Icon = "🥢", Stack = 3, UseText = "골절 치료", Cures = "Fracture" },
	{ Id = "Disinfectant", Name = "소독약", Weight = 0.4, Icon = "🧴", Stack = 3, UseText = "상처 감염 치료", Cures = "Infection" },
	{ Id = "Moss", Name = "소독이끼", Weight = 0.2, Icon = "🌿", Stack = 5, UseText = "상처 감염 치료", Cures = "Infection" }, -- 동굴에서만 채집
	{ Id = "Antibiotic", Name = "항생제", Weight = 0.1, Icon = "💊", Stack = 3, UseText = "감염 치료", Cures = "Parasite" },
	{ Id = "Mushroom", Name = "항생버섯", Weight = 0.2, Icon = "🍄", Stack = 5, UseText = "감염 치료", Cures = "Parasite" }, -- 나무숲에서 채집
	{ Id = "FirstAidKit", Name = "구급상자", Weight = 1, Icon = "⛑️", Stack = 1, UseText = "HP 50 회복", Heal = 50 }, -- 보관함에서 드물게 나옴
	{ Id = "Scrap", Name = "고철", Weight = 2, Icon = "⚙️", Stack = 5 },
	{ Id = "Arrow", Name = "화살", Weight = 0.1, Icon = "➵", Stack = 10 },
	{ Id = "Bullet", Name = "총알", Weight = 0.05, Icon = "🔸", Stack = 20 }, -- 소총과 권총이 함께 씀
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
}
for _, clothing in ClothingCatalog do
	clothing.Weight = clothing.Volume * 0.5
	table.insert(items, clothing)
end
for _, gear in GearCatalog do
	table.insert(items, gear)
end
return items
