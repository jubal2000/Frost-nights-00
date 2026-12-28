-- ServerScriptService -> FishingService (ModuleScript)
-- 로컬 파일: src/server/FishingService.luau
--
-- 낚시: 던질 수 있는 자리인지, 언제 입질이 오는지, 낚았는지를 모두 서버가 판단
--   낚싯대를 들고 바닷물이나 얼음 구멍을 클릭 → 기다림 → 입질 → 제때 다시 클릭하면 낚음
--   얼음 구멍은 도끼나 망치로 얼음을 여러 번 쳐서 미리 뚫음 (HitIce). 정해진 시간이 지나면 다시 얼어 막힘. 바다는 구멍이 필요 없음
--   입질 전에 클릭하면 줄을 거두고, 입질을 놓치면 미끼만 잃고 계속 기다리다가, 달고 던진 미끼가 다 떨어지면 멈춤 (처음부터 미끼 없이 던진 것은 계속). 움직이거나 다른 장비를 들어도 줄을 거둠
--   미끼는 플레이어가 장비 칸 옆의 미끼 버튼(BaitPicker)이나 가방의 오른쪽 클릭 메뉴에서 고른 것만 씀 (속성 BaitChoice, 고르지 않았으면 "")
--   눈보라(IsStorm 인 날씨) 때는 던질 수 없고, 던져 둔 줄도 거둠
--   상태는 플레이어 속성 Fishing("Wait" / "Bite" / "")과 FishSpot(찌의 위치). 낚싯줄과 찌는 클라이언트의 FishingView 가 그림
--   설정은 GameConfig.Fishing, 레벨별 효과는 SkillCatalog

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local BaitService = require(ServerScriptService:WaitForChild("BaitService"))
local LandscapeBuilder = require(ServerScriptService:WaitForChild("LandscapeBuilder"))
local StaminaService = require(ServerScriptService:WaitForChild("StaminaService"))
local SkillService = require(ServerScriptService:WaitForChild("SkillService"))
local WeatherService = require(ServerScriptService:WaitForChild("WeatherService"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local FoodEffects = require(ReplicatedStorage:WaitForChild("FoodEffects"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))

local Config = GameConfig.Fishing
local FLAT = Vector3.new(1, 0, 1)

local FishingService = {}

-- CanFish: 지금 낚시를 할 수 있는 상태인지, Ready: 손에 든 낚싯대를 지금 쓸 수 있는지(간격과 내구도), Wear: 낚싯대가 닳음,
-- Give: 낚은 것을 가방에 넣음, GiveChest: 건진 상자(FishedChest 또는 화려한 상자 FancyChest)를 옆에 놓음, ShowEffect: 모두의 화면에 효과를 보여 줌
type Handlers = {
	CanFish: (Player) -> boolean,
	Ready: (Player) -> boolean,
	Wear: (Player) -> (),
	Give: (Player, string, number) -> (),
	GiveChest: (Player, string) -> (),
	ShowEffect: (any) -> (),
}
local handlers: Handlers

-- 던져 둔 줄. NextAt: 다음 상태로 바뀌는 시각, StandAt: 던질 때 서 있던 자리, BaitId: 달고 던진 미끼 (없으면 nil)
type Line = { State: string, Kind: string, Spot: Vector3, NextAt: number, StandAt: Vector3, HeldSlot: string, BaitId: string?, Hole: any }
local lines: { [Player]: Line } = {}

-- 얼음 구멍. Hits: 지금까지 친 횟수 (Config.HoleHits 가 되면 뚫림). 다시 얼 때(Until)까지 누구나 쓸 수 있음
type Hole = { Position: Vector3, Until: number, Hits: number, Rim: Part, Water: Part, Model: Model }
local holes: { Hole } = {}
local folder = Instance.new("Folder")
folder.Name = "FishingHoles"
folder.Parent = workspace

local function notify(player: Player, message: string, color: string)
	GameEvent:FireClient(player, "Notify", { Message = message, Color = color })
end

local function getRoot(player: Player): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function getHeldItem(player: Player): any
	return Inventory.Items[(Inventory.GetEquipped(player, player:GetAttribute("HeldSlot") or ""))]
end

local function isHoldingRod(player: Player): boolean
	local item = getHeldItem(player)
	return item ~= nil and item.IsRod == true
end

-- =========================================================================
-- 낚시할 자리
-- =========================================================================
-- 캐릭터와 바닷가의 보이지 않는 벽은 막는 것으로 치지 않음
local function getParams(): RaycastParams
	local ignored: { Instance } = { folder }
	local world = workspace:FindFirstChild("FrostWorld")
	local wall = world and world:FindFirstChild("SeaWall")
	if wall then
		table.insert(ignored, wall)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	return params -- IgnoreWater 는 기본이 false 라서 물에도 맞음
end

-- direction 쪽으로 distance 만큼 떨어진 곳이 물이나 얼음인지 위에서 내려다봄. 돌려주는 값: "Sea", "Pond"(맵 에디터로 만든 물) 또는 "Ice", 수면의 위치, 벽에 막혔는지
local function probe(root: BasePart, direction: Vector3, distance: number, params: RaycastParams): (string?, Vector3, boolean)
	local head = root.Position + Vector3.new(0, 3, 0)
	local hit = workspace:Raycast(head + direction * distance, Vector3.new(0, -Config.SeaDrop - 6, 0), params)
	if not hit or hit.Instance ~= workspace.Terrain then
		return nil, Vector3.zero, false
	end
	local drop = root.Position.Y - hit.Position.Y
	local kind = nil
	if hit.Material == Enum.Material.Water and drop <= Config.SeaDrop then
		kind = if LandscapeBuilder.IsWater(hit.Position.X, hit.Position.Z) then "Pond" else "Sea"
	elseif hit.Material == Enum.Material.Ice and drop <= Config.IceDrop and distance <= Config.IceRange and hit.Normal.Y > 0.9 then
		kind = "Ice" -- 가파른 얼음에는 구멍을 뚫을 수 없음
	end
	if not kind then
		return nil, Vector3.zero, false
	end
	return kind, hit.Position, workspace:Raycast(head, direction * distance, params) ~= nil
end

-- 클릭한 곳, 아니면 같은 방향에서 그곳과 가장 가까운 물이나 얼음을 찾음. 못 찾으면 까닭을 돌려줌
local function findSpot(root: BasePart, aim: Vector3): (string?, Vector3, string)
	local offset = (aim - root.Position) * FLAT
	local direction = if offset.Magnitude > 0.5 then offset.Unit else (root.CFrame.LookVector * FLAT).Unit
	local wanted = math.clamp(offset.Magnitude, Config.MinRange, Config.SeaRange)
	local params = getParams()
	local isAnyBlocked = false
	for step = 0, math.ceil(Config.SeaRange / 3) do
		for _, side in if step == 0 then { 1 } else { -1, 1 } do
			local distance = wanted + side * step * 3
			if distance >= Config.MinRange and distance <= Config.SeaRange then
				local kind, position, isBlocked = probe(root, direction, distance, params)
				if kind and not isBlocked then
					return kind, position, ""
				end
				isAnyBlocked = isAnyBlocked or isBlocked
			end
		end
	end
	return nil, Vector3.zero, if isAnyBlocked then "🎣 앞이 막혀 있어서 줄을 던질 수 없어요!" else "🎣 바닷가나 얼어붙은 호수·강 가까이에서 물이나 얼음 구멍을 클릭하세요!"
end

local function isOpen(hole: Hole): boolean
	return hole.Hits >= Config.HoleHits and os.clock() < hole.Until
end

-- 구멍의 모양: 칠수록 깨진 자리가 넓어지고, 다 뚫리면 어두운 물이 보임. 막힐 때(Until)가 가까워지면 서서히 작아짐
local RIM_WIDTH, WATER_WIDTH = 3.6, 2.5
local function drawHole(hole: Hole)
	local isDone = hole.Hits >= Config.HoleHits
	local scale = 0.4 + 0.6 * hole.Hits / Config.HoleHits
	if isDone then
		local left = math.clamp((hole.Until - os.clock()) / Config.HoleShrinkSeconds, 0, 1) -- 1: 아직 그대로, 0: 막히기 직전
		scale = Config.HoleEndScale + (1 - Config.HoleEndScale) * left
		scale = math.round(scale * 100) / 100 -- 조금씩 끊어서 바꿔 네트워크로 보내는 횟수를 줄임
	end
	hole.Rim.Size = Vector3.new(0.3, RIM_WIDTH * scale, RIM_WIDTH * scale)
	hole.Water.Size = Vector3.new(0.36, WATER_WIDTH * scale, WATER_WIDTH * scale)
	hole.Water.Transparency = if isDone then 0 else 1
end

local function createHole(position: Vector3): Hole
	local model = Instance.new("Model")
	model.Name = "FishingHole"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local function disc(height: number, width: number, color: Color3, material: Enum.Material): Part
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		part.Shape = Enum.PartType.Cylinder -- 길이 방향이 X 라서 세워 놓음
		part.Size = Vector3.new(height, width, width)
		part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
		part.Color, part.Material = color, material
		part.Parent = model
		return part
	end
	local hole: Hole = {
		Position = position, Until = 0, Hits = 0, Model = model,
		Rim = disc(0.3, RIM_WIDTH, Color3.fromRGB(236, 243, 250), Enum.Material.Snow), -- 깨진 얼음과 눈
		Water = disc(0.36, WATER_WIDTH, Color3.fromRGB(14, 34, 50), Enum.Material.SmoothPlastic),
	}
	table.insert(holes, hole)
	return hole
end

-- 서 있는 곳에서 이 구멍에 찌를 넣을 수 있는 거리인지
local function isInReach(root: BasePart, hole: Hole): boolean
	local offset = hole.Position - root.Position
	return (offset * FLAT).Magnitude <= Config.IceRange and math.abs(offset.Y) <= Config.IceDrop
end

-- 클릭한 곳(aim)이 뚫린 구멍인데 너무 멀리 있는지
local function isHoleTooFar(root: BasePart, aim: Vector3): boolean
	for _, hole in holes do
		if isOpen(hole) and (hole.Position - aim).Magnitude < Config.HoleSpacing and not isInReach(root, hole) then
			return true
		end
	end
	return false
end

-- 낚시할 수 있는 거리에 있는 뚫린 구멍 가운데 position 과 가장 가까운 것
local function findOpenHole(root: BasePart, position: Vector3): Hole?
	local best, nearest = nil, math.huge
	for _, hole in holes do
		local distance = (hole.Position - position).Magnitude
		if isOpen(hole) and distance < nearest and isInReach(root, hole) then
			best, nearest = hole, distance
		end
	end
	return best
end

-- 도끼나 망치로 바로 앞의 얼음을 한 번 침. work: 도구의 효율. 높을수록 적게 쳐도 뚫림. 돌려주는 값: 친 곳(앞에 칠 얼음이 없으면 nil), 이번에 다 뚫렸는지
function FishingService.HitIce(player: Player, work: number): (Vector3?, boolean)
	local root = getRoot(player)
	if not root or not handlers.CanFish(player) then
		return nil, false
	end
	local direction = (root.CFrame.LookVector * FLAT).Unit
	local params = getParams()
	for _, distance in Config.HoleReach do
		local kind, position, isBlocked = probe(root, direction, distance, params)
		if kind == "Ice" and not isBlocked then
			local hole: Hole? = nil
			for _, other in holes do
				if (other.Position - position).Magnitude < Config.HoleSpacing then
					if isOpen(other) then
						return nil, false -- 이미 뚫린 구멍
					end
					hole = other -- 치다 만 자리를 이어서 침
				end
			end
			local target = hole or createHole(position)
			target.Hits += Config.HoleHits / math.max(1, math.round(Config.HoleHits / work))
			if target.Hits > Config.HoleHits - 0.01 then
				target.Hits = Config.HoleHits
			end
			-- 다 뚫린 구멍은 오래 남고, 치다 만 자국은 금방 사라짐 (칠 때마다 시간을 다시 잼)
			target.Until = os.clock() + (if target.Hits >= Config.HoleHits then Config.HoleSeconds else Config.HoleCrackSeconds)
			drawHole(target)
			target.Model.Parent = folder
			return target.Position, target.Hits >= Config.HoleHits
		end
	end
	return nil, false
end

-- =========================================================================
-- 던지기, 기다리기, 낚기
-- =========================================================================
local function setState(player: Player, line: Line, state: string, seconds: number)
	line.State = state
	line.NextAt = os.clock() + seconds
	player:SetAttribute("FishSpot", line.Spot)
	player:SetAttribute("Fishing", state)
end

local function stop(player: Player, message: string?)
	if not lines[player] then
		return
	end
	lines[player] = nil
	player:SetAttribute("Fishing", "")
	if message then
		notify(player, message, "#CBD5E1")
	end
end

-- 남은 미끼. 화려한 미끼는 가방이 아니라 BaitService 가 셈
local function countBait(player: Player, id: string): number
	return if id == "FancyBait" then BaitService.Count(player) else Inventory.Count(player, id)
end

-- 플레이어가 고른 미끼의 Id. 고르지 않았으면 ""
local function getChoice(player: Player): string
	return player:GetAttribute("BaitChoice") or ""
end

-- 미끼를 고름 ("" 이면 그만 씀). 이미 던져 둔 줄의 미끼는 그대로이고, 다음 입질을 기다릴 때부터 바뀜
function FishingService.ChooseBait(player: Player, id: any)
	if type(id) ~= "string" then
		return
	end
	local item = Inventory.Items[id]
	if id == "" then
		player:SetAttribute("BaitChoice", "")
		notify(player, "🎣 이제 미끼를 쓰지 않아요.", "#CBD5E1")
	elseif item and item.IsBait and countBait(player, id) > 0 then
		player:SetAttribute("BaitChoice", id)
		notify(player, string.format("🎣 이제 %s %s 을(를) 미끼로 써요!%s", item.Icon, item.Name, if id == "Shrimp" then " 바다에서만 쓸 수 있어요." else ""), "#86EFAC")
	end
end

-- 이 물에서 쓸 미끼. 고른 것이 없거나 이 물에서 쓸 수 없으면 nil (다른 미끼를 대신 쓰지 않음)
local function findBait(player: Player, kind: string): string?
	local choice = getChoice(player)
	return if table.find(Config.Baits[kind], choice) and countBait(player, choice) > 0 then choice else nil
end

-- 낚시에 적용할 레벨: 낚시기술 레벨 + 달고 있는 미끼의 보너스 (화려한 미끼. 10레벨을 넘을 수 있음)
local function getLevel(player: Player, baitId: string?): number
	local bait = Inventory.Items[baitId or ""]
	return SkillCatalog.GetLevel(player, "Fishing") + (if bait and bait.FishingBonus then bait.FishingBonus else 0)
end

-- 찌를 띄우고 입질을 기다림
local function startWaiting(player: Player, line: Line)
	line.BaitId = findBait(player, line.Kind)
	local range = Config.BiteSeconds
	local seconds = range[1] + math.random() * (range[2] - range[1])
	seconds *= SkillCatalog.GetBiteScale(getLevel(player, line.BaitId))
	local rod = getHeldItem(player)
	seconds /= if rod and rod.IsRod then rod.Work else 1 -- 낚싯대 등급이 높을수록 빨리 입질이 옴
	setState(player, line, "Wait", seconds * (if line.BaitId then 1 else Config.NoBaitScale))
end

local function swing(player: Player, motion: string)
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	if tool then
		handlers.ShowEffect({ Kind = "Swing", Tool = tool, Motion = motion })
	end
end

-- 가방에 빈칸이 하나도 없는지
local function isBagFull(player: Player): boolean
	for slot = 1, Inventory.GetCapacity(player) do
		if Inventory.Read(player, slot) == "" then
			return false
		end
	end
	return true
end

local function cast(player: Player, aim: Vector3)
	local root = getRoot(player)
	if not root or not handlers.CanFish(player) or not handlers.Ready(player) then
		return
	end
	local weather = WeatherService.Get()
	if weather.IsStorm then
		notify(player, string.format("%s %s 때는 낚시할 수 없어요! 날씨가 잠잠해지면 다시 오세요.", weather.Icon, weather.Name), "#FCA5A5")
		return
	end
	if isHoleTooFar(root, aim) then
		notify(player, "🎣 낚시 구멍과 너무 멀어요. 조금 더 가까이 가세요!", "#CBD5E1")
		return
	end
	local kind, spot, problem = findSpot(root, aim)
	if not kind then
		notify(player, problem, "#CBD5E1")
		return
	end
	local hole = if kind == "Ice" then findOpenHole(root, spot) else nil
	if kind == "Ice" and not hole then
		notify(player, "🧊 얼음이 막혀 있어요! 도끼나 망치로 얼음을 쳐서 구멍을 먼저 뚫으세요.", "#CBD5E1")
		return
	end
	if hole then
		spot = hole.Position
	end
	local line: Line = {
		State = "", Kind = kind, Spot = spot, NextAt = 0, StandAt = root.Position,
		HeldSlot = player:GetAttribute("HeldSlot"), BaitId = nil, Hole = hole,
	}
	lines[player] = line
	GameEvent:FireClient(player, "Face", { Position = spot })
	StaminaService.Spend(player, GameConfig.Stamina.Swing)
	swing(player, "FishingRod")
	startWaiting(player, line)
	if isBagFull(player) then -- 알림은 한 번에 하나만 보이므로 미끼 안내보다 먼저
		notify(player, "🎒 가방이 가득 찼어요! 낚은 것은 바닥에 놓여요.", "#FCA5A5")
		return
	end
	if line.BaitId then
		return
	end
	local choice, hasBait = getChoice(player), false
	for _, id in Config.Baits[kind] do
		hasBait = hasBait or countBait(player, id) > 0
	end
	if not hasBait then
		notify(player, "🥓 미끼가 없어서 입질이 늦게 와요. 날고기로 만들 수 있어요.", "#CBD5E1")
	elseif choice == "" then
		notify(player, "🥓 미끼 없이 던져서 입질이 늦게 와요. 장비 칸 오른쪽의 미끼 버튼에서 고르세요.", "#CBD5E1")
	elseif choice == "Shrimp" and kind ~= "Sea" then
		notify(player, "🦐 민물새우는 바다에서만 미끼로 쓸 수 있어요. 미끼 없이 던져서 입질이 늦게 와요.", "#CBD5E1")
	else
		notify(player, string.format("🥓 고른 미끼(%s)가 없어요. 미끼 없이 던져서 입질이 늦게 와요.", Inventory.Items[choice].Name), "#CBD5E1")
	end
end

-- 비중(Weight)에 따라 하나를 고름. giantScale: 아주 큰 것(IsGiant)의 비중 배율
local function pick(list: { any }, giantScale: number): any
	local function getWeight(entry: any): number
		return entry.Weight * (if entry.IsGiant then giantScale else 1)
	end
	local total = 0
	for _, entry in list do
		total += getWeight(entry)
	end
	local roll = math.random() * total
	for _, entry in list do
		roll -= getWeight(entry)
		if roll <= 0 then
			return entry
		end
	end
	return list[#list]
end

-- 입질이 왔을 때 제때 당김
local function hook(player: Player, line: Line)
	stop(player)
	swing(player, "FishingReel")
	local isShrimp = line.BaitId == "Shrimp" and Inventory.Count(player, "Shrimp") > 0 -- 그사이 가방에서 뺐으면 효과 없음
	local isFancy = line.BaitId == "FancyBait" and BaitService.Spend(player)
	if line.BaitId and line.BaitId ~= "FancyBait" then
		Inventory.Remove(player, line.BaitId, 1)
	end
	handlers.Wear(player)
	local level = getLevel(player, line.BaitId)
	local isTest = Config.Chest.TestAlways and RunService:IsStudio()
	if isFancy then -- 화려한 미끼: 레벨과 상관없이 반드시 화려한 상자
		handlers.ShowEffect({ Kind = "Catch", Player = player, Position = line.Spot, IsBig = true, Id = "FancyChest" })
		handlers.GiveChest(player, "FancyChest")
	elseif line.Kind ~= "Sea" and math.random() < Config.FancyShrimpChance then -- 민물의 고급 새우: 바로 화려한 미끼가 됨
		handlers.ShowEffect({ Kind = "Catch", Player = player, Position = line.Spot, IsBig = false, Id = "FancyShrimp" })
		BaitService.Give(player, 1)
		notify(player, string.format("🦐 고급 새우를 낚았어요! 화려한 미끼 +1 (모두 %d개)", BaitService.Count(player)), "#FDE047")
	elseif not isTest and math.random() >= FoodEffects.Boost(player, "Fishing", SkillCatalog.GetFishChance(level)) then
		notify(player, "💦 물고기가 바늘에서 빠져나갔어요!", "#FCA5A5")
	elseif isTest or math.random() < SkillCatalog.GetFishingChestChance(level) then
		handlers.ShowEffect({ Kind = "Catch", Player = player, Position = line.Spot, IsBig = true, Id = "Chest" })
		handlers.GiveChest(player, "FishedChest")
	else
		local fish = Config.Fish[line.Kind]
		local isBig = math.random() < SkillCatalog.GetBigFishChance(level) + (if isShrimp then Config.Shrimp.BigBonus else 0)
		local catch = pick(if isBig then fish.Big else fish.Small, if isShrimp then Config.Shrimp.GiantScale else 1)
		local item = Inventory.Items[catch.Id]
		handlers.ShowEffect({ Kind = "Catch", Player = player, Position = line.Spot, IsBig = isBig, Id = catch.Id })
		notify(player, string.format("%s %s 한 %s를 낚았어요!", item.Icon, item.Name, catch.Unit or "마리"), "#86EFAC")
		handlers.Give(player, catch.Id, 1)
	end
	SkillService.Use(player, "Fishing")
end

-- 낚싯대를 들고 클릭함. 줄을 던져 두었으면 당기고, 아니면 aim 쪽으로 던짐
function FishingService.Click(player: Player, aim: any)
	if typeof(aim) ~= "Vector3" or aim ~= aim or aim.Magnitude > 100000 or not isHoldingRod(player) then
		return
	end
	local line = lines[player]
	if not line then
		cast(player, aim)
	elseif line.State == "Bite" then
		hook(player, line)
	elseif line.State == "Wait" then
		stop(player, "🎣 낚싯줄을 거뒀어요. 입질이 올 때 클릭해야 낚을 수 있어요.")
	end
end

-- 줄을 계속 둘 수 있는지. 움직이거나 장비를 바꿨으면 거둠
local function canKeep(player: Player, line: Line): boolean
	local root = getRoot(player)
	return root ~= nil and handlers.CanFish(player) and player:GetAttribute("HeldSlot") == line.HeldSlot and isHoldingRod(player)
		and ((root.Position - line.StandAt) * FLAT).Magnitude <= Config.MoveLimit
end

local function step(player: Player, line: Line)
	if not canKeep(player, line) then
		stop(player, "🎣 낚싯줄을 거뒀어요.")
		return
	end
	local weather = WeatherService.Get()
	if weather.IsStorm then
		stop(player, string.format("%s %s가 몰려와서 낚싯줄을 거뒀어요! 불 곁이나 집으로 피하세요.", weather.Icon, weather.Name))
		return
	end
	if line.Hole and not isOpen(line.Hole) then
		stop(player, "🧊 구멍이 다시 얼어붙었어요! 도끼나 망치로 새로 뚫으세요.")
		return
	end
	if line.BaitId and countBait(player, line.BaitId) <= 0 then -- 기다리는 사이 버리거나 옮겨서 없어짐
		stop(player, "🥓 미끼가 없어져서 낚시를 멈췄어요.")
		return
	end
	if os.clock() < line.NextAt then
		return
	end
	if line.State == "Wait" then
		setState(player, line, "Bite", Config.HookSeconds)
	else -- 입질을 놓침
		if line.BaitId == "FancyBait" then
			notify(player, "🐟 물고기가 달아났어요! 화려한 미끼는 그대로예요.", "#FCA5A5")
			startWaiting(player, line)
			return
		end
		if line.BaitId then
			Inventory.Remove(player, line.BaitId, 1)
		end
		if line.BaitId and getChoice(player) ~= "" and not findBait(player, line.Kind) then
			stop(player, "🐟 물고기가 미끼를 먹고 달아났어요! 쓸 미끼가 없어서 낚시를 멈췄어요.")
			return
		end
		notify(player, if line.BaitId then "🐟 물고기가 미끼만 먹고 달아났어요!" else "🐟 물고기가 달아났어요!", "#FCA5A5")
		startWaiting(player, line)
	end
end

-- 새 판: 줄을 거두고 구멍을 모두 없앰
function FishingService.Clear()
	for player in lines do
		stop(player)
	end
	for _, hole in holes do
		hole.Model:Destroy()
	end
	table.clear(holes)
end

function FishingService.Setup(newHandlers: Handlers)
	handlers = newHandlers
	Players.PlayerRemoving:Connect(function(player)
		lines[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			for player, line in lines do
				step(player, line)
			end
			for index = #holes, 1, -1 do
				if os.clock() > holes[index].Until then
					holes[index].Model:Destroy() -- 다시 얼어붙음
					table.remove(holes, index)
				elseif isOpen(holes[index]) then
					drawHole(holes[index]) -- 막힐 때가 가까우면 작아짐
				end
			end
		end
	end)
end

return FishingService
