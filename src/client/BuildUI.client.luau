-- StarterPlayer -> StarterPlayerScripts -> BuildUI (LocalScript)
-- 로컬 파일: src/client/BuildUI.client.luau
--
-- 건축 모드: X 키나 스킬 창의 "건축하기"로 켜고 끔 (내 플레이어 속성 BuildMode)
--   먼저 재료(나무, 돌, 화강암)를 고르면 그 재료의 부품 목록이 나옴. "뒤로"를 누르면 재료 고르기로 돌아감
--   목록의 버튼은 직사각형이고, 실제로 지었을 때의 모양을 그림으로 보여 줌 (drawSample)
--   아래 목록에서 부품을 고르면 놓일 자리에 미리보기가 보임. 초록 = 지을 수 있음, 파랑 = 돌이나 화강암으로 바꾸기, 빨강 = 안 됨 (미리보기 위에 까닭과 해결 방법이 나옴)
--   건축하는 동안에는 장비 칸(GearBar)이 감춰지고 그 자리에 이 창이 나옴. 끝내면 장비 칸이 돌아옴
--   망치를 손에 들어야 함. 켜면 장비 칸의 망치를 자동으로 듦
--   왼쪽 클릭: 짓기(철거), R: 돌리기(계단). 터치 기기는 버튼으로. 층은 내가 서 있는 층을 따라감
--   짓는 중 오른쪽 클릭: 취소 (누른 채 시점을 돌리는 것은 취소가 아님)
--   표시와 요청만 하고, 정말 지을 수 있는지는 서버의 BuildService 가 같은 규칙으로 다시 판단

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local BuildCatalog = require(ReplicatedStorage:WaitForChild("BuildCatalog"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget")) -- 임무의 버튼 안내가 가리킬 이름표
local folder = workspace:WaitForChild("Buildings")

local BACKGROUND, BUTTON, SELECTED = Color3.fromRGB(18, 24, 34), Color3.fromRGB(38, 48, 64), Color3.fromRGB(180, 120, 40)
local WHITE, RED = Color3.new(1, 1, 1), Color3.fromRGB(252, 165, 165)
local OK_COLOR, UPGRADE_COLOR, BAD_COLOR = Color3.fromRGB(74, 222, 128), Color3.fromRGB(96, 165, 250), Color3.fromRGB(248, 80, 80)
local PROMPT_SPACE = 62 -- 건축 창 바로 위에 나오는 상호작용 안내의 자리
local AIM_DISTANCE = 18 -- 몸에서 이 거리 안의 자리를 고름
local COLUMNS, WIDTH, HEIGHT, GAP = 6, 112, 74, 5 -- 한 줄의 버튼 수, 직사각형 버튼의 크기와 사이
local NAME_HEIGHT = 20 -- 버튼 아래쪽 이름의 높이. 그 위는 그림
local TOP = 32 -- 버튼 위 설명 줄의 높이
local PANEL_WIDTH = COLUMNS * (WIDTH + GAP) + GAP
local TOUCH_SIDE = 120 -- 터치 기기에서 창의 양옆에 비워 둘 너비
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

-- 화면 --------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "BuildUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local panel = Instance.new("Frame")
panel.Name = "Panel" -- PromptBar 가 이 위에 안내를 놓음
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Size = UDim2.fromOffset(PANEL_WIDTH, TOP + 2 * (HEIGHT + GAP)) -- 버튼 수에 맞춰 openPage 가 다시 정함
panel.BackgroundColor3 = BACKGROUND
panel.BackgroundTransparency = 0.2
panel.Active = true
panel.Parent = gui
addCorner(panel, 4)
local scale = Instance.new("UIScale")
scale.Parent = panel
local function fitScreen()
	-- 건축하는 동안 감춰지는 장비 칸(GearBar)의 자리에 놓음. 양옆 아래의 버튼과 겹치면 줄이고, 너무 작아지면 그 위로 올림
	-- 꺼져 있던 창의 AbsoluteSize 는 켠 뒤 한 프레임 동안 맞지 않으므로 카메라의 화면 크기를 씀
	local screen, width, height = workspace.CurrentCamera.ViewportSize.X, panel.Size.X.Offset, panel.Size.Y.Offset
	if isTouch then -- 터치 기기는 버튼 묶음이 위쪽에 있으므로 그 아래에, 양옆의 이동 조작과 점프 버튼을 비워 둠
		panel.Position = UDim2.new(0.5, 0, 1, -16)
		scale.Scale = math.clamp(math.min((screen - 2 * TOUCH_SIDE) / width, (-MenuButtons.Top - 60 - 24) / height), 0.4, 1)
		return
	end
	local fit = (screen - 2 * (math.max(MenuButtons.Width, MenuButtons.GaugeWidth) + 8)) / width
	local isNarrow = fit < 0.75
	panel.Position = UDim2.new(0.5, 0, 1, if isNarrow then -200 else -16) -- GearBar 와 같은 높이
	scale.Scale = math.clamp(if isNarrow then (screen - 16) / width else fit, 0.4, 1)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

local info = Instance.new("TextLabel")
info.Position = UDim2.fromOffset(10, 2)
info.Size = UDim2.new(1, -20, 0, 28)
info.BackgroundTransparency = 1
info.Font = Enum.Font.GothamBold
info.TextSize = 14
info.TextColor3 = WHITE
info.TextTruncate = Enum.TextTruncate.AtEnd
info.Parent = panel

-- 짓는 중 진행 막대
local progressBack = Instance.new("Frame")
progressBack.AnchorPoint = Vector2.new(0.5, 1)
progressBack.Position = UDim2.new(0.5, 0, 0, -8)
progressBack.Size = UDim2.fromOffset(260, 12)
progressBack.BackgroundColor3 = BACKGROUND
progressBack.Visible = false
progressBack.Parent = panel
addCorner(progressBack, 6)
local progress = Instance.new("Frame")
progress.BackgroundColor3 = Color3.fromRGB(253, 224, 71)
progress.Parent = progressBack
addCorner(progress, 6)

local selected = "" -- 고른 부품 Id. "Demolish" 는 철거, "" 는 아직 고르지 않음
local turn = 0 -- 계단 방향
local buttons: { [string]: TextButton } = {}
local buttonCount = 0

-- 실제로 지었을 때의 모양을 그림. 서버가 만들어 둔 견본(BuildSamples)을 앞쪽 위에서 비스듬히 봄. 견본이 아직 없으면 false
local FIELD_OF_VIEW = 15 -- 좁을수록 멀리서 본 것처럼 반듯함
local function drawSample(id: string, size: Vector2, parent: Instance): boolean
	local samples = ReplicatedStorage:FindFirstChild("BuildSamples")
	local sample = samples and samples:FindFirstChild(id)
	if not sample then
		return false
	end
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Picture"
	viewport.Position = UDim2.fromOffset(0, 2)
	viewport.Size = UDim2.fromOffset(size.X, size.Y)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(170, 175, 185)
	viewport.LightColor = Color3.fromRGB(255, 246, 230)
	viewport.LightDirection = Vector3.new(-0.5, -1, -0.8)
	local model = sample:Clone()
	model.Parent = viewport

	-- 모든 파트의 꼭짓점이 꼭 맞게 들어오는 카메라 자리
	local view = CFrame.Angles(0, math.rad(if id == "Stairs" then 60 else 32), 0) * CFrame.Angles(math.rad(-24), 0, 0)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local frame = view:Inverse() * part.CFrame
			for corner = 0, 7 do
				local point = frame * (part.Size / 2 * Vector3.new(if corner % 2 == 0 then 1 else -1, if corner // 2 % 2 == 0 then 1 else -1, if corner // 4 == 0 then 1 else -1))
				low, high = low:Min(point), high:Max(point)
			end
		end
	end
	local middle, extent = (low + high) / 2, high - low
	local distance = math.max(extent.Y, extent.X * size.Y / size.X) / 2 * 1.06 / math.tan(math.rad(FIELD_OF_VIEW / 2)) + extent.Z / 2
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD_OF_VIEW
	camera.CFrame = view * CFrame.new(middle + Vector3.new(0, 0, distance))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = parent
	return true
end

-- 직사각형 버튼: 위는 그림, 아래는 이름. picture: 그릴 부품이나 아이템의 Id (없으면 "" 이고 icon 글자를 보여 줌)
local function addButton(id: string, picture: string, icon: string, name: string, onClick: () -> ())
	local button = Instance.new("TextButton")
	button.Position = UDim2.fromOffset(GAP + (buttonCount % COLUMNS) * (WIDTH + GAP), TOP + buttonCount // COLUMNS * (HEIGHT + GAP))
	button.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	button.BackgroundColor3 = BUTTON
	button.Text = ""
	button.Parent = panel
	addCorner(button, 3)
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Position = UDim2.new(0, 2, 1, -NAME_HEIGHT - 1)
	label.Size = UDim2.new(1, -4, 0, NAME_HEIGHT)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.TextColor3 = WHITE
	label.Text = name
	label.Parent = button
	local size = Vector2.new(WIDTH, HEIGHT - NAME_HEIGHT - 4)
	if not BuildCatalog.ById[picture] or not drawSample(picture, size, button) then
		local mark = Instance.new("TextLabel")
		mark.Name = "Picture"
		mark.AnchorPoint = Vector2.new(0.5, 0)
		mark.Position = UDim2.new(0.5, 0, 0, 2)
		mark.Size = UDim2.fromOffset(size.Y, size.Y)
		mark.BackgroundTransparency = 1
		mark.Font = Enum.Font.GothamBold
		mark.TextSize = 26
		mark.TextColor3 = WHITE
		mark.Text = icon
		mark.Parent = button
		if Inventory.Items[picture] then
			ItemIcon.Set(mark, picture, icon)
		end
	end
	button.Activated:Connect(onClick)
	buttons[id] = button
	buttonCount += 1
end

local function select(id: string)
	selected = id
	for buttonId, button in buttons do
		button.BackgroundColor3 = if buttonId == id then SELECTED else BUTTON
		GuideTarget.Set(button, (if buttonId == id then "Selected:" else "Build:") .. buttonId)
	end
end
local function rotate()
	turn = (turn + 1) % 4
end
local function stop()
	player:SetAttribute("BuildMode", false)
end

-- 메뉴 두 단계: 처음(Home)에서 재료를 고르면 그 재료의 부품 목록(Wood, Stone, Granite)이 나옴
local openPage: (string) -> ()
function openPage(page: string)
	for _, button in buttons do
		button:Destroy()
	end
	table.clear(buttons)
	buttonCount = 0
	local first = ""
	local isHome = page == "Home"
	if isHome then -- 재료마다 그 재료로 지은 문 달린 벽을 보여 줌
		addButton("Wood", "DoorWall", "🪵", "나무 건축", function()
			openPage("Wood")
		end)
		addButton("Stone", "StoneDoor", "🪨", "돌 건축", function()
			openPage("Stone")
		end)
		addButton("Granite", "GraniteDoor", "🗿", "화강암 건축", function()
			openPage("Granite")
		end)
		addButton("WallLamp", "WallLamp", "💡", "벽 조명", function() -- 재료를 고를 것이 없어서 바로 고름
			select("WallLamp")
		end)
	else
		addButton("Back", "", "◀", "뒤로", function()
			openPage("Home")
		end)
		for _, piece in BuildCatalog.List do
			if BuildCatalog.GetMaterial(piece) == page then
				first = if first == "" then piece.Id else first
				addButton(piece.Id, piece.Id, piece.Icon, piece.Name, function()
					select(piece.Id)
				end)
			end
		end
	end
	addButton("Demolish", BuildCatalog.Tool, "🔨", "철거", function()
		select("Demolish")
	end)
	if page == "Wood" then -- 돌리는 부품은 계단뿐
		addButton("Rotate", "", "🔄", if isTouch then "돌리기" else "돌리기 (R)", rotate)
	end
	addButton("Stop", "", "X", if isTouch then "끝내기" else "끝내기 (X)", stop)
	-- 버튼 수에 맞춰 창의 크기를 정함
	panel.Size = UDim2.fromOffset(math.min(buttonCount, COLUMNS) * (WIDTH + GAP) + GAP, TOP + math.ceil(buttonCount / COLUMNS) * (HEIGHT + GAP))
	fitScreen()
	select(first) -- 목록의 첫 부품부터
end
openPage("Home")

-- 지어진 부품을 서버와 같은 모양의 표로 읽음 ---------------------------------
local pieces: { [string]: any } = {}
local function addPiece(model: Instance)
	local key = model:GetAttribute("Key")
	if key then
		pieces[key] = {
			Model = model,
			Kind = model:GetAttribute("Kind"),
			X = model:GetAttribute("X"),
			Z = model:GetAttribute("Z"),
			Level = model:GetAttribute("Level"),
			Turn = model:GetAttribute("Turn"),
			Base = model:GetAttribute("Base"),
		}
	end
end
folder.ChildAdded:Connect(addPiece)
folder.ChildRemoved:Connect(function(model)
	local key = model:GetAttribute("Key")
	if key and pieces[key] and pieces[key].Model == model then -- 돌로 바꿀 때는 새 모델이 먼저 와 있을 수 있음
		pieces[key] = nil
	end
end)
for _, model in folder:GetChildren() do
	addPiece(model)
end

-- 미리보기 ----------------------------------------------------------------
local ghost = Instance.new("Model")
ghost.Name = "BuildGhost"
local ghostKind = ""
local ghostParts: { { any } } = {} -- { 파트, 자리 }
local outline = Instance.new("Highlight") -- 철거할 부품 표시
outline.FillColor, outline.OutlineColor = BAD_COLOR, BAD_COLOR
outline.FillTransparency = 0.6
outline.Enabled = false
outline.Parent = gui

-- 지을 수 없는 까닭: 빨간 미리보기 바로 위에 까닭과 해결 방법을 두 줄로 보여 줌
-- 까닭은 BuildCatalog.Check 가 돌려주는 글자와 같아야 함. 새 까닭을 더하면 여기에도 해결 방법을 적을 것 (없으면 까닭만 나옴)
local HINTS = {
	["비행기와 너무 가까워요"] = "비행기에서 더 떨어진 곳을 고르세요",
	["땅 위에만 지을 수 있어요"] = "물과 떨어진 땅을 고르세요",
	["양옆 바닥의 높이가 서로 달라요"] = "한쪽 바닥에만 닿는 칸을 고르세요",
	["땅이 옆 바닥보다 높아요"] = "땅이 더 낮은 쪽으로 바닥을 이으세요",
	["땅이 옆 바닥보다 너무 낮아요"] = "땅이 덜 낮은 쪽으로 바닥을 이으세요",
	["땅이 너무 기울었어요"] = "더 평평한 곳을 고르거나, 이미 지은 바닥 옆에 이으세요",
	["나무나 물건이 자리를 막고 있어요"] = "나무는 도끼로 베고, 가구는 옮기거나 다른 칸을 고르세요",
	["먼저 바닥이 있어야 벽을 세울 수 있어요"] = "바닥을 먼저 짓고 그 가장자리를 가리키세요",
	["아래에 바닥이 있어야 해요"] = "바닥을 먼저 짓고 그 위를 가리키세요",
	["받쳐 줄 벽이 있어야 해요"] = "이 칸이나 이어진 천장에 벽을 먼저 세우세요",
	["문과 창문이 없는 벽에 붙여야 해요"] = "막힌 벽이 있는 쪽을 가리키세요",
	["벽난로나 아래층 굴뚝 위에 이어야 해요"] = "벽난로가 있는 칸을 가리키세요",
	["이미 지은 자리예요"] = "다른 자리를 가리키세요",
	["계단이나 벽난로와 자리가 겹쳐요"] = "다른 벽 쪽이나 다른 칸을 가리키세요",
	["굴뚝과 자리가 겹쳐요"] = "다른 벽 쪽을 가리키세요",
	["공용상자와 자리가 겹쳐요"] = "다른 벽 쪽이나 다른 칸을 가리키세요",
	["아래층에서 올라온 굴뚝에 붙여야 해요"] = "굴뚝이 있는 벽 쪽을 가리키세요",
	["계단 위는 비워 두어야 해요"] = "계단이 없는 칸을 가리키세요",
	["계단 위에 천장이 없어야 해요"] = "천장을 철거하거나 다른 칸을 가리키세요",
	["지은 벽에만 달 수 있어요"] = "직접 지은 집의 벽을 가리키세요",
	["벽 조명과 자리가 겹쳐요"] = "벽 조명을 철거하거나 다른 벽 쪽을 가리키세요",
	["벽 조명이 없어요"] = "제작 창에서 수정 조각으로 만드세요",
	["망치를 손에 들어야 해요"] = "망치를 장비 칸에 장착하고 손에 드세요",
	["동굴 안에는 지을 수 없어요"] = "동굴 밖으로 나가서 지으세요",
	["이 섬에는 더 지을 수 없어요"] = "필요 없는 부품을 철거하면 다시 지을 수 있어요",
	["망치를 손에 들어야 철거할 수 있어요"] = "망치를 장비 칸에 장착하고 손에 드세요",
	["공용상자를 비워야 철거할 수 있어요"] = "공용상자를 열어서 든 것을 모두 꺼내세요",
	["공용상자에 창문이 없어요"] = "부서진 집에서 창문을 떼어 가까운 공용상자에 넣으세요",
}
local reasonSpot = Vector3.zero -- 설명이 떠 있을 자리 (월드 좌표)
local reasonBack = Instance.new("Frame")
reasonBack.Name = "Reason"
reasonBack.AnchorPoint = Vector2.new(0.5, 1)
reasonBack.BackgroundColor3 = Color3.fromRGB(90, 22, 26)
reasonBack.BackgroundTransparency = 0.15
reasonBack.Visible = false
reasonBack.Parent = gui
addCorner(reasonBack, 10)
local function addReasonLine(y: number, height: number, size: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = UDim2.new(0, 8, 0, y)
	label.Size = UDim2.new(1, -16, 0, height)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = size
	label.TextColor3 = color
	label.Parent = reasonBack
	return label
end
local reasonText = addReasonLine(5, 22, 17, WHITE)
local hintText = addReasonLine(28, 20, 13, Color3.fromRGB(254, 226, 190))
-- 미리보기 위에 놓되, 화면 밖으로 나가거나 아래의 건축 창과 상호작용 안내에 가리지 않게 함
local function placeReason()
	local camera = workspace.CurrentCamera
	if not reasonBack.Visible or not camera then
		return
	end
	local point = camera:WorldToScreenPoint(reasonSpot)
	local width, height = reasonBack.AbsoluteSize.X, reasonBack.AbsoluteSize.Y
	local screen = gui.AbsoluteSize
	local bottom = panel.AbsolutePosition.Y - gui.AbsolutePosition.Y - PROMPT_SPACE -- 가장 낮은 자리
	local top = math.min(height + 100, bottom) -- 위쪽의 날씨 표시와 알림 아래
	local isAhead = point.Z > 0 -- 카메라 뒤에 있으면 화면 가운데에
	local x = if isAhead then point.X else screen.X / 2
	local half = math.min(width / 2 + 8, screen.X / 2)
	reasonBack.Position = UDim2.fromOffset(math.clamp(x, half, screen.X - half), math.clamp(if isAhead then point.Y else bottom, top, bottom))
end
RunService.RenderStepped:Connect(placeReason)

local function showReason(reason: string?, hint: string?, position: Vector3)
	reasonBack.Visible = reason ~= nil
	if not reason then
		return
	end
	local help = hint or HINTS[reason] or ""
	reasonSpot = position
	reasonText.Text = reason
	hintText.Text = help
	reasonBack.Size = UDim2.fromOffset(390, if help == "" then 32 else 54)
	placeReason()
end

local function hideGhost()
	ghost.Parent = nil
	reasonBack.Visible = false
end
local function showGhost(id: string, boxes: { any }, frame: CFrame, color: Color3)
	if ghostKind ~= id then
		ghostKind = id
		ghost:ClearAllChildren()
		table.clear(ghostParts)
		for _, box in boxes do
			local part = Instance.new("Part")
			part.Anchored = true
			part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
			part.CastShadow = false
			part.Size = box[1] + Vector3.one * 0.06 -- 바꿔 지을 벽과 겹쳐도 보이게
			part.Shape = if box[3] == "Wedge" then Enum.PartType.Wedge else Enum.PartType.Block
			part.Material = Enum.Material.SmoothPlastic
			part.Transparency = if box[3] == "Door" or box[3] == "Glass" then 0.75 else 0.5
			part.Parent = ghost
			table.insert(ghostParts, { part, box[2] })
		end
	end
	for _, entry in ghostParts do
		entry[1].CFrame = frame * entry[2]
		entry[1].Color = color
	end
	ghost.Parent = workspace
end

-- 놓을 자리 ----------------------------------------------------------------
type Target = { X: number, Z: number, Level: number, Turn: number }

local function getRoot(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- 가리키는 곳: 마우스가 가리키는 방향과 발 높이의 평면이 만나는 점. 터치는 카메라가 보는 앞쪽
local function getAimPoint(root: BasePart): Vector3
	local camera = workspace.CurrentCamera
	local flat = Vector3.new(1, 0, 1)
	local direction, offset
	if isTouch then
		direction = camera.CFrame.LookVector * flat
		offset = if direction.Magnitude > 0.05 then direction.Unit * 8 else Vector3.zero
	else
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		local feet = root.Position.Y - 3
		if ray.Direction.Y < -0.02 and ray.Origin.Y > feet then
			offset = (ray.Origin + ray.Direction * ((feet - ray.Origin.Y) / ray.Direction.Y) - root.Position) * flat
		else
			direction = ray.Direction * flat -- 하늘을 가리키면 그쪽으로 가장 먼 곳
			offset = if direction.Magnitude > 0.05 then direction.Unit * AIM_DISTANCE else Vector3.zero
		end
	end
	if offset.Magnitude > AIM_DISTANCE then
		offset = offset.Unit * AIM_DISTANCE
	end
	return root.Position + offset
end

-- 철거하거나 벽 조명을 달 부품: 마우스(터치는 화면 가운데)가 가리키는 것
local demolishParams = RaycastParams.new()
demolishParams.FilterType = Enum.RaycastFilterType.Include
demolishParams.FilterDescendantsInstances = { folder }
local function findPiece(root: BasePart): Model?
	local camera = workspace.CurrentCamera
	local point = if isTouch then camera.ViewportSize / 2 else UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, demolishParams)
	local part: Instance? = if hit then hit.Instance else nil
	while part and part.Parent ~= folder do
		part = part.Parent
	end
	if not part or not part:IsA("Model") then
		return nil
	end
	local offset = (part:GetPivot().Position - root.Position) * Vector3.new(1, 0, 1)
	return if offset.Magnitude <= BuildCatalog.Reach then part else nil
end

-- 벽 조명: 가리킨 벽에서 내가 서 있는 쪽 면. 벽을 가리키지 않으면 가리킨 곳에서 가장 가까운 칸의 경계선
local function findLampTarget(root: BasePart, level: number, edge: Target): Target
	local model = findPiece(root)
	local info = model and BuildCatalog.ById[model:GetAttribute("Kind") or ""]
	local x, z, edgeTurn = edge.X, edge.Z, edge.Turn
	if model and info and info.IsLamp then -- 이미 달린 것
		return { X = model:GetAttribute("X"), Z = model:GetAttribute("Z"), Level = model:GetAttribute("Level"), Turn = model:GetAttribute("Turn") }
	elseif model and info and info.Place == "Edge" then
		x, z, level, edgeTurn = model:GetAttribute("X"), model:GetAttribute("Z"), model:GetAttribute("Level"), model:GetAttribute("Turn")
	end
	if edgeTurn == 0 then
		local isAfter = root.Position.X >= x * BuildCatalog.Cell
		return { X = if isAfter then x else x - 1, Z = z, Level = level, Turn = if isAfter then 1 else 3 }
	end
	local isAfter = root.Position.Z >= z * BuildCatalog.Cell
	return { X = x, Z = if isAfter then z else z - 1, Level = level, Turn = if isAfter then 0 else 2 }
end

local function findTarget(piece: any, root: BasePart): Target
	local point = getAimPoint(root)
	local x, z = BuildCatalog.GetCellAt(point)
	-- 내가 서 있는 층
	local myX, myZ = BuildCatalog.GetCellAt(root.Position)
	local floor = pieces[BuildCatalog.GetKey("Floor", myX, myZ, 1, 0)]
	local level = if floor then BuildCatalog.GetLevelAt(root.Position.Y - 3 - floor.Base) else 1
	if piece.Place == "Floor" or piece.Id == "UpperFloor" or piece.Id == "Stairs" then
		level = 1
	end
	if piece.Place == "Floor" or piece.Place == "Top" then
		return { X = x, Z = z, Level = level, Turn = 0 }
	elseif piece.Id == "Stairs" then
		return { X = x, Z = z, Level = level, Turn = turn }
	end
	-- 가장 가까운 경계선
	local fx, fz = point.X / BuildCatalog.Cell - x, point.Z / BuildCatalog.Cell - z
	local best, bestDistance = 1, math.huge
	for index, distance in { fz, fx, 1 - fz, 1 - fx } do -- BuildCatalog.Sides 와 같은 순서
		if distance < bestDistance then
			best, bestDistance = index, distance
		end
	end
	if piece.Place == "Chimney" then
		-- 이을 벽난로나 아래층 굴뚝이 있으면 그 자리에 맞춤
		local inside = pieces[BuildCatalog.GetKey("Inside", x, z, level, 0)]
		local below = pieces[BuildCatalog.GetKey("Chimney", x, z, 1, 0)]
		local joined = if inside and inside.Kind == "Fireplace" then inside elseif level == 2 then below else nil
		return { X = x, Z = z, Level = level, Turn = if joined then joined.Turn else best - 1 }
	end
	if piece.Place == "Inside" or piece.Place == "Storage" then
		return { X = x, Z = z, Level = level, Turn = best - 1 }
	end
	local side = BuildCatalog.Sides[best]
	local edge = { X = x + side.EdgeX, Z = z + side.EdgeZ, Level = level, Turn = side.EdgeTurn }
	return if piece.IsLamp then findLampTarget(root, level, edge) else edge
end

-- 가방과 가까운 공용상자의 재료를 합쳐서 보여 줌. 두 번째 값: 처음으로 모자란 재료의 Id, 세 번째 값: 모자란 재료를 모두 적은 글
local function describeCost(cost: { any }, position: Vector3): (string, string?, string)
	local sources = BuildCatalog.GetSources(player, position)
	local texts, lacks, missing = {}, {}, nil
	for _, entry in cost do
		local have = BuildCatalog.CountIn(sources, entry[1])
		table.insert(texts, string.format("%s %d/%d", Inventory.Items[entry[1]].Icon, have, entry[2]))
		if have < entry[2] then
			missing = missing or entry[1]
			table.insert(lacks, string.format("%s %d개", Inventory.Items[entry[1]].Name, entry[2] - have))
		end
	end
	return table.concat(texts, "  ") .. (if #sources > 1 then " (📦 포함)" else ""), missing, table.concat(lacks, ", ") .. " 더 필요해요"
end

-- 창문이 필요한 부품의 버튼에는 가까운 공용상자에 있는 창문 수를 표시
local function refreshWindowCount(position: Vector3)
	local count: number? = nil
	for _, id in { "WindowWall", "StoneWindow", "GraniteWindow" } do
		local button = buttons[id]
		if button then
			count = count or BuildCatalog.CountIn(BuildCatalog.GetSources(player, position), "Window")
			local label = button:FindFirstChild("Label") :: TextLabel
			label.Text = string.format("%s (%d)", BuildCatalog.ById[id].Name, count :: number)
			label.TextColor3 = if count == 0 then RED else WHITE
		end
	end
end

-- 가리킨 부품을 철거할 수 없는 까닭과 해결 방법. 철거할 수 있으면 nil (서버의 checkRemove 와 같은 규칙)
local function getRemoveProblem(model: Model): (string?, string?)
	if not BuildCatalog.IsHoldingTool(player) then
		return "망치를 손에 들어야 철거할 수 있어요", nil
	end
	for _, item in model:GetDescendants() do
		if CollectionService:HasTag(item, "SharedChest") and Inventory.CountAll(item) > 0 then
			return "공용상자를 비워야 철거할 수 있어요", nil
		end
	end
	local held = BuildCatalog.GetHeld(pieces, model:GetAttribute("Key") or "")
	if held then
		return "다른 부품을 받치고 있어요", string.format("받치고 있는 %s부터 철거하세요", held.Name)
	end
	return nil, nil
end

-- 화면 갱신. 규칙 확인은 1초에 10번이면 충분함
local target: Target? = nil
local demolishTarget: Model? = nil
local function refresh()
	local root = getRoot()
	target, demolishTarget = nil, nil
	if not root then
		hideGhost()
		outline.Enabled = false
		return
	end
	refreshWindowCount(root.Position)
	if selected == "Demolish" then
		hideGhost()
		demolishTarget = findPiece(root)
		outline.Adornee = demolishTarget
		outline.Enabled = demolishTarget ~= nil
		local kind = demolishTarget and BuildCatalog.ById[demolishTarget:GetAttribute("Kind") or ""]
		local hasTool = BuildCatalog.IsHoldingTool(player)
		info.TextColor3 = if hasTool then WHITE else RED
		info.Text = if not hasTool then "망치를 손에 들어야 철거할 수 있어요" elseif kind then string.format(if kind.IsLamp then "철거: %s · 그대로 돌려받아요" else "철거: %s · 쓴 재료의 3분의 2를 돌려받아요", kind.Name) else "철거할 부품을 가리키세요"
		if demolishTarget and kind then
			local problem, hint = getRemoveProblem(demolishTarget)
			showReason(problem, hint, demolishTarget:GetPivot().Position + Vector3.new(0, if kind.Place == "Floor" then 2 else 6, 0))
		end
		return
	end
	outline.Enabled = false
	if selected == "" then
		hideGhost()
		info.TextColor3 = WHITE
		info.Text = "어떤 재료로 지을지 고르세요"
		return
	end
	local hasTool = BuildCatalog.IsHoldingTool(player)
	local piece = BuildCatalog.ById[selected]
	local at = findTarget(piece, root)
	target = at
	local reason, base, isUpgrade = BuildCatalog.Check(pieces, piece, at.X, at.Z, at.Level, at.Turn)
	local level = SkillCatalog.GetLevel(player, "Build")
	local costText, missing, lackText = describeCost(BuildCatalog.GetCost(piece, level, isUpgrade), root.Position)
	info.Text = string.format("%s%s · %s · %.1f초", piece.Name, if isUpgrade then (if piece.IsGranite then " (화강암으로 바꾸기)" else " (돌로 바꾸기)") else "", costText, BuildCatalog.GetSeconds(piece, level) / BuildCatalog.GetToolWork(player))
	local problem = if not hasTool then "망치를 손에 들어야 해요"
		elseif player:GetAttribute("InCave") then "동굴 안에는 지을 수 없어요"
		elseif folder:GetAttribute("IsFull") and not isUpgrade then "이 섬에는 더 지을 수 없어요"
		elseif reason then reason elseif missing == "Window" then "공용상자에 창문이 없어요" elseif missing == "WallLamp" then "벽 조명이 없어요" elseif missing then "재료가 모자라요" else nil
	local isBad = problem ~= nil
	info.TextColor3 = if isBad then RED else WHITE
	local height = base or (BuildCatalog.GetGround(root.Position.X, root.Position.Z) or root.Position.Y - 3) + 0.4
	local boxes, shapeName = BuildCatalog.GetBoxes(pieces, piece, at.X, at.Z, at.Level, at.Turn)
	local frame = BuildCatalog.GetFrame(piece, at.X, at.Z, at.Level, at.Turn, height)
	showGhost(shapeName, boxes, frame, if isBad then BAD_COLOR elseif isUpgrade then UPGRADE_COLOR else OK_COLOR)
	showReason(problem, if problem == "재료가 모자라요" then lackText else nil, frame.Position + Vector3.new(0, if piece.Place == "Floor" then 2 else 6, 0))
end

local function isBuilding(): boolean
	return (player:GetAttribute("BuildEndsAt") or 0) > workspace:GetServerTimeNow()
end

local function act()
	if isBuilding() then
		if isTouch then
			PlayerAction:FireServer("CancelBuild") -- 짓는 동안에는 같은 버튼이 취소 버튼이 됨
		end
		return
	end
	refresh()
	if demolishTarget then
		PlayerAction:FireServer("Demolish", demolishTarget)
	elseif target then
		PlayerAction:FireServer("Build", selected, target.X, target.Z, target.Level, target.Turn)
	end
end

local actButton: TextButton? = nil
if isTouch then -- 터치: 화면을 누르면 시점이 돌아가므로 따로 버튼을 둠
	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(0, 1) -- 오른쪽 위에는 버튼 묶음이 있으므로 왼쪽에
	button.Position = UDim2.new(0, 0, 0, -8)
	button.Size = UDim2.fromOffset(120, 54)
	button.BackgroundColor3 = Color3.fromRGB(46, 125, 80)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 18
	button.TextColor3 = WHITE
	button.Text = "🔨 하기"
	button.Parent = panel
	addCorner(button, 10)
	button.Activated:Connect(act)
	actButton = button
end

-- 켜고 끄기 ----------------------------------------------------------------
-- 망치를 장착한 칸
local function findHammer(): string?
	for _, slotId in { "Gear1", "Gear2", "Gear3" } do
		local id, durability = Inventory.GetEquipped(player, slotId)
		if Inventory.GetKind(id) == BuildCatalog.Tool and durability > 0 then
			return slotId
		end
	end
	return nil
end

local function update()
	local isOn = player:GetAttribute("BuildMode") == true
	gui.Enabled = isOn
	if not isOn then
		hideGhost()
		outline.Enabled = false
		target, demolishTarget = nil, nil
		return
	end
	openPage("Home") -- 켤 때마다 재료 고르기부터
	local held = player:GetAttribute("HeldSlot") or ""
	if not BuildCatalog.IsHoldingTool(player) then
		local hammerSlot = findHammer()
		if hammerSlot then
			PlayerAction:FireServer("Hold", hammerSlot)
		elseif held ~= "" then
			PlayerAction:FireServer("Hold", held) -- 망치가 없으면 클릭할 때 쏘지 않게 손에 든 것을 내림
		end
	end
	refresh()
end
player:GetAttributeChangedSignal("BuildMode"):Connect(update)
player:GetAttributeChangedSignal("HeldSlot"):Connect(function()
	if (player:GetAttribute("HeldSlot") or "") ~= "" and not BuildCatalog.IsHoldingTool(player) then
		stop() -- 다른 장비를 들면 건축을 끝냄
	end
end)
player:GetAttributeChangedSignal("OpenWindow"):Connect(function()
	if (player:GetAttribute("OpenWindow") or "") ~= "" then
		stop()
	end
end)

UserInputService.InputBegan:Connect(function(input, handled)
	if handled or not gui.Enabled then
		return
	end
	if input.KeyCode == Enum.KeyCode.R then
		rotate()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then -- 오른쪽 버튼을 누른 채면 전진 (MoveControl)
		act()
	end
end)

-- 짓는 중 오른쪽 클릭으로 취소. 짧게 누르고, 그동안 시점이 거의 돌지 않았을 때만
local rightPressedAt, rightLook = 0, Vector3.zero
UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		rightPressedAt, rightLook = os.clock(), workspace.CurrentCamera.CFrame.LookVector
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton2 or not isBuilding() or player:GetAttribute("ModalOpen") then
		return
	end
	if os.clock() - rightPressedAt < 0.4 and workspace.CurrentCamera.CFrame.LookVector:Dot(rightLook) > 0.998 then
		PlayerAction:FireServer("CancelBuild")
	end
end)

local sinceRefresh = 0
RunService.Heartbeat:Connect(function(dt)
	if not gui.Enabled then
		return
	end
	if player:GetAttribute("Downed") or workspace:GetAttribute("Phase") == "Over" then
		stop()
		return
	end
	local left = (player:GetAttribute("BuildEndsAt") or 0) - workspace:GetServerTimeNow()
	progressBack.Visible = left > 0
	if actButton then
		actButton.Text = if left > 0 then "✖ 취소" else "🔨 하기"
	end
	if left > 0 then
		reasonBack.Visible = false -- 짓거나 부수는 동안에는 이전 설명을 감춤
		info.TextColor3 = WHITE
		if selected == "Demolish" then
			info.Text = if isTouch then "부수는 중 · 취소 버튼을 누르면 멈춰요" else "부수는 중 · 오른쪽 클릭: 취소"
		else
			info.Text = if isTouch then "짓는 중 · 취소 버튼을 누르면 멈춰요" else "짓는 중 · 오른쪽 클릭: 취소"
		end
		progress.Size = UDim2.fromScale(math.clamp(1 - left / math.max(0.1, player:GetAttribute("BuildSeconds") or 1), 0, 1), 1)
		return -- 짓는 동안 미리보기는 그 자리에 둠
	end
	sinceRefresh += dt
	if sinceRefresh >= 0.1 then
		sinceRefresh = 0
		refresh()
	end
end)
