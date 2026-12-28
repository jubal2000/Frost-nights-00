-- StarterPlayer -> StarterPlayerScripts -> BuildUI (LocalScript)
-- 로컬 파일: src/client/BuildUI.client.luau
--
-- 건축 모드: X 키나 스킬 창의 "건축하기"로 켜고 끔 (내 플레이어 속성 BuildMode)
--   먼저 재료(나무, 돌, 화강암)를 고르면 그 재료의 부품 목록이 나옴. "뒤로"를 누르면 재료 고르기로 돌아감
--   아래 목록에서 부품을 고르면 놓일 자리에 미리보기가 보임. 초록 = 지을 수 있음, 파랑 = 돌이나 화강암으로 바꾸기, 빨강 = 안 됨
--   망치를 손에 들어야 함. 켜면 장비 칸의 망치를 자동으로 듦
--   왼쪽 클릭: 짓기(철거), R: 돌리기(계단). 터치 기기는 버튼으로. 층은 내가 서 있는 층을 따라감
--   짓는 중 오른쪽 클릭: 취소 (누른 채 시점을 돌리는 것은 취소가 아님)
--   표시와 요청만 하고, 정말 지을 수 있는지는 서버의 BuildService 가 같은 규칙으로 다시 판단

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local BuildCatalog = require(ReplicatedStorage:WaitForChild("BuildCatalog"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget")) -- 임무의 버튼 안내가 가리킬 이름표
local folder = workspace:WaitForChild("Buildings")

local BACKGROUND, BUTTON, SELECTED = Color3.fromRGB(18, 24, 34), Color3.fromRGB(38, 48, 64), Color3.fromRGB(180, 120, 40)
local WHITE, RED = Color3.new(1, 1, 1), Color3.fromRGB(252, 165, 165)
local OK_COLOR, UPGRADE_COLOR, BAD_COLOR = Color3.fromRGB(74, 222, 128), Color3.fromRGB(96, 165, 250), Color3.fromRGB(248, 80, 80)
local AIM_DISTANCE = 18 -- 몸에서 이 거리 안의 자리를 고름
local COLUMNS, WIDTH, HEIGHT, GAP = 8, 92, 48, 5
local PANEL = Vector2.new(COLUMNS * (WIDTH + GAP) + GAP + 8, 2 * (HEIGHT + GAP) + GAP + 34)
local SQUARE = 2 * (HEIGHT + GAP) - GAP -- 첫 화면의 정사각형 버튼 한 변 (작은 버튼 두 줄 높이)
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
panel.Size = UDim2.fromOffset(PANEL.X, PANEL.Y)
panel.BackgroundColor3 = BACKGROUND
panel.BackgroundTransparency = 0.2
panel.Active = true
panel.Parent = gui
addCorner(panel, 10)
local scale = Instance.new("UIScale")
scale.Parent = panel
local function fitScreen()
	-- 장비 칸 위에 놓음. 화면이 좁으면 장비 칸이 위로 올라가 있으므로 함께 올림 (GearBar 와 같은 기준)
	local isNarrow = gui.AbsoluteSize.X / 2 - 134 < MenuButtons.Width + 8 and not isTouch
	local isBesideButtons = gui.AbsoluteSize.X / 2 - PANEL.X / 2 < MenuButtons.Width + 8 -- 양옆 아래의 버튼과 겹치면 그 위로
	panel.Position = UDim2.new(0.5, 0, 1, if isNarrow then -292 elseif isBesideButtons then -208 else -108)
	scale.Scale = math.clamp((gui.AbsoluteSize.X - 16) / PANEL.X, 0.4, 1)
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
-- isSquare: 첫 화면의 큰 정사각형 버튼 (한 줄로 놓음)
local function addButton(id: string, text: string, onClick: () -> (), isSquare: boolean?)
	local button = Instance.new("TextButton")
	if isSquare then
		button.Position = UDim2.fromOffset(4 + GAP + buttonCount * (SQUARE + GAP), 32)
		button.Size = UDim2.fromOffset(SQUARE, SQUARE)
	else
		button.Position = UDim2.fromOffset(4 + GAP + (buttonCount % COLUMNS) * (WIDTH + GAP), 32 + buttonCount // COLUMNS * (HEIGHT + GAP))
		button.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	end
	button.BackgroundColor3 = BUTTON
	button.Font = Enum.Font.GothamBold
	button.TextSize = if isSquare then 17 else 12
	button.TextColor3 = WHITE
	button.Text = text
	button.Parent = panel
	addCorner(button, 8)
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
	-- 첫 화면은 정사각형 버튼 5개(나무, 돌, 화강암, 철거, 끝내기)에 맞춰 창을 좁힘
	panel.Size = UDim2.fromOffset(if isHome then 5 * (SQUARE + GAP) + GAP + 8 else PANEL.X, PANEL.Y)
	if isHome then
		addButton("Wood", "🪵\n나무 건축", function()
			openPage("Wood")
		end, true)
		addButton("Stone", "🪨\n돌 건축", function()
			openPage("Stone")
		end, true)
		addButton("Granite", "🗿\n화강암 건축", function()
			openPage("Granite")
		end, true)
	else
		addButton("Back", "◀\n뒤로", function()
			openPage("Home")
		end)
		for _, piece in BuildCatalog.List do
			if BuildCatalog.GetMaterial(piece) == page then
				first = if first == "" then piece.Id else first
				addButton(piece.Id, piece.Icon .. "\n" .. piece.Name, function()
					select(piece.Id)
				end)
			end
		end
	end
	addButton("Demolish", "🔨\n철거", function()
		select("Demolish")
	end, isHome)
	if page == "Wood" then -- 돌리는 부품은 계단뿐
		addButton("Rotate", if isTouch then "🔄\n돌리기" else "🔄\n돌리기 (R)", rotate)
	end
	addButton("Stop", if isTouch then "✖\n끝내기" else "✖\n끝내기 (X)", stop, isHome)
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

local function hideGhost()
	ghost.Parent = nil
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

local function findTarget(piece: any, root: BasePart): Target
	local point = getAimPoint(root)
	local x, z = BuildCatalog.GetCellAt(point)
	-- 내가 서 있는 층
	local myX, myZ = BuildCatalog.GetCellAt(root.Position)
	local floor = pieces[BuildCatalog.GetKey("Floor", myX, myZ, 1, 0)]
	local level = if floor and root.Position.Y - 3 - floor.Base > 8 then 2 else 1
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
	return { X = x + side.EdgeX, Z = z + side.EdgeZ, Level = level, Turn = side.EdgeTurn }
end

-- 철거할 부품: 마우스(터치는 화면 가운데)가 가리키는 것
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

-- 가방과 가까운 공용상자의 재료를 합쳐서 보여 줌. 두 번째 값: 처음으로 모자란 재료의 Id
local function describeCost(cost: { any }, position: Vector3): (string, string?)
	local sources = BuildCatalog.GetSources(player, position)
	local texts, missing = {}, nil
	for _, entry in cost do
		local have = BuildCatalog.CountIn(sources, entry[1])
		table.insert(texts, string.format("%s %d/%d", Inventory.Items[entry[1]].Icon, have, entry[2]))
		missing = missing or (if have < entry[2] then entry[1] else nil)
	end
	return table.concat(texts, "  ") .. (if #sources > 1 then " (📦 포함)" else ""), missing
end

-- 창문이 필요한 부품의 버튼에는 가까운 공용상자에 있는 창문 수를 표시
local function refreshWindowCount(position: Vector3)
	local count: number? = nil
	for _, id in { "WindowWall", "StoneWindow", "GraniteWindow" } do
		local button = buttons[id]
		if button then
			count = count or BuildCatalog.CountIn(BuildCatalog.GetSources(player, position), "Window")
			button.Text = string.format("%s %s\n%d개 가능", BuildCatalog.ById[id].Icon, BuildCatalog.ById[id].Name, count :: number)
			button.TextColor3 = if count == 0 then RED else WHITE
		end
	end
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
		info.Text = if not hasTool then "망치를 손에 들어야 철거할 수 있어요" elseif kind then string.format("철거: %s · 쓴 재료의 3분의 2를 돌려받아요", kind.Name) else "철거할 부품을 가리키세요"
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
	local costText, missing = describeCost(BuildCatalog.GetCost(piece, level, isUpgrade), root.Position)
	info.Text = string.format("%s%s · %s · %.1f초%s", piece.Name, if isUpgrade then (if piece.IsGranite then " (화강암으로 바꾸기)" else " (돌로 바꾸기)") else "", costText, BuildCatalog.GetSeconds(piece, level) / BuildCatalog.GetToolWork(player),
		if not hasTool then " · 망치를 손에 들어야 해요" elseif reason then " · " .. reason elseif missing == "Window" then " · 공용상자에 창문이 없어요" elseif missing then " · 재료가 모자라요" else "")
	local isBad = reason ~= nil or missing ~= nil or not hasTool
	info.TextColor3 = if isBad then RED else WHITE
	local height = base or (BuildCatalog.GetGround(root.Position.X, root.Position.Z) or root.Position.Y - 3) + 0.4
	local boxes, shapeName = BuildCatalog.GetBoxes(pieces, piece, at.X, at.Z, at.Level, at.Turn)
	showGhost(shapeName, boxes, BuildCatalog.GetFrame(piece, at.X, at.Z, at.Level, at.Turn, height), if isBad then BAD_COLOR elseif isUpgrade then UPGRADE_COLOR else OK_COLOR)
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
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, 0, 0, -8)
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
