-- StarterPlayer -> StarterPlayerScripts -> AnimalView (LocalScript)
-- 로컬 파일: src/client/AnimalView.client.luau
--
-- 동물 그리기. 서버의 Workspace.Animals 에는 보이지 않는 Root 파트와 State 속성만 있음
--   여기서 몸을 만들어 Root 를 부드럽게 따라가게 하고, 걷기·달리기·위협·쓰러짐 동작을 매 프레임 계산
--   맞으면(GameEvent "Effect" 의 Struck) 몸이 하얗게 번쩍이며 움찔함
--   State: Idle(서 있음) / Walk / Run / Warn(위협) / Eat(먹는 중) / Dead

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local AnimalShapes = require(ReplicatedStorage:WaitForChild("AnimalShapes"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local folder = workspace:WaitForChild("Animals")

local MOVE_SECONDS = 0.22 -- 서버가 위치를 바꾸는 간격(0.2초)보다 조금 길게 잡아 끊기지 않게 함
local VIEW_DISTANCE = 450 -- 이보다 먼 동물은 움직임을 계산하지 않음
local GAITS = { -- 다리를 흔드는 빠르기와 각도
	Walk = { Speed = 8, Angle = math.rad(24) },
	Run = { Speed = 17, Angle = math.rad(44) },
}

local views: { [Model]: any } = {}

local function addAnimal(model: Instance)
	local shape = AnimalShapes[model.Name]
	local root = model:FindFirstChild("Root") :: BasePart?
	if not shape or not root or views[model] then
		return
	end
	local body = Instance.new("Model")
	body.Name = model.Name .. "View"
	local parts = {}
	for _, info in shape.Parts do
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.Size = info.Size
		part.Color = info.Color
		part.Material = Enum.Material.SmoothPlastic
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CFrame = root.CFrame * CFrame.new(info.Offset)
		part.Parent = body
		table.insert(parts, part)
	end

	-- 위협 중일 때 머리 위 경고
	local warning = Instance.new("BillboardGui")
	warning.Size = UDim2.fromOffset(44, 44)
	warning.StudsOffset = Vector3.new(0, shape.Height + 2, 0)
	warning.AlwaysOnTop = true
	warning.Enabled = false
	warning.Adornee = root
	warning.Parent = body
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.Text = "!"
	label.TextSize = 38
	label.TextColor3 = Color3.fromRGB(248, 90, 80)
	label.TextStrokeTransparency = 0
	label.Parent = warning

	body.Parent = workspace
	local link = Instance.new("ObjectValue") -- PromptDot 이 서버의 모델에서 그려진 몸을 찾을 때 사용
	link.Name = "BodyLink"
	link.Value = body
	link.Parent = root
	views[model] = {
		Root = root, Shape = shape, Body = body, Parts = parts, Warning = warning,
		From = root.CFrame, To = root.CFrame, MovedAt = 0, -- 지금 옮겨 가는 구간
		Phase = math.random() * 6, Swing = 0, Pitch = 0, Roll = 0,
		Jolt = 0, -- 맞은 충격 (1에서 0으로 줄어듦)
	}
end

local function removeAnimal(model: Instance)
	local view = views[model]
	if view then
		view.Body:Destroy()
		views[model] = nil
	end
end

local function getFrame(view: any, now: number): CFrame
	return view.From:Lerp(view.To, math.clamp((now - view.MovedAt) / MOVE_SECONDS, 0, 1))
end

local function updateView(model: Model, view: any, dt: number, now: number, movedParts: { BasePart }, movedFrames: { CFrame })
	if view.Root.CFrame ~= view.To then
		view.From = getFrame(view, now) -- 지금 보이는 자리에서 이어서 움직임
		view.To = view.Root.CFrame
		view.MovedAt = now
	end
	local shape = view.Shape
	local state = model:GetAttribute("State")
	local gait = GAITS[state]
	view.Warning.Enabled = state == "Warn"

	-- 자세가 갑자기 바뀌지 않게 조금씩 맞춤
	local ease = 1 - math.exp(-dt * 8)
	view.Phase += dt * (if gait then gait.Speed else 0)
	view.Swing += ((if gait then gait.Angle else 0) - view.Swing) * ease
	local pitch = 0
	if state == "Warn" then
		pitch = math.rad(shape.WarnPitch)
	elseif state == "Eat" then
		pitch = math.rad(-13 + math.sin(now * 7) * 5) -- 고개를 숙이고 뜯어 먹음
	end
	view.Pitch += (pitch - view.Pitch) * ease
	view.Roll += ((if state == "Dead" then math.pi / 2 else 0) - view.Roll) * ease

	local hop = if gait then math.abs(math.sin(view.Phase)) * shape.Hop else 0
	local shake = if state == "Warn" then math.sin(now * 38) * 0.04 else 0 -- 으르렁거리며 떨림
	-- 몸을 들 때는 뒷발 쪽을 축으로 돌림
	local pivot = CFrame.new(0, -shape.Height, shape.Parts[1].Size.Z * 0.4)
	local rise = if view.Pitch > 0 then pivot * CFrame.Angles(view.Pitch, 0, 0) * pivot:Inverse() else CFrame.Angles(view.Pitch, 0, 0)
	local base = getFrame(view, now) * CFrame.new(shake, hop, 0) * rise * CFrame.Angles(0, 0, view.Roll)

	view.Jolt = math.max(0, view.Jolt - dt * 4)
	base *= CFrame.Angles(0, 0, math.sin(now * 50) * 0.16 * view.Jolt)

	local swing = math.sin(view.Phase) * view.Swing
	for index, info in shape.Parts do
		local frame = base * CFrame.new(info.Offset)
		if info.Swing then
			local top = CFrame.new(0, info.Top, 0)
			frame = frame * top * CFrame.Angles(swing * info.Swing, 0, 0) * top:Inverse()
		end
		table.insert(movedParts, view.Parts[index])
		table.insert(movedFrames, frame)
	end
end

GameEvent.OnClientEvent:Connect(function(eventType, payload)
	local view = if eventType == "Effect" and payload.Kind == "Struck" and payload.Animal then views[payload.Animal] else nil
	if not view then
		return
	end
	view.Jolt = 1
	local glow = Instance.new("Highlight")
	glow.FillColor = Color3.new(1, 1, 1)
	glow.FillTransparency = 0.15
	glow.OutlineTransparency = 1
	glow.DepthMode = Enum.HighlightDepthMode.Occluded -- 나무 뒤의 동물이 비쳐 보이지 않게
	glow.Parent = view.Body
	local fade = TweenService:Create(glow, TweenInfo.new(0.25), { FillTransparency = 1 })
	fade.Completed:Connect(function()
		glow:Destroy()
	end)
	fade:Play()
end)

-- 스트리밍: 멀어지면 Root 가 사라지고 가까워지면 다시 나타나므로, Root 가 나타날 때마다 몸을 만듦
folder.DescendantAdded:Connect(function(part)
	if part.Name == "Root" and part.Parent then
		addAnimal(part.Parent)
	end
end)
folder.ChildRemoved:Connect(removeAnimal)
for _, model in folder:GetChildren() do
	addAnimal(model)
end

RunService.RenderStepped:Connect(function(dt)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	local movedParts, movedFrames = {}, {}
	for model, view in views do
		if not view.Root.Parent then
			removeAnimal(model) -- 멀어져서 내려받기가 풀린 동물
		elseif (view.Root.Position - camera.CFrame.Position).Magnitude < VIEW_DISTANCE then
			updateView(model, view, dt, now, movedParts, movedFrames)
		end
	end
	if #movedParts > 0 then
		workspace:BulkMoveTo(movedParts, movedFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
