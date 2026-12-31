-- ServerScriptService -> StaminaService (ModuleScript)
-- 로컬 파일: src/server/StaminaService.luau
--
-- 기력과 휴식. 기력(100 ~ 0)은 가득 찬 채로 시작해 걷고 일할수록 줄고, 쉬는 동안 다시 참
--   침대: E 키로 누움 / 타고 있는 모닥불·난로: 불 메뉴의 "앉아서 쉬기" (회복 속도는 침대와 같음)
--   침대에 누워 있는 동안에는 등급만큼 체감온도가 오름 (아이템의 BedWarmth. GetBedWarmth 를 MainGameServer 가 체온 계산에 더함)
--   의자: E 키로 앉음 (회복 속도는 침대의 4분의 1)
--   움직이거나, 다른 일을 하거나, 다치거나, 불이 꺼지면 일어남. 움직이려 한 것은 클라이언트의 RestControl 이 알려 줌
--   기력이 SlowBelow 아래로 내려가면 바닥날 때까지 이동 속도가 점점 느려짐 (GetSpeedScale 을 MainGameServer 가 속도에 곱함)
--   플레이어 속성: Stamina(기력), StaminaSlow(지쳐서 느려진 정도 %, 아니면 0), Resting(쉬는 중이면 "Bed", "Chair", "Fire", 아니면 "")
--   침대에 누우면 그 옆이 플레이어 속성 SleepSpot(CFrame)이 됨. 기절해서 살아나지 못하면 여기서 깨어남 (MainGameServer 의 wakeAtBed)
--   배고픔 상태(속성 Starving)면 기력이 두 배로 줄고, 쉴 때는 절반만 참
--   설정은 GameConfig.Stamina

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local FoodEffects = require(ReplicatedStorage:WaitForChild("FoodEffects"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local Config = GameConfig.Stamina

local StaminaService = {}

type Rest = {
	Kind: string, -- "Bed", "Chair", "Fire"
	Source: Instance, -- 누운 침대, 앉은 의자, 곁의 불
	Root: BasePart,
	Humanoid: Humanoid,
	From: CFrame, -- 쉬기 전에 서 있던 자리. 일어나면 여기로 돌아감
}
local RECOVER_SCALE = { Bed = 1, Chair = Config.ChairScale, Fire = Config.FireScale } -- 침대에 견준 회복 속도
local NEW_BED = 10 -- 전에 누운 곳에서 이만큼(스터드) 떨어졌으면 깨어날 곳이 바뀌었다고 알림
local rests: { [Player]: Rest } = {}
local lastSpots: { [Player]: Vector3 } = {} -- 지난 계산 때의 위치 (걸었는지 보려고)

-- MainGameServer 가 시작할 때 넣어 주는 것
--   CanRest: 지금 쉴 수 있는지, EmptyHands: 손에 든 장비와 끌던 썰매를 놓기
type Handlers = { CanRest: (Player) -> boolean, EmptyHands: (Player) -> () }
local handlers: Handlers
function StaminaService.Setup(newHandlers: Handlers)
	handlers = newHandlers
end

local function notify(player: Player, message: string, color: string)
	GameEvent:FireClient(player, "Notify", { Message = message, Color = color })
end

-- 지금 기력. 아직 정해지지 않았으면 가득 찬 것으로 봄
local function getStamina(player: Player): number
	return player:GetAttribute("Stamina") or Config.Max
end

local function change(player: Player, amount: number)
	player:SetAttribute("Stamina", math.clamp(getStamina(player) + amount, 0, Config.Max))
end

-- 배고픔 상태인지 (MainGameServer 가 생존 계산 때 정함)
local function isStarving(player: Player): boolean
	return player:GetAttribute("Starving") == true
end

-- 활동해서 기력을 씀. 배고프면 더 많이, 기력 요리를 먹었으면 덜 줄어듦
function StaminaService.Spend(player: Player, amount: number)
	change(player, -amount * (if isStarving(player) then Config.StarvingCost else 1) * FoodEffects.Ease(player, "Stamina"))
end

-- 나무·궤짝·화강암·얼음을 제대로 쳤을 때. 휘두를 때 이미 Swing 만큼 썼으므로 LaborScale 배가 되게 나머지만 더 씀
function StaminaService.SpendLabor(player: Player)
	StaminaService.Spend(player, Config.Swing * (Config.LaborScale - 1))
end

-- 병(괴혈병)으로 줄어듦. 배고픔과 요리의 효과를 받지 않고 정한 만큼만
function StaminaService.Drain(player: Player, amount: number)
	change(player, -amount)
end

-- 피로회복제처럼 한 번에 회복함. 이미 가득 차 있으면 false (배고픔의 영향은 받지 않음)
function StaminaService.Restore(player: Player, amount: number): boolean
	if getStamina(player) >= Config.Max then
		return false
	end
	change(player, amount)
	return true
end

-- 지친 만큼의 이동 속도 배율 (1 = 그대로). 화면에 보여 줄 속성도 함께 맞춤
function StaminaService.GetSpeedScale(player: Player): number
	local ratio = math.clamp((Config.SlowBelow - getStamina(player)) / Config.SlowBelow, 0, 1) -- 0: 멀쩡함, 1: 기력이 바닥남
	local scale = 1 - ratio * (1 - Config.SlowestScale)
	player:SetAttribute("StaminaSlow", math.round((1 - scale) * 100))
	return scale
end

-- 누워 있는 침대 덕분에 오르는 체감온도 (도). 침대에 누워 있지 않으면 0
function StaminaService.GetBedWarmth(player: Player): number
	local rest = rests[player]
	return if rest and rest.Kind == "Bed" then rest.Source:GetAttribute("BedWarmth") or 0 else 0
end

-- 쉬던 자리를 비움. 앉아 있던 그네는 클라이언트의 SwingView 가 서서히 멈춤
local function forget(player: Player)
	local rest = rests[player]
	if rest then
		rest.Source:SetAttribute("Sitter", nil)
		rests[player] = nil
	end
end

-- 일어남. 쉬고 있지 않으면 아무 일도 없음
function StaminaService.Stop(player: Player)
	local rest = rests[player]
	if not rest then
		return
	end
	forget(player)
	player:SetAttribute("Resting", "")
	if rest.Root.Parent then
		rest.Root.CFrame = rest.From
		rest.Humanoid.PlatformStand = false
		rest.Root.Anchored = false
	end
end

-- 새 판: 기력을 가득 채움
function StaminaService.Reset(player: Player)
	StaminaService.Stop(player)
	player:SetAttribute("Stamina", Config.Max)
	player:SetAttribute("StaminaSlow", 0)
	player:SetAttribute("Resting", "")
	player:SetAttribute("SleepSpot", nil)
end

-- pose: 쉬는 동안 몸통이 있을 자리
local function start(player: Player, kind: string, source: Instance, root: BasePart, humanoid: Humanoid, pose: CFrame)
	handlers.EmptyHands(player)
	local _, turn = root.CFrame:ToOrientation()
	rests[player] = { Kind = kind, Source = source, Root = root, Humanoid = humanoid, From = CFrame.new(root.Position) * CFrame.Angles(0, turn, 0) }
	root.Anchored = true
	humanoid.PlatformStand = true -- 서 있는 동작을 멈춤
	root.CFrame = pose
	player:SetAttribute("Resting", kind)
	if kind == "Bed" and GameConfig.Knockout.WakeAtBed then
		local from = rests[player].From
		local last = player:GetAttribute("SleepSpot") :: CFrame?
		player:SetAttribute("SleepSpot", from)
		if not last or (last.Position - from.Position).Magnitude > NEW_BED then
			notify(player, "🛏️ 이제 쓰러지면 이 침대 옆에서 깨어나요.", "#86EFAC")
		end
	end
	if kind == "Chair" then
		source:SetAttribute("Sitter", player.UserId) -- 그네를 흔들 때 씀
	end
end

-- 쉴 수 있으면 몸통과 Humanoid 를 돌려줌
local function getReady(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or rests[player] or not handlers.CanRest(player) then
		return nil, nil
	elseif (player:GetAttribute("Carrying") or "") ~= "" then
		notify(player, "🙌 두 손에 든 것을 먼저 내려놓으세요. (G 키)", "#FCA5A5")
		return nil, nil
	end
	return root, humanoid
end

-- 침대와 의자에 쉬는 안내(E)를 붙임. pose: 쉬는 동안 몸통이 있을 자리
local function addSpot(part: BasePart, kind: string, name: string, action: string, busy: string, pose: CFrame)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom -- 안내는 클라이언트의 PromptBar 가 화면 아래에 그림
	prompt.ActionText = action
	prompt.ObjectText = name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	local offset = part.CFrame:ToObjectSpace(pose) -- 맵 에디터로 건물을 옮겨도 자리가 맞게
	part:SetAttribute("Pose", offset)
	prompt.Triggered:Connect(function(player)
		if rests[player] then
			StaminaService.Stop(player) -- 쉬는 채로 다시 누르면 일어남
			return
		end
		for _, rest in rests do
			if rest.Source == part then
				notify(player, busy, "#CBD5E1")
				return
			end
		end
		local root, humanoid = getReady(player)
		if root and humanoid then
			start(player, kind, part, root, humanoid, part.CFrame * offset)
		end
	end)
	prompt.Parent = part
end

-- 누울 수 있는 침대로 만듦. top 은 매트 윗면의 가운데 (+Z 쪽이 베개), id 는 침대 아이템의 Id (등급)
function StaminaService.AddBed(part: BasePart, top: CFrame, id: string)
	local item = Inventory.Items[id]
	part:SetAttribute("BedWarmth", item.BedWarmth)
	addSpot(part, "Bed", item.Name, "누워서 쉬기", "🛏️ 다른 사람이 쉬고 있어요.", top * CFrame.new(0, 0.6, 0.2) * CFrame.Angles(math.pi / 2, 0, 0)) -- 하늘을 보고 누움
end

-- 앉을 수 있는 의자로 만듦. top 은 앉는 판 윗면의 가운데 (+Z 쪽이 등받이), name: 안내에 나오는 이름 (생략하면 의자)
function StaminaService.AddChair(part: BasePart, top: CFrame, name: string?)
	addSpot(part, "Chair", name or "의자", "앉아서 쉬기", "🪑 다른 사람이 앉아 있어요.", top * CFrame.new(0, 1.4, 0.05))
end

-- 타고 있는 불을 바라보고 그 자리에 앉음
function StaminaService.SitByFire(player: Player, source: PVInstance)
	local root, humanoid = getReady(player)
	if not root or not humanoid then
		return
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
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -8, 0), params)
	if not hit then
		return -- 뛰어오른 중이거나 발밑에 바닥이 없음
	end
	local center = Vector3.new(root.Position.X, hit.Position.Y + 1.4, root.Position.Z)
	local toFire = (source:GetPivot().Position - center) * Vector3.new(1, 0, 1)
	local look = if toFire.Magnitude > 0.5 then toFire else root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.01 then
		look = Vector3.zAxis
	end
	start(player, "Fire", source, root, humanoid, CFrame.lookAt(center, center + look))
end

-- 깨어 있는 플레이어마다 생존 계산 때 부름. isBuilding: 짓거나 철거하는 중인지(힘든 노동), isCrafting: 만드는 중인지
function StaminaService.Update(player: Player, root: BasePart, isBuilding: boolean, isCrafting: boolean, dt: number)
	local rest = rests[player]
	if rest and (not rest.Source:IsDescendantOf(workspace) or (rest.Kind == "Fire" and rest.Source:GetAttribute("Lit") ~= true)) then
		if rest.Kind == "Fire" then
			notify(player, "💨 불이 꺼져서 일어났어요.", "#CBD5E1")
		end
		StaminaService.Stop(player)
		rest = nil
	end
	if rest then
		lastSpots[player] = nil
		local before = getStamina(player)
		change(player, Config.BedRecover * RECOVER_SCALE[rest.Kind] * (if isStarving(player) then Config.StarvingRecover else 1) * dt)
		if before < Config.Max and getStamina(player) >= Config.Max then
			notify(player, "😌 푹 쉬어서 기력이 가득 찼어요!", "#86EFAC")
		end
		return
	end

	local cost = if isBuilding then Config.WorkPerSecond * Config.LaborScale elseif isCrafting then Config.WorkPerSecond else 0
	if player:GetAttribute("Aiming") then -- 총이나 활을 겨누고 있음 (MainGameServer 의 setAiming)
		cost += Config.AimPerSecond
	end
	local last = lastSpots[player]
	lastSpots[player] = root.Position
	if last then
		local speed = ((root.Position - last) * Vector3.new(1, 0, 1)).Magnitude / dt
		if speed > 2 and speed < 60 then -- 너무 빠르면 걸은 것이 아니라 자리를 옮긴 것(리스폰)
			local isHauling = player:GetAttribute("Pulling") or (player:GetAttribute("Carrying") or "") ~= ""
			cost += Config.MovePerSecond * (if isHauling then Config.HaulScale else 1)
		end
	end
	if cost > 0 then
		StaminaService.Spend(player, cost * dt)
	end
end

-- 리스폰하거나 나가면 잊음
local function watch(player: Player)
	player.CharacterRemoving:Connect(function()
		forget(player)
		lastSpots[player] = nil
		player:SetAttribute("Resting", "")
	end)
end
Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	watch(player)
end
Players.PlayerRemoving:Connect(function(player)
	forget(player)
	lastSpots[player] = nil
end)

return StaminaService
