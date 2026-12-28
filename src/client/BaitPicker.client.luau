-- StarterPlayer -> StarterPlayerScripts -> BaitPicker (LocalScript)
-- 로컬 파일: src/client/BaitPicker.client.luau
--
-- 미끼 고르기 (표시와 요청만. 쓸 수 있는지는 서버의 FishingService 가 확인)
--   낚싯대를 들고 있으면 중앙 아래 장비 칸(GearBar)의 오른쪽에 버튼이 나옴
--   누르면 지금 가진 미끼의 목록이 버튼 위에 열리고, 하나를 누르면 그 미끼를 씀 (속성 BaitChoice)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local bar = player:WaitForChild("PlayerGui"):WaitForChild("GearBar"):WaitForChild("Bar") :: Frame

local BAITS = { "Bait", "Shrimp", "FancyBait" } -- 목록에 나오는 순서
local NOTES = { Shrimp = "바다용 · " } -- 개수 앞에 붙는 설명
local SLOT, GAP = 84, 8 -- 장비 칸(GearBar)과 같은 크기
local ROW, MENU_WIDTH = 38, 230
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(253, 224, 71)
local GRAY = Color3.fromRGB(165, 180, 200)
local RED = Color3.fromRGB(248, 113, 113)

local gui = Instance.new("ScreenGui")
gui.Name = "BaitPicker"
gui.ResetOnSpawn = false
gui.DisplayOrder = 4 -- 상호작용 안내(PromptBar)보다 위, 가방 같은 창보다 아래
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

-- 장비 칸 오른쪽의 버튼
local button = addText("TextButton", UDim2.new(1, GAP, 0, 0), UDim2.fromOffset(SLOT, SLOT), 14, "", bar)
button.Name = "BaitButton"
button.BackgroundColor3 = Color3.fromRGB(40, 56, 84)
button.BackgroundTransparency = 0.15
button.Visible = false
addCorner(button, 10)
local border = Instance.new("UIStroke")
border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
border.Thickness = 1.5
border.Parent = button
local icon = addText("TextLabel", UDim2.fromOffset(0, 5), UDim2.new(1, 0, 0, 56), 36, "", button)
local countLabel = addText("TextLabel", UDim2.fromOffset(0, 40), UDim2.new(1, -6, 0, 18), 15, "", button)
countLabel.TextXAlignment = Enum.TextXAlignment.Right
countLabel.TextStrokeTransparency = 0.3
countLabel.ZIndex = 2 -- 큰 그림과 겹치면 글자가 위
addText("TextLabel", UDim2.fromOffset(4, 62), UDim2.new(1, -8, 0, 14), 11, "미끼 선택", button)

-- 목록. 바깥을 누르면 닫히게 화면 전체를 투명한 버튼으로 덮음
local cover = addText("TextButton", UDim2.new(), UDim2.fromScale(1, 1), 14, "", gui)
cover.AutoButtonColor = false
cover.Visible = false
local menu = Instance.new("Frame")
menu.AnchorPoint = Vector2.new(0.5, 1)
menu.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
menu.BackgroundTransparency = 0.05
menu.Active = true
menu.Parent = cover
addCorner(menu, 8)
cover.Activated:Connect(function()
	cover.Visible = false
end)

-- 가진 개수. 화려한 미끼는 가방이 아니라 따로 셈
local function getCount(id: string): number
	return if id == "FancyBait" then player:GetAttribute("FancyBait") or 0 else Inventory.Count(player, id)
end

-- 한 줄. id 가 nil 이면 누를 수 없는 안내
local function addRow(index: number, id: string?, rowIcon: string, name: string, count: string)
	local isChosen = id ~= nil and id == (player:GetAttribute("BaitChoice") or "")
	local color = if id == nil then GRAY elseif isChosen then GOLD else WHITE
	local row = addText("TextButton", UDim2.fromOffset(5, 5 + (index - 1) * ROW), UDim2.new(1, -10, 0, ROW - 3), 14, "", menu)
	row.BackgroundColor3 = if isChosen then Color3.fromRGB(72, 66, 34) else Color3.fromRGB(38, 48, 64)
	row.BackgroundTransparency = 0
	row.AutoButtonColor = id ~= nil
	addCorner(row, 6)
	ItemIcon.Set(addText("TextLabel", UDim2.fromOffset(3, 1), UDim2.new(0, 33, 1, -2), 20, "", row), id or "", rowIcon)
	local label = addText("TextLabel", UDim2.fromOffset(38, 0), UDim2.new(1, if count == "" then -44 else -128, 1, 0), 14, name, row)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.TextColor3 = color
	local amount = addText("TextLabel", UDim2.new(1, -92, 0, 0), UDim2.new(0, 84, 1, 0), 13, count, row)
	amount.TextXAlignment = Enum.TextXAlignment.Right
	amount.TextColor3 = color
	if id then
		row.Activated:Connect(function()
			cover.Visible = false
			if not isChosen then
				PlayerAction:FireServer("ChooseBait", 0, id) -- 0: 가방 칸과 상관없음
			end
		end)
	end
end

local function drawMenu()
	for _, child in menu:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local rows = 0
	for _, id in BAITS do
		local count = getCount(id)
		if count > 0 then
			rows += 1
			local item = Inventory.Items[id]
			addRow(rows, id, item.Icon, item.Name, string.format("%s%d개", NOTES[id] or "", count))
		end
	end
	if rows == 0 then
		rows = 1
		addRow(rows, nil, "🥓", "가진 미끼가 없어요", "")
	end
	rows += 1
	addRow(rows, "", "🚫", "미끼 없이", "")

	local height = rows * ROW + 7
	menu.Size = UDim2.fromOffset(MENU_WIDTH, height)
	-- 버튼 바로 위. 화면 밖으로 나가지 않게 함
	local top = button.AbsolutePosition - gui.AbsolutePosition
	menu.Position = UDim2.fromOffset(
		math.clamp(top.X + SLOT / 2, MENU_WIDTH / 2 + 4, math.max(MENU_WIDTH / 2 + 4, gui.AbsoluteSize.X - MENU_WIDTH / 2 - 4)),
		math.max(height + 4, top.Y - 8)
	)
end

local function refresh()
	local held = Inventory.Items[(Inventory.GetEquipped(player, player:GetAttribute("HeldSlot") or ""))]
	button.Visible = held ~= nil and held.IsRod == true and not player:GetAttribute("Downed")
	if not button.Visible then
		cover.Visible = false -- 낚싯대를 내리면 목록도 닫음
		return
	end
	local id = player:GetAttribute("BaitChoice") or ""
	local item = Inventory.Items[id]
	local count = if item then getCount(id) else 0
	icon.TextTransparency = if item then 0 else 0.55
	icon.TextColor3 = if item then WHITE else Color3.new(0, 0, 0) -- 고르지 않았으면 그림자 모양 (GearBar 의 빈 칸과 같음)
	ItemIcon.Set(icon, if item then id else "Bait", if item then item.Icon else "🥓")
	countLabel.Text = if item then tostring(count) else ""
	countLabel.TextColor3 = if count > 0 then WHITE else RED
	border.Color = if item then GOLD else Color3.fromRGB(96, 104, 116)
	if cover.Visible then
		drawMenu()
	end
end

button.Activated:Connect(function()
	drawMenu()
	cover.Visible = true
end)

-- 가방, 든 장비, 고른 미끼가 바뀌면 다시 그림. 한꺼번에 여러 개 바뀌어도 한 번만
local refreshQueued = false
player.AttributeChanged:Connect(function()
	if refreshQueued then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		refresh()
	end)
end)
refresh()
