-- StarterPlayer -> StarterPlayerScripts -> TutorialUI (LocalScript)
-- 로컬 파일: src/client/TutorialUI.client.luau
--
-- 임무(튜토리얼) 화면 (표시와 알림만. 진행과 보상은 서버의 TutorialService, 문구는 ReplicatedStorage 의 TutorialSteps)
--   왼쪽의 임무 카드: 몇 번째 임무인지와 단계(●●○), 제목, 한 줄 요약, 지금 할 일, 필요한 재료의 개수, 가야 할 곳의 방향과 거리만
--   설명 창: 카드의 "설명 보기"를 누르면 방법, 필요한 이유, 용어, 보상, 건너뛰기까지 모두 나옴
--   버튼 안내: 지금 눌러야 할 버튼을 노란 테두리와 화살표로 가리킴. 추락 안내의 "튜토리얼 보기"를 끄면 나오지 않음 (속성 TutorialGuideOff)
--   할 일: 임무마다 한 번 화면을 가리는 패널(ModalPanel)로 나오고, 확인을 눌러야 계속할 수 있음
--   가운데: 임무가 시작될 때의 짧은 설명, 마쳤을 때의 보상, 포만감과 기력이 변하는 모습을 크게 보여 주는 게이지
--   가야 할 자리에는 표식이 떠 있음. 내 임무만 내 화면에 보임

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local TutorialSteps = require(ReplicatedStorage:WaitForChild("TutorialSteps"))
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget")) -- 임무의 버튼 안내가 가리킬 이름표
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local ModalPanel = require(script.Parent:WaitForChild("ModalPanel")) -- 확인을 누를 때까지 다른 조작을 막는 패널

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local WHITE = Color3.new(1, 1, 1)
local GRAY = Color3.fromRGB(148, 163, 184)
local YELLOW = Color3.fromRGB(253, 224, 71)
local GREEN = Color3.fromRGB(134, 239, 172)
local BANNER_SECONDS = 3.5 -- 보상을 보여 주는 시간
local FOCUS_SECONDS = 4.5 -- 게이지를 크게 보여 주는 시간

local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local gui = Instance.new("ScreenGui")
gui.Name = "TutorialUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 4 -- 가방과 제작 창보다 뒤
gui.Parent = player:WaitForChild("PlayerGui")

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

-- 위에서 아래로 쌓이고 내용에 맞춰 높이가 늘어나는 상자
local function makeBox(width: number, anchor: Vector2, position: UDim2, color: Color3): Frame
	local box = Instance.new("Frame")
	box.AnchorPoint = anchor
	box.Position = position
	box.Size = UDim2.fromOffset(width, 0)
	box.AutomaticSize = Enum.AutomaticSize.Y
	box.BackgroundColor3 = BACKGROUND
	box.BackgroundTransparency = 0.15
	box.Visible = false
	box.Parent = gui
	addCorner(box, 12)
	local border = Instance.new("UIStroke")
	border.Color = color
	border.Thickness = 1.5
	border.Transparency = 0.3
	border.Parent = box
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 10), UDim.new(0, 12)
	padding.Parent = box
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 5)
	layout.Parent = box
	return box
end

-- 너비에 맞춰 줄이 바뀌는 글자
local function addText(parent: Instance, order: number, textSize: number, color: Color3, isCentered: boolean?): TextLabel
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.Size = UDim2.fromScale(1, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = color
	label.TextWrapped = true
	label.TextXAlignment = if isCentered then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
	label.Text = ""
	label.Parent = parent
	return label
end

local function addButton(parent: Instance, text: string, size: UDim2, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Size = size
	button.BackgroundColor3 = color
	button.Font = Enum.Font.GothamBold
	button.TextSize = 13
	button.TextColor3 = WHITE
	button.Text = text
	button.Parent = parent
	addCorner(button, 8)
	return button
end

-- 보상 목록: 아이템 그림과 이름을 가로로
local function fillRewards(row: Frame, rewards: { any })
	for _, child in row:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	for index, reward in rewards do
		local item = Inventory.Items[reward.Id]
		local icon = addText(row, index * 3, 18, WHITE)
		icon.Size = UDim2.fromOffset(24, 22)
		icon.AutomaticSize = Enum.AutomaticSize.None
		ItemIcon.Set(icon, reward.Id, item.Icon)
		local name = addText(row, index * 3 + 1, 14, YELLOW)
		name.TextWrapped = false
		name.Size = UDim2.fromOffset(0, 22)
		name.AutomaticSize = Enum.AutomaticSize.X
		name.Text = item.Name
		if reward.Count > 1 then
			local count = addText(row, index * 3 + 2, 14, YELLOW)
			count.TextWrapped = false
			count.Size = UDim2.fromOffset(0, 22)
			count.AutomaticSize = Enum.AutomaticSize.X
			count.Text = "x" .. reward.Count
		end
	end
	row.Visible = #rewards > 0
end
local function addRow(parent: Instance, order: number, alignment: Enum.HorizontalAlignment): Frame
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, 0, 0, 22)
	row.BackgroundTransparency = 1
	row.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = alignment
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 5)
	layout.Parent = row
	return row
end

-- 패널에 쓰는 임무의 제목. 예: "미션1 - 추락" (모양을 바꾸면 tools/make_translations.py 도)
local function getTitle(mission: number): string
	return string.format("미션%d - %s", mission, TutorialSteps[mission].Title)
end

-- 임무 카드 -------------------------------------------------------------------
local card = makeBox(if isTouch then 200 else 270, Vector2.zero, if isTouch then UDim2.fromOffset(12, 8) else UDim2.new(0, 16, 0.2, 0), YELLOW)
local numberLabel = addText(card, 1, 12, GRAY)
local titleLabel = addText(card, 2, 17, YELLOW)
local summaryLabel = addText(card, 3, 13, Color3.fromRGB(203, 213, 225))
local taskLabel = addText(card, 4, 15, WHITE)
local detailLabel = addText(card, 5, 14, GREEN)
local wayRow = addRow(card, 6, Enum.HorizontalAlignment.Left)
local wayArrow = addText(wayRow, 1, 20, YELLOW)
wayArrow.AutomaticSize = Enum.AutomaticSize.None
wayArrow.Size = UDim2.fromOffset(22, 22)
wayArrow.TextXAlignment = Enum.TextXAlignment.Center
wayArrow.Text = "↑"
local wayLabels = {} -- 이름과 거리
for index = 1, 2 do
	local label = addText(wayRow, index + 1, 14, YELLOW)
	label.TextWrapped = false
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 22)
	wayLabels[index] = label
end
local helpButton = addButton(card, "설명 보기", UDim2.new(1, 0, 0, 26), Color3.fromRGB(51, 78, 122))
helpButton.LayoutOrder = 7

-- 임무 설명 -------------------------------------------------------------------
local intro = makeBox(if isTouch then 340 else 460, Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0.2, 0), YELLOW)
local introTitle = addText(intro, 1, 20, YELLOW, true)
local introText = addText(intro, 2, 15, WHITE, true)
introText.LineHeight = 1.25
local introButton = addButton(intro, "확인", UDim2.fromOffset(120, 34), Color3.fromRGB(37, 99, 235))
introButton.LayoutOrder = 14
introButton.TextSize = 15
introButton.Activated:Connect(function()
	intro.Visible = false
end)
-- 아래는 "설명 보기"로 열었을 때만 나옴: 지금 단계의 방법, 필요한 이유, 용어, 보상
local detailParts: { GuiObject } = {}
local function addSection(order: number, title: string, color: Color3): TextLabel
	local titleText = addText(intro, order, 13, YELLOW)
	titleText.Text = title
	local label = addText(intro, order + 1, 14, color)
	table.insert(detailParts, titleText)
	table.insert(detailParts, label)
	return label
end
local hintLabel = addSection(3, "👉 방법", WHITE)
local whyLabel = addSection(5, "💡 왜 필요할까요?", Color3.fromRGB(226, 232, 240))
local termLabels = { addSection(7, "📖 용어", Color3.fromRGB(186, 230, 253)), addText(intro, 9, 14, Color3.fromRGB(186, 230, 253)) }
local rewardTitle = addText(intro, 10, 13, YELLOW)
rewardTitle.Text = "보상"
local rewardRow = addRow(intro, 11, Enum.HorizontalAlignment.Left)
-- 버튼 안내를 볼지 고르는 체크. 추락 안내와, "설명 보기"로 연 설명에 나옴
local guideCheck = addButton(intro, "", UDim2.fromOffset(170, 30), Color3.fromRGB(38, 48, 64))
guideCheck.LayoutOrder = 12
guideCheck.TextSize = 14
local guideNote = addText(intro, 13, 12, GRAY, true)
guideNote.Text = "끄면 눌러야 할 버튼을 알려 주는 표시가 나오지 않아요."
local function drawCheck()
	local isOff = player:GetAttribute("TutorialGuideOff") == true
	guideCheck.Text = if isOff then "⬜ 튜토리얼 보기" else "✅ 튜토리얼 보기"
	guideCheck.TextColor3 = if isOff then GRAY else WHITE
end
guideCheck.Activated:Connect(function()
	local isOff = player:GetAttribute("TutorialGuideOff") ~= true
	player:SetAttribute("TutorialGuideOff", isOff) -- 내 화면에는 바로
	PlayerAction:FireServer("TutorialGuide", not isOff)
end)
player:GetAttributeChangedSignal("TutorialGuideOff"):Connect(drawCheck)
drawCheck()
local skipButton = addButton(intro, "모두 건너뛰기", UDim2.fromOffset(120, 26), Color3.fromRGB(51, 60, 76))
skipButton.LayoutOrder = 15

-- 화면이 낮으면 위로 올리고, 그래도 넘치면 줄임
local introScale = Instance.new("UIScale")
introScale.Parent = intro
local function fitIntro()
	local screen, height = gui.AbsoluteSize.Y, intro.AbsoluteSize.Y / introScale.Scale
	if screen > 0 and height > 0 then
		introScale.Scale = math.clamp((screen - 16) / height, 0.4, 1)
		intro.Position = UDim2.new(0.5, 0, 0, math.clamp(screen - height * introScale.Scale - 8, 8, math.max(8, screen * 0.2)))
	end
end
intro:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitIntro)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitIntro)

-- step: 지금 단계. 있으면 자세한 내용까지 보여 줌. hasOptions: 튜토리얼 보기 체크와 건너뛰기를 보여 줄지
local function showIntro(title: string, text: string, hasOptions: boolean, step: any?, reward: { any }?)
	introTitle.Text = title
	introText.Text = text
	for _, part in detailParts do
		part.Visible = step ~= nil
	end
	termLabels[2].Visible = step ~= nil and step.Terms[2] ~= nil
	rewardTitle.Visible, rewardRow.Visible = false, false
	if step then
		hintLabel.Text = if isTouch and step.Touch then step.Touch else step.Hint
		whyLabel.Text = step.Why
		termLabels[1].Text, termLabels[2].Text = step.Terms[1], step.Terms[2] or ""
		fillRewards(rewardRow, reward or {})
		rewardTitle.Visible = rewardRow.Visible
	end
	guideCheck.Visible, guideNote.Visible, skipButton.Visible = hasOptions, hasOptions, hasOptions
	intro.Visible = true
end

-- 보상 ------------------------------------------------------------------------
local banner = makeBox(340, Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0.24, 0), GREEN)
local bannerTitle = addText(banner, 1, 20, GREEN, true)
bannerTitle.Text = "✅ 임무 완료!"
local bannerName = addText(banner, 2, 15, WHITE, true)
local bannerRow = addRow(banner, 3, Enum.HorizontalAlignment.Center)
local bannerUntil = 0

-- 게이지 클로즈업 ---------------------------------------------------------------
local STATS = {
	Hunger = { Name = "🍗 포만감", Color = Color3.fromRGB(251, 146, 60) },
	Stamina = { Name = "⚡ 기력", Color = Color3.fromRGB(250, 204, 21) },
}
local gauge = makeBox(420, Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0.5, 0), WHITE)
local gaugeName = addText(gauge, 1, 22, WHITE, true)
local gaugeBack = Instance.new("Frame")
gaugeBack.LayoutOrder = 2
gaugeBack.Size = UDim2.new(1, 0, 0, 34)
gaugeBack.BackgroundColor3 = Color3.fromRGB(38, 48, 64)
gaugeBack.Parent = gauge
addCorner(gaugeBack, 8)
local gaugeBefore = Instance.new("Frame") -- 변하기 전의 값
gaugeBefore.BackgroundTransparency = 0.55
gaugeBefore.Parent = gaugeBack
addCorner(gaugeBefore, 8)
local gaugeBar = Instance.new("Frame")
gaugeBar.ZIndex = 2
gaugeBar.Parent = gaugeBack
addCorner(gaugeBar, 8)
local gaugeValue = addText(gauge, 3, 24, WHITE, true)
local gaugeNumber = 0 -- 새로 보여 줄 때마다 늘어남. 앞서 보여 주던 것은 멈춤

local function drawGauge(stat: string, value: number, from: number)
	local info = STATS[stat]
	local change = math.round(value) - math.round(from)
	gaugeName.Text = info.Name
	gaugeBar.BackgroundColor3 = info.Color
	gaugeBefore.BackgroundColor3 = if change < 0 then Color3.fromRGB(248, 113, 113) else info.Color
	gaugeBefore.Size = UDim2.fromScale(math.clamp(math.max(from, value) / 100, 0, 1), 1)
	gaugeBar.Size = UDim2.fromScale(math.clamp(math.min(value, 100) / 100, 0, 1), 1)
	gaugeValue.Text = string.format("%d (%s%d)", math.round(value), if change >= 0 then "+" else "", change)
	gaugeValue.TextColor3 = if change < 0 then Color3.fromRGB(252, 165, 165) else GREEN
end

local function showFocus(stat: string, from: number, to: number)
	gaugeNumber += 1
	local number = gaugeNumber
	gauge.Visible = true
	local startedAt = os.clock()
	while os.clock() - startedAt < FOCUS_SECONDS do
		local t = TweenService:GetValue(math.clamp((os.clock() - startedAt - 0.5) / 1.8, 0, 1), Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		drawGauge(stat, from + (to - from) * t, from)
		task.wait()
		if number ~= gaugeNumber then
			return
		end
	end
	gauge.Visible = false
end

-- 불 앞에서 쉬는 임무: 쉬는 동안 차오르는 기력을 계속 보여 줌
local function followRest()
	gaugeNumber += 1
	local number = gaugeNumber
	local from = player:GetAttribute("Stamina") or 0
	local leaveAt: number? = nil -- 임무를 마친 뒤에도 잠깐 더 보여 줌
	gauge.Visible = true
	while number == gaugeNumber and player:GetAttribute("Resting") == "Fire" do
		drawGauge("Stamina", player:GetAttribute("Stamina") or 0, from)
		if player:GetAttribute("TutorialMission") ~= 6 then
			leaveAt = leaveAt or os.clock() + 2.5
			if os.clock() >= (leaveAt :: number) then
				break
			end
		end
		task.wait(0.1)
	end
	if number == gaugeNumber then
		gauge.Visible = false
	end
end

-- 가야 할 자리의 표식 -----------------------------------------------------------
local point = Instance.new("Part")
point.Name = "TutorialTarget"
point.Anchored = true
point.CanCollide, point.CanQuery, point.CanTouch = false, false, false
point.Transparency = 1
point.Size = Vector3.one * 0.2
local marker = Instance.new("BillboardGui")
marker.Name = "TutorialMarker"
marker.Adornee = point
marker.AlwaysOnTop = true
marker.Size = UDim2.fromOffset(180, 68)
marker.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
marker.Enabled = false
marker.Parent = gui
local markerTexts = {}
for index, info in { { 0, 20, 14 }, { 20, 18, 13 }, { 36, 24, 24 } } do -- 이름, 거리, 화살표
	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromOffset(0, info[1])
	label.Size = UDim2.new(1, 0, 0, info[2])
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = info[3]
	label.TextColor3 = YELLOW
	label.TextStrokeTransparency = 0.3
	label.Text = "▼"
	label.Parent = marker
	markerTexts[index] = label
end

-- 가야 할 곳의 사물(내 여행가방, 주울 것, 모닥불)에 노란 테두리를 두름. 벽에 가려도 보임
local glow = Instance.new("Highlight")
glow.FillColor, glow.OutlineColor = YELLOW, YELLOW
glow.FillTransparency = 0.75
glow.Enabled = false
glow.Parent = gui
local glowPosition: Vector3? = nil
local function findObject(position: Vector3): Instance?
	local world = workspace:FindFirstChild("FrostWorld")
	for _, model in if world then world:GetChildren() else {} do
		if model.Name == "MySuitcase" and model:GetAttribute("OwnerId") == player.UserId and ((model :: Model):GetPivot().Position - position).Magnitude < 3 then
			return model
		end
	end
	for _, part in workspace:GetPartBoundsInRadius(position, 1.5) do
		if part:GetAttribute("Pickup") then
			return part
		end
	end
	for _, source in CollectionService:GetTagged("FireSource") do
		if source:IsA("PVInstance") and (source:GetPivot().Position - position).Magnitude < 4 then
			return source
		end
	end
	return nil
end
local function updateGlow(target: Vector3?)
	if target ~= glowPosition or (target and not (glow.Adornee and glow.Adornee.Parent)) then
		glowPosition = target
		glow.Adornee = if target then findObject(target) else nil
	end
	glow.Enabled = glow.Adornee ~= nil
end

local function updateWay()
	local target = player:GetAttribute("TutorialTarget")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local isShown = card:GetAttribute("IsActive") == true and target ~= nil and root ~= nil
	marker.Enabled = isShown
	wayRow.Visible = isShown
	point.Parent = if isShown then workspace else nil
	updateGlow(if isShown then target else nil)
	if not isShown or not target or not root then
		return
	end
	point.Position = target
	local offset = (target - root.Position) * Vector3.new(1, 0, 1)
	local distance = string.format("%dm", math.round(offset.Magnitude))
	local name = player:GetAttribute("TutorialTargetName") or ""
	markerTexts[1].Text, markerTexts[2].Text = name, distance
	wayLabels[1].Text, wayLabels[2].Text = name, distance
	-- 화살표: 지금 보는 방향을 기준으로
	local look = workspace.CurrentCamera.CFrame.LookVector
	wayArrow.Rotation = math.deg(math.atan2(offset.X, -offset.Z) - math.atan2(look.X, -look.Z))
end

-- 카드의 내용 -------------------------------------------------------------------
local shownMission = 0 -- 카드에 그려 둔 임무
local shownStep = 0
local introduced = 0 -- 설명까지 보여 준 임무. 그 전에는 버튼 안내가 나오지 않음
local function refresh()
	local mission = player:GetAttribute("TutorialMission") or 0
	local info = TutorialSteps[mission]
	card:SetAttribute("IsActive", info ~= nil)
	-- 장비 창은 왼쪽에 열려서 카드와 겹치므로 그동안 숨김
	card.Visible = info ~= nil and player:GetAttribute("OpenWindow") ~= "Equipment"
	if not info then
		if shownMission == 1 then
			intro.Visible = false -- 전에 마친 사람이라 첫 임무가 바로 거두어졌을 때
		end
		shownMission = 0
		updateWay()
		return
	end
	local step = math.clamp(player:GetAttribute("TutorialStep") or 1, 1, #info.Steps)
	-- 예: "🔥 4 / 10   ●●○" (임무 4, 세 단계 가운데 두 번째)
	numberLabel.Text = string.format("%s %d / %d   %s%s", info.Icon, mission, #TutorialSteps, string.rep("●", step), string.rep("○", #info.Steps - step))
	titleLabel.Text = getTitle(mission)
	summaryLabel.Text = info.Summary
	taskLabel.Text = info.Steps[step].Text
	local detail = player:GetAttribute("TutorialDetail") or ""
	detailLabel.Text = detail
	detailLabel.Visible = detail ~= ""
	if shownMission ~= mission then
		shownMission = mission
		-- 앞 임무의 보상을 보여 준 뒤 새 임무를 설명함
		task.spawn(function()
			task.wait(0.4)
			while os.clock() < bannerUntil do
				task.wait(0.1)
			end
			if shownMission == mission then
				showIntro(getTitle(mission), info.Intro, mission == 1)
				introduced = mission
			end
		end)
	end
	if step ~= shownStep then
		shownStep = step
		if step > 1 then
			intro.Visible = false -- 이미 할 일을 한 사람의 화면을 가리지 않게
		end
	end
	updateWay()
end

local isQueued = false
local function queueRefresh() -- 여러 속성이 함께 바뀌어도 한 번만
	if not isQueued then
		isQueued = true
		task.defer(function()
			isQueued = false
			refresh()
		end)
	end
end
for _, name in { "TutorialMission", "TutorialStep", "TutorialDetail", "TutorialTarget", "OpenWindow" } do
	player:GetAttributeChangedSignal(name):Connect(queueRefresh)
end

helpButton.Activated:Connect(function()
	local mission = player:GetAttribute("TutorialMission") or 0
	local info = TutorialSteps[mission]
	if intro.Visible then
		intro.Visible = false
	elseif info then
		showIntro(getTitle(mission), info.Intro, true, info.Steps[player:GetAttribute("TutorialStep") or 1], info.Reward)
	end
end)

-- 건너뛰기: 잘못 누르지 않게 한 번 더 눌러야 함
local confirmUntil = 0
skipButton.Activated:Connect(function()
	if os.clock() < confirmUntil then
		confirmUntil = 0
		intro.Visible = false
		PlayerAction:FireServer("SkipTutorial")
	else
		confirmUntil = os.clock() + 3
		skipButton.Text = "정말요?"
		task.delay(3, function()
			skipButton.Text = "모두 건너뛰기"
		end)
	end
end)

GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType ~= "Tutorial" then
		return
	end
	if payload.Kind == "Focus" then
		showFocus(payload.Stat, payload.From, payload.To)
	elseif payload.Kind == "Reward" then
		local info = TutorialSteps[payload.Mission]
		intro.Visible = false
		bannerName.Text = getTitle(payload.Mission)
		fillRewards(bannerRow, info.Reward)
		banner.Visible = true
		bannerUntil = os.clock() + BANNER_SECONDS
		task.wait(BANNER_SECONDS)
		if os.clock() < bannerUntil then
			return -- 그사이 다음 임무도 마침
		end
		banner.Visible = false
		if info.Outro then
			showIntro(getTitle(payload.Mission), info.Outro, false)
		end
	end
end)

player:GetAttributeChangedSignal("Resting"):Connect(function()
	if player:GetAttribute("Resting") == "Fire" and player:GetAttribute("TutorialMission") == 6 and player:GetAttribute("TutorialStep") == 2 then
		followRest()
	end
end)

-- 할 일 패널 --------------------------------------------------------------------
-- 임무마다 한 번, 할 일 전체를 한 문장(Todo)으로 알려 줌. 확인을 누를 때까지 다른 조작은 막힘 (ModalPanel)
-- 설명 창, 보상, 게이지가 떠 있거나 조준경을 보는 중이면 끝난 뒤에 나옴
local todoPanel = ModalPanel.new({ Width = if isTouch then 340 else 460 })
local todoShown = 0 -- 이미 보여 준 임무

local function updateTodo()
	local mission = player:GetAttribute("TutorialMission") or 0
	local info = TutorialSteps[mission]
	if not info or introduced ~= mission or intro.Visible or banner.Visible or player:GetAttribute("Downed") or player:GetAttribute("Editing") or workspace:GetAttribute("Phase") == "Over" then
		todoPanel:Close()
		return
	end
	if todoShown == mission or gauge.Visible or workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable then
		return
	end
	todoShown = mission
	todoPanel:Show({ Title = getTitle(mission), Head = "👉 할 일", Text = info.Todo })
end

-- 버튼 안내 -------------------------------------------------------------------
local guideGui = Instance.new("ScreenGui")
guideGui.Name = "TutorialGuide"
guideGui.ResetOnSpawn = false
guideGui.IgnoreGuiInset = true
guideGui.DisplayOrder = 45 -- 모든 창보다 앞. 말풍선의 "확인" 말고는 버튼이 아니므로 클릭은 뒤로 지나감
guideGui.Enabled = false
guideGui.Parent = player.PlayerGui

local ring = Instance.new("Frame") -- 버튼을 두르는 테두리
ring.BackgroundColor3 = YELLOW
ring.BackgroundTransparency = 0.85
ring.Parent = guideGui
addCorner(ring, 10)
local ringLine = Instance.new("UIStroke")
ringLine.Color = YELLOW
ringLine.Parent = ring

local pointer = Instance.new("TextLabel") -- 버튼 쪽으로 움직이는 화살표
pointer.AnchorPoint = Vector2.one / 2
pointer.Size = UDim2.fromOffset(64, 64)
pointer.BackgroundTransparency = 1
pointer.Font = Enum.Font.GothamBold
pointer.TextSize = 64
pointer.TextColor3 = YELLOW
pointer.TextStrokeTransparency = 0
pointer.Text = "▼"
pointer.Parent = guideGui

local bubble = Instance.new("Frame") -- 할 일. 키를 알려 줄 때는 앞에 키 모양이 붙음
bubble.AutomaticSize = Enum.AutomaticSize.XY
bubble.BackgroundColor3 = YELLOW
bubble.Parent = guideGui
addCorner(bubble, 8)
local bubblePadding = Instance.new("UIPadding")
bubblePadding.PaddingLeft, bubblePadding.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
bubblePadding.PaddingTop, bubblePadding.PaddingBottom = UDim.new(0, 7), UDim.new(0, 7)
bubblePadding.Parent = bubble
local bubbleLayout = Instance.new("UIListLayout")
bubbleLayout.FillDirection = Enum.FillDirection.Horizontal
bubbleLayout.VerticalAlignment = Enum.VerticalAlignment.Center
bubbleLayout.SortOrder = Enum.SortOrder.LayoutOrder
bubbleLayout.Padding = UDim.new(0, 10)
bubbleLayout.Parent = bubble
local keyLabel = addText(bubble, 1, 22, WHITE, true)
keyLabel.AutomaticSize = Enum.AutomaticSize.None
keyLabel.Size = UDim2.fromOffset(40, 40)
keyLabel.BackgroundTransparency = 0
keyLabel.BackgroundColor3 = BACKGROUND
addCorner(keyLabel, 8)
local bubbleText = addText(bubble, 2, 15, BACKGROUND)
bubbleText.TextWrapped = false
bubbleText.AutomaticSize = Enum.AutomaticSize.XY
bubbleText.Size = UDim2.new()
local confirmButton = addButton(bubble, "확인", UDim2.fromOffset(64, 30), Color3.fromRGB(37, 99, 235))
confirmButton.LayoutOrder = 3
local confirmed: { [string]: boolean } = {} -- 이번 단계에서 "확인"을 누른 안내

local SCROLL_TEXT = "목록을 움직여서 찾으세요"
local SETTLE_SECONDS = 1.2 -- 서버가 다음에 갈 곳을 정할 때까지 기다림
local changedAt = os.clock()
for _, name in { "TutorialMission", "TutorialStep", "TutorialTarget" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		changedAt = os.clock()
		if name ~= "TutorialTarget" then
			table.clear(confirmed)
		end
	end)
end

-- 임무 3: 장비 창에서 점퍼와 방한을 확인하고 닫았는지 (내 화면만 알 수 있음)
local isGearChecked = false
local lastWindow = player:GetAttribute("OpenWindow") or ""
local function isCheckingGear(): boolean
	return player:GetAttribute("TutorialMission") == 3 and player:GetAttribute("TutorialStep") == 3
end
player:GetAttributeChangedSignal("OpenWindow"):Connect(function()
	local window = player:GetAttribute("OpenWindow") or ""
	if lastWindow == "Equipment" and window ~= "Equipment" and isCheckingGear() then
		-- 버튼 안내를 껐으면 창을 열었다 닫기만 해도 됨
		isGearChecked = player:GetAttribute("TutorialGuideOff") == true or (confirmed.Slot == true and confirmed.Totals == true)
	end
	lastWindow = window
end)

local function hasItem(name: string): boolean
	for slot = 1, Inventory.GetCapacity(player) do
		local id = Inventory.Read(player, slot)
		if id ~= "" and GuideTarget.GetItemName(id) == name then
			return true
		end
	end
	return false
end

-- 이미 열려 있는 창을 여는 버튼은 가리키지 않음 (누르면 닫히므로)
local function isOpenAlready(target: string): boolean
	local window = player:GetAttribute("OpenWindow") or ""
	if target == "OpenBag" then
		return window == "Inventory" or window == "Equipment"
	elseif target == "OpenCraft" or target == "OpenSkills" then
		return window == "Skills"
	elseif target == "OpenEquip" then
		return window == "Equipment"
	end
	return target == "OpenBuild" and player:GetAttribute("BuildMode") == true
end

local function canGuide(entry: any): boolean
	if (entry.TouchOnly and not isTouch) or (entry.Key and isTouch and not entry.Touch) then
		return false
	elseif entry.Confirm and confirmed[entry.Confirm] then
		return false
	elseif entry.NoTarget and (player:GetAttribute("TutorialTarget") ~= nil or os.clock() - changedAt < SETTLE_SECONDS) then
		return false
	elseif entry.TargetName and (player:GetAttribute("TutorialTarget") == nil or player:GetAttribute("TutorialTargetName") ~= entry.TargetName) then
		return false
	elseif entry.Held and Inventory.GetKind((Inventory.GetEquipped(player, player:GetAttribute("HeldSlot") or ""))) ~= entry.Held then
		return false
	elseif entry.Has and not hasItem(entry.Has) then
		return false
	elseif entry.Sees and not GuideTarget.Find(entry.Sees) then
		return false
	end
	for _, fact in entry.Without or {} do
		if (player:GetAttribute("TutorialFact_" .. fact) or 0) > 0 then
			return false
		end
	end
	return not (entry.Target and isOpenAlready(entry.Target))
end

-- 지금 보여 줄 안내와 가리킬 버튼
local function findGuide(): (any, GuiObject?, boolean)
	local info = TutorialSteps[player:GetAttribute("TutorialMission") or 0]
	local step = info and info.Steps[player:GetAttribute("TutorialStep") or 1]
	if not step or introduced ~= player:GetAttribute("TutorialMission") or player:GetAttribute("TutorialGuideOff") or player:GetAttribute("ModalOpen") or intro.Visible or banner.Visible or player:GetAttribute("Downed") or player:GetAttribute("Editing")
		or (player:GetAttribute("CraftName") or "") ~= "" or (player:GetAttribute("Resting") or "") ~= "" or workspace:GetAttribute("Phase") == "Over"
		or workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable then -- 조준경을 보는 중에는 가리지 않게
		return nil, nil, false
	end
	for _, entry in step.Guide do
		if canGuide(entry) then
			if entry.Key then
				return entry, nil, false
			end
			local button, isScroll = GuideTarget.Find(entry.Target)
			if button then
				return entry, button, isScroll
			end
		end
	end
	return nil, nil, false
end

local guide: any, guideButton: GuiObject?, isScroll = nil, nil, false
confirmButton.Activated:Connect(function()
	if guide and guide.Confirm then
		confirmed[guide.Confirm] = true
	end
end)
RunService.RenderStepped:Connect(function()
	guideGui.Enabled = guide ~= nil
	if not guide then
		return
	end
	local wave = (math.sin(os.clock() * 6) + 1) / 2 -- 0~1 로 오르내림
	local screen = guideGui.AbsoluteSize
	local size = bubble.AbsoluteSize
	ring.Visible, pointer.Visible = guideButton ~= nil, guideButton ~= nil
	if not guideButton then -- 키 안내: 장비 칸과 상호작용 안내보다 위
		bubble.Position = UDim2.fromOffset((screen.X - size.X) / 2, screen.Y * 0.68 - size.Y - wave * 6)
		return
	end
	local corner, area = guideButton.AbsolutePosition - guideGui.AbsolutePosition, guideButton.AbsoluteSize
	local pad = 3 + wave * 4
	ring.Position = UDim2.fromOffset(corner.X - pad, corner.Y - pad)
	ring.Size = UDim2.fromOffset(area.X + pad * 2, area.Y + pad * 2)
	ringLine.Thickness = 2 + wave * 2
	local middle = corner + area / 2
	local gap = 24 + wave * 10 -- 버튼과 화살표 사이
	local place: Vector2
	if area.Y < 46 and area.X >= 90 and not guide.IsAbove then -- 낮고 긴 버튼(메뉴의 줄)은 위아래의 줄을 가리지 않게 옆에서
		local isRight = corner.X + area.X + 60 + size.X < screen.X
		local side = if isRight then 1 else -1
		local edge = if isRight then corner.X + area.X else corner.X
		pointer.Text = if isRight then "◀" else "▶"
		pointer.Position = UDim2.fromOffset(edge + side * gap, middle.Y)
		place = Vector2.new(if isRight then edge + 56 else edge - 56 - size.X, middle.Y - size.Y / 2)
	else
		local isAbove = corner.Y > size.Y + 70
		local side = if isAbove then -1 else 1
		local edge = if isAbove then corner.Y else corner.Y + area.Y
		pointer.Text = if isAbove then "▼" else "▲"
		pointer.Position = UDim2.fromOffset(middle.X, edge + side * gap)
		place = Vector2.new(middle.X - size.X / 2, if isAbove then edge - 56 - size.Y else edge + 56)
	end
	bubble.Position = UDim2.fromOffset(math.clamp(place.X, 8, math.max(8, screen.X - size.X - 8)), math.clamp(place.Y, 8, math.max(8, screen.Y - size.Y - 8)))
end)
task.spawn(function()
	while true do
		guide, guideButton, isScroll = findGuide()
		if guide then
			keyLabel.Visible = guide.Key ~= nil
			confirmButton.Visible = guide.Confirm ~= nil and not isScroll
			keyLabel.Text = if isTouch then "👆" else guide.Key or ""
			bubbleText.Text = if isScroll then SCROLL_TEXT elseif isTouch and guide.Touch then guide.Touch else guide.Text
		end
		task.wait(0.1)
	end
end)

-- 표식의 화살표도 위아래로 움직임
RunService.Heartbeat:Connect(function()
	if marker.Enabled then
		markerTexts[3].Position = UDim2.fromOffset(0, 36 + (math.sin(os.clock() * 6) + 1) * 4)
	end
end)

refresh()
while true do
	task.wait(0.25)
	local mission = player:GetAttribute("TutorialMission") or 0
	updateTodo()
	if mission == 0 then
		todoShown = 0 -- 새 판에서 다시 보여 줄 수 있게
		continue
	end
	updateWay()
	local window = player:GetAttribute("OpenWindow") or ""
	if mission == 1 and player:GetAttribute("TutorialStep") == 1 and (window == "Inventory" or window == "Equipment") then
		PlayerAction:FireServer("OpenBag") -- 가방을 열었는지는 내 화면만 알 수 있음
	elseif isGearChecked and isCheckingGear() then
		PlayerAction:FireServer("CheckGear")
	elseif mission == 9 then
		local camera = workspace.CurrentCamera
		if camera.CameraType == Enum.CameraType.Scriptable then -- 조준경을 보는 중 (Hunting). 보이는지는 서버가 확인
			PlayerAction:FireServer("Spot", camera.CFrame.Position + camera.CFrame.LookVector * 1000)
		end
	end
end
