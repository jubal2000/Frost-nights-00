-- ServerScriptService -> MainGameServer (Script)
-- 로컬 파일: src/server/MainGameServer.server.luau
--
-- Frost Nights 서버 메인 로직
--   낮: 설원에서 나무토막과 식량을 모음 / 밤: 난로나 직접 피운 불의 열기에 의지해 버팀. 밤이 지날수록 더 추워짐
--   HP가 0이 되면 기절 → 정해진 시간 안에 동료가 심폐소생술을 하면 살아남. 못 받거나 전원이 기절하면 가방을 잃고 마지막으로 잔 곳에서 깨어남 (Knockout.WakeAtBed)
--
-- 상태 공개 (클라이언트는 읽기만 함)
--   플레이어 속성: HP, HPDraining(줄고 있는지), Warmth, Hunger, Starving(배고픔 상태인지), HungerLoss(배고파서 초당 줄어드는 HP, 아니면 0), Downed(기절), DownUntil(심폐소생술을 할 수 있는 마지막 서버 시각, 늦었거나 깨어 있으면 0), Heated, Sheltered, Indoors(직접 지은 막힌 방, 컨테이너, 온전한 집 안),
--                 WarmthChange(체온이 초당 변하는 양), FeelsLike(옷의 방한과 방풍까지 적용한 체감온도. 0보다 낮으면 체온이 줄어듦), ColdLimit(옷으로 버틸 수 있는 온도),
--                 HouseWarmth(집 안이라서 오른 온도, 밖이면 0), BedWarmth(누운 침대 덕분에 오른 온도, 아니면 0), BodyHeat(곁의 동료 수),
--                 Stamina(기력), StaminaSlow(지쳐서 느려진 정도 %), Resting(쉬는 중이면 "Bed", "Chair", "Fire", 아니면 ""),
--                 SleepSpot(마지막으로 누운 침대 옆의 자리 CFrame, 누운 적이 없으면 nil),
--                 Damp(온천에서 옷이 젖은 정도 0~100), SpringDizzy(온천에 오래 있어서 어지러운지),
--                 Editing(맵 에디터를 쓰는 중. 그동안 춥거나 배고프지 않고 동물이 덤비지 않음),
--                 Fracture(골절), Bleeding(출혈), InfectedUntil(상처 감염이 심각한 상처가 되는 서버 시각, 아니면 0), SevereWound(심각한 상처), Parasite(날것을 먹고 걸린 감염), FoodPoisonUntil(식중독이 낫는 서버 시각, 아니면 0. SpoilService),
--                 Vitamin(비타민, 화면에는 안 보임)·ScurvyRisk(괴혈병 위험)·Scurvy(괴혈병). ScurvyService 가 정함,
--                 RawMeatWarned(이번 판에서 날고기의 감염 경고를 봤는지),
--                 Capacity·Slot1~SlotN(가방 칸. Inventory 모듈로 읽고 씀),
--                 Using칸번호(그 가방 칸의 아이템을 쓰거나 굽는 중이면 true. 끝날 때까지 다시 쓰거나 옮길 수 없음),
--                 HeldSlot(손에 든 장비 칸 "Gear1"~"Gear4", 없으면 ""), Aiming(총이나 활을 겨누는 중인지. 겨눌 때만 장비를 높이 듦, SwingMotion),
--                 Carrying(두 손으로 든 창문이나 가구의 Id, 없으면 ""),
--                 Fishing(낚시 상태 "Wait" 기다림, "Bite" 입질, 아니면 "")·FishSpot(찌의 위치), FancyBait(산 화려한 미끼의 개수)·BaitChoice(고른 미끼의 아이템 Id, 고르지 않았으면 ""),
--                 Pulling(썰매를 끄는 중인지), InCave(동굴 안인지. 건축할 수 없음), CaveDark(동굴 안쪽의 어두운 정도 0~1. 그리는 것은 StormFX),
--                 Equip_칸이름(장착한 것, 비었으면 "". 칸 목록은 EquipmentSlots)
--                 Tutorial 로 시작하는 것(임무의 진행. 목록은 TutorialService 맨 위 주석),
--                 Skill_스킬Id(레벨), SkillUses_스킬Id(다음 레벨까지 쌓은 횟수. 목록은 SkillCatalog)
--                 Best_1 ~ Best_4(인원별 내 최고 기록. RecordService),
--                 StyleOwned·Style_칸이름·StyleOn·StyleFace·StyleMouth·StyleHair(산 꾸미기 옷, 입은 것, 켰는지, 고른 눈·입·무료 헤어. StyleCatalog),
--                 Recipe_제작법Id(배운 고급요리), Buff_종류·BuffUntil_종류(요리의 효과. FoodEffects),
--   Workspace 속성: Weather·WeatherName·WeatherIcon·Wind·SnowAmount(WeatherService 가 공개),
--                   Phase("Day"/"Night"/"Over"), PhaseEndsAt, NightsSurvived, Temperature, Blizzard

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
require(ServerScriptService:WaitForChild("TesterService")).Start() -- Studio 의 여러 명 테스트에서 로컬 LLM 테스터를 쓸 때만
local RecordService = require(ServerScriptService:WaitForChild("RecordService"))
RecordService.Setup() -- 저장된 내 기록 읽기 (로비에서도 보여 주므로 기다리기 전에)
local StyleService = require(ServerScriptService:WaitForChild("StyleService"))
StyleService.Setup() -- 산 꾸미기 옷과 입은 것 읽기
LobbyService.WaitForStart() -- 로비 서버이면 여기서 기다림. 아래의 섬은 방이 시작된 서버에서만 만듦
require(ServerScriptService:WaitForChild("SettingsService")).Setup() -- 저장된 설정(저사양 모드)을 섬을 만들기 전에 먼저 읽음
local WorldBuilder = require(ServerScriptService:WaitForChild("WorldBuilder"))
local StaminaService = require(ServerScriptService:WaitForChild("StaminaService"))
local HouseBuilder = require(ServerScriptService:WaitForChild("HouseBuilder"))
local GearBuilder = require(ServerScriptService:WaitForChild("GearBuilder"))
local AnimalService = require(ServerScriptService:WaitForChild("AnimalService"))
local BuildService = require(ServerScriptService:WaitForChild("BuildService"))
local CampBuilder = require(ServerScriptService:WaitForChild("CampBuilder"))
local ContainerBuilder = require(ServerScriptService:WaitForChild("ContainerBuilder"))
local CoastBuilder = require(ServerScriptService:WaitForChild("CoastBuilder"))
local ScurvyService = require(ServerScriptService:WaitForChild("ScurvyService"))
local SpoilService = require(ServerScriptService:WaitForChild("SpoilService"))
SpoilService.Setup() -- 아이템을 만들기 전에 음식이 상하는 시계부터
local SpringService = require(ServerScriptService:WaitForChild("SpringService"))
local CraftService = require(ServerScriptService:WaitForChild("CraftService"))
local BaitService = require(ServerScriptService:WaitForChild("BaitService"))
local ChestLoot = require(ServerScriptService:WaitForChild("ChestLoot"))
local FishingService = require(ServerScriptService:WaitForChild("FishingService"))
local FieldService = require(ServerScriptService:WaitForChild("FieldService"))
local FacilityService = require(ServerScriptService:WaitForChild("FacilityService"))
local GraniteService = require(ServerScriptService:WaitForChild("GraniteService"))
local LandscapeBuilder = require(ServerScriptService:WaitForChild("LandscapeBuilder"))
local DryingService = require(ServerScriptService:WaitForChild("DryingService"))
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
local FoodEffects = require(ReplicatedStorage:WaitForChild("FoodEffects"))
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
		player:SetAttribute("Aiming", true)
		humanoid.WalkSpeed *= GameConfig.Aiming.WalkScale -- 바로 느려지게. 다음 생존 계산 때 다시 맞춰짐
	else
		aims[player] = nil
		player:SetAttribute("Aiming", false)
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
	SpoilService.Cure(player)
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

-- 살려 주는 사람 없이 시간이 다 됐을 때: 마지막으로 누운 침대 옆에서 깨어나고, 장착한 것 말고 가방에 든 것을 모두 잃음
local waking: { [Player]: boolean } = {} -- 깨어날 곳의 땅을 내려받는 중인 사람
local function wakeAtBed(player: Player)
	if waking[player] then
		return
	end
	waking[player] = true
	local slept = player:GetAttribute("SleepSpot") :: CFrame?
	local spot = slept or WorldBuilder.GetStart() + Vector3.new(0, 3, 0)
	pcall(player.RequestStreamAroundAsync, player, spot.Position, 5) -- 땅이 없어서 떨어지지 않게 (스트리밍)
	waking[player] = nil
	local character = player.Character
	if not player.Parent or not character or not getBody(player) or not player:GetAttribute("Downed") or phase == "Over" then
		return -- 기다리는 사이에 나갔거나 새 판이 시작됨. 캐릭터만 없으면 다음 계산 때 다시 함
	end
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
	local hit = workspace:Raycast(spot.Position, Vector3.new(0, -100, 0), params) -- 그사이 집이 철거됐으면 그 아래의 땅
	local floor = if hit then hit.Position.Y else spot.Position.Y - 3

	local keepsBag = (player:GetAttribute("TutorialMission") or 0) > 0 -- 임무 중에는 임무의 도구를 잃으면 이어서 할 수 없음
	if not keepsBag then
		for slot = 1, Inventory.GetCapacity(player) do
			Inventory.Write(player, slot, "", 0)
		end
	end
	local Wake = GameConfig.Knockout.Wake
	player:SetAttribute("HP", Wake.Health)
	player:SetAttribute("Warmth", math.max(player:GetAttribute("Warmth") or 0, Wake.MinWarmth))
	player:SetAttribute("Hunger", math.max(player:GetAttribute("Hunger") or 0, Wake.MinHunger))
	StaminaService.Restore(player, math.max(0, Wake.MinStamina - (player:GetAttribute("Stamina") or 0)))
	clearInjuries(player)
	setDowned(player, false)
	character:PivotTo(CFrame.new(spot.Position.X, floor + 4, spot.Position.Z) * spot.Rotation) -- 바닥에 끼지 않게 조금 위에
	notify(player, (if slept then "🛏️ 마지막으로 잔 곳에서 깨어났어요." else "✈️ 침대에 누운 적이 없어서 시작한 곳에서 깨어났어요.")
		.. (if keepsBag then "" else " 가방에 있던 것은 모두 잃었어요."), "#FDE68A")
end

-- =========================================================================
-- 자원
-- =========================================================================
-- 주운 것이 가방에 들어갔음을 알림. 클라이언트의 PickupFly 가 가방으로 날아가는 그림을 보여 줌 (source: 바닥에 있던 것의 종류가 아이템과 다를 때)
local function showPicked(player: Player, id: string, count: number, source: string?)
	GameEvent:FireClient(player, "Picked", { Id = id, Count = count, Source = source })
end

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
		showPicked(player, "Berry", count, "BerryBush")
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
		showPicked(player, "Mushroom", 1)
		notify(player, "🍄 항생버섯을 찾았어요!", "#86EFAC")
	else
		notify(player, "🍄 약으로 쓸 수 없는 버섯이라 버렸어요.", "#CBD5E1")
	end
	SkillService.Use(player, "Nature")
	StaminaService.Spend(player, GameConfig.Stamina.Gather)
	return true
end

-- 이번 판에서 날고기를 처음 얻었을 때 한 번 경고 (꺼내거나 줍거나, 어떤 동물의 것이든)
local function warnRawMeat(player: Player, id: string)
	if id == "Meat" and not player:GetAttribute("RawMeatWarned") then
		player:SetAttribute("RawMeatWarned", true)
		notify(player, "⚠️ 날고기를 그냥 먹으면 감염될 위험이 있어요. 불에 구워 드세요!", "#FCA5A5")
	end
end

-- 조개 확인하기: 조갯살이 나옴. 가방에 자리가 없으면 조개를 그대로 둠 (false)
local function openClam(player: Player): boolean
	local room = Inventory.GetRoom(player, "ClamMeat")
	if room <= 0 then
		notify(player, "🎒 가방이 가득 찼어요!", "#FCA5A5")
		return false
	end
	local count = math.min(math.random(GameConfig.Seaside.ClamMeat[1], GameConfig.Seaside.ClamMeat[2]), room)
	Inventory.Add(player, "ClamMeat", count)
	showPicked(player, "ClamMeat", count)
	notify(player, string.format("🐚 조개에서 조갯살 %d개가 나왔어요!", count), "#86EFAC")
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
	elseif kind == "Clam" then
		return openClam(player)
	end
	if Inventory.Add(player, kind, 1) > 0 then
		notify(player, "🎒 가방이 가득 찼어요!", "#FCA5A5")
		return false
	end
	showPicked(player, kind, 1)
	warnRawMeat(player, kind)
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

-- 먹기(F): 적게 채우는 음식부터. 구우면 더 채워지는 작물은 그다음, 날고기와 날생선, 식중독 위험이 있는 상한 음식은 다른 음식이 없을 때만. 못쓰게 된 것은 먹지 않음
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
	local energyText = "" -- 포만감 말고 더 얻은 것
	if food.FoodEnergy and StaminaService.Restore(player, food.FoodEnergy) then -- 기력이 가득 차 있으면 포만감만
		energyText = string.format(", 기력 +%d", food.FoodEnergy)
	end
	FoodEffects.Apply(player, food)
	for _, line in FoodEffects.Describe(food) do
		energyText ..= " · " .. line
	end
	notify(player, string.format("%s %s을(를) 먹었어요! 포만감 +%d%s", food.Icon, food.Name, gain, energyText), "#FDE68A")
	if food.IsRaw and not player:GetAttribute("Parasite") and math.random() < GameConfig.Parasite.Chance then
		player:SetAttribute("Parasite", true)
		notify(player, string.format("🐛 %s을(를) 날로 먹고 감염됐어요! 포만감이 빨리 줄어요. 항생제나 항생버섯이 필요해요.", food.Name), "#FCA5A5")
	end
	ScurvyService.Eat(player, food)
	TutorialService.OnEat(player, food.Id, before)
end

-- 가방의 slot 칸에 든 음식을 한 번 먹음. 나눠 먹는 음식(Uses)은 남은 횟수만 줄고, 다 먹으면 사라짐
local function eatOnce(player: Player, slot: number, food: any)
	local _, count, left, expire = Inventory.Read(player, slot)
	if food.Uses and (left or 1) > 1 then
		Inventory.Write(player, slot, food.Id, count, (left or 1) - 1)
	else
		Inventory.Write(player, slot, food.Id, count - 1)
	end
	applyFood(player, food)
	SpoilService.OnEat(player, food, expire)
end

local function eat(player: Player)
	local hunger = player:GetAttribute("Hunger") or 0
	if hunger >= Survival.Max then
		return
	end
	for _, onlySafe in { true, false } do
		for _, food in foods do
			local slot, isRisky = Inventory.FindFood(player, food.Id)
			if slot and not (onlySafe and (isRisky or food.IsRaw)) then
				eatOnce(player, slot, food)
				return
			end
		end
	end
end

-- 수납 가구: 여러 명이 함께 쓰는 보관함. 내용물은 가구의 속성에 저장
local containers: { [Model]: boolean } = {}
local carcasses: { [Model]: boolean } = {} -- 잡은 동물과 낚시로 건진 상자 (상자처럼 열 수 있고, 새 판에 다시 채우지 않음)

-- 등급 → 그 등급의 옷 Id 목록
local clothesByTier: { { string } } = {}
for id, item in Inventory.Items do
	if item.Tier and not item.IsGear and not item.Quality and not item.LegendHide then -- 수제 옷(Quality)과 특수 가죽 옷(LegendHide)은 만들어서만 얻음
		clothesByTier[item.Tier] = clothesByTier[item.Tier] or {}
		table.insert(clothesByTier[item.Tier], id)
	end
end

-- 비중 표에서 하나를 무작위로 고름. 비중이 클수록 잘 나옴. skip: 이번에는 나오지 않을 것
local function pickWeighted(weights: { [any]: number }, skip: { [any]: boolean }?): any
	local total = 0
	for key, weight in weights do
		total += if skip and skip[key] then 0 else weight
	end
	local roll = math.random() * total
	local picked
	for key, weight in weights do
		if skip and skip[key] then
			continue
		end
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

-- hasOne: 도구나 옷이 이미 들어 있어서 더 나오면 안 되는지 (Loot.OnlyOne)
local function pickLoot(hasOne: boolean): string
	local kind = pickWeighted(GameConfig.Containers.Loot.Weights, if hasOne then GameConfig.Containers.Loot.OnlyOne else nil)
	if kind == "Clothes" then
		return pickClothing()
	elseif kind == "Food" then
		return pickFood()
	elseif kind == "Gear" then
		return pickGear()
	elseif kind == "Medicine" then
		return pickWeighted(GameConfig.Containers.Loot.MedicineWeights)
	elseif kind == "CookTool" then
		return pickWeighted(GameConfig.Containers.Loot.CookToolWeights)
	elseif kind == "Waist" then
		return pickWeighted(GameConfig.Containers.Loot.WaistWeights)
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

-- 보관함에 든 물건의 수. 총알 같은 묶음은 하나로 셈
local function countLoot(container: Model): number
	local total = 0
	for slot = 1, Inventory.GetCapacity(container) do
		local id, count = Inventory.Read(container, slot)
		if id ~= "" then
			total += if GameConfig.Containers.Loot.Bundles[id] then 1 else count
		end
	end
	return total
end

-- 도구나 옷인지: 하나만 나오는 종류 (Loot.OnlyOne)
local function isToolOrClothes(id: string): boolean
	local loot, item = GameConfig.Containers.Loot, Inventory.Items[id]
	return item.IsGear or item.Tier ~= nil or item.IsWaist == true or loot.CookToolWeights[id] ~= nil or loot.OnlyOne[id] == true
end

-- 보관함 하나를 비우고 무작위 아이템으로 채움. 한 보관함에 같은 아이템은 한 번만 뽑힘
--   모두 합쳐 Loot.MaxItems 개까지이고, 도구와 옷은 그 가운데 하나만
local function fillContainer(container: Model)
	local loot = GameConfig.Containers.Loot
	local config = GameConfig.Containers.Kinds[container.Name]
	container:SetAttribute("Checked", false)
	Inventory.Setup(container, config.Capacity)
	if config.Only then -- 장작더미처럼 든 것이 정해진 보관함
		Inventory.Add(container, config.Only.Id, math.random(config.Only.Amount[1], config.Only.Amount[2]))
		return
	elseif config.OnlyRecipes then
		return -- 우체통: 조리법만 hideRecipes 가 나눠 넣음
	end

	-- 무엇을 넣을지 먼저 정함
	local used: { [string]: boolean } = {}
	local left = loot.MaxItems -- 더 넣을 수 있는 물건 수
	local single: string? = nil -- 도구나 옷 하나
	if config.Clothes and math.random(config.Clothes[1], config.Clothes[2]) > 0 then
		single = pickNew(used, pickClothing)
		left -= 1
	end
	-- 공장 가구의 통조림이나 고철은 늘 들어 있으므로 먼저 자리를 잡음
	local bonus = container:GetAttribute("Bonus")
	if bonus then
		local range = GameConfig.Coast.BonusAmount
		local amount = math.min(left, math.random(range[1], range[2]))
		used[bonus] = true
		spreadItem(container, bonus, amount)
		left -= amount
	end
	local kinds = if container:GetAttribute("InRuin") then loot.RuinKinds else loot.Kinds
	for _ = 1, math.random(kinds[1], kinds[2]) do
		local id = if left > 0 then pickNew(used, function()
			return pickLoot(single ~= nil)
		end) else nil
		if not id then
			break
		elseif isToolOrClothes(id) then
			single = id
			left -= 1
		else
			local range = loot.AmountByItem[id] or loot.Amount
			local amount = math.random(range[1], range[2])
			if loot.Bundles[id] then
				left -= 1
			else
				amount = math.min(left, amount)
				left -= amount
			end
			spreadItem(container, id, amount)
		end
	end
	if single then
		Inventory.Add(container, single, 1) -- 남은 칸 가운데 맨 앞에
	end
end

-- 꼭 나와야 하는 물건(Loot.AtLeast)이 맵 전체에 모자라면 자리가 있는 보관함에 더 넣음. 한 보관함의 규칙(최대 개수, 도구와 옷은 하나)은 그대로 지킴
local function fillShortage()
	local loot = GameConfig.Containers.Loot
	local places: { Model } = {}
	local counts: { [string]: number } = {} -- 종류 → 지금 있는 수 (화살은 묶음 수)
	local function hasItem(container: Model, isMatch: (string) -> boolean): boolean
		for slot = 1, Inventory.GetCapacity(container) do
			local id = Inventory.Read(container, slot)
			if id ~= "" and isMatch(id) then
				return true
			end
		end
		return false
	end
	for container in containers do
		local config = GameConfig.Containers.Kinds[container.Name]
		if not container.Parent or config.Only or config.OnlyRecipes then
			continue
		end
		table.insert(places, math.random(#places + 1), container) -- 무작위 순서로
		for kind in loot.AtLeast do
			if hasItem(container, function(id)
				return Inventory.GetKind(id) == kind
			end) then
				counts[kind] = (counts[kind] or 0) + 1
			end
		end
	end
	for kind, least in loot.AtLeast do
		local isGear = Inventory.Items[kind].IsGear == true
		for _, container in places do
			if (counts[kind] or 0) >= least then
				break
			end
			local isTaken = countLoot(container) >= loot.MaxItems or hasItem(container, if isGear then isToolOrClothes else function(id)
				return id == kind
			end)
			if isTaken then
				continue
			end
			if isGear then
				Inventory.Add(container, Inventory.GetGearId(kind, pickWeighted(GameConfig.Gear.TierWeights)), 1)
			else
				local range = loot.AmountByItem[kind] or loot.Amount
				spreadItem(container, kind, math.random(range[1], range[2]))
			end
			counts[kind] = (counts[kind] or 0) + 1
		end
	end
end

-- 섬에서 찾는 고급요리의 조리법을 종류마다 하나씩, 서로 다른 보관함에 넣음. 우체통들에도 따로 하나씩 더 넣음
local function hideRecipes()
	local places: { Model }, mailboxes: { Model } = {}, {}
	for container in containers do
		local config = GameConfig.Containers.Kinds[container.Name]
		if not container.Parent or config.Only then
			continue
		elseif config.OnlyRecipes then
			table.insert(mailboxes, math.random(#mailboxes + 1), container) -- 무작위 순서로
		elseif countLoot(container) < GameConfig.Containers.Loot.MaxItems then -- 이미 가득 채운 곳은 뺌
			table.insert(places, container)
		end
	end
	local nextBox = 0 -- 우체통을 차례로 돌아가며 하나씩. 조리법보다 우체통이 적으면 한 곳에 여러 장
	for id, item in Inventory.Items do
		if not item.Teaches or item.Source ~= "World" then
			continue
		end
		while #places > 0 do
			local index = math.random(#places)
			local container = places[index]
			places[index] = places[#places]
			table.remove(places)
			if Inventory.Add(container, id, 1) == 0 then -- 가득 찬 보관함이면 다른 곳에
				break
			end
		end
		if #mailboxes > 0 then
			Inventory.Add(mailboxes[nextBox % #mailboxes + 1], id, 1)
			nextBox += 1
		end
	end
end

-- 모든 보관함(가구, 여행가방)을 새로 채움
local function fillContainers()
	for container in containers do
		fillContainer(container)
	end
	fillShortage()
	hideRecipes()
	require(ServerScriptService:WaitForChild("LooseItems")).Fill() -- 테이블 위와 바닥에 놓인 물건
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

-- 전설의 상자에서 한 사람에게 보이는 몫 → 주인의 UserId (만드는 것은 아래의 dropLegendChest)
local legendLoot: { [Instance]: number } = {}

-- 진짜 수납 가구이고 가까이 있는지 (클라이언트가 보낸 값이라 모두 확인)
local function canUseContainer(player: Player, container: any): boolean
	if typeof(container) ~= "Instance" or not (containers[container] or (carcasses[container] and container:GetAttribute("Checked")) or legendLoot[container] == player.UserId or BuildService.IsChest(container) or SledService.IsSled(container)) or TutorialService.GetLock(player, container) then
		return false
	end
	local root = getBody(player)
	return root ~= nil and (root.Position - container:GetPivot().Position).Magnitude <= GameConfig.Containers.UseDistance
end

-- slot 번째 칸을 from 에서 to 로 옮김. 돌려주는 값: 자리가 모자라 남은 개수
local function transferSlot(from: Instance, to: Instance, slot: number): number
	local item, count, durability, expire = Inventory.Read(from, slot)
	if count <= 0 then
		return 0 -- 빈칸 (동료가 먼저 꺼냈을 수도 있음)
	end
	if DryingService.IsRack(from) then
		expire = DryingService.GetExpire(from, slot) -- 덜 마른 것을 꺼내면 다시 상하기 시작함
	end
	local left = Inventory.Add(to, item, count, durability, expire)
	Inventory.Write(from, slot, item, left, durability) -- 남은 만큼은 그대로 둠
	if left < count and to:IsA("Player") then
		TutorialService.OnTake(to, from, item)
		warnRawMeat(to, item)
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
			notify(player, "📦 공용상자에는 건축 재료(나무토막, 돌, 화강암)와 떼어 온 창문·가구만 넣을 수 있어요!", "#FCA5A5")
			return
		end
	end
	local id, count, _, expire = Inventory.Read(from, slot)
	if not taking and Inventory.IsSpoiled(id, expire) then
		notify(player, "🤢 못쓰게 된 음식은 버리기만 할 수 있어요!", "#FCA5A5")
		return
	end
	if not taking and (TutorialService.IsKept(player, id) or player:GetAttribute("Using" .. slot)) then
		return
	end
	if taking and count > 0 and Inventory.Items[id].IsProp then -- 창문과 가구는 가방에 못 넣고 손에 듦
		if PropService.Carry(player, id) then
			Inventory.Write(from, slot, id, count - 1)
		end
		return
	end
	if not taking and DryingService.IsRack(container) then
		local problem = DryingService.Put(player, container, slot)
		if problem then
			notify(player, problem, "#FCA5A5")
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
	local left, wet, spoiled = 0, 0, 0
	for slot = 1, Inventory.GetCapacity(container) do
		local id, count, _, expire = Inventory.Read(container, slot)
		local item = Inventory.Items[id]
		if DryingService.IsWet(container, id) then
			wet += 1 -- 마르는 중인 것은 남겨 둠. 하나씩 누르면 꺼낼 수 있음
		elseif Inventory.IsSpoiled(id, expire) then
			spoiled += count -- 못쓰게 된 음식도 남겨 둠
		elseif not item or not item.IsProp then -- 창문과 가구는 하나씩 눌러서 손에 듦
			left += transferSlot(container, player, slot)
		end
	end
	if left > 0 then
		notify(player, string.format("🎒 가방이 가득 차서 %d개는 남겨 두었어요!", left), "#FCA5A5")
	elseif wet > 0 then
		notify(player, string.format("🪢 아직 마르는 중인 것 %d개는 남겨 두었어요.", wet), "#CBD5E1")
	elseif spoiled > 0 then
		notify(player, string.format("🤢 못쓰게 된 음식 %d개는 남겨 두었어요.", spoiled), "#CBD5E1")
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
			newTool:SetAttribute("MissReduction", GameConfig.Aiming.MissReduction)
			newTool:SetAttribute("Ranged", true) -- 클라이언트(Hunting)가 겨눈 곳을 "Shoot" 으로 보냄
			notify(player, item.Icon .. " 왼쪽 버튼을 누르고 있으면 조준하고, 오른쪽 클릭으로 쏴요. 오래 겨눌수록 잘 맞아요!", "#FDE68A")
		elseif item.IsRod then -- 클라이언트(FishingView)가 클릭한 곳을 "Fish" 로 보냄
			notify(player, "🎣 바닷물이나 얼음 구멍을 클릭하면 줄을 던져요. 구멍은 도끼나 망치로 뚫어요. 입질이 오면 바로 다시 클릭!", "#FDE68A")
		else
			newTool:SetAttribute("Cooldown", item.Cooldown or GameConfig.Chopping.Cooldown) -- 클라이언트(SwingMotion)의 동작용
			newTool.Activated:Connect(function() -- 들고 클릭(터치)하면 불림
				swingTool(player, newTool)
			end)
			if item.ChopsTrees then
				notify(player, "🪓 나무 앞에서 클릭하면 벨 수 있어요! 얼음 위에서는 낚시 구멍을 뚫어요.", "#FDE68A")
			elseif item.MinesRock then
				notify(player, "⛏️ 바위 땅이나 동굴에 있는 화강암 덩어리 앞에서 클릭하면 화강암을 캘 수 있어요!", "#FDE68A")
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

-- 잡은 동물을 상자처럼 열 수 있게 함. 처음 확인할 때는 SearchSeconds 동안 게이지가 차야 열리고, 확인한 뒤에는 누구나 바로 엶
--   고기는 잡은 사람의 동물지식 스킬만큼 늘어남 (늑대나 곰이 잡았으면 player 는 nil)
local function makeCarcass(player: Player?, animal: any)
	local model = animal.Model
	Inventory.Setup(model, GameConfig.Animals.CarcassSlots)
	for kind, range in GameConfig.Animals.Kinds[animal.Kind].Loot do
		local count = math.random(range[1], range[2])
		if kind == "Meat" and player then
			count += SkillCatalog.GetExtraMeat(SkillCatalog.GetLevel(player, "Animal"))
		end
		count = if player then TutorialService.GetLootCount(player, animal.Kind, kind) or count else count
		Inventory.Add(model, kind, count)
	end
	carcasses[model] = true
	model.Destroying:Connect(function()
		carcasses[model] = nil
	end)
	local function search(opener: Player)
		if model:GetAttribute("Checked") or phase == "Over" or opener:GetAttribute("Downed") or TutorialService.GetLock(opener, model) then
			onOpenContainer(opener, model) -- 열 수 없는 까닭은 여기서 알려 줌
			return
		elseif (opener:GetAttribute("CraftName") or "") ~= "" then
			notify(opener, "⏳ 지금 하는 일을 마친 뒤에 확인할 수 있어요.", "#CBD5E1")
			return
		end
		local place = model:GetPivot().Position
		local function getProblem(): string?
			local root = getBody(opener)
			return if not model.Parent then "🐾 잡은 동물이 사라졌어요."
				elseif not root or (root.Position - place).Magnitude > GameConfig.Containers.UseDistance then "🔍 잡은 동물에게서 멀어져서 멈췄어요."
				else nil
		end
		GameEvent:FireClient(opener, "Face", { Position = place })
		local isDone = CraftService.Wait(opener, "🔍 " .. AnimalService.GetName(animal) .. " 확인", GameConfig.Animals.SearchSeconds, false, "Search", place, function()
			return not model:GetAttribute("Checked") and getProblem() == nil -- 함께 살피던 동료가 먼저 마치면 나도 바로 엶
		end)
		if not opener.Parent or opener:GetAttribute("Downed") or phase == "Over" then
			return
		end
		local problem = getProblem()
		if problem then
			GameEvent:FireClient(opener, "CraftEnd", { IsSuccess = false, Text = "중단" })
			notify(opener, problem, "#FCA5A5")
		elseif isDone or model:GetAttribute("Checked") then
			GameEvent:FireClient(opener, "CraftEnd", { IsSuccess = true, Text = "확인 완료!" })
			onOpenContainer(opener, model)
		end
	end
	ContainerBuilder.AddPrompt(model, animal.Root, AnimalService.GetName(animal), search, "확인")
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

-- 전설의 동물이 떨어뜨리는 상자: 섬에는 하나만 보이지만 내용물은 사람마다 따로 있어서 각자 한 번씩 꺼냄
--   사람마다의 몫은 처음 열 때 뽑아 ReplicatedStorage 의 LegendLoot 에 보이지 않는 모델로 둠 (칸은 Inventory). 나갔다 와도 UserId 로 이어짐
local legendChests = Instance.new("Folder")
legendChests.Name = "LegendChests"
legendChests.Parent = workspace
local legendLootFolder = Instance.new("Folder")
legendLootFolder.Name = "LegendLoot"
legendLootFolder.Parent = ReplicatedStorage

local function makeLegendLoot(player: Player, chest: Model, kind: string): Model
	local config, chestConfig = GameConfig.Animals.Kinds[kind], GameConfig.Containers.Kinds.LegendChest
	local loot = Instance.new("Model")
	loot.Name = "LegendLoot"
	loot:SetAttribute("DisplayName", chestConfig.Name)
	loot:SetAttribute("VanishAt", chest:GetAttribute("VanishAt"))
	local spot = Instance.new("Part") -- 상자까지의 거리를 재는 점
	spot.Anchored = true
	spot.CFrame = chest:GetPivot()
	spot.Parent = loot
	loot.PrimaryPart = spot
	local link = Instance.new("ObjectValue") -- 내 화면에서 뚜껑을 열 상자 (InventoryUI)
	link.Name = "Box"
	link.Value = chest
	link.Parent = loot
	Inventory.Setup(loot, chestConfig.Capacity)
	for _, id in ChestLoot.RollLegend() do
		Inventory.Add(loot, id, 1)
	end
	Inventory.Add(loot, config.Hide, 1)
	local meat = config.Loot.Meat
	Inventory.Add(loot, "Meat", math.random(meat[1], meat[2]) + SkillCatalog.GetExtraMeat(SkillCatalog.GetLevel(player, "Animal")))
	legendLoot[loot] = player.UserId
	loot.Parent = legendLootFolder
	return loot
end

local function dropLegendChest(player: Player, animal: any)
	local ground = AnimalService.GetDropSpot(animal, player.Character and player.Character:GetPivot().Position or animal.Position)
	local toward = (animal.Position - ground) * Vector3.new(1, 0, 1)
	local frame = if toward.Magnitude > 0.1 then CFrame.lookAt(ground, ground - toward) else CFrame.new(ground) -- 앞면이 잡은 사람 쪽
	local shares: { [number]: { Loot: Model, EmptyAt: number? } } = {}
	local chest = ContainerBuilder.Create("LegendChest", frame, legendChests, function(opener, model)
		if phase == "Over" or opener:GetAttribute("Downed") then
			return
		end
		local share = shares[opener.UserId]
		if not share then
			share = { Loot = makeLegendLoot(opener, model, animal.Kind) }
			shares[opener.UserId] = share
			share.Loot.AttributeChanged:Connect(function()
				share.EmptyAt = if Inventory.CountAll(share.Loot) == 0 then share.EmptyAt or os.clock() else nil
			end)
		end
		if not share.EmptyAt then
			GameEvent:FireClient(opener, "OpenContainer", { Container = share.Loot })
		elseif os.clock() - share.EmptyAt > 1.5 then -- E 로 모두 꺼낸 바로 그 누름은 지나침
			notify(opener, "📭 내 몫은 이미 모두 꺼냈어요!", "#CBD5E1")
		end
	end)
	local vanishSeconds = GameConfig.Legends.VanishSeconds
	chest:SetAttribute("VanishAt", workspace:GetServerTimeNow() + vanishSeconds)
	chest.Destroying:Connect(function() -- 시간이 지났거나 새 판
		for _, share in shares do
			legendLoot[share.Loot] = nil
			share.Loot:Destroy()
		end
	end)
	task.delay(vanishSeconds, function()
		chest:Destroy()
	end)
	notify(nil, string.format("🏆 %s님이 전설의 동물 %s을(를) 잡았어요! 보상 상자는 %d분 동안 각자 열 수 있어요.", player.DisplayName, AnimalService.GetName(animal), vanishSeconds // 60), "#FDE047")
end

-- weapon: 맞힌 도구의 종류 (돌이면 "Stone"). 돌려주는 값: 이번에 쓰러졌는지
local function hitAnimal(player: Player, animal: any, attack: number, from: Vector3, weapon: string): boolean
	local scale = SkillCatalog.GetDamageScale(SkillCatalog.GetLevel(player, "Animal")) * (1 - animal.Defense / 100) -- 동물의 방어력만큼 퍼센트로 덜 다침
	local damage = math.max(1, math.round(attack * scale))
	local name = AnimalService.GetName(animal)
	local position = animal.Position + Vector3.new(0, animal.Height, 0)
	local isKill = AnimalService.Damage(animal, damage, player, from)
	GameEvent:FireClient(player, "Dealt", { Damage = damage, Position = position, IsKill = isKill })
	showEffect({ Kind = "Struck", Animal = animal.Model }) -- 맞은 동물이 번쩍이며 움찔함 (AnimalView)
	if isKill and GameConfig.Animals.Kinds[animal.Kind].Legend then
		dropLegendChest(player, animal) -- 모두에게 알림
		TutorialService.Fact(player, "Kill_" .. animal.Kind .. "_" .. weapon)
	elseif isKill then
		makeCarcass(player, animal)
		notify(player, string.format("🎯 %s을(를) 잡았어요! 가까이 가서 확인하세요.", name), "#86EFAC")
		TutorialService.Fact(player, "Kill_" .. animal.Kind .. "_" .. weapon)
	else
		notify(player, string.format("🎯 %s에게 피해 %d!", name, damage), "#FDE68A")
	end
	SkillService.Use(player, "Animal")
	return isKill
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
			elseif GameConfig.Animals.Kinds[kind].Legend then string.format("🏆 전설의 동물 %s이(가) 위협하고 있어요! %d초 안에 물러나세요!", GameConfig.Animals.Kinds[kind].Name, seconds)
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

-- slotId 칸에 입은 옷의 내구도를 amount 만큼 줄임. 돌려주는 값: 실제로 줄어든 양 (빈칸이거나 이미 다 해졌으면 0)
local function wearSlot(player: Player, slotId: string, amount: number): number
	local id, durability = Inventory.GetEquipped(player, slotId)
	local item = Inventory.Items[id]
	if not item or item.IsGear or durability <= 0 or amount <= 0 then
		return 0
	end
	local lost = math.min(durability, amount)
	Inventory.SetEquipped(player, slotId, id, durability - lost)
	if lost == durability then
		notify(player, string.format("🧵 %s이(가) 다 해져서 효과가 없어졌어요!", item.Name), "#FCA5A5")
	end
	return lost
end

-- 바람을 맞는 동안 입은 옷이 모두 닳음 (안에 입은 옷은 더 천천히). 1 이상 쌓일 때만 속성을 바꿈
local clothingWear: { [Player]: { Outer: number, Inner: number } } = {}
local function wearByWind(player: Player, wind: number, dt: number)
	if wind <= 0 then
		return -- 집이나 동굴 안
	end
	local config, kinds = GameConfig.Clothing, GameConfig.Weather.Kinds
	local calm = (kinds.Clear.Wind[1] + kinds.Clear.Wind[2]) / 2 -- 맑음과 극한 눈보라의 평균 바람
	local storm = (kinds.Extreme.Wind[1] + kinds.Extreme.Wind[2]) / 2
	local slow, fast = 1 / config.WearDays.Clear, 1 / config.WearDays.Extreme -- 하루에 닳는 비율
	local perDay = slow + (fast - slow) * (wind - calm) / (storm - calm)
	local amount = math.max(0, perDay) * config.WearDurability * dt / (GameConfig.Time.DaySeconds + GameConfig.Time.NightSeconds)

	local wear = clothingWear[player] or { Outer = 0, Inner = 0 }
	clothingWear[player] = wear
	wear.Outer += amount
	wear.Inner += amount * config.InnerWear
	local outer, inner = math.floor(wear.Outer), math.floor(wear.Inner)
	wear.Outer -= outer
	wear.Inner -= inner
	if outer <= 0 and inner <= 0 then
		return
	end
	local isInner: { [string]: boolean } = {}
	for _, area in config.HitAreas do
		local isCovered = false
		for _, slotId in area.Slots do -- 밖에 입은 것부터
			isInner[slotId] = isCovered
			local _, durability = Inventory.GetEquipped(player, slotId)
			isCovered = isCovered or durability > 0
		end
	end
	for _, slot in EquipmentSlots do
		wearSlot(player, slot.Id, if isInner[slot.Id] then inner else outer)
	end
end
Players.PlayerRemoving:Connect(function(player)
	clothingWear[player] = nil
end)

-- 다쳤을 때: 몸의 한 곳을 무작위로 골라 가장 밖에 입은 옷부터 닳음. 돌려주는 값: 알림에 붙일 설명 (닳은 옷이 없으면 "")
local function wearByHit(player: Player, damage: number): string
	local config = GameConfig.Clothing
	local areas, total = {}, 0 -- 아직 해지지 않은 옷을 입은 곳
	for _, area in config.HitAreas do
		for _, slotId in area.Slots do
			local _, durability = Inventory.GetEquipped(player, slotId)
			if durability > 0 then
				table.insert(areas, area)
				total += area.Weight
				break
			end
		end
	end
	local pick = math.random() * total
	for index, area in areas do
		pick -= area.Weight
		if pick > 0 and index < #areas then
			continue
		end
		local left = math.max(1, math.round(damage * (config.HitWear[1] + math.random() * (config.HitWear[2] - config.HitWear[1]))))
		local added = ""
		for _, slotId in area.Slots do -- 겉옷이 다 해지면 남은 만큼 안쪽 옷이
			local name = (Inventory.Items[(Inventory.GetEquipped(player, slotId))] or {}).Name
			local lost = wearSlot(player, slotId, left)
			if lost > 0 then
				added ..= string.format(" 🧵 %s -%d", name, lost)
				left -= lost
			end
		end
		return added
	end
	return ""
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
	local worn = wearByHit(player, damage)
	if hp <= 0 then
		setDowned(player, true)
		notify(nil, string.format("💔 %s님이 %s에게 당해 기절했어요! 빨리 심폐소생술을 해 주세요.", player.DisplayName, name), "#7DD3FC")
	else
		notify(player, string.format("💥 %s의 공격! HP -%d", name, lost) .. rollInjuries(player, kind, blocked) .. worn, "#FCA5A5")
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
	local worn = wearByHit(player, damage)
	if hp <= 0 then
		setDowned(player, true)
		notify(nil, string.format("💔 %s님이 높은 곳에서 떨어져 기절했어요! 빨리 심폐소생술을 해 주세요.", player.DisplayName), "#7DD3FC")
	else
		local added = ""
		if not player:GetAttribute("Fracture") and math.random() < damage * GameConfig.Fall.FracturePerDamage then
			player:SetAttribute("Fracture", true)
			added = " 🦴 골절!"
		end
		notify(player, string.format("💥 높은 곳에서 떨어졌어요! HP -%d", damage) .. added .. worn, "#FCA5A5")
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
	StaminaService.SpendLabor(player)
	if isOpened then
		notify(player, "🎣 얼음 구멍이 뚫렸어요! 낚싯대를 들고 구멍을 클릭하세요. 여섯 시간이 지나면 다시 얼어요.", "#86EFAC")
	end
end

-- 곡괭이로 앞의 화강암 덩어리를 침. 앞에 없으면 아무 일도 없음 (닳지 않음)
local function mineGranite(player: Player, root: BasePart, slotId: string, item: any, durability: number)
	local config = GameConfig.Granite
	local point, dropAt, left = GraniteService.Mine(root.CFrame, math.max(1, math.round(config.HitsPerPiece / item.Work)))
	if not point then
		return
	end
	GameEvent:FireClient(player, "Face", { Position = point })
	showEffect({ Kind = "Mine", Position = point, IsLoose = dropAt ~= nil, ToolId = item.Kind, Player = player })
	wearHeldItem(player, slotId, item, durability, config.WearPerHit)
	StaminaService.SpendLabor(player)
	if dropAt then
		WorldBuilder.PlaceItem("Granite", dropAt, onGather)
		notify(player, if left > 0 then string.format("⛏️ 화강암이 떨어졌어요! 주우세요. (덩어리에 %d개 남음)", left) else "⛏️ 마지막 화강암이 떨어졌어요! 덩어리를 모두 캤어요.", "#86EFAC")
	end
end

-- 곡괭이나 망치로 앞의 수정 광석을 침. 앞에 없으면 false
local function hitCrystal(player: Player, root: BasePart, slotId: string, item: any, durability: number): boolean
	local config = GameConfig.CaveCrystal
	local point, brokenAt = FacilityService.HitCrystal(root.CFrame, math.max(1, math.round(config.Hits / item.Work)))
	if not point then
		return false
	end
	GameEvent:FireClient(player, "Face", { Position = point })
	showEffect({ Kind = "Mine", Position = point, IsLoose = brokenAt ~= nil, Color = config.Color, ToolId = item.Kind, Player = player })
	wearHeldItem(player, slotId, item, durability, config.WearPerHit)
	StaminaService.SpendLabor(player)
	if brokenAt then
		local toward = (root.Position - brokenAt) * Vector3.new(1, 0, 1)
		WorldBuilder.PlaceItem("CrystalShard", GraniteService.FindDrop(brokenAt, if toward.Magnitude > 0.1 then toward.Unit else Vector3.xAxis), onGather)
		notify(player, "💎 수정이 깨졌어요! 떨어진 수정 조각을 주우세요. 제작 창에서 벽 조명을 만들 수 있어요.", "#86EFAC")
	end
	return true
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
	if (item.MinesRock or item.Kind == BuildCatalog.Tool) and hitCrystal(player, root, slotId, item, durability) then
		return
	end
	if item.MinesRock then
		mineGranite(player, root, slotId, item, durability)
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
		StaminaService.SpendLabor(player)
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
	StaminaService.SpendLabor(player)
	if fellAt then
		local wood = SkillCatalog.GetChopWood(config.WoodPerTree, level)
		local branches = math.random(config.BranchesPerTree[1], config.BranchesPerTree[2])
		notify(player, string.format("🪵 나무가 쓰러졌어요! 흩어진 나무토막 %d개와 나뭇가지 %d개를 주우세요.", wood, branches), "#86EFAC")
		task.delay(1.1, function() -- 나무가 바닥에 닿은 뒤
			showEffect({ Kind = "Fell", Position = fellAt, Direction = fellTo })
			WorldBuilder.DropItem("Wood", fellAt, wood, onGather)
			WorldBuilder.DropItem("Branch", fellAt, branches, onGather)
		end)
		TutorialService.OnChop(player, fellAt)
	end
	SkillService.Use(player, "Chop")
end

-- position 아래의 바닥에 묶음으로 놓음. 누구나 주울 수 있음
local function placeBundle(item: any, count: number, position: Vector3, durability: number?, expire: number?, facing: CFrame?)
	local left = count
	WorldBuilder.DropBundle(item.Id, item.Name, count, position, function(picker)
		if phase == "Over" or picker:GetAttribute("Downed") then
			return left
		end
		local before = left
		left = Inventory.Add(picker, item.Id, left, durability, expire)
		if left < before then
			showPicked(picker, item.Id, before - left)
			warnRawMeat(picker, item.Id)
		end
		if left > 0 then
			notify(picker, "🎒 가방이 가득 찼어요!", "#FCA5A5")
		end
		return left
	end, facing)
end

-- 빗맞은 화살이 origin 에서 to 로 날아가 떨어지는 바닥. 나무나 벽에 막히면 그 앞에 떨어짐. 바닥이 없으면 nil
local function findArrowSpot(origin: Vector3, to: Vector3): Vector3?
	local ignored: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignored, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true -- 바닥의 아이템과 동물은 지나침
	local offset = to - origin
	local hit = workspace:Raycast(origin, offset, params)
	local stop = if hit then hit.Position + hit.Normal * 0.5 else to
	local ground = workspace:Raycast(stop, Vector3.new(0, -400, 0), params)
	return if ground then ground.Position else nil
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
	GameEvent:FireClient(player, "Face", { Position = aim }) -- 겨누는 사이 동물이 움직였을 수 있으므로 쏠 때 다시 돌아봄

	local origin = root.Position + Vector3.new(0, 1.5, 0)
	local range = SkillCatalog.GetRange(player, item) -- 활은 활사격 레벨만큼 멀리 나감
	local animal, distance = AnimalService.FindTarget(origin, aim, range)
	local tool = (player.Character :: Model):FindFirstChildOfClass("Tool")
	-- 총알은 바로, 화살은 날아가는 시간만큼 뒤에 맞음
	local function getFlightSeconds(to: Vector3): number
		return if item.Ammo == "Arrow" then math.clamp((to - origin).Magnitude / 220, 0.05, 0.6) else 0
	end
	local function showShot(to: Vector3, isHit: boolean)
		showEffect({ Kind = "Shot", Tool = tool, From = origin, To = to, IsHit = isHit, IsArrow = item.Ammo == "Arrow", Seconds = getFlightSeconds(to), ToolId = item.Kind })
	end
	-- 쏜 화살은 맞아도 빗나가도 회수할 수 있음. 활사격 레벨이 낮을수록 잘 부러짐
	local function rollBreak(): boolean
		return math.random() < SkillCatalog.GetArrowBreakChance(SkillCatalog.GetLevel(player, item.Skill))
	end
	-- 빗맞은 화살: 날아간 뒤 바닥에 떨어져 다시 주울 수 있음. 돌려주는 값: 부러졌는지
	local function missArrow(to: Vector3): boolean
		local isBroken = rollBreak()
		local spot = findArrowSpot(origin, to)
		showShot(spot or to, false)
		if spot then
			task.delay(getFlightSeconds(spot), function()
				if phase ~= "Over" then
					placeBundle(Inventory.Items[if isBroken then "BrokenArrow" else "Arrow"], 1, spot + Vector3.new(0, 1, 0))
				end
			end)
		end
		return isBroken
	end
	local isGun = item.Ammo == "Bullet" -- 총소리는 주위의 동물을 쫓음. 활은 조용함
	if not animal then
		if isGun then
			AnimalService.Scare(root.Position)
		end
		local offset = aim - origin
		if offset.Magnitude > 0.1 then
			local to = origin + offset.Unit * math.min(offset.Magnitude + 1, range) -- 겨눈 바닥이나 벽에 닿게 조금 더
			if isGun then
				showShot(to, false)
			else
				missArrow(to)
			end
		end
		return -- 겨눈 동물이 없으면 스킬 횟수에 넣지 않음
	end
	local chance = FoodEffects.Boost(player, "Aim", SkillCatalog.GetShotChance(item.Skill, SkillCatalog.GetLevel(player, item.Skill), distance / range, GameConfig.Aiming.MissReduction * aimed)) -- 조준할수록 덜 빗나감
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
		local isKill = false
		if player.Parent and not animal.Dead and animal.Model.Parent then -- 날아가는 사이 다른 사람이 잡았을 수 있음
			isKill = hitAnimal(player, animal, item.Attack, root.Position, item.Kind)
		end
		-- 맞힌 화살: 쓰러졌으면 잡은 동물의 칸에 고기와 함께 들어가고, 살아 있으면 맞은 자리의 바닥에 떨어짐
		if item.Ammo == "Arrow" and phase ~= "Over" then
			local arrowId = if rollBreak() then "BrokenArrow" else "Arrow"
			if not isKill or Inventory.Add(animal.Model, arrowId, 1) > 0 then
				placeBundle(Inventory.Items[arrowId], 1, animal.Position + Vector3.new(0, 1, 0))
			end
		end
	elseif isGun then -- 소리에 놀라 이미 달아나고 있음
		showShot(target + Vector3.new(math.random(-3, 3), math.random(2, 4), math.random(-3, 3)), false)
		notify(player, "💨 빗나갔어요!", "#CBD5E1")
	else
		-- 동물의 옆으로 비켜 지나가 조금 뒤의 바닥에 떨어짐
		local config = GameConfig.Arrows
		local way = (target - origin) * Vector3.new(1, 0, 1)
		way = if way.Magnitude > 0.1 then way.Unit else root.CFrame.LookVector
		local side = way:Cross(Vector3.yAxis) * (if math.random() < 0.5 then 1 else -1)
		local function pick(range: { number }): number
			return range[1] + math.random() * (range[2] - range[1])
		end
		local isBroken = missArrow(animal.Position + way * pick(config.PassBehind) + side * pick(config.PassSide) + Vector3.new(0, 0.5, 0))
		AnimalService.Provoke(animal, player, root.Position)
		notify(player, if isBroken then "💨 빗나갔어요! 화살이 부러졌어요. 주워서 분해하면 깃털을 얻을 수 있어요." else "💨 빗나갔어요! 떨어진 화살은 다시 주울 수 있어요.", "#CBD5E1")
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
	local isHit = false
	if animal then -- 겨눈 동물이 없으면 스킬 횟수에 넣지 않음
		isHit = TutorialService.IsSure(player, "Throw") or math.random() < FoodEffects.Boost(player, "Aim", SkillCatalog.GetThrowChance(SkillCatalog.GetLevel(player, "Throw"), distance / config.Range))
		SkillService.Use(player, "Throw")
	end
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
	if type(slotId) ~= "string" or not string.match(slotId, "^Gear[1-4]$") or not Inventory.HasSlot(player, slotId) then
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

-- 가방의 칸 번호를 기억해 두고 하는 일(만들기, 굽기, 구급상자)이 있는지
local function isBagBusy(player: Player): boolean
	local isBusy = (player:GetAttribute("CraftName") or "") ~= ""
	for slot = 1, Inventory.GetCapacity(player) do
		isBusy = isBusy or player:GetAttribute("Using" .. slot) == true
	end
	return isBusy
end

-- 허리에 찬 것을 뺌. 그것으로 늘어난 가방 칸이나 권총집에 든 것은 남은 가방 칸으로 옮기고, 자리가 모자라면 그대로 둠
-- keeps: 뺀 것도 가방에 넣을지. 돌려주는 값: 뺐는지
local function takeOffWaist(player: Player, slotId: string, keeps: boolean): boolean
	local id = Inventory.GetEquipped(player, slotId)
	local item = Inventory.Items[id]
	if isBagBusy(player) then
		notify(player, "🎒 하던 일이 끝나면 바꿀 수 있어요!", "#FCA5A5")
		return false
	end
	local capacity = Inventory.GetCapacity(player)
	local before: { any } = {}
	for slot = 1, capacity do
		before[slot] = player:GetAttribute("Slot" .. slot)
	end
	local moving: { { Id: string, Count: number, Durability: number?, Expire: number? } } = {}
	if item.BagSlots then
		local smaller = capacity - item.BagSlots
		for slot = smaller + 1, capacity do
			local insideId, count, durability, expire = Inventory.Read(player, slot)
			if insideId ~= "" then
				table.insert(moving, { Id = insideId, Count = count, Durability = durability, Expire = expire })
			end
			Inventory.Write(player, slot, "", 0)
		end
		player:SetAttribute("Capacity", smaller)
	end
	local gunId, gunDurability = Inventory.GetEquipped(player, "Gear4")
	if item.IsHolster and gunId ~= "" then
		table.insert(moving, { Id = gunId, Count = 1, Durability = gunDurability })
	end
	if keeps then
		table.insert(moving, { Id = id, Count = 1, Durability = nil })
	end
	for _, entry in moving do
		if Inventory.Add(player, entry.Id, entry.Count, entry.Durability, entry.Expire) > 0 then -- 자리가 모자람: 모두 되돌림
			player:SetAttribute("Capacity", capacity)
			for slot = 1, capacity do
				player:SetAttribute("Slot" .. slot, before[slot])
			end
			notify(player, string.format("🎒 %s에 든 것을 옮길 자리가 없어서 뺄 수 없어요!", item.Name), "#FCA5A5")
			return false
		end
	end
	Inventory.SetEquipped(player, slotId, "", 0)
	if item.IsHolster then
		Inventory.SetEquipped(player, "Gear4", "", 0)
		if player:GetAttribute("HeldSlot") == "Gear4" then
			holdSlot(player, "")
		end
	end
	return true
end

-- 허리에 참. 빈 허리 칸이어야 하고, 종류마다 하나만. 돌려주는 값: 찼는지
local function putOnWaist(player: Player, slotId: string, item: any): boolean
	for _, waistId in item.Slots do
		if Inventory.GetEquipped(player, waistId) == item.Id then
			notify(player, string.format("%s %s은(는) 하나만 찰 수 있어요!", item.Icon, item.Name), "#FCA5A5")
			return false
		end
	end
	Inventory.SetEquipped(player, slotId, item.Id, 0)
	if item.BagSlots then
		local capacity = Inventory.GetCapacity(player)
		for slot = capacity + 1, capacity + item.BagSlots do
			player:SetAttribute("Slot" .. slot, "")
		end
		player:SetAttribute("Capacity", capacity + item.BagSlots)
		notify(player, string.format("%s 가방이 %d칸 늘었어요!", item.Icon, item.BagSlots), "#86EFAC")
	elseif item.IsHolster then
		notify(player, item.Icon .. " 권총을 넣는 장비 칸(4번)이 생겼어요!", "#86EFAC")
	end
	return true
end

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
	if Inventory.Items[id].IsWaist then
		-- 허리 칸이 모두 차 있으면 이미 찬 종류이므로 putOnWaist 가 거절함
		if putOnWaist(player, target, Inventory.Items[id]) then
			Inventory.Write(player, slot, "", 0)
		end
		return
	end
	local oldId, oldDurability = Inventory.GetEquipped(player, target)
	Inventory.SetEquipped(player, target, id, durability or 0)
	Inventory.Write(player, slot, oldId, if oldId == "" then 0 else 1, oldDurability)
	if Inventory.Items[id].IsGear then
		holdSlot(player, target) -- 새로 장착한 장비는 바로 손에 듦
	end
end

-- 가방 정돈. 칸 번호를 기억해 두고 하는 일이 끝나기 전에는 할 수 없음
local function sortBag(player: Player)
	if isBagBusy(player) then
		notify(player, "🎒 하던 일이 끝나면 정돈할 수 있어요!", "#FCA5A5")
	else
		Inventory.Sort(player)
	end
end

-- 가방의 오른쪽 클릭 메뉴 (먹기, 사용하기, 분해하기, 나누기, 버리기)
-- 메뉴를 연 사이 칸의 내용이 바뀔 수 있어서, 고른 아이템의 Id 가 지금도 그 칸에 있는지 확인
-- 쓰는 데 시간이 걸리는 아이템의 가방 칸을 끝날 때까지 잠금 (화면에는 모래시계가 나옴)
local function setUsing(player: Player, slot: number, isUsing: boolean)
	player:SetAttribute("Using" .. slot, if isUsing then true else nil)
end

-- 못쓰게 된 음식은 버릴 때만(isDropping) 읽을 수 있음
local function readMenuSlot(player: Player, slot: any, id: any, isDropping: boolean?): (any, number, number?, number?)
	if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > Inventory.GetCapacity(player) then
		return nil, 0, nil
	elseif player:GetAttribute("Using" .. slot) then
		return nil, 0, nil -- 이미 쓰는 중
	end
	local slotId, count, durability, expire = Inventory.Read(player, slot)
	if slotId == "" or slotId ~= id then
		return nil, 0, nil
	elseif not isDropping and Inventory.IsSpoiled(slotId, expire) then
		notify(player, "🤢 못쓰게 된 음식은 버리기만 할 수 있어요!", "#FCA5A5")
		return nil, 0, nil
	end
	return Inventory.Items[slotId], count, durability, expire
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
	local name = INJURY_NAMES[id]
	if id == "Parasite" and SpoilService.IsPoisoned(player) then -- 감염을 고치는 약은 식중독도 고침
		name = if isHurt then "감염과 식중독" else "식중독"
		isHurt = true
		SpoilService.Cure(player)
	end
	if not isHurt then
		notify(player, string.format("%s 지금은 치료할 %s이 없어요.", item.Icon, name), "#CBD5E1")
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
	notify(player, string.format("%s %s(으)로 %s을 치료했어요!", item.Icon, item.Name, name), "#86EFAC")
end

-- 구급상자로 HP 를 회복. 시간이 걸리고, 다 쓴 뒤에 구급상자가 사라짐
local function heal(player: Player, slot: number, item: any)
	local Health = GameConfig.Health
	if (player:GetAttribute("HP") or 0) >= Health.Max then
		notify(player, item.Icon .. " HP가 가득 차 있어요.", "#CBD5E1")
		return
	end
	if (player:GetAttribute("CraftName") or "") == "" then -- 다른 것을 만드는 중이면 아래에서 거절됨
		setUsing(player, slot, true)
	end
	local isDone = CraftService.Wait(player, item.Icon .. " " .. item.Name .. " 사용", GameConfig.FirstAid.Seconds, false, "Heal")
	setUsing(player, slot, false)
	if not isDone then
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
	GameEvent:FireClient(player, "CraftEnd", { IsSuccess = isUsed, Text = if isUsed then "회복!" else nil, CloseBag = isUsed })
	if not isUsed then
		notify(player, item.Icon .. " 구급상자가 없어져서 회복하지 못했어요.", "#FCA5A5")
		return
	end
	player:SetAttribute("HP", math.min(Health.Max, (player:GetAttribute("HP") or 0) + item.Heal))
	notify(player, string.format("%s HP를 %d 회복했어요!", item.Icon, item.Heal), "#86EFAC")
	TutorialService.Fact(player, "UseKit")
end

-- 피로회복제로 기력을 바로 회복. 기력이 가득 차 있으면 쓰지 않고 그대로 둠
local function drinkTonic(player: Player, slot: number, item: any)
	if not StaminaService.Restore(player, item.Energy) then
		notify(player, item.Icon .. " 기력이 가득 차 있어요.", "#CBD5E1")
		return
	end
	local _, count = Inventory.Read(player, slot)
	Inventory.Write(player, slot, item.Id, count - 1)
	notify(player, string.format("%s 기력을 %d 회복했어요!", item.Icon, item.Energy), "#86EFAC")
end

-- 고급요리의 조리법을 읽어 배움. 읽으면 사라짐. 이미 아는 것이면 그대로 두어 동료에게 줄 수 있음
local function readRecipe(player: Player, slot: number, item: any)
	local dish = Inventory.Items[item.Teaches]
	if player:GetAttribute("Recipe_" .. item.Teaches) then
		notify(player, string.format("%s %s은(는) 이미 배운 요리예요. 동료에게 주세요!", item.Icon, dish.Name), "#CBD5E1")
		return
	end
	player:SetAttribute("Recipe_" .. item.Teaches, true)
	local _, count = Inventory.Read(player, slot)
	Inventory.Write(player, slot, item.Id, count - 1)
	notify(player, string.format("%s 고급요리 %s %s을(를) 배웠어요! 요리 탭에서 만들 수 있어요.", item.Icon, dish.Icon, dish.Name), "#FDE047")
end

-- 나무토막과 성냥은 가까이 있는 불에, 치료 도구는 내 부상에, 구급상자는 내 HP 에, 피로회복제는 내 기력에 씀
local onFeedStove: (Player, number, string) -> () -- 아래에서 정의
local useSkill: (Player, any, any?, any?) -> () -- 아래에서 정의
local stoveSeconds: { number } = {} -- 집 번호 → 난로가 더 탈 시간 (초)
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
	elseif item.Energy then
		drinkTonic(player, slot, item)
		return
	elseif item.Vitamin then
		if ScurvyService.Use(player, item) then
			local _, count = Inventory.Read(player, slot)
			Inventory.Write(player, slot, item.Id, count - 1)
		else
			notify(player, item.Icon .. " 지금은 비타민이 충분해요.", "#CBD5E1")
		end
		return
	elseif item.Teaches then
		readRecipe(player, slot, item)
		return
	end
	if item.Id == "Match" then
		if not CampBuilder.RelightNear(player, root.Position, GameConfig.Inventory.UseDistance) then
			notify(player, "🔥 가까이에 나무토막이 남은 꺼진 모닥불이 없어요!", "#CBD5E1")
		end
	elseif GameConfig.Fuels[item.Id] then
		local house = HouseBuilder.GetHouseAt(root.Position)
		if house then
			onFeedStove(player, house, item.Id)
		else
			notify(player, "🔥 난로가 있는 집 안에서 쓸 수 있어요! 모닥불에는 불을 눌러 넣으세요.", "#CBD5E1")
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
	for _, pick in picks do
		setUsing(player, pick.Slot, true)
	end
	local isHeating = true -- 고른 것이 모두 데우는 음식(통조림 등)인지
	for _, pick in picks do
		isHeating = isHeating and Inventory.Items[pick.Id].IsHeated == true
	end
	notify(player, string.format("🔥 음식을 " .. (if isHeating then "데우고" else "굽고") .. " 있어요. %d초 동안 불 옆에 있어 주세요!", GameConfig.Cooking.Seconds), "#FDBA74")
	if (player:GetAttribute("CraftName") or "") == "" then
		CraftService.StartPose(player, "Roast")
	end
	task.wait(GameConfig.Cooking.Seconds)
	CraftService.StopPose(player, "Roast")
	cooking[player] = nil
	for _, pick in picks do
		setUsing(player, pick.Slot, false)
	end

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
		local id, _, _, expire = Inventory.Read(player, slot)
		if id ~= "" and Inventory.Items[id].CooksTo and not Inventory.IsSpoiled(id, expire) then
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
--   AddFuel: 연료(GameConfig.Fuels 의 이름) 하나를 넣음, SpendWood: 나무토막 1개만큼 줄임. 그러면 꺼질 만큼 약하면 줄이지 않고 false
type FireHandle = { IsLit: boolean, AddFuel: (string) -> (), Light: () -> (), SpendWood: () -> boolean, PutOut: () -> () }
local function getFireHandle(player: Player, source: Instance): FireHandle?
	local index = HouseBuilder.GetStoveIndex(source)
	if index then
		return {
			IsLit = stoveSeconds[index] > 0,
			AddFuel = function(fuelId)
				onFeedStove(player, index, fuelId)
			end,
			Light = function() end, -- 난로는 성냥이 아니라 불피우기로 피움
			Ignite = function()
				useSkill(player, "Fire", index)
			end,
			SpendWood = function()
				local perWood = GameConfig.Houses.StoveSecondsPerWood
				if stoveSeconds[index] <= perWood then
					return false
				end
				stoveSeconds[index] -= perWood
				return true
			end,
			PutOut = function()
				HouseBuilder.SetKept(index, stoveSeconds[index]) -- 남은 나무토막은 다시 피울 때 이어서 탐
				stoveSeconds[index] = 0
				HouseBuilder.SetStove(index, 0)
				notify(player, "💨 난로를 껐어요. 불 피우기로 다시 피울 수 있어요.", "#CBD5E1")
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
		AddFuel = function(fuelId)
			local fuel = GameConfig.Fuels[fuelId]
			local added = config.SecondsPerWood * fuel.Burn
			if Inventory.Count(player, fuelId) <= 0 then
				notify(player, string.format("%s 넣을 %s이 없어요. %s 모아 오세요!", fuel.Icon, fuel.Name, fuel.Where), "#FCA5A5")
			elseif CampBuilder.GetSeconds(camp) + added > config.MaxSeconds and not (camp.Lit and TutorialService.CanOverfeed(player)) then
				notify(player, "🔥 땔감이 충분해요!", "#FDBA74")
			else
				Inventory.Remove(player, fuelId, 1)
				CampBuilder.AddSeconds(camp, added, fuelId == "Coal")
				if camp.Lit then
					notify(player, string.format("%s %s을 넣었어요! %d초 더 탈 수 있어요.", fuel.Icon, fuel.Name, CampBuilder.GetSeconds(camp)), "#FDBA74")
					TutorialService.OnFeed(player, camp)
				else
					notify(player, string.format("%s 꺼진 모닥불에 %s을 넣었어요! 이제 불을 피우세요.", fuel.Icon, fuel.Name), "#FDBA74")
				end
			end
		end,
		Light = function()
			CampBuilder.Relight(camp, player)
		end,
		Ignite = function()
			useSkill(player, "Fire", camp)
		end,
		SpendWood = function()
			if CampBuilder.GetSeconds(camp) <= config.SecondsPerWood then
				return false
			end
			CampBuilder.AddSeconds(camp, -config.SecondsPerWood)
			return true
		end,
		PutOut = function()
			CampBuilder.PutOut(camp)
			notify(player, "💨 작은 모닥불을 껐어요. 성냥이나 불 피우기로 다시 붙일 수 있어요.", "#CBD5E1")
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
	if action == "Wood" or action == "Coal" then
		fire.AddFuel(action)
	elseif not fire.IsLit then
		if action == "Light" then
			fire.Light()
		elseif action == "Ignite" and fire.Ignite then -- 꺼진 모닥불에 불피우기
			fire.Ignite()
		end
	elseif action == "Rest" then
		StaminaService.SitByFire(player, source)
	elseif action == "Cook" then
		cookAll(player)
	elseif action == "Torch" then
		if Inventory.GetRoom(player, "Torch") <= 0 then
			notify(player, "🎒 가방이 가득 찼어요!", "#FCA5A5")
		elseif not fire.SpendWood() then
			notify(player, "🔥 불이 너무 약해요. 나무토막을 더 넣고 빼세요!", "#FCA5A5")
		else
			Inventory.Add(player, "Torch", 1)
			notify(player, "🔥 횃불을 하나 뺐어요! 장비 칸에 장착하면 손에 들 수 있어요.", "#FDBA74")
		end
	elseif action == "PutOut" then
		fire.PutOut()
	end
end

local function salvageSlot(player: Player, slot: any, id: any)
	local item, count = readMenuSlot(player, slot, id)
	if not item or not item.Salvage or TutorialService.IsKept(player, item.Id) then
		return
	end
	local material = Inventory.Items[item.Salvage.Id]
	-- 겹쳐 있으면 재료가 들어갈 자리만큼 분해함. 모두 분해하면 이 칸이 비므로 하나짜리는 항상 됨
	local each = item.Salvage.Count
	local done = count
	if Inventory.GetRoom(player, material.Id) + material.Stack < count * each then
		done = math.min(count - 1, Inventory.GetRoom(player, material.Id) // each)
	end
	if done <= 0 then
		notify(player, "🎒 가방이 가득 찼어요!", "#FCA5A5")
		return
	end
	Inventory.Write(player, slot, if done < count then item.Id else "", count - done)
	local gained = 0
	for _ = 1, done do
		gained += if math.random() < (item.Salvage.Chance or 1) then each else 0 -- 하나마다 따로 뽑음
	end
	if gained == 0 then
		notify(player, string.format("✂️ %s을(를) 분해했지만 쓸 만한 %s이(가) 없었어요.", item.Name, material.Name), "#CBD5E1")
		return
	end
	Inventory.Add(player, material.Id, gained)
	notify(player, string.format("✂️ %s을(를) 분해해서 %s %s %d개를 얻었어요!", item.Name, material.Icon, material.Name, gained), "#86EFAC")
end

-- 겹친 아이템에서 amount 개를 떼어 가방의 빈칸으로 옮김. 음식의 남은 내구도는 그대로
local function splitSlot(player: Player, slot: any, id: any, amount: any)
	local item, count, durability, expire = readMenuSlot(player, slot, id)
	if not item or type(amount) ~= "number" or amount % 1 ~= 0 or amount < 1 or amount >= count then
		return
	end
	for target = 1, Inventory.GetCapacity(player) do
		if Inventory.Read(player, target) == "" and not player:GetAttribute("Using" .. target) then
			Inventory.Write(player, slot, item.Id, count - amount, durability, expire)
			Inventory.Write(player, target, item.Id, amount, durability, expire)
			return
		end
	end
	notify(player, "🎒 빈칸이 없어서 나눌 수 없어요!", "#FCA5A5")
end

-- 앞쪽 바닥에 묶음으로 내려놓음
local function dropInFront(player: Player, root: BasePart, item: any, count: number, durability: number?, expire: number?)
	-- 벽 너머로 떨어지지 않게, 앞이 막혀 있으면 발밑에 놓음
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Model }
	local forward = root.CFrame.LookVector * 3
	local position = if workspace:Raycast(root.Position, forward * 1.4, params) then root.Position else root.Position + forward
	placeBundle(item, count, position, durability, expire)
end

-- 가방의 칸에 든 것을 모두 내려놓음. 못쓰게 된 음식은 바닥에 놓이지 않고 사라짐
local function dropSlot(player: Player, slot: any, id: any)
	local item, count, durability, expire = readMenuSlot(player, slot, id, true)
	local root = getBody(player)
	if item and Inventory.IsSpoiled(item.Id, expire) then
		Inventory.Write(player, slot, "", 0)
		notify(player, string.format("🗑️ 못쓰게 된 %s %d개를 버렸어요.", item.Name, count), "#CBD5E1")
	elseif item and root and not TutorialService.IsKept(player, item.Id) then
		Inventory.Write(player, slot, "", 0)
		dropInFront(player, root, item, count, durability, expire)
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
			if Inventory.Items[id].IsWaist then
				takeOffWaist(player, slotId, true)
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
	if not item or not item.Slots or not table.find(item.Slots, slotId) or not Inventory.HasSlot(player, slotId) then
		return
	end
	if item.IsWaist then
		if Inventory.GetEquipped(player, slotId) == "" or takeOffWaist(player, slotId, false) then
			putOnWaist(player, slotId, item)
		end
		return
	end
	Inventory.SetEquipped(player, slotId, id, item.Durability)
	if item.IsGear then
		holdSlot(player, slotId) -- 고른 도구는 바로 손에 듦
	end
end

-- 테스트용(Studio 에서만): 고른 아이템을 정한 개수만큼 가방에 넣음 (클라이언트 ItemGiver)
local function giveTestItem(player: Player, id: any, count: any)
	if not RunService:IsStudio() or type(id) ~= "string" or type(count) ~= "number" or count ~= count then
		return
	end
	local item = Inventory.Items[id]
	if not item or item.IsProp then
		return -- 창문과 가구는 가방에 들어가지 않음
	end
	count = math.clamp(math.floor(count), 1, 999)
	if id == "FancyBait" then
		BaitService.Give(player, count) -- 가방이 아니라 따로 셈
		notify(player, string.format("🎁 테스트: %s %s %d개를 받았어요!", item.Icon, item.Name, count), "#86EFAC")
		return
	end
	local given = count - Inventory.Add(player, id, count)
	if given <= 0 then
		notify(player, "🎒 가방이 가득 찼어요!", "#FCA5A5")
		return
	end
	showPicked(player, id, given)
	local rest = if given < count then string.format(" 자리가 없어서 %d개는 못 받았어요.", count - given) else ""
	notify(player, string.format("🎁 테스트: %s %s %d개를 받았어요!%s", item.Icon, item.Name, given, rest), "#86EFAC")
end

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

-- burnt: 불 메뉴에서 고른 꺼진 모닥불이나 꺼진 난로(집 번호). 없으면 가까운 것을 찾고, 그것도 없으면 새로 만듦
-- target: 동물추적으로 가리킬, 클라이언트가 고른 동물의 모델. 없거나 너무 멀면 가장 가까운 동물을 찾음
function useSkill(player: Player, id: any, burnt: any, target: any)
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
	local stove: number? = nil -- 꺼진 난로를 피우는 것이면 그 집의 번호
	if id == "Fire" then
		if type(burnt) == "number" then
			stove, burnt = burnt, nil
		elseif not burnt then
			-- Y 키나 스킬 창: 난로가 꺼진 집 안이면 그 난로, 아니면 가까운 꺼진 모닥불
			local house = HouseBuilder.GetHouseAt(root.Position)
			local part = house and HouseBuilder.GetStove(house)
			if house and part and stoveSeconds[house] <= 0 and (part.Position - root.Position).Magnitude <= GameConfig.Inventory.UseDistance then
				stove = house
			else
				burnt = CampBuilder.FindBurnt(root.Position, GameConfig.Camp.Fire.Burnt.Range)
			end
		end
	end
	local chance = SkillCatalog.GetChance(level) + (if stove then GameConfig.Houses.StoveIgnite.Bonus elseif burnt then GameConfig.Camp.Fire.Burnt.Bonus else 0)
	local isLucky = TutorialService.IsSure(player, id) or math.random() < chance

	if id == "Track" then
		local picked = if target then AnimalService.FindByModel(target, root.Position, config.TargetRange) else nil
		local animal = picked or AnimalService.FindNearest(root.Position, SkillCatalog.GetTrackRange(level))
		if not animal then
			notify(player, string.format("🐾 %dm 안에 동물이 없어요. 설원을 더 둘러보세요!", SkillCatalog.GetTrackRange(level)), "#CBD5E1")
			return
		end
		if isLucky or picked then -- 보고 고른 동물은 놓치지 않고 자리도 정확함
			-- 레벨이 낮을수록 실제 위치에서 멀리 어긋남
			local angle, error = math.random() * math.pi * 2, if picked then 0 else math.random() * SkillCatalog.GetTrackError(level)
			GameEvent:FireClient(player, "Track", {
				Animal = animal.Model, -- 화살표가 움직이는 동물을 따라가게
				Position = animal.Position,
				Offset = Vector3.new(math.cos(angle) * error, 0, math.sin(angle) * error),
				Level = level,
				Name = AnimalService.GetName(animal),
				Seconds = config.Seconds,
			})
		else
			notify(player, "🐾 발자국을 놓쳤어요.", "#FCA5A5")
		end
	else
		local stovePart = if stove then HouseBuilder.GetStove(stove) else nil
		local spot = if stovePart then stovePart.Position elseif burnt then nil else findCampSpot(root, 5)
		if not spot and not burnt then
			notify(player, "❄️ 여기에는 만들 수 없어요. 비행기와 집에서 떨어진 눈밭에서 써 보세요!", "#FCA5A5")
			return
		end
		local function getWood(): number -- 꺼진 모닥불이나 난로에 이미 넣어 둔 나무토막은 뺌
			return if stove then HouseBuilder.GetMissingWood(stove) elseif burnt then CampBuilder.GetMissingWood(burnt) else config.Wood
		end
		local wood = getWood()
		if Inventory.Count(player, "Wood") < wood then
			notify(player, string.format("🪵 나무토막이 %d개 필요해요!", wood), "#FCA5A5")
			return
		end
		-- 게이지가 차는 동안 기다림. 실패할 것이면 도중에 멈춤. 나무토막은 끝날 때 씀
		if burnt then
			CampBuilder.Keep(burnt, config.IgniteSeconds + 1)
		end
		local firePlace = if burnt then burnt.Position else spot :: Vector3
		GameEvent:FireClient(player, "Face", { Position = firePlace }) -- 불 쪽을 바라보고 피움
		if not CraftService.Wait(player, "🔥 불 피우기", config.IgniteSeconds, not isLucky, if spot and not stovePart then "Kindle" else "Fire", firePlace) then
			return -- 다른 것을 만드는 중이거나, 기절하거나 판이 끝남
		end
		-- 기다리는 사이에 바뀌었을 수 있으므로 다시 확인
		root = getBody(player)
		wood = getWood()
		local problem = if not root or (root.Position - firePlace).Magnitude > GameConfig.Inventory.UseDistance then "🔥 불 피울 자리에서 멀어져서 멈췄어요."
			elseif (burnt and burnt.Lit) or (stove and stoveSeconds[stove] > 0) then "🔥 그사이에 다른 사람이 불을 붙였어요!"
			elseif burnt and CampBuilder.GetFire(burnt.Model) ~= burnt then "🔥 꺼진 모닥불이 사라졌어요."
			elseif stove and HouseBuilder.GetStove(stove) ~= stovePart then "🔥 난로가 사라졌어요."
			elseif Inventory.Count(player, "Wood") < wood then "🪵 불을 피우는 동안 나무토막이 없어졌어요!"
			else nil
		GameEvent:FireClient(player, "CraftEnd", { IsSuccess = isLucky and not problem, Text = if problem then "중단" elseif isLucky then "불이 붙었어요!" else "실패" })
		if problem then
			notify(player, problem, "#FCA5A5")
			return
		end
		if isLucky then
			Inventory.Remove(player, "Wood", wood)
		elseif wood > 0 then
			Inventory.Remove(player, "Wood", 1)
		elseif stove then
			HouseBuilder.SetKept(stove, HouseBuilder.GetKept(stove) - GameConfig.Houses.StoveSecondsPerWood) -- 가방 대신 난로에 넣어 둔 나무토막을 잃음
			HouseBuilder.SetCoal(stove, math.min(HouseBuilder.GetCoal(stove), HouseBuilder.GetKept(stove))) -- 석탄을 잃었으면 석탄의 열기도 없어짐
		else
			CampBuilder.AddSeconds(burnt, -config.SecondsPerWood) -- 가방 대신 넣어 둔 나무토막을 잃음
		end
		if isLucky and stove then
			-- 넣어 둔 나무토막과 지금 넣은 것만큼 탐. 난로는 집 안이라 바람에 꺼지지 않음
			local seconds = math.min(GameConfig.Houses.StoveMaxSeconds, HouseBuilder.GetKept(stove) + wood * GameConfig.Houses.StoveSecondsPerWood)
			HouseBuilder.SetKept(stove, 0)
			stoveSeconds[stove] = seconds
			HouseBuilder.SetStove(stove, seconds)
			notify(player, string.format("🔥 난로에 불을 피웠어요! %d초 동안 탑니다.", math.round(seconds)), "#FDBA74")
			TutorialService.Fact(player, "Fire")
		elseif isLucky then
			local function onBlownOut()
				notify(player, "💨 피워 둔 불이 바람에 꺼졌어요! 성냥이나 불 피우기로 다시 붙일 수 있어요.", "#FCA5A5")
			end
			local lit = burnt
			if burnt then
				CampBuilder.Rekindle(burnt, onBlownOut)
			else
				lit = CampBuilder.PlaceFire(spot :: Vector3, onBlownOut, function(lighter)
					return phase ~= "Over" and not lighter:GetAttribute("Downed") and useMatch(lighter)
				end)
			end
			TutorialService.OnLit(player, lit)
			notify(player, string.format("🔥 불을 피웠어요! %d초 동안 탑니다.", math.round(CampBuilder.GetSeconds(lit :: any))), "#FDBA74")
			TutorialService.Fact(player, "Fire")
		else
			notify(player, "💨 불 피우기에 실패했어요. 나무토막 하나를 잃었어요.", "#FCA5A5")
		end
	end
	readyAt[id] = os.clock() + (if id == "Track" then SkillCatalog.GetTrackCooldown(level) else config.Cooldown)
	if id == "Track" then
		player:SetAttribute("TrackReadyAt", workspace:GetServerTimeNow() + SkillCatalog.GetTrackCooldown(level)) -- 단축 버튼의 남은 시간 표시
	end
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
	elseif action == "Settings" then -- 설정 창에서 고른 값을 저장
		require(ServerScriptService:WaitForChild("SettingsService")).Set(player, ...)
		return
	elseif action == "Shortcut" then -- 스킬 창의 별표
		require(ServerScriptService:WaitForChild("SettingsService")).ToggleShortcut(player, (...))
		return
	elseif action == "StyleShop" then -- 꾸미기 옷의 상점과 입기 (겉모습뿐이라 쓰러져 있어도 됨)
		StyleService.Open(player)
		return
	elseif action == "BuyStyle" then
		StyleService.Buy(player, (...))
		return
	elseif action == "WearStyle" then
		StyleService.Wear(player, ...)
		return
	elseif action == "WearStyleSet" then
		StyleService.WearSet(player, (...))
		return
	elseif action == "ClearStyle" then
		StyleService.Clear(player)
		return
	elseif action == "Gender" then -- 얼굴과 체형의 성별
		StyleService.SetGender(player, (...))
		return
	elseif action == "StyleFace" then -- 눈의 모양과 눈동자 색
		StyleService.SetFace(player, (...))
		return
	elseif action == "StyleMouth" then -- 입 모양
		StyleService.SetMouth(player, (...))
		return
	elseif action == "StyleHair" then -- 무료 헤어의 모양과 색
		StyleService.SetHair(player, (...))
		return
	elseif action == "StyleOn" then
		StyleService.SetOn(player, (...))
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
	elseif action == "StartMission" and phase ~= "Over" and not player:GetAttribute("Downed") then
		TutorialService.ChooseStart(player, (...))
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
	elseif action == "SortBag" then
		sortBag(player)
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
	elseif action == "Split" then
		splitSlot(player, ...)
	elseif action == "Drop" then
		dropSlot(player, ...)
	elseif action == "Unequip" then
		if not TutorialService.IsWornKept(player, (...)) then
			unequip(player, ...)
		end
	elseif action == "TestEquip" then -- 테스트용: Studio 에서만
		testEquip(player, ...)
	elseif action == "TestGive" then -- 테스트용: Studio 에서만
		giveTestItem(player, ...)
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
	elseif action == "Fish" then
		FishingService.Click(player, ...)
	elseif action == "UseSkill" then
		local id, target = ...
		useSkill(player, id, nil, target) -- 스킬 Id 와 고른 동물만 받음
	elseif action == "StopCraft" then
		CraftService.Stop(player)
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
	ScurvyService.Reset(player)
	player:SetAttribute("HP", GameConfig.Health.Max)
	player:SetAttribute("HPDraining", false)
	player:SetAttribute("Warmth", Survival.Max)
	player:SetAttribute("Hunger", Survival.Max)
	player:SetAttribute("Starving", false)
	player:SetAttribute("HungerLoss", 0)
	player:SetAttribute("RawMeatWarned", nil)
	FoodEffects.Clear(player)
	local isSkipped = TutorialService.IsSkipped() -- 시작 물건 없이 기본 옷(SkipClothes), 재료(SkipBundles)와 임무에서 얻는 것만 가지고 시작
	local startAlways = if isSkipped then {} else GameConfig.Gear.StartAlways
	local bagSlots = GameConfig.Inventory.Slots
	for _, id in startAlways do
		bagSlots += Inventory.Items[id].BagSlots or 0 -- 작은 가방을 차고 시작하면 그만큼 넓음
	end
	Inventory.Setup(player, bagSlots) -- 가방 비우기. 배운 고급요리는 스킬처럼 남음
	for _, slot in EquipmentSlots do
		player:SetAttribute("Equip_" .. slot.Id, "") -- 모두 비운 뒤
	end
	-- 기본 옷: 옷 칸마다 시작 등급의 옷 3종 중 하나를 새것으로 입음 (등은 비어 있음)
	local isTutorial = TutorialService.IsNew(player, nights) -- 임무를 하는 사람은 도구와 재료를 임무에서 얻음
	local tutorialStart = GameConfig.Tutorial.Start
	local startTier = if isSkipped then 1 else getStartTier()
	for _, slot in EquipmentSlots do
		if isSkipped and not table.find(GameConfig.Tutorial.SkipClothes, slot.Id) then
			continue -- 건너뛸 때는 기본 옷 몇 가지만
		elseif not isSkipped and isTutorial and table.find(tutorialStart.NoClothes, slot.Id) then
			continue -- 임무의 내 여행가방에 들어 있음
		end
		local choices = {}
		for id, item in Inventory.Items do
			if item.Tier == startTier and not item.IsGear and not item.Quality and not item.LegendHide and item.Slots and table.find(item.Slots, slot.Id) then
				table.insert(choices, id)
			end
		end
		if #choices > 0 then
			local id = choices[math.random(#choices)]
			Inventory.SetEquipped(player, slot.Id, id, Inventory.Items[id].Durability)
		end
	end
	for slotId, id in startAlways do
		Inventory.SetEquipped(player, slotId, id, Inventory.Items[id].Durability or 0) -- 허리 장비는 내구도가 없음
	end
	for slotId, id in if isTutorial or isSkipped then {} else GameConfig.Gear.Start do
		Inventory.SetEquipped(player, slotId, id, Inventory.Items[id].Durability) -- 기본 장비를 새것으로 장착
	end
	for id, count in if isSkipped then {} elseif isTutorial then tutorialStart.Items else GameConfig.Inventory.Start do
		Inventory.Add(player, id, count)
	end
	for _, bundle in if isSkipped then GameConfig.Tutorial.SkipBundles elseif isTutorial then {} else GameConfig.Inventory.StartBundles do
		for slot = 1, Inventory.GetCapacity(player) do
			if Inventory.Read(player, slot) == "" then
				Inventory.Write(player, slot, bundle[1], bundle[2])
				break
			end
		end
	end
	if isSkipped then
		TutorialService.GiveAll(player)
	end
	holdSlot(player, if isTutorial then "" else GameConfig.Gear.StartHeld)
	clearInjuries(player)
	setDowned(player, false)
	if isTutorial then
		TutorialService.Begin(player)
	end
	-- 첫날에 시작하는 사람에게는 추락 장면을 보여 줌 (숫자가 오르면 클라이언트의 OpeningUI 가 시작)
	if GameConfig.Opening.Enabled and (GameConfig.Opening.ShowInStudio or not RunService:IsStudio()) and nights == 0 then
		player:SetAttribute("OpeningNumber", (player:GetAttribute("OpeningNumber") or 0) + 1)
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
BuildService.SetBuiltHandler(TutorialService.OnBuilt, TutorialService.OnRemoved)

local wasEmpty = false -- 모두 나간 적이 있는지. 다음에 누가 들어오면 메인 루프가 이어서 할지 새 판을 할지 정함

local function onPlayerAdded(player: Player)
	SkillService.Setup(player) -- 스킬은 새 판이 시작돼도 유지
	resetPlayer(player)
	local isBack = RejoinService.Restore(player)
	if isBack then -- 이번 판에 있다가 나갔던 사람
		player:SetAttribute("OpeningNumber", 0) -- 추락 장면은 처음에만
		notify(player, "👋 다시 돌아왔어요! 나가기 전 상태로 이어서 해요.", "#86EFAC")
	elseif phase ~= "Over" and not wasEmpty and not TutorialService.IsSkipped() and getStartTier() > GameConfig.Clothing.StartTier then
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

-- 집의 난로: 남은 시간(초). 나무토막을 한 번에 하나씩 넣음
local function resetStoves()
	for index = 1, HouseBuilder.GetCount() do
		stoveSeconds[index] = 0
		HouseBuilder.SetStove(index, 0)
		HouseBuilder.SetKept(index, 0)
		HouseBuilder.SetCoal(index, 0)
	end
end

function onFeedStove(player: Player, index: number, fuelId: string)
	if phase == "Over" or player:GetAttribute("Downed") then
		return
	end
	local fuel = GameConfig.Fuels[fuelId]
	if Inventory.Count(player, fuelId) <= 0 then
		notify(player, string.format("%s 넣을 %s이 없어요. %s 모아 오세요!", fuel.Icon, fuel.Name, fuel.Where), "#FCA5A5")
		return
	end
	local isLit = stoveSeconds[index] > 0
	local seconds = (if isLit then stoveSeconds[index] else HouseBuilder.GetKept(index)) + GameConfig.Houses.StoveSecondsPerWood * fuel.Burn
	if seconds > GameConfig.Houses.StoveMaxSeconds then
		notify(player, "🔥 난로에 땔감이 충분해요!", "#FDBA74")
		return
	end
	Inventory.Remove(player, fuelId, 1)
	if fuelId == "Coal" then
		HouseBuilder.SetCoal(index, math.min(seconds, HouseBuilder.GetCoal(index) + GameConfig.Houses.StoveSecondsPerWood * fuel.Burn))
	end
	if not isLit then -- 꺼진 난로는 땔감만 채워지고, 불피우기(useSkill)로 피워야 탐
		HouseBuilder.SetKept(index, seconds)
		notify(player, string.format("%s 꺼진 난로에 %s을 넣었어요! 이제 불을 피우세요.", fuel.Icon, fuel.Name), "#FDBA74")
		return
	end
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
	OnTableGone = WorldBuilder.DropFromTable,
})
require(ServerScriptService:WaitForChild("LooseItems")).Setup(function(item: any, count: number, position: Vector3, facing: CFrame?)
	placeBundle(item, count, position, item.Durability, nil, facing)
end)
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
	showPicked(player, kind, count)
	StaminaService.Spend(player, GameConfig.Stamina.Gather)
	local item = Inventory.Items[kind]
	notify(player, string.format("%s %s %d개를 거뒀어요!", item.Icon, item.Name, count), "#86EFAC")
	return true
end, onGather)
GraniteService.Load() -- 맵 에디터로 놓은 화강암 덩어리
for _, container in FacilityService.Load(onOpenContainer) do -- 맵 에디터로 놓은 야외시설. 열 수 있는 것은 보관함에 더함
	containers[container] = true
end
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
		stoveSeconds[index] = 0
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
		player:SetAttribute("Aiming", false)
	end
	if player:GetAttribute("Downed") then
		-- 기절: 남은 시간을 안내에 보여 주고, 시간이 지나면 마지막으로 잔 곳에서 깨어남
		local left = (player:GetAttribute("DownUntil") or 0) - workspace:GetServerTimeNow()
		local prompt = root:FindFirstChild("CprPrompt") :: ProximityPrompt?
		if left > 0 then
			if prompt then
				prompt.ObjectText = string.format("%s (%d초 남음)", player.DisplayName, math.ceil(left))
			end
		elseif GameConfig.Knockout.WakeAtBed then
			if prompt then
				prompt.Enabled = false
			end
			task.spawn(wakeAtBed, player)
		elseif player:GetAttribute("DownUntil") > 0 then
			player:SetAttribute("DownUntil", 0)
			if prompt then
				prompt.Enabled = false
			end
			notify(nil, string.format("🕯️ %s님은 너무 늦어서 이번 판에는 깨어날 수 없어요.", player.DisplayName), "#CBD5E1")
		end
		return
	end

	StaminaService.Update(player, root, BuildService.IsBuilding(player), (player:GetAttribute("CraftName") or "") ~= "", dt)

	local houseIndex, houseWarmth = HouseBuilder.GetHouseAt(root.Position)
	local room = BuildService.GetRoom(root.Position) -- 플레이어가 지은 방
	local homeWarmth = CoastBuilder.GetWarmthAt(root.Position) -- 해변의 주거용 컨테이너
	houseWarmth = math.max(houseWarmth, room.Warmth, homeWarmth or 0)
	-- 불이 초당 올려 주는 체온: 닿는 불 가운데 가장 센 것. 석탄이 타는 불은 GameConfig.Fuels 의 Heat 배
	local stoveHeat = if houseIndex == nil or stoveSeconds[houseIndex] <= 0 then 0 elseif HouseBuilder.GetCoal(houseIndex) > 0 then GameConfig.Fuels.Coal.Heat else 1
	local fireGain = math.max(CampBuilder.GetHeat(root.Position) * GameConfig.Camp.Fire.HeatGain, math.max(room.Heat, stoveHeat) * GameConfig.Houses.StoveHeatGain)
	local heated = fireGain > 0 -- 집은 난로가 탈 때만 체온이 오름
	-- 온천: 불이 없어도 따뜻하지만 옷이 젖어 방한이 줄고, 오래 있으면 포만감이 빨리 줄어듦
	local nearSpring = SpringService.IsNear(root.Position)
	local dampScale, dizzyScale = SpringService.Update(player, nearSpring, heated, dt)
	heated = heated or nearSpring
	local hunger = math.max(0, (player:GetAttribute("Hunger") or 0) - Survival.HungerLoss * dizzyScale * (if player:GetAttribute("Parasite") then GameConfig.Parasite.HungerScale else 1) * FoodEffects.Ease(player, "Hunger") * dt)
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
	wearByWind(player, wind, dt)

	local change
	if heated then
		change = if nearSpring then GameConfig.Springs.HeatGain else fireGain
	elseif feels >= coldLimit then -- 옷이 추위를 이김
		change = math.min(Survival.WarmthGainMax, (feels - coldLimit) * Survival.WarmthGainPerDegree)
	else
		change = (feels - coldLimit) * Survival.WarmthLossPerDegree
		change *= if inCave then Survival.ShelterLossScale else 1
		change *= 1 - math.min(Survival.BodyHeatMax, friends * Survival.BodyHeatPerFriend)
		change *= if hunger <= 0 then Survival.StarvingScale else 1
		change *= FoodEffects.Ease(player, "Warmth")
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
	-- 괴혈병: HP 와 기력이 조금씩 줄어듦
	local scurvyHP, scurvyStamina = ScurvyService.GetLoss(player)
	local poisonHP, poisonStamina = SpoilService.GetLoss(player) -- 식중독도 같음
	loss += scurvyHP + poisonHP
	if scurvyStamina + poisonStamina > 0 then
		StaminaService.Drain(player, (scurvyStamina + poisonStamina) * dt)
	end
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
	player:SetAttribute("CaveDark", math.clamp(LandscapeBuilder.GetCaveDepth(root.Position) / GameConfig.Terrain.Cave.DarkDistance, 0, 1))
	player:SetAttribute("InCave", inCave) -- 건축 화면이 동굴 안이라 못 짓는다고 미리 알려 줌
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
	notify(nil, string.format("⚠️ %s 뒤 밤이 와요! 나무토막을 챙기고 따뜻한 곳을 찾으세요.", time), "#FDBA74")
end

local function startDay()
	nightWarnings = 0
	setPhase("Day", GameConfig.Time.DaySeconds)
	WorldBuilder.ScatterResources(#Players:GetPlayers(), onGather, pickFood)
	if nights % GameConfig.Coal.RegrowDays == 0 then -- 새 판과 그 뒤 일주일마다
		WorldBuilder.FillCoal(onGather)
	end
	AnimalService.Refill()
	FieldService.NewDay()
	if PropService.NewDay() > 0 then
		notify(nil, "🪢 건조대에 걸어 둔 것이 다 말랐어요!", "#86EFAC")
	end
end

local function startNight()
	setPhase("Night", GameConfig.Time.NightSeconds)
	notify(nil, "🌙 밤이 왔어요. 새벽으로 갈수록 추워져요. 불이 꺼지지 않게 지키세요!", "#A5B4FC")
end

local function startRun()
	nights = 0
	RecordService.Reset()
	RejoinService.Clear()
	WeatherService.Reset()
	WorldBuilder.ResetTrees()
	GraniteService.Reset()
	FacilityService.Reset() -- 깨진 수정 광석을 되살림
	AnimalService.Clear()
	CampBuilder.Clear()
	BuildService.Clear()
	WorldBuilder.ScatterBranches(onGather)
	CoastBuilder.ResetCannery(onGather)
	FieldService.Reset()
	FishingService.Clear()
	fishedChests:ClearAllChildren()
	legendChests:ClearAllChildren()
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
	for _, player in Players:GetPlayers() do
		local size, best, isRecord = RecordService.GetResult(player)
		GameEvent:FireClient(player, "RunOver", { Nights = nights, Size = size, Best = best, IsRecord = isRecord })
	end
end

-- 전원이 기절함: 살려 줄 사람이 없으므로 남은 시간을 줄여서 곧 각자 잔 곳에서 깨어나게 함
local function shortenDowned(members: { Player })
	local soon = workspace:GetServerTimeNow() + GameConfig.Knockout.WipeSeconds
	local isNew = false
	for _, player in members do
		if (player:GetAttribute("DownUntil") or 0) > soon then
			player:SetAttribute("DownUntil", soon)
			isNew = true
		end
	end
	if isNew then
		notify(nil, "😵 모두 쓰러졌어요! 잠시 뒤 마지막으로 잔 곳에서 깨어나요.", "#FCA5A5")
	end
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
workspace:SetAttribute("ThrowRange", GameConfig.Throwing.Range) -- 겨누는 표시(ThrowAim)가 봄
workspace:SetAttribute("WakeAtBed", GameConfig.Knockout.WakeAtBed) -- 기절한 동안의 안내(SurvivalHUD)가 봄
workspace:SetAttribute("OpeningSeconds", GameConfig.Opening.MessageSeconds)
workspace:SetAttribute("OpeningFade", GameConfig.Opening.FadeSeconds)
WeatherService.Reset()
WorldBuilder.ScatterBranches(onGather) -- 첫 판 (다음 판부터는 startRun 에서)
GraniteService.Reset() -- 화강암 덩어리도 첫 판부터 놓음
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

	RecordService.Join(members) -- 이번 판에 함께한 사람 (랭킹의 인원)
	if phase == "Over" then
		if now - phaseStart >= phaseLength then
			startRun()
		end
	else
		SpoilService.Step(dt)
		local before = WeatherService.Get()
		local newWeather = WeatherService.Step(nights)
		if newWeather then
			announceWeather(newWeather, before)
		end
		for index, seconds in stoveSeconds do
			stoveSeconds[index] = math.max(0, seconds - dt)
			if seconds > 0 and HouseBuilder.GetCoal(index) > 0 then
				HouseBuilder.SetCoal(index, math.min(HouseBuilder.GetCoal(index) - dt, stoveSeconds[index])) -- 석탄부터 탐
			end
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
		if allDowned and GameConfig.Knockout.WakeAtBed then
			shortenDowned(members)
			if RecordService.Close() then
				notify(nil, string.format("🏆 이번 판의 랭킹 기록은 %d밤까지예요. 이제부터의 밤은 랭킹에 오르지 않아요.", nights), "#FDE68A")
			end
		end
		if allDowned and not GameConfig.Knockout.WakeAtBed then
			endRun()
		elseif now - phaseStart >= phaseLength then
			if phase == "Day" then
				startNight()
			else
				nights += 1
				RecordService.Survive(nights, members) -- 기록 저장 (첫 전멸까지만)
				startDay()
				notify(nil, string.format("🌅 %d번째 밤을 버텼어요! 하지만 더 추워집니다.", nights), "#FDE68A")
			end
		end
	end

	updateSky()
	workspace:SetAttribute("Temperature", getTemperature())
	workspace:SetAttribute("NightsSurvived", nights)
end
