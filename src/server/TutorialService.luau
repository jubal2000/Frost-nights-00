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
--   TutorialGuideOff(추락 안내에서 "튜토리얼 보기"를 껐는지. 임무는 그대로 하고 버튼 안내만 나오지 않음)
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
Players.PlayerRemoving:Connect(function(player)
	lastGiven[player] = nil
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
			if Inventory.GetEquipped(player, slotId) == "" then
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

-- 바닥에서 주울 것이 가까이에 모자라면 새로 놓음. 돌려주는 값: 가장 가까운 것의 자리와 이름
local function findItem(root: BasePart, kind: string, missing: number): (Vector3?, string?)
	if missing <= 0 then
		return nil, nil
	end
	local wanted = math.min(missing, 5)
	local count, nearest = WorldBuilder.FindPickups(kind, root.Position, Config.SearchRange)
	if count < wanted then
		WorldBuilder.PlaceNear(kind, wanted - count, root.Position, Config.PlaceRange, handlers.OnGather)
		count, nearest = WorldBuilder.FindPickups(kind, root.Position, Config.SearchRange)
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
	return animal.Position + Vector3.new(0, animal.Height, 0), AnimalService.GetName(animal)
end

-- 타고 있는 모닥불의 자리. 없으면 다시 피울 땔감을 찾아 줌
local function findFire(player: Player, root: BasePart): (Vector3?, string?)
	local fire = CampBuilder.FindNearest(root.Position, FIRE_RANGE)
	if fire then
		return fire, "모닥불"
	end
	return findItem(root, "Wood", GameConfig.Camp.Fire.Wood - Inventory.Count(player, "Wood"))
end

local function isWearing(player: Player, slotId: string): boolean
	return Inventory.GetEquipped(player, slotId) ~= ""
end

-- 내 여행가방 ----------------------------------------------------------------
local function pickClothes(slotId: string): string?
	local choices = {}
	for id, item in Inventory.Items do
		if item.Tier == Config.SuitcaseTier and not item.IsGear and item.Slots and table.find(item.Slots, slotId) then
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

-- 활과 화살 가운데 아직 만들지 않은 것에 드는 재료
local BOW_ITEMS = { "Branch", "Cloth", "Feather" }
local function getBowCost(player: Player): { [string]: number }
	local need = { Branch = 0, Cloth = 0, Feather = 0 }
	for _, id in { "Bow", "Arrow" } do
		if getFact(player, "Craft_" .. id) == 0 then
			for _, entry in RecipeCatalog.ById[id].Cost do
				need[entry[1]] += entry[2]
			end
		end
	end
	return need
end

local function checkBow(player: Player, root: BasePart): (boolean, string?, Vector3?, string?)
	local need = getBowCost(player)
	local parts, isDone = {}, true
	for _, id in BOW_ITEMS do
		if need[id] > 0 then
			local count = Inventory.Count(player, id)
			isDone = isDone and count >= need[id]
			table.insert(parts, progress(Inventory.Items[id].Name, count, need[id]))
		end
	end
	if isDone then
		return true
	end
	local detail = table.concat(parts, " · ")
	if Inventory.Count(player, "Cloth") < need.Cloth then
		giveAgain(player, "Cloth", 1)
	end
	local target, name = findItem(root, "Branch", need.Branch - Inventory.Count(player, "Branch"))
	if target then
		return false, detail, target, name
	end
	if Inventory.Count(player, "Feather") < need.Feather then
		local animal = findAnimal(root, "Pheasant", true)
		if animal and not animal.Dead and Inventory.Count(player, "Stone") == 0 then
			target, name = findItem(root, "Stone", 3)
			if target then
				return false, detail, target, name
			end
		end
		return false, detail, getAnimalTarget(animal)
	end
	return false, detail
end

-- 아직 짓지 않은 것과 거기에 드는 땔감
local HOUSE = {
	{ Id = "Floor", Name = "바닥", Kinds = { "Floor" }, Goal = Config.Floors },
	{ Id = "Wall", Name = "벽", Kinds = { "Wall", "StoneWall", "WindowWall", "StoneWindow" }, Goal = 1 },
	{ Id = "DoorWall", Name = "문", Kinds = { "DoorWall", "StoneDoor" }, Goal = 1 },
	{ Id = "Roof", Name = "지붕", Kinds = { "Roof" }, Goal = 1 },
}
local function getBuilt(player: Player, part: any): number
	local count = 0
	for _, id in part.Kinds do
		count += getFact(player, "Built_" .. id)
	end
	return count
end
local function getHouseWood(player: Player): number
	local wood = 0
	for _, part in HOUSE do
		local left = math.max(0, part.Goal - getBuilt(player, part))
		for _, entry in BuildCatalog.GetCost(BuildCatalog.ById[part.Id], SkillCatalog.GetLevel(player, "Build"), false) do
			wood += if entry[1] == "Wood" then entry[2] * left else 0
		end
	end
	return wood
end
local function checkBuilt(player: Player, root: BasePart, first: number, last: number): (boolean, string?, Vector3?, string?)
	local parts, isDone = {}, true
	for index = first, last do
		local part = HOUSE[index]
		local count = getBuilt(player, part)
		isDone = isDone and count >= part.Goal
		table.insert(parts, progress(part.Name, count, part.Goal))
	end
	if isDone then
		return true
	end
	if not ownsGear(player, "Hammer") then
		giveAgain(player, "Hammer", 1)
	end
	-- 남은 것을 지을 땔감이 모자랄 때만 땔감 자리를 알려 줌
	local wood, count = getHouseWood(player), Inventory.Count(player, "Wood")
	table.insert(parts, progress("땔감", count, wood))
	return false, table.concat(parts, " · "), findItem(root, "Wood", wood - count)
end

local function checkSpot(kind: string): Check
	return function(player, root)
		if getFact(player, "Spot_" .. kind) > 0 then
			return true
		end
		if not ownsGear(player, "Rifle") then
			giveAgain(player, "Rifle", 1)
		elseif Inventory.Count(player, "Bullet") == 0 then
			giveAgain(player, "Bullet", 5)
		end
		return false, nil, getAnimalTarget(findAnimal(root, kind, false))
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
			return isDone, progress("나뭇가지", count, need), findItem(root, "Branch", need - count)
		end,
		function(player, root)
			if Inventory.Count(player, "Splint") > 0 or not player:GetAttribute("Fracture") then
				return true
			end
			if Inventory.Count(player, "Cloth") == 0 then
				giveAgain(player, "Cloth", 1)
			end
			return false, costProgress(player, "Splint"), findItem(root, "Branch", 2 - Inventory.Count(player, "Branch"))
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
			local goal, count = GameConfig.Camp.Fire.Wood + Config.FeedWood, Inventory.Count(player, "Wood")
			local target, name = findItem(root, "Wood", goal - count)
			return count >= goal or getFact(player, "Fire") > 0, progress("땔감", count, goal), target, name
		end,
		function(player, root)
			local goal, count = GameConfig.Camp.Fire.Wood, Inventory.Count(player, "Wood")
			return getFact(player, "Fire") > 0, progress("땔감", count, goal), findItem(root, "Wood", goal - count)
		end,
		function(player, root)
			if getFact(player, "Feed") > 0 then
				return true
			end
			local count = Inventory.Count(player, "Wood")
			if not CampBuilder.FindNearest(root.Position, FIRE_RANGE) then -- 불이 꺼져서 다시 피워야 함
				return false, progress("땔감", count, GameConfig.Camp.Fire.Wood), findFire(player, root)
			end
			local detail = progress("땔감", count, Config.FeedWood)
			if count < Config.FeedWood then
				return false, detail, findItem(root, "Wood", Config.FeedWood)
			end
			return false, detail, findFire(player, root)
		end,
	},
	{ -- 5 요리
		function(player, root)
			local goal, count = RecipeCatalog.ById.MushroomStirFry.Cost[1][2], Inventory.Count(player, "EdibleMushroom")
			if count >= goal or getFact(player, "Craft_MushroomStirFry") > 0 then
				return true
			end
			return false, progress("식용버섯", count, goal), findItem(root, "EdibleMushroom", goal - count)
		end,
		function(player, root)
			if getFact(player, "Craft_MushroomStirFry") > 0 then
				return true
			elseif Inventory.Count(player, "FryingPan") == 0 then
				giveAgain(player, "FryingPan", 1)
			end
			local target, name = findItem(root, "EdibleMushroom", RecipeCatalog.ById.MushroomStirFry.Cost[1][2] - Inventory.Count(player, "EdibleMushroom"))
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
			return false, nil, WorldBuilder.FindNearestTree(root.Position), "나무"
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
	{ checkBow, -- 7 활
		function(player, root)
			local bow, arrow = getFact(player, "Craft_Bow"), getFact(player, "Craft_Arrow")
			if bow > 0 and arrow > 0 then
				return true
			end
			local _, _, target, name = checkBow(player, root) -- 재료를 다른 데 썼으면 다시 모으게
			return false, progress("활", bow, 1) .. " · " .. progress("화살", arrow, 1), target, name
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
			local target, name = findItem(root, "Meat", 1 - Inventory.Count(player, "Meat"))
			if target then
				return false, nil, target, name
			end
			return false, nil, findFire(player, root)
		end,
	},
	{ checkSpot("Wolf"), checkSpot("Bear") }, -- 9 늑대와 곰
	{ -- 10 건축
		function(player, root)
			local goal, count = getHouseWood(player), Inventory.Count(player, "Wood")
			if count >= goal then
				return true
			end
			return false, progress("땔감", count, goal), findItem(root, "Wood", goal - count)
		end,
		function(player, root)
			return checkBuilt(player, root, 1, 1)
		end,
		function(player, root)
			return checkBuilt(player, root, 2, 4)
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
	player:SetAttribute("TutorialRest", nil)
	player:SetAttribute("TutorialTarget", nil)
	player:SetAttribute("TutorialDetail", "")
	player:SetAttribute("TutorialStep", 1)
	player:SetAttribute("TutorialMission", mission)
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
	player:SetAttribute("TutorialDetail", detail or "")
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

function TutorialService.OnCrafted(player: Player, recipeId: string)
	TutorialService.Fact(player, "Craft_" .. recipeId)
end

-- 불에 땔감을 넣었을 때. camp: 작은 모닥불이면 그 불. 임무에서 처음 넣은 모닥불은 오래 타게 함
function TutorialService.OnFeed(player: Player, camp: any)
	if camp and isAt(player, 4, 3) then
		CampBuilder.AddSeconds(camp, math.max(0, Config.FireSeconds - (camp.EndsAt - os.clock())))
	end
	TutorialService.Fact(player, "Feed")
end

local function focus(player: Player, stat: string, from: number)
	GameEvent:FireClient(player, "Tutorial", { Kind = "Focus", Stat = stat, From = from, To = player:GetAttribute(stat) or 0 })
end

function TutorialService.OnEat(player: Player, id: string, before: number)
	if id == "MushroomStirFry" and isAt(player, 5) then
		focus(player, "Hunger", before)
		TutorialService.Fact(player, "EatStirFry")
	end
end

-- 나무를 쓰러뜨렸을 때: 임무에서는 기력이 눈에 띄게 줄어듦
function TutorialService.OnChop(player: Player)
	if isAt(player, 6, 1) then
		local before = player:GetAttribute("Stamina") or 0
		player:SetAttribute("Stamina", math.min(before, Config.ChopStamina))
		focus(player, "Stamina", before)
		TutorialService.Fact(player, "Chop")
	end
end

-- 상자에서 꺼냈을 때
function TutorialService.OnTake(player: Player, container: Instance, id: string)
	if container.Name == "Rabbit" and id == "Meat" then
		TutorialService.Fact(player, "Loot_Rabbit")
	end
end

-- 조준하거나 쏜 곳에 임무의 늑대나 곰이 보이는지. 조준 중인지는 부르는 쪽에서 확인
function TutorialService.OnSpot(player: Player, aim: any)
	local root = handlers.GetRoot(player)
	if not root or not isAt(player, 9) or typeof(aim) ~= "Vector3" or aim ~= aim then
		return
	end
	local item = Inventory.Items[(Inventory.GetEquipped(player, player:GetAttribute("HeldSlot") or ""))]
	if not item or item.Kind ~= "Rifle" then
		return
	end
	local kind = if player:GetAttribute("TutorialStep") == 1 then "Wolf" else "Bear"
	local origin = root.Position + Vector3.new(0, 1.5, 0)
	if AnimalService.IsSpotted(kind, origin, aim - origin, item.Range) then
		TutorialService.Fact(player, "Spot_" .. kind)
	end
end

-- 임무에 쓰는 물건이라서 버리거나 분해하거나 상자에 넣을 수 없는지
local KEPT: { { string } } = {
	{ "FirstAidKit", "Branch", "Cloth" }, { "Branch", "Cloth", "Splint" }, {}, {}, { "FryingPan", "MushroomStirFry" },
	{ "Axe" }, { "Bow", "Arrow" }, { "Bow", "Arrow" }, { "Rifle", "Bullet" }, { "Hammer" },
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

-- 이번 판에 임무를 하는지. 새 판이나 처음 들어왔을 때 부름. 하지 않으면 원래의 시작 물건을 줌
function TutorialService.IsNew(player: Player, nights: number): boolean
	setMission(player, 0)
	return Config.Enabled and nights == 0 and not isFinished[player.UserId]
end

-- 가방과 옷을 모두 정한 뒤 첫 임무를 시작
function TutorialService.Begin(player: Player)
	local first = if RunService:IsStudio() then math.clamp(Config.StudioMission, 1, #TutorialSteps) else 1
	player:SetAttribute("Hunger", Config.Start.Hunger)
	if first <= 1 then
		player:SetAttribute("HP", Config.Start.HP)
	end
	player:SetAttribute("Fracture", first <= 2)
	for mission = 1, first - 1 do -- 테스트용: 앞 임무를 마친 상태로
		giveReward(player, mission)
	end
	if first > 3 then
		for _, slotId in Config.Start.NoClothes do
			local id = pickClothes(slotId)
			if id then
				Inventory.SetEquipped(player, slotId, id, Inventory.Items[id].Durability)
			end
		end
	end
	if first > 7 then
		give(player, "Bow", 1)
		give(player, "Arrow", Config.Arrows)
	end
	setMission(player, first)
end

-- 버튼 안내를 볼지. 다시 들어와도 이어지게 서버의 속성에 적음
function TutorialService.SetGuide(player: Player, isOn: boolean)
	player:SetAttribute("TutorialGuideOff", not isOn)
end

-- 남은 임무를 모두 건너뜀. 보상은 모두 받음
function TutorialService.Skip(player: Player)
	local mission = getMission(player)
	if mission == 0 then
		return
	end
	if player:GetAttribute("Fracture") and Inventory.Count(player, "Splint") == 0 then
		give(player, "Splint", 1)
	end
	for index = mission, #TutorialSteps do
		giveReward(player, index)
	end
	setFinished(player)
	setMission(player, 0)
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
end

return TutorialService
