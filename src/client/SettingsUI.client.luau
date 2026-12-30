-- StarterPlayer -> StarterPlayerScripts -> SettingsUI (LocalScript)
-- 로컬 파일: src/client/SettingsUI.client.luau
--
-- 설정 버튼과 설정 창. 저사양 모드 켜고 끄기와 오브젝트 수 슬라이더(LowSpec). 내 화면에만 적용됨
--   고른 값은 서버의 SettingsService 가 기기 종류마다 저장하고, 다시 들어오면 플레이어 속성으로 돌려줌

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local LowSpec = require(script.Parent:WaitForChild("LowSpec"))
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local ROW_COLOR = Color3.fromRGB(38, 48, 64)
local GRAY, WHITE = Color3.fromRGB(165, 180, 200), Color3.new(1, 1, 1)
local ON_COLOR, OFF_COLOR = Color3.fromRGB(46, 125, 80), Color3.fromRGB(74, 84, 100)
local PANEL = Vector2.new(420, 266)

local gui = Instance.new("ScreenGui")
gui.Name = "SettingsUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 8
gui.Parent = player:WaitForChild("PlayerGui")

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function addText(className: string, position: UDim2, size: UDim2, textSize: number, text: string, parent: Instance): any
	local label = Instance.new(className) :: any
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = WHITE
	label.Text = text
	label.Parent = parent
	return label
end

-- 화려한 미끼 버튼(BaitShop) 바로 아래. 터치 기기는 화면이 낮아서 그 왼쪽 옆에
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local openButton = addText("TextButton", UDim2.new(1, -16, 0.5, 34), UDim2.fromOffset(100, 26), 12, "⚙️ 설정", gui)
openButton.AnchorPoint = Vector2.new(1, 0)
if isTouch then
	openButton.AnchorPoint = Vector2.new(1, 1)
	openButton.Position = UDim2.new(1, -318, 1, MenuButtons.Top - 10)
	openButton.Size = UDim2.fromOffset(72, 28)
end
openButton.BackgroundColor3 = BACKGROUND
openButton.BackgroundTransparency = 0.3
addCorner(openButton, 10)

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(PANEL.X, PANEL.Y)
panel.BackgroundColor3 = BACKGROUND
panel.BackgroundTransparency = 0.05
panel.Active = true
panel.Visible = false
panel.Parent = gui
addCorner(panel, 14)
local scale = Instance.new("UIScale")
scale.Parent = panel
local function fitScreen()
	scale.Scale = math.clamp(math.min(gui.AbsoluteSize.X / (PANEL.X + 24), gui.AbsoluteSize.Y / (PANEL.Y + 24)), 0.3, 1)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

addText("TextLabel", UDim2.fromOffset(18, 12), UDim2.new(1, -80, 0, 28), 20, "⚙️ 설정", panel).TextXAlignment = Enum.TextXAlignment.Left
local closeButton = addText("TextButton", UDim2.new(1, -46, 0, 8), UDim2.fromOffset(36, 36), 20, "X", panel)

local row = Instance.new("Frame")
row.Position = UDim2.fromOffset(16, 56)
row.Size = UDim2.new(1, -32, 0, 96)
row.BackgroundColor3 = ROW_COLOR
row.BorderSizePixel = 0
row.Parent = panel
addCorner(row, 10)
addText("TextLabel", UDim2.fromOffset(14, 12), UDim2.new(1, -120, 0, 24), 16, "저사양 모드", row).TextXAlignment = Enum.TextXAlignment.Left
local info = addText("TextLabel", UDim2.fromOffset(14, 40), UDim2.new(1, -120, 0, 44), 13, "나무·풀·눈을 적게 그려요. 화면이 끊길 때 켜세요.", row)
info.TextColor3 = GRAY
info.TextWrapped = true
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextYAlignment = Enum.TextYAlignment.Top
local switch = addText("TextButton", UDim2.new(1, -92, 0.5, -20), UDim2.fromOffset(78, 40), 15, "", row)
switch.BackgroundTransparency = 0
addCorner(switch, 10)

-- 저장: 직접 고른 값을 서버에 알림
local device = if isTouch then "Touch" else "Desktop"
local SAVED_NAME = "Settings_" .. device
local isChosen = false -- 직접 골랐거나 저장된 값을 이미 적용했으면, 늦게 온 값으로 되돌리지 않음
local function saveChoice()
	isChosen = true
	PlayerAction:FireServer("Settings", device, LowSpec.IsOn(), LowSpec.GetAmount())
end
local function applySaved()
	local low, amount = string.match(player:GetAttribute(SAVED_NAME) or "", "^([01]):(%d+)$")
	if low and not isChosen then
		isChosen = true
		LowSpec.Set(low == "1")
		LowSpec.SetAmount(tonumber(amount) :: number)
	end
end

local function refreshSwitch()
	switch.Text = if LowSpec.IsOn() then "켜짐" else "꺼짐"
	switch.BackgroundColor3 = if LowSpec.IsOn() then ON_COLOR else OFF_COLOR
end
switch.Activated:Connect(function()
	LowSpec.Set(not LowSpec.IsOn())
	saveChoice()
end)
LowSpec.OnChange(refreshSwitch)
refreshSwitch()

-- 오브젝트 수 슬라이더. 끄는 동안에는 숫자만 바뀌고, 손을 뗄 때 적용함 (나무를 계속 다시 만들지 않게)
local STEP = 5 -- 한 칸 (%)
local slideRow = Instance.new("Frame")
slideRow.Position = UDim2.fromOffset(16, 162)
slideRow.Size = UDim2.new(1, -32, 0, 88)
slideRow.BackgroundColor3 = ROW_COLOR
slideRow.BorderSizePixel = 0
slideRow.Parent = panel
addCorner(slideRow, 10)
addText("TextLabel", UDim2.fromOffset(14, 10), UDim2.new(1, -120, 0, 24), 16, "오브젝트 수 (나무·밭)", slideRow).TextXAlignment = Enum.TextXAlignment.Left
local amountLabel = addText("TextLabel", UDim2.new(1, -92, 0, 10), UDim2.fromOffset(78, 24), 16, "", slideRow)
amountLabel.TextXAlignment = Enum.TextXAlignment.Right
local slider = addText("TextButton", UDim2.fromOffset(24, 40), UDim2.new(1, -48, 0, 40), 14, "", slideRow) -- 누르기 쉽게 막대보다 높게
slider.AutoButtonColor = false
local function addBar(size: UDim2, color: Color3): Frame
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0, 0.5)
	bar.Position = UDim2.fromScale(0, 0.5)
	bar.Size = size
	bar.BackgroundColor3 = color
	bar.BorderSizePixel = 0
	bar.Parent = slider
	return bar
end
addCorner(addBar(UDim2.new(1, 0, 0, 8), OFF_COLOR), 4)
local fill = addBar(UDim2.new(1, 0, 0, 8), ON_COLOR)
addCorner(fill, 4)
local knob = addBar(UDim2.fromOffset(24, 24), WHITE)
knob.AnchorPoint = Vector2.new(0.5, 0.5)
addCorner(knob, 12)

local shownAmount = LowSpec.GetAmount()
local function showAmount(new: number)
	shownAmount = new
	local ratio = (new - LowSpec.MinAmount) / (100 - LowSpec.MinAmount)
	fill.Size = UDim2.new(ratio, 0, 0, 8)
	knob.Position = UDim2.fromScale(ratio, 0.5)
	amountLabel.Text = new .. "%"
end
local dragging: InputObject? = nil -- 막대를 누른 마우스 버튼이나 손가락
local function follow(input: InputObject)
	local ratio = math.clamp((input.Position.X - slider.AbsolutePosition.X) / math.max(1, slider.AbsoluteSize.X), 0, 1)
	showAmount(math.round((LowSpec.MinAmount + ratio * (100 - LowSpec.MinAmount)) / STEP) * STEP)
end
slider.InputBegan:Connect(function(input)
	if not dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		dragging = input
		follow(input)
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if dragging and (input == dragging or (input.UserInputType == Enum.UserInputType.MouseMovement and dragging.UserInputType == Enum.UserInputType.MouseButton1)) then
		follow(input)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if dragging and (input == dragging or (input.UserInputType == Enum.UserInputType.MouseButton1 and dragging.UserInputType == Enum.UserInputType.MouseButton1)) then
		dragging = nil
		LowSpec.SetAmount(shownAmount)
		saveChoice()
	end
end)
LowSpec.OnChange(function()
	if not dragging then
		showAmount(LowSpec.GetAmount())
	end
end)
showAmount(shownAmount)

player:GetAttributeChangedSignal(SAVED_NAME):Connect(applySaved)
applySaved()

-- 다른 창과 함께 열리지 않게 속성 OpenWindow 로 맞춤
local function refresh()
	local window = player:GetAttribute("OpenWindow")
	panel.Visible = window == "Settings"
	openButton.Visible = window ~= "Inventory" and window ~= "Equipment" and window ~= "Style" and window ~= "MapEditor" -- 그 자리를 덮는 창이 열린 동안은 숨김
end
local function toggle()
	player:SetAttribute("OpenWindow", if panel.Visible then "" else "Settings")
end
openButton.Activated:Connect(toggle)
closeButton.Activated:Connect(toggle)
player:GetAttributeChangedSignal("OpenWindow"):Connect(refresh)
refresh()
