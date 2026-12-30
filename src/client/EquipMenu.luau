-- StarterPlayer -> StarterPlayerScripts -> EquipMenu (ModuleScript)
-- 로컬 파일: src/client/EquipMenu.luau
--
-- 장비 창의 칸을 오른쪽 클릭하면 뜨는 메뉴. EquipmentUI 가 사용 (표시와 요청만. 판단은 서버)
--   해제하기: 벗어서 가방에 넣음 / 수리하기: 천으로 옷을 수선함. 바느질도구가 없으면 천이 두 배로 듦 (도구와 무기는 수리할 수 없음)
--   바꾸기(테스트용, Studio 에서만): 그 칸에 넣을 수 있는 모든 아이템의 목록. 가지고 있지 않아도 고르면 바로 장착됨
--     여러 개를 이어서 입어 볼 수 있게 고른 뒤에도 목록은 열려 있고, 바깥을 누르면 닫힘
--   꾸미기 탭의 칸(OpenStyle): 산 꾸미기 옷 가운데 그 칸에 입을 수 있는 것의 목록. StyleTab 이 사용
--   꾸미기 탭의 캐릭터 위쪽 칸: 머리(OpenHair. 무료 헤어의 모양과 색, 세트에 든 헤어), 눈(OpenFace), 입(OpenMouth). 눈과 입은 모두 무료

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local RecipeCatalog = require(ReplicatedStorage:WaitForChild("RecipeCatalog"))
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local ItemTooltip = require(script.Parent:WaitForChild("ItemTooltip"))
local StyleCatalog = require(ReplicatedStorage:WaitForChild("StyleCatalog"))
local StylePreview = require(script.Parent:WaitForChild("StylePreview"))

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
local watchingMore: { RBXScriptConnection } = {} -- 머리·눈·입 고르기가 지켜보는 속성들

local function clear()
	if watching then
		watching:Disconnect()
		watching = nil
	end
	for _, connection in watchingMore do
		connection:Disconnect()
	end
	table.clear(watchingMore)
	player:SetAttribute("StylePick", nil)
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
local function placeBox(width: number, tall: number, hasTitle: boolean, corner: Vector2) -- tall: 내용의 높이. 화면보다 길면 스크롤
	local top = if hasTitle then HEADER else 2
	-- 꺼져 있던 화면은 처음 열 때 크기를 아직 모르므로, 켜져 있는 장비 창의 화면으로 계산
	local screen = (gui.Parent :: Instance):FindFirstChild("EquipmentUI") :: ScreenGui? or gui
	local shown = math.min(tall, math.max(ROW, screen.AbsoluteSize.Y - top - 20))
	local height = top + shown + 2
	title.Visible = hasTitle
	list.Position = UDim2.fromOffset(0, top)
	list.Size = UDim2.new(1, 0, 0, shown)
	list.CanvasSize = UDim2.fromOffset(0, tall)
	list.CanvasPosition = Vector2.zero
	menu.Size = UDim2.fromOffset(width, height)
	local spot = corner - screen.AbsolutePosition
	menu.Position = UDim2.fromOffset(
		math.clamp(spot.X, 0, math.max(0, screen.AbsoluteSize.X - width - 8)),
		math.clamp(spot.Y, 0, math.max(0, screen.AbsoluteSize.Y - height - 8))
	)
	gui.Enabled = true
end
local function place(rows: number, hasTitle: boolean, corner: Vector2)
	placeBox(WIDTH, math.min(rows, MAX_ROWS) * ROW + 2, hasTitle, corner)
	list.CanvasSize = UDim2.fromOffset(0, rows * ROW + 2)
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
	title.Text = "바꾸기 (테스트용)"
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

-- 꾸미기 칸의 메뉴: 산 옷의 목록과, 벗기·일반 장비 감추기. 고르면 바로 입고 닫힘 (산 옷인지는 서버가 다시 확인)
function EquipMenu.OpenStyle(slotId: string, cell: GuiObject)
	clear()
	local slot = StyleCatalog.SlotById[slotId]
	local worn = player:GetAttribute("Style_" .. slotId) or ""
	title.Text = slot.Icon .. " " .. slot.Name
	local rows = 0
	local function add(text: string, color: Color3, value: string?): TextButton
		rows += 1
		local button = addRow(rows, text, color)
		button.AutoButtonColor = value ~= nil
		if value then
			button.Activated:Connect(function()
				EquipMenu.Close()
				player:SetAttribute("TryStyle", nil) -- 미리 입어보던 것을 끝내야 고른 옷이 보임
				PlayerAction:FireServer("WearStyle", slotId, value)
			end)
		end
		return button
	end
	for _, set in StyleCatalog.Sets do
		if StyleCatalog.Has(set.Id, slotId) and StyleCatalog.Owns(player, set.Id) then
			local button = add(set.Name, WHITE, set.Id)
			button.BackgroundColor3 = if worn == set.Id then WORN_COLOR else ROW_COLOR
			local padding = Instance.new("UIPadding") -- 이름 왼쪽에 그림 자리
			padding.PaddingLeft = UDim.new(0, 42)
			padding.Parent = button
			local picture = Instance.new("ViewportFrame")
			picture.Position = UDim2.fromOffset(-39, 1)
			picture.Size = UDim2.fromOffset(36, ROW - 4)
			picture.BackgroundTransparency = 1
			picture.ZIndex = 5
			picture.Parent = button
			StylePreview.Set(picture, set.Id, slotId)
		end
	end
	if rows == 0 then
		add("  이 칸에 입을 옷이 아직 없어요", GRAY)
	end
	if worn ~= "" and worn ~= "Hide" then
		add("  👕 벗기", WHITE, "")
	end
	if #slot.Replaces > 0 then -- 가방과 다리는 감출 일반 장비가 없음
		if worn == "Hide" then
			add("  👁️ 일반 장비 보이기", WHITE, "")
		else
			add("  🚫 일반 장비 감추기", WHITE, "Hide")
		end
	end
	watching = player:GetAttributeChangedSignal("StyleOwned"):Connect(EquipMenu.Close) -- 목록이 달라졌으면 다시 열게
	place(rows, true, cell.AbsolutePosition + cell.AbsoluteSize * 0.6)
end

-- 머리·눈·입 고르기: 묶음마다 그림을 늘어놓음. 이어서 바꿔 볼 수 있게 골라도 열려 있고, 바깥을 누르면 닫힘
-- Draw: 칸의 그림을 그림, Key: 이 글자가 바뀌면 그림을 다시 그림, IsPicked: 지금 고른 것인지, Color: 그림 대신 칠할 색
type Choice = { Id: string, Name: string, Draw: ((ViewportFrame) -> ())?, Key: (() -> string)?, Color: Color3?, IsPicked: () -> boolean, OnPick: () -> () }
type ChoiceGroup = { Name: string, Items: { Choice } }
local PICK_CELL, PICK_GAP, PICK_TITLE = 62, 6, 26
local function openPicker(part: string, name: string, groups: { ChoiceGroup }, attributes: { string }, cell: GuiObject, columns: number) -- columns: 한 줄의 칸 수
	clear()
	player:SetAttribute("StylePick", part) -- 고르는 동안 장비 창(EquipmentUI)이 얼굴을 확대함
	title.Text = name
	local top = 0
	local refreshes: { () -> () } = {}
	for _, group in groups do
		if #group.Items == 0 then
			continue
		end
		local label = Instance.new("TextLabel")
		label.Position = UDim2.fromOffset(4, top)
		label.Size = UDim2.new(1, -8, 0, PICK_TITLE)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 13
		label.TextColor3 = WHITE
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.Text = group.Name
		label.ZIndex = 4
		label.Parent = list
		top += PICK_TITLE
		for index, item in group.Items do
			local place = index - 1
			local button = Instance.new("TextButton")
			button.Name = item.Id
			button.Position = UDim2.fromOffset(4 + place % columns * (PICK_CELL + PICK_GAP), top + place // columns * (PICK_CELL + PICK_GAP))
			button.Size = UDim2.fromOffset(PICK_CELL, PICK_CELL)
			button.BackgroundColor3 = ROW_COLOR
			button.Font = Enum.Font.GothamBold
			button.TextSize = 11
			button.TextColor3 = WHITE
			button.TextYAlignment = Enum.TextYAlignment.Bottom
			button.TextTruncate = Enum.TextTruncate.AtEnd
			button.Text = item.Name
			button.ZIndex = 4
			button.Parent = list
			addCorner(button, 6)
			local mark = Instance.new("UIStroke")
			mark.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			mark.Color = Color3.fromRGB(244, 163, 196)
			mark.Thickness = 2.5
			mark.Parent = button
			local picture = Instance.new("ViewportFrame")
			picture.Position = UDim2.fromOffset(3, 3)
			picture.Size = UDim2.new(1, -6, 1, -18)
			picture.BackgroundTransparency = 1
			picture.ZIndex = 5
			picture.Parent = button
			if item.Color then
				picture.BackgroundTransparency = 0
				picture.BackgroundColor3 = item.Color
				addCorner(picture, 6)
			end
			local drawn: string? = nil
			table.insert(refreshes, function()
				mark.Enabled = item.IsPicked()
				local key = if item.Key then item.Key() else ""
				if item.Draw and drawn ~= key then
					drawn = key
					item.Draw(picture)
				end
			end)
			button.Activated:Connect(item.OnPick)
		end
		top += math.ceil(#group.Items / columns) * (PICK_CELL + PICK_GAP) + 2
	end
	local function refresh()
		for _, run in refreshes do
			run()
		end
	end
	refresh()
	for _, attribute in attributes do
		table.insert(watchingMore, player:GetAttributeChangedSignal(attribute):Connect(refresh))
	end
	-- 창 안의 내 캐릭터가 가려지지 않게 장비 창의 오른쪽 옆에 놓음 (칸의 부모는 창과 같은 크기)
	local panel = cell.Parent :: GuiObject
	placeBox(8 + columns * (PICK_CELL + PICK_GAP) + 10, top, true, panel.AbsolutePosition + Vector2.new(panel.AbsoluteSize.X + 8, 40))
end

-- 눈: 모양마다 눈동자 색
function EquipMenu.OpenFace(cell: GuiObject)
	local groups: { ChoiceGroup } = {}
	for _, group in StyleCatalog.FaceGroups do
		local items: { Choice } = {}
		for _, face in StyleCatalog.Faces do
			if face.Group == group.Id and (not face.SetId or StyleCatalog.Owns(player, face.SetId)) then
				table.insert(items, {
					Id = face.Id,
					Name = face.Name,
					Draw = function(picture)
						StylePreview.SetHead(picture, "Eyes", face)
					end,
					IsPicked = function()
						return StyleCatalog.GetPickedFace(player).Id == face.Id
					end,
					OnPick = function()
						PlayerAction:FireServer("StyleFace", face.Id)
					end,
				})
			end
		end
		table.insert(groups, { Name = group.Name, Items = items })
	end
	openPicker("Eyes", "👁️ 눈", groups, { "StyleFace" }, cell, 5)
end

function EquipMenu.OpenMouth(cell: GuiObject)
	local items: { Choice } = {}
	for _, mouth in StyleCatalog.Mouths do
		table.insert(items, {
			Id = mouth.Id,
			Name = mouth.Name,
			Draw = function(picture)
				StylePreview.SetHead(picture, "Mouth", nil, mouth)
			end,
			IsPicked = function()
				return StyleCatalog.GetPickedMouth(player).Id == mouth.Id
			end,
			OnPick = function()
				PlayerAction:FireServer("StyleMouth", mouth.Id)
			end,
		})
	end
	openPicker("Mouth", "👄 입", { { Name = "무료 입 모양", Items = items } }, { "StyleMouth" }, cell, 5)
end

-- 머리: 무료 헤어의 모양과 색, 세트에 든 헤어. 없는 세트의 것(🔒)을 누르면 그 세트를 미리 입어 보고 상점에서 고른 것으로 나옴
function EquipMenu.OpenHair(cell: GuiObject)
	local function getSetHair(): string? -- 지금 하고 있는 세트의 헤어
		local id = player:GetAttribute("Style_Hair") or ""
		return if player:GetAttribute("StyleOn") and StyleCatalog.Has(id, "Hair") then id else nil
	end
	local function pickFree(shape: string, color: number)
		player:SetAttribute("TryStyle", nil) -- 미리 입어보던 것을 끝내야 고른 헤어가 보임
		PlayerAction:FireServer("StyleHair", shape .. color)
	end
	local shapes: { Choice }, colors: { Choice }, sets: { Choice } = {}, {}, {}
	for _, shape in StyleCatalog.HairShapes do
		table.insert(shapes, {
			Id = shape.Id,
			Name = shape.Name,
			Key = function()
				local _, color = StyleCatalog.GetFreeHair(player)
				return tostring(color)
			end,
			Draw = function(picture)
				local _, color = StyleCatalog.GetFreeHair(player)
				StylePreview.SetHead(picture, "Hair", nil, nil, StyleCatalog.MakeFreeHair(shape.Id, color))
			end,
			IsPicked = function()
				return not getSetHair() and (StyleCatalog.GetFreeHair(player)) == shape.Id
			end,
			OnPick = function()
				local _, color = StyleCatalog.GetFreeHair(player)
				pickFree(shape.Id, color)
			end,
		})
	end
	for index, info in StyleCatalog.HairColors do
		table.insert(colors, {
			Id = "Color" .. index,
			Name = info.Name,
			Color = StyleCatalog.MakeFreeHair("Shag", index).Color,
			IsPicked = function()
				local _, color = StyleCatalog.GetFreeHair(player)
				return not getSetHair() and color == index
			end,
			OnPick = function()
				pickFree((StyleCatalog.GetFreeHair(player)), index)
			end,
		})
	end
	for _, set in StyleCatalog.Sets do
		if StyleCatalog.Has(set.Id, "Hair") then
			local isOwned = StyleCatalog.Owns(player, set.Id)
			table.insert(sets, {
				Id = "Set" .. set.Id,
				Name = if isOwned then set.Name else "🔒 " .. set.Name,
				Draw = function(picture)
					StylePreview.SetHead(picture, "Hair", nil, nil, StyleCatalog.GetHair(player, set.Id))
				end,
				IsPicked = function()
					return getSetHair() == set.Id
				end,
				OnPick = function()
					if StyleCatalog.Owns(player, set.Id) then
						player:SetAttribute("TryStyle", nil)
						PlayerAction:FireServer("WearStyle", "Hair", set.Id)
					elseif StylePreview.IsReady() then
						EquipMenu.Close()
						player:SetAttribute("TryStyle", set.Id)
					end
				end,
			})
		end
	end
	table.sort(sets, function(a, b) -- 가진 것부터
		local isA, isB = string.sub(a.Name, 1, #"🔒") ~= "🔒", string.sub(b.Name, 1, #"🔒") ~= "🔒"
		if isA ~= isB then
			return isA
		end
		return a.Id < b.Id
	end)
	openPicker("Hair", "💇 머리", { { Name = "무료 헤어", Items = shapes }, { Name = "🎨 무료 헤어의 색", Items = colors }, { Name = "👗 꾸미기 세트의 헤어", Items = sets } }, { "StyleHair", "Style_Hair", "StyleOn" }, cell, 6)
	table.insert(watchingMore, player:GetAttributeChangedSignal("StyleOwned"):Connect(EquipMenu.Close)) -- 목록이 달라졌으면 다시 열게
end

return EquipMenu
