-- StarterPlayer -> StarterPlayerScripts -> EquipMenu (ModuleScript)
-- 로컬 파일: src/client/EquipMenu.luau
--
-- 장비 창의 칸을 오른쪽 클릭하면 뜨는 메뉴. EquipmentUI 가 사용 (표시와 요청만. 판단은 서버)
--   해제하기: 벗어서 가방에 넣음 / 수리하기: 천으로 옷을 수선함. 바느질도구가 없으면 천이 두 배로 듦 (도구와 무기는 수리할 수 없음)
--   바꾸기(테스트용, Studio 에서만): 그 칸에 넣을 수 있는 모든 아이템의 목록. 가지고 있지 않아도 고르면 바로 장착됨
--     여러 개를 이어서 입어 볼 수 있게 고른 뒤에도 목록은 열려 있고, 바깥을 누르면 닫힘

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local RecipeCatalog = require(ReplicatedStorage:WaitForChild("RecipeCatalog"))
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local ItemTooltip = require(script.Parent:WaitForChild("ItemTooltip"))

local EquipMenu = {}

local WIDTH, ROW, HEADER = 230, 36, 32
local MAX_ROWS = 12 -- 목록이 이보다 길면 스크롤
local ROW_COLOR = Color3.fromRGB(38, 48, 64)
local WORN_COLOR = Color3.fromRGB(62, 92, 136) -- 지금 착용한 것
local WHITE, GRAY = Color3.new(1, 1, 1), Color3.fromRGB(140, 150, 165)

local gui = Instance.new("ScreenGui")
gui.Name = "EquipMenu"
gui.ResetOnSpawn = false
gui.DisplayOrder = 15 -- 장비 창과 가방 창보다 위, 아이템 정보 패널(20)보다 아래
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
menu.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
menu.Active = true
menu.ZIndex = 2
menu.Parent = gui
addCorner(menu, 8)
local border = Instance.new("UIStroke")
border.Color = Color3.fromRGB(96, 104, 116)
border.Parent = menu

local title = Instance.new("TextLabel")
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.new(1, -24, 0, HEADER)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.TextColor3 = Color3.fromRGB(253, 224, 71)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "바꾸기 (테스트용)"
title.ZIndex = 3
title.Parent = menu

local list = Instance.new("ScrollingFrame")
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.ZIndex = 3
list.Parent = menu

local watching: RBXScriptConnection? = nil -- 메뉴를 연 칸의 아이템이 바뀌는지 지켜봄

local function clear()
	if watching then
		watching:Disconnect()
		watching = nil
	end
	list:ClearAllChildren()
	ItemTooltip.Hide("EquipMenu")
end

function EquipMenu.IsOpen(): boolean
	return gui.Enabled
end

function EquipMenu.Close()
	gui.Enabled = false
	clear()
end
cover.Activated:Connect(EquipMenu.Close)
cover.MouseButton2Click:Connect(EquipMenu.Close)

local function addRow(index: number, text: string, color: Color3): TextButton
	local button = Instance.new("TextButton")
	button.Position = UDim2.fromOffset(4, 2 + (index - 1) * ROW)
	button.Size = UDim2.new(1, -12, 0, ROW - 2)
	button.BackgroundColor3 = ROW_COLOR
	button.Font = Enum.Font.GothamBold
	button.TextSize = 15
	button.TextColor3 = color
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.TextTruncate = Enum.TextTruncate.AtEnd
	button.Text = text
	button.ZIndex = 4
	button.Parent = list
	addCorner(button, 6)
	return button
end

-- 크기를 맞추고 corner(화면 좌표)에 놓음. 화면 밖으로 나가지 않게 함
local function place(rows: number, hasTitle: boolean, corner: Vector2)
	local top = if hasTitle then HEADER else 2
	local room = gui.AbsoluteSize.Y - top - 20
	local shown = math.min(rows * ROW + 2, MAX_ROWS * ROW + 2, math.max(ROW, room))
	local height = top + shown + 2
	title.Visible = hasTitle
	list.Position = UDim2.fromOffset(0, top)
	list.Size = UDim2.new(1, 0, 0, shown)
	list.CanvasSize = UDim2.fromOffset(0, rows * ROW + 2)
	list.CanvasPosition = Vector2.zero
	menu.Size = UDim2.fromOffset(WIDTH, height)
	local spot = corner - gui.AbsolutePosition
	menu.Position = UDim2.fromOffset(
		math.clamp(spot.X, 0, math.max(0, gui.AbsoluteSize.X - WIDTH - 8)),
		math.clamp(spot.Y, 0, math.max(0, gui.AbsoluteSize.Y - height - 8))
	)
	gui.Enabled = true
end

-- 이 칸에 넣을 수 있는 모든 아이템: 도구는 종류끼리, 그 안에서는 등급 순서
local function listItems(slotId: string): { any }
	local items = {}
	for _, item in Inventory.Items do
		if item.Slots and table.find(item.Slots, slotId) and (not item.Quality or item.Quality == 2.5) then -- 수제 옷은 가운데 성능만
			table.insert(items, item)
		end
	end
	table.sort(items, function(a, b)
		local kindA, kindB = a.Kind or "", b.Kind or ""
		if kindA ~= kindB then
			return kindA < kindB
		elseif a.Tier ~= b.Tier then
			return a.Tier < b.Tier
		end
		return a.Id < b.Id
	end)
	return items
end

-- 바꾸기 목록. 내 캐릭터가 가려지지 않게 장비 창(panel)의 오른쪽 옆에 놓음
local function openList(slotId: string, panel: GuiObject)
	clear()
	local items = listItems(slotId)
	local buttons: { [string]: TextButton } = {}
	for index, item in items do
		local button = addRow(index, item.Name, Inventory.GetColor(item))
		local padding = Instance.new("UIPadding") -- 이름 왼쪽에 그림 자리
		padding.PaddingLeft = UDim.new(0, 38)
		padding.Parent = button
		local icon = Instance.new("TextLabel")
		icon.Position = UDim2.fromOffset(-36, 1)
		icon.Size = UDim2.fromOffset(33, ROW - 4)
		icon.BackgroundTransparency = 1
		icon.TextSize = 18
		icon.TextColor3 = WHITE
		icon.ZIndex = 5
		icon.Parent = button
		ItemIcon.Set(icon, item.Id, item.Icon)
		button.Activated:Connect(function()
			PlayerAction:FireServer("TestEquip", slotId, item.Id)
		end)
		button.MouseEnter:Connect(function()
			ItemTooltip.Show("EquipMenu", item.Id, item.Durability)
		end)
		button.MouseLeave:Connect(function()
			ItemTooltip.Hide("EquipMenu")
		end)
		buttons[item.Id] = button
	end
	if #items == 0 then -- 등
		addRow(1, "  이 칸의 아이템이 아직 없어요", GRAY).AutoButtonColor = false
	end

	local function markWorn()
		local worn = Inventory.GetEquipped(player, slotId)
		for id, button in buttons do
			button.BackgroundColor3 = if id == worn then WORN_COLOR else ROW_COLOR
		end
	end
	watching = player:GetAttributeChangedSignal("Equip_" .. slotId):Connect(markWorn)
	markWorn()
	place(math.max(1, #items), true, panel.AbsolutePosition + Vector2.new(panel.AbsoluteSize.X + 8, 40))
end

-- slotId: 장착 칸, cell: 누른 칸, panel: 장비 창
function EquipMenu.Open(slotId: string, cell: GuiObject, panel: GuiObject)
	clear()
	local id, durability = Inventory.GetEquipped(player, slotId)
	local item = Inventory.Items[id]
	local rows = 0
	local function add(text: string, color: Color3, onClick: (() -> ())?)
		rows += 1
		local button = addRow(rows, "  " .. text, color)
		button.AutoButtonColor = onClick ~= nil
		if onClick then
			button.Activated:Connect(onClick)
		end
	end
	if item then
		add("🎒 해제하기", WHITE, function()
			EquipMenu.Close()
			PlayerAction:FireServer("Unequip", slotId)
		end)
		if item.IsWaist then
			add(if item.BagSlots then string.format("🎒 가방 +%d칸", item.BagSlots) else "🔫 권총 칸 +1", GRAY) -- 닳지 않아서 수리할 것이 없음
		elseif item.IsGear then
			add("🧵 수리하기 · 도구는 안 돼요", GRAY)
		elseif durability >= item.Durability then
			add("🧵 수리하기 · 멀쩡해요", GRAY)
		else
			local cost = {}
			for _, need in RecipeCatalog.GetRepairCost(player) do -- 바느질도구가 없으면 두 배
				local material = Inventory.Items[need[1]]
				table.insert(cost, string.format("%s %s %d", material.Icon, material.Name, need[2]))
			end
			add("🧵 수리하기 · " .. table.concat(cost, ", "), WHITE, function()
				EquipMenu.Close()
				PlayerAction:FireServer("Repair", "Equip", slotId) -- 천이 있는지는 서버가 확인
			end)
		end
	end
	if RunService:IsStudio() then
		add("🔁 바꾸기 (테스트용)", Color3.fromRGB(253, 224, 71), function()
			openList(slotId, panel)
		end)
	end
	if rows == 0 then
		EquipMenu.Close() -- 게시된 게임의 빈칸
		return
	end
	-- 열어 둔 사이 다른 것으로 바뀌면 닫음 (내구도만 줄었을 때는 그대로)
	watching = player:GetAttributeChangedSignal("Equip_" .. slotId):Connect(function()
		if Inventory.GetEquipped(player, slotId) ~= id then
			EquipMenu.Close()
		end
	end)
	place(rows, false, cell.AbsolutePosition + cell.AbsoluteSize * 0.6)
end

return EquipMenu
