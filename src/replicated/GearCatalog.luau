-- ReplicatedStorage -> GearCatalog (ModuleScript)
-- 로컬 파일: src/replicated/GearCatalog.luau
--
-- 장비 1, 2, 3 칸에 장착해서 손에 드는 도구와 무기 목록
-- 종류마다 1~5등급이 있음. 아래 표에는 1등급의 능력치를 적고, 등급이 오르면 SCALES 만큼 좋아짐
--   1등급의 Id 는 종류 이름 그대로("Axe"), 2등급부터는 뒤에 등급이 붙음("Axe2" ~ "Axe5")
--   Kind: 종류 이름. 동작·효과·모양은 등급과 상관없이 이것으로 찾음, Names: 1~5등급의 이름
--   Shape: 손에 든 모양이 종류와 다를 때 (GearBuilder)
--   Work: 일하는 효율 (1 = 기본). 도끼는 나무와 얼음, 망치는 건축과 얼음, 곡괭이는 화강암, 낚싯대는 입질까지의 시간
--   Attack: 공격력 (주 스탯). 동물에게만 통하고 사람은 공격할 수 없음
--   ChopsTrees: 들고 클릭하면 나무를 벨 수 있음 (설정은 GameConfig.Chopping)
--   MinesRock: 들고 클릭하면 화강암 덩어리를 캘 수 있음 (설정은 GameConfig.Granite)
--   Warmth: 손에 들고 있는 동안만 더해지는 방한
--   BurnPerSecond: 손에 들고 있는 동안 초당 줄어드는 내구도 (횃불)
--   Range: 있으면 쏘는 무기 (사거리, 스터드). 없으면 가까이서 휘두름
--   Cooldown: 다시 쏠 때까지 (초), Skill: 명중률을 정하는 스킬, Ammo: 한 번 쏠 때 하나씩 쓰는 아이템
--   IsRod: 낚싯대. 공격력이 없고, 들고 물이나 얼음을 클릭하면 낚시를 함 (서버의 FishingService). Ammo 는 있으면 쓰는 미끼
--   Rangefinder: 조준경에 겨눈 곳까지의 거리가 보이고 더 크게 확대됨 (4등급 이상 소총)
--   Salvage: 분해하면 나오는 재료. 등급이 하나 오를 때마다 1개 더 나옴. 만들 수 있는 장비는 제작 재료(RecipeCatalog)보다 적게 나오게 함
-- 손에 든 모양은 서버의 GearBuilder, 보관함에서 나올 비중은 GameConfig.Gear 에 있음

local SLOTS = { "Gear1", "Gear2", "Gear3" }
local PISTOL_SLOTS = { "Gear4", "Gear1", "Gear2", "Gear3" } -- Gear4 는 권총 홀스터를 찼을 때만 생기는 칸 (Inventory.HasSlot)

-- 등급마다 1등급의 몇 배인지
local SCALES = {
	Power = { 1, 1.2, 1.45, 1.75, 2.2 }, -- 공격력, 효율(Work), 횃불의 방한
	Durability = { 1, 1.3, 1.7, 2.2, 3 },
	Range = { 1, 1.1, 1.2, 1.35, 1.5 }, -- 총과 활의 사거리
	Cooldown = { 1, 0.95, 0.9, 0.85, 0.8 }, -- 총과 활을 다시 쏠 때까지의 시간
}

local kinds: { any } = {
	{ Kind = "Rifle", Names = { "소총", "사냥 소총", "정밀 소총", "상급 소총", "극지 소총" }, Reload = "BoltReload", Weight = 4, Icon = "🎯", Attack = 60, Durability = 200, Range = 220, Cooldown = 1.5, Skill = "Gun", Ammo = "Bullet", Salvage = { Id = "Scrap", Count = 3 } },
	{ Kind = "Pistol", Names = { "권총", "군용 권총", "강화 권총", "상급 권총", "극지 권총" }, Reload = "SlideReload", Weight = 1, Icon = "🔫", Attack = 35, Durability = 180, Range = 100, Cooldown = 0.6, Skill = "Gun", Ammo = "Bullet", Salvage = { Id = "Scrap", Count = 2 } },
	{ Kind = "Bow", Names = { "활", "사냥 활", "강화 활", "상급 활", "극지 활" }, Weight = 1.5, Icon = "🏹", Attack = 32, Durability = 120, Range = 120, Cooldown = 1.2, Skill = "Bow", Ammo = "Arrow", Salvage = { Id = "Wood", Count = 2 } },
	{ Kind = "Axe", Names = { "도끼", "벌목 도끼", "강철 도끼", "상급 도끼", "극지 도끼" }, Weight = 3, Icon = "🪓", Attack = 28, Durability = 200, Work = 1, ChopsTrees = true, BreaksIce = true, Salvage = { Id = "Scrap", Count = 2 } },
	{ Kind = "Pickaxe", Names = { "곡괭이", "작업 곡괭이", "강철 곡괭이", "상급 곡괭이", "극지 곡괭이" }, Weight = 3, Icon = "⛏️", Attack = 24, Durability = 200, Work = 1, MinesRock = true, Salvage = { Id = "Scrap", Count = 2 } },
	{ Kind = "Knife", Names = { "서바이벌 나이프", "사냥 나이프", "강철 나이프", "상급 나이프", "극지 나이프" }, Weight = 0.5, Icon = "🔪", Attack = 20, Durability = 160, Salvage = { Id = "Scrap", Count = 1 } },
	{ Kind = "Hammer", Names = { "망치", "작업 망치", "강철 망치", "상급 망치", "극지 망치" }, Weight = 1.5, Icon = "🔨", Attack = 18, Durability = 220, Work = 1, BreaksIce = true, Salvage = { Id = "Scrap", Count = 1 } },
	{ Kind = "Torch", Names = { "횃불", "기름 횃불", "송진 횃불", "상급 횃불", "극지 횃불" }, Weight = 1, Icon = "🔥", Attack = 8, Durability = 240, Warmth = 10, BurnPerSecond = 1, Salvage = { Id = "Wood", Count = 1 } },
	{ Kind = "FishingRod", Names = { "낚싯대", "대나무 낚싯대", "강화 낚싯대", "상급 낚싯대", "극지 낚싯대" }, Weight = 1, Icon = "🎣", Durability = 80, Work = 1, IsRod = true, Salvage = { Id = "Branch", Count = 1 } },
}

local gears: { any } = {}
for _, kind in kinds do
	for tier, name in kind.Names do
		local gear = table.clone(kind)
		gear.Names = nil
		gear.Id = if tier == 1 then kind.Kind else kind.Kind .. tier
		gear.Name = name
		gear.Tier = tier
		gear.Durability = math.round(kind.Durability * SCALES.Durability[tier])
		for _, stat in { "Attack", "Warmth" } do
			if kind[stat] then
				gear[stat] = math.round(kind[stat] * SCALES.Power[tier])
			end
		end
		if kind.Work then
			gear.Work = SCALES.Power[tier]
		end
		if kind.Range then
			gear.Range = math.round(kind.Range * SCALES.Range[tier])
			gear.Cooldown = kind.Cooldown * SCALES.Cooldown[tier]
		end
		if kind.Kind == "Rifle" and tier >= 4 then -- 긴 총열과 큰 조준경
			gear.Icon, gear.Shape, gear.Rangefinder = "🔭", "FineRifle", true
		end
		gear.Salvage = { Id = kind.Salvage.Id, Count = kind.Salvage.Count + tier - 1 }
		gear.IsGear = true
		gear.Stack = 1
		gear.Slots = if kind.Kind == "Pistol" then PISTOL_SLOTS else SLOTS
		gear.MainStat = "Attack"
		table.insert(gears, gear)
	end
end
return gears
