-- StarterPlayer -> StarterPlayerScripts -> AimMarker (ModuleScript)
-- 로컬 파일: src/client/AimMarker.luau
--
-- 마우스(터치는 화면 가운데)를 그대로 따라가는 겨누는 표시. 동물에 저절로 달라붙지 않고, 동물 위에 올려야 이름과 명중률이 나옴. 돌 던지기(ThrowAim)와 권총·활(Hunting)이 함께 사용
--   new(이름, 터치 버튼의 글자, 쏘는 함수): Gui 를 켜고 끄고, 겨누는 동안 매 프레임 Update 를 부름. FireButton, CancelButton 은 터치용
--   겨누는 동안 오른쪽 클릭(터치는 FireButton)하면 쏘는 함수를 부름. 오른쪽 버튼을 누른 채 끌면 평소처럼 카메라만 돌아감
--   SetHint: 화면 아래쪽에 나오는 조작 안내
--   SetReady: 쏠 준비가 됐는지. false 면(활에 화살을 거는 동안) 표시와 조작 안내를 감추고 쏠 수 없음. 몸은 계속 겨눈 쪽으로 돎
--   Point: 마지막 Update 에서 표시가 가리킨 곳
--   표시가 보이는 동안에는 마우스 커서를 감춤
--   겨누는 동안 내 캐릭터가 표시가 있는 쪽으로 좌우로 돌아서 계속 바라봄 (걷는 중에도)
-- 표시의 색: 초록 = 닿는 거리, 빨강 = 너무 멀어 닿지 않음 (명중률 0%), 흰색 = 겨눈 동물이 없음

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local AnimalShapes = require(ReplicatedStorage:WaitForChild("AnimalShapes"))

local player = Players.LocalPlayer
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local MIN_REACH = if isTouch then 32 else 16 -- 멀어서 작게 보이는 동물도 가운데에서 이만큼(픽셀) 안이면 겨눈 것으로 봄
local CLICK_PADDING = if isTouch then 40 else 28 -- 동물을 클릭해서 고를 때(FindAnimal) 몸의 둘레에서 이만큼(픽셀) 벗어나도 됨
local CLICK_SECONDS = 0.3 -- 오른쪽 버튼을 이보다 오래 누르면 클릭이 아니라 카메라를 돌리는 것
local SEE_RANGE = 4 -- 닿는 거리의 이 배수까지는 멀리 있는 동물도 빨간 표시로 보여 줌
local TURN_SPEED = 14 -- 표시를 따라 몸을 돌리는 빠르기 (클수록 빠름)
local WHITE = Color3.new(1, 1, 1)
local GREEN = Color3.fromRGB(74, 222, 128)
local RED = Color3.fromRGB(248, 113, 113)

local PADDING = Vector3.one * 0.5 -- 몸의 가장자리에서 이만큼(스터드) 벗어나도 겨눈 것으로 봄

local AimMarker = {}

local function addCorner(instance: Instance, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = instance
end

-- 마우스가 가리키는 선(ray)이 동물의 몸(AnimalShapes 의 네모들)을 지나는지
local function isOnBody(root: BasePart, ray: Ray): boolean
	local shape = AnimalShapes[(root.Parent :: Instance).Name]
	local origin, direction = root.CFrame:PointToObjectSpace(ray.Origin), root.CFrame:VectorToObjectSpace(ray.Direction)
	for _, part in if shape then shape.Parts else {} do
		local low, high = part.Offset - part.Size / 2 - PADDING, part.Offset + part.Size / 2 + PADDING
		local enter, leave = 0, math.huge -- 선이 네모 안에 들어가고 나오는 거리
		for _, axis in { "X", "Y", "Z" } do
			local from, step = (origin :: any)[axis], (direction :: any)[axis]
			step = if math.abs(step) < 1e-6 then 1e-6 else step
			local a, b = ((low :: any)[axis] - from) / step, ((high :: any)[axis] - from) / step
			enter, leave = math.max(enter, math.min(a, b)), math.min(leave, math.max(a, b))
		end
		if enter <= leave then
			return true
		end
	end
	return false
end

-- 겨눈 곳(화면의 픽셀)에 몸이 보이는 동물. 겹쳐 있으면 가운데가 더 가까운 것. 나무나 언덕에 가린 것은 뺌
local function findTarget(eye: Vector3, pointer: Vector2, range: number): BasePart?
	local animals = workspace:FindFirstChild("Animals")
	if not animals then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Model, animals }
	local camera = workspace.CurrentCamera
	local best, bestOffset = nil, math.huge
	local ray = camera:ViewportPointToRay(pointer.X, pointer.Y)
	for _, model in animals:GetChildren() do
		local root = model:FindFirstChild("Root")
		if not root or model:GetAttribute("State") == "Dead" or (root.Position - eye).Magnitude > range * SEE_RANGE then
			continue
		end
		local link = root:FindFirstChild("BodyLink") -- AnimalView 가 그린 이 동물의 몸은 가리는 것으로 치지 않음
		params.FilterDescendantsInstances = { player.Character :: Model, animals, link and link.Value }
		local point, isOnScreen = camera:WorldToViewportPoint(root.Position)
		local offset = (Vector2.new(point.X, point.Y) - pointer).Magnitude
		if isOnScreen and offset < bestOffset and (offset <= MIN_REACH or isOnBody(root, ray)) and not workspace:Raycast(eye, root.Position - eye, params) then
			best, bestOffset = root, offset
		end
	end
	return best
end

-- 종류마다 몸 전체를 감싸는 네모의 두 모서리 (Root 기준)
local bodyBoxes: { [string]: { Low: Vector3, High: Vector3 } } = {}
local function getBodyBox(kind: string): { Low: Vector3, High: Vector3 }
	if not bodyBoxes[kind] then
		local shape = AnimalShapes[kind]
		local low, high = -Vector3.one, Vector3.one
		for _, part in if shape then shape.Parts else {} do
			low, high = low:Min(part.Offset - part.Size / 2), high:Max(part.Offset + part.Size / 2)
		end
		bodyBoxes[kind] = { Low = low, High = high }
	end
	return bodyBoxes[kind]
end

-- 화면의 point 에 보이는, range 스터드 안의 살아 있는 동물의 Root (AnimalSelect 의 클릭). 없으면 nil
-- 겨누기와 달리 넉넉하게 고름: 화면에서 몸 전체를 감싼 네모에서 CLICK_PADDING 픽셀 벗어난 곳까지. 여러 마리면 가운데가 가장 가까운 것
function AimMarker.FindAnimal(point: Vector2, range: number): BasePart?
	local camera, character = workspace.CurrentCamera, player.Character
	local animals = workspace:FindFirstChild("Animals")
	if not camera or not character or not animals then
		return nil
	end
	local eye = camera.CFrame.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true -- 풀, 나뭇잎, 다른 동물의 몸은 지나침
	params.FilterDescendantsInstances = { character, animals }
	local best, bestOffset = nil, math.huge
	for _, model in animals:GetChildren() do
		local root = model:FindFirstChild("Root") :: BasePart?
		if not root or model:GetAttribute("State") == "Dead" or (root.Position - eye).Magnitude > range then
			continue
		end
		local center = camera:WorldToViewportPoint(root.Position)
		local offset = (Vector2.new(center.X, center.Y) - point).Magnitude
		if center.Z <= 0 or offset >= bestOffset then
			continue
		end
		local box = getBodyBox(model.Name)
		local low, high = Vector2.one * math.huge, Vector2.one * -math.huge
		for corner = 0, 7 do
			local at = Vector3.new(if corner % 2 == 0 then box.Low.X else box.High.X, if corner // 2 % 2 == 0 then box.Low.Y else box.High.Y, if corner // 4 == 0 then box.Low.Z else box.High.Z)
			local screen = camera:WorldToViewportPoint(root.CFrame:PointToWorldSpace(at))
			if screen.Z > 0 then
				low, high = low:Min(Vector2.new(screen.X, screen.Y)), high:Max(Vector2.new(screen.X, screen.Y))
			end
		end
		if point.X < low.X - CLICK_PADDING or point.X > high.X + CLICK_PADDING or point.Y < low.Y - CLICK_PADDING or point.Y > high.Y + CLICK_PADDING then
			continue
		end
		for _, height in { 0, box.High.Y * 0.8 } do -- 몸통이나 머리 쪽 중 하나라도 보이면 됨
			local target = root.Position + Vector3.new(0, height, 0)
			if not workspace:Raycast(eye, target - eye, params) then
				best, bestOffset = root, offset
				break
			end
		end
	end
	return best
end

-- 표시가 가리키는 곳. 동물 위가 아니면 마우스가 가리키는 땅이나 사물 (내 몸은 지나침)
local function getAimPoint(eye: Vector3, pointer: Vector2, target: BasePart?): Vector3
	local camera = workspace.CurrentCamera
	if target then
		return target.Position
	elseif isTouch then
		return eye + camera.CFrame.LookVector * 100 -- 화면 가운데
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Model }
	local ray = camera:ViewportPointToRay(pointer.X, pointer.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	return if hit then hit.Position else ray.Origin + ray.Direction * 1000
end

function AimMarker.new(name: string, fireText: string, onFire: () -> ())
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 9
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- 겨누는 표시: 동그라미, 네 방향의 눈금, 가운데 점
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.BackgroundTransparency = 1
	ring.Parent = gui
	addCorner(ring, UDim.new(0.5, 0))
	local ringLine = Instance.new("UIStroke")
	ringLine.Thickness = 3
	ringLine.Parent = ring
	local marks: { Frame } = {}
	local function addMark(x: number, y: number, width: number, height: number)
		local mark = Instance.new("Frame")
		mark.AnchorPoint = Vector2.new(0.5, 0.5)
		mark.Position = UDim2.fromScale(x, y)
		mark.Size = UDim2.fromOffset(width, height)
		mark.BorderSizePixel = 0
		mark.Parent = ring
		table.insert(marks, mark)
	end
	addMark(0.5, 0, 3, 14)
	addMark(0.5, 1, 3, 14)
	addMark(0, 0.5, 14, 3)
	addMark(1, 0.5, 14, 3)
	addMark(0.5, 0.5, 5, 5)
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 1, 12)
	label.Size = UDim2.fromOffset(260, 50)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 20
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextStrokeTransparency = 0.2
	label.Parent = ring

	-- 터치용 버튼
	local buttons = Instance.new("Frame")
	buttons.AnchorPoint = Vector2.new(0.5, 1)
	buttons.Position = UDim2.new(0.5, 0, 0.8, 0)
	buttons.Size = UDim2.fromOffset(250, 48)
	buttons.BackgroundTransparency = 1
	buttons.Visible = isTouch
	buttons.Parent = gui
	local function addButton(text: string, x: number, width: number, color: Color3): TextButton
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(x, 0)
		button.Size = UDim2.new(0, width, 1, 0)
		button.BackgroundColor3 = color
		button.Font = Enum.Font.GothamBold
		button.TextSize = 17
		button.TextColor3 = WHITE
		button.Text = text
		button.Parent = buttons
		addCorner(button, UDim.new(0, 10))
		return button
	end
	local marker: any = { Gui = gui, Point = Vector3.zero, FireButton = addButton(fireText, 0, 150, Color3.fromRGB(37, 99, 235)), CancelButton = addButton("취소", 160, 90, Color3.fromRGB(51, 60, 76)) }

	local isReady = true
	marker.FireButton.Activated:Connect(function()
		if isReady then
			onFire()
		end
	end)

	local rightAt: number? = nil -- 겨누는 동안 오른쪽 버튼을 누른 시각
	UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			rightAt = if gui.Enabled then os.clock() else nil
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton2 then
			return
		end
		local isClick = rightAt ~= nil and os.clock() - rightAt <= CLICK_SECONDS
		rightAt = nil
		if isClick and gui.Enabled and isReady then
			onFire()
		end
	end)

	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(0.5, 0.5)
	hint.Position = UDim2.fromScale(0.5, 0.76)
	hint.AutomaticSize = Enum.AutomaticSize.X
	hint.Size = UDim2.fromOffset(0, 34)
	hint.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
	hint.BackgroundTransparency = 0.25
	hint.Font = Enum.Font.GothamBold
	hint.TextSize = 15
	hint.TextColor3 = WHITE
	hint.RichText = true
	hint.Visible = false
	hint.Parent = gui
	addCorner(hint, UDim.new(0, 8))
	local hintPadding = Instance.new("UIPadding")
	hintPadding.PaddingLeft, hintPadding.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)
	hintPadding.Parent = hint
	function marker.SetHint(text: string)
		hint.Text = text
		hint.Visible = isReady and not isTouch -- 터치는 버튼이 있음
	end

	-- 마우스 커서: 표시와 겹치지 않게 감춤. 내가 감췄을 때만 되돌림 (소총의 조준경도 커서를 감추므로)
	local isCursorHidden = false
	local function updateCursor()
		local shouldHide = gui.Enabled and isReady and not isTouch
		if shouldHide ~= isCursorHidden then
			isCursorHidden = shouldHide
			UserInputService.MouseIconEnabled = not shouldHide
		end
	end
	function marker.SetReady(newReady: boolean)
		if newReady == isReady then
			return
		end
		isReady = newReady
		ring.Visible = isReady
		hint.Visible = isReady and not isTouch
		marker.FireButton.BackgroundTransparency = if isReady then 0 else 0.6
		marker.FireButton.TextTransparency = if isReady then 0 else 0.6
		updateCursor()
	end

	-- 몸 돌리기. 겨누는 동안은 걷는 쪽이 아니라 표시 쪽을 보도록 자동 회전을 꺼 둠
	local turning: Humanoid? = nil
	local turnedAt = 0
	local function turnTo(point: Vector3)
		local now = os.clock()
		local dt = math.min(now - turnedAt, 0.1)
		turnedAt = now
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid or root.Anchored or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
			return -- 쉬거나 짓는 중, 시점 고정(Shift Lock) 중
		end
		turning = humanoid
		humanoid.AutoRotate = false
		local offset = (point - root.Position) * Vector3.new(1, 0, 1)
		if offset.Magnitude > 1 then -- 바로 발밑을 가리키면 그대로
			root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, root.Position + offset), 1 - math.exp(-dt * TURN_SPEED))
		end
	end
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		updateCursor()
		if not gui.Enabled and turning then -- 겨누기를 마치면 다시 걷는 쪽을 봄
			turning.AutoRotate = true
			turning = nil
		end
	end)

	-- 표시를 그리고, 겨눈 동물의 몸통을 돌려줌. 터치는 화면 가운데로 겨눔
	-- getChance: 닿는 거리에서 얼마나 먼지(0~1)로 명중률(0~1)을 계산
	function marker.Update(eye: Vector3, range: number, getChance: (number) -> number): BasePart?
		local camera = workspace.CurrentCamera
		local pointer = if isTouch then camera.ViewportSize / 2 else UserInputService:GetMouseLocation()
		local target = findTarget(eye, pointer, range)
		local size, color, text = 44, WHITE, ""
		if target then
			local distance = (target.Position - eye).Magnitude
			local animalName = (target.Parent :: Instance):GetAttribute("DisplayName") or "동물"
			if distance > range then
				color, text = RED, animalName .. "\n명중률 0% · 너무 멀어요"
			else
				color, text = GREEN, string.format("%s\n명중률 %d%%", animalName, math.round(getChance(distance / range) * 100))
			end
		end
		ring.Position = UDim2.fromOffset(pointer.X, pointer.Y)
		ring.Size = UDim2.fromOffset(size, size)
		ringLine.Color = color
		for _, mark in marks do
			mark.BackgroundColor3 = color
		end
		label.Text, label.TextColor3 = text, color
		marker.Point = getAimPoint(eye, pointer, target)
		turnTo(marker.Point)
		return target
	end

	return marker
end

return AimMarker
