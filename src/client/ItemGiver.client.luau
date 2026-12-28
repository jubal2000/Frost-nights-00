-- StarterPlayer -> StarterPlayerScripts -> ItemGiver (LocalScript)
-- 로컬 파일: src/client/ItemGiver.client.luau
--
-- 테스트용 아이템 추가 창 (Studio 에서 테스트할 때만). 맵 에디터 버튼 위의 "아이템 추가" 버튼으로 열고 닫음
--   개수를 정하고 목록의 아이템을 누르면 그 개수만큼 가방에 들어옴. 이름으로 찾거나 종류로 나눠 볼 수 있음
--   요청만 보내고, 넣는 것은 서버(MainGameServer 의 giveTestItem). 창문과 가구는 가방에 들어가지 않는 물건이라 목록에서 뺌

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local ItemCatalog = require(ReplicatedStorage:WaitForChild("ItemCatalog"))
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local ItemTooltip = require(script.Parent:WaitForChild("ItemTooltip"))

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local BUTTON_COLOR = Color3.fromRGB(38, 48, 64)
local ACTIVE_COLOR = Color3.fromRGB(46, 125, 80)
local WHITE, GRAY = Color3.new(1, 1, 1), Color3.fromRGB(165, 180, 200)
local PANEL = Vector2.new(420, 500)
local ROW = 38
local LIST_TOP = 160
local MAX_COUNT = 999 -- 서버의 한도와 같게
local TABS = { "전체", "재료", "음식", "조리법", "옷", "장비" }

local function getTab(item: any): string
	return if item.Teaches then "조리법"
		elseif item.IsGear or item.IsWaist then "장비"
		elseif item.Tier then "옷"
		elseif item.Hunger then "음식"
		else "재료"
end

local gui = Instance.new("ScreenGui")
gui.Name = "ItemGiver"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 14 -- 가방 창보다 위, 아이템 정보 패널(20)보다 아래
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function add(className: string, position: UDim2, size: UDim2, text: string, parent: Instance): any
	local label = Instance.new(className) :: any
	label.Position = position
	label.Size = size
	label.BackgroundColor3 = BUTTON_COLOR
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.TextColor3 = WHITE
	label.Text = text
	label.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label
	return label
end

local openButton = add("TextButton", UDim2.new(1, -16, 1, MenuButtons.Top - 46), UDim2.fromOffset(130, 30), "🎁 아이템 추가", gui) -- 맵 에디터 버튼(MapEditor) 바로 위
openButton.AnchorPoint = Vector2.new(1, 1)
openButton.BackgroundColor3 = BACKGROUND
openButton.BackgroundTransparency = 0.3
openButton.TextSize = 13

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(PANEL.X, PANEL.Y)
panel.BackgroundColor3 = BACKGROUND
panel.BackgroundTransparency = 0.05
panel.Active = true
panel.Visible = false
panel.Parent = gui
local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 14)
panelCorner.Parent = panel
local scale = Instance.new("UIScale")
scale.Parent = panel
local function fitScreen()
	scale.Scale = math.clamp(math.min(gui.AbsoluteSize.X / (PANEL.X + 24), gui.AbsoluteSize.Y / (PANEL.Y + 24)), 0.3, 1)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

local title = add("TextLabel", UDim2.fromOffset(18, 10), UDim2.new(1, -80, 0, 28), "🎁 아이템 추가 (테스트용)", panel)
title.BackgroundTransparency = 1
title.TextSize = 18
title.TextXAlignment = Enum.TextXAlignment.Left
local closeButton = add("TextButton", UDim2.new(1, -44, 0, 8), UDim2.fromOffset(34, 32), "X", panel)

local search = add("TextBox", UDim2.fromOffset(18, 48), UDim2.fromOffset(190, 32), "", panel)
search.PlaceholderText = "이름으로 찾기"
search.ClearTextOnFocus = false

-- 개수
local count = 1
local countLabel = add("TextLabel", UDim2.fromOffset(216, 48), UDim2.fromOffset(40, 32), "개수", panel)
countLabel.BackgroundTransparency = 1
countLabel.TextColor3 = GRAY
local lessButton = add("TextButton", UDim2.fromOffset(260, 48), UDim2.fromOffset(32, 32), "-", panel)
local countBox = add("TextBox", UDim2.fromOffset(296, 48), UDim2.fromOffset(70, 32), "1", panel)
local moreButton = add("TextButton", UDim2.fromOffset(370, 48), UDim2.fromOffset(32, 32), "+", panel)

local tabButtons: { [string]: TextButton } = {}
local tab = TABS[1]
for index, name in TABS do
	tabButtons[name] = add("TextButton", UDim2.fromOffset(18 + (index - 1) * 65, 88), UDim2.fromOffset(60, 30), name, panel)
end
local hint = add("TextLabel", UDim2.fromOffset(18, 126), UDim2.new(1, -36, 0, 26), "", panel)
hint.BackgroundTransparency = 1
hint.TextSize = 13
hint.TextColor3 = GRAY
hint.TextXAlignment = Enum.TextXAlignment.Left

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.fromOffset(18, LIST_TOP)
list.Size = UDim2.new(1, -36, 0, PANEL.Y - LIST_TOP - 16)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.Parent = panel

-- 아이템이 300개 가까이 되므로, 화면에 보이는 줄만 만들어 두고 스크롤할 때 내용을 바꿔 씀
type Row = { Button: TextButton, Icon: TextLabel, Name: TextLabel, Count: TextLabel, Item: any }
local rows: { Row } = {}
local shown: { any } = {} -- 찾은 아이템

local function refresh()
	local first = math.max(0, math.floor(list.CanvasPosition.Y / ROW))
	for index, row in rows do
		local at = first + index
		local item = shown[at]
		row.Button.Visible = item ~= nil
		if item then
			row.Button.Position = UDim2.fromOffset(0, (at - 1) * ROW)
			row.Count.Text = string.format("+%d", count)
			if row.Item ~= item then
				row.Name.Text = item.Name .. (if item.Quality then string.format(" (성능 %.2f등급)", item.Quality) elseif item.Tier then string.format(" (%d등급)", item.Tier) else "")
				row.Name.TextColor3 = Inventory.GetColor(item)
				ItemIcon.Set(row.Icon, item.Id, item.Icon)
			end
		end
		row.Item = item
	end
end

for _ = 1, math.ceil((PANEL.Y - LIST_TOP - 16) / ROW) + 1 do
	local button = add("TextButton", UDim2.new(), UDim2.new(1, -10, 0, ROW - 3), "", list)
	local icon = add("TextLabel", UDim2.fromOffset(4, 1), UDim2.fromOffset(33, ROW - 5), "", button)
	icon.BackgroundTransparency = 1
	icon.TextSize = 18
	local name = add("TextLabel", UDim2.fromOffset(46, 0), UDim2.new(1, -110, 1, 0), "", button)
	name.BackgroundTransparency = 1
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local amount = add("TextLabel", UDim2.new(1, -60, 0, 0), UDim2.new(0, 52, 1, 0), "", button)
	amount.BackgroundTransparency = 1
	amount.TextXAlignment = Enum.TextXAlignment.Right
	amount.TextColor3 = Color3.fromRGB(134, 239, 172)
	local row: Row = { Button = button, Icon = icon, Name = name, Count = amount, Item = nil }
	button.Activated:Connect(function()
		if row.Item then
			PlayerAction:FireServer("TestGive", row.Item.Id, count)
		end
	end)
	button.MouseEnter:Connect(function()
		if row.Item then
			ItemTooltip.Show("ItemGiver", row.Item.Id, row.Item.Durability)
		end
	end)
	button.MouseLeave:Connect(function()
		ItemTooltip.Hide("ItemGiver")
	end)
	table.insert(rows, row)
end

-- 고른 종류와 찾는 이름에 맞는 아이템만 남김
local function filter()
	local word = string.lower(search.Text)
	shown = {}
	for _, item in ItemCatalog do
		if not item.IsProp and (tab == TABS[1] or getTab(item) == tab) and string.find(string.lower(item.Name), word, 1, true) then
			table.insert(shown, item)
		end
	end
	for name, button in tabButtons do
		button.BackgroundColor3 = if name == tab then ACTIVE_COLOR else BUTTON_COLOR
	end
	hint.Text = if #shown == 0 then "찾는 아이템이 없어요" else string.format("누르면 정한 개수만큼 가방에 들어와요 (%d종)", #shown)
	list.CanvasSize = UDim2.fromOffset(0, #shown * ROW)
	list.CanvasPosition = Vector2.zero
	refresh()
end

local function setCount(value: number?)
	count = math.clamp(math.floor(value or count), 1, MAX_COUNT) -- 숫자가 아니면 그대로
	countBox.Text = tostring(count)
	refresh()
end

list:GetPropertyChangedSignal("CanvasPosition"):Connect(refresh)
search:GetPropertyChangedSignal("Text"):Connect(filter)
for name, button in tabButtons do
	button.Activated:Connect(function()
		tab = name
		filter()
	end)
end
countBox.FocusLost:Connect(function()
	setCount(tonumber(string.match(countBox.Text, "%d+")))
end)
lessButton.Activated:Connect(function()
	setCount(count - 1)
end)
moreButton.Activated:Connect(function()
	setCount(count + 1)
end)

local isReady = false
local function setOpen(isOpen: boolean)
	if isOpen and not isReady then
		isReady = true
		filter()
	end
	panel.Visible = isOpen
	ItemTooltip.Hide("ItemGiver")
end
openButton.Activated:Connect(function()
	setOpen(not panel.Visible)
end)
closeButton.Activated:Connect(function()
	setOpen(false)
end)
-- 맵 에디터를 여는 동안에는 감춤
player:GetAttributeChangedSignal("OpenWindow"):Connect(function()
	local isEditing = player:GetAttribute("OpenWindow") == "MapEditor"
	openButton.Visible = not isEditing
	if isEditing then
		setOpen(false)
	end
end)
