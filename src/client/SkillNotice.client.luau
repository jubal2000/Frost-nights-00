-- StarterPlayer -> StarterPlayerScripts -> SkillNotice (LocalScript)
-- 로컬 파일: src/client/SkillNotice.client.luau
--
-- 스킬 레벨이 오르면 화면 아래 중앙(상호작용 안내 위)에 잠깐 알림을 띄움
--   서버의 SkillService 가 GameEvent "SkillUp" 으로 알려 줌. 여러 개가 한꺼번에 오르면 차례로 보여 줌
-- 골절되면 같은 자리에 움직임이 느려졌다고 알림. 다친 채로 처음 움직일 때 한 번만 (나았다가 또 골절되면 다시 한 번)
-- 임무(튜토리얼) 중에 골절이 나으면 정상적으로 걸을 수 있다고 알림
-- 스킬을 쓸 때마다 같은 자리에 "나무하기 경험치 +1 (3/10)" 글자가 떠오름 (속성 "SkillUses_스킬Id" 가 늘어날 때)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))

local SHOW_SECONDS = 3.2 -- 떠 있는 시간
local FADE_SECONDS = 0.3 -- 나타나고 사라지는 시간
local LIFT = 122 -- 장비 칸(또는 건축 창)에서 위로 띄우는 거리. 상호작용 안내(PromptBar)보다 위 (픽셀)
local GAIN_SECONDS = 1.8 -- 경험치 글자가 떠 있는 시간
local GAIN_HEIGHT = 24 -- 경험치 글자 한 줄의 높이 (픽셀)
local YELLOW = Color3.fromRGB(253, 224, 71)

local gui = Instance.new("ScreenGui")
gui.Name = "SkillNotice"
gui.ResetOnSpawn = false
gui.DisplayOrder = 16 -- 제작 창을 열어 둔 채로 올라도 보이게
gui.Enabled = false
gui.Parent = playerGui

local panel = Instance.new("CanvasGroup") -- 글자와 배경을 한꺼번에 흐리게
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.AutomaticSize = Enum.AutomaticSize.X
panel.Size = UDim2.fromOffset(0, 62)
panel.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
panel.BackgroundTransparency = 0.25
panel.GroupTransparency = 1
panel.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = panel
local stroke = Instance.new("UIStroke")
stroke.Color = YELLOW
stroke.Thickness = 1.5
stroke.Parent = panel
local padding = Instance.new("UIPadding")
padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 22), UDim.new(0, 22)
padding.Parent = panel
local layout = Instance.new("UIListLayout")
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.VerticalAlignment = Enum.VerticalAlignment.Center
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 2)
layout.Parent = panel

local function addLabel(order: number, height: number, textSize: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, height)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = color
	label.Parent = panel
	return label
end
local title = addLabel(1, 26, 20, YELLOW)
local detail = addLabel(2, 18, 13, Color3.fromRGB(226, 232, 240)) -- 오른 레벨의 효과

-- 장비 칸 위, 건축 모드면 건축 창 위
local function getBottom(): number
	local buildUI = playerGui:FindFirstChild("BuildUI")
	local gearBar = playerGui:FindFirstChild("GearBar")
	local base = (buildUI and buildUI.Enabled and buildUI:FindFirstChild("Panel")) or (gearBar and gearBar:FindFirstChild("Bar"))
	local y = if base then base.AbsolutePosition.Y - gui.AbsolutePosition.Y else gui.AbsoluteSize.Y - 100
	return y - LIFT
end

-- 경험치 글자: 스킬마다 하나. 떠 있는 동안 또 오르면 새로 만들지 않고 숫자를 더함
local gainGui = Instance.new("ScreenGui")
gainGui.Name = "SkillGain"
gainGui.ResetOnSpawn = false
gainGui.DisplayOrder = 16
gainGui.Parent = playerGui

type Gain = { Label: TextLabel, Amount: number, Age: number }
local gains: { Gain } = {} -- 먼저 뜬 것이 아래
local gainOf: { [string]: Gain } = {}

local function showGain(skill: any, amount: number, uses: number)
	local gain = gainOf[skill.Id]
	if not gain then
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Size = UDim2.fromOffset(360, GAIN_HEIGHT)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 16
		label.TextColor3 = Color3.fromRGB(167, 243, 208)
		label.TextStrokeColor3 = Color3.fromRGB(15, 23, 42) -- 눈밭 위에서도 보이게
		label.Parent = gainGui
		gain = { Label = label, Amount = 0, Age = 0 }
		gainOf[skill.Id] = gain
		table.insert(gains, gain)
	end
	gain.Amount += amount
	gain.Age = 0
	gain.Label.Text = string.format("%s %s 경험치 +%d (%d/%d)", skill.Icon, skill.Name, gain.Amount, uses, SkillCatalog.GetUsesNeeded(SkillCatalog.GetLevel(player, skill.Id)))
end

for _, skill in SkillCatalog.List do
	local attribute = "SkillUses_" .. skill.Id
	local last = player:GetAttribute(attribute) or 0
	player:GetAttributeChangedSignal(attribute):Connect(function()
		local uses = player:GetAttribute(attribute) or 0
		local amount = uses - last
		last = uses
		if amount > 0 then -- 레벨이 오르면 0 으로 돌아가고, 그때는 레벨 알림이 나옴
			showGain(skill, amount, uses)
		end
	end)
end

local function updateGains(dt: number)
	if #gains == 0 then
		return
	end
	local bottom = getBottom() - (if gui.Enabled then 70 else 0) -- 레벨 알림이 떠 있으면 그 위
	for index = #gains, 1, -1 do
		local gain = gains[index]
		gain.Age += dt
		if gain.Age >= GAIN_SECONDS then
			gain.Label:Destroy()
			table.remove(gains, index)
			for id, other in gainOf do
				if other == gain then
					gainOf[id] = nil
					break
				end
			end
		end
	end
	for index, gain in gains do
		local progress = gain.Age / GAIN_SECONDS
		local faded = math.clamp((progress - 0.65) / 0.35, 0, 1) -- 끝날 때 서서히 사라짐
		gain.Label.TextTransparency = faded
		gain.Label.TextStrokeTransparency = 0.3 + 0.7 * faded
		gain.Label.Position = UDim2.new(0.5, 0, 0, bottom - (index - 1) * GAIN_HEIGHT - 14 * progress)
	end
end

local slide = 0 -- 아래에서 올라오는 정도 (픽셀)
RunService.RenderStepped:Connect(function(dt)
	updateGains(dt)
	if gui.Enabled then
		slide = math.max(0, slide - dt * 70)
		panel.Position = UDim2.new(0.5, 0, 0, getBottom() + slide)
	end
end)

local function fade(to: number)
	local info = TweenInfo.new(FADE_SECONDS)
	TweenService:Create(stroke, info, { Transparency = to }):Play()
	local tween = TweenService:Create(panel, info, { GroupTransparency = to })
	tween:Play()
	tween.Completed:Wait()
end

local queue: { any } = {}
local isShowing = false
local function showPanel()
	slide = 20
	stroke.Transparency = 1
	gui.Enabled = true
	fade(0)
	task.wait(SHOW_SECONDS)
	fade(1)
	gui.Enabled = false
end
local function showNext()
	if isShowing then
		return
	end
	isShowing = true
	while #queue > 0 do
		local payload = table.remove(queue, 1)
		if payload.Text then -- 스킬이 아닌 한 줄 알림
			title.Text = payload.Text
			detail.Visible = false
			showPanel()
			continue
		end
		for _, skill in SkillCatalog.List do
			if skill.Id == payload.Id then
				title.Text = string.format("⭐ %s %s 레벨 %d 달성!", skill.Icon, skill.Name, payload.Level)
				detail.Text = skill.Describe(payload.Level)
				detail.Visible = true
				showPanel()
			end
		end
	end
	isShowing = false
end

GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType == "SkillUp" and type(payload) == "table" then
		table.insert(queue, payload)
		showNext()
	end
end)

-- 골절 알림
local isFractureShown = false
local wasFractured = false
while true do
	task.wait(0.2)
	local isFractured = player:GetAttribute("Fracture") == true
	-- 새 판이 시작되며 지워진 것(추락 장면이 나오는 중)은 치료가 아니므로 알리지 않음
	if wasFractured and not isFractured and (player:GetAttribute("TutorialMission") or 0) > 0 and not player:GetAttribute("Downed") and not player:GetAttribute("OpeningOn") then
		table.insert(queue, { Text = "✅ 부상이 치료되어 정상적으로 걸을 수 있습니다." })
		task.spawn(showNext)
	end
	wasFractured = isFractured
	if not isFractured then
		isFractureShown = false
	elseif not isFractureShown and not player:GetAttribute("Downed") then
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.MoveDirection.Magnitude > 0.1 then
			isFractureShown = true
			table.insert(queue, { Text = "🦴 부상을 입어서 움직임이 느려졌습니다." })
			task.spawn(showNext)
		end
	end
end
