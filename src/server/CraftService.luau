-- ServerScriptService -> CraftService (ModuleScript)
-- 로컬 파일: src/server/CraftService.luau
--
-- 제작, 재봉, 수선, 요리. 레벨·재료·가방 자리·성공 여부를 모두 서버가 판단
--   시간이 걸리고, 실패하면 도중에 끝남. 재료는 끝날 때 씀 (기절하거나 판이 끝나 멈추면 잃지 않음)
--   만드는 동안 플레이어 속성: CraftName(만드는 것, 아니면 ""), CraftStartedAt(시작한 서버 시각), CraftSeconds(걸리는 시간), CraftBatch(여러 개를 이어서 만드는 중이면 true)
--   몸으로 하는 동작은 플레이어 속성 WorkPose(동작의 이름, 아니면 "")와 WorkSpot(불을 피우는 자리). 그리는 것은 클라이언트의 WorkPose
--   끝나면 GameEvent ("CraftEnd", { IsSuccess, Text(게이지에 보일 결과. 생략하면 완성!/실패), CloseBag(가방 창을 닫을지. 구급상자를 다 썼을 때) }). 게이지는 클라이언트의 CraftBar 가 그림

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local PropService = require(ServerScriptService:WaitForChild("PropService"))
local RecipeCatalog = require(ReplicatedStorage:WaitForChild("RecipeCatalog"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local SledService = require(ServerScriptService:WaitForChild("SledService"))
local SkillService = require(ServerScriptService:WaitForChild("SkillService"))

local CraftService = {}

-- 타고 있는 불이 가까이 있는지. MainGameServer 가 정해 줌 (불의 상태를 거기서 관리하므로)
CraftService.IsNearFlame = function(_position: Vector3): boolean
	return false
end

-- 확률과 상관없이 꼭 성공하는지, 만들기에 성공했을 때 부르는 것. MainGameServer 가 임무(TutorialService)와 이어 줌
CraftService.IsSure = function(_player: Player, _recipeId: string): boolean
	return false
end
CraftService.OnCrafted = function(_player: Player, _recipeId: string) end
-- 지금은 만들 수 없는 이유. 만들 수 있으면 nil
CraftService.GetBlock = function(_player: Player, _recipeId: string): string?
	return nil
end

local COOLDOWN = 0.5 -- 연달아 누르기 방지 (초)
local lastCraft: { [Player]: number } = {}
local busy: { [Player]: boolean } = {} -- 만드는 중
local batches: { [Player]: { IsStopped: boolean } } = {} -- 여러 개를 이어서 만드는 중
game:GetService("Players").PlayerRemoving:Connect(function(player)
	lastCraft[player] = nil
	busy[player] = nil
	batches[player] = nil
end)

local function notify(player: Player, message: string, color: string)
	GameEvent:FireClient(player, "Notify", { Message = message, Color = color })
end

local function hasCost(player: Player, cost: { any }): boolean
	for _, entry in cost do
		if Inventory.Count(player, entry[1]) < entry[2] then
			return false
		end
	end
	return true
end

-- 성공하면 재료를 모두, 실패하면 절반(올림)만 씀
local function payCost(player: Player, cost: { any }, success: boolean)
	for _, entry in cost do
		Inventory.Remove(player, entry[1], if success then entry[2] else math.ceil(entry[2] / 2))
	end
end

local function isReady(player: Player): boolean
	local now = os.clock()
	if busy[player] or batches[player] or now - (lastCraft[player] or 0) < COOLDOWN then
		return false
	end
	lastCraft[player] = now
	return true
end

-- 다른 플레이어에게도 보이는 동작 (표시만). pose: "Kindle"(새 모닥불 피우기) / "Fire"(꺼진 불 다시 피우기) / "Craft" / "Sew" / "Cook" / "Roast" / "Heal" / "Search"(잡은 동물 살펴보기)
function CraftService.StartPose(player: Player, pose: string, spot: Vector3?)
	player:SetAttribute("WorkSpot", spot)
	player:SetAttribute("WorkPose", pose)
end
-- 그사이 다른 일을 시작했으면 그대로 둠
function CraftService.StopPose(player: Player, pose: string)
	if player.Parent and player:GetAttribute("WorkPose") == pose then
		player:SetAttribute("WorkPose", "")
	end
end

-- 만드는 시간 동안 기다림. 실패할 것이면 도중에 끝남. 돌려주는 값: 끝까지 갔는지 (중간에 멈췄으면 false)
local function work(player: Player, name: string, seconds: number, success: boolean, pose: string, spot: Vector3?, canContinue: (() -> boolean)?): boolean
	local range = GameConfig.Crafting.FailAt
	local length = if success then seconds else seconds * (range[1] + math.random() * (range[2] - range[1]))
	busy[player] = true
	player:SetAttribute("CraftSeconds", seconds)
	player:SetAttribute("CraftStartedAt", workspace:GetServerTimeNow())
	player:SetAttribute("CraftName", name)
	CraftService.StartPose(player, pose, spot)
	local endsAt = os.clock() + length
	local isDone = true
	while os.clock() < endsAt do
		task.wait(math.min(0.1, math.max(0, endsAt - os.clock())))
		if not player.Parent or player:GetAttribute("Downed") or workspace:GetAttribute("Phase") == "Over" or (canContinue and not canContinue()) then
			isDone = false
			break
		end
	end
	busy[player] = nil
	CraftService.StopPose(player, pose)
	lastCraft[player] = os.clock()
	if player.Parent then
		player:SetAttribute("CraftName", "")
	else
		lastCraft[player] = nil
	end
	return isDone
end

local function finish(player: Player, isSuccess: boolean)
	GameEvent:FireClient(player, "CraftEnd", { IsSuccess = isSuccess })
end

-- 만들기가 아닌 일(구급상자, 불 피우기)을 같은 게이지로 보여 주며 기다림. 다른 것을 만드는 중이거나 도중에 멈췄으면 false
-- pose, spot: 보여 줄 동작(StartPose)
-- willFail: 실패할 것이면 도중에 끝나고 true 를 돌려줌. 결과(CraftEnd)는 부르는 쪽이 알림
-- canContinue: 기다리는 동안 계속 확인해서 false 를 돌려주면 바로 멈춤
function CraftService.Wait(player: Player, name: string, seconds: number, willFail: boolean?, pose: string, spot: Vector3?, canContinue: (() -> boolean)?): boolean
	return isReady(player) and work(player, name, seconds, not willFail, pose, spot, canContinue)
end

-- 불이 필요한 요리인데 불 옆이 아니면 true
local function lacksFire(player: Player, recipe: any): boolean
	if not recipe.NeedsFire then
		return false
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return not root or not CraftService.IsNearFlame(root.Position)
end

-- 한 번 만들기. label: 게이지에 보일 이름, isQuiet: 여러 번 만드는 중이라 한 번마다의 결과는 알리지 않음
-- 돌려주는 값: "Success"(완성) / "Fail"(확률로 실패) / nil(만들 수 없거나 도중에 멈춤)
local function craftOnce(player: Player, recipe: any, label: string, isQuiet: boolean): string?
	local block = CraftService.GetBlock(player, recipe.Id)
	if block then
		notify(player, block, "#FCA5A5")
		return nil
	end
	if not RecipeCatalog.IsKnown(player, recipe) then
		notify(player, "🔒 이 요리의 조리법을 찾아 읽어야 만들 수 있어요!", "#FCA5A5")
		return nil
	end
	local level = SkillCatalog.GetLevel(player, recipe.Skill)
	if level < recipe.Level then
		notify(player, string.format("🔒 %d레벨이 되어야 만들 수 있어요!", recipe.Level), "#FCA5A5")
		return nil
	end
	if not hasCost(player, recipe.Cost) then
		notify(player, "🧺 재료가 모자라요!", "#FCA5A5")
		return nil
	end
	if recipe.Tool and Inventory.Count(player, recipe.Tool) <= 0 then
		local tool = Inventory.Items[recipe.Tool]
		notify(player, string.format("%s %s이(가) 있어야 만들 수 있어요!", tool.Icon, tool.Name), "#FCA5A5")
		return nil
	end
	if lacksFire(player, recipe) then
		notify(player, "🔥 타고 있는 모닥불이나 난로 옆에서 요리할 수 있어요!", "#CBD5E1")
		return nil
	end
	local itemId = if recipe.IsSled or recipe.Prop then "" else recipe.Items[math.random(#recipe.Items)]
	if recipe.IsSled then
		if not SledService.CanCreate() then
			notify(player, "🛷 섬에 썰매가 너무 많아요!", "#FCA5A5")
			return nil
		end
	elseif not recipe.Prop and Inventory.GetRoom(player, itemId) < recipe.Count then
		notify(player, "🎒 가방에 빈 자리가 필요해요!", "#FCA5A5")
		return nil
	end
	local isCooking = recipe.Skill == "Cook"
	local success = isCooking or recipe.IsSure or CraftService.IsSure(player, recipe.Id) or math.random() < SkillCatalog.GetCraftChance(level, recipe.Level)
	local Crafting = GameConfig.Crafting
	if not work(player, label, (Crafting.Seconds + Crafting.SecondsPerLevel * recipe.Level) * (recipe.TimeScale or 1), success, recipe.Skill) then
		return nil
	end
	-- 만드는 사이에 재료를 쓰거나 가방이 찼을 수 있으므로 다시 확인
	if success then
		local problem = if not hasCost(player, recipe.Cost)
			then "🧺 만드는 동안 재료가 없어졌어요!"
			elseif recipe.Tool and Inventory.Count(player, recipe.Tool) <= 0 then "🍳 요리 도구가 없어져서 만들지 못했어요!"
			elseif lacksFire(player, recipe) then "🔥 불에서 멀어지거나 불이 꺼져서 요리하지 못했어요."
			elseif recipe.IsSled and not SledService.CanCreate() then "🛷 섬에 썰매가 너무 많아요!"
			elseif not recipe.IsSled and not recipe.Prop and Inventory.GetRoom(player, itemId) < recipe.Count then "🎒 가방에 빈 자리가 필요해요!"
			else nil
		if problem then
			finish(player, false)
			notify(player, problem, "#FCA5A5")
			return nil
		end
	end
	payCost(player, recipe.Cost, success)
	finish(player, success)
	if success and recipe.IsSled then
		SledService.Create(player)
		notify(player, "🛷 썰매를 만들어 앞에 놓았어요! Q 로 끌고, V 로 짐을 실어요.", "#86EFAC")
	elseif success and recipe.Prop then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			PropService.Place(recipe.Prop, root.CFrame)
		end
		notify(player, string.format("%s %s를 만들어 앞에 놓았어요! G 로 옮길 수 있어요.", recipe.Icon, recipe.Name), "#86EFAC")
	elseif success then
		Inventory.Add(player, itemId, recipe.Count)
		local item = Inventory.Items[itemId]
		if not isQuiet then
			notify(player, string.format("%s %s %s %d개를 만들었어요!%s", if isCooking then "🍽️" else "🛠️", item.Icon, item.Name, recipe.Count, if item.Quality then string.format(" 성능 %.1f등급", item.Quality) else ""), "#86EFAC")
		end
	elseif not isQuiet then
		notify(player, "💥 만들기에 실패해서 재료 일부를 잃었어요.", "#FCA5A5")
	end
	if not isCooking then
		SkillService.Use(player, recipe.Skill)
	end
	if success then
		CraftService.OnCrafted(player, recipe.Id)
	end
	return if success then "Success" else "Fail"
end

-- amount: 몇 번 만들지 (생략하면 1). 하나씩 차례로 만들고, 만들 수 없게 되거나 "그만"을 누르면 거기서 끝남
function CraftService.Craft(player: Player, recipeId: any, amount: any)
	local recipe = if type(recipeId) == "string" then RecipeCatalog.ById[recipeId] else nil
	if not recipe or not isReady(player) then
		return
	end
	local total = if type(amount) == "number" and amount == amount then math.clamp(math.floor(amount), 1, RecipeCatalog.MaxBatch) else 1
	if recipe.IsSled or recipe.Prop then
		total = 1 -- 앞 바닥에 놓이는 것은 하나씩만
	end
	local name = recipe.Icon .. " " .. recipe.Name
	if total == 1 then
		craftOnce(player, recipe, name, false)
		return
	end
	local batch = { IsStopped = false }
	batches[player] = batch
	player:SetAttribute("CraftBatch", true)
	local made, failed = 0, 0
	for index = 1, total do
		local result = craftOnce(player, recipe, string.format("%s (%d/%d)", name, index, total), true)
		if result == "Success" then
			made += 1
		elseif result == "Fail" then
			failed += 1
		end
		if not result or batch.IsStopped or not player.Parent then
			break
		end
	end
	batches[player] = nil
	if not player.Parent then
		return
	end
	player:SetAttribute("CraftBatch", nil)
	if made > 0 then
		notify(player, string.format("%s %s %d개를 만들었어요!%s", if recipe.Skill == "Cook" then "🍽️" else "🛠️", name, made * recipe.Count, if failed > 0 then string.format(" (%d번 실패)", failed) else ""), "#86EFAC")
	elseif failed > 0 then
		notify(player, string.format("💥 %d번 모두 실패해서 재료 일부를 잃었어요.", failed), "#FCA5A5")
	end
end

-- 여러 개를 만드는 중에 "그만"을 누름: 지금 만드는 것까지만 만들고 끝냄
function CraftService.Stop(player: Player)
	local batch = batches[player]
	if batch then
		batch.IsStopped = true
	end
end

-- 수선할 자리에 지금 있는 것
local function readClothing(player: Player, place: any, key: any): (string, number)
	local id, durability = "", 0
	if place == "Bag" and type(key) == "number" and key % 1 == 0 and key >= 1 and key <= Inventory.GetCapacity(player) then
		local bagId, _, bagDurability = Inventory.Read(player, key)
		id, durability = bagId, bagDurability or 0
	elseif place == "Equip" and type(key) == "string" then
		id, durability = Inventory.GetEquipped(player, key)
	end
	return id, durability
end

-- 수선에 쓴 바느질도구가 닳음 (여러 개면 가장 많이 닳은 것부터 씀). 다 닳으면 없어짐
local function wearSewTool(player: Player, level: number)
	local id = RecipeCatalog.RepairTool
	local full = Inventory.Items[id].Durability
	local slot, left = nil, math.huge
	for index = 1, Inventory.GetCapacity(player) do
		local slotId, _, durability = Inventory.Read(player, index)
		if slotId == id and (durability or full) < left then
			slot, left = index, durability or full
		end
	end
	if not slot then
		return -- 바느질도구 없이 수선함
	end
	left -= math.round(full * SkillCatalog.GetSewToolWear(level))
	Inventory.Write(player, slot, id, if left > 0 then 1 else 0, left)
	if left <= 0 then
		notify(player, "🪡 바느질도구가 다 닳아서 없어졌어요!", "#FCA5A5")
	end
end

-- place: "Bag"(가방 칸 번호) 또는 "Equip"(장착 칸 Id)
function CraftService.Repair(player: Player, place: any, key: any)
	local id, durability = readClothing(player, place, key)
	local item = Inventory.Items[id]
	if not item or not item.Tier or item.IsGear or durability >= item.Durability or not isReady(player) then
		return -- 옷이 아니거나 멀쩡함
	end
	local cost = RecipeCatalog.GetRepairCost(player)
	if not hasCost(player, cost) then
		local need = Inventory.Items[cost[1][1]]
		local hint = if RecipeCatalog.HasRepairTool(player) then "" else " 바느질도구가 있으면 절반만 들어요."
		notify(player, string.format("%s 수선하려면 %s %d개가 필요해요!%s", need.Icon, need.Name, cost[1][2], hint), "#FCA5A5")
		return
	end
	local level = SkillCatalog.GetLevel(player, "Sew")
	local success = math.random() < SkillCatalog.GetCraftChance(level, 1)
	if not work(player, "🧵 " .. item.Name .. " 수선", GameConfig.Crafting.RepairSeconds, success, "Sew") then
		return
	end
	local nowId, nowDurability = readClothing(player, place, key)
	cost = RecipeCatalog.GetRepairCost(player) -- 그사이 바느질도구를 버렸거나 얻었을 수 있음
	if nowId ~= id or not hasCost(player, cost) then
		finish(player, false)
		notify(player, "🧵 옷이나 천이 없어져서 수선을 멈췄어요.", "#FCA5A5")
		return
	end
	durability = nowDurability -- 그사이 더 닳았을 수 있음
	payCost(player, cost, success)
	wearSewTool(player, level)
	finish(player, success)
	if success then
		durability = math.min(item.Durability, durability + math.ceil(item.Durability * SkillCatalog.GetRepairRatio(level)))
		if place == "Bag" then
			Inventory.Write(player, key, id, 1, durability)
		else
			Inventory.SetEquipped(player, key, id, durability)
		end
		notify(player, string.format("🧵 %s을(를) 수선했어요! (%d / %d)", item.Name, durability, item.Durability), "#86EFAC")
	else
		notify(player, "💥 수선에 실패해서 천을 잃었어요.", "#FCA5A5")
	end
	SkillService.Use(player, "Sew")
end

return CraftService
