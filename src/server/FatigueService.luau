-- ServerScriptService -> FatigueService (ModuleScript)
-- 로컬 파일: src/server/FatigueService.luau
--
-- 피로도와 휴식. 피로도(0 ~ 100)는 걷고 일할수록 쌓이고, 쉬는 동안 줄어듦
--   침대: E 키로 누움 / 타고 있는 모닥불·난로: 불 메뉴의 "앉아서 쉬기" (회복 속도는 침대의 절반)
--   의자: E 키로 앉음 (회복 속도는 침대의 4분의 1)
--   움직이거나, 다른 일을 하거나, 다치거나, 불이 꺼지면 일어남. 움직이려 한 것은 클라이언트의 RestControl 이 알려 줌
--   피로도가 SlowFrom 을 넘으면 가득 찰 때까지 이동 속도가 점점 느려짐 (GetSpeedScale 을 MainGameServer 가 속도에 곱함)
--   플레이어 속성: Fatigue(피로도), FatigueSlow(피로해서 느려진 정도 %, 아니면 0), Resting(쉬는 중이면 "Bed", "Chair", "Fire", 아니면 "")
--   설정은 GameConfig.Fatigue

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local Config = GameConfig.Fatigue

local FatigueService = {}

type Rest = {
	Kind: string, -- "Bed", "Chair", "Fire"
	Source: Instance, -- 누운 침대, 앉은 의자, 곁의 불
	Root: BasePart,
	Humanoid: Humanoid,
	From: CFrame, -- 쉬기 전에 서 있던 자리. 일어나면 여기로 돌아감
}
local RECOVER_SCALE = { Bed = 1, Chair = Config.ChairScale, Fire = Config.FireScale } -- 침대에 견준 회복 속도
local rests: { [Player]: Rest } = {}
local lastSpots: { [Player]: Vector3 } = {} -- 지난 계산 때의 위치 (걸었는지 보려고)

-- MainGameServer 가 시작할 때 넣어 주는 것
--   CanRest: 지금 쉴 수 있는지, EmptyHands: 손에 든 장비와 끌던 썰매를 놓기
type Handlers = { CanRest: (Player) -> boolean, EmptyHands: (Player) -> () }
local handlers: Handlers
function FatigueService.Setup(newHandlers: Handlers)
	handlers = newHandlers
end

local function notify(player: Player, message: string, color: string)
	GameEvent:FireClient(player, "Notify", { Message = message, Color = color })
end

-- 활동해서 피로가 쌓임
function FatigueService.Add(player: Player, amount: number)
	player:SetAttribute("Fatigue", math.clamp((player:GetAttribute("Fatigue") or 0) + amount, 0, Config.Max))
end

-- 피로한 만큼의 이동 속도 배율 (1 = 그대로). 화면에 보여 줄 속성도 함께 맞춤
function FatigueService.GetSpeedScale(player: Player): number
	local ratio = math.clamp(((player:GetAttribute("Fatigue") or 0) - Config.SlowFrom) / (Config.Max - Config.SlowFrom), 0, 1)
	local scale = 1 - ratio * (1 - Config.SlowestScale)
	player:SetAttribute("FatigueSlow", math.round((1 - scale) * 100))
	return scale
end

-- 일어남. 쉬고 있지 않으면 아무 일도 없음
function FatigueService.Stop(player: Player)
	local rest = rests[player]
	if not rest then
		return
	end
	rests[player] = nil
	player:SetAttribute("Resting", "")
	if rest.Root.Parent then
		rest.Root.CFrame = rest.From
		rest.Humanoid.PlatformStand = false
		rest.Root.Anchored = false
	end
end

-- 새 판: 피로를 없앰
function FatigueService.Reset(player: Player)
	FatigueService.Stop(player)
	player:SetAttribute("Fatigue", 0)
	player:SetAttribute("FatigueSlow", 0)
	player:SetAttribute("Resting", "")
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
	prompt.Triggered:Connect(function(player)
		if rests[player] then
			FatigueService.Stop(player) -- 쉬는 채로 다시 누르면 일어남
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
			start(player, kind, part, root, humanoid, pose)
		end
	end)
	prompt.Parent = part
end

-- 누울 수 있는 침대로 만듦. top 은 매트 윗면의 가운데 (+Z 쪽이 베개)
function FatigueService.AddBed(part: BasePart, top: CFrame)
	addSpot(part, "Bed", "침대", "누워서 쉬기", "🛏️ 다른 사람이 쉬고 있어요.", top * CFrame.new(0, 0.6, 0.2) * CFrame.Angles(math.pi / 2, 0, 0)) -- 하늘을 보고 누움
end

-- 앉을 수 있는 의자로 만듦. top 은 앉는 판 윗면의 가운데 (+Z 쪽이 등받이)
function FatigueService.AddChair(part: BasePart, top: CFrame)
	addSpot(part, "Chair", "의자", "앉아서 쉬기", "🪑 다른 사람이 앉아 있어요.", top * CFrame.new(0, 1.4, 0.05))
end

-- 타고 있는 불을 바라보고 그 자리에 앉음
function FatigueService.SitByFire(player: Player, source: PVInstance)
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

-- 깨어 있는 플레이어마다 생존 계산 때 부름. isWorking: 짓거나 만드는 중인지
function FatigueService.Update(player: Player, root: BasePart, isWorking: boolean, dt: number)
	local rest = rests[player]
	if rest and (not rest.Source:IsDescendantOf(workspace) or (rest.Kind == "Fire" and rest.Source:GetAttribute("Lit") ~= true)) then
		if rest.Kind == "Fire" then
			notify(player, "💨 불이 꺼져서 일어났어요.", "#CBD5E1")
		end
		FatigueService.Stop(player)
		rest = nil
	end
	if rest then
		lastSpots[player] = nil
		local before = player:GetAttribute("Fatigue") or 0
		FatigueService.Add(player, -Config.BedRecover * RECOVER_SCALE[rest.Kind] * dt)
		if before > 0 and player:GetAttribute("Fatigue") <= 0 then
			notify(player, "😌 푹 쉬어서 피로가 모두 풀렸어요!", "#86EFAC")
		end
		return
	end

	local gain = if isWorking then Config.WorkPerSecond else 0
	local last = lastSpots[player]
	lastSpots[player] = root.Position
	if last then
		local speed = ((root.Position - last) * Vector3.new(1, 0, 1)).Magnitude / dt
		if speed > 2 and speed < 60 then -- 너무 빠르면 걸은 것이 아니라 자리를 옮긴 것(리스폰)
			local isHauling = player:GetAttribute("Pulling") or (player:GetAttribute("Carrying") or "") ~= ""
			gain += Config.MovePerSecond * (if isHauling then Config.HaulScale else 1)
		end
	end
	if gain > 0 then
		FatigueService.Add(player, gain * dt)
	end
end

-- 리스폰하거나 나가면 잊음
local function watch(player: Player)
	player.CharacterRemoving:Connect(function()
		rests[player] = nil
		lastSpots[player] = nil
		player:SetAttribute("Resting", "")
	end)
end
Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	watch(player)
end
Players.PlayerRemoving:Connect(function(player)
	rests[player] = nil
	lastSpots[player] = nil
end)

return FatigueService
