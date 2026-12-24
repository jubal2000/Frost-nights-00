-- ReplicatedStorage -> GearCatalog (ModuleScript)
-- 로컬 파일: src/replicated/GearCatalog.luau
--
-- 장비 1, 2, 3 칸에 장착해서 손에 드는 도구와 무기 목록
--   Attack: 공격력 (주 스탯). 동물에게만 통하고 사람은 공격할 수 없음
--   ChopsTrees: 들고 클릭하면 나무를 벨 수 있음 (설정은 GameConfig.Chopping)
--   Warmth: 손에 들고 있는 동안만 더해지는 방한
--   BurnPerSecond: 손에 들고 있는 동안 초당 줄어드는 내구도 (횃불)
--   Range: 있으면 쏘는 무기 (사거리, 스터드). 없으면 가까이서 휘두름
--   Cooldown: 다시 쏠 때까지 (초), Skill: 명중률을 정하는 스킬, Ammo: 한 번 쏠 때 하나씩 쓰는 아이템
--   Rangefinder: 조준경에 겨눈 곳까지의 거리가 보임
--   Salvage: 분해하면 나오는 재료. 만들 수 있는 장비는 제작 재료(RecipeCatalog)보다 적게 나오게 함
-- 손에 든 모양은 서버의 GearBuilder, 보관함에서 나올 비중은 GameConfig.Gear 에 있음

local SLOTS = { "Gear1", "Gear2", "Gear3" }

local gears: { any } = {
	{ Id = "Rifle", Name = "소총", Weight = 4, Icon = "🎯", Attack = 60, Durability = 200, Range = 220, Cooldown = 1.5, Skill = "Gun", Ammo = "Bullet", Salvage = { Id = "Scrap", Count = 3 } },
	{ Id = "FineRifle", Name = "상급 소총", Weight = 5, Icon = "🔭", Attack = 80, Durability = 260, Range = 320, Cooldown = 1.3, Skill = "Gun", Ammo = "Bullet", Rangefinder = true, Salvage = { Id = "Scrap", Count = 4 } },
	{ Id = "Pistol", Name = "권총", Weight = 1, Icon = "🔫", Attack = 35, Durability = 180, Range = 100, Cooldown = 0.6, Skill = "Gun", Ammo = "Bullet", Salvage = { Id = "Scrap", Count = 2 } },
	{ Id = "Bow", Name = "활", Weight = 1.5, Icon = "🏹", Attack = 32, Durability = 120, Range = 120, Cooldown = 1.2, Skill = "Bow", Ammo = "Arrow", Salvage = { Id = "Wood", Count = 2 } },
	{ Id = "Axe", Name = "도끼", Weight = 3, Icon = "🪓", Attack = 28, Durability = 200, ChopsTrees = true, Salvage = { Id = "Scrap", Count = 2 } },
	{ Id = "Knife", Name = "서바이벌 나이프", Weight = 0.5, Icon = "🔪", Attack = 20, Durability = 160, Salvage = { Id = "Scrap", Count = 1 } },
	{ Id = "Hammer", Name = "망치", Weight = 1.5, Icon = "🔨", Attack = 18, Durability = 220, Salvage = { Id = "Scrap", Count = 1 } },
	{ Id = "Torch", Name = "횃불", Weight = 1, Icon = "🔥", Attack = 8, Durability = 240, Warmth = 50, BurnPerSecond = 1, Salvage = { Id = "Wood", Count = 1 } },
}
for _, gear in gears do
	gear.IsGear = true
	gear.Stack = 1
	gear.Slots = SLOTS
	gear.MainStat = "Attack"
end
return gears
