-- ReplicatedStorage -> RecipeCatalog (ModuleScript)
-- 로컬 파일: src/replicated/RecipeCatalog.luau
--
-- 제작법 목록. Skill: 필요한 스킬 ("Craft" 제작기술 / "Sew" 재봉기술), Level: 필요한 레벨
--   Items: 결과물 후보 (여럿이면 그중 하나가 무작위로 나옴), Count: 한 번에 만드는 개수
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
	{ Id = "Sled", Name = "썰매", Icon = "🛷", Skill = "Craft", Level = 1, IsSled = true, Items = {}, Count = 1, Cost = { { "Wood", 8 }, { "Branch", 4 }, { "Cloth", 1 } } },
	{ Id = "Bow", Name = "활", Icon = "🏹", Skill = "Craft", Level = 2, Items = { "Bow" }, Count = 1, Cost = { { "Branch", 3 }, { "Cloth", 1 } } },
	{ Id = "Knife", Name = "서바이벌 나이프", Icon = "🔪", Skill = "Craft", Level = 3, Items = { "Knife" }, Count = 1, Cost = { { "Wood", 1 }, { "Scrap", 1 } } },
	{ Id = "Hammer", Name = "망치", Icon = "🔨", Skill = "Craft", Level = 4, Items = { "Hammer" }, Count = 1, Cost = { { "Wood", 2 }, { "Scrap", 2 } } },
	{ Id = "Axe", Name = "도끼", Icon = "🪓", Skill = "Craft", Level = 5, Items = { "Axe" }, Count = 1, Cost = { { "Wood", 2 }, { "Scrap", 3 } } },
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
