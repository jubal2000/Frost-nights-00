-- ReplicatedStorage -> ItemCatalog (ModuleScript)
-- 로컬 파일: src/replicated/ItemCatalog.luau
--
-- 게임의 모든 아이템 목록 (서버와 클라이언트가 함께 사용)
-- 여기에 한 줄 추가하면 가방에 담거나 가구에 넣고 꺼낼 수 있음
--   Id: 영어와 숫자만 사용
--   Stack: 한 칸에 겹칠 수 있는 개수
--   Weight: 한 개의 무게 (kg). 무거울수록 바닥에서 줍는 데 오래 걸림 (GameConfig.Pickup). 옷은 부피(Volume)로 계산
--   Hunger: 먹을 수 있음. 먹으면 채워지는 허기 (베리는 자연지식 스킬만큼 더 채움)
--   IsRaw: 날것이라 먹으면 확률로 기생충에 감염 (확률은 GameConfig.Parasite)
--   CooksTo: 타고 있는 불 옆에서 구우면 바뀌는 아이템
--   Uses: 여러 번 나눠 쓰는 아이템의 설명 (음식이면 여러 번 나눠 먹고, Hunger 는 한 번에 채워지는 양). 남은 횟수는 내구도(Durability)로 저장
--   UseText: 가방의 오른쪽 클릭 메뉴에서 사용하기를 고를 수 있음 (하는 일은 MainGameServer 의 useItem)
--   Cures: 사용하면 낫는 부상 ("Fracture" 골절 / "Bleeding" 출혈 / "Infection" 감염과 심각한 상처 / "Parasite" 기생충)
--   Salvage: 분해할 수 있음. { Id = 나오는 재료, Count = 개수 }
--   IsProp: 두 손으로 드는 창문과 가구. 가방에는 못 넣고 공용상자에만 들어감 (떼고 드는 것은 PropService)
--   MainStat: 장착 아이템의 주 스탯 이름. 옷은 "Warmth"(방한), 손에 드는 장비는 "Attack"(공격력)
-- 옷은 ClothingCatalog, 손에 드는 장비는 GearCatalog 에 있고 여기서 뒤에 붙임

local ClothingCatalog = require(script.Parent:WaitForChild("ClothingCatalog"))
local GearCatalog = require(script.Parent:WaitForChild("GearCatalog"))

local items: { any } = {
	{ Id = "Wood", Name = "땔감", Weight = 3, Icon = "🪵", Stack = 5, UseText = "불에 넣기" },
	{ Id = "Branch", Name = "나뭇가지", Weight = 1, Icon = "🎋", Stack = 10 }, -- 나무를 베거나 나무 아래에서 주움. 부목, 화살, 활의 재료
	{ Id = "Stone", Name = "돌", Weight = 4, Icon = "🪨", Stack = 10 }, -- 설원에서 주움. 돌벽과 벽난로의 재료
	{ Id = "Soda", Name = "탄산음료", Weight = 0.5, Icon = "🥤", Stack = 1, Hunger = 15 },
	{ Id = "Snack", Name = "과자", Weight = 0.2, Icon = "🍪", Stack = 1, Hunger = 5, Durability = 4, Uses = "먹기" },
	{ Id = "Cracker", Name = "크래커", Weight = 0.2, Icon = "🍘", Stack = 1, Hunger = 13, Durability = 2, Uses = "먹기" },
	{ Id = "EnergyBar", Name = "에너지바", Weight = 0.1, Icon = "🍫", Stack = 1, Hunger = 35 },
	{ Id = "Cheese", Name = "치즈", Weight = 0.5, Icon = "🧀", Stack = 1, Hunger = 40 },
	{ Id = "CannedFood", Name = "통조림", Weight = 0.8, Icon = "🥫", Stack = 1, Hunger = 50 },
	{ Id = "Meat", Name = "날고기", Weight = 2, Icon = "🥩", Stack = 3, Hunger = 45, IsRaw = true, CooksTo = "CookedMeat" },
	{ Id = "CookedMeat", Name = "구운 고기", Weight = 2, Icon = "🍖", Stack = 3, Hunger = 60 },
	{ Id = "Berry", Name = "베리", Weight = 0.1, Icon = "🫐", Stack = 5, Hunger = 8 },
	{ Id = "Hide", Name = "가죽", Weight = 1.5, Icon = "🟫", Stack = 5 },
	{ Id = "Feather", Name = "깃털", Weight = 0.1, Icon = "🪶", Stack = 10 },
	{ Id = "Match", Name = "성냥", Weight = 0.1, Icon = "🧨", Stack = 1, Durability = 8, Uses = "불 붙이기", UseText = "불 붙이기" },
	{ Id = "Cloth", Name = "천", Weight = 0.3, Icon = "🧶", Stack = 5, UseText = "출혈 치료", Cures = "Bleeding" },
	{ Id = "Bandage", Name = "붕대", Weight = 0.1, Icon = "🩹", Stack = 5, UseText = "출혈 치료", Cures = "Bleeding" },
	{ Id = "Splint", Name = "부목", Weight = 0.8, Icon = "🥢", Stack = 3, UseText = "골절 치료", Cures = "Fracture" },
	{ Id = "Disinfectant", Name = "소독약", Weight = 0.4, Icon = "🧴", Stack = 3, UseText = "감염 치료", Cures = "Infection" },
	{ Id = "Moss", Name = "소독이끼", Weight = 0.2, Icon = "🌿", Stack = 5, UseText = "감염 치료", Cures = "Infection" }, -- 동굴에서만 채집
	{ Id = "Antibiotic", Name = "항생제", Weight = 0.1, Icon = "💊", Stack = 3, UseText = "기생충 치료", Cures = "Parasite" },
	{ Id = "Mushroom", Name = "항생버섯", Weight = 0.2, Icon = "🍄", Stack = 5, UseText = "기생충 치료", Cures = "Parasite" }, -- 나무숲에서 채집
	{ Id = "Scrap", Name = "고철", Weight = 2, Icon = "⚙️", Stack = 5 },
	{ Id = "Arrow", Name = "화살", Weight = 0.1, Icon = "➵", Stack = 10 },
	{ Id = "Bullet", Name = "총알", Weight = 0.05, Icon = "🔸", Stack = 20 }, -- 소총과 권총이 함께 씀
	{ Id = "Window", Name = "창문", Icon = "🪟", Stack = 1, IsProp = true }, -- 창문 달린 벽의 재료
	{ Id = "Table", Name = "테이블", Icon = "🍽️", Stack = 1, IsProp = true },
	{ Id = "Chair", Name = "의자", Icon = "🪑", Stack = 1, IsProp = true },
	{ Id = "Bed", Name = "침대", Icon = "🛏️", Stack = 1, IsProp = true }, -- 누워서 쉬면 피로가 풀림 (FatigueService)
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
