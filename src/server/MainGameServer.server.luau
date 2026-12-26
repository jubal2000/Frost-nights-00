-- ServerScriptService -> MainGameServer (Script)
-- 로컬 파일: src/server/MainGameServer.server.luau
--
-- Frost Nights 서버 메인 로직
--   낮: 설원에서 땔감과 식량을 모음 / 밤: 난로나 직접 피운 불의 열기에 의지해 버팀. 밤이 지날수록 더 추워짐
--   HP가 0이 되면 기절 → 정해진 시간 안에 동료가 심폐소생술을 하면 살아남. 전원이 기절하면 그 판은 끝
--
-- 상태 공개 (클라이언트는 읽기만 함)
--   플레이어 속성: HP, HPDraining(줄고 있는지), Warmth, Hunger, Starving(배고픔 상태인지), HungerLoss(배고파서 초당 줄어드는 HP, 아니면 0), Downed(기절), DownUntil(심폐소생술을 할 수 있는 마지막 서버 시각, 늦었거나 깨어 있으면 0), Heated, Sheltered, Indoors(직접 지은 막힌 방, 컨테이너, 온전한 집 안),
--                 WarmthChange(체온이 초당 변하는 양), FeelsLike(옷의 방한과 방풍까지 적용한 체감온도. 0보다 낮으면 체온이 줄어듦), ColdLimit(옷으로 버틸 수 있는 온도),
--                 HouseWarmth(집 안이라서 오른 온도, 밖이면 0), BedWarmth(누운 침대 덕분에 오른 온도, 아니면 0), BodyHeat(곁의 동료 수),
--                 Stamina(기력), StaminaSlow(지쳐서 느려진 정도 %), Resting(쉬는 중이면 "Bed", "Chair", "Fire", 아니면 ""),
--                 Damp(온천에서 옷이 젖은 정도 0~100), SpringDizzy(온천에 오래 있어서 어지러운지),
--                 Editing(맵 에디터를 쓰는 중. 그동안 춥거나 배고프지 않고 동물이 덤비지 않음),
--                 Fracture(골절), Bleeding(출혈), InfectedUntil(상처 감염이 심각한 상처가 되는 서버 시각, 아니면 0), SevereWound(심각한 상처), Parasite(날것을 먹고 걸린 감염),
--                 Capacity·Slot1~SlotN(가방 칸. Inventory 모듈로 읽고 씀),
--                 HeldSlot(손에 든 장비 칸 "Gear1"~"Gear3", 없으면 ""),
--                 Carrying(두 손으로 든 창문이나 가구의 Id, 없으면 ""),
--                 Fishing(낚시 상태 "Wait" 기다림, "Bite" 입질, 아니면 "")·FishSpot(찌의 위치), FancyBait(산 화려한 미끼의 개수)·BaitChoice(고른 미끼의 아이템 Id, 고르지 않았으면 ""),
--                 Pulling(썰매를 끄는 중인지),
--                 Equip_칸이름(장착한 것, 비었으면 "". 칸 목록은 EquipmentSlots)
--                 Tutorial 로 시작하는 것(임무의 진행. 목록은 TutorialService 맨 위 주석),
--                 Skill_스킬Id(레벨), SkillUses_스킬Id(다음 레벨까지 쌓은 횟수. 목록은 SkillCatalog)
--   Workspace 속성: Weather·WeatherName·WeatherIcon·Wind·SnowAmount(WeatherService 가 공개),
--                   Phase("Day"/"Night"/"Over"), PhaseEndsAt, NightsSurvived, BestNights, Temperature, Blizzard

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
-- Studio 테스트에서는 영어 번역표를 없애서 원본인 한국어가 그대로 나오게 함 (Play 를 멈추면 되돌아옴)
if RunService:IsStudio() and GameConfig.KoreanInStudio then
	game:GetService("LocalizationService"):WaitForChild("GameText"):Destroy()
end
local LobbyService = require(ServerScriptService:WaitForChild("LobbyService"))
-- 가져온 옷·장비 모델은 고정되어 있지 않아서, 로비에서 기다리는 동안 떨어져 흩어지지 않게 가장 먼저 옮김
require(ReplicatedStorage:WaitForChild("GearMeshes")).Collect()
LobbyService.WaitForStart() -- 로비 서버이면 여기서 기다림. 아래의 섬은 방이 시작된 서버에서만 만듦
local WorldBuilder = require(ServerScriptService:WaitForChild("WorldBuilder"))
local StaminaService = require(ServerScriptService:WaitForChild("StaminaService"))
local HouseBuilder = require(ServerScriptService:WaitForChild("HouseBuilder"))
local GearBuilder = require(ServerScriptService:WaitForChild("GearBuilder"))
local AnimalService = require(ServerScriptService:WaitForChild("AnimalService"))
local BuildService = require(ServerScriptService:WaitForChild("BuildService"))
local CampBuilder = require(ServerScriptService:WaitForChild("CampBuilder"))
local ContainerBuilder = require(ServerScriptService:WaitForChild("ContainerBuilder"))
local CoastBuilder = require(ServerScriptService:WaitForChild("CoastBuilder"))
local SpringService = require(ServerScriptService:WaitForChild("SpringService"))
local CraftService = require(ServerScriptService:WaitForChild("CraftService"))
local BaitService = require(ServerScriptService:WaitForChild("BaitService"))
local ChestLoot = require(ServerScriptService:WaitForChild("ChestLoot"))
local FishingService = require(ServerScriptService:WaitForChild("FishingService"))
local FieldService = require(ServerScriptService:WaitForChild("FieldService"))
local LandscapeBuilder = require(ServerScriptService:WaitForChild("LandscapeBuilder"))
local PropService = require(ServerScriptService:WaitForChild("PropService"))
local SledService = require(ServerScriptService:WaitForChild("SledService"))
local BodyService = require(script.Parent:WaitForChild("BodyService"))
local SkillService = require(ServerScriptService:WaitForChild("SkillService"))
local RejoinService = require(ServerScriptService:WaitForChild("RejoinService"))
local TutorialService = require(ServerScriptService:WaitForChild("TutorialService"))
local WeatherService = require(ServerScriptService:WaitForChild("WeatherService"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local BuildCatalog = require(ReplicatedStorage:WaitForChild("BuildCatalog"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SwingMotions = require(ReplicatedStorage:WaitForChild("SwingMotions"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local EquipmentSlots = require(ReplicatedStorage:WaitForChild("EquipmentSlots"))

local Survival, Weather = GameConfig.Survival, GameConfig.Weather
local TICK = 0.5 -- 생존 계산 주기 (초)

-- 지금 판의 상태
local phase = "Day"
local phaseStart, phaseLength = 0, GameConfig.Time.DaySeconds
local nights = 0 -- 버틴 밤 수
local bestNights = 0 -- 이 서버의 최고 기록

WorldBuilder.Build()

local function notify(player: Player?, message: string, color: string)
	local payload = { Message = message, Color = color }
	if player then
		GameEvent:FireClient(player, "Notify", payload)
	else
		GameEvent:FireAllClients("Notify", payload)
	end
end

-- 살아 있는 캐릭터의 몸통과 Humanoid
local function getBody(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil, nil
end

-- 조준 중인 플레이어: 시작한 시각과 그때 들고 있던 장착 칸. 조준한 시간은 서버가 직접 잼
local aims: { [Player]: { At: number, Slot: string } } = {}
Players.PlayerRemoving:Connect(function(player)
	aims[player] = nil
end)

-- 조준한 정도 (0 ~ 1). 조준하고 있지 않거나 장비를 바꿔 들었으면 0
local function getAim(player: Player): number
	local aim = aims[player]
	if not aim or aim.Slot ~= player:GetAttribute("HeldSlot") then
		return 0
	end
	return math.min(1, (os.clock() - aim.At) / GameConfig.Aiming.Seconds)
end

local function setAiming(player: Player, isAiming: boolean)
	if isAiming == (aims[player] ~= nil) then
		return
	end
	local _, humanoid = getBody(player)
	if isAiming then
		local slotId = player:GetAttribute("HeldSlot") or ""
		local item = Inventory.Items[(Inventory.GetEquipped(player, slotId))]
		if not humanoid or not item or not item.Range then
			return -- 총이나 활을 들고 있을 때만
		end
		aims[player] = { At = os.clock(), Slot = slotId }
		humanoid.WalkSpeed *= GameConfig.Aiming.WalkScale -- 바로 느려지게. 다음 생존 계산 때 다시 맞춰짐
	else
		aims[player] = nil
		if humanoid then
			humanoid.WalkSpeed /= GameConfig.Aiming.WalkScale
		end
	end
end

-- 기온: 밤에는 새벽으로 갈수록 서서히 내려가 해 뜨기 직전이 가장 춥고, 아침에는 낮 기온까지 서서히 오름
local function getTemperature(): number
	local temperature = Weather.DayTemperature - nights * Weather.ColderPerNight
	local elapsed = os.clock() - phaseStart
	if phase == "Night" then
		local coldest = Weather.NightTemperature - nights * Weather.ColderPerNight
		temperature += (coldest - temperature) * math.clamp(elapsed / phaseLength, 0, 1)
	elseif phase == "Day" and nights > 0 then -- 첫날은 지난 밤이 없으므로 처음부터 낮 기온
		local dawn = Weather.NightTemperature - (nights - 1) * Weather.ColderPerNight -- 지난 밤 끝의 기온
		temperature = dawn + (temperature - dawn) * math.clamp(elapsed / Weather.MorningWarmSeconds, 0, 1)
	end
	return temperature - WeatherService.Get().Cold
end

-- =========================================================================
-- 기절 / 심폐소생술
-- =========================================================================

-- 부상을 모두 없앰: 새 판이 시작되거나 동료가 구해 줬을 때
local function clearInjuries(player: Player)
	player:SetAttribute("Fracture", false)
	player:SetAttribute("Bleeding", false)
	player:SetAttribute("InfectedUntil", 0)
	player:SetAttribute("SevereWound", false)
	player:SetAttribute("Parasite", false)
end

local revive: (Player, Player) -> () -- 아래에서 정의

-- 캐릭터를 바닥에 눕히기·일으키기 (속성 Downed 와 항상 맞춤. 리스폰해도 다시 적용)
local function applyDownedLook(player: Player)
	local root, humanoid = getBody(player)
	if not root or not humanoid then
		return
	end
	local downed = player:GetAttribute("Downed") == true
	local prompt = root:FindFirstChild("CprPrompt") :: ProximityPrompt? -- 누워 있는 동안에만 있음
	if downed and not prompt then
		local ignored: { Instance } = {}
		for _, other in Players:GetPlayers() do
			if other.Character then
				table.insert(ignored, other.Character)
			end
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = ignored
		params.RespectCanCollide = true
		local position = root.Position
		local hit = workspace:Raycast(position, Vector3.new(0, -100, 0), params)
		local floor = if hit then hit.Position.Y else position.Y - 3
		local _, turn = root.CFrame:ToOrientation()
		root.Anchored = true
		humanoid.PlatformStand = true -- 서 있는 동작을 멈춤
		root.CFrame = CFrame.new(position.X, floor + 0.8, position.Z) * CFrame.Angles(0, turn, 0) * CFrame.Angles(math.pi / 2, 0, 0) -- 하늘을 보고 누움

		local cpr = Instance.new("ProximityPrompt")
		cpr.Style = Enum.ProximityPromptStyle.Custom -- 안내는 클라이언트의 PromptBar 가 화면 아래에 그림
		cpr.Name = "CprPrompt"
		cpr.ActionText = "심폐소생술"
		cpr.ObjectText = player.DisplayName
		cpr.HoldDuration = GameConfig.Knockout.CprSeconds
		cpr.MaxActivationDistance = GameConfig.Knockout.CprRange
		cpr.RequiresLineOfSight = false
		cpr.Enabled = (player:GetAttribute("DownUntil") or 0) > 0
		cpr:SetAttribute("Turn", turn)
		cpr.Triggered:Connect(function(rescuer)
			revive(rescuer, player)
		end)
		cpr.Parent = root
	elseif prompt and not downed then
		root.CFrame = CFrame.new(root.Position + Vector3.new(0, 2.6, 0)) * CFrame.Angles(0, prompt:GetAttribute("Turn") or 0, 0)
		humanoid.PlatformStand = false
		root.Anchored = false
		prompt:Destroy()
	end
end

local function setDowned(player: Player, downed: boolean)
	if downed then
		StaminaService.Stop(player) -- 쉬던 중이면 일어난 자리에서 쓰러짐
		PropService.Drop(player) -- 들고 있던 창문이나 가구를 놓침
		SledService.Release(player)
		player:SetAttribute("HPDraining", false)
	end
	player:SetAttribute("Downed", downed)
	player:SetAttribute("DownUntil", if downed then workspace:GetServerTimeNow() + GameConfig.Knockout.Seconds else 0)
	applyDownedLook(player)
end

-- 심폐소생술을 끝까지 했을 때. 거리와 남은 시간을 서버가 다시 확인
function revive(rescuer: Player, player: Player)
	local Knockout = GameConfig.Knockout
	local rescuerRoot, root = getBody(rescuer), getBody(player)
	if phase == "Over" or rescuer == player or rescuer:GetAttribute("Downed") or not player:GetAttribute("Downed") or not rescuerRoot or not root then
		return
	elseif (rescuerRoot.Position - root.Position).Magnitude > Knockout.CprRange + 4 or workspace:GetServerTimeNow() > (player:GetAttribute("DownUntil") or 0) then
		return
	end
	player:SetAttribute("HP", Knockout.Health)
	player:SetAttribute("Warmth", math.max(player:GetAttribute("Warmth") or 0, Knockout.MinWarmth))
	player:SetAttribute("Hunger", math.max(player:GetAttribute("Hunger") or 0, Knockout.MinHunger))
	clearInjuries(player) -- 상처도 돌봐 줌 (아니면 곧바로 다시 쓰러짐)
	setDowned(player, false)
	notify(nil, string.format("💞 %s님이 심폐소생술로 %s님을 살렸어요!", rescuer.DisplayName, player.DisplayName), "#86EFAC")
end

-- =========================================================================
-- 자원
-- =========================================================================
-- 베리 덤불 뒤지기: 찾을 확률은 자연지식 스킬. 못 찾아도 덤불은 사라짐 (true)
local function searchBerries(player: Player): boolean
	if Inventory.GetRoom(player, "Berry") <= 0 then
		notify(player, "🎒 가방이 가득 찼어요!", "#FCA5A5")
		return false
	end
	if math.random() < SkillCatalog.GetChance(SkillCatalog.GetLevel(player, "Nature")) then
		local amount = GameConfig.Berries.Amount
		local count = math.min(math.random(amount[1], amount[2]), Inventory.GetRoom(player, "Berry"))
		Inventory.Add(player, "Berry", count)
		notify(player, string.format("🫐 베리 %d개를 찾았어요!", count), "#86EFAC")
	else
		notify(player, "🫐 먹을 만한 베리가 없어요.", "#CBD5E1")
	end
	SkillService.Use(player, "Nature")
	StaminaService.Spend(player, GameConfig.Stamina.Gather)
	return true
end

-- 버섯 따기: 항생버섯을 알아볼 확률은 자연지식 스킬. 못 알아봐도 버섯은 사라짐 (true)
local function pickMushroom(player: Player): boolean
	if Inventory.GetRoom(player, "Mushroom") <= 0 then
		notify(player, "🎒 가방이 가득 찼어요!", "#FCA5A5")
		return false
	end
	if math.random() < SkillCatalog.GetChance(SkillCatalog.GetLevel(player, "Nature")) then
		Inventory.Add(player, "Mushroom", 1)
		notify(player, "🍄 항생버섯을 찾았어요!", "#86EFAC")
	else
		notify(player, "🍄 약으로 쓸 수 없는 버섯이라 버렸어요.", "#CBD5E1")
	end
	SkillService.Use(player, "Nature")
	StaminaService.Spend(player, GameConfig.Stamina.Gather)
	return true
end

local function onGather(player: Player, kind: string): boolean
	if phase == "Over" or player:GetAttribute("Downed") then
		return false
	end
	if kind == "BerryBush" then
		return searchBerries(player)
	elseif kind == "Mushroom" then
		return pickMushroom(player)
	end
	if Inventory.Add(player, kind, 1) > 0 then
		notify(player, "🎒 가방이 가득 찼어요!", "#FCA5A5")
		return false
	end
	StaminaService.Spend(player, GameConfig.Stamina.Gather)
	return true
end

-- 성냥을 한 번 씀. 다 쓴 성냥갑은 사라짐. 성냥이 없으면 false
local function useMatch(player: Player): boolean
	for slot = 1, Inventory.GetCapacity(player) do
		local id, _, uses = Inventory.Read(player, slot)
		if id == "Match" then
			local left = (uses or 1) - 1
			Inventory.Write(player, slot, if left > 0 then id else "", if left > 0 then 1 else 0, left)
			notify(player, string.format("🔥 성냥으로 불을 붙였어요! (이 성냥갑 %d회 남음)", left), "#FDBA74")
			return true
		end
	end
	notify(player, "🔥 불을 붙일 성냥이 없어요! 동료에게 부탁하거나 상자에서 찾아보세요.", "#FCA5A5")
	return false
end

-- 먹기(F): 적게 채우는 음식부터. 구우면 더 채워지는 작물은 그다음, 날고기와 날생선은 다른 음식이 없을 때만
local foods: { any } = {}
for _, item in Inventory.Items do
	if item.Hunger then
		table.insert(foods, item)
	end
end
table.sort(foods, function(a, b)
	if a.IsRaw ~= b.IsRaw then
		return not a.IsRaw
	end
	if (a.CooksTo ~= nil) ~= (b.CooksTo ~= nil) then
		return a.CooksTo == nil
	end
	return a.Hunger < b.Hunger
end)

-- 포만감을 채우고 알림. 음식을 가방에서 빼는 것은 부르는 쪽에서
local function applyFood(player: Player, food: any)
	local gain = food.Hunger
	if food.Id == "Berry" then
		gain *= SkillCatalog.GetBerryEffect(SkillCatalog.GetLevel(player, "Nature"))
	end
	local before = player:GetAttribute("Hunger") or 0
	player:SetAttribute("Hunger", math.min(Survival.Max, before + gain))
	notify(player, string.format("%s %s을(를) 먹었어요! 포만감 +%d", food.Icon, food.Name, gain), "#FDE68A")
	if food.IsRaw and not player:GetAttribute("Parasite") and math.random() < GameConfig.Parasite.Chance then
		player:SetAttribute("Parasite", true)
		notify(player, string.format("🐛 %s을(를) 날로 먹고 감염됐어요! 포만감이 빨리 줄어요. 항생제나 항생버섯이 필요해요.", food.Name), "#FCA5A5")
	end
	TutorialService.OnEat(player, food.Id, before)
end

-- 가방의 slot 칸에 든 음식을 한 번 먹음. 나눠 먹는 음식(Uses)은 남은 횟수만 줄고, 다 먹으면 사라짐
local function eatOnce(player: Player, slot: number, food: any)
	local _, count, left = Inventory.Read(player, slot)
	if food.Uses and (left or 1) > 1 then
		Inventory.Write(player, slot, food.Id, count, (left or 1) - 1)
	else
		Inventory.Write(player, slot, food.Id, count - 1)
	end
	applyFood(player, food)
end

local function eat(player: Player)
	local hunger = player:GetAttribute("Hunger") or 0
	if hunger >= Survival.Max then
		return
	end
	for _, food in foods do
		local best, fewest = nil, math.huge -- 이미 뜯어서 조금 남은 봉지부터
		for slot = 1, Inventory.GetCapacity(player) do
			local id, _, left = Inventory.Read(player, slot)
			if id == food.Id and (left or 1) <= fewest then
				best, fewest = slot, left or 1
			end
		end
		if best then
			eatOnce(player, best, food)
			return
		end
	end
end

-- 수납 가구: 여러 명이 함께 쓰는 보관함. 내용물은 가구의 속성에 저장
local containers: { [Model]: boolean } = {}
local carcasses: { [Model]: boolean } = {} -- 잡은 동물과 낚시로 건진 상자 (상자처럼 열 수 있고, 새 판에 다시 채우지 않음)

-- 등급 → 그 등급의 옷 Id 목록
local clothesByTier: { { string } } = {}
for id, item in Inventory.Items do
	if item.Tier and not item.IsGear then
		clothesByTier[item.Tier] = clothesByTier[item.Tier] or {}
		table.insert(clothesByTier[item.Tier], id)
	end
end

-- 비중 표에서 하나를 무작위로 고름. 비중이 클수록 잘 나옴
local function pickWeighted(weights: { [any]: number }): any
	local total = 0
	for _, weight in weights do
		total += weight
	end
	local roll = math.random() * total
	local picked
	for key, weight in weights do
		picked = key
		roll -= weight
		if roll <= 0 then
			break
		end
	end
	return picked
end

-- 등급 비중에 따라 옷 하나를 고름
local function pickClothing(): string
	local clothes = clothesByTier[pickWeighted(GameConfig.Clothing.TierWeights)]
	return clothes[math.random(#clothes)]
end

-- 장비가 나올 때 종류와 등급을 고름
local function pickGear(): string
	return Inventory.GetGearId(pickWeighted(GameConfig.Gear.Weights), pickWeighted(GameConfig.Gear.TierWeights))
end

-- 식량이 나올 때 어떤 음식인지 고름
local function pickFood(): string
	return pickWeighted(GameConfig.FoodWeights)
end

local function pickLoot(): string
	local kind = pickWeighted(GameConfig.Containers.Loot.Weights)
	if kind == "Clothes" then
		return pickClothing()
	elseif kind == "Food" then
		return pickFood()
	elseif kind == "Gear" then
		return pickGear()
	elseif kind == "Medicine" then
		return pickWeighted(GameConfig.Containers.Loot.MedicineWeights)
	end
	return kind
end

-- 이 보관함에서 아직 안 나온 아이템이 나올 때까지 다시 뽑음
local function pickNew(used: { [string]: boolean }, pick: () -> string): string?
	for _ = 1, 30 do
		local id = pick()
		if not used[id] then
			used[id] = true
			return id
		end
	end
	return nil
end

-- 여러 칸을 차지하는 같은 아이템(식량 등)은 한 칸씩 건너뛰며 놓아 나란히 붙지 않게 함
local function spreadItem(container: Model, id: string, amount: number)
	local stack = Inventory.Items[id].Stack
	local places = {}
	for slot = 1, Inventory.GetCapacity(container), 2 do
		if Inventory.Read(container, slot) == "" then
			table.insert(places, slot)
		end
	end
	while amount > 0 and #places > 0 do
		local slot = table.remove(places, math.random(#places)) :: number
		local count = math.min(stack, amount)
		Inventory.Write(container, slot, id, count, Inventory.Items[id].Durability)
		amount -= count
	end
end

-- 보관함 하나를 비우고 무작위 아이템으로 채움. 한 보관함에 같은 아이템은 한 번만 뽑힘
local function fillContainer(container: Model)
	local loot = GameConfig.Containers.Loot
	local config = GameConfig.Containers.Kinds[container.Name]
	container:SetAttribute("Checked", false)
	Inventory.Setup(container, config.Capacity)

	-- 무엇을 넣을지 먼저 정함
	local used: { [string]: boolean } = {}
	local singles: { string } = {} -- 한 칸만 차지하는 것 (장비, 그리고 모두 서로 다른 옷)
	local function addClothes(amount: number)
		for _ = 1, amount do
			local id = pickNew(used, pickClothing)
			if id then
				table.insert(singles, id)
			end
		end
	end
	if config.Clothes then
		addClothes(math.random(config.Clothes[1], config.Clothes[2]))
	end
	local kinds = if container:GetAttribute("InRuin") then loot.RuinKinds else loot.Kinds
	for _ = 1, math.random(kinds[1], kinds[2]) do
		local id = pickNew(used, pickLoot)
		local range = if id and loot.AmountByItem[id] then loot.AmountByItem[id] else loot.Amount
		local amount = math.random(range[1], range[2])
		if id and Inventory.Items[id].IsGear then
			table.insert(singles, id)
		elseif id and Inventory.Items[id].Tier then
			table.insert(singles, id)
			addClothes(amount - 1)
		elseif id then
			spreadItem(container, id, amount)
		end
	end
	local bonus = container:GetAttribute("Bonus")
	if bonus and not used[bonus] then
		local range = GameConfig.Coast.BonusAmount
		spreadItem(container, bonus, math.random(range[1], range[2]))
	end
	for _, id in singles do
		Inventory.Add(container, id, 1) -- 남은 칸을 앞에서부터 채움
	end
end

-- 모든 보관함(가구, 여행가방)을 새로 채움
local function fillContainers()
	for container in containers do
		fillContainer(container)
	end
end

local function onOpenContainer(player: Player, container: Model)
	if phase ~= "Over" and not player:GetAttribute("Downed") then
		local lock = TutorialService.GetLock(player, container)
		if lock then
			notify(player, lock, "#FCA5A5")
			return
		end
		if BuildService.IsChest(container) or SledService.IsSled(container) then
			PropService.Stash(player, container) -- 창문이나 가구를 들고 있으면 넣음
		end
		container:SetAttribute("Checked", true)
		GameEvent:FireClient(player, "OpenContainer", { Container = container })
		if container:GetAttribute("OwnerId") then
			TutorialService.Fact(player, "OpenSuitcase")
		end
	end
end

BuildService.SetChestHandler(onOpenContainer)

-- 진짜 수납 가구이고 가까이 있는지 (클라이언트가 보낸 값이라 모두 확인)
local function canUseContainer(player: Player, container: any): boolean
	if typeof(container) ~= "Instance" or not (containers[container] or carcasses[container] or BuildService.IsChest(container) or SledService.IsSled(container)) or TutorialService.GetLock(player, container) then
		return false
	end
	local root = getBody(player)
	return root ~= nil and (root.Position - container:GetPivot().Position).Magnitude <= GameConfig.Containers.UseDistance
end

-- slot 번째 칸을 from 에서 to 로 옮김. 돌려주는 값: 자리가 모자라 남은 개수
local function transferSlot(from: Instance, to: Instance, slot: number): number
	local item, count, durability = Inventory.Read(from, slot)
	if count <= 0 then
		return 0 -- 빈칸 (동료가 먼저 꺼냈을 수도 있음)
	end
	local left = Inventory.Add(to, item, count, durability)
	Inventory.Write(from, slot, item, left, durability) -- 남은 만큼은 그대로 둠
	if left < count and to:IsA("Player") then
		TutorialService.OnTake(to, from, item)
	end
	return left
end

-- 한 칸의 아이템을 통째로 옮기기. taking 이면 가구 → 가방, 아니면 가방 → 가구
local function moveItem(player: Player, taking: boolean, container: any, slot: any)
	if not canUseContainer(player, container) then
		return
	end
	local from: Instance = if taking then container else player
	local to: Instance = if taking then player else container
	if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > Inventory.GetCapacity(from) then
		return
	end
	if not taking and BuildService.IsChest(container) then
		local id = Inventory.Read(player, slot)
		if id ~= "" and not BuildCatalog.IsMaterial(id) then
			notify(player, "📦 공용상자에는 건축 재료(땔감, 돌)와 떼어 온 창문·가구만 넣을 수 있어요!", "#FCA5A5")
			return
		end
	end
	local id, count = Inventory.Read(from, slot)
	if not taking and TutorialService.IsKept(player, id) then
		return
	end
	if taking and count > 0 and Inventory.Items[id].IsProp then -- 창문과 가구는 가방에 못 넣고 손에 듦
		if PropService.Carry(player, id) then
			Inventory.Write(from, slot, id, count - 1)
		end
		return
	end
	if transferSlot(from, to, slot) > 0 then
		notify(player, if taking then "🎒 가방이 가득 찼어요!" else "📦 가득 차서 더 넣을 수 없어요!", "#FCA5A5")
	end
end

-- 보관함의 모든 아이템을 가방으로. 자리가 모자라면 못 옮긴 것은 그대로 남음
local function takeAll(player: Player, container: any)
	if not canUseContainer(player, container) then
		return
	end
	local left = 0
	for slot = 1, Inventory.GetCapacity(container) do
		local item = Inventory.Items[(Inventory.Read(container, slot))]
		if not item or not item.IsProp then -- 창문과 가구는 하나씩 눌러서 손에 듦
			left += transferSlot(container, player, slot)
		end
	end
	if left > 0 then
		notify(player, string.format("🎒 가방이 가득 차서 %d개는 남겨 두었어요!", left), "#FCA5A5")
	end
end

local swingTool: (Player, Tool) -> () -- 아래에서 정의

-- 손에 든 장비의 모양을 속성 HeldSlot 과 맞춤 (리스폰해도 다시 적용)
local function updateHeldItem(player: Player)
	if not getBody(player) then
		return
	end
	local character = player.Character :: Model
	local id, durability = Inventory.GetEquipped(player, player:GetAttribute("HeldSlot") or "")
	local tool = character:FindFirstChildOfClass("Tool")
	if tool and tool.Name ~= id then
		tool:Destroy()
		tool = nil
	end
	if id ~= "" and not tool then
		local newTool = GearBuilder.Build(id)
		local item = Inventory.Items[id]
		if item.Range then
			newTool:SetAttribute("Cooldown", item.Cooldown)
			newTool:SetAttribute("AimSeconds", GameConfig.Aiming.Seconds) -- 조준 표시용
			newTool:SetAttribute("Ranged", true) -- 클라이언트(Hunting)가 겨눈 곳을 "Shoot" 으로 보냄
			notify(player, string.format("%s 클릭하면 바로 쏘고, 길게 누르면 조준해요. 조준 중에는 오른쪽 클릭으로 쏴요!", item.Icon), "#FDE68A")
		elseif item.IsRod then -- 클라이언트(FishingView)가 클릭한 곳을 "Fish" 로 보냄
			notify(player, "🎣 바닷물이나 얼음 구멍을 클릭하면 줄을 던져요. 구멍은 도끼나 망치로 뚫어요. 입질이 오면 바로 다시 클릭!", "#FDE68A")
		else
			newTool:SetAttribute("Cooldown", item.Cooldown or GameConfig.Chopping.Cooldown) -- 클라이언트(SwingMotion)의 동작용
			newTool.Activated:Connect(function() -- 들고 클릭(터치)하면 불림
				swingTool(player, newTool)
			end)
			if item.ChopsTrees then
				notify(player, "🪓 나무 앞에서 클릭하면 벨 수 있어요! 얼음 위에서는 낚시 구멍을 뚫어요.", "#FDE68A")
			end
		end
		newTool.Parent = character
		tool = newTool
	end
	if tool then
		GearBuilder.SetLit(tool, durability > 0)
	end
end

-- 도구 효과를 모두의 화면에 보여 줌 (그리는 것은 클라이언트의 ToolEffects)
local function showEffect(payload: any)
	GameEvent:FireAllClients("Effect", payload)
end

-- 잡은 동물을 상자처럼 열 수 있게 함. 고기는 잡은 사람의 동물지식 스킬만큼 늘어남 (늑대나 곰이 잡았으면 player 는 nil)
local function makeCarcass(player: Player?, animal: any)
	local model = animal.Model
	Inventory.Setup(model, GameConfig.Animals.CarcassSlots)
	for kind, range in GameConfig.Animals.Kinds[animal.Kind].Loot do
		local count = math.random(range[1], range[2])
		if kind == "Meat" and player then
			count += SkillCatalog.GetExtraMeat(SkillCatalog.GetLevel(player, "Animal"))
		end
		Inventory.Add(model, kind, count)
	end
	carcasses[model] = true
	model.Destroying:Connect(function()
		carcasses[model] = nil
	end)
	ContainerBuilder.AddPrompt(model, animal.Root, AnimalService.GetName(animal), onOpenContainer)
	-- 다 꺼내면 잠시 뒤 사라짐
	model.AttributeChanged:Connect(function()
		if model:GetAttribute("Checked") and Inventory.CountAll(model) == 0 then
			task.delay(2, function()
				if Inventory.CountAll(model) == 0 then
					AnimalService.Remove(animal)
				end
			end)
		end
	end)
end

-- 낚시로 건진 상자: 서 있는 곳 옆의 바닥에 놓고, 다 꺼내면 잠시 뒤 사라짐. 물건이 남아 있어도 VanishSeconds 뒤에는 사라짐
local fishedChests = Instance.new("Folder")
fishedChests.Name = "FishedChests"
fishedChests.Parent = workspace

-- 옆, 뒤, 앞 순서로 상자를 놓을 바닥을 찾음. 물 위나 높낮이가 크게 다른 곳은 빼고, 없으면 발밑
local function findChestFrame(player: Player, root: BasePart): CFrame
	local ignored: { Instance } = { fishedChests }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignored, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	local feet = root.Position - Vector3.new(0, 3, 0)
	for _, offset in { Vector3.new(3.2, 0, 0), Vector3.new(-3.2, 0, 0), Vector3.new(0, 0, 3.2), Vector3.new(0, 0, -3.2) } do
		local side = root.CFrame:VectorToWorldSpace(offset)
		local hit = workspace:Raycast(root.Position + side, Vector3.new(0, -6, 0), params)
		if hit and hit.Material ~= Enum.Material.Water and math.abs(hit.Position.Y - feet.Y) < 2 and not workspace:Raycast(root.Position, side * 1.4, params) then
			return CFrame.lookAt(hit.Position, hit.Position - side * Vector3.new(1, 0, 1)) -- 앞면이 낚은 사람 쪽
		end
	end
	return CFrame.new(feet) * root.CFrame.Rotation
end

-- kind: "FishedChest" 또는 "FancyChest"(화려한 미끼로 건진 상자)
local function giveFishedChest(player: Player, kind: string)
	local isFancy = kind == "FancyChest"
	task.wait(0.8) -- 물에서 날아온 뒤 (클라이언트 FishingView)
	local root = getBody(player)
	if not root or phase == "Over" then
		if isFancy then
			BaitService.Refund(player) -- 상자를 놓지 못했으니 산 미끼를 돌려줌
		end
		return
	end
	local frame = findChestFrame(player, root)
	local chest = ContainerBuilder.Create(kind, frame, fishedChests, onOpenContainer)
	for _, id in ChestLoot.Roll(kind) do
		Inventory.Add(chest, id, 1)
	end
	local vanishSeconds = GameConfig.Fishing.Chest.VanishSeconds
	chest:SetAttribute("VanishAt", workspace:GetServerTimeNow() + vanishSeconds) -- 상자 창의 경고 표시용 (InventoryUI)
	task.delay(vanishSeconds, function()
		chest:Destroy() -- 이미 사라졌어도 괜찮음. 열어 둔 창은 저절로 닫힘
	end)
	carcasses[chest] = true
	chest.Destroying:Connect(function()
		carcasses[chest] = nil
	end)
	chest.AttributeChanged:Connect(function()
		if chest:GetAttribute("Checked") and Inventory.CountAll(chest) == 0 then
			task.delay(2, function()
				if chest.Parent and Inventory.CountAll(chest) == 0 then
					chest:Destroy()
				end
			end)
		end
	end)
	GameEvent:FireClient(player, "Face", { Position = frame.Position })
	notify(player, if isFancy then "✨ 화려한 상자를 건져 올렸어요! 옆에 놓인 상자를 열어 보세요." else "🧰 묵직한 상자를 건져 올렸어요! 옆에 놓인 상자를 열어 보세요.", "#FDE047")
end

-- weapon: 맞힌 도구의 종류 (돌이면 "Stone")
local function hitAnimal(player: Player, animal: any, attack: number, from: Vector3, weapon: string)
	local damage = math.round(attack * SkillCatalog.GetDamageScale(SkillCatalog.GetLevel(player, "Animal")))
	local name = AnimalService.GetName(animal)
	local position = animal.Position + Vector3.new(0, animal.Height, 0)
	local isKill = AnimalService.Damage(animal, damage, player, from)
	GameEvent:FireClient(player, "Dealt", { Damage = damage, Position = position, IsKill = isKill })
	showEffect({ Kind = "Struck", Animal = animal.Model }) -- 맞은 동물이 번쩍이며 움찔함 (AnimalView)
	if isKill then
		makeCarcass(player, animal)
		notify(player, string.format("🎯 %s을(를) 잡았어요! 가까이 가서 열어 보세요.", name), "#86EFAC")
		TutorialService.Fact(player, "Kill_" .. animal.Kind .. "_" .. weapon)
	else
		notify(player, string.format("🎯 %s에게 피해 %d!", name, damage), "#FDE68A")
	end
	SkillService.Use(player, "Animal")
end

-- 늑대와 곰의 위협: 같은 사람에게는 몇 초에 한 번만 알림
local lastWarned: { [Player]: number } = {}
Players.PlayerRemoving:Connect(function(player)
	lastWarned[player] = nil
end)
local function onAnimalWarn(player: Player, kind: string)
	local now = os.clock()
	if now - (lastWarned[player] or 0) < 5 then
		return
	end
	lastWarned[player] = now
	local seconds = GameConfig.Animals.WarnSeconds
	notify(
		player,
		if kind == "Wolf"
			then string.format("🐺 늑대가 무리를 부르며 으르렁거려요! %d초 안에 물러나세요!", seconds)
			else string.format("🐻 곰이 위협하고 있어요! %d초 안에 물러나세요!", seconds),
		"#FCA5A5"
	)
end

-- 공격당했을 때 확률로 부상을 입음. 이미 있는 부상은 겹치지 않음. 돌려주는 값: 새로 생긴 부상 설명
local function rollInjuries(player: Player, kind: string, blocked: number): string
	local chance = GameConfig.Injuries.Chance[kind]
	if not chance then
		return ""
	end
	local function isHurt(id: string): boolean
		return math.random() < chance[id] * (1 - blocked)
	end
	local added = ""
	if not player:GetAttribute("Fracture") and isHurt("Fracture") then
		player:SetAttribute("Fracture", true)
		added ..= " 🦴 골절!"
	end
	if not player:GetAttribute("Bleeding") and isHurt("Bleeding") then
		player:SetAttribute("Bleeding", true)
		added ..= " 🩸 출혈!"
	end
	local isInfected = (player:GetAttribute("InfectedUntil") or 0) > 0 or player:GetAttribute("SevereWound")
	if not isInfected and isHurt("Infection") then
		player:SetAttribute("InfectedUntil", workspace:GetServerTimeNow() + GameConfig.Injuries.InfectionSeconds)
		added ..= " 🦠 상처 감염!"
	end
	return added
end

-- 동물에게 다침. 방어력만큼 퍼센트로 덜 다치고, HP가 0이 되면 기절함
local function onAnimalAttack(player: Player, name: string, damage: number, kind: string)
	if phase == "Over" or player:GetAttribute("Downed") then
		return
	end
	StaminaService.Stop(player) -- 쉬다가 공격당하면 일어남
	local Clothing = GameConfig.Clothing
	local blocked = math.min(Clothing.DefenseMax, Inventory.GetStats(player).Defense) / 100 -- 막는 비율 (방어력 90 이면 0.9)
	local lost = math.max(1, math.round(damage * (1 - blocked)))
	local hp = math.max(0, (player:GetAttribute("HP") or 0) - lost)
	player:SetAttribute("HP", hp)
	GameEvent:FireClient(player, "Hurt", { Damage = lost })
	if hp <= 0 then
		setDowned(player, true)
		notify(nil, string.format("💔 %s님이 %s에게 당해 기절했어요! 빨리 심폐소생술을 해 주세요.", player.DisplayName, name), "#7DD3FC")
	else
		notify(player, string.format("💥 %s의 공격! HP -%d", name, lost) .. rollInjuries(player, kind, blocked), "#FCA5A5")
	end
end

-- 높은 곳에서 떨어져 다침 (FallService 가 높이로 계산한 피해). 방어력으로는 막지 못함
local function onFall(player: Player, damage: number)
	if phase == "Over" or player:GetAttribute("Downed") then
		return
	end
	local hp = math.max(0, (player:GetAttribute("HP") or 0) - damage)
	player:SetAttribute("HP", hp)
	GameEvent:FireClient(player, "Hurt", { Damage = damage })
	if hp <= 0 then
		setDowned(player, true)
		notify(nil, string.format("💔 %s님이 높은 곳에서 떨어져 기절했어요! 빨리 심폐소생술을 해 주세요.", player.DisplayName), "#7DD3FC")
	else
		local added = ""
		if not player:GetAttribute("Fracture") and math.random() < damage * GameConfig.Fall.FracturePerDamage then
			player:SetAttribute("Fracture", true)
			added = " 🦴 골절!"
		end
		notify(player, string.format("💥 높은 곳에서 떨어졌어요! HP -%d", damage) .. added, "#FCA5A5")
	end
end

-- 손에 든 장비를 지금 쓸 수 있는지 확인. 돌려주는 값: 몸통, 장착 칸, 아이템 정보, 내구도 (쓸 수 없으면 nil)
local lastSwing: { [Player]: number } = {}
local function readyHeldItem(player: Player, isRanged: boolean): (BasePart?, string, any, number)
	local root = getBody(player)
	local slotId = player:GetAttribute("HeldSlot") or ""
	local id, durability = Inventory.GetEquipped(player, slotId)
	local item = Inventory.Items[id]
	if not root or not item or phase == "Over" or player:GetAttribute("Downed") or (item.Range ~= nil) ~= isRanged then
		return nil, "", nil, 0
	end
	local now = os.clock()
	if now - (lastSwing[player] or 0) < (item.Cooldown or GameConfig.Chopping.Cooldown) then
		return nil, "", nil, 0
	end
	lastSwing[player] = now
	if durability <= 0 then
		notify(player, string.format("🔧 %s의 내구도가 다 닳아서 쓸 수 없어요!", item.Name), "#FCA5A5")
		return nil, "", nil, 0
	end
	return root, slotId, item, durability
end

-- 내구도가 0이 된 장비를 없앰. 그사이 손에서 내렸거나 가방에 넣었어도 찾아서 없앰
local function breakGear(player: Player, id: string)
	if not player.Parent then
		return
	end
	local item = Inventory.Items[id]
	local isFound = false
	for _, slotId in item.Slots do
		local equippedId, durability = Inventory.GetEquipped(player, slotId)
		if equippedId == id and durability <= 0 then
			Inventory.SetEquipped(player, slotId, "", 0)
			if player:GetAttribute("HeldSlot") == slotId then
				player:SetAttribute("HeldSlot", "")
				updateHeldItem(player)
			end
			isFound = true
		end
	end
	for slot = 1, Inventory.GetCapacity(player) do
		local bagId, _, durability = Inventory.Read(player, slot)
		if bagId == id and (durability or 0) <= 0 then
			Inventory.Write(player, slot, "", 0)
			isFound = true
		end
	end
	if not isFound then
		return
	end
	local root = getBody(player)
	if root then
		showEffect({ Kind = "Break", Position = (root.CFrame * CFrame.new(1.2, 0.2, -1.6)).Position })
	end
	notify(player, if item.BurnPerSecond then string.format("🔥 %s이(가) 다 타서 없어졌어요!", item.Name) else string.format("💥 %s이(가) 부서졌어요!", item.Name), "#FCA5A5")
end

local function wearHeldItem(player: Player, slotId: string, item: any, durability: number, amount: number)
	local left = math.max(0, durability - amount)
	Inventory.SetEquipped(player, slotId, item.Id, left)
	updateHeldItem(player) -- 횃불이 다 닳았으면 불을 끔
	local low = math.floor(item.Durability * GameConfig.GearLowRatio)
	if left <= 0 then
		task.delay(0.35, breakGear, player, item.Id) -- 마지막으로 때리거나 쏜 모습이 보인 뒤에 부서짐
	elseif durability > low and left <= low then
		notify(player, string.format("🔧 %s이(가) 곧 부서질 것 같아요! (내구도 %d)", item.Name, left), "#FDBA74")
	end
end
local function useHammer(player: Player) -- 짓거나 철거하거나 가구를 떼면 손에 든 망치가 닳음
	local slotId = player:GetAttribute("HeldSlot") or ""
	local id, durability = Inventory.GetEquipped(player, slotId)
	if id ~= "" then
		wearHeldItem(player, slotId, Inventory.Items[id], durability, GameConfig.Building.HammerWear)
	end
end
BuildService.SetToolHandler(useHammer)

-- 도끼나 망치로 앞의 얼음을 쳐서 낚시 구멍을 뚫음. 앞에 얼음이 없으면 아무 일도 없음
local function hitIce(player: Player, slotId: string, item: any, durability: number)
	if not item.BreaksIce then
		return
	end
	local point, isOpened = FishingService.HitIce(player, item.Work)
	if not point then
		return
	end
	showEffect({ Kind = "Ice", Position = point, IsOpened = isOpened, ToolId = item.Kind, Player = player })
	wearHeldItem(player, slotId, item, durability, GameConfig.Fishing.HoleWear)
	if isOpened then
		notify(player, "🎣 얼음 구멍이 뚫렸어요! 낚싯대를 들고 구멍을 클릭하세요. 여섯 시간이 지나면 다시 얼어요.", "#86EFAC")
	end
end

-- 휘두르기: 앞의 동물을 때리고, 동물이 없으면 도끼는 나무를 벰. 벨 것도 없으면 도끼와 망치는 얼음을 침. 사람에게는 효과가 없음
function swingTool(player: Player, tool: Tool)
	if tool.Parent ~= player.Character then
		return
	end
	local root, slotId, item, durability = readyHeldItem(player, false)
	if not root then
		return
	end
	showEffect({ Kind = "Swing", Tool = tool })
	StaminaService.Spend(player, GameConfig.Stamina.Swing)
	-- 도구가 내려오는 순간에 맞음 (그 전에 클라이언트가 클릭한 쪽으로 몸을 돌림)
	task.wait(SwingMotions[item.Kind].Strike)
	-- 그사이 도구를 바꿨거나, 기절했거나, 판이 끝났으면 맞지 않음
	if tool.Parent ~= player.Character or not getBody(player) or player:GetAttribute("Downed") or phase == "Over" then
		return
	end
	durability = select(2, Inventory.GetEquipped(player, slotId))
	local animal = AnimalService.FindNear(root.CFrame, GameConfig.Animals.MeleeRange)
	if animal then
		wearHeldItem(player, slotId, item, durability, GameConfig.Animals.WearPerHit)
		GameEvent:FireClient(player, "Face", { Position = animal.Position })
		showEffect({ Kind = "Hit", Position = animal.Position + Vector3.new(0, animal.Height, 0), ToolId = item.Kind, From = root.Position, Player = player })
		hitAnimal(player, animal, item.Attack, root.Position, item.Kind)
		return
	end
	if not item.ChopsTrees then
		hitIce(player, slotId, item, durability) -- 허공에 휘두르면 닳지 않음
		return
	end
	local config = GameConfig.Chopping
	local cratePoint, cans = CoastBuilder.ChopCrate(root.CFrame, onGather) -- 통조림 공장의 나무 궤짝
	if cratePoint then
		GameEvent:FireClient(player, "Face", { Position = cratePoint })
		showEffect({ Kind = "Chop", Position = cratePoint, From = root.Position, Player = player })
		wearHeldItem(player, slotId, item, durability, config.WearPerHit)
		if cans then
			notify(player, string.format("📦 상자가 부서졌어요! 흩어진 통조림 %d개를 주우세요.", cans), "#86EFAC")
		end
		return
	end
	local level = SkillCatalog.GetLevel(player, "Chop")
	local hitPoint, fellAt, fellTo = WorldBuilder.ChopTree(root.CFrame, SkillCatalog.GetChopHits(math.round(config.HitsPerTree / item.Work), level))
	if not hitPoint then
		hitIce(player, slotId, item, durability)
		return
	end
	GameEvent:FireClient(player, "Face", { Position = hitPoint })
	showEffect({ Kind = "Chop", Position = hitPoint, From = root.Position, Player = player })
	wearHeldItem(player, slotId, item, durability, config.WearPerHit)
	if fellAt then
		local wood = SkillCatalog.GetChopWood(config.WoodPerTree, level)
		local branches = math.random(config.BranchesPerTree[1], config.BranchesPerTree[2])
		notify(player, string.format("🪵 나무가 쓰러졌어요! 흩어진 장작 %d개와 나뭇가지 %d개를 주우세요.", wood, branches), "#86EFAC")
		task.delay(1.1, function() -- 나무가 바닥에 닿은 뒤
			showEffect({ Kind = "Fell", Position = fellAt, Direction = fellTo })
			WorldBuilder.DropItem("Wood", fellAt, wood, onGather)
			WorldBuilder.DropItem("Branch", fellAt, branches, onGather)
		end)
		TutorialService.OnChop(player)
	end
	SkillService.Use(player, "Chop")
end

-- 쏘기: aim 은 클라이언트가 겨눈 곳. 맞았는지는 서버가 거리, 가림, 명중률로 판단
local function shoot(player: Player, aim: any)
	if typeof(aim) ~= "Vector3" or aim ~= aim or aim.Magnitude > 100000 then
		return
	end
	local aimed = getAim(player)
	local root, slotId, item, durability = readyHeldItem(player, true)
	if not root then
		return
	end
	if item.Ammo then
		if Inventory.Count(player, item.Ammo) <= 0 then
			notify(player, string.format("%s이(가) 없어요!", Inventory.Items[item.Ammo].Name), "#FCA5A5")
			return
		end
		Inventory.Remove(player, item.Ammo, 1)
	end
	wearHeldItem(player, slotId, item, durability, GameConfig.Animals.WearPerHit)

	local origin = root.Position + Vector3.new(0, 1.5, 0)
	local animal, distance = AnimalService.FindTarget(origin, aim, item.Range)
	local tool = (player.Character :: Model):FindFirstChildOfClass("Tool")
	-- 총알은 바로, 화살은 날아가는 시간만큼 뒤에 맞음
	local function getFlightSeconds(to: Vector3): number
		return if item.Ammo == "Arrow" then math.clamp((to - origin).Magnitude / 220, 0.05, 0.6) else 0
	end
	local function showShot(to: Vector3, isHit: boolean)
		showEffect({ Kind = "Shot", Tool = tool, From = origin, To = to, IsHit = isHit, IsArrow = item.Ammo == "Arrow", Seconds = getFlightSeconds(to), ToolId = item.Kind })
	end
	if animal then
		TutorialService.OnSpot(player, aim) -- 조준할 수 없는 터치 기기에서는 쏘아서 발견함
	end
	local isGun = item.Ammo == "Bullet" -- 총소리는 주위의 동물을 쫓음. 활은 조용함
	if not animal then
		if isGun then
			AnimalService.Scare(root.Position)
		end
		local offset = aim - origin
		if offset.Magnitude > 0.1 then
			showShot(origin + offset.Unit * math.min(offset.Magnitude, item.Range), false)
		end
		return -- 겨눈 동물이 없으면 스킬 횟수에 넣지 않음
	end
	local level = SkillCatalog.GetLevel(player, item.Skill)
	local chance = if item.Skill == "Bow" then SkillCatalog.GetBowChance(level) else SkillCatalog.GetChance(level)
	chance *= 1 - 0.3 * distance / item.Range -- 최대 사거리에서는 30% 낮아짐
	chance = 1 - (1 - chance) * (1 - GameConfig.Aiming.MissReduction * aimed) -- 조준할수록 덜 빗나감
	local target = animal.Position + Vector3.new(0, animal.Height, 0)
	local isHit = math.random() < chance
	if isGun then
		AnimalService.Scare(root.Position, if isHit then animal else nil)
	end
	if isHit then
		showShot(target, true)
		local flightSeconds = getFlightSeconds(target)
		if flightSeconds > 0 then
			task.wait(flightSeconds)
		end
		if player.Parent and not animal.Dead and animal.Model.Parent then -- 날아가는 사이 다른 사람이 잡았을 수 있음
			hitAnimal(player, animal, item.Attack, root.Position, item.Kind)
		end
	else
		showShot(target + Vector3.new(math.random(-3, 3), math.random(2, 4), math.random(-3, 3)), false)
		if not isGun then -- 총이 빗나가면 소리에 놀라 이미 달아나고 있음
			AnimalService.Provoke(animal, player, root.Position)
		end
		notify(player, "💨 빗나갔어요!", "#CBD5E1")
	end
	SkillService.Use(player, item.Skill)
end

-- 돌 던지기: aim 은 클라이언트가 가리킨 곳. 없으면(가방 메뉴) 몸이 향한 쪽. 가방의 돌을 하나 씀
local lastThrow: { [Player]: number } = {}
local function throwStone(player: Player, aim: any)
	local config = GameConfig.Throwing
	local root = getBody(player)
	if not root or BuildService.IsBuilding(player) or (player:GetAttribute("Carrying") or "") ~= "" or os.clock() - (lastThrow[player] or 0) < config.Cooldown then
		return
	elseif Inventory.Count(player, "Stone") <= 0 then
		notify(player, "🪨 던질 돌이 없어요! 눈밭에서 주워 오세요.", "#FCA5A5")
		return
	end
	local origin = root.Position + Vector3.new(0, 1.5, 0)
	if typeof(aim) ~= "Vector3" or aim ~= aim or aim.Magnitude > 100000 or (aim - origin).Magnitude < 1 then
		aim = origin + root.CFrame.LookVector * config.Range
	end
	lastThrow[player] = os.clock()
	Inventory.Remove(player, "Stone", 1)
	StaminaService.Spend(player, GameConfig.Stamina.Swing)
	GameEvent:FireClient(player, "Face", { Position = aim })

	local animal, distance = AnimalService.FindTarget(origin, aim, config.Range)
	local isHit = animal ~= nil and math.random() < config.HitChance * (1 - 0.3 * distance / config.Range)
	local offset = aim - origin
	local to = origin + offset.Unit * math.min(offset.Magnitude, config.Range)
	if animal then
		to = animal.Position + (if isHit then Vector3.new(0, animal.Height, 0) else Vector3.new(math.random(-3, 3), 0, math.random(-3, 3)))
	end
	local seconds = math.max(0.1, (to - origin).Magnitude / config.Speed)
	showEffect({ Kind = "Throw", Character = player.Character, From = origin, To = to, IsHit = isHit, Seconds = seconds })
	if not animal then
		return
	end
	task.wait(SwingMotions.Throw.Strike + seconds) -- 손을 떠난 돌이 닿을 때
	if not player.Parent or phase == "Over" or animal.Dead or not animal.Model.Parent then
		return
	elseif isHit then
		hitAnimal(player, animal, config.Damage, origin, "Stone")
	else
		AnimalService.Provoke(animal, player, origin)
		notify(player, "💨 빗나갔어요!", "#CBD5E1")
	end
end
Players.PlayerRemoving:Connect(function(player)
	lastSwing[player] = nil
	lastThrow[player] = nil
end)

local function holdSlot(player: Player, slotId: string)
	if slotId ~= "" then
		PropService.Drop(player) -- 장비를 들면 들고 있던 창문이나 가구는 바닥에
	end
	player:SetAttribute("HeldSlot", slotId)
	updateHeldItem(player)
end

-- 장비 칸의 것을 손에 들기. 이미 들고 있으면 내림. 빈칸이면 들고 있던 창문이나 가구만 내려놓음
local function toggleHold(player: Player, slotId: any)
	if slotId ~= "Gear1" and slotId ~= "Gear2" and slotId ~= "Gear3" then
		return
	end
	if player:GetAttribute("HeldSlot") == slotId then
		holdSlot(player, "")
	elseif Inventory.GetEquipped(player, slotId) ~= "" then
		holdSlot(player, slotId)
	else
		PropService.Drop(player)
	end
end

-- 손에 든 횃불이 타서 줄어듦. 1 이상 쌓일 때만 속성을 바꿈
local burned: { [Player]: number } = {}
local function burnHeldItem(player: Player, dt: number)
	local slotId = player:GetAttribute("HeldSlot") or ""
	local id, durability = Inventory.GetEquipped(player, slotId)
	local item = Inventory.Items[id]
	if not item or not item.BurnPerSecond or durability <= 0 then
		return
	end
	local total = (burned[player] or 0) + item.BurnPerSecond * dt
	local lost = math.floor(total)
	burned[player] = total - lost
	if lost <= 0 then
		return
	end
	durability = math.max(0, durability - lost)
	Inventory.SetEquipped(player, slotId, id, durability)
	if durability == 0 then
		breakGear(player, id)
	end
end
Players.PlayerRemoving:Connect(function(player)
	burned[player] = nil
end)

-- 가방의 slot 번째 옷이나 장비 장착. 이미 입은 옷이 있으면 그 자리로 바꿔 넣음
local function equip(player: Player, slot: any)
	if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > Inventory.GetCapacity(player) then
		return
	end
	local id, _, durability = Inventory.Read(player, slot)
	local target = Inventory.GetEquipTarget(player, id)
	if not target then
		return -- 빈칸이거나 입을 수 없는 아이템
	end
	local oldId, oldDurability = Inventory.GetEquipped(player, target)
	Inventory.SetEquipped(player, target, id, durability or 0)
	Inventory.Write(player, slot, oldId, if oldId == "" then 0 else 1, oldDurability)
	if Inventory.Items[id].IsGear then
		holdSlot(player, target) -- 새로 장착한 장비는 바로 손에 듦
	end
end

-- 가방의 오른쪽 클릭 메뉴 (먹기, 사용하기, 분해하기, 버리기)
-- 메뉴를 연 사이 칸의 내용이 바뀔 수 있어서, 고른 아이템의 Id 가 지금도 그 칸에 있는지 확인
local function readMenuSlot(player: Player, slot: any, id: any): (any, number, number?)
	if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > Inventory.GetCapacity(player) then
		return nil, 0, nil
	end
	local slotId, count, durability = Inventory.Read(player, slot)
	if slotId == "" or slotId ~= id then
		return nil, 0, nil
	end
	return Inventory.Items[slotId], count, durability
end

local function eatSlot(player: Player, slot: any, id: any)
	local item = readMenuSlot(player, slot, id)
	if not item or not item.Hunger then
		return
	end
	if (player:GetAttribute("Hunger") or 0) >= Survival.Max then
		notify(player, "😋 배가 불러서 지금은 먹을 수 없어요.", "#CBD5E1")
		return
	end
	eatOnce(player, slot, item)
end

-- 치료 도구를 씀. 맞는 부상이 없으면 쓰지 않고 그대로 둠
local INJURY_NAMES = { Fracture = "골절", Bleeding = "출혈", Infection = "상처 감염", Parasite = "감염" }
local function treat(player: Player, slot: number, item: any)
	local id = item.Cures
	local isHurt
	if id == "Infection" then
		isHurt = (player:GetAttribute("InfectedUntil") or 0) > 0 or player:GetAttribute("SevereWound")
	else
		isHurt = player:GetAttribute(id)
	end
	if not isHurt then
		notify(player, string.format("%s 지금은 치료할 %s이 없어요.", item.Icon, INJURY_NAMES[id]), "#CBD5E1")
		return
	end
	if id == "Infection" then
		player:SetAttribute("InfectedUntil", 0)
		player:SetAttribute("SevereWound", false)
	else
		player:SetAttribute(id, false)
	end
	local _, count = Inventory.Read(player, slot)
	Inventory.Write(player, slot, item.Id, count - 1)
	notify(player, string.format("%s %s(으)로 %s을 치료했어요!", item.Icon, item.Name, INJURY_NAMES[id]), "#86EFAC")
end

-- 구급상자로 HP 를 회복. 시간이 걸리고, 다 쓴 뒤에 구급상자가 사라짐
local function heal(player: Player, slot: number, item: any)
	local Health = GameConfig.Health
	if (player:GetAttribute("HP") or 0) >= Health.Max then
		notify(player, item.Icon .. " HP가 가득 차 있어요.", "#CBD5E1")
		return
	end
	if not CraftService.Wait(player, item.Icon .. " " .. item.Name .. " 사용", GameConfig.FirstAid.Seconds) then
		return
	end
	-- 기다리는 사이에 버리거나 상자에 넣었을 수 있으므로 다시 확인
	local id, count = Inventory.Read(player, slot)
	local isUsed = id == item.Id
	if isUsed then
		Inventory.Write(player, slot, id, count - 1)
	else
		isUsed = Inventory.Count(player, item.Id) > 0 -- 가방 안에서 자리를 옮김
		if isUsed then
			Inventory.Remove(player, item.Id, 1)
		end
	end
	GameEvent:FireClient(player, "CraftEnd", { IsSuccess = isUsed, Text = if isUsed then "회복!" else nil })
	if not isUsed then
		notify(player, item.Icon .. " 구급상자가 없어져서 회복하지 못했어요.", "#FCA5A5")
		return
	end
	player:SetAttribute("HP", math.min(Health.Max, (player:GetAttribute("HP") or 0) + item.Heal))
	notify(player, string.format("%s HP를 %d 회복했어요!", item.Icon, item.Heal), "#86EFAC")
	TutorialService.Fact(player, "UseKit")
end

-- 땔감과 성냥은 가까이 있는 불에, 치료 도구는 내 부상에, 구급상자는 내 HP 에 씀
local onFeedStove: (Player, number) -> () -- 아래에서 정의
local stoveSeconds: { number } = {} -- 집 번호 → 난로가 더 탈 시간 (초)
local stoveKept: { number } = {} -- 집 번호 → 끈 난로에 남겨 둔 시간. 땔감을 넣어 다시 켜면 이어서 탐
local function useItem(player: Player, slot: any, id: any)
	local item = readMenuSlot(player, slot, id)
	local root = getBody(player)
	if not item or not item.UseText or not root then
		return
	end
	if item.Cures then
		treat(player, slot, item)
		return
	elseif item.Heal then
		heal(player, slot, item)
		return
	end
	if item.Id == "Match" then
		if not CampBuilder.RelightNear(player, root.Position, GameConfig.Inventory.UseDistance) then
			notify(player, "🔥 가까이에 꺼진 모닥불이 없어요!", "#CBD5E1")
		end
	elseif item.Id == "Wood" then
		local house = HouseBuilder.GetHouseAt(root.Position)
		if house then
			onFeedStove(player, house)
		else
			notify(player, "🪵 난로가 있는 집 안에서 쓸 수 있어요! 모닥불에는 불을 눌러 넣으세요.", "#CBD5E1")
		end
	end
end

-- 굽거나 요리할 수 있게 타고 있는 불이 가까이 있는지: 작은 모닥불, 난로가 켜진 집 안, 벽난로가 켜진 방
local function isNearFlame(position: Vector3): boolean
	local house = HouseBuilder.GetHouseAt(position)
	return CampBuilder.IsNearFire(position) or BuildService.GetRoom(position).IsHeated or (house ~= nil and stoveSeconds[house] > 0)
end
CraftService.IsNearFlame = isNearFlame

-- 굽기: 다 구울 때까지 불 옆에 있어야 함. picks 의 칸에 든 것을 모두 구움
type Pick = { Slot: number, Id: string }
local cooking: { [Player]: boolean } = {}
local function cook(player: Player, picks: { Pick })
	local root = getBody(player)
	if not root or #picks == 0 or cooking[player] then
		return
	end
	if not isNearFlame(root.Position) then
		notify(player, "🔥 타고 있는 모닥불이나 난로 옆에서 구울 수 있어요!", "#CBD5E1")
		return
	end
	cooking[player] = true
	notify(player, string.format("🔥 음식을 굽고 있어요. %d초 동안 불 옆에 있어 주세요!", GameConfig.Cooking.Seconds), "#FDBA74")
	task.wait(GameConfig.Cooking.Seconds)
	cooking[player] = nil

	-- 기다리는 동안 바뀌었을 수 있으므로 모두 다시 확인
	root = getBody(player)
	if not player.Parent or not root or phase == "Over" or player:GetAttribute("Downed") then
		return
	end
	if not isNearFlame(root.Position) then
		notify(player, "🔥 불에서 멀어지거나 불이 꺼져서 굽지 못했어요.", "#FCA5A5")
		return
	end
	local counts: { [string]: number } = {} -- 구운 음식 Id → 개수
	for _, pick in picks do
		local item, count = readMenuSlot(player, pick.Slot, pick.Id)
		if item and count > 0 then
			Inventory.Write(player, pick.Slot, item.CooksTo, count, Inventory.Items[item.CooksTo].Durability) -- 나눠 먹는 음식은 남은 횟수도
			counts[item.CooksTo] = (counts[item.CooksTo] or 0) + count
		end
	end
	if next(counts) == nil then
		notify(player, "🔥 굽던 음식을 옮겨서 굽지 못했어요.", "#FCA5A5")
		return
	end
	if counts.CookedMeat then
		TutorialService.Fact(player, "Cook_Meat")
	end
	local parts = {}
	for id, count in counts do
		table.insert(parts, string.format("%s %s %d개", Inventory.Items[id].Icon, Inventory.Items[id].Name, count))
	end
	notify(player, table.concat(parts, ", ") .. "를 만들었어요!", "#86EFAC")
end

-- 가방 메뉴의 굽기: 그 칸만
local function cookSlot(player: Player, slot: any, id: any)
	local item = readMenuSlot(player, slot, id)
	if item and item.CooksTo then
		cook(player, { { Slot = slot, Id = id } })
	end
end

-- 불 메뉴의 굽기: 가방에 있는 날고기와 물고기, 작물을 모두
local function cookAll(player: Player)
	local picks: { Pick } = {}
	for slot = 1, Inventory.GetCapacity(player) do
		local id = Inventory.Read(player, slot)
		if id ~= "" and Inventory.Items[id].CooksTo then
			table.insert(picks, { Slot = slot, Id = id })
		end
	end
	if #picks == 0 then
		notify(player, "🥩 구울 재료가 없어요!", "#FCA5A5")
		return
	end
	cook(player, picks)
end

-- 메뉴에서 고른 불을 다루는 방법. 난로, 벽난로, 작은 모닥불이 서로 다르게 저장되어 있어서 같은 모양으로 맞춤
--   SpendWood: 땔감 1개만큼 줄임. 그러면 꺼질 만큼 약하면 줄이지 않고 false
type FireHandle = { IsLit: boolean, AddWood: () -> (), Light: () -> (), SpendWood: () -> boolean, PutOut: () -> () }
local function getFireHandle(player: Player, source: Instance): FireHandle?
	local index = HouseBuilder.GetStoveIndex(source)
	if index then
		return {
			IsLit = stoveSeconds[index] > 0,
			AddWood = function()
				onFeedStove(player, index)
			end,
			Light = function() end, -- 난로는 땔감을 넣으면 바로 탐
			SpendWood = function()
				local perWood = GameConfig.Houses.StoveSecondsPerWood
				if stoveSeconds[index] <= perWood then
					return false
				end
				stoveSeconds[index] -= perWood
				return true
			end,
			PutOut = function()
				stoveKept[index], stoveSeconds[index] = stoveSeconds[index], 0
				HouseBuilder.SetStove(index, 0)
				notify(player, "💨 난로를 껐어요. 땔감을 넣으면 남은 불과 함께 다시 타요.", "#CBD5E1")
			end,
		}
	end
	local fireplace = BuildService.GetFireHandle(player, source)
	if fireplace then
		return fireplace
	end
	local camp = CampBuilder.GetFire(source)
	if not camp then
		return nil
	end
	local config = GameConfig.Camp.Fire
	return {
		IsLit = camp.Lit,
		AddWood = function()
			if Inventory.Count(player, "Wood") <= 0 then
				notify(player, "🪵 넣을 땔감이 없어요. 설원에서 모아 오세요!", "#FCA5A5")
			elseif camp.EndsAt - os.clock() + config.SecondsPerWood > config.MaxSeconds then
				notify(player, "🔥 땔감이 충분해요!", "#FDBA74")
			else
				Inventory.Remove(player, "Wood", 1)
				CampBuilder.AddSeconds(camp, config.SecondsPerWood)
				notify(player, string.format("🪵 땔감을 넣었어요! %d초 더 탈 수 있어요.", camp.EndsAt - os.clock()), "#FDBA74")
				TutorialService.OnFeed(player, camp)
			end
		end,
		Light = function()
			CampBuilder.Relight(camp, player)
		end,
		SpendWood = function()
			if camp.EndsAt - os.clock() <= config.SecondsPerWood then
				return false
			end
			CampBuilder.AddSeconds(camp, -config.SecondsPerWood)
			return true
		end,
		PutOut = function()
			CampBuilder.PutOut(camp)
			notify(player, "💨 작은 모닥불을 껐어요. 성냥으로 다시 붙일 수 있어요.", "#CBD5E1")
		end,
	}
end

-- 불 메뉴에서 고른 것
local function useFire(player: Player, source: any, action: any)
	local root = getBody(player)
	if typeof(source) ~= "Instance" or not source:IsA("PVInstance") or not root then
		return
	end
	local fire = getFireHandle(player, source)
	if not fire or (root.Position - source:GetPivot().Position).Magnitude > GameConfig.Inventory.UseDistance + 1 then
		return
	end
	if action == "Wood" then
		fire.AddWood()
	elseif not fire.IsLit then
		if action == "Light" then
			fire.Light()
		end
	elseif action == "Rest" then
		StaminaService.SitByFire(player, source)
	elseif action == "Cook" then
		cookAll(player)
	elseif action == "Torch" then
		if Inventory.GetRoom(player, "Torch") <= 0 then
			notify(player, "🎒 가방이 가득 찼어요!", "#FCA5A5")
		elseif not fire.SpendWood() then
			notify(player, "🔥 불이 너무 약해요. 땔감을 더 넣고 빼세요!", "#FCA5A5")
		else
			Inventory.Add(player, "Torch", 1)
			notify(player, "🔥 횃불을 하나 뺐어요! 장비 칸에 장착하면 손에 들 수 있어요.", "#FDBA74")
		end
	elseif action == "PutOut" then
		fire.PutOut()
	end
end

local function salvageSlot(player: Player, slot: any, id: any)
	local item = readMenuSlot(player, slot, id)
	if not item or not item.Salvage or TutorialService.IsKept(player, item.Id) then
		return
	end
	local material = Inventory.Items[item.Salvage.Id]
	Inventory.Write(player, slot, "", 0) -- 이 칸이 비므로 재료가 들어갈 자리는 항상 있음
	Inventory.Add(player, material.Id, item.Salvage.Count)
	notify(player, string.format("✂️ %s을(를) 분해해서 %s %s %d개를 얻었어요!", item.Name, material.Icon, material.Name, item.Salvage.Count), "#86EFAC")
end

-- 앞쪽 바닥에 묶음으로 내려놓음. 누구나 다시 주울 수 있음
local function dropInFront(player: Player, root: BasePart, item: any, count: number, durability: number?)
	-- 벽 너머로 떨어지지 않게, 앞이 막혀 있으면 발밑에 놓음
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Model }
	local forward = root.CFrame.LookVector * 3
	local position = if workspace:Raycast(root.Position, forward * 1.4, params) then root.Position else root.Position + forward
	local left = count
	WorldBuilder.DropBundle(item.Id, item.Name, count, position, function(picker)
		if phase == "Over" or picker:GetAttribute("Downed") then
			return left
		end
		left = Inventory.Add(picker, item.Id, left, durability)
		if left > 0 then
			notify(picker, "🎒 가방이 가득 찼어요!", "#FCA5A5")
		end
		return left
	end)
end

-- 가방의 칸에 든 것을 모두 내려놓음
local function dropSlot(player: Player, slot: any, id: any)
	local item, count, durability = readMenuSlot(player, slot, id)
	local root = getBody(player)
	if item and root and not TutorialService.IsKept(player, item.Id) then
		Inventory.Write(player, slot, "", 0)
		dropInFront(player, root, item, count, durability)
	end
end

-- 입은 옷을 벗어 가방에 넣기
local function unequip(player: Player, slotId: any)
	if type(slotId) ~= "string" then
		return
	end
	for _, slot in EquipmentSlots do
		if slot.Id == slotId then
			local id, durability = Inventory.GetEquipped(player, slotId)
			if id == "" then
				return
			end
			if Inventory.Add(player, id, 1, durability) > 0 then
				notify(player, "🎒 가방이 가득 차서 벗을 수 없어요!", "#FCA5A5")
				return
			end
			Inventory.SetEquipped(player, slotId, "", 0)
			if player:GetAttribute("HeldSlot") == slotId then
				holdSlot(player, "")
			end
		end
	end
end

-- 테스트용(Studio 에서만): 가지고 있지 않은 아이템도 새것으로 바로 장착. 그 칸에 있던 것은 가방에 넣지 않고 없앰
local function testEquip(player: Player, slotId: any, id: any)
	if not RunService:IsStudio() or type(slotId) ~= "string" or type(id) ~= "string" then
		return
	end
	local item = Inventory.Items[id]
	if not item or not item.Slots or not table.find(item.Slots, slotId) then
		return
	end
	Inventory.SetEquipped(player, slotId, id, item.Durability)
	if item.IsGear then
		holdSlot(player, slotId) -- 고른 도구는 바로 손에 듦
	end
end

-- 밖에 있는 동안 입은 옷이 닳음. 1 이상 쌓일 때만 속성을 바꿈
local clothingWear: { [Player]: number } = {}
local function wearClothes(player: Player, amount: number)
	local wear = (clothingWear[player] or 0) + amount
	local lost = math.floor(wear)
	clothingWear[player] = wear - lost
	if lost <= 0 then
		return
	end
	for _, slot in EquipmentSlots do
		local id, durability = Inventory.GetEquipped(player, slot.Id)
		if id ~= "" and durability > 0 and not Inventory.Items[id].IsGear then
			durability = math.max(0, durability - lost)
			Inventory.SetEquipped(player, slot.Id, id, durability)
			if durability == 0 then
				notify(player, string.format("🧵 %s이(가) 다 해져서 효과가 없어졌어요!", Inventory.Items[id].Name), "#FCA5A5")
			end
		end
	end
end
Players.PlayerRemoving:Connect(function(player)
	clothingWear[player] = nil
end)

-- 직접 쓰는 스킬 (불피우기, 동물추적). 건축기술은 BuildService 가 처리
local skillReadyAt: { [Player]: { [string]: number } } = {}
Players.PlayerRemoving:Connect(function(player)
	skillReadyAt[player] = nil
end)

-- 앞쪽 forward 만큼 떨어진 눈 바닥. 집·동굴·비행기 옆이거나 바닥이 아니면 nil
local function findCampSpot(root: BasePart, forward: number): Vector3?
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis
	local spot = root.Position + look * forward
	local ground = Vector3.new(spot.X, math.max(LandscapeBuilder.GetGround(spot.X, spot.Z), BuildService.GetFloorTop(spot.X, spot.Z)), spot.Z) -- 지은 바닥이 있으면 그 위
	local isBlocked = HouseBuilder.GetHouseAt(root.Position) ~= nil or CoastBuilder.GetWarmthAt(root.Position) ~= nil or WorldBuilder.IsInShelter(root.Position)
	if isBlocked or math.abs(ground.Y - (root.Position.Y - 3)) > 5 or (ground * Vector3.new(1, 0, 1)).Magnitude < 30 then
		return nil
	end
	return ground
end

local function useSkill(player: Player, id: any)
	local config = if type(id) == "string" then GameConfig.Camp[id] else nil
	local root = getBody(player)
	if not config or not root then
		return
	end
	local readyAt = skillReadyAt[player] or {}
	skillReadyAt[player] = readyAt
	local wait = (readyAt[id] or 0) - os.clock()
	if wait > 0 then
		notify(player, string.format("⏳ %d초 뒤에 다시 쓸 수 있어요.", math.ceil(wait)), "#CBD5E1")
		return
	end
	local level = SkillCatalog.GetLevel(player, id)
	local isLucky = TutorialService.IsSure(player, id) or math.random() < SkillCatalog.GetChance(level)

	if id == "Track" then
		local animal = AnimalService.FindTrack(root.Position, config.Range)
		if not animal then
			notify(player, "🐾 근처에 발자국이 없어요. 설원을 더 둘러보세요!", "#CBD5E1")
			return
		end
		if isLucky then
			-- 레벨이 낮을수록 실제 위치에서 멀리 어긋남
			local angle, error = math.random() * math.pi * 2, math.random() * SkillCatalog.GetTrackError(level)
			GameEvent:FireClient(player, "Track", {
				Position = animal.Position + Vector3.new(math.cos(angle) * error, 0, math.sin(angle) * error),
				Name = AnimalService.GetName(animal),
				Seconds = config.Seconds,
			})
		else
			notify(player, "🐾 발자국을 놓쳤어요.", "#FCA5A5")
		end
	else
		local spot = findCampSpot(root, 5)
		if not spot then
			notify(player, "❄️ 여기에는 만들 수 없어요. 비행기와 집에서 떨어진 눈밭에서 써 보세요!", "#FCA5A5")
			return
		end
		if Inventory.Count(player, "Wood") < config.Wood then
			notify(player, string.format("🪵 땔감이 %d개 필요해요!", config.Wood), "#FCA5A5")
			return
		end
		Inventory.Remove(player, "Wood", if isLucky then config.Wood else 1)
		if isLucky then
			CampBuilder.PlaceFire(spot, function()
				notify(player, "💨 피워 둔 불이 바람에 꺼졌어요! 성냥으로 다시 붙일 수 있어요.", "#FCA5A5")
			end, function(lighter)
				return phase ~= "Over" and not lighter:GetAttribute("Downed") and useMatch(lighter)
			end)
			notify(player, string.format("🔥 불을 피웠어요! %d초 동안 탑니다.", config.Seconds), "#FDBA74")
			TutorialService.Fact(player, "Fire")
		else
			notify(player, "💨 불이 붙지 않아서 땔감 하나를 잃었어요.", "#FCA5A5")
		end
	end
	readyAt[id] = os.clock() + config.Cooldown
	SkillService.Use(player, id)
end

-- 클라이언트의 요청 (판단은 모두 서버)
local function announceWeather(weather: any, before: any) -- before: 바로 전 날씨
	notify(nil, weather.Notice or string.format("%s 날씨가 바뀌었어요: %s", weather.Icon, weather.Name), if weather.Notice then "#FCA5A5" else "#CBD5E1")
	-- 센 바람이 지나가면, 주워 간 나무 아래에 나뭇가지가 다시 떨어짐
	if WeatherService.IsStrong(before) and WorldBuilder.RefillBranches(onGather) > 0 then
		notify(nil, "🎋 센 바람에 나무 아래로 나뭇가지가 떨어졌어요.", "#CBD5E1")
	end
end

PlayerAction.OnServerEvent:Connect(function(player: Player, action, ...)
	if action == "NextWeather" then -- 테스트용: Studio 에서만
		if RunService:IsStudio() and phase ~= "Over" then
			local before = WeatherService.Get()
			announceWeather(WeatherService.Next(), before)
		end
		return
	end
	if action == "BaitShop" then -- 화려한 미끼의 구입 창과 구입은 쓰러져 있어도 됨
		BaitService.Open(player)
		return
	elseif action == "BuyBait" then
		BaitService.Buy(player)
		return
	elseif action == "ChooseBait" then
		local _, id = ... -- 가방 메뉴는 (칸 번호, 아이템 Id) 를 보냄
		FishingService.ChooseBait(player, id)
		return
	elseif action == "SkipTutorial" and phase ~= "Over" then
		TutorialService.Skip(player)
		return
	elseif action == "TutorialGuide" then
		TutorialService.SetGuide(player, (...) == true)
		return
	end
	if phase == "Over" or player:GetAttribute("Downed") then
		return
	end
	if action == "StopRest" or action == "Hold" or action == "Build" or action == "UseSkill" or action == "Fish" or action == "Throw" then
		StaminaService.Stop(player) -- 움직이거나 일하려고 하면 일어남
	end
	if action == "Eat" then
		eat(player)
	elseif action == "TakeItem" then
		moveItem(player, true, ...)
	elseif action == "TakeAll" then
		takeAll(player, ...)
	elseif action == "PutItem" then
		moveItem(player, false, ...)
	elseif action == "Equip" then
		equip(player, ...)
	elseif action == "EatSlot" then
		eatSlot(player, ...)
	elseif action == "UseSlot" then
		useItem(player, ...)
	elseif action == "Fire" then
		useFire(player, ...)
	elseif action == "Cook" then
		cookSlot(player, ...)
	elseif action == "Salvage" then
		salvageSlot(player, ...)
	elseif action == "Drop" then
		dropSlot(player, ...)
	elseif action == "Unequip" then
		if not TutorialService.IsWornKept(player, (...)) then
			unequip(player, ...)
		end
	elseif action == "TestEquip" then -- 테스트용: Studio 에서만
		testEquip(player, ...)
	elseif action == "Hold" then
		toggleHold(player, ...)
	elseif action == "PutDown" then
		PropService.Drop(player)
	elseif action == "ReleaseSled" then
		SledService.Release(player)
	elseif action == "Aim" then
		setAiming(player, (...) == true)
	elseif action == "Shoot" then
		shoot(player, ...)
	elseif action == "Throw" then
		throwStone(player, ...)
	elseif action == "OpenBag" then -- 가방 창을 열었음 (임무용)
		TutorialService.Fact(player, "OpenBag")
	elseif action == "CheckGear" then -- 장비 창을 확인하고 닫았음 (임무용)
		TutorialService.Fact(player, "CheckGear")
	elseif action == "Spot" then -- 소총으로 조준해 가리킨 곳 (임무용)
		if getAim(player) > 0 then
			TutorialService.OnSpot(player, ...)
		end
	elseif action == "Fish" then
		FishingService.Click(player, ...)
	elseif action == "UseSkill" then
		useSkill(player, ...)
	elseif action == "Craft" then
		CraftService.Craft(player, ...)
	elseif action == "Build" then
		BuildService.Request(player, ...)
	elseif action == "CancelBuild" then
		BuildService.Cancel(player)
	elseif action == "Demolish" then
		BuildService.Demolish(player, ...)
	elseif action == "Repair" then
		CraftService.Repair(player, ...)
	end
end)

-- =========================================================================
-- 플레이어
-- =========================================================================
-- 처음에 입는 옷의 등급: 판의 중간에 들어온 사람은 버틴 밤 수에 맞춰 더 좋은 옷으로 시작
local function getStartTier(): number
	local tier = GameConfig.Clothing.StartTier
	for _, join in GameConfig.Clothing.JoinTiers do
		if nights >= join[1] then
			tier = math.max(tier, join[2])
		end
	end
	return tier
end

local function resetPlayer(player: Player)
	StaminaService.Reset(player)
	SpringService.Reset(player)
	player:SetAttribute("HP", GameConfig.Health.Max)
	player:SetAttribute("HPDraining", false)
	player:SetAttribute("Warmth", Survival.Max)
	player:SetAttribute("Hunger", Survival.Max)
	player:SetAttribute("Starving", false)
	player:SetAttribute("HungerLoss", 0)
	Inventory.Setup(player, GameConfig.Inventory.Slots) -- 가방 비우기
	for _, slot in EquipmentSlots do
		player:SetAttribute("Equip_" .. slot.Id, "") -- 모두 비운 뒤
	end
	-- 기본 옷: 옷 칸마다 시작 등급의 옷 3종 중 하나를 새것으로 입음 (등·허리는 아직 아이템이 없어 비어 있음)
	local isTutorial = TutorialService.IsNew(player, nights) -- 임무를 하는 사람은 도구와 재료를 임무에서 얻음
	local tutorialStart = GameConfig.Tutorial.Start
	local startTier = getStartTier()
	for _, slot in EquipmentSlots do
		if isTutorial and table.find(tutorialStart.NoClothes, slot.Id) then
			continue -- 내 여행가방에 들어 있음
		end
		local choices = {}
		for id, item in Inventory.Items do
			if item.Tier == startTier and not item.IsGear and item.Slots and table.find(item.Slots, slot.Id) then
				table.insert(choices, id)
			end
		end
		if #choices > 0 then
			local id = choices[math.random(#choices)]
			Inventory.SetEquipped(player, slot.Id, id, Inventory.Items[id].Durability)
		end
	end
	for slotId, id in if isTutorial then {} else GameConfig.Gear.Start do
		Inventory.SetEquipped(player, slotId, id, Inventory.Items[id].Durability) -- 기본 장비를 새것으로 장착
	end
	for id, count in if isTutorial then tutorialStart.Items else GameConfig.Inventory.Start do
		Inventory.Add(player, id, count)
	end
	for _, bundle in if isTutorial then {} else GameConfig.Inventory.StartBundles do
		for slot = 1, Inventory.GetCapacity(player) do
			if Inventory.Read(player, slot) == "" then
				Inventory.Write(player, slot, bundle[1], bundle[2])
				break
			end
		end
	end
	holdSlot(player, if isTutorial then "" else GameConfig.Gear.StartHeld)
	clearInjuries(player)
	setDowned(player, false)
	if isTutorial then
		TutorialService.Begin(player)
	end
end

TutorialService.Setup({
	OnGather = onGather,
	GetRoot = function(player)
		return (getBody(player))
	end,
	OnOpen = onOpenContainer,
	AddContainer = function(container)
		carcasses[container] = true -- 새 판에 다시 채우지 않는 상자로
		container.Destroying:Connect(function()
			carcasses[container] = nil
		end)
	end,
	Drop = function(player, id, count)
		local root = getBody(player)
		if root then
			dropInFront(player, root, Inventory.Items[id], count, Inventory.Items[id].Durability)
			notify(player, "🎒 가방이 가득 차서 보상을 앞에 내려놓았어요!", "#FDE68A")
		end
	end,
})
CraftService.IsSure = TutorialService.IsSure
CraftService.OnCrafted = TutorialService.OnCrafted
CraftService.GetBlock = TutorialService.GetCraftBlock
BuildService.SetBuiltHandler(function(player, id)
	TutorialService.Fact(player, "Built_" .. id)
end)

local wasEmpty = false -- 모두 나간 적이 있는지. 다음에 누가 들어오면 메인 루프가 이어서 할지 새 판을 할지 정함

local function onPlayerAdded(player: Player)
	SkillService.Setup(player) -- 스킬은 새 판이 시작돼도 유지
	resetPlayer(player)
	local isBack = RejoinService.Restore(player)
	if isBack then -- 이번 판에 있다가 나갔던 사람
		notify(player, "👋 다시 돌아왔어요! 나가기 전 상태로 이어서 해요.", "#86EFAC")
	elseif phase ~= "Over" and not wasEmpty and getStartTier() > GameConfig.Clothing.StartTier then
		notify(player, string.format("🧥 %d밤을 버틴 생존자들과 합류했어요! %d등급 옷을 입고 시작해요.", nights, getStartTier()), "#86EFAC")
	end
	-- 전에 임무를 마친 사람이면 임무 없이 원래의 시작 물건으로 다시 시작 (돌아온 사람은 하던 대로)
	TutorialService.LoadRecord(player, if isBack then nil else resetPlayer)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart")
		task.spawn(BodyService.Apply, player, character) -- 굵은 팔다리를 가늘게
		task.wait(0.2) -- 시작 지점에 자리 잡은 뒤
		RejoinService.Place(player, character) -- 돌아온 사람은 나가기 전의 자리로
		if player.Character ~= character then
			return -- 기다리는 사이에 새 캐릭터로 바뀜
		end
		applyDownedLook(player) -- 기절한 채로 리셋해도 깨어나지 않음
		updateHeldItem(player)
	end)
end
Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end
LobbyService.SpawnMembers() -- Studio: 로비에서 기다리던 사람들을 섬으로
require(ServerScriptService:WaitForChild("GameRoom")).Start(LobbyService.LocalRoom) -- 진행 중인 방으로 방 목록에 알림, 방장의 내보내기와 밴

-- 나갈 때 상태를 적어 두고, 아무도 남지 않았는지 확인
Players.PlayerRemoving:Connect(function(player)
	RejoinService.Save(player, phase ~= "Over")
	for _, other in Players:GetPlayers() do
		if other ~= player then
			return
		end
	end
	wasEmpty = true
end)

-- 집의 난로: 남은 시간(초). 땔감을 한 번에 하나씩 넣음
local function resetStoves()
	for index = 1, HouseBuilder.GetCount() do
		stoveSeconds[index], stoveKept[index] = 0, 0
		HouseBuilder.SetStove(index, 0)
	end
end

function onFeedStove(player: Player, index: number)
	if phase == "Over" or player:GetAttribute("Downed") then
		return
	end
	if Inventory.Count(player, "Wood") <= 0 then
		notify(player, "🪵 넣을 땔감이 없어요. 설원에서 모아 오세요!", "#FCA5A5")
		return
	end
	local seconds = stoveSeconds[index] + GameConfig.Houses.StoveSecondsPerWood
	if stoveSeconds[index] <= 0 then
		seconds = math.min(GameConfig.Houses.StoveMaxSeconds, seconds + stoveKept[index]) -- 껐던 난로는 남은 시간부터 이어서
		stoveKept[index] = 0
	end
	if seconds > GameConfig.Houses.StoveMaxSeconds then
		notify(player, "🔥 난로에 땔감이 충분해요!", "#FDBA74")
		return
	end
	Inventory.Remove(player, "Wood", 1)
	stoveSeconds[index] = seconds
	HouseBuilder.SetStove(index, seconds)
end
local function canHandle(player: Player): boolean -- 지금 물건을 떼거나 끌 수 있는지
	return phase ~= "Over" and not player:GetAttribute("Downed") and getBody(player) ~= nil and not BuildService.IsBuilding(player)
end
StaminaService.Setup({
	CanRest = canHandle,
	EmptyHands = function(player)
		SledService.Release(player)
		holdSlot(player, "")
	end,
})
local function standAndHandle(player: Player): boolean -- 쉬던 중에 가구나 썰매를 잡으면 먼저 일어남
	StaminaService.Stop(player)
	return canHandle(player)
end
BaitService.Setup()
FishingService.Setup({
	CanFish = function(player)
		return canHandle(player) and (player:GetAttribute("CraftName") or "") == "" and not player:GetAttribute("Editing")
	end,
	Ready = function(player)
		return (readyHeldItem(player, false)) ~= nil
	end,
	Wear = function(player)
		local slotId = player:GetAttribute("HeldSlot") or ""
		local id, durability = Inventory.GetEquipped(player, slotId)
		wearHeldItem(player, slotId, Inventory.Items[id], durability, GameConfig.Fishing.WearPerHook)
	end,
	Give = function(player, id, count) -- 가방에 못 넣은 물고기는 앞에 내려놓음
		local root = getBody(player)
		local left = Inventory.Add(player, id, count)
		if left > 0 and root then
			dropInFront(player, root, Inventory.Items[id], left)
			notify(player, "🎒 가방이 가득 차서 낚은 것을 바닥에 놓았어요!", "#FCA5A5")
		end
	end,
	GiveChest = function(player, kind)
		task.spawn(giveFishedChest, player, kind)
	end,
	ShowEffect = showEffect,
})
SledService.Setup({ OnOpen = onOpenContainer, CanUse = standAndHandle })
PropService.Setup({
	Containers = containers,
	OnOpen = onOpenContainer,
	CanUse = standAndHandle,
	EmptyHands = function(player)
		holdSlot(player, "")
	end,
	UseHammer = useHammer,
})
HouseBuilder.Build(workspace:WaitForChild("FrostWorld"))
CoastBuilder.Build(workspace:WaitForChild("FrostWorld"))
SpringService.Build(workspace:WaitForChild("FrostWorld"))
require(ServerScriptService:WaitForChild("RiverBuilder")).Build(workspace:WaitForChild("FrostWorld")) -- 다리, 폭포, 수력 발전소
FieldService.Build(workspace:WaitForChild("FrostWorld"), function(player: Player, kind: string, count: number): boolean -- 밭과 풀밭
	if phase == "Over" or player:GetAttribute("Downed") then
		return false
	elseif Inventory.GetRoom(player, kind) < count then -- 일부만 거두고 나머지를 잃지 않게
		notify(player, string.format("🎒 가방에 %d개가 들어갈 자리가 필요해요!", count), "#FCA5A5")
		return false
	end
	Inventory.Add(player, kind, count)
	StaminaService.Spend(player, GameConfig.Stamina.Gather)
	local item = Inventory.Items[kind]
	notify(player, string.format("%s %s %d개를 거뒀어요!", item.Icon, item.Name, count), "#86EFAC")
	return true
end)
PropService.LoadSaved(require(ServerScriptService:WaitForChild("MapLayout")).Props)
PropService.Reset() -- 창문과 가구를 제자리에 놓음
for _, suitcase in WorldBuilder.PlaceSuitcases(onOpenContainer) do
	containers[suitcase] = true
end
resetStoves()
fillContainers()
require(ServerScriptService:WaitForChild("MapEditService")).Setup({ -- 맵 에디터 (Studio 에서만)
	Containers = containers,
	OnOpen = onOpenContainer,
	Fill = fillContainer,
	OnNewHouse = function(index: number)
		stoveSeconds[index], stoveKept[index] = 0, 0
	end,
})

-- 날씨 가운데 가장 센 바람 (m/s). 이 바람을 그대로 맞으면 체감온도가 Clothing.MaxWindChill 만큼 내려감
local STRONGEST_WIND = 0
for _, kind in GameConfig.Weather.Kinds do
	STRONGEST_WIND = math.max(STRONGEST_WIND, kind.Wind[2])
end

-- 한 플레이어의 체온·포만감 계산
local function updatePlayer(player: Player, dt: number, temperature: number)
	local root, humanoid = getBody(player)
	if not (root and humanoid) then
		return
	end

	if player:GetAttribute("Editing") or RejoinService.IsComing(player) then
		return -- 맵 에디터를 쓰거나, 다시 들어와 원래 자리로 옮겨지는 동안에는 상태가 변하지 않음
	end
	RejoinService.Track(player, root)

	-- 곁에 있는, 깨어 있는 동료 수
	local friends = 0
	for _, other in Players:GetPlayers() do
		local otherRoot = other ~= player and not other:GetAttribute("Downed") and getBody(other)
		if otherRoot then
			local distance = (otherRoot.Position - root.Position).Magnitude
			friends += if distance <= Survival.BodyHeatRange then 1 else 0
		end
	end

	local aim = aims[player]
	if aim and (player:GetAttribute("Downed") or aim.Slot ~= player:GetAttribute("HeldSlot")) then
		aims[player] = nil -- 기절했거나 장비를 바꿔 들면 조준이 풀림
	end
	if player:GetAttribute("Downed") then
		-- 기절: 남은 시간을 안내에 보여 주고, 시간이 지나면 더는 살릴 수 없음
		local left = (player:GetAttribute("DownUntil") or 0) - workspace:GetServerTimeNow()
		local prompt = root:FindFirstChild("CprPrompt") :: ProximityPrompt?
		if left > 0 then
			if prompt then
				prompt.ObjectText = string.format("%s (%d초 남음)", player.DisplayName, math.ceil(left))
			end
		elseif player:GetAttribute("DownUntil") > 0 then
			player:SetAttribute("DownUntil", 0)
			if prompt then
				prompt.Enabled = false
			end
			notify(nil, string.format("🕯️ %s님은 너무 늦어서 이번 판에는 깨어날 수 없어요.", player.DisplayName), "#CBD5E1")
		end
		return
	end

	StaminaService.Update(player, root, BuildService.IsBuilding(player) or (player:GetAttribute("CraftName") or "") ~= "", dt)

	local houseIndex, houseWarmth = HouseBuilder.GetHouseAt(root.Position)
	local room = BuildService.GetRoom(root.Position) -- 플레이어가 지은 방
	local homeWarmth = CoastBuilder.GetWarmthAt(root.Position) -- 해변의 주거용 컨테이너
	houseWarmth = math.max(houseWarmth, room.Warmth, homeWarmth or 0)
	local nearCampFire = CampBuilder.IsNearFire(root.Position)
	local heated = nearCampFire or room.IsHeated or (houseIndex ~= nil and stoveSeconds[houseIndex] > 0) -- 집은 난로가 탈 때만 체온이 오름
	-- 온천: 불이 없어도 따뜻하지만 옷이 젖어 방한이 줄고, 오래 있으면 포만감이 빨리 줄어듦
	local nearSpring = SpringService.IsNear(root.Position)
	local dampScale, dizzyScale = SpringService.Update(player, nearSpring, heated, dt)
	heated = heated or nearSpring
	local hunger = math.max(0, (player:GetAttribute("Hunger") or 0) - Survival.HungerLoss * dizzyScale * (if player:GetAttribute("Parasite") then GameConfig.Parasite.HungerScale else 1) * dt)
	local inCave = WorldBuilder.IsInShelter(root.Position)
	local sheltered = inCave or houseIndex ~= nil or room.IsSheltered or homeWarmth ~= nil

	-- 옷: 방한은 버틸 수 있는 온도(coldLimit), 방풍은 바람의 영향을 막는 비율(windBlocked). 막지 못한 바람만큼 체감온도(feels)가 내려감
	local Clothing = GameConfig.Clothing
	burnHeldItem(player, dt)
	local stats = Inventory.GetStats(player) -- 손에 든 횃불의 방한도 포함
	local windBlocked = math.min(1, stats.Windproof / Clothing.WindproofFull)
	local coldLimit = -stats.Warmth * Clothing.DegreesPerWarmth * dampScale -- 젖은 옷은 덜 따뜻함
	local wind = if sheltered then 0 else (workspace:GetAttribute("Wind") or Vector3.zero).Magnitude -- 집과 동굴 안에는 바람이 없음
	local bedWarmth = StaminaService.GetBedWarmth(player) -- 침대에 누워 있으면 등급만큼 덜 추움
	local feels = temperature + houseWarmth + bedWarmth - math.min(1, wind / STRONGEST_WIND) * Clothing.MaxWindChill * (1 - windBlocked)
	local weather = WeatherService.Get()
	if not sheltered then
		wearClothes(player, Clothing.WearPerSecond * (if weather.IsStorm then Clothing.BlizzardWearScale else 1) * dt)
	end

	local change
	if heated then
		change = if nearSpring then GameConfig.Springs.HeatGain elseif nearCampFire then GameConfig.Camp.Fire.HeatGain else GameConfig.Houses.StoveHeatGain
	elseif feels >= coldLimit then -- 옷이 추위를 이김
		change = math.min(Survival.WarmthGainMax, (feels - coldLimit) * Survival.WarmthGainPerDegree)
	else
		change = (feels - coldLimit) * Survival.WarmthLossPerDegree
		change *= if inCave then Survival.ShelterLossScale else 1
		change *= 1 - math.min(Survival.BodyHeatMax, friends * Survival.BodyHeatPerFriend)
		change *= if hunger <= 0 then Survival.StarvingScale else 1
	end
	local warmth = math.clamp((player:GetAttribute("Warmth") or 0) + change * dt, 0, Survival.Max)

	-- HP: 춥거나 배고프면 줄고, 둘 다 괜찮으면 천천히 회복
	local Health = GameConfig.Health
	local hungerLoss = if hunger <= Health.HungryBelow then Health.HungryLoss else 0 -- 배고픔 상태보다 더 굶으면 HP 도 줄어듦
	local loss = (if warmth <= Health.ColdBelow then Health.ColdLoss else 0) + hungerLoss
	-- 부상: 감염을 내버려 두면 심각한 상처가 됨. 출혈과 심각한 상처는 HP를 계속 깎음
	local Injuries = GameConfig.Injuries
	local infectedUntil = player:GetAttribute("InfectedUntil") or 0
	if infectedUntil > 0 and workspace:GetServerTimeNow() >= infectedUntil then
		player:SetAttribute("InfectedUntil", 0)
		player:SetAttribute("SevereWound", true)
		notify(player, "☠️ 상처 감염이 심각한 상처가 됐어요! 소독약이나 소독이끼로 빨리 치료하세요!", "#FCA5A5")
	end
	loss += (if player:GetAttribute("Bleeding") then Injuries.BleedingLoss else 0) + (if player:GetAttribute("SevereWound") then Injuries.SevereLoss else 0)
	local hp = math.clamp((player:GetAttribute("HP") or 0) + (if loss > 0 then -loss elseif TutorialService.HoldsHP(player) then 0 else Health.Recover) * dt, 0, Health.Max)

	player:SetAttribute("HP", hp)
	player:SetAttribute("HPDraining", loss > 0)
	player:SetAttribute("Hunger", hunger)
	player:SetAttribute("Starving", hunger <= Health.StarvingBelow) -- 배고픔 디버프. 기력에도 영향을 줌 (StaminaService)
	player:SetAttribute("HungerLoss", hungerLoss)
	player:SetAttribute("Warmth", warmth)
	player:SetAttribute("WarmthChange", change)
	player:SetAttribute("FeelsLike", feels - coldLimit) -- 옷이 버텨 주는 만큼 덜 춥게 느낌. 0도보다 낮으면 체온이 줄어듦
	player:SetAttribute("ColdLimit", coldLimit)
	player:SetAttribute("Heated", heated)
	player:SetAttribute("Sheltered", sheltered)
	player:SetAttribute("Indoors", room.IsSheltered or homeWarmth ~= nil or (houseIndex ~= nil and HouseBuilder.GetAll()[houseIndex].IsWhole))
	player:SetAttribute("HouseWarmth", houseWarmth)
	player:SetAttribute("BedWarmth", bedWarmth)
	player:SetAttribute("BodyHeat", friends)
	local slowed = if not sheltered then (1 - weather.Speed) * (1 - windBlocked) else 0
	humanoid.WalkSpeed = if BuildService.IsBuilding(player) then 0 else Survival.WalkSpeed * (1 - slowed) * StaminaService.GetSpeedScale(player) * (if aims[player] then GameConfig.Aiming.WalkScale else 1) * (if player:GetAttribute("Fracture") then Injuries.FractureSpeed else 1)

	if hp <= 0 then
		setDowned(player, true)
		notify(nil, string.format("💔 %s님이 기절했어요! 빨리 심폐소생술을 해 주세요.", player.DisplayName), "#7DD3FC")
	end
end

-- =========================================================================
-- 낮과 밤
-- =========================================================================
local function setPhase(newPhase: string, length: number)
	phase = newPhase
	phaseStart, phaseLength = os.clock(), length
	workspace:SetAttribute("Phase", phase)
	workspace:SetAttribute("PhaseEndsAt", workspace:GetServerTimeNow() + length)
end

-- 밤이 되기 전 경고: 남은 시간이 GameConfig.Time.NightWarnings 의 다음 값 이하가 되면 한 번씩 알림
local nightWarnings = 0 -- 이번 낮에 이미 알린 횟수
local function warnBeforeNight(left: number)
	local seconds = GameConfig.Time.NightWarnings[nightWarnings + 1]
	if not seconds or left > seconds or left <= 0 then
		return
	end
	nightWarnings += 1
	local time = if seconds % 60 == 0 then string.format("%d분", seconds // 60) else string.format("%d초", seconds)
	notify(nil, string.format("⚠️ %s 뒤 밤이 와요! 땔감을 챙기고 따뜻한 곳을 찾으세요.", time), "#FDBA74")
end

local function startDay()
	nightWarnings = 0
	setPhase("Day", GameConfig.Time.DaySeconds)
	WorldBuilder.ScatterResources(#Players:GetPlayers(), onGather, pickFood)
	AnimalService.Refill()
	FieldService.NewDay()
end

local function startNight()
	setPhase("Night", GameConfig.Time.NightSeconds)
	notify(nil, "🌙 밤이 왔어요. 새벽으로 갈수록 추워져요. 불이 꺼지지 않게 지키세요!", "#A5B4FC")
end

local function startRun()
	nights = 0
	RejoinService.Clear()
	WeatherService.Reset()
	WorldBuilder.ResetTrees()
	AnimalService.Clear()
	CampBuilder.Clear()
	BuildService.Clear()
	WorldBuilder.ScatterBranches(onGather)
	CoastBuilder.ResetCannery(onGather)
	FieldService.Reset()
	FishingService.Clear()
	fishedChests:ClearAllChildren()
	SledService.Clear()
	resetStoves()
	PropService.Reset()
	fillContainers()
	TutorialService.Reset()
	for _, player in Players:GetPlayers() do
		resetPlayer(player)
		task.spawn(function()
			pcall(player.RequestStreamAroundAsync, player, WorldBuilder.GetStart().Position, 5) -- 멀리 있던 사람도 시작 지점 주변을 먼저 내려받게 (스트리밍)
			player:LoadCharacter() -- 모두 비행기 옆에서 다시 시작
		end)
	end
	startDay()
	notify(nil, "✈️ 비행기가 설원에 추락했습니다. 함께 최대한 오래 버티세요!", "#FDE68A")
end

local function endRun()
	setPhase("Over", GameConfig.Time.RestartDelay)
	local isRecord = nights > bestNights
	bestNights = math.max(bestNights, nights)
	GameEvent:FireAllClients("RunOver", { Nights = nights, Best = bestNights, IsRecord = isRecord })
end

-- 하늘의 밝기와 구름 (안개는 플레이어마다 화면에서 따로 그림: 클라이언트의 StormFX)
local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
clouds.Parent = workspace.Terrain

local function updateSky()
	local progress = math.clamp((os.clock() - phaseStart) / phaseLength, 0, 1)
	if phase == "Day" then
		Lighting.ClockTime = 7 + 10.5 * progress -- 07:00 → 17:30
	elseif phase == "Night" then
		Lighting.ClockTime = (18.5 + 12 * progress) % 24 -- 18:30 → 06:30
	end
	-- 구름은 날씨에 맞춰 서서히 변함
	local weather = WeatherService.Get()
	clouds.Cover += (weather.Cloud - clouds.Cover) * 0.15
end

-- =========================================================================
-- 메인 루프
-- =========================================================================
print(string.format("[MainGameServer] %s 서버 시작", GameConfig.GameName))

while #Players:GetPlayers() == 0 do
	task.wait(0.5)
end
require(ServerScriptService:WaitForChild("FallService")).Start(onFall) -- 추락 피해
AnimalService.Start(onAnimalWarn, onAnimalAttack, function(animal)
	makeCarcass(nil, animal) -- 늑대나 곰이 잡은 먹이도 사람이 가로챌 수 있음
end)
WeatherService.Reset()
WorldBuilder.ScatterBranches(onGather) -- 첫 판 (다음 판부터는 startRun 에서)
CoastBuilder.ResetCannery(onGather)
startDay()
local last = os.clock()

while true do
	task.wait(TICK)
	local now = os.clock()
	local dt = now - last
	last = now
	CampBuilder.Step(dt)
	BuildService.Step(dt)
	local members = Players:GetPlayers()

	if #members == 0 then
		phaseStart += dt -- 아무도 없으면 시간을 멈춤
		WeatherService.Pause(dt)
		continue
	end
	if wasEmpty then -- 모두 나갔던 서버에 누가 들어옴
		wasEmpty = false
		local isReturning = false
		for _, player in members do
			isReturning = isReturning or RejoinService.Has(player)
		end
		if not isReturning then
			startRun() -- 처음 온 사람뿐이면 남의 판을 이어받지 않고 새 판으로
			continue
		end
		workspace:SetAttribute("PhaseEndsAt", workspace:GetServerTimeNow() + phaseLength - (now - phaseStart)) -- 시간이 멈춰 있던 만큼 시계를 다시 맞춤
	end

	if phase == "Over" then
		if now - phaseStart >= phaseLength then
			startRun()
		end
	else
		local before = WeatherService.Get()
		local newWeather = WeatherService.Step(nights)
		if newWeather then
			announceWeather(newWeather, before)
		end
		for index, seconds in stoveSeconds do
			stoveSeconds[index] = math.max(0, seconds - dt)
			HouseBuilder.SetStove(index, stoveSeconds[index])
		end
		local temperature = getTemperature()

		local allDowned = true
		for _, player in members do
			updatePlayer(player, dt, temperature)
			allDowned = allDowned and player:GetAttribute("Downed") == true
		end
		TutorialService.Step(dt)

		if phase == "Day" and not allDowned then
			warnBeforeNight(phaseLength - (now - phaseStart))
		end
		if allDowned then
			endRun()
		elseif now - phaseStart >= phaseLength then
			if phase == "Day" then
				startNight()
			else
				nights += 1
				startDay()
				notify(nil, string.format("🌅 %d번째 밤을 버텼어요! 하지만 더 추워집니다.", nights), "#FDE68A")
			end
		end
	end

	updateSky()
	workspace:SetAttribute("Temperature", getTemperature())
	workspace:SetAttribute("NightsSurvived", nights)
	workspace:SetAttribute("BestNights", bestNights)
end
