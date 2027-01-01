-- StarterPlayer -> StarterPlayerScripts -> InventoryUI (LocalScript)
-- 로컬 파일: src/client/InventoryUI.client.luau
--
-- 내 가방(6x5칸)과 수납 가구 창 (표시와 요청만. 판단은 서버)
--   가방: B 키 또는 오른쪽 아래 "가방" 버튼으로 열고 닫음
--   가구를 열면 왼쪽에 가구 칸, 오른쪽에 가방이 함께 나옴. 칸을 누르면 그 칸의 아이템이 반대쪽으로 옮겨짐
--   창은 화면 오른쪽에 나오고, 장비 창(EquipmentUI)을 열면 장비는 왼쪽, 가방은 오른쪽에 함께 나옴
--   가구를 열지 않았을 때 옷을 누르면 입음. 아이템에 마우스를 올리면 정보 패널이 나옴
--   가방의 아이템을 오른쪽 클릭하면 메뉴가 나옴: 먹기·사용하기·장착하기, 굽기, 분해하기, 나누기, 버리기 (할 수 있는 것만)
--   칸의 왼쪽 위에는 종류 표시(옷, 식량, 탄환, 도구, 조리법, 제작 재료, 약초, 미끼, 치료), 오른쪽 위에는 개수. 2등급부터는 칸의 배경색이 등급을 나타냄 (SlotMark)
--   위쪽의 필터 탭을 누르면 그 종류의 아이템만 보임. 종류가 없는 것(부러진 화살, 가구)은 "전체"에서만
--   가방 제목 옆의 "정돈" 버튼은 같은 아이템끼리 모으고 앞 칸부터 채움
--   미끼는 메뉴의 "미끼 사용"으로 고름. 화려한 미끼는 가방 칸을 차지하지 않고 맨 아래의 "구매 아이템" 줄에 따로 나옴 (버리거나 옮길 수 없음)
--   낚시로 건진 상자와 전설의 상자(속성 VanishAt)는 칸 아래에 곧 사라진다는 경고와 남은 시간이 나옴
--   가구를 연 채로 E 를 다시 누르면 모두 꺼내고 창을 닫음 (공용상자와 썰매는 물건을 두는 곳이라 꺼내지 않고 닫기만)
--   가구 창은 멀어지거나 기절하거나 판이 끝나면 저절로 닫힘

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local ButtonLock = require(script.Parent:WaitForChild("ButtonLock")) -- 임무 중에는 필요한 아이템만 누를 수 있음
local DurabilityBar = require(script.Parent:WaitForChild("DurabilityBar"))
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget")) -- 임무의 버튼 안내가 가리킬 이름표
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local SlotMark = require(script.Parent:WaitForChild("SlotMark")) -- 칸의 종류 표시와 등급 배경색
local ItemTooltip = require(script.Parent:WaitForChild("ItemTooltip"))
local WindowLayout = require(ReplicatedStorage:WaitForChild("WindowLayout"))

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local EMPTY_COLOR = Color3.fromRGB(30, 38, 52)
local FILLED_COLOR = Color3.fromRGB(58, 74, 98)
local CELL, GAP, COLUMNS, ROWS = WindowLayout.Cell, WindowLayout.Gap, WindowLayout.BagColumns, WindowLayout.BagRows -- 장비 창의 칸과 같은 크기
local MARGIN = 18

local gridLength = WindowLayout.GetLength
local SCROLLBAR = 10
local BOX_WIDTH = gridLength(4) + SCROLLBAR -- 가구는 한 줄에 4칸
local BAG_WIDTH = gridLength(COLUMNS) + SCROLLBAR -- 가방은 한 줄에 6칸
local AREA_HEIGHT = gridLength(ROWS) + 58 + WindowLayout.TabHeight + WindowLayout.PaidHeight

type Cell = { Button: TextButton, Icon: TextLabel, Name: TextLabel, Count: TextLabel, Upgrade: TextLabel, SetWear: (string, number?, number?) -> (), SetKind: (string) -> (), Lock: Frame, SetUsing: (boolean) -> () }
type Area = { Frame: Frame, Title: TextLabel, Hint: TextLabel, Grid: ScrollingFrame, Cells: { Cell } }

local container: Model? = nil -- 지금 열어 둔 가구 (가방만 열었으면 nil)
local containerConnection: RBXScriptConnection? = nil
local besideEquipment = false -- 장비 창 옆에 나란히 열렸는지

local gui = Instance.new("ScreenGui")
gui.Name = "InventoryUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 6
gui.Parent = player:WaitForChild("PlayerGui")

local function addText(className: string, position: UDim2, size: UDim2, textSize: number, text: string, parent: Instance)
	local label = Instance.new(className)
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = text
	label.Parent = parent
	return label
end

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

-- 여는 버튼: 오른쪽 아래의 버튼 묶음에. 오른쪽 위에 찬 칸 수를 작게 보여 줌
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local openButton = addText("TextButton", UDim2.new(), UDim2.new(), 12, "", gui)
MenuButtons.Place(openButton, "Bag", "🎒", "가방", "B")
local usedLabel = addText("TextLabel", UDim2.fromOffset(0, 2), UDim2.new(1, -4, 0, 12), 10, "", openButton)
usedLabel.TextXAlignment = Enum.TextXAlignment.Right
usedLabel.TextColor3 = Color3.fromRGB(165, 180, 200)

local panel = Instance.new("Frame")
WindowLayout.Dock(panel, false) -- 화면 오른쪽
panel.BackgroundColor3 = BACKGROUND
panel.BackgroundTransparency = 0.1
panel.Active = true
panel.Visible = false
panel.Parent = gui
addCorner(panel, 14)
local scale = Instance.new("UIScale")
scale.Parent = panel
local function fitScreen()
	if besideEquipment then
		scale.Scale = WindowLayout.GetSharedScale(gui.AbsoluteSize)
		return
	end
	local size = panel.Size
	scale.Scale = math.clamp(math.min(gui.AbsoluteSize.X / (size.X.Offset + 24), gui.AbsoluteSize.Y / (size.Y.Offset + 24)), 0.3, 1)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)

-- 제목 + 안내 + 격자 (칸이 많으면 스크롤)
local function addArea(width: number): Area
	local frame = Instance.new("Frame")
	frame.Position = UDim2.fromOffset(MARGIN, 10)
	frame.Size = UDim2.fromOffset(width, AREA_HEIGHT)
	frame.BackgroundTransparency = 1
	frame.Parent = panel
	local title = addText("TextLabel", UDim2.new(), UDim2.new(1, -40, 0, 30), 20, "", frame)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local hint = addText("TextLabel", UDim2.fromOffset(0, 30), UDim2.new(1, 0, 0, 20), 13, "", frame)
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextColor3 = Color3.fromRGB(165, 180, 200)
	local grid = Instance.new("ScrollingFrame")
	grid.Position = UDim2.fromOffset(0, 58)
	grid.Size = UDim2.fromOffset(width, gridLength(ROWS))
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.ScrollBarThickness = 6
	grid.CanvasSize = UDim2.new()
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.ScrollingDirection = Enum.ScrollingDirection.Y
	grid.Parent = frame
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(CELL, CELL)
	layout.CellPadding = UDim2.fromOffset(GAP, GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	return { Frame = frame, Title = title, Hint = hint, Grid = grid, Cells = {} }
end
local boxArea = addArea(BOX_WIDTH)
boxArea.Hint.Text = "누르면 가방으로 꺼내기"
boxArea.Title.Size = UDim2.new(1, -106, 0, 30)
boxArea.Title.TextSize = 16
local takeAllButton = addText("TextButton", UDim2.new(1, -106, 0, 2), UDim2.fromOffset(96, 28), 13, "모두 획득", boxArea.Frame)
takeAllButton.BackgroundTransparency = 0
addCorner(takeAllButton, 8)
takeAllButton.Activated:Connect(function()
	if container then
		PlayerAction:FireServer("TakeAll", container)
	end
end)
-- 낚시로 건진 상자의 경고: 첫 줄(4칸) 바로 아래
local vanishWarning = addText("TextLabel", UDim2.fromOffset(0, 58 + gridLength(1) + 14), UDim2.fromOffset(gridLength(4), 40), 14, "⚠️ 곧 사라지는 상자예요!\n안에 남은 물건도 함께 없어져요.", boxArea.Frame)
vanishWarning.TextColor3 = Color3.fromRGB(253, 186, 116)
local vanishTime = addText("TextLabel", UDim2.fromOffset(0, 58 + gridLength(1) + 58), UDim2.fromOffset(gridLength(4), 24), 18, "", boxArea.Frame)
local bagArea = addArea(BAG_WIDTH)
bagArea.Title.Size = UDim2.new(1, -120, 0, 30)
local sortButton = addText("TextButton", UDim2.new(1, -112, 0, 1), UDim2.fromOffset(76, 27), 14, "정돈", bagArea.Frame) -- 오른쪽 위의 닫기 버튼 왼쪽
sortButton.BackgroundTransparency = 0
sortButton.BackgroundColor3 = FILLED_COLOR
addCorner(sortButton, 8)
sortButton.Activated:Connect(function()
	PlayerAction:FireServer("SortBag")
end)
local hovered: { Holder: Instance, Slot: number }? = nil -- 마우스를 올린 칸

-- 종류별 필터 탭: 고른 종류의 칸만 앞으로 모아 보여 줌 (물건의 자리는 바뀌지 않음). 가방을 열 때마다 "전체"로 돌아감
local filter: string? = nil -- 보고 있는 종류 (nil 이면 전체)
local bagHint = "" -- 전체를 볼 때의 안내
local filterTabs: { { Kind: string?, Button: TextButton, Border: UIStroke } } = {}
local setFilter: (string?) -> () -- 아래에서 정의
bagArea.Grid.Position = UDim2.fromOffset(0, 58 + WindowLayout.TabHeight)
local emptyText = addText("TextLabel", UDim2.fromOffset(0, 58 + WindowLayout.TabHeight + 24), UDim2.fromOffset(gridLength(COLUMNS), 30), 15, "이 종류의 아이템이 없어요.", bagArea.Frame)
emptyText.TextColor3 = Color3.fromRGB(165, 180, 200)
emptyText.Visible = false
local function addFilterTab(kind: string?)
	local width, height = 36, 30
	local tab = addText("TextButton", UDim2.fromOffset(#filterTabs * (width + 4), 54), UDim2.fromOffset(width, height), 12, if kind then "" else "전체", bagArea.Frame)
	tab.BackgroundTransparency = 0
	addCorner(tab, 6)
	if kind then
		local size = 16
		SlotMark.DrawIcon(tab, kind, (width - size) / 2, (height - size) / 2, size)
	end
	local border = Instance.new("UIStroke")
	border.Color = Color3.fromRGB(120, 144, 176)
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Parent = tab
	table.insert(filterTabs, { Kind = kind, Button = tab, Border = border })
	tab.Activated:Connect(function()
		setFilter(kind)
	end)
end
addFilterTab(nil)
for _, kind in SlotMark.Kinds do
	addFilterTab(kind.Id)
end
local closeButton = addText("TextButton", UDim2.new(1, -44, 0, 8), UDim2.fromOffset(34, 34), 20, "X", panel)
GuideTarget.Set(openButton, "OpenBag")
GuideTarget.Set(closeButton, "CloseBag")

local menuCover = Instance.new("TextButton") -- 메뉴 바깥을 누르면 닫히게 화면 전체를 덮는 투명한 버튼

-- 화려한 미끼는 가방이 아니라 속성 FancyBait 로 세므로, 0번 칸인 것처럼 다룸
local FANCY_SLOT = 0
local function readSlot(holder: Instance, slot: number): (string, number, number, number?)
	if holder == player and slot == FANCY_SLOT then
		local count = player:GetAttribute("FancyBait") or 0
		return if count > 0 then "FancyBait" else "", count, 0
	end
	return Inventory.Read(holder, slot)
end

-- 마우스를 올린 칸의 아이템 정보 패널
local function updateTooltip()
	if hovered and panel.Visible and not menuCover.Visible then -- 메뉴를 가리지 않게
		local id, count, durability, expire = readSlot(hovered.Holder, hovered.Slot)
		ItemTooltip.Show("Inventory", id, durability, count, expire)
	else
		ItemTooltip.Hide("Inventory")
	end
end

-- 오른쪽 클릭 메뉴
local MENU_WIDTH, MENU_ROW = 264, 36
local menuItemId, menuSlot = "", 0 -- 메뉴를 연 아이템과 가방 칸
menuCover.Text = ""
menuCover.AutoButtonColor = false
menuCover.Size = UDim2.fromScale(1, 1)
menuCover.BackgroundTransparency = 1
menuCover.ZIndex = 50
menuCover.Visible = false
menuCover.Parent = gui
local menu = Instance.new("Frame")
menu.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
menu.Active = true
menu.ZIndex = 51
menu.Parent = menuCover
addCorner(menu, 8)
local menuBorder = Instance.new("UIStroke")
menuBorder.Color = Color3.fromRGB(96, 104, 116)
menuBorder.Parent = menu

local function closeMenu()
	menuCover.Visible = false
end
menuCover.Activated:Connect(closeMenu)
menuCover.MouseButton2Click:Connect(closeMenu)

-- 메뉴의 줄을 모두 지움 (모서리와 테두리는 남김)
local function clearMenu()
	for _, child in menu:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- 메뉴를 height 크기로 corner 에 놓음. 화면 밖으로 나가지 않게 함
local function placeMenu(corner: Vector2, height: number)
	menu.Size = UDim2.fromOffset(MENU_WIDTH, height)
	menu.Position = UDim2.fromOffset(
		math.clamp(corner.X, 0, math.max(0, gui.AbsoluteSize.X - MENU_WIDTH - 8)),
		math.clamp(corner.Y, 0, math.max(0, gui.AbsoluteSize.Y - height - 8))
	)
end

-- 나누기: 메뉴 자리에서 몇 개를 떼어 낼지 고름. 처음에는 절반
local function openSplit(slot: number, id: string)
	local _, count = Inventory.Read(player, slot)
	if count < 2 then
		closeMenu()
		return
	end
	clearMenu()
	local function add(className: string, x: number, row: number, width: number, text: string): any
		local object = addText(className, UDim2.fromOffset(x, 4 + row * MENU_ROW), UDim2.fromOffset(width, MENU_ROW - 2), 15, text, menu)
		object.ZIndex = 52
		if className ~= "TextLabel" then
			object.BackgroundColor3 = Color3.fromRGB(38, 48, 64)
			object.BackgroundTransparency = 0
			addCorner(object, 6)
		end
		return object
	end
	add("TextLabel", 4, 0, 256, "몇 개를 떼어 낼까요?")
	local box = add("TextBox", 96, 1, 72, "")
	box.ClearTextOnFocus = true
	local amount = count // 2
	local function setAmount(value: number?)
		if value and value == value then
			amount = math.clamp(math.floor(value), 1, count - 1) -- 원래 칸에 적어도 1개는 남김
		end
		box.Text = tostring(amount)
	end
	setAmount(amount)
	box.FocusLost:Connect(function()
		setAmount(tonumber(box.Text)) -- 숫자가 아니면 전의 값으로
	end)
	for _, step in { { 4, 44, -10, "-10" }, { 52, 40, -1, "-1" }, { 172, 40, 1, "+1" }, { 216, 44, 10, "+10" } } do
		add("TextButton", step[1], 1, step[2], step[4]).Activated:Connect(function()
			setAmount(amount + step[3])
		end)
	end
	local confirm = add("TextButton", 4, 2, 256, "나누기")
	confirm.BackgroundColor3 = Color3.fromRGB(46, 125, 80)
	confirm.Activated:Connect(function()
		setAmount(tonumber(box.Text))
		closeMenu()
		PlayerAction:FireServer("Split", slot, id, amount) -- 할 수 있는지는 서버가 다시 확인
	end)
	placeMenu(menu.AbsolutePosition - gui.AbsolutePosition, 3 * MENU_ROW + 6)
end

-- 가방 slot 번째 칸의 메뉴를 cell 옆에 띄움
local function openMenu(slot: number, cell: GuiObject)
	local id, stacked, _, expire = readSlot(player, slot)
	local item = Inventory.Items[id]
	local isSpoiled = Inventory.IsSpoiled(id, expire)
	if not item then
		return -- 빈칸
	elseif player:GetAttribute("Using" .. slot) then
		return -- 쓰거나 굽는 중
	elseif ButtonLock.IsItemLocked(id) and not isSpoiled then
		return -- 임무 중에는 지금 쓸 것만
	end
	clearMenu()
	local rows = 0
	local function addRow(text: string, action: string, color: Color3, value: string?)
		local button = addText("TextButton", UDim2.fromOffset(4, 4 + rows * MENU_ROW), UDim2.new(1, -8, 0, MENU_ROW - 2), 15, "  " .. text, menu)
		button.TextXAlignment = Enum.TextXAlignment.Left
		button.TextColor3 = color
		button.BackgroundColor3 = Color3.fromRGB(38, 48, 64)
		button.BackgroundTransparency = 0
		button.ZIndex = 52
		addCorner(button, 6)
		GuideTarget.Set(button, "Menu:" .. action .. ":" .. GuideTarget.GetItemName(id))
		button.Activated:Connect(function()
			if action == "Split" then
				openSplit(slot, id) -- 닫지 않고 그 자리에서 개수를 고름
				return
			end
			closeMenu()
			if action == "Throw" then
				player:SetAttribute("OpenWindow", "") -- 가방을 닫고 겨누기 시작 (ThrowAim)
				player:SetAttribute("ThrowAim", true)
				return
			end
			PlayerAction:FireServer(action, slot, value or id) -- 할 수 있는지는 서버가 다시 확인
		end)
		rows += 1
	end
	local white = Color3.new(1, 1, 1)
	if isSpoiled then -- 못쓰게 된 음식은 버리기만
		addRow("🗑️ 버리기 · 사라짐", "Drop", Color3.fromRGB(252, 165, 165))
	elseif item.Hunger then
		if Inventory.IsRisky(id, expire) then
			addRow("🍴 먹기 · ⚠️ 식중독 위험", "EatSlot", Color3.fromRGB(253, 186, 116))
		elseif item.IsRaw then -- 날고기와 날생선
			addRow("🍴 먹기 · ⚠️ 감염 주의", "EatSlot", Color3.fromRGB(253, 186, 116))
		else
			addRow("🍴 먹기", "EatSlot", white)
		end
	elseif item.UseText then
		addRow("✋ 사용하기 · " .. item.UseText, "UseSlot", white)
	elseif item.Slots then
		addRow("👕 장착하기", "Equip", white)
	end
	if item.IsBait then
		if player:GetAttribute("BaitChoice") == id then
			addRow("🎣 미끼 사용 그만하기", "ChooseBait", white, "")
		else
			addRow("🎣 미끼 사용", "ChooseBait", white)
		end
	end
	if id == "Stone" then
		addRow(if isTouch then "🪨 던지기" else "🪨 던지기 (H)", "Throw", white)
	end
	if item.CooksTo and not isSpoiled then
		addRow(if item.IsHeated then "🔥 데우기 · 불 옆에서" else "🔥 굽기 · 불 옆에서", "Cook", white)
	end
	if item.Salvage then
		local material = Inventory.Items[item.Salvage.Id]
		local _, count = Inventory.Read(player, slot)
		local text = string.format("✂️ 분해하기 · %s %s %d", material.Icon, material.Name, item.Salvage.Count * count)
		if item.Salvage.Chance then
			text ..= string.format(" (%s%d%%)", if count > 1 then "각각 " else "", math.round(item.Salvage.Chance * 100))
		end
		addRow(text, "Salvage", white)
	end
	if slot ~= FANCY_SLOT and stacked > 1 and not isSpoiled then
		addRow("➗ 나누기", "Split", white)
	end
	if slot ~= FANCY_SLOT and not isSpoiled then
		addRow("🗑️ 버리기", "Drop", Color3.fromRGB(252, 165, 165))
	end

	menuItemId, menuSlot = id, slot
	placeMenu(cell.AbsolutePosition - gui.AbsolutePosition + cell.AbsoluteSize * 0.6, rows * MENU_ROW + 6) -- 칸의 오른쪽 아래
	menuCover.Visible = true
	updateTooltip()
end

-- 구매 아이템 줄: 가방 칸과 따로 맨 아래에 있고 스크롤되지 않음. 첫 칸이 화려한 미끼 (구매 아이템이 늘면 다음 칸에)
local paidY = 58 + WindowLayout.TabHeight + gridLength(ROWS) + 10
local paidLine = Instance.new("Frame")
paidLine.Position = UDim2.fromOffset(0, paidY)
paidLine.Size = UDim2.fromOffset(gridLength(COLUMNS), 1)
paidLine.BackgroundColor3 = Color3.fromRGB(96, 104, 116)
paidLine.BorderSizePixel = 0
paidLine.Parent = bagArea.Frame
local paidTitle = addText("TextLabel", UDim2.fromOffset(0, paidY + 4), UDim2.fromOffset(gridLength(COLUMNS), 16), 13, "구매 아이템", bagArea.Frame)
paidTitle.TextXAlignment = Enum.TextXAlignment.Left
paidTitle.TextColor3 = Color3.fromRGB(250, 214, 120)
local function addPaidCell(column: number): TextButton
	local cell = addText("TextButton", UDim2.fromOffset((column - 1) * (CELL + GAP), paidY + 22), UDim2.fromOffset(CELL, CELL), 14, "", bagArea.Frame)
	cell.BackgroundColor3 = Inventory.EmptySlotColor
	cell.BackgroundTransparency = Inventory.EmptySlotTransparency
	cell.AutoButtonColor = false
	addCorner(cell, 8)
	return cell
end
local fancyCell = addPaidCell(1)
for column = 2, COLUMNS do
	addPaidCell(column)
end
local fancyIcon = addText("TextLabel", UDim2.fromOffset(0, 1), UDim2.new(1, 0, 0, 44), 28, "", fancyCell)
local setFancyKind = SlotMark.Add(fancyCell)
local fancyCount = addText("TextLabel", UDim2.new(0, 5, 0, 2), UDim2.new(1, -10, 0, 14), 12, "", fancyCell)
fancyCount.TextXAlignment = Enum.TextXAlignment.Right
fancyCount.ZIndex = 2
fancyCount.TextStrokeTransparency = 0.4
local fancyName = addText("TextLabel", UDim2.new(0, 2, 1, -20), UDim2.new(1, -4, 0, 15), 11, Inventory.Items.FancyBait.Name, fancyCell)
fancyName.TextTruncate = Enum.TextTruncate.AtEnd
fancyName.ZIndex = 2
local function openFancyMenu()
	openMenu(FANCY_SLOT, fancyCell)
end
local fancyLock = ButtonLock.AddCover(fancyCell, 8)
fancyCell.Activated:Connect(openFancyMenu)
fancyCell.MouseButton2Click:Connect(openFancyMenu)
fancyCell.MouseEnter:Connect(function()
	hovered = { Holder = player, Slot = FANCY_SLOT }
	updateTooltip()
end)
fancyCell.MouseLeave:Connect(function()
	if hovered and hovered.Slot == FANCY_SLOT then
		hovered = nil
		updateTooltip()
	end
end)

-- 쓰는 데 시간이 걸리는 아이템(구급상자, 굽는 음식)을 쓰는 동안 칸을 덮는 모래시계. 1초마다 뒤집힘
local function addHourglass(button: GuiObject): (boolean) -> ()
	local cover = ButtonLock.AddCover(button, 8)
	cover.ZIndex = 6
	local glass = addText("TextLabel", UDim2.new(), UDim2.fromScale(1, 1), 28, "⏳", cover)
	glass.ZIndex = 7
	local flip = TweenService:Create(glass, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, false, 0.6), { Rotation = 180 })
	return function(isUsing: boolean)
		if cover.Visible == isUsing then
			return
		end
		cover.Visible = isUsing
		if isUsing then
			glass.Rotation = 0
			flip:Play()
		else
			flip:Cancel()
		end
	end
end

-- holder(가구 또는 플레이어)의 칸을 그대로 그림. 돌려주는 값: 사용 중인 칸 수
local function drawCells(area: Area, holder: Instance, action: string): number
	local cells = area.Cells
	local capacity = Inventory.GetCapacity(holder)
	while #cells > capacity do
		table.remove(cells).Button:Destroy()
	end
	for index = #cells + 1, capacity do
		local button = addText("TextButton", UDim2.new(), UDim2.new(), 14, "", area.Grid)
		button.LayoutOrder = index
		button.BackgroundTransparency = 0
		addCorner(button, 8)
		local count = addText("TextLabel", UDim2.new(0, 5, 0, 2), UDim2.new(1, -10, 0, 14), 12, "", button)
		count.ZIndex = 2 -- 큰 그림과 겹치면 글자가 위
		count.TextStrokeTransparency = 0.4
		count.TextXAlignment = Enum.TextXAlignment.Right -- 왼쪽 위는 종류 표시 자리
		-- 장착한 것보다 주 스탯이 높으면 보이는 녹색 삼각형 (오른쪽 위)
		local upgrade = addText("TextLabel", UDim2.new(1, -18, 0, 1), UDim2.fromOffset(16, 16), 14, "▲", button)
		upgrade.TextColor3 = Color3.fromRGB(74, 222, 128)
		upgrade.TextStrokeTransparency = 0.5
		upgrade.ZIndex = 2
		upgrade.Visible = false
		local name = addText("TextLabel", UDim2.new(0, 2, 1, -20), UDim2.new(1, -4, 0, 15), 11, "", button)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		name.ZIndex = 2
		cells[index] = {
			Button = button,
			Icon = addText("TextLabel", UDim2.fromOffset(0, 1), UDim2.new(1, 0, 0, 44), 28, "", button),
			Name = name,
			Count = count,
			Upgrade = upgrade,
			SetWear = DurabilityBar.Add(button, 2),
			SetKind = SlotMark.Add(button),
			Lock = ButtonLock.AddCover(button, 8),
			SetUsing = addHourglass(button),
		}
		button.Activated:Connect(function()
			if action == "PutItem" and (ButtonLock.IsItemLocked((Inventory.Read(player, index))) or player:GetAttribute("Using" .. index)) then
				return
			end
			if container then
				PlayerAction:FireServer(action, container, index)
			elseif action == "PutItem" then
				local item = Inventory.Items[Inventory.Read(player, index)]
				if item and item.Slots and not isTouch then
					PlayerAction:FireServer("Equip", index) -- 장착할 수 있는지는 서버가 확인
				else
					openMenu(index, button) -- 터치에는 오른쪽 클릭이 없으므로 누르면 메뉴
				end
			end
		end)
		-- 가방의 아이템은 오른쪽 클릭으로 메뉴 (가구를 열어 둔 동안에도 됨)
		if action == "PutItem" then
			button.MouseButton2Click:Connect(function()
				openMenu(index, button)
			end)
		end
		button.MouseEnter:Connect(function()
			hovered = { Holder = if action == "PutItem" then player else container :: Instance, Slot = index }
			updateTooltip()
		end)
		button.MouseLeave:Connect(function()
			local holder = if action == "PutItem" then player else container
			if hovered and hovered.Holder == holder and hovered.Slot == index then
				hovered = nil
				updateTooltip()
			end
		end)
	end

	local used = 0
	for index, cell in cells do
		local id, count, durability, expire = Inventory.Read(holder, index)
		local item = Inventory.Items[id]
		local isSpoiled = Inventory.IsSpoiled(id, expire)
		ItemIcon.Set(cell.Icon, id, if item then item.Icon else "", count)
		cell.Name.Text = if isSpoiled then "못쓰게됨" elseif item then item.Name else ""
		cell.SetWear(id, durability, expire)
		cell.SetKind(id)
		cell.Button.Visible = action ~= "PutItem" or not filter or SlotMark.GetKind(id) == filter
		cell.Count.Text = if item and item.DriesTo and holder.Name == "DryingRack" then (holder:GetAttribute("DryLeft" .. index) or 1) .. "일" -- 다 마를 때까지 남은 날
			elseif item and item.Uses then durability .. "회" elseif count > 1 then "x" .. count else ""
		cell.Upgrade.Visible = holder == player and Inventory.IsUpgrade(player, id, durability)
		local color = if isSpoiled then Color3.fromRGB(248, 113, 113) elseif item then Inventory.GetColor(item) else Color3.new(1, 1, 1)
		cell.Count.TextColor3, cell.Name.TextColor3 = color, color
		cell.Button.BackgroundColor3 = if item then SlotMark.GetBackground(item, FILLED_COLOR) else Inventory.EmptySlotColor
		cell.Button.BackgroundTransparency = if item then 0 else Inventory.EmptySlotTransparency
		local isLocked = holder == player and ButtonLock.IsItemLocked(id)
		local isUsing = holder == player and item ~= nil and player:GetAttribute("Using" .. index) == true
		cell.Lock.Visible = isLocked and not isUsing
		cell.SetUsing(isUsing)
		cell.Button.AutoButtonColor = item ~= nil and not isLocked and not isUsing
		if holder == player then -- 터치 기기에서 가구를 열어 두면 누를 때 메뉴 대신 가구로 옮겨지므로 가리키지 않음
			GuideTarget.Set(cell.Button, if item and not isUsing and not (isTouch and container) then "Bag:" .. GuideTarget.GetItemName(id) else nil)
		end
		used += if item then 1 else 0
	end
	return used
end

-- 사라지는 상자를 열었을 때만 경고와 남은 시간을 보여 줌
local function updateVanish()
	local vanishAt = container and container:GetAttribute("VanishAt")
	vanishWarning.Visible = vanishAt ~= nil
	vanishTime.Visible = vanishAt ~= nil
	if vanishAt then
		-- 칸이 몇 줄이든 마지막 줄의 바로 아래에 (낚시 상자는 1줄, 전설의 상자는 3줄)
		local rows = math.clamp(math.ceil(Inventory.GetCapacity(container :: Instance) / 4), 1, ROWS)
		local bottom = 58 + gridLength(rows)
		vanishWarning.Position = UDim2.fromOffset(0, bottom + 14)
		vanishTime.Position = UDim2.fromOffset(0, bottom + 58)
		local left = math.max(0, math.ceil(vanishAt - workspace:GetServerTimeNow()))
		vanishTime.Text = string.format("⏳ %d:%02d", left // 60, left % 60)
		vanishTime.TextColor3 = if left <= 30 then Color3.fromRGB(248, 113, 113) else Color3.new(1, 1, 1)
	end
end

local function refresh()
	if menuCover.Visible and (readSlot(player, menuSlot) ~= menuItemId or player:GetAttribute("Using" .. menuSlot)) then
		closeMenu() -- 메뉴를 연 아이템이 없어졌거나 쓰는 중
	end
	local used = drawCells(bagArea, player, "PutItem")
	local fancy = player:GetAttribute("FancyBait") or 0
	local fancyId = if fancy > 0 then "FancyBait" else "" -- 없으면 빈칸으로 보임
	fancyCell.BackgroundColor3 = if fancy > 0 then Color3.fromRGB(72, 66, 34) else Inventory.EmptySlotColor
	fancyCell.BackgroundTransparency = if fancy > 0 then 0 else Inventory.EmptySlotTransparency
	fancyCell.AutoButtonColor = fancy > 0
	ItemIcon.Set(fancyIcon, fancyId, if fancy > 0 then Inventory.Items.FancyBait.Icon else "")
	setFancyKind(fancyId)
	fancyName.Visible = fancy > 0
	fancyCount.Text = if fancy > 0 then "x" .. fancy else ""
	fancyLock.Visible = fancy > 0 and ButtonLock.IsItemLocked("FancyBait")
	local filterName: string? = nil
	for _, kind in SlotMark.Kinds do
		if kind.Id == filter then
			filterName = kind.Name
		end
	end
	bagArea.Hint.Text = if filterName then filterName .. "만 보는 중" else bagHint
	for _, tab in filterTabs do
		local isOn = tab.Kind == filter
		tab.Button.BackgroundColor3 = if isOn then FILLED_COLOR else EMPTY_COLOR -- 창의 배경과 같은 계열
		tab.Border.Enabled = isOn
	end
	local hasShown = false
	for _, cell in bagArea.Cells do
		hasShown = hasShown or cell.Button.Visible
	end
	emptyText.Visible = not hasShown
	local capacity = Inventory.GetCapacity(player)
	bagArea.Title.Text = string.format("🎒 내 가방  %d / %d칸", used, capacity)
	usedLabel.Text = string.format("%d/%d", used, capacity)
	if container then
		used = drawCells(boxArea, container, "TakeItem")
		boxArea.Title.Text = string.format("%s  %d / %d칸", container:GetAttribute("DisplayName") or "", used, #boxArea.Cells)
		-- 비어 있으면 버튼을 흐리게
		takeAllButton.BackgroundColor3 = if used > 0 then Color3.fromRGB(46, 125, 80) else EMPTY_COLOR
		takeAllButton.TextTransparency = if used > 0 then 0 else 0.6
		takeAllButton.AutoButtonColor = used > 0
		GuideTarget.Set(takeAllButton, if used > 0 then "TakeAll:" .. container.Name else nil)
	end
	updateVanish()
	updateTooltip()
end

function setFilter(kind: string?)
	filter = kind
	hovered = nil -- 칸이 옮겨지거나 사라짐
	bagArea.Grid.CanvasPosition = Vector2.zero
	refresh()
end

-- 속성이 한꺼번에 여러 개 바뀌어도 한 번만 다시 그림
local refreshQueued = false
local function queueRefresh(attribute: string)
	if refreshQueued or not (attribute == "Lock" or attribute == "Capacity" or attribute == "FancyBait" or string.match(attribute, "^Slot%d") or string.match(attribute, "^DryLeft%d") or string.match(attribute, "^Using%d") or string.match(attribute, "^Equip_")) then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		refresh()
	end)
end
player.AttributeChanged:Connect(queueRefresh)
ButtonLock.OnChange(function()
	queueRefresh("Lock")
end)

-- 뚜껑을 여닫을 모델. 전설의 상자는 내 몫(칸)과 눈에 보이는 상자가 따로 있음
local function getDoors(model: Model): Instance
	local link = model:FindFirstChild("Box")
	return link and link:IsA("ObjectValue") and link.Value or model
end

local function hide()
	if container then
		getDoors(container):SetAttribute("Opened", nil) -- 문은 ContainerDoors 가 닫음 (비어 있으면 열린 채로 둠)
	end
	if containerConnection then
		containerConnection:Disconnect()
		containerConnection = nil
	end
	container = nil
	hovered = nil
	closeMenu()
	panel.Visible = false
	updateTooltip()
end

-- 물건을 넣어 두고 쓰는 곳인지. E 를 다시 눌러도 모두 꺼내지 않음
local function isStorage(model: Model): boolean
	return model.Name == "SharedChest" or model.Name == "Sled"
end

-- opened: 함께 보여 줄 가구 (없으면 가방만). withEquipment: 장비 창 옆에 놓을지
local function show(opened: Model?, withEquipment: boolean)
	hide()
	container = opened
	besideEquipment = withEquipment
	boxArea.Frame.Visible = opened ~= nil
	local bagX = if opened then BOX_WIDTH + MARGIN * 2 else MARGIN
	bagArea.Frame.Position = UDim2.fromOffset(bagX, 10)
	filter = nil
	bagHint = if opened and opened.Name == "SharedChest"
		then "누르면 넣기 (나무토막, 돌, 화강암만) · 오른쪽 클릭: 메뉴"
		elseif opened and opened.Name == "Sled" then "누르면 썰매에 싣기 · 오른쪽 클릭: 메뉴"
		elseif opened and opened.Name == "DryingRack" then "누르면 건조대에 걸기 (힘줄·고기·생선·가죽) · 오른쪽 클릭: 메뉴"
		elseif opened
		then "누르면 가구에 넣기 · 오른쪽 클릭: 메뉴"
		elseif isTouch then "누르면 메뉴"
		else "누르면 장착 · 오른쪽 클릭: 메뉴"
	takeAllButton.Text = if isTouch or (opened and isStorage(opened)) then "모두 획득" else "모두 획득 (E)"
	boxArea.Hint.Text = if opened and (opened.Name == "SharedChest" or opened.Name == "Sled") then "누르면 꺼내기 · 창문과 가구는 손에 듦" else "누르면 가방으로 꺼내기"
	panel.Size = UDim2.fromOffset(bagX + BAG_WIDTH + MARGIN, AREA_HEIGHT + 28)
	fitScreen()
	if opened then
		containerConnection = opened.AttributeChanged:Connect(queueRefresh)
		getDoors(opened):SetAttribute("Opened", true) -- 내 화면에서만. 문·서랍·뚜껑은 ContainerDoors 가 엶
	end
	refresh()
	panel.Visible = true
end

-- 닫기: 장비 창이 함께 열려 있으면 같이 닫힘
local function close()
	hide()
	player:SetAttribute("OpenWindow", "")
end

local function open(opened: Model?)
	show(opened, false)
	player:SetAttribute("OpenWindow", "Inventory") -- 장비 창이 열려 있으면 닫히게
end

-- 가구를 연 채로 E 를 다시 누름: 모두 꺼내고 닫음
-- 그 E 를 계속 누르고 있으면 "열기"가 또 되므로, 떼고 나서 잠깐까지는 같은 가구를 다시 열지 않음
local SAME_PRESS = 0.3
local lastTaken: Model? = nil
local isHeld, releasedAt = false, 0
local function takeAndClose()
	local model = container
	if model then
		if not isStorage(model) then
			PlayerAction:FireServer("TakeAll", model) -- 가방이 가득 차 남은 것은 서버가 알려 줌
		end
		lastTaken = model
		close()
	end
end

local function toggleBag()
	if panel.Visible then
		close()
	else
		open(nil)
	end
end
openButton.Activated:Connect(toggleBag)
closeButton.Activated:Connect(close)
UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and input.KeyCode == Enum.KeyCode.B then
		toggleBag()
	elseif input.KeyCode == Enum.KeyCode.E and container and not UserInputService:GetFocusedTextBox() and not player:GetAttribute("ModalOpen") then
		isHeld = true
		takeAndClose()
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.E and isHeld then
		isHeld, releasedAt = false, os.clock()
	end
end)
player:GetAttributeChangedSignal("OpenWindow"):Connect(function()
	local window = player:GetAttribute("OpenWindow")
	if window == "Equipment" then
		show(nil, true)
	elseif window ~= "Inventory" and panel.Visible then
		hide()
	end
end)
GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType == "OpenContainer" and payload.Container then
		if payload.Container == container then
			takeAndClose() -- 터치나 게임패드로 "열기"를 다시 누름
		elseif payload.Container ~= lastTaken or not (isHeld or os.clock() - releasedAt < SAME_PRESS) then
			open(payload.Container)
		end
	elseif eventType == "CraftEnd" and payload.CloseBag and panel.Visible and not container then
		close() -- 구급상자를 다 씀. 그사이에 가구를 열었으면 그대로 둠
	end
end)
refresh()

local sinceRefresh = 0
while true do
	sinceRefresh += task.wait(0.2)
	if sinceRefresh >= 3 and panel.Visible then -- 음식의 내구도는 속성이 바뀌지 않아도 줄어듦
		sinceRefresh = 0
		refresh()
	end
	if container then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local isNear = root and container.Parent and (root.Position - container:GetPivot().Position).Magnitude <= 11
		if not isNear or player:GetAttribute("Downed") or workspace:GetAttribute("Phase") == "Over" then
			close()
		end
		updateVanish()
	end
end
