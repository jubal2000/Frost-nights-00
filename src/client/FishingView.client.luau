-- StarterPlayer -> StarterPlayerScripts -> FishingView (LocalScript)
-- 로컬 파일: src/client/FishingView.client.luau
--
-- 낚시 화면 (표시와 요청만. 입질과 낚았는지는 서버의 FishingService 가 판단)
--   낚싯대를 들고 클릭(터치)하면 가리킨 곳을 "Fish" 로 보냄. 던지기와 당기기는 서버가 상태를 보고 정함
--   플레이어 속성 Fishing·FishSpot 을 보고 모두의 낚싯줄과 찌를 그림. 입질이 오면 찌가 잠기고 물이 튐
--   내 찌 위에는 안내가 나옴 (입질이 오면 "지금 클릭!")

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local FireTarget = require(script.Parent:WaitForChild("FireTarget"))

local FLY_SECONDS = 0.7 -- 찌가 날아가는 시간
local CAST_DELAY = 0.4 -- 낚싯대를 휘둘러 찌가 떠나는 순간까지
local WHITE, RED = Color3.fromRGB(245, 245, 240), Color3.fromRGB(214, 48, 44)
local WATER = Color3.fromRGB(214, 234, 246)
local ICE = Color3.fromRGB(226, 240, 250)
local TEXTS = {
	Wait = { "🎣 입질을 기다리는 중", Color3.fromRGB(203, 213, 225) },
	Bite = { "❗ 지금 클릭!", Color3.fromRGB(253, 224, 71) },
}

-- =========================================================================
-- 클릭
-- =========================================================================
-- 마우스가 가리키는 곳. 바닷가의 보이지 않는 벽과 캐릭터는 지나치고, 물 표면에는 맞음
local function getAim(): Vector3
	local ignored: { Instance } = {}
	local world = workspace:FindFirstChild("FrostWorld")
	local wall = world and world:FindFirstChild("SeaWall")
	if wall then
		table.insert(ignored, wall)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignored, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	local ray = (workspace.CurrentCamera :: Camera):ScreenPointToRay(mouse.X, mouse.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	return if hit then hit.Position else ray.Origin + ray.Direction * 1000
end

local function watchTool(tool: Instance)
	if tool:IsA("Tool") and Inventory.GetKind(tool.Name) == "FishingRod" then
		tool.Activated:Connect(function()
			if (player:GetAttribute("Fishing") or "") == "" and FireTarget.GetUnderMouse() then
				return -- 모닥불이나 난로를 누르면 던지지 않고 메뉴(FireMenu)만 나옴
			end
			PlayerAction:FireServer("Fish", getAim())
		end)
	end
end
local function watchCharacter(character: Model)
	character.ChildAdded:Connect(watchTool)
	for _, child in character:GetChildren() do
		watchTool(child)
	end
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	watchCharacter(player.Character)
end

-- =========================================================================
-- 낚싯줄과 찌
-- =========================================================================
local function makePart(shape: Enum.PartType, size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.CastShadow = false
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = workspace
	return part
end

-- 물방울이나 얼음 조각이 튐
local function splash(position: Vector3, color: Color3, count: number, speed: number)
	local point = makePart(Enum.PartType.Block, Vector3.one * 0.1, color)
	point.Transparency = 1
	point.Position = position
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new(0.45, 0.1)
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Lifetime = NumberRange.new(0.4, 0.8)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(40, 40)
	emitter.Acceleration = Vector3.new(0, -30, 0)
	emitter.Parent = point
	emitter:Emit(count)
	Debris:AddItem(point, 1.5)
end

local function playSplashSound(position: Vector3, volume: number)
	local point = makePart(Enum.PartType.Block, Vector3.one * 0.1, WHITE)
	point.Transparency = 1
	point.Position = position
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxasset://sounds/impact_water.mp3"
	sound.Volume = volume
	sound.PlaybackSpeed = 1.5
	sound.RollOffMaxDistance = 90
	sound.Parent = point
	sound:Play()
	Debris:AddItem(point, 3)
end

type View = {
	Bottom: Part, Top: Part, Line: Beam, Label: TextLabel?, Board: BillboardGui?,
	State: string, FlyAt: number?, From: Vector3, HasLanded: boolean, NextSplash: number,
}
local views: { [Player]: View } = {}

local function createView(owner: Player): View
	local bottom = makePart(Enum.PartType.Ball, Vector3.one * 0.6, RED)
	local top = makePart(Enum.PartType.Ball, Vector3.one * 0.42, WHITE)
	local knot = Instance.new("Attachment")
	knot.Position = Vector3.new(0, 0.2, 0)
	knot.Parent = top
	local line = Instance.new("Beam") -- 시작점(낚싯대 끝)은 그릴 때마다 찾음
	line.Attachment1 = knot
	line.Width0, line.Width1 = 0.05, 0.05
	line.FaceCamera = true
	line.Color = ColorSequence.new(WHITE)
	line.Transparency = NumberSequence.new(0.25)
	line.Parent = top

	local board, label = nil, nil
	if owner == player then
		board = Instance.new("BillboardGui")
		board.AlwaysOnTop = true
		board.Size = UDim2.fromOffset(240, 34)
		board.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
		board.Parent = bottom
		label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextStrokeTransparency = 0.3
		label.Parent = board
	end
	local view = { Bottom = bottom, Top = top, Line = line, Label = label, Board = board, State = "", FlyAt = nil, From = Vector3.zero, HasLanded = false, NextSplash = 0 }
	views[owner] = view
	return view
end

local function removeView(owner: Player)
	local view = views[owner]
	if view then
		views[owner] = nil
		view.Bottom:Destroy()
		view.Top:Destroy()
	end
end

-- 낚싯대 끝 (서버의 GearBuilder 가 만든 Muzzle)
local function getTip(owner: Player): Attachment?
	local tool = owner.Character and owner.Character:FindFirstChildOfClass("Tool")
	if not tool or Inventory.GetKind(tool.Name) ~= "FishingRod" then
		return nil
	end
	local handle = tool and tool:FindFirstChild("Handle")
	return handle and handle:FindFirstChild("Muzzle") :: Attachment?
end

local function draw(owner: Player, state: string, spot: Vector3)
	local now = os.clock()
	local view = views[owner] or createView(owner)
	local tip = getTip(owner)
	if state ~= view.State then
		if state == "Wait" and not view.FlyAt then
			view.FlyAt = now + CAST_DELAY
		elseif state == "Bite" then
			splash(spot, WATER, 26, 12)
			playSplashSound(spot, if owner == player then 0.8 else 0.35)
			view.NextSplash = now + 0.35
		end
		view.State = state
		if view.Label then
			view.Label.Text, view.Label.TextColor3 = TEXTS[state][1], TEXTS[state][2]
			view.Label.TextSize = if state == "Bite" then 24 else 15
		end
	end

	local position = spot
	if view.FlyAt and not view.HasLanded then
		local from = if tip then tip.WorldPosition else spot + Vector3.new(0, 6, 0)
		if now < view.FlyAt then
			position = from -- 아직 낚싯대 끝에 매달려 있음
			view.From = from
		else
			local t = math.min(1, (now - view.FlyAt) / FLY_SECONDS)
			position = (if view.From == Vector3.zero then from else view.From):Lerp(spot, t) + Vector3.new(0, 16 * t * (1 - t), 0)
			if t >= 1 then
				view.HasLanded = true
				splash(spot, WATER, 12, 7)
				playSplashSound(spot, 0.25)
			end
		end
	elseif state == "Bite" then
		position = spot - Vector3.new(0, 0.3 + 0.35 * math.abs(math.sin(now * 11)), 0) -- 물속으로 끌려 들어감
		if now >= view.NextSplash then
			view.NextSplash = now + 0.35
			splash(spot, WATER, 10, 9)
		end
	else
		position = spot + Vector3.new(0, 0.1 + 0.07 * math.sin(now * 2.2), 0)
	end

	local tilt = CFrame.Angles(math.sin(now * 1.7) * 0.12, 0, math.cos(now * 1.3) * 0.12)
	local frame = CFrame.new(position) * tilt
	view.Bottom.CFrame, view.Top.CFrame = frame, frame * CFrame.new(0, 0.3, 0)
	view.Line.Attachment0 = tip
	view.Line.Enabled = tip ~= nil
end

RunService.RenderStepped:Connect(function()
	for _, owner in Players:GetPlayers() do
		local state, spot = owner:GetAttribute("Fishing") or "", owner:GetAttribute("FishSpot")
		if TEXTS[state] and typeof(spot) == "Vector3" then
			draw(owner, state, spot)
		else
			removeView(owner)
		end
	end
end)
Players.PlayerRemoving:Connect(removeView)

-- 물고기 모양이 아닌 것들의 몸통 크기와 색. 여기에 없으면 보통 물고기 모양. HasTail: 꼬리지느러미가 있는지
local LOOKS = {
	Octopus = { Size = Vector3.new(1.3, 1.2, 1.7), Color = Color3.fromRGB(176, 78, 84), HasTail = false },
	Lobster = { Size = Vector3.new(0.8, 0.6, 2), Color = Color3.fromRGB(196, 58, 40), HasTail = true },
	Seaweed = { Size = Vector3.new(0.5, 0.2, 2.6), Color = Color3.fromRGB(62, 104, 58), HasTail = false },
	Eel = { Size = Vector3.new(0.45, 0.45, 3.6), Color = Color3.fromRGB(66, 70, 56), HasTail = false },
	FancyChest = { Size = Vector3.new(2.2, 1.2, 1.4), Color = Color3.fromRGB(150, 66, 196), HasTail = false },
	Chest = { Size = Vector3.new(2.2, 1.2, 1.4), Color = Color3.fromRGB(96, 70, 48), HasTail = false },
	Shrimp = { Size = Vector3.new(0.25, 0.3, 0.8), Color = Color3.fromRGB(222, 150, 124), HasTail = false },
	FancyShrimp = { Size = Vector3.new(0.45, 0.5, 1.3), Color = Color3.fromRGB(250, 196, 60), HasTail = true }, -- 고급 새우 (화려한 미끼가 됨)
	Yellowtail = { Size = Vector3.new(0.9, 1.4, 3.8), Color = Color3.fromRGB(96, 126, 150), HasTail = true },
	Tuna = { Size = Vector3.new(1.7, 2.2, 5.5), Color = Color3.fromRGB(44, 62, 96), HasTail = true },
	Marlin = { Size = Vector3.new(1.2, 1.7, 7.5), Color = Color3.fromRGB(36, 74, 138), HasTail = true },
	Carp = { Size = Vector3.new(0.9, 1.4, 3.2), Color = Color3.fromRGB(168, 132, 74), HasTail = true },
}

-- 낚은 것이 물에서 튀어 올라 낚은 사람에게 날아옴
local function showCatch(payload: any)
	local size = if payload.IsBig then 1.7 else 1
	local color = if payload.IsBig then Color3.fromRGB(124, 140, 120) else Color3.fromRGB(150, 176, 200)
	local look = LOOKS[payload.Id] or { Size = Vector3.new(0.45, 0.75, 2) * size, Color = color, HasTail = true }
	local body = makePart(Enum.PartType.Block, look.Size, look.Color)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = if payload.Id == "Chest" or payload.Id == "FancyChest" then Enum.MeshType.Brick else Enum.MeshType.Sphere
	mesh.Parent = body
	local tail = makePart(Enum.PartType.Wedge, Vector3.new(0.1, 0.7, 0.6) * size, look.Color)
	tail.Transparency = if look.HasTail then 0 else 1
	splash(payload.Position, WATER, 30, 14)
	playSplashSound(payload.Position, 0.6)
	local from, startedAt = payload.Position, os.clock()
	while true do
		local t = (os.clock() - startedAt) / 0.8
		local character = payload.Player and payload.Player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if t >= 1 or not root then
			break
		end
		local position = from:Lerp(root.Position, t) + Vector3.new(0, 22 * t * (1 - t), 0)
		local frame = CFrame.new(position) * CFrame.Angles(t * 9, t * 4, 0)
		body.CFrame = frame
		tail.CFrame = frame * CFrame.new(0, 0, look.Size.Z * 0.575)
		RunService.RenderStepped:Wait()
	end
	body:Destroy()
	tail:Destroy()
end

GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType ~= "Effect" then
		return
	end
	if payload.Kind == "Catch" then
		showCatch(payload)
	elseif payload.Kind == "Ice" then -- 도끼나 망치로 얼음을 침. 다 뚫리면 물도 튐
		splash(payload.Position, ICE, 16, 11)
		if payload.IsOpened then
			splash(payload.Position, WATER, 24, 12)
			playSplashSound(payload.Position, 0.6)
		end
	end
end)
