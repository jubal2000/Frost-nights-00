-- StarterPlayer -> StarterPlayerScripts -> AmountPanel (ModuleScript)
-- 로컬 파일: src/client/AmountPanel.luau
--
-- 개수를 고르는 팝업 창. 지금은 제작 창(SkillUI)이 사용
--   Open({ Id, Icon, Title, Max, GetInfo(개수) -> 안내 글, Button, OnConfirm(개수) }) / Close()
--   개수는 1부터 Max 까지. 버튼을 누르거나 숫자를 직접 적어서 정함. 창 바깥이나 취소를 누르면 닫힘

local Players = game:GetService("Players")

local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))

local AmountPanel = {}

local BUTTON_COLOR = Color3.fromRGB(58, 74, 98)
local SIZE = Vector2.new(380, 262)

local gui = Instance.new("ScreenGui")
gui.Name = "AmountPanel"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 12 -- 제작 창 위, 진행 게이지(CraftBar) 아래
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Enabled = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local function add(className: string, position: UDim2, size: UDim2, textSize: number, text: string, parent: Instance): any
	local object: any = Instance.new(className)
	object.Position = position
	object.Size = size
	object.BackgroundTransparency = if className == "TextLabel" then 1 else 0
	object.BackgroundColor3 = BUTTON_COLOR
	object.BorderSizePixel = 0
	object.Font = Enum.Font.GothamBold
	object.TextSize = textSize
	object.TextColor3 = Color3.new(1, 1, 1)
	object.Text = text
	object.Parent = parent
	if className ~= "TextLabel" then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = object
	end
	return object
end

local cover = Instance.new("TextButton") -- 창 바깥. 누르면 닫힘
cover.Size = UDim2.fromScale(1, 1)
cover.BackgroundColor3 = Color3.new(0, 0, 0)
cover.BackgroundTransparency = 0.5
cover.AutoButtonColor = false
cover.Text = ""
cover.Parent = gui
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(SIZE.X, SIZE.Y)
panel.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
panel.Active = true -- 창 안을 눌러도 닫히지 않게
panel.Parent = cover
local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 14)
panelCorner.Parent = panel
local border = Instance.new("UIStroke")
border.Color = Color3.fromRGB(74, 98, 132)
border.Parent = panel
local scale = Instance.new("UIScale")
scale.Parent = panel
local function fitScreen()
	scale.Scale = math.clamp(math.min(gui.AbsoluteSize.X / (SIZE.X + 24), gui.AbsoluteSize.Y / (SIZE.Y + 24)), 0.3, 1)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

local iconLabel = add("TextLabel", UDim2.fromOffset(16, 12), UDim2.fromOffset(48, 48), 28, "", panel)
local titleLabel = add("TextLabel", UDim2.fromOffset(74, 14), UDim2.new(1, -90, 0, 24), 18, "", panel)
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
local maxLabel = add("TextLabel", UDim2.fromOffset(74, 38), UDim2.new(1, -90, 0, 20), 13, "", panel)
maxLabel.TextXAlignment = Enum.TextXAlignment.Left
maxLabel.TextColor3 = Color3.fromRGB(165, 180, 200)
local box = add("TextBox", UDim2.fromOffset(120, 76), UDim2.fromOffset(74, 40), 20, "1", panel)
box.BackgroundColor3 = Color3.fromRGB(30, 38, 52)
box.ClearTextOnFocus = true
local infoLabel = add("TextLabel", UDim2.fromOffset(16, 124), UDim2.new(1, -32, 0, 68), 14, "", panel)
infoLabel.TextWrapped = true
local cancelButton = add("TextButton", UDim2.fromOffset(16, 204), UDim2.fromOffset(112, 42), 16, "취소", panel)
local confirmButton = add("TextButton", UDim2.fromOffset(136, 204), UDim2.new(1, -152, 0, 42), 16, "", panel)
confirmButton.BackgroundColor3 = Color3.fromRGB(46, 125, 80)

local current: any = nil -- 열려 있는 창의 내용
local amount = 1

local function setAmount(value: number?)
	if not current then
		return
	end
	if value and value == value then -- 숫자가 아니면 전의 값 그대로
		amount = math.clamp(math.floor(value), 1, current.Max)
	end
	box.Text = tostring(amount)
	infoLabel.Text = current.GetInfo(amount)
end

for _, step in { { 16, -10, "-10" }, { 68, -1, "-1" }, { 200, 1, "+1" }, { 252, 10, "+10" } } do
	add("TextButton", UDim2.fromOffset(step[1], 76), UDim2.fromOffset(46, 40), 15, step[3], panel).Activated:Connect(function()
		setAmount(amount + step[2])
	end)
end
add("TextButton", UDim2.fromOffset(304, 76), UDim2.fromOffset(60, 40), 15, "최대", panel).Activated:Connect(function()
	setAmount(math.huge)
end)
box.FocusLost:Connect(function()
	setAmount(tonumber(box.Text))
end)

function AmountPanel.Close()
	current = nil
	gui.Enabled = false
	box:ReleaseFocus()
end

function AmountPanel.Open(content: any)
	current = content
	ItemIcon.Set(iconLabel, content.Id, content.Icon)
	titleLabel.Text = content.Title
	maxLabel.Text = string.format("가진 재료로 최대 %d번", content.Max)
	confirmButton.Text = content.Button
	setAmount(1)
	gui.Enabled = true
end

cover.Activated:Connect(AmountPanel.Close)
cancelButton.Activated:Connect(AmountPanel.Close)
confirmButton.Activated:Connect(function()
	if not current then
		return
	end
	setAmount(tonumber(box.Text))
	local onConfirm, picked = current.OnConfirm, amount
	AmountPanel.Close()
	onConfirm(picked)
end)

return AmountPanel
