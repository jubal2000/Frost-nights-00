-- StarterPlayer -> StarterPlayerScripts -> CureMenu (ModuleScript)
-- 로컬 파일: src/client/CureMenu.luau
--
-- 디버프 아이콘을 오른쪽 클릭하면 뜨는 치료 아이템 목록. SurvivalHUD 가 사용
--   가방에 있는 것은 눌러서 바로 쓰고, 없는 것은 흐리게 보임. 실제 치료는 서버가 판단 (PlayerAction "UseSlot")
--   배고픔(IsHunger)은 가방에 있는 음식을 모두 보여 주고, 누르면 바로 먹음 (PlayerAction "EatSlot"). 많으면 스크롤

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))

local CureMenu = {}

local WIDTH, HEADER, ROW = 230, 34, 38
local FOOD_WIDTH = 300 -- 음식 목록은 포만감과 경고까지 보여 주므로 더 넓게
local MAX_ROWS = 7 -- 이보다 많으면 스크롤

local gui = Instance.new("ScreenGui")
gui.Name = "CureMenu"
gui.ResetOnSpawn = false
gui.DisplayOrder = 20
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

-- 메뉴 바깥 아무 곳이나 누르면 닫힘
local cover = Instance.new("TextButton")
cover.Size = UDim2.fromScale(1, 1)
cover.BackgroundTransparency = 1
cover.AutoButtonColor = false
cover.Text = ""
cover.ZIndex = 1
cover.Parent = gui

local menu = Instance.new("Frame")
menu.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
menu.BackgroundTransparency = 0.05
menu.Active = true
menu.ZIndex = 2
menu.Parent = gui
addCorner(menu, 10)
local border = Instance.new("UIStroke")
border.Thickness = 2
border.Parent = menu

local title = Instance.new("TextLabel")
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.new(1, -24, 0, HEADER)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 15
title.TextXAlignment = Enum.TextXAlignment.Left
title.ZIndex = 3
title.Parent = menu

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.fromOffset(0, HEADER)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 5
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.ZIndex = 3
list.Parent = menu

local current: string? = nil -- 메뉴를 연 디버프

function CureMenu.Close()
	gui.Enabled = false
	current = nil
end
cover.Activated:Connect(CureMenu.Close)
cover.MouseButton2Click:Connect(CureMenu.Close)

-- 다 나은 디버프의 메뉴가 열려 있으면 닫음
function CureMenu.CloseFor(debuffId: string)
	if current == debuffId then
		CureMenu.Close()
	end
end

-- 가방에서 그 아이템이 든 칸을 씀. 나눠 쓰는 것은 이미 뜯어서 조금 남은 것부터. action: "UseSlot" 또는 "EatSlot"
local function use(itemId: string, action: string)
	local best, fewest = nil, math.huge
	for slot = 1, Inventory.GetCapacity(player) do
		local id, _, left = Inventory.Read(player, slot)
		if id == itemId and (left or 1) < fewest then
			best, fewest = slot, left or 1
		end
	end
	if best then
		PlayerAction:FireServer(action, best, itemId)
	end
end

type Row = { Id: string, Text: string, CanUse: boolean, IsRisky: boolean }

-- 치료 아이템: 가지고 있는 것부터 위에
local function listCures(ids: { string }): { Row }
	local rows: { Row } = {}
	table.sort(ids, function(a, b)
		return Inventory.Count(player, a) > Inventory.Count(player, b)
	end)
	for _, id in ids do
		local item, count = Inventory.Items[id], Inventory.Count(player, id)
		table.insert(rows, {
			Id = id, CanUse = count > 0, IsRisky = false,
			Text = string.format("   %s %s · %s", item.Icon, item.Name, if count > 0 then string.format("%d개", count) else "없음"),
		})
	end
	return rows
end

-- 가방에 있는 음식: 포만감을 많이 채우는 것부터, 날고기와 날생선은 맨 아래
local function listFoods(): { Row }
	local foods: { any } = {}
	for id, item in Inventory.Items do
		if item.Hunger and Inventory.Count(player, id) > 0 then
			table.insert(foods, item)
		end
	end
	table.sort(foods, function(a, b)
		if (a.IsRaw == true) ~= (b.IsRaw == true) then
			return not a.IsRaw
		elseif a.Hunger ~= b.Hunger then
			return a.Hunger > b.Hunger
		end
		return a.Id < b.Id
	end)
	local rows: { Row } = {}
	for _, item in foods do
		table.insert(rows, {
			Id = item.Id, CanUse = true, IsRisky = item.IsRaw == true,
			Text = string.format("   %s %s x%d · 포만감 +%d%s", item.Icon, item.Name, Inventory.Count(player, item.Id), item.Hunger, if item.IsRaw then " · ⚠️ 감염" else ""),
		})
	end
	if #rows == 0 then
		table.insert(rows, { Id = "", CanUse = false, IsRisky = false, Text = "   가방에 먹을 것이 없어요" })
	end
	return rows
end

-- info: SurvivalHUD 의 디버프 한 줄 (Id, Name, Icon, Color, Cures 또는 IsHunger), tile: 누른 아이콘
function CureMenu.Open(info: any, tile: GuiObject)
	for _, child in list:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local rows = if info.IsHunger then listFoods() else listCures(table.clone(info.Cures))
	local width = if info.IsHunger then FOOD_WIDTH else WIDTH
	for index, row in rows do
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(5, (index - 1) * ROW)
		button.Size = UDim2.new(1, -10, 0, ROW - 4)
		button.BackgroundColor3 = Color3.fromRGB(38, 48, 64)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 15
		button.TextColor3 = if row.IsRisky then Color3.fromRGB(253, 186, 116) else Color3.new(1, 1, 1)
		button.TextTransparency = if row.CanUse then 0 else 0.55
		button.AutoButtonColor = row.CanUse
		button.TextXAlignment = Enum.TextXAlignment.Left
		button.TextTruncate = Enum.TextTruncate.AtEnd
		button.Text = row.Text
		button.ZIndex = 3
		button.Parent = list
		addCorner(button, 7)
		button.Activated:Connect(function()
			if row.CanUse then
				CureMenu.Close()
				use(row.Id, if info.IsHunger then "EatSlot" else "UseSlot")
			end
		end)
	end
	title.Text = if info.IsHunger then info.Icon .. " 눌러서 바로 먹기" else string.format("%s %s 치료", info.Icon, info.Name)
	title.TextColor3 = info.Color
	border.Color = info.Color

	-- 아이콘 바로 위에, 화면을 벗어나지 않게
	local listHeight = math.min(#rows, MAX_ROWS) * ROW
	local height = HEADER + listHeight + 3
	list.Size = UDim2.new(1, 0, 0, listHeight)
	list.CanvasSize = UDim2.fromOffset(0, #rows * ROW)
	list.CanvasPosition = Vector2.zero
	menu.Size = UDim2.fromOffset(width, height)
	menu.Position = UDim2.fromOffset(
		math.clamp(tile.AbsolutePosition.X, 8, math.max(8, gui.AbsoluteSize.X - width - 8)),
		math.max(8, tile.AbsolutePosition.Y - height - 8)
	)
	current = info.Id
	gui.Enabled = true
end

return CureMenu
