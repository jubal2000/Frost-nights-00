-- ServerScriptService -> ChestLoot (ModuleScript)
-- 로컬 파일: src/server/ChestLoot.luau
--
-- 낚시로 건진 상자에서 무엇이 나올지 정함. 설정은 GameConfig.Fishing.Chest
--   "FishedChest"(건져 올린 상자): 첫 물건은 옷이나 도구, 나머지는 낮은 등급의 옷. 같은 물건은 한 번만 나옴
--   "FancyChest"(화려한 상자): 언제나 2등급 이상의 옷이나 도구 1개와, 음식이나 요리 1개
-- 화려한 상자는 유료 미끼로 얻으므로, 물건마다의 확률을 구입하기 전에 보여 줘야 함.
-- 그래서 확률표(odds)를 먼저 만들고, 뽑을 때도 보여 줄 때도 같은 표를 씀

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local RecipeCatalog = require(ReplicatedStorage:WaitForChild("RecipeCatalog"))

local Config = GameConfig.Fishing.Chest

local ChestLoot = {}

type Odds = { { Id: string, Chance: number } }

-- 등급 → 그 등급의 옷 Id 목록
local clothesByTier: { { string } } = {}
for id, item in Inventory.Items do
	if item.Tier and not item.IsGear then
		clothesByTier[item.Tier] = clothesByTier[item.Tier] or {}
		table.insert(clothesByTier[item.Tier], id)
	end
end

-- 등급 비중(weights)대로 옷을 확률표에 더함. share: 이 옷들이 차지하는 전체 확률
local function addClothes(odds: Odds, weights: { [number]: number }, share: number)
	local total = 0
	for _, weight in weights do
		total += weight
	end
	for tier, weight in weights do
		for _, id in clothesByTier[tier] do
			table.insert(odds, { Id = id, Chance = share * weight / total / #clothesByTier[tier] })
		end
	end
end

-- 아이템 Id → 비중 목록을 확률표에 더함. share: 이 아이템들이 차지하는 전체 확률
local function addItems(odds: Odds, weights: { [string]: number }, share: number)
	local total = 0
	for _, weight in weights do
		total += weight
	end
	for id, weight in weights do
		table.insert(odds, { Id = id, Chance = share * weight / total })
	end
end

-- 옷과 도구를 함께 더함. 도구는 ToolChance 의 확률이고, 등급 비중(weights)은 옷과 도구가 같음
local function addEquipment(odds: Odds, weights: { [number]: number }, share: number)
	addClothes(odds, weights, share * (1 - Config.ToolChance))
	local tools: { [string]: number } = {}
	for tier, tierWeight in weights do
		for kind, weight in GameConfig.Gear.Weights do
			tools[Inventory.GetGearId(kind, tier)] = weight * tierWeight
		end
	end
	addItems(odds, tools, share * Config.ToolChance)
end

-- 건져 올린 상자의 첫 물건
local normalOdds: Odds = {}
addEquipment(normalOdds, { [4] = 1 }, Config.Tier4Chance)
addEquipment(normalOdds, Config.Tiers, 1 - Config.Tier4Chance)
-- 건져 올린 상자의 나머지 물건
local lowOdds: Odds = {}
addClothes(lowOdds, Config.OtherTiers, 1)

-- 화려한 상자의 옷이나 도구
local fancyOdds: Odds = {}
addEquipment(fancyOdds, { [5] = 1 }, Config.FancyTier5Chance)
addEquipment(fancyOdds, { [4] = 1 }, Config.FancyTier4Chance)
addEquipment(fancyOdds, Config.FancyTiers, 1 - Config.FancyTier5Chance - Config.FancyTier4Chance)
-- 화려한 상자의 음식과 요리
local dishes: { [string]: number } = {}
for _, recipe in RecipeCatalog.List do
	if recipe.Skill == "Cook" then
		dishes[recipe.Items[1]] = 1
	end
end
local foodOdds: Odds = {}
addItems(foodOdds, dishes, Config.FancyDishChance)
addItems(foodOdds, GameConfig.FoodWeights, 1 - Config.FancyDishChance)

local function pick(odds: Odds): string
	local roll = math.random()
	for _, entry in odds do
		roll -= entry.Chance
		if roll < 0 then
			return entry.Id
		end
	end
	return odds[#odds].Id
end

-- 상자 하나에 들어갈 물건들의 Id. 아무것도 안 나왔으면 해초만 들어 있음
function ChestLoot.Roll(kind: string): { string }
	if kind == "FancyChest" then
		return { pick(fancyOdds), pick(foodOdds) }
	end
	local result: { string } = {}
	for index = 1, math.random(Config.Items[1], Config.Items[2]) do
		for _ = 1, 30 do
			local id = pick(if index == 1 then normalOdds else lowOdds)
			if not table.find(result, id) then
				table.insert(result, id)
				break
			end
		end
	end
	if #result == 0 then
		for _ = 1, math.random(Config.EmptySeaweed[1], Config.EmptySeaweed[2]) do
			table.insert(result, "Seaweed")
		end
	end
	return result
end

-- 화려한 상자의 확률표 (구입 창에 보여 줌). 옷과 도구(IsFood = false)끼리, 먹을 것끼리 각각 더하면 100%
function ChestLoot.GetFancyOdds(): { { Id: string, Chance: number, IsFood: boolean } }
	local list = {}
	for _, entry in fancyOdds do
		table.insert(list, { Id = entry.Id, Chance = entry.Chance, IsFood = false })
	end
	for _, entry in foodOdds do
		table.insert(list, { Id = entry.Id, Chance = entry.Chance, IsFood = true })
	end
	table.sort(list, function(a, b) -- 높은 등급부터 낮은 등급 순서로, 그다음 먹을 것
		local tierA, tierB = Inventory.Items[a.Id].Tier or 0, Inventory.Items[b.Id].Tier or 0
		if tierA ~= tierB then
			return tierA > tierB
		end
		return a.Id < b.Id
	end)
	return list
end

return ChestLoot
