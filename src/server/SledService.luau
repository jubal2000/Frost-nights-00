-- ServerScriptService -> SledService (ModuleScript)
-- 로컬 파일: src/server/SledService.luau
--
-- 제작으로 만드는 썰매. 네 칸에 아이템이나 떼어 온 가구를 싣고, 사람이 뒤에 끌고 다님
--   V 로 열기 (끄는 중에 앞에 있는 것을 E 로 줍는 것과 겹치지 않게), Q 로 끌기, 다시 Q 로 놓기. 기절하거나 캐릭터가 사라져도 그 자리에 놓임. 새 판이 시작되면 사라짐
--   Workspace.Sleds 안의 Model. 속성 Puller = 끄는 사람의 UserId (아니면 0). 플레이어 속성 Pulling = 끄는 중인지
--   끄는 동안에는 Base 파트를 사람 몸통에 용접해 두고, 따라오는 모습은 클라이언트의 SledView 가 용접 위치를 바꿔서 그림

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ContainerBuilder = require(script.Parent:WaitForChild("ContainerBuilder"))
local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local PropService = require(script.Parent:WaitForChild("PropService"))
local ShapeKit = require(script.Parent:WaitForChild("ShapeKit"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))

local SledService = {}

local Config = GameConfig.Sled
local LOAD_SCALE = 0.44 -- 썰매 위에 보이는 가구의 크기
local LOAD_SPOTS = { Vector3.new(-1, 1.1, -1.5), Vector3.new(1, 1.1, -1.5), Vector3.new(-1, 1.1, 1.5), Vector3.new(1, 1.1, 1.5) } -- 칸마다 짐이 놓이는 자리

type Sled = {
	Model: Model,
	Base: BasePart,
	Prompt: ProximityPrompt,
	OpenPrompt: ProximityPrompt,
	Loads: { [number]: { Id: string, Object: Instance } },
	Puller: Player?,
	Position: Vector3, -- 끄는 동안 따라온 자리
	Rope: Attachment?, -- 사람 쪽 밧줄 끝
}

local folder = Instance.new("Folder")
folder.Name = "Sleds"
folder.Parent = workspace

local sleds: { [Model]: Sled } = {}
local pulling: { [Player]: Sled } = {}
local lastToggle: { [Player]: number } = {}

type Handlers = { OnOpen: (Player, Model) -> (), CanUse: (Player) -> boolean }
local handlers: Handlers
function SledService.Setup(newHandlers: Handlers)
	handlers = newHandlers
end

local function notify(player: Player, message: string, color: string)
	GameEvent:FireClient(player, "Notify", { Message = message, Color = color })
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function SledService.IsSled(model: Instance): boolean
	return sleds[model :: Model] ~= nil
end

-- 짐 -----------------------------------------------------------------------
-- 네 칸의 내용물을 썰매 위에 보여 줌. 가구는 작은 가구로, 나머지는 자루로
local function refreshLoads(sled: Sled)
	if not sleds[sled.Model] then
		return
	end
	for slot, spot in LOAD_SPOTS do
		local id = Inventory.Read(sled.Model, slot)
		local load = sled.Loads[slot]
		if (if load then load.Id else "") == id then
			continue
		end
		if load then
			load.Object:Destroy()
			sled.Loads[slot] = nil
		end
		if id == "" then
			continue
		end
		local frame = sled.Model:GetPivot() * CFrame.new(spot)
		local object: Instance
		if Inventory.Items[id].IsProp then
			object = PropService.Attach(id, sled.Base, frame, LOAD_SCALE, sled.Model)
		else
			local sack = ShapeKit.Blob(Vector3.new(1.5, 1.4, 1.5), frame * CFrame.new(0, 0.6, 0), Color3.fromRGB(168, 140, 98), Enum.Material.Fabric, sled.Model)
			PropService.Weld(sack, sled.Base)
			object = sack
		end
		sled.Loads[slot] = { Id = id, Object = object }
	end
end

-- 끄는 동안에는 썰매가 뒤에서 흔들려도 안내가 끊기지 않게 닿는 거리를 늘림
local OPEN_RANGE, PULL_RANGE, PULLING_RANGE = 7, 10, 16
local function setRange(sled: Sled, isPulling: boolean)
	sled.OpenPrompt.MaxActivationDistance = if isPulling then PULLING_RANGE else OPEN_RANGE
	sled.Prompt.MaxActivationDistance = if isPulling then PULLING_RANGE else PULL_RANGE
end

-- 끌기와 놓기 ----------------------------------------------------------------
-- 바닥에 맞춘 자세. look: 썰매 앞쪽
local function getPose(sled: Sled, position: Vector3, look: Vector3, height: number): CFrame
	local ignored: { Instance } = { sled.Model }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	local hit = workspace:Raycast(Vector3.new(position.X, height + 5, position.Z), Vector3.new(0, -30, 0), params)
	local up = if hit and hit.Normal.Y > 0.6 then hit.Normal else Vector3.yAxis
	local point = Vector3.new(position.X, if hit then hit.Position.Y else height - 3, position.Z)
	return CFrame.fromMatrix(point, look:Cross(up).Unit, up)
end

function SledService.Release(player: Player)
	local sled = pulling[player]
	if not sled then
		return
	end
	pulling[player] = nil
	lastToggle[player] = os.clock()
	player:SetAttribute("Pulling", false)
	sled.Puller = nil
	sled.Model:SetAttribute("Puller", 0)
	sled.Prompt.ActionText = "끌기"
	setRange(sled, false)
	if sled.Rope then
		sled.Rope:Destroy()
		sled.Rope = nil
	end
	local weld = sled.Base:FindFirstChild("PullWeld")
	if weld then
		weld:Destroy()
	end
	sled.Base.Anchored = true
	sled.Base.CanCollide, sled.Base.CanQuery = true, true
	local root = getRoot(player)
	local target = if root then root.Position else sled.Position + Vector3.new(0, 3, -1)
	local look = (target - sled.Position) * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
	sled.Model:PivotTo(getPose(sled, sled.Position, look, target.Y))
end

local function pull(player: Player, sled: Sled)
	local root = getRoot(player)
	if not root or not handlers.CanUse(player) or os.clock() - (lastToggle[player] or 0) < 0.4 then
		return
	elseif sled.Puller == player then
		SledService.Release(player)
		return
	elseif sled.Puller then
		notify(player, string.format("🛷 %s님이 끌고 있어요!", sled.Puller.DisplayName), "#CBD5E1")
		return
	elseif pulling[player] then
		notify(player, "🛷 썰매는 한 번에 하나만 끌 수 있어요!", "#FCA5A5")
		return
	end
	lastToggle[player] = os.clock()
	pulling[player] = sled
	sled.Puller = player
	sled.Position = sled.Model:GetPivot().Position
	sled.Prompt.ActionText = "놓기"
	setRange(sled, true)

	local base = sled.Base
	base.CanCollide, base.CanQuery = false, false -- 끄는 사람이 걸리지 않게
	local weld = Instance.new("Weld")
	weld.Name = "PullWeld"
	weld.Part0, weld.Part1 = root, base
	weld.C0 = root.CFrame:ToObjectSpace(base.CFrame)
	weld.Parent = base
	base.Anchored = false

	local rope = Instance.new("Attachment") -- 허리 뒤에 묶은 밧줄
	rope.Name = "SledRope"
	rope.Position = Vector3.new(0, -0.4, 0.5)
	rope.Parent = root
	sled.Rope = rope
	for _, beam in base:GetChildren() do
		if beam:IsA("Beam") then
			beam.Attachment1 = rope
		end
	end
	sled.Model:SetAttribute("Puller", player.UserId)
	player:SetAttribute("Pulling", true)
end

-- 따라오는 자리: 밧줄 길이보다 멀어지면 그만큼 끌려옴 (클라이언트의 SledView 와 같은 계산)
RunService.Heartbeat:Connect(function()
	for player, sled in pulling do
		local root = getRoot(player)
		if root then
			local offset = (sled.Position - root.Position) * Vector3.new(1, 0, 1)
			if offset.Magnitude > Config.RopeLength then
				local spot = root.Position + offset.Unit * Config.RopeLength
				sled.Position = Vector3.new(spot.X, sled.Position.Y, spot.Z)
			end
		end
	end
end)

-- 만들기와 치우기 --------------------------------------------------------------
function SledService.CanCreate(): boolean
	local count = 0
	for _ in sleds do
		count += 1
	end
	return count < Config.Max
end

-- 플레이어 앞 바닥에 새 썰매를 놓음
function SledService.Create(player: Player)
	local root = getRoot(player)
	if not root then
		return
	end
	local model = ContainerBuilder.Create("Sled", PropService.FindPlace(root.CFrame), folder, handlers.OnOpen)
	local base = model:FindFirstChild("Base") :: BasePart
	base.PivotOffset = base.CFrame:ToObjectSpace(model:GetPivot()) -- 파트가 움직이면 모델의 기준점도 함께 움직이게
	model.PrimaryPart = base
	base.Massless = true
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part ~= base then
			PropService.Weld(part, base)
		end
	end
	for _, side in { -1, 1 } do -- 양쪽 날 앞에 묶은 밧줄. 끌 때만 사람과 이어져 보임
		local point = Instance.new("Attachment")
		point.Position = Vector3.new(side * 1.5, 0, -base.Size.Z / 2)
		point.Parent = base
		local beam = Instance.new("Beam")
		beam.Attachment0 = point
		beam.Width0, beam.Width1 = 0.14, 0.14
		beam.FaceCamera = true
		beam.Color = ColorSequence.new(Color3.fromRGB(150, 118, 76))
		beam.Transparency = NumberSequence.new(0)
		beam.LightInfluence = 1
		beam.Parent = base
	end
	local point = model:FindFirstChild("PromptPoint") :: BasePart
	local openPrompt = point:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt -- ContainerBuilder 가 붙인 "열기"
	openPrompt.KeyboardKeyCode = Enum.KeyCode.V
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom -- 안내는 클라이언트의 PromptBar 가 화면 아래에 그림
	prompt.ActionText = "끌기"
	prompt.ObjectText = "썰매"
	prompt.KeyboardKeyCode = Enum.KeyCode.Q
	prompt.MaxActivationDistance = PULL_RANGE
	prompt.RequiresLineOfSight = false
	prompt.Parent = point

	model:SetAttribute("Puller", 0)
	model:SetAttribute("RopeLength", Config.RopeLength)
	model:SetAttribute("PullingRange", PULLING_RANGE) -- 클라이언트의 PromptFacing 이 사용
	local sled: Sled = { Model = model, Base = base, Prompt = prompt, OpenPrompt = openPrompt, Loads = {}, Puller = nil, Position = base.Position, Rope = nil }
	sleds[model] = sled
	prompt.Triggered:Connect(function(who)
		pull(who, sled)
	end)
	model.AttributeChanged:Connect(function(attribute)
		if string.match(attribute, "^Slot%d") then
			refreshLoads(sled)
		end
	end)
end

-- 새 판: 모두 치움
function SledService.Clear()
	for player in table.clone(pulling) do
		SledService.Release(player)
	end
	table.clear(sleds)
	folder:ClearAllChildren()
end

local function watch(player: Player)
	player.CharacterRemoving:Connect(function()
		SledService.Release(player)
	end)
end
Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	watch(player)
end
Players.PlayerRemoving:Connect(function(player)
	SledService.Release(player)
	lastToggle[player] = nil
end)

return SledService
