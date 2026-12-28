-- StarterPlayer -> StarterPlayerScripts -> TargetMenu (LocalScript)
-- 로컬 파일: src/client/TargetMenu.client.luau
--
-- 사물의 오른쪽 클릭 메뉴 (표시와 요청만. 판단은 서버)
--   가리킨 사물에 할 수 있는 일(열기, 들기, 줍기 등)을 마우스 옆에 띄움. 불은 불 메뉴(FireMenu)가 바로 나옴
--   메뉴가 떠 있거나 고른 일을 하는 동안에만 그 사물을 ClickTarget 에 적어 두고 테두리를 보여 줌
--   짧게 눌렀다 뗀 것만 클릭으로 침. 끌어서 화면 돌리기, 겨누기와 쏘기, 두 버튼 전진(MoveControl)은 그대로임

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")

local ClickTarget = require(script.Parent:WaitForChild("ClickTarget"))
local FireTarget = require(script.Parent:WaitForChild("FireTarget"))

local CLICK_SECONDS = 0.3 -- 이보다 오래 누르면 클릭이 아님 (초)
local CLICK_MOVE = 8 -- 누른 채 이보다 많이 움직이면 클릭이 아님 (픽셀)
local SELECT_DISTANCE = 60 -- 이 거리 안의 사물만 메뉴가 나옴 (스터드)
local NEAR_STUDS, NEAR_PIXELS = 1.2, 24 -- 작은 사물은 정확히 누르지 않아도 이만큼 가까우면 고름

local WIDTH, ROW, HEADER = 220, 38, 32
local WHITE, GRAY, YELLOW = Color3.new(1, 1, 1), Color3.fromRGB(148, 158, 172), Color3.fromRGB(253, 224, 71)
local KEY_ORDER = { E = 1, V = 2, G = 3, Q = 4 }

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- 화면 ----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "TargetMenu"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- 마우스 좌표와 기준을 맞춤
gui.DisplayOrder = 7
gui.Enabled = false
gui.Parent = playerGui

local cover = Instance.new("TextButton") -- 메뉴 바깥을 누르면 닫힘
cover.Text = ""
cover.AutoButtonColor = false
cover.Size = UDim2.fromScale(1, 1)
cover.BackgroundTransparency = 1
cover.Parent = gui

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function addLabel(size: number, color: Color3, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = size
	label.TextColor3 = color
	label.ZIndex = 4
	label.Parent = parent
	return label
end

local menu = Instance.new("Frame")
menu.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
menu.Active = true
menu.ZIndex = 2
menu.Parent = cover
addCorner(menu, 10)
local border = Instance.new("UIStroke")
border.Color = YELLOW
border.Thickness = 1.5
border.Parent = menu
local title = addLabel(15, YELLOW, menu)
title.Size = UDim2.new(1, 0, 0, HEADER)
local farLabel = addLabel(12, GRAY, menu)
farLabel.AnchorPoint = Vector2.new(0, 1)
farLabel.Position = UDim2.fromScale(0, 1)
farLabel.Size = UDim2.new(1, 0, 0, 22)
farLabel.Text = "가까이 가면 할 수 있어요"

-- 메뉴를 연 사물의 테두리
local outline = Instance.new("Highlight")
outline.Name = "TargetOutline"
outline.FillTransparency = 1
outline.OutlineColor = YELLOW
outline.DepthMode = Enum.HighlightDepthMode.Occluded -- 벽 너머로 비쳐 보이지 않게
outline.Enabled = false
outline.Parent = playerGui

-- 사물 찾기 -----------------------------------------------------------------
local isRunning = false -- 메뉴에서 고른 일을 하는 중

local function getRoot(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function canClick(): boolean
	return not (player:GetAttribute("BuildMode") or player:GetAttribute("Throwing") or player:GetAttribute("Editing") or player:GetAttribute("ModalOpen")
		or player:GetAttribute("Downed") or workspace:GetAttribute("LobbyOpen")) and workspace:GetAttribute("Phase") ~= "Over"
end

-- 메뉴를 닫음. 고른 일을 하는 중이면 끝날 때까지 사물은 그대로 둠
local function closeMenu()
	gui.Enabled = false
	if not isRunning then
		ClickTarget.Set(nil)
		outline.Enabled, outline.Adornee = false, nil
	end
end
cover.Activated:Connect(closeMenu)
cover.MouseButton2Click:Connect(closeMenu)

-- 그릴 몸. 잡은 동물은 서버의 모델이 보이지 않으므로 AnimalView 가 그린 몸(BodyLink)을 씀
local function getBody(object: Instance, part: BasePart): Instance
	local link = part:FindFirstChild("BodyLink")
	return link and (link :: ObjectValue).Value or object
end

local function getBox(object: Instance): (CFrame, Vector3)
	if object:IsA("Model") then
		return object:GetBoundingBox()
	end
	return (object :: BasePart).CFrame, (object :: BasePart).Size
end

local function mark(object: Instance, prompt: ProximityPrompt)
	ClickTarget.Set(object)
	outline.Adornee = getBody(object, prompt.Parent :: BasePart)
	outline.Enabled = true
end

-- 화면의 point 가 가리키는 사물. 없으면 nil
local function findObject(point: Vector2): Instance?
	local camera, root = workspace.CurrentCamera, getRoot()
	if not camera or not root then
		return nil
	end
	local objects: { [Instance]: BasePart } = {} -- 고를 수 있는 사물 → 안내가 붙은 파트
	for prompt in ClickTarget.Ranges do
		local part, object = ClickTarget.GetObject(prompt)
		if part and object and object ~= player.Character and prompt.Enabled and (part.Position - root.Position).Magnitude <= SELECT_DISTANCE then
			objects[object] = part
		end
	end

	-- 가리킨 곳에 맞은 파트에서 위로 올라가며 사물을 찾음
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local ignored: { Instance } = { player.Character :: Model }
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit: RaycastResult? = nil
	for _ = 1, 8 do
		params.FilterDescendantsInstances = ignored
		hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
		if not hit then
			break
		end
		local instance: Instance? = hit.Instance
		while instance and instance ~= workspace do
			if objects[instance] then
				return instance
			end
			instance = instance.Parent
		end
		if hit.Instance.Transparency < 1 then
			break
		end
		table.insert(ignored, hit.Instance) -- 보이지 않는 벽은 지나침
	end

	-- 작거나 판정이 없는 것(바닥의 아이템, 작물): 가리킨 곳에서 가장 가까운 것. 앞이 가려진 것은 뺌
	local depth = if hit then hit.Distance else 300
	local best, bestPixels = nil, math.huge
	for object, part in objects do
		local center, size = getBox(object)
		local screen = camera:WorldToViewportPoint(center.Position)
		if screen.Z <= 0 or (center.Position - ray.Origin).Magnitude > depth + 2 then
			continue
		end
		local pixels = (Vector2.new(screen.X, screen.Y) - point).Magnitude
		local isNear = pixels <= NEAR_PIXELS
		if hit and not isNear then
			local offset, half = center:PointToObjectSpace(hit.Position), size / 2
			local nearest = Vector3.new(math.clamp(offset.X, -half.X, half.X), math.clamp(offset.Y, -half.Y, half.Y), math.clamp(offset.Z, -half.Z, half.Z))
			isNear = (offset - nearest).Magnitude <= NEAR_STUDS
		end
		if isNear and pixels < bestPixels then
			best, bestPixels = object, pixels
		end
	end
	return best
end

-- 고른 일 하기 ----------------------------------------------------------------
local shown: { [ProximityPrompt]: boolean } = {} -- 지금 화면에 나온 안내
ProximityPromptService.PromptShown:Connect(function(prompt)
	shown[prompt] = true
end)
ProximityPromptService.PromptHidden:Connect(function(prompt)
	shown[prompt] = nil
end)

-- 키를 끝까지 누른 것과 똑같이 함. 진행 막대는 PromptBar 의 안내에 나옴
local function run(prompt: ProximityPrompt)
	isRunning = true
	local waitUntil = os.clock() + 0.6
	while not shown[prompt] and os.clock() < waitUntil do -- 고른 사물의 안내가 나올 때까지 (PromptFacing)
		task.wait()
	end
	if shown[prompt] then
		local isDone = false
		local connection = prompt.Triggered:Connect(function()
			isDone = true
		end)
		prompt:InputHoldBegin()
		waitUntil = os.clock() + prompt.HoldDuration + 0.5
		while not isDone and shown[prompt] and os.clock() < waitUntil do -- 멀어지면 끊김
			task.wait()
		end
		prompt:InputHoldEnd()
		connection:Disconnect()
	end
	isRunning = false
	closeMenu()
end

-- 메뉴 ----------------------------------------------------------------------
type Row = { Prompt: ProximityPrompt, Button: TextButton, Key: TextLabel }
local rows: { Row } = {}

-- 닿지 않는 일은 흐리게. 메뉴를 연 채로 다가가면 켜짐
local function refreshMenu()
	local root = getRoot()
	local isFar = false
	for _, row in rows do
		local canUse = root ~= nil and row.Prompt.Enabled and ClickTarget.CanUse(root, row.Prompt)
		row.Button.Text = row.Prompt.ActionText -- 빈칸을 붙이지 않아야 번역표와 똑같음
		row.Button.TextTransparency = if canUse then 0 else 0.55
		row.Key.TextTransparency = row.Button.TextTransparency
		row.Button.AutoButtonColor = canUse
		isFar = isFar or not canUse
	end
	farLabel.Visible = isFar
	menu.Size = UDim2.fromOffset(WIDTH, HEADER + #rows * ROW + (if isFar then 24 else 4))
end

local function openMenu(object: Instance, position: Vector2)
	local prompts = ClickTarget.GetPrompts(object)
	if #prompts == 0 or isRunning then
		return
	end
	mark(object, prompts[1])
	local root = getRoot()
	if #prompts == 1 and FireTarget.FindSource(prompts[1].Parent) and root and ClickTarget.CanUse(root, prompts[1]) then
		task.spawn(run, prompts[1]) -- 불은 할 일이 모두 불 메뉴에 있음
		return
	end
	table.sort(prompts, function(a, b)
		return (KEY_ORDER[a.KeyboardKeyCode.Name] or 9) < (KEY_ORDER[b.KeyboardKeyCode.Name] or 9)
	end)
	for _, row in rows do
		row.Button:Destroy()
	end
	table.clear(rows)
	for index, prompt in prompts do
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(5, HEADER + (index - 1) * ROW)
		button.Size = UDim2.new(1, -10, 0, ROW - 3)
		button.BackgroundColor3 = Color3.fromRGB(38, 48, 64)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 15
		button.TextColor3 = WHITE
		button.TextXAlignment = Enum.TextXAlignment.Left
		button.ZIndex = 3
		button.Parent = menu
		addCorner(button, 7)
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 12)
		padding.Parent = button
		local key = addLabel(13, GRAY, button) -- 같은 일을 하는 키
		key.AnchorPoint = Vector2.new(1, 0)
		key.Position = UDim2.new(1, -10, 0, 0)
		key.Size = UDim2.new(0, 24, 1, 0)
		key.Text = prompt.KeyboardKeyCode.Name
		button.Activated:Connect(function()
			local body = getRoot()
			if body and prompt.Enabled and ClickTarget.CanUse(body, prompt) then
				isRunning = true -- 메뉴만 닫고 사물은 그대로 둠
				closeMenu()
				run(prompt)
			end
		end)
		table.insert(rows, { Prompt = prompt, Button = button, Key = key })
	end
	title.Text = prompts[1].ObjectText
	refreshMenu()
	local screen, size = gui.AbsoluteSize, menu.Size
	menu.Position = UDim2.fromOffset(
		math.clamp(position.X + 10, 8, math.max(8, screen.X - size.X.Offset - 8)),
		math.clamp(position.Y - 10, 8, math.max(8, screen.Y - size.Y.Offset - 8))
	)
	gui.Enabled = true
end

-- 클릭 ----------------------------------------------------------------------
-- 누르고 있는 오른쪽 버튼. 왼쪽 버튼까지 누르면(쏘기, 전진) 클릭으로 치지 않음
type Press = { Since: number, Moved: number, Point: Vector2 }
local press: Press? = nil
local LEFT, RIGHT = Enum.UserInputType.MouseButton1, Enum.UserInputType.MouseButton2

UserInputService.InputBegan:Connect(function(input, handled)
	if input.UserInputType == LEFT then
		press = nil
	elseif input.UserInputType == RIGHT then
		local isClick = not handled and not UserInputService:IsMouseButtonPressed(LEFT) and canClick()
		press = if isClick then { Since = os.clock(), Moved = 0, Point = UserInputService:GetMouseLocation() } else nil
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if press and input.UserInputType == Enum.UserInputType.MouseMovement then
		press.Moved += Vector2.new(input.Delta.X, input.Delta.Y).Magnitude -- 화면을 돌리는 동안에는 마우스 자리가 그대로라서 움직인 양을 더함
	end
end)
UserInputService.InputEnded:Connect(function(input)
	local now = press
	if not now or input.UserInputType ~= RIGHT then
		return
	end
	press = nil
	if os.clock() - now.Since > CLICK_SECONDS or now.Moved > CLICK_MOVE or not canClick() then
		return
	end
	local object = findObject(now.Point)
	if object then
		openMenu(object, now.Point)
	end
end)
UserInputService.WindowFocusReleased:Connect(function()
	press = nil
end)

-- 메뉴를 연 사물이 사라지거나 멀어지면 닫음
while true do
	task.wait(0.15)
	local object = ClickTarget.Get()
	if not object or not gui.Enabled then
		continue
	end
	local root = getRoot()
	local prompt = if object:IsDescendantOf(workspace) then ClickTarget.GetPrompts(object)[1] else nil
	if not root or not prompt or not canClick() or ((prompt.Parent :: BasePart).Position - root.Position).Magnitude > SELECT_DISTANCE + 10 then
		closeMenu()
	else
		title.Text = prompt.ObjectText -- 난로의 남은 시간처럼 바뀌는 글자
		refreshMenu()
	end
end
