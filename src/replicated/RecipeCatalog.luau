-- ReplicatedStorage -> RecipeCatalog (ModuleScript)
-- 로컬 파일: src/replicated/RecipeCatalog.luau
--
-- 제작법 목록. Skill: 필요한 스킬 ("Craft" 제작기술 / "Sew" 재봉기술), Level: 필요한 레벨
--     "Cook"(요리)은 스킬이 아니라서 레벨과 상관없이 항상 성공함. NeedsFire: 타고 있는 불 옆에서만 만들 수 있음
--   Items: 결과물 후보 (여럿이면 그중 하나가 무작위로 나옴), Count: 한 번에 만드는 개수
--   IsSure: 항상 성공함 (구하기 어려운 재료 하나를 실패로 통째로 잃지 않게)
--   TimeScale: 만드는 시간의 배율 (0.5 = 절반. 생략하면 1)
--   Tool: 가지고 있어야 하는 도구의 아이템 Id. 만들어도 없어지지 않음
--   IsAdvanced: 조리법을 읽어서 배워야 만들 수 있는 고급요리. 배우면 플레이어 속성 "Recipe_제작법Id" 가 true (스킬처럼 새 판에도 유지)
--   IsSled: 가방에 들어가지 않고 앞 바닥에 놓이는 썰매. Prop: 가방 대신 앞 바닥에 놓이는 가구의 아이템 Id (PropService)
--   Cost: { 재료 Id, 개수 }. 실패하면 재료의 절반(올림)만 잃음
--   LegendHide: 전설의 동물의 특수 가죽으로 만드는 옷. 그 가죽을 가지고 있을 때만 목록에 보임 (SkillUI)
-- 옷은 종류마다 5등급까지 자동으로 만듦: 1등급은 1레벨, 2등급은 3레벨, ... 5등급은 9레벨

local ClothingCatalog = require(script.Parent:WaitForChild("ClothingCatalog"))
local EquipmentSlots = require(script.Parent:WaitForChild("EquipmentSlots"))
local Inventory = require(script.Parent:WaitForChild("Inventory"))

local RecipeCatalog = {}

-- 옷 수선: 바느질도구(RepairTool)를 가지고 있으면 RepairCost, 없으면 재료가 두 배로 듦. 도구는 수선할 때마다 닳음 (CraftService)
RecipeCatalog.RepairCost = { { "Cloth", 1 } }
RecipeCatalog.RepairTool = "SewingKit"
RecipeCatalog.NoToolScale = 2

function RecipeCatalog.HasRepairTool(player: Player): boolean
	return Inventory.Count(player, RecipeCatalog.RepairTool) > 0
end
-- 이 플레이어가 지금 옷 하나를 수선하는 데 드는 재료
function RecipeCatalog.GetRepairCost(player: Player): { any }
	local scale = if RecipeCatalog.HasRepairTool(player) then 1 else RecipeCatalog.NoToolScale
	local cost = {}
	for _, entry in RecipeCatalog.RepairCost do
		table.insert(cost, { entry[1], entry[2] * scale })
	end
	return cost
end

-- 한 번에 이어서 만들 수 있는 횟수
RecipeCatalog.MaxBatch = 99

-- 가진 재료로 몇 번 만들 수 있는지 (실패해도 재료를 더 쓰지는 않음). 앞 바닥에 놓이는 썰매와 가구는 한 번씩만
function RecipeCatalog.GetMaxAmount(player: Player, recipe: any): number
	local most = if recipe.IsSled or recipe.Prop then 1 else RecipeCatalog.MaxBatch
	for _, entry in recipe.Cost do
		most = math.min(most, Inventory.Count(player, entry[1]) // entry[2])
	end
	return most
end

RecipeCatalog.List = {
	{ Id = "Arrow", Name = "화살", Icon = "➵", Skill = "Craft", Level = 1, Items = { "Arrow" }, Count = 1, TimeScale = 0.5, Cost = { { "Branch", 1 }, { "Feather", 1 } } },
	{ Id = "Torch", Name = "횃불", Icon = "🔥", Skill = "Craft", Level = 1, Items = { "Torch" }, Count = 1, Cost = { { "Wood", 1 }, { "Cloth", 1 } } },
	{ Id = "Bandage", Name = "붕대", Icon = "🩹", Skill = "Craft", Level = 1, Items = { "Bandage" }, Count = 2, Cost = { { "Cloth", 1 } } },
	{ Id = "Splint", Name = "부목", Icon = "🥢", Skill = "Craft", Level = 1, Items = { "Splint" }, Count = 1, Cost = { { "Branch", 2 }, { "Cloth", 1 } } },
	{ Id = "FishingRod", Name = "낚싯대", Icon = "🎣", Skill = "Craft", Level = 1, Items = { "FishingRod" }, Count = 1, Cost = { { "Branch", 3 }, { "DriedSinew", 5 } } },
	{ Id = "MeatBait", Name = "고기 미끼", Icon = "🥓", Skill = "Craft", Level = 1, Items = { "Bait" }, Count = 5, Cost = { { "Meat", 1 } } },
	{ Id = "Sled", Name = "썰매", Icon = "🛷", Skill = "Craft", Level = 1, IsSled = true, Items = {}, Count = 1, Cost = { { "Wood", 8 }, { "Branch", 4 }, { "Cloth", 1 } } },
	{ Id = "DryingRack", Name = "건조대", Icon = "🎋", Skill = "Craft", Level = 1, Prop = "DryingRack", Items = {}, Count = 1, Cost = { { "Wood", 4 }, { "Branch", 4 } } },
	{ Id = "WallLamp", Name = "벽 조명", Icon = "💡", Skill = "Craft", Level = 1, IsSure = true, Items = { "WallLamp" }, Count = 1, Cost = { { "CrystalShard", 1 }, { "Branch", 2 } } }, -- 지은 집의 벽에 설치함
	{ Id = "Bow", Name = "활", Icon = "🏹", Skill = "Craft", Level = 1, Items = { "Bow" }, Count = 1, Cost = { { "Branch", 3 }, { "DriedSinew", 3 } } },
	{ Id = "Knife", Name = "서바이벌 나이프", Icon = "🔪", Skill = "Craft", Level = 3, Items = { "Knife" }, Count = 1, Cost = { { "Wood", 1 }, { "Scrap", 1 } } },
	{ Id = "Pickaxe", Name = "곡괭이", Icon = "⛏️", Skill = "Craft", Level = 3, Items = { "Pickaxe" }, Count = 1, Cost = { { "Wood", 2 }, { "Scrap", 3 } } },
	{ Id = "Hammer", Name = "망치", Icon = "🔨", Skill = "Craft", Level = 4, Items = { "Hammer" }, Count = 1, Cost = { { "Wood", 2 }, { "Scrap", 2 } } },
	{ Id = "Axe", Name = "도끼", Icon = "🪓", Skill = "Craft", Level = 5, Items = { "Axe" }, Count = 1, Cost = { { "Wood", 2 }, { "Scrap", 3 } } },
	-- 약품: 모두 채집한 것으로 만듦 (GameConfig.Herbs, Moss, Mushroom, Berries, Branches)
	{ Id = "HerbBandage", Name = "약초 붕대", Icon = "🩹", Skill = "Craft", Level = 1, Items = { "Bandage" }, Count = 2, Cost = { { "Vine", 1 }, { "Yarrow", 2 } } },
	{ Id = "VineSplint", Name = "덩굴 부목", Icon = "🥢", Skill = "Craft", Level = 1, Items = { "Splint" }, Count = 1, Cost = { { "Branch", 2 }, { "Vine", 2 } } },
	{ Id = "Disinfectant", Name = "소독약", Icon = "🧴", Skill = "Craft", Level = 2, Items = { "Disinfectant" }, Count = 1, Cost = { { "Resin", 2 }, { "Moss", 1 } } },
	{ Id = "Antibiotic", Name = "항생제", Icon = "💊", Skill = "Craft", Level = 2, Items = { "Antibiotic" }, Count = 1, Cost = { { "Mushroom", 2 }, { "Yarrow", 1 } } },
	{ Id = "Tonic", Name = "피로회복제", Icon = "🧪", Skill = "Craft", Level = 3, Items = { "Tonic" }, Count = 1, Cost = { { "Ginseng", 1 }, { "Berry", 3 } } },
	{ Id = "FirstAidKit", Name = "구급상자", Icon = "⛑️", Skill = "Craft", Level = 4, Items = { "FirstAidKit" }, Count = 1, Cost = { { "Ginseng", 1 }, { "Yarrow", 3 }, { "Resin", 2 }, { "Vine", 2 } } },
	-- 요리 도구, 바느질도구, 허리에 차는 것
	{ Id = "Pot", Name = "냄비", Icon = "🫕", Skill = "Craft", Level = 1, Items = { "Pot" }, Count = 1, Cost = { { "Scrap", 2 } } },
	{ Id = "FryingPan", Name = "후라이팬", Icon = "🍳", Skill = "Craft", Level = 1, Items = { "FryingPan" }, Count = 1, Cost = { { "Scrap", 1 }, { "Branch", 1 } } },
	{ Id = "SewingKit", Name = "바느질도구", Icon = "🪡", Skill = "Craft", Level = 1, Items = { "SewingKit" }, Count = 1, Cost = { { "Scrap", 1 }, { "Cloth", 1 }, { "Branch", 1 } } },
	{ Id = "WaistBag", Name = "작은 가방", Icon = "👝", Skill = "Craft", Level = 2, Items = { "WaistBag" }, Count = 1, Cost = { { "Hide", 2 }, { "Cloth", 3 } } },
	{ Id = "LeatherPack", Name = "가죽 가방", Icon = "🎒", Skill = "Craft", Level = 3, Items = { "LeatherPack" }, Count = 1, Cost = { { "DriedHide", 6 }, { "DriedSinew", 2 } } },
	{ Id = "Holster", Name = "권총 홀스터", Icon = "🔫", Skill = "Craft", Level = 3, Items = { "Holster" }, Count = 1, Cost = { { "Hide", 3 }, { "Cloth", 1 } } },
	-- 요리: 밭의 작물과 고기, 물고기로 만듦
	{ Id = "Salad", Name = "베리 당근 샐러드", Icon = "🥗", Skill = "Cook", Level = 1, Items = { "Salad" }, Count = 1, Cost = { { "Carrot", 2 }, { "Berry", 2 } } },
	{ Id = "MushroomStirFry", Name = "버섯볶음", Icon = "🥘", Skill = "Cook", Level = 1, NeedsFire = true, Tool = "FryingPan", Items = { "MushroomStirFry" }, Count = 1, Cost = { { "EdibleMushroom", 3 } } },
	{ Id = "CornPorridge", Name = "옥수수죽", Icon = "🥣", Skill = "Cook", Level = 1, NeedsFire = true, Tool = "Pot", Items = { "CornPorridge" }, Count = 1, Cost = { { "Corn", 3 } } },
	{ Id = "VegetableSoup", Name = "채소 수프", Icon = "🍲", Skill = "Cook", Level = 1, NeedsFire = true, Tool = "Pot", Items = { "VegetableSoup" }, Count = 1, Cost = { { "Corn", 1 }, { "Potato", 1 }, { "Carrot", 1 } } },
	{ Id = "MeatStew", Name = "고기 스튜", Icon = "🥘", Skill = "Cook", Level = 1, NeedsFire = true, Tool = "Pot", Items = { "MeatStew" }, Count = 1, Cost = { { "Meat", 1 }, { "Potato", 1 }, { "Carrot", 1 } } },
	{ Id = "TroutSoup", Name = "송어 수프", Icon = "🍜", Skill = "Cook", Level = 1, NeedsFire = true, Tool = "Pot", Items = { "TroutSoup" }, Count = 1, Cost = { { "Trout", 1 }, { "Potato", 1 } } },
	{ Id = "CodStew", Name = "대구탕", Icon = "🫕", Skill = "Cook", Level = 1, NeedsFire = true, Tool = "Pot", Items = { "CodStew" }, Count = 1, Cost = { { "Cod", 1 }, { "Potato", 1 }, { "Carrot", 1 } } },
	{ Id = "CarpStew", Name = "잉어 조림", Icon = "🍚", Skill = "Cook", Level = 1, NeedsFire = true, Tool = "Pot", Items = { "CarpStew" }, Count = 1, Cost = { { "Carp", 1 }, { "Carrot", 1 } } },
	{ Id = "EelStew", Name = "장어탕", Icon = "🍲", Skill = "Cook", Level = 1, NeedsFire = true, Tool = "Pot", Items = { "EelStew" }, Count = 1, Cost = { { "Eel", 1 }, { "Potato", 1 }, { "Carrot", 1 } } },
	{ Id = "SeaweedSoup", Name = "해초국", Icon = "🍵", Skill = "Cook", Level = 1, NeedsFire = true, Tool = "Pot", Items = { "SeaweedSoup" }, Count = 1, Cost = { { "Seaweed", 2 }, { "Potato", 1 } } },
	{ Id = "OctopusSalad", Name = "문어 해초무침", Icon = "🥡", Skill = "Cook", Level = 1, NeedsFire = true, Items = { "OctopusSalad" }, Count = 1, Cost = { { "Octopus", 1 }, { "Seaweed", 2 } } },
	{ Id = "LobsterStew", Name = "바닷가재 스튜", Icon = "🍛", Skill = "Cook", Level = 1, NeedsFire = true, Tool = "Pot", Items = { "LobsterStew" }, Count = 1, Cost = { { "Lobster", 1 }, { "Potato", 1 }, { "Corn", 1 } } },
	-- 고급요리: 조리법(ItemCatalog 의 Teaches)을 읽어야 만들 수 있음
	{ Id = "HunterStew", Name = "사냥꾼 전골", Icon = "🍲", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "Pot", Items = { "HunterStew" }, Count = 1, Cost = { { "Meat", 2 }, { "Potato", 1 }, { "Carrot", 1 }, { "EdibleMushroom", 2 } } },
	{ Id = "MushroomCream", Name = "버섯 크림수프", Icon = "🥣", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "Pot", Items = { "MushroomCream" }, Count = 1, Cost = { { "EdibleMushroom", 3 }, { "Cheese", 1 }, { "Potato", 1 } } },
	{ Id = "CheesePotato", Name = "치즈 감자볶음", Icon = "🧀", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "FryingPan", Items = { "CheesePotato" }, Count = 1, Cost = { { "Potato", 3 }, { "Cheese", 1 } } },
	{ Id = "BerrySteak", Name = "베리 소스 스테이크", Icon = "🥩", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "FryingPan", Items = { "BerrySteak" }, Count = 1, Cost = { { "Meat", 2 }, { "Berry", 3 } } },
	{ Id = "GinsengSoup", Name = "산삼 고기탕", Icon = "🍵", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "Pot", Items = { "GinsengSoup" }, Count = 1, Cost = { { "Meat", 2 }, { "Ginseng", 1 }, { "Carrot", 1 } } },
	{ Id = "CornChowder", Name = "옥수수 차우더", Icon = "🌽", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "Pot", Items = { "CornChowder" }, Count = 1, Cost = { { "Corn", 3 }, { "Potato", 1 }, { "Smelt", 2 } } },
	{ Id = "SeafoodHotpot", Name = "해물탕", Icon = "🦀", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "Pot", Items = { "SeafoodHotpot" }, Count = 1, Cost = { { "Lobster", 1 }, { "Octopus", 1 }, { "Cod", 1 }, { "Seaweed", 2 } } },
	{ Id = "ShrimpStirFry", Name = "새우 볶음", Icon = "🍤", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "FryingPan", Items = { "ShrimpStirFry" }, Count = 1, Cost = { { "Shrimp", 4 }, { "Corn", 1 }, { "Carrot", 1 } } },
	{ Id = "TunaStew", Name = "다랑어 조림", Icon = "🍛", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "Pot", Items = { "TunaStew" }, Count = 1, Cost = { { "Tuna", 1 }, { "Potato", 2 }, { "Seaweed", 1 } } },
	{ Id = "YellowtailStirFry", Name = "방어 버섯볶음", Icon = "🍱", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "FryingPan", Items = { "YellowtailStirFry" }, Count = 1, Cost = { { "Yellowtail", 1 }, { "EdibleMushroom", 2 }, { "Seaweed", 1 } } },
	{ Id = "SpicyEel", Name = "장어 양념볶음", Icon = "🍢", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "FryingPan", Items = { "SpicyEel" }, Count = 1, Cost = { { "Eel", 2 }, { "Berry", 2 }, { "Carrot", 1 } } },
	{ Id = "MarlinFeast", Name = "청새치 만찬", Icon = "🍽️", Skill = "Cook", Level = 1, IsAdvanced = true, NeedsFire = true, Tool = "FryingPan", Items = { "MarlinFeast" }, Count = 1, Cost = { { "Marlin", 1 }, { "Lobster", 1 }, { "Potato", 2 } } },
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
	if clothing.LegendHide then -- 특수 가죽 옷: 하나마다 제작법이 따로 있고(예: SewCoat61), 가죽을 잃지 않게 항상 성공함
		local recipe = {
			Id = "Sew" .. clothing.Id, Name = clothing.Name, Icon = clothing.Icon, Skill = "Sew", Level = clothing.Tier * 2 - 1, Tier = clothing.Tier,
			IsSure = true, LegendHide = clothing.LegendHide, Items = { clothing.Id }, Count = 1,
			Cost = { { clothing.LegendHide, 1 }, { "Cloth", clothing.Volume + clothing.Tier } },
		}
		RecipeCatalog.ById[recipe.Id] = recipe
		table.insert(RecipeCatalog.List, recipe)
		continue
	end
	local id = "Sew" .. string.sub(clothing.Id, 1, -2) -- 예: Coat32 → SewCoat3
	local recipe = RecipeCatalog.ById[id]
	if not recipe then
		if clothing.Quality then -- 수제 가죽 옷: 성능만 다른 것들 가운데 하나가 나옴
			recipe = {
				Id = id, Name = clothing.Name, Icon = clothing.Icon, Skill = "Sew", Level = 3, IsRandom = true, Items = { clothing.Id }, Count = 1,
				Cost = { { "DriedHide", clothing.Volume + 1 } },
			}
			RecipeCatalog.ById[id] = recipe
			table.insert(RecipeCatalog.List, recipe)
			continue
		end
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

-- 만드는 법을 아는지. 고급요리만 배워야 함
function RecipeCatalog.IsKnown(player: Player, recipe: any): boolean
	return not recipe.IsAdvanced or player:GetAttribute("Recipe_" .. recipe.Id) == true
end

return RecipeCatalog
