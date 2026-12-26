-- ReplicatedStorage -> RecipeCatalog (ModuleScript)
-- 로컬 파일: src/replicated/RecipeCatalog.luau
--
-- 제작법 목록. Skill: 필요한 스킬 ("Craft" 제작기술 / "Sew" 재봉기술), Level: 필요한 레벨
--     "Cook"(요리)은 스킬이 아니라서 레벨과 상관없이 항상 성공함. NeedsFire: 타고 있는 불 옆에서만 만들 수 있음
--   Items: 결과물 후보 (여럿이면 그중 하나가 무작위로 나옴), Count: 한 번에 만드는 개수
--   Tool: 가지고 있어야 하는 도구의 아이템 Id. 만들어도 없어지지 않음
--   IsSled: 가방에 들어가지 않고 앞 바닥에 놓이는 썰매
--   Cost: { 재료 Id, 개수 }. 실패하면 재료의 절반(올림)만 잃음
-- 옷은 종류마다 5등급까지 자동으로 만듦: 1등급은 1레벨, 2등급은 3레벨, ... 5등급은 9레벨

local ClothingCatalog = require(script.Parent:WaitForChild("ClothingCatalog"))
local EquipmentSlots = require(script.Parent:WaitForChild("EquipmentSlots"))

local RecipeCatalog = {}

RecipeCatalog.RepairCost = { { "Cloth", 1 } }

RecipeCatalog.List = {
	{ Id = "Arrow", Name = "화살", Icon = "➵", Skill = "Craft", Level = 1, Items = { "Arrow" }, Count = 5, Cost = { { "Branch", 1 }, { "Feather", 1 } } },
	{ Id = "Torch", Name = "횃불", Icon = "🔥", Skill = "Craft", Level = 1, Items = { "Torch" }, Count = 1, Cost = { { "Wood", 1 }, { "Cloth", 1 } } },
	{ Id = "Bandage", Name = "붕대", Icon = "🩹", Skill = "Craft", Level = 1, Items = { "Bandage" }, Count = 2, Cost = { { "Cloth", 1 } } },
	{ Id = "Splint", Name = "부목", Icon = "🥢", Skill = "Craft", Level = 1, Items = { "Splint" }, Count = 1, Cost = { { "Branch", 2 }, { "Cloth", 1 } } },
	{ Id = "FishingRod", Name = "낚싯대", Icon = "🎣", Skill = "Craft", Level = 1, Items = { "FishingRod" }, Count = 1, Cost = { { "Branch", 3 }, { "Cloth", 1 } } },
	{ Id = "BerryBait", Name = "베리 미끼", Icon = "🪱", Skill = "Craft", Level = 1, Items = { "Bait" }, Count = 3, Cost = { { "Berry", 1 } } },
	{ Id = "MeatBait", Name = "고기 미끼", Icon = "🪱", Skill = "Craft", Level = 1, Items = { "Bait" }, Count = 8, Cost = { { "Meat", 1 } } },
	{ Id = "Sled", Name = "썰매", Icon = "🛷", Skill = "Craft", Level = 1, IsSled = true, Items = {}, Count = 1, Cost = { { "Wood", 8 }, { "Branch", 4 }, { "Cloth", 1 } } },
	{ Id = "Bow", Name = "활", Icon = "🏹", Skill = "Craft", Level = 1, Items = { "Bow" }, Count = 1, Cost = { { "Branch", 3 }, { "Cloth", 1 } } },
	{ Id = "Knife", Name = "서바이벌 나이프", Icon = "🔪", Skill = "Craft", Level = 3, Items = { "Knife" }, Count = 1, Cost = { { "Wood", 1 }, { "Scrap", 1 } } },
	{ Id = "Hammer", Name = "망치", Icon = "🔨", Skill = "Craft", Level = 4, Items = { "Hammer" }, Count = 1, Cost = { { "Wood", 2 }, { "Scrap", 2 } } },
	{ Id = "Axe", Name = "도끼", Icon = "🪓", Skill = "Craft", Level = 5, Items = { "Axe" }, Count = 1, Cost = { { "Wood", 2 }, { "Scrap", 3 } } },
	-- 요리: 밭의 작물과 고기, 물고기로 만듦
	{ Id = "Salad", Name = "베리 당근 샐러드", Icon = "🥗", Skill = "Cook", Level = 1, Items = { "Salad" }, Count = 1, Cost = { { "Carrot", 2 }, { "Berry", 2 } } },
	{ Id = "MushroomStirFry", Name = "버섯볶음", Icon = "🥘", Skill = "Cook", Level = 1, NeedsFire = true, Tool = "FryingPan", Items = { "MushroomStirFry" }, Count = 1, Cost = { { "EdibleMushroom", 3 } } },
	{ Id = "CornPorridge", Name = "옥수수죽", Icon = "🥣", Skill = "Cook", Level = 1, NeedsFire = true, Items = { "CornPorridge" }, Count = 1, Cost = { { "Corn", 3 } } },
	{ Id = "VegetableSoup", Name = "채소 수프", Icon = "🍲", Skill = "Cook", Level = 1, NeedsFire = true, Items = { "VegetableSoup" }, Count = 1, Cost = { { "Corn", 1 }, { "Potato", 1 }, { "Carrot", 1 } } },
	{ Id = "MeatStew", Name = "고기 스튜", Icon = "🥘", Skill = "Cook", Level = 1, NeedsFire = true, Items = { "MeatStew" }, Count = 1, Cost = { { "Meat", 1 }, { "Potato", 1 }, { "Carrot", 1 } } },
	{ Id = "TroutSoup", Name = "송어 수프", Icon = "🍜", Skill = "Cook", Level = 1, NeedsFire = true, Items = { "TroutSoup" }, Count = 1, Cost = { { "Trout", 1 }, { "Potato", 1 } } },
	{ Id = "CodStew", Name = "대구탕", Icon = "🫕", Skill = "Cook", Level = 1, NeedsFire = true, Items = { "CodStew" }, Count = 1, Cost = { { "Cod", 1 }, { "Potato", 1 }, { "Carrot", 1 } } },
	{ Id = "CarpStew", Name = "잉어 조림", Icon = "🍚", Skill = "Cook", Level = 1, NeedsFire = true, Items = { "CarpStew" }, Count = 1, Cost = { { "Carp", 1 }, { "Carrot", 1 } } },
	{ Id = "EelStew", Name = "장어탕", Icon = "🍲", Skill = "Cook", Level = 1, NeedsFire = true, Items = { "EelStew" }, Count = 1, Cost = { { "Eel", 1 }, { "Potato", 1 }, { "Carrot", 1 } } },
	{ Id = "SeaweedSoup", Name = "해초국", Icon = "🍵", Skill = "Cook", Level = 1, NeedsFire = true, Items = { "SeaweedSoup" }, Count = 1, Cost = { { "Seaweed", 2 }, { "Potato", 1 } } },
	{ Id = "OctopusSalad", Name = "문어 해초무침", Icon = "🥡", Skill = "Cook", Level = 1, NeedsFire = true, Items = { "OctopusSalad" }, Count = 1, Cost = { { "Octopus", 1 }, { "Seaweed", 2 } } },
	{ Id = "LobsterStew", Name = "바닷가재 스튜", Icon = "🍛", Skill = "Cook", Level = 1, NeedsFire = true, Items = { "LobsterStew" }, Count = 1, Cost = { { "Lobster", 1 }, { "Potato", 1 }, { "Corn", 1 } } },
} :: { any }

RecipeCatalog.ById = {}
for _, recipe in RecipeCatalog.List do
	RecipeCatalog.ById[recipe.Id] = recipe
end

local slotNames = {}
for _, slot in EquipmentSlots do
	slotNames[slot.Id] = slot.Name
end

-- 같은 종류·같은 등급의 옷 3종을 제작법 하나로 묶음
for _, clothing in ClothingCatalog do
	local id = "Sew" .. string.sub(clothing.Id, 1, -2) -- 예: Coat32 → SewCoat3
	local recipe = RecipeCatalog.ById[id]
	if not recipe then
		local tier = clothing.Tier
		local cost = { { "Cloth", clothing.Volume + tier } } -- 분해해서 나오는 양(부피)보다 항상 많이 들게
		if tier > 1 then
			table.insert(cost, { "Hide", tier - 1 })
		end
		recipe = {
			Id = id,
			Name = string.format("%s (%d등급)", if #clothing.Slots > 1 then "양말" else slotNames[clothing.Slots[1]], tier),
			Icon = clothing.Icon,
			Skill = "Sew",
			Level = tier * 2 - 1,
			Tier = tier,
			Items = {},
			Count = 1,
			Cost = cost,
		}
		RecipeCatalog.ById[id] = recipe
		table.insert(RecipeCatalog.List, recipe)
	end
	table.insert(recipe.Items, clothing.Id)
end

return RecipeCatalog
