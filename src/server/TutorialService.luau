-- ServerScriptService -> TutorialService (ModuleScript)
-- 로컬 파일: src/server/TutorialService.luau
--
-- 임무(튜토리얼): 플레이어마다 따로 진행하고, 임무를 마칠 때마다 보상을 줌. 순서와 문구, 보상은 ReplicatedStorage 의 TutorialSteps
--   첫날에 시작한 사람만 함. 한 번이라도 마쳤거나 건너뛴 사람은 DataStore 에 기록해서, 다른 서버에서도 원래의 시작 물건으로 시작
--   다른 서버 코드가 한 일을 Fact 로 알려 주면, 지금 단계의 LOGIC 이 마쳤는지 판정함
--   막히지 않게: 필요한 재료와 동물이 가까이에 없으면 새로 놓고, 꼭 필요한 물건은 버릴 수 없고, 그래도 잃으면 다시 줌
-- 플레이어 속성 (다시 들어오면 RejoinService 가 되돌림)
--   TutorialMission(지금 임무 번호, 없으면 0), TutorialStep(단계), TutorialDetail(모은 개수 같은 진행 상황),
--   TutorialTarget(가야 할 자리, 없으면 nil)·TutorialTargetName, TutorialRest(기력 회복을 재기 시작한 값), TutorialFact_이름(이번 임무에서 한 횟수)
-- 클라이언트에는 GameEvent ("Tutorial", { Kind = "Reward", Mission } / { Kind = "Focus", Stat, From, To }) 를 보냄

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local AnimalService = require(ServerScriptService:WaitForChild("AnimalService"))
local CampBuilder = require(ServerScriptService:WaitForChild("CampBuilder"))
local ContainerBuilder = require(ServerScriptService:WaitForChild("ContainerBuilder"))
local LandscapeBuilder = require(ServerScriptService:WaitForChild("LandscapeBuilder"))
local WorldBuilder = require(ServerScriptService:WaitForChild("WorldBuilder"))
local BuildCatalog = require(ReplicatedStorage:WaitForChild("BuildCatalog"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local RecipeCatalog = require(ReplicatedStorage:WaitForChild("RecipeCatalog"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local TutorialSteps = require(ReplicatedStorage:WaitForChild("TutorialSteps"))

local Config = GameConfig.Tutorial
local FIRE_RANGE = 200 -- 이 거리 안에 타고 있는 모닥불이 있으면 그 불로 안내
local BURNT_RANGE = 60 -- 타는 불이 없을 때, 이 거리 안에 꺼진 모닥불이 있으면 그 불을 다시 피우게 안내
local FACT = "TutorialFact_"

local TutorialService = {}

-- OnGather: 바닥의 것을 주웠을 때, GetRoot: 살아 있는 몸통, OnOpen: 상자를 열었을 때, AddContainer: 열 수 있는 상자로 등록, Drop: 가방에 못 넣은 것을 앞에 내려놓음
type Handlers = {
	OnGather: (Player, string) -> boolean,
	GetRoot: (Player) -> BasePart?,
	OnOpen: (Player, Model) -> (),
	AddContainer: (Model) -> (),
	Drop: (Player, string, number) -> (),
}
local handlers: Handlers

local isFinished: { [number]: boolean } = {} -- UserId → 임무를 마쳤거나 건너뛰었는지
local suitcases: { [number]: Model } = {} -- UserId → 내 여행가방
local lastGiven: { [Player]: number } = {} -- 잃은 물건을 마지막으로 다시 준 시각
local fireNotices: { [Player]: string } = {} -- 불이 꺼졌다고 알려 준 단계 ("임무:단계"). 불이 다시 타면 지움
local felledTrees: { [Player]: any } = {} -- 기력 임무에서 쓰러뜨린 나무 { Position, Until(나무토막이 바닥에 떨어질 때까지) }
local targetTrees: { [Player]: any } = {} -- 기력 임무에서 베라고 가리키는 나무
local fireOutText: string? = nil -- 방금 판정한 단계에 필요한 불이 꺼져 있으면 임무 카드에 보일 말
Players.PlayerRemoving:Connect(function(player)
	lastGiven[player] = nil
	fireNotices[player] = nil
	felledTrees[player] = nil
	targetTrees[player] = nil
	WorldBuilder.ClearOwned(player.UserId) -- 다시 들어오면 새로 놓음
end)

-- 마친 기록의 저장 --------------------------------------------------------------
local TRIES = 4 -- 저장소가 답하지 않으면 이만큼 다시 함
local pendingSaves = 0
local store: DataStore? = nil
if Config.SaveFinished and (not RunService:IsStudio() or Config.SaveInStudio) then
	pcall(function()
		store = DataStoreService:GetDataStore(if RunService:IsStudio() then "Tutorial_Studio" else "Tutorial")
	end)
end

local function withRetry(run: (DataStore) -> any): any
	if not store then
		return nil
	end
	local problem
	for try = 1, TRIES do
		local isOk, result = pcall(run, store :: DataStore)
		if isOk then
			return result
		end
		problem = result
		if try < TRIES then
			task.wait(try)
		end
	end
	warn("[TutorialService] 임무 기록을 저장하거나 읽지 못했습니다: " .. tostring(problem))
	return nil
end

-- 마쳤다고 기록. 다음부터는 임무가 나오지 않음
local function setFinished(player: Player)
	local userId = player.UserId
	if isFinished[userId] then
		return
	end
	isFinished[userId] = true
	pendingSaves += 1
	task.spawn(function()
		withRetry(function(target)
			target:SetAsync("Player_" .. userId, true)
		end)
		pendingSaves -= 1
	end)
end
if store then
	game:BindToClose(function() -- 서버가 닫히기 전에 저장을 마침
		local start = os.clock()
		while pendingSaves > 0 and os.clock() - start < 20 do
			task.wait(0.1)
		end
	end)
end

local function notify(player: Player, message: string, color: string)
	GameEvent:FireClient(player, "Notify", { Message = message, Color = color })
end

local function getMission(player: Player): number
	return player:GetAttribute("TutorialMission") or 0
end

local function isAt(player: Player, mission: number, step: number?): boolean
	return getMission(player) == mission and (not step or player:GetAttribute("TutorialStep") == step)
end

local function getFact(player: Player, name: string): number
	return player:GetAttribute(FACT .. name) or 0
end

-- 가방이나 장비 칸에 이 종류의 장비가 있는지 (등급은 상관없음)
local function ownsGear(player: Player, kind: string): boolean
	for _, slotId in { "Gear1", "Gear2", "Gear3" } do
		local id = Inventory.GetEquipped(player, slotId)
		if id ~= "" and Inventory.GetKind(id) == kind then
			return true
		end
	end
	for slot = 1, Inventory.GetCapacity(player) do
		local id = Inventory.Read(player, slot)
		if id ~= "" and Inventory.GetKind(id) == kind then
			return true
		end
	end
	return false
end

-- 장비는 빈 장비 칸에, 나머지는 가방에. 가방이 가득 차면 앞에 내려놓음
local function give(player: Player, id: string, count: number)
	local item = Inventory.Items[id]
	if item.IsGear then
		for _, slotId in item.Slots do
			if Inventory.HasSlot(player, slotId) and Inventory.GetEquipped(player, slotId) == "" then
				Inventory.SetEquipped(player, slotId, id, item.Durability)
				return
			end
		end
	end
	local left = Inventory.Add(player, id, count)
	if left > 0 then
		handlers.Drop(player, id, left)
	end
end

-- 임무에 꼭 필요한 것을 잃었을 때. 연달아 받을 수 없게 간격을 둠
local function giveAgain(player: Player, id: string, count: number)
	if (player:GetAttribute("CraftName") or "") ~= "" or os.clock() - (lastGiven[player] or 0) < Config.GiveSeconds then
		return
	end
	lastGiven[player] = os.clock()
	give(player, id, count)
	local item = Inventory.Items[id]
	notify(player, string.format("%s 임무에 필요한 %s을(를) 다시 챙겼어요.", item.Icon, item.Name), "#FDE68A")
end

-- 바닥에서 주울 임무 재료. 그 사람만 보고 주울 수 있게 따로 놓아서, 다른 사람이 먼저 가져갈 수 없음
-- 가까이에 모자라면 새로 놓고, 멀리 두고 온 것은 치움. 돌려주는 값: 가장 가까운 것의 자리와 이름
local function findItem(player: Player, root: BasePart, kind: string, missing: number): (Vector3?, string?)
	if missing <= 0 then
		return nil, nil
	end
	local wanted = math.min(missing, 5)
	local count, nearest = WorldBuilder.FindPickups(kind, root.Position, Config.SearchRange, player.UserId)
	if count < wanted then
		WorldBuilder.ClearOwned(player.UserId, kind, root.Position, Config.SearchRange)
		WorldBuilder.PlaceNear(kind, wanted - count, root.Position, Config.PlaceRange, handlers.OnGather, player.UserId)
		count, nearest = WorldBuilder.FindPickups(kind, root.Position, Config.SearchRange, player.UserId)
	end
	return nearest, Inventory.Items[kind].Name
end

-- 임무의 동물이 가까이에 없으면 한 마리를 만듦. 잡은 뒤 꺼낼 것이 남았으면 그것부터
local function findAnimal(root: BasePart, kind: string, canLoot: boolean): any
	local config = Config.Animals[kind]
	return AnimalService.FindKind(kind, root.Position, Config.AnimalSearch, config.Alert ~= nil, canLoot)
		or AnimalService.SpawnNear(kind, root.Position, config.Range, config.Alert)
end

local function getAnimalTarget(animal: any): (Vector3?, string?)
	if not animal then
		return nil, nil
	end
	return animal.Position + Vector3.new(0, animal.Height, 0), (if animal.Dead then "쓰러진 " else "") .. AnimalService.GetName(animal) -- 잡은 것과 살아 있는 것의 안내가 다름 (TutorialSteps 의 TargetName)
end

-- 타고 있는 모닥불의 자리. 없으면 꺼졌다고 알리고, 모자란 나무토막 → 꺼진 모닥불 순서로 찾아 줌 (둘 다 없으면 새로 피우면 됨)
-- 이름은 TutorialSteps 의 withFire 와 맞춤
local function findFire(player: Player, root: BasePart): (Vector3?, string?)
	local fire = CampBuilder.FindNearest(root.Position, FIRE_RANGE)
	if fire then
		fireNotices[player] = nil
		return fire, "모닥불"
	end
	local burnt = CampBuilder.FindBurnt(root.Position, BURNT_RANGE)
	local need, count = if burnt then CampBuilder.GetMissingWood(burnt) else GameConfig.Camp.Fire.Wood, Inventory.Count(player, "Wood")
	fireOutText = string.format("🔥 모닥불이 꺼졌어요%s", if need > 0 then string.format(" · 나무토막 %d/%d", math.min(count, need), need) else "")
	local key = getMission(player) .. ":" .. player:GetAttribute("TutorialStep")
	if fireNotices[player] ~= key then
		fireNotices[player] = key
		notify(player, if need > 0 then string.format("🔥 모닥불이 꺼졌어요! 나무토막 %d개로 다시 피우세요.", need) else "🔥 모닥불이 꺼졌어요! 다시 피우세요.", "#FDBA74")
	end
	local target, name = findItem(player, root, "Wood", need - count)
	if not target and burnt then
		return burnt.Position, "꺼진 모닥불"
	end
	return target, name
end

local function isWearing(player: Player, slotId: string): boolean
	return Inventory.GetEquipped(player, slotId) ~= ""
end

-- 내 여행가방 ----------------------------------------------------------------
local function pickClothes(slotId: string): string?
	local choices = {}
	for id, item in Inventory.Items do
		if item.Tier == Config.SuitcaseTier and not item.IsGear and not item.Quality and not item.LegendHide and item.Slots and table.find(item.Slots, slotId) then
			table.insert(choices, id)
		end
	end
	return if #choices > 0 then choices[math.random(#choices)] else nil
end

local function getSuitcase(player: Player): Model
	local suitcase = suitcases[player.UserId]
	if suitcase then
		return suitcase
	end
	-- 비어 있는 자리. 나갔다 온 사람이 많아 자리가 모자라면 조금 옆에
	local spots = GameConfig.Containers.Suitcases
	local count = 0
	for _ in suitcases do
		count += 1
	end
	local spot, shift = spots[count % #spots + 1], (count // #spots) * 6
	local x, z = spot.X + shift, spot.Z
	local ground = Vector3.new(x, LandscapeBuilder.GetGround(x, z), z)
	suitcase = ContainerBuilder.Create("MySuitcase", CFrame.new(ground) * CFrame.Angles(0, math.rad(spot.Turn), 0), workspace:WaitForChild("FrostWorld"), handlers.OnOpen)
	local name = player.DisplayName .. "의 여행가방"
	suitcase:SetAttribute("DisplayName", name)
	suitcase:SetAttribute("OwnerId", player.UserId)
	suitcase:SetAttribute("OwnerName", player.DisplayName)
	local prompt = suitcase:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		prompt.ObjectText = name
	end
	for _, slotId in Config.Start.NoClothes do
		local id = pickClothes(slotId)
		if id then
			Inventory.Add(suitcase, id, 1)
		end
	end
	handlers.AddContainer(suitcase)
	suitcases[player.UserId] = suitcase
	return suitcase
end

-- 열 수 없는 이유. 주인 없는 상자이거나 열 수 있으면 nil
function TutorialService.GetLock(player: Player, container: Instance): string?
	local owner = container:GetAttribute("OwnerId")
	if not owner then
		return nil
	elseif owner ~= player.UserId then
		return string.format("🧳 %s님의 가방이에요. 내 가방을 찾아보세요!", container:GetAttribute("OwnerName") or "다른 사람")
	elseif isAt(player, 1) or isAt(player, 2) then
		return "🔒 지금은 다친 곳부터 치료하세요!"
	end
	return nil
end

-- 단계마다의 판정 -------------------------------------------------------------
-- 돌려주는 값: 마쳤는지, 진행 상황, 가야 할 자리, 그 이름. 마치지 않았으면 필요한 것이 근처에 있게 함
type Check = (Player, BasePart) -> (boolean, string?, Vector3?, string?)

local function progress(name: string, count: number, goal: number): string
	return string.format("%s %d/%d", name, math.min(count, goal), goal)
end

-- 제작법에 드는 재료를 얼마나 모았는지 ("나뭇가지 1/2 · 천 1/1")
local function costProgress(player: Player, recipeId: string): string
	local parts = {}
	for _, entry in RecipeCatalog.ById[recipeId].Cost do
		table.insert(parts, progress(Inventory.Items[entry[1]].Name, Inventory.Count(player, entry[1]), entry[2]))
	end
	return table.concat(parts, " · ")
end

-- 활이나 화살(id)의 재료를 모두 모았는지. 이미 만들었으면 마친 것으로 봄
local BOW_ITEMS = { "Branch", "DriedSinew", "Feather" }
local function checkMaterials(player: Player, root: BasePart, id: string): (boolean, string?, Vector3?, string?)
	if getFact(player, "Craft_" .. id) > 0 then
		return true
	end
	local need = { Branch = 0, DriedSinew = 0, Feather = 0 }
	for _, entry in RecipeCatalog.ById[id].Cost do
		need[entry[1]] += entry[2]
	end
	local parts, isDone = {}, true
	for _, material in BOW_ITEMS do
		if need[material] > 0 then
			local count = Inventory.Count(player, material)
			isDone = isDone and count >= need[material]
			table.insert(parts, progress(Inventory.Items[material].Name, count, need[material]))
		end
	end
	if isDone then
		return true
	end
	local detail = table.concat(parts, " · ")
	local sinews = Inventory.Count(player, "DriedSinew")
	if sinews < need.DriedSinew then
		giveAgain(player, "DriedSinew", need.DriedSinew - sinews)
	end
	local target, name = findItem(player, root, "Branch", need.Branch - Inventory.Count(player, "Branch"))
	if target then
		return false, detail, target, name
	end
	if Inventory.Count(player, "Feather") < need.Feather then
		local animal = findAnimal(root, "Pheasant", true)
		if animal and not animal.Dead and Inventory.Count(player, "Stone") == 0 then
			target, name = findItem(player, root, "Stone", 3)
			if target then
				return false, detail, target, name
			end
		end
		return false, detail, getAnimalTarget(animal)
	end
	return false, detail
end

-- 만들었는지. 재료를 다른 데 썼으면 다시 모으게 자리를 알려 줌
local function checkCraft(player: Player, root: BasePart, id: string): (boolean, string?, Vector3?, string?)
	if getFact(player, "Craft_" .. id) > 0 then
		return true
	end
	local _, detail, target, name = checkMaterials(player, root, id)
	return false, detail or costProgress(player, id), target, name
end

-- 건축 임무: 바닥 하나에 드는 나무토막과, 사람마다 임무로 놓은 바닥
local builtFloors: { [Player]: Model } = {}
Players.PlayerRemoving:Connect(function(player)
	builtFloors[player] = nil
end)
local function getFloorWood(player: Player): number
	for _, entry in BuildCatalog.GetCost(BuildCatalog.ById.Floor, SkillCatalog.GetLevel(player, "Build"), false) do
		if entry[1] == "Wood" then
			return entry[2]
		end
	end
	return 0
end
local function keepHammer(player: Player)
	if not ownsGear(player, "Hammer") then
		giveAgain(player, "Hammer", 1)
	end
end

local LOGIC: { { Check } } = {
	{ -- 1 추락
		function(player)
			return getFact(player, "OpenBag") > 0 or getFact(player, "UseKit") > 0
		end,
		function(player)
			if getFact(player, "UseKit") > 0 or (player:GetAttribute("HP") or 0) >= GameConfig.Health.Max then
				return true
			elseif Inventory.Count(player, "FirstAidKit") == 0 then
				giveAgain(player, "FirstAidKit", 1)
			end
			return false
		end,
	},
	{ -- 2 부목. 심폐소생술로 살아나면 골절도 나으므로 골절인지만 봄
		function(player, root)
			local need, count = 2, Inventory.Count(player, "Branch")
			local isDone = count >= need or Inventory.Count(player, "Splint") > 0 or not player:GetAttribute("Fracture")
			return isDone, progress("나뭇가지", count, need), findItem(player, root, "Branch", need - count)
		end,
		function(player, root)
			if Inventory.Count(player, "Splint") > 0 or not player:GetAttribute("Fracture") then
				return true
			end
			if Inventory.Count(player, "Cloth") == 0 then
				giveAgain(player, "Cloth", 1)
			end
			return false, costProgress(player, "Splint"), findItem(player, root, "Branch", 2 - Inventory.Count(player, "Branch"))
		end,
		function(player)
			if not player:GetAttribute("Fracture") then
				return true
			elseif Inventory.Count(player, "Splint") == 0 then
				giveAgain(player, "Splint", 1)
			end
			return false
		end,
	},
	{ -- 3 옷
		function(player)
			local suitcase = getSuitcase(player)
			return getFact(player, "OpenSuitcase") > 0, nil, suitcase:GetPivot().Position, "내 여행가방"
		end,
		function(player)
			local suitcase = getSuitcase(player)
			local isEmpty = Inventory.CountAll(suitcase) == 0
			return isWearing(player, "Jumper"), nil, if isEmpty then nil else suitcase:GetPivot().Position, "내 여행가방"
		end,
		function(player)
			return getFact(player, "CheckGear") > 0
		end,
	},
	{ -- 4 불
		function(player, root)
			local goal, count = GameConfig.Camp.Fire.Wood, Inventory.Count(player, "Wood")
			local target, name = findItem(player, root, "Wood", goal - count)
			return count >= goal or getFact(player, "Fire") > 0, progress("나무토막", count, goal), target, name
		end,
		function(player, root)
			local goal, count = GameConfig.Camp.Fire.Wood, Inventory.Count(player, "Wood")
			return getFact(player, "Fire") > 0, progress("나무토막", count, goal), findItem(player, root, "Wood", goal - count)
		end,
	},
	{ -- 5 요리
		function(player, root)
			local goal, count = RecipeCatalog.ById.MushroomStirFry.Cost[1][2], Inventory.Count(player, "EdibleMushroom")
			if count >= goal or getFact(player, "Craft_MushroomStirFry") > 0 then
				return true
			end
			return false, progress("식용버섯", count, goal), findItem(player, root, "EdibleMushroom", goal - count)
		end,
		function(player, root)
			if getFact(player, "Craft_MushroomStirFry") > 0 then
				return true
			elseif Inventory.Count(player, "FryingPan") == 0 then
				giveAgain(player, "FryingPan", 1)
			end
			local target, name = findItem(player, root, "EdibleMushroom", RecipeCatalog.ById.MushroomStirFry.Cost[1][2] - Inventory.Count(player, "EdibleMushroom"))
			local detail = costProgress(player, "MushroomStirFry")
			if target then
				return false, detail, target, name
			end
			return false, detail, findFire(player, root)
		end,
		function(player)
			if getFact(player, "EatStirFry") > 0 then
				return true
			elseif Inventory.Count(player, "MushroomStirFry") == 0 then
				giveAgain(player, "MushroomStirFry", 1)
			end
			return false
		end,
	},
	{ -- 6 기력
		function(player, root)
			if getFact(player, "Chop") > 0 then
				return true
			elseif not ownsGear(player, "Axe") then
				giveAgain(player, "Axe", 1)
			end
			-- 처음 정한 나무를 계속 가리킴. 다른 사람이 먼저 베었을 때만 가까운 다른 나무로 바꿈
			local tree = targetTrees[player]
			if not tree or not WorldBuilder.IsStanding(tree) then
				tree = WorldBuilder.FindNearestTree(root.Position)
				targetTrees[player] = tree
			end
			return false, nil, if tree then tree.Home.Position else nil, "나무"
		end,
		function(player, root)
			if getFact(player, "Feed") > 0 then
				return true
			end
			local goal, count = Config.FeedWood, Inventory.Count(player, "Wood")
			if not CampBuilder.FindNearest(root.Position, FIRE_RANGE) then -- 불이 꺼졌으면 다시 피울 것까지
				local burnt = CampBuilder.FindBurnt(root.Position, BURNT_RANGE)
				goal += if burnt then CampBuilder.GetMissingWood(burnt) else GameConfig.Camp.Fire.Wood
			end
			local detail = progress("나무토막", count, goal)
			if count >= goal then
				return false, detail, findFire(player, root)
			end
			-- 쓰러진 나무에서 나온 나무토막부터 (다른 사람도 주울 수 있음). 없으면 새로 놓음
			local _, dropped = WorldBuilder.FindPickups("Wood", root.Position, Config.SearchRange)
			local felled = felledTrees[player]
			if not dropped and felled and os.clock() < felled.Until then
				dropped = felled.Position -- 나무가 쓰러지는 중이라 나무토막이 아직 바닥에 없음
			end
			if dropped then
				return false, detail, dropped, Inventory.Items.Wood.Name
			end
			return false, detail, findItem(player, root, "Wood", goal - count)
		end,
		function(player, root)
			local stamina = player:GetAttribute("Stamina") or 0
			local from = math.min(player:GetAttribute("TutorialRest") or stamina, stamina)
			player:SetAttribute("TutorialRest", from)
			local goal = math.min(GameConfig.Stamina.Max, from + Config.RestGain)
			if player:GetAttribute("Resting") == "Fire" and stamina >= goal then
				return true
			end
			local target, name = findFire(player, root)
			return false, string.format("기력 %d/%d", stamina, math.ceil(goal)), target, name
		end,
	},
	{ -- 7 활을 먼저, 그다음 화살
		function(player, root)
			return checkMaterials(player, root, "Bow")
		end,
		function(player, root)
			return checkCraft(player, root, "Bow")
		end,
		function(player, root)
			return checkMaterials(player, root, "Arrow")
		end,
		function(player, root)
			return checkCraft(player, root, "Arrow")
		end,
	},
	{ -- 8 사냥
		function(player, root)
			if getFact(player, "Kill_Rabbit_Bow") > 0 then
				return true
			end
			if not ownsGear(player, "Bow") then
				giveAgain(player, "Bow", 1)
			elseif Inventory.Count(player, "Arrow") == 0 then
				giveAgain(player, "Arrow", Config.Arrows)
			end
			return false, nil, getAnimalTarget(findAnimal(root, "Rabbit", false))
		end,
		function(player, root)
			if getFact(player, "Loot_Rabbit") > 0 then
				return true
			end
			local animal = findAnimal(root, "Rabbit", true)
			if (not animal or not animal.Dead) and Inventory.Count(player, "Meat") > 0 then
				return true -- 잡은 토끼가 사라졌어도 고기가 있으면 넘어감
			end
			if animal and not animal.Dead and Inventory.Count(player, "Arrow") == 0 then
				giveAgain(player, "Arrow", Config.Arrows)
			end
			return false, nil, getAnimalTarget(animal)
		end,
		function(player, root)
			if getFact(player, "Cook_Meat") > 0 then
				return true
			end
			local target, name = findItem(player, root, "Meat", 1 - Inventory.Count(player, "Meat"))
			if target then
				return false, nil, target, name
			end
			return false, nil, findFire(player, root)
		end,
	},
	{ -- 9 건축
		function(player, root)
			local goal, count = getFloorWood(player), Inventory.Count(player, "Wood")
			if count >= goal or getFact(player, "Built_Floor") > 0 then
				return true
			end
			return false, progress("나무토막", count, goal), findItem(player, root, "Wood", goal - count)
		end,
		function(player, root)
			if getFact(player, "Built_Floor") > 0 then
				return true
			end
			keepHammer(player)
			local goal, count = getFloorWood(player), Inventory.Count(player, "Wood")
			return false, progress("나무토막", count, goal), findItem(player, root, "Wood", goal - count)
		end,
		function(player, root)
			local floor = builtFloors[player]
			if getFact(player, "Removed_Floor") > 0 or (floor and not floor.Parent) then
				return true -- 다른 사람이 먼저 부쉈어도 넘어감
			end
			keepHammer(player)
			-- 놓은 바닥에서 멀어졌을 때만 자리를 알려 줌
			local position = floor and floor:GetPivot().Position
			if position and ((position - root.Position) * Vector3.new(1, 0, 1)).Magnitude > BuildCatalog.Reach then
				return false, nil, position, "바닥"
			end
			return false
		end,
	},
}

-- 진행 -----------------------------------------------------------------------
local function setMission(player: Player, mission: number)
	for name in player:GetAttributes() do
		if string.sub(name, 1, #FACT) == FACT then
			player:SetAttribute(name, nil)
		end
	end
	targetTrees[player] = nil
	player:SetAttribute("TutorialRest", nil)
	player:SetAttribute("TutorialTarget", nil)
	player:SetAttribute("TutorialDetail", "")
	player:SetAttribute("TutorialStep", 1)
	player:SetAttribute("TutorialMission", mission)
	if mission == 0 then
		WorldBuilder.ClearOwned(player.UserId) -- 줍지 않고 남은 임무 재료
	end
end

local function giveReward(player: Player, mission: number)
	for _, reward in TutorialSteps[mission].Reward do
		give(player, reward.Id, reward.Count)
	end
end

local function finishMission(player: Player)
	local mission = getMission(player)
	giveReward(player, mission)
	GameEvent:FireClient(player, "Tutorial", { Kind = "Reward", Mission = mission })
	if mission >= #TutorialSteps then
		setFinished(player)
		setMission(player, 0)
	else
		setMission(player, mission + 1)
	end
end

local function evaluate(player: Player)
	local mission = getMission(player)
	if mission == 0 or player:GetAttribute("Downed") or player:GetAttribute("Editing") or workspace:GetAttribute("Phase") == "Over" then
		return
	end
	local root = handlers.GetRoot(player)
	if not root then
		return
	end
	local step = player:GetAttribute("TutorialStep") or 1
	fireOutText = nil
	local isDone, detail, target, name = LOGIC[mission][step](player, root)
	if isDone then
		if step >= #LOGIC[mission] then
			finishMission(player)
		else
			player:SetAttribute("TutorialTarget", nil)
			player:SetAttribute("TutorialDetail", "")
			player:SetAttribute("TutorialStep", step + 1)
		end
		return
	end
	player:SetAttribute("TutorialDetail", fireOutText or detail or "")
	player:SetAttribute("TutorialTargetName", name or "")
	player:SetAttribute("TutorialTarget", target)
end

-- 1초마다: 재료를 모으거나 자리를 옮긴 것을 확인
local waited = 0
function TutorialService.Step(dt: number)
	waited += dt
	if waited < 1 then
		return
	end
	waited = 0
	for _, player in Players:GetPlayers() do
		if getMission(player) > 0 then
			getSuitcase(player)
			evaluate(player)
		end
	end
end

-- 이번 임무에서 한 일을 셈. 임무에 상관없는 것은 무시됨
function TutorialService.Fact(player: Player, name: string)
	if getMission(player) > 0 then
		player:SetAttribute(FACT .. name, getFact(player, name) + 1)
		evaluate(player)
	end
end

-- 부품을 다 지었을 때와 철거했을 때 (BuildService)
function TutorialService.OnBuilt(player: Player, id: string, model: Model)
	if id == "Floor" and getMission(player) > 0 then
		builtFloors[player] = model
	end
	TutorialService.Fact(player, "Built_" .. id)
end

function TutorialService.OnRemoved(player: Player, id: string)
	if isAt(player, 9, 3) then -- 바닥을 놓기 전에 부순 것은 세지 않음
		TutorialService.Fact(player, "Removed_" .. id)
	end
end

function TutorialService.OnCrafted(player: Player, recipeId: string)
	TutorialService.Fact(player, "Craft_" .. recipeId)
end

local function burnLong(camp: any)
	CampBuilder.AddSeconds(camp, math.max(0, Config.FireSeconds - CampBuilder.GetSeconds(camp)))
end

-- 불 피우기에 성공했을 때. 불 임무에서 피운 모닥불은 다음 임무들까지 쓸 수 있게 오래 타게 함
function TutorialService.OnLit(player: Player, camp: any)
	if isAt(player, 4) then
		burnLong(camp)
	end
end

-- 나무토막을 넣는 단계에서는 이미 오래 타는 불에도 넣을 수 있음 (가득 찼다고 막히지 않게)
function TutorialService.CanOverfeed(player: Player): boolean
	return isAt(player, 6, 2)
end

local function focus(player: Player, stat: string, from: number)
	GameEvent:FireClient(player, "Tutorial", { Kind = "Focus", Stat = stat, From = from, To = player:GetAttribute(stat) or 0 })
end

-- 불에 나무토막을 넣었을 때. camp: 작은 모닥불이면 그 불.
function TutorialService.OnFeed(player: Player, camp: any)
	if not isAt(player, 6, 2) then
		return
	end
	if camp then
		burnLong(camp)
	end
	TutorialService.Fact(player, "Feed")
end

function TutorialService.OnEat(player: Player, id: string, before: number)
	if id == "MushroomStirFry" and isAt(player, 5) then
		focus(player, "Hunger", before)
		TutorialService.Fact(player, "EatStirFry")
	end
end

-- 나무를 쓰러뜨렸을 때: 임무에서는 기력이 눈에 띄게 줄어듦. 줄어든 기력을 바로 보여 줌
function TutorialService.OnChop(player: Player, position: Vector3)
	if isAt(player, 6, 1) then
		local before = player:GetAttribute("Stamina") or 0
		player:SetAttribute("Stamina", math.min(before, Config.ChopStamina))
		felledTrees[player] = { Position = position, Until = os.clock() + 3 }
		focus(player, "Stamina", before)
		notify(player, "⚡ 나무를 하면서 기력이 감소했어요. 나무토막을 넣은 다음 불 앞에서 쉬면서 채우세요!", "#FDE68A")
		TutorialService.Fact(player, "Chop")
	end
end

-- 임무 중에 잡은 동물에서 항상 정해진 만큼 나오는 것의 개수. 정해진 것이 없으면 nil
function TutorialService.GetLootCount(player: Player, animalKind: string, id: string): number?
	return if getMission(player) == 7 and animalKind == "Pheasant" and id == "Feather" then Config.PheasantFeathers else nil
end

-- 상자에서 꺼냈을 때
function TutorialService.OnTake(player: Player, container: Instance, id: string)
	if container.Name == "Rabbit" and id == "Meat" then
		TutorialService.Fact(player, "Loot_Rabbit")
	end
end

-- 임무에 쓰는 물건이라서 버리거나 분해하거나 상자에 넣을 수 없는지
local KEPT: { { string } } = {
	{ "FirstAidKit", "Branch", "Cloth" }, { "Branch", "Cloth", "Splint" }, {}, {}, { "FryingPan", "MushroomStirFry" },
	{ "Axe" }, { "Bow", "Arrow", "DriedSinew" }, { "Bow", "Arrow" }, { "Hammer" },
}
function TutorialService.IsKept(player: Player, id: string): boolean
	local mission = getMission(player)
	if mission == 0 or id == "" then
		return false
	end
	local item = Inventory.Items[id]
	local isJumper = mission == 3 and item ~= nil and item.Slots ~= nil and table.find(item.Slots, "Jumper") ~= nil
	if isJumper or table.find(KEPT[mission], Inventory.GetKind(id)) then
		notify(player, "📌 임무에 필요한 물건이라 지금은 가지고 있어야 해요!", "#FCA5A5")
		return true
	end
	return false
end

-- 벗으면 안 되는 옷인지: 장비 창에서 점퍼를 확인하는 동안
function TutorialService.IsWornKept(player: Player, slotId: any): boolean
	if slotId == "Jumper" and isAt(player, 3, 3) then
		notify(player, "📌 점퍼를 확인하는 중이에요. 지금은 입고 있으세요!", "#FCA5A5")
		return true
	end
	return false
end

-- 확률과 상관없이 성공하는지 (배우는 동안 실패해서 재료를 잃지 않게)
function TutorialService.IsSure(player: Player, id: string): boolean
	local mission = getMission(player)
	if id == "Fire" then
		return mission > 0
	end
	if id == "Throw" then
		return mission == 7 -- 돌로 꿩을 잡는 임무. 바꾸면 클라이언트의 ThrowAim 도
	end
	return (mission == 2 and id == "Splint") or (mission == 7 and (id == "Bow" or id == "Arrow"))
end

-- 처음 두 임무에서는 부목의 재료를 다른 데 쓰지 않게 함
function TutorialService.GetCraftBlock(player: Player, recipeId: string): string?
	if (isAt(player, 1) or isAt(player, 2)) and recipeId ~= "Splint" then
		return "📌 지금은 부목부터 만드세요!"
	end
	return nil
end

-- 구급상자를 쓰기 전에는 HP 가 저절로 차지 않음 (가득 차면 구급상자를 쓸 수 없으므로)
function TutorialService.HoldsHP(player: Player): boolean
	return isAt(player, 1)
end

-- 시작과 끝 -------------------------------------------------------------------
-- 저장된 기록을 읽음. 이미 마친 사람인데 방금 첫 임무가 시작됐으면 임무를 거두고 restart 를 부름
-- 기다리는 동안 게임이 멈추지 않게 따로 읽음. 읽지 못하면 임무를 그대로 함
function TutorialService.LoadRecord(player: Player, restart: ((Player) -> ())?)
	if not store or isFinished[player.UserId] then
		return
	end
	task.spawn(function()
		local isDone = withRetry(function(target)
			return target:GetAsync("Player_" .. player.UserId)
		end)
		if isDone ~= true then
			return
		end
		isFinished[player.UserId] = true
		if restart and player.Parent and isAt(player, 1, 1) then
			local suitcase = suitcases[player.UserId]
			if suitcase then
				suitcase:Destroy()
				suitcases[player.UserId] = nil
			end
			restart(player)
		end
	end)
end

-- 모두 임무를 건너뛰는 설정인지. 원래의 시작 물건 없이, 임무에서 얻는 것만 가지고 시작함
function TutorialService.IsSkipped(): boolean
	return Config.Skip
end

-- 이번 판에 임무를 하는지. 새 판이나 처음 들어왔을 때 부름. 하지 않으면 원래의 시작 물건을 줌
function TutorialService.IsNew(player: Player, nights: number): boolean
	setMission(player, 0)
	return Config.Enabled and not TutorialService.IsSkipped() and nights == 0 and not isFinished[player.UserId]
end

-- first 번째 임무의 앞까지 마친 상태로 만듦 (보상을 받고, 다친 곳이 낫고, 여행가방의 옷을 입고, 만든 활과 화살을 가짐)
local function completeBefore(player: Player, first: number)
	player:SetAttribute("Fracture", first <= 2)
	if first > 1 then
		player:SetAttribute("HP", GameConfig.Health.Max)
		Inventory.Remove(player, "FirstAidKit", Inventory.Count(player, "FirstAidKit")) -- 임무 1에서 쓴 것으로
	end
	for mission = 1, first - 1 do
		giveReward(player, mission)
	end
	if first > 3 then
		local suitcase = suitcases[player.UserId]
		for _, slotId in Config.Start.NoClothes do
			local id = pickClothes(slotId)
			for slot = 1, if suitcase then Inventory.GetCapacity(suitcase) else 0 do -- 내 여행가방이 이미 있으면 거기에 든 옷을 꺼내 입음
				local packed = Inventory.Read(suitcase, slot)
				local item = Inventory.Items[packed]
				if item and item.Slots and table.find(item.Slots, slotId) then
					id = packed
					Inventory.Write(suitcase, slot, "", 0)
					break
				end
			end
			if id then
				Inventory.SetEquipped(player, slotId, id, Inventory.Items[id].Durability)
			end
		end
	end
	if first > 7 then
		give(player, "Bow", 1)
		give(player, "Arrow", Config.Arrows)
	end
end

local function startAt(player: Player, first: number)
	completeBefore(player, first)
	setMission(player, first)
end

-- 임무를 건너뛸 때(Skip): 임무 없이, 임무를 하면서 얻는 것과 마칠 때마다 받는 보상을 모두 줌. 가방과 장착 칸을 비운 뒤에 부름
function TutorialService.GiveAll(player: Player)
	completeBefore(player, #TutorialSteps + 1)
end

-- 가방과 옷을 모두 정한 뒤 첫 임무를 시작
function TutorialService.Begin(player: Player)
	player:SetAttribute("Hunger", Config.Start.Hunger)
	player:SetAttribute("HP", Config.Start.HP)
	startAt(player, if RunService:IsStudio() then math.clamp(Config.StudioMission, 1, #TutorialSteps) else 1)
end

-- 임무 1의 시작 패널에서 고른 임무부터 시작. 아직 아무것도 하지 않았을 때만 (보상을 여러 번 받지 못하게)
function TutorialService.ChooseStart(player: Player, mission: any)
	if not Config.CanChooseStart or not isAt(player, 1, 1) or typeof(mission) ~= "number" or mission % 1 ~= 0 or mission < 2 or mission > #TutorialSteps then
		return
	end
	startAt(player, mission)
end

-- 남은 임무를 모두 건너뜀. 보상은 모두 받음. 아무 임무도 하지 않고 "바로 시작"했으면 골절 없이 시작
function TutorialService.Skip(player: Player)
	local mission = getMission(player)
	if mission == 0 then
		return
	end
	local isDirect = isAt(player, 1, 1)
	if isDirect and Inventory.Count(player, "FirstAidKit") == 0 then -- "바로 시작": 구급상자 1개는 꼭 가지고 시작
		give(player, "FirstAidKit", 1)
	end
	if not isDirect and player:GetAttribute("Fracture") and Inventory.Count(player, "Splint") == 0 then
		give(player, "Splint", 1)
	end
	for index = mission, #TutorialSteps do
		giveReward(player, index)
	end
	-- 보상의 도끼와 망치를 장착하고 남은 장비 칸에 가방의 곡괭이를 장착 (GameConfig.Gear.Start 와 같은 구성)
	for slot = 1, Inventory.GetCapacity(player) do
		local id, _, durability = Inventory.Read(player, slot)
		if id == "Pickaxe" then
			for _, slotId in Inventory.Items[id].Slots do
				if Inventory.GetEquipped(player, slotId) == "" then
					Inventory.Write(player, slot, "", 0)
					Inventory.SetEquipped(player, slotId, id, durability or Inventory.Items[id].Durability)
					break
				end
			end
			break
		end
	end
	setFinished(player)
	setMission(player, 0)
	if isDirect then
		player:SetAttribute("Fracture", false) -- 임무를 끝낸 뒤에 바꿔야 치료 알림(SkillNotice)이 나오지 않음
	end
	notify(player, "📋 임무를 건너뛰고 남은 보상을 모두 받았어요! 비행기 옆의 내 여행가방도 열 수 있어요.", "#FDE68A")
end

-- 새 판: 지난 판의 여행가방을 치움
function TutorialService.Reset()
	for _, suitcase in suitcases do
		suitcase:Destroy()
	end
	table.clear(suitcases)
end

function TutorialService.Setup(newHandlers: Handlers)
	handlers = newHandlers
	workspace:SetAttribute("CanChooseMission", Config.CanChooseStart) -- 시작 패널(TutorialUI)이 봄
end

return TutorialService
