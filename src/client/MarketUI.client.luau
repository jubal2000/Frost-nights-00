-- StarterPlayer -> StarterPlayerScripts -> MarketUI (LocalScript)
-- 로컬 파일: src/client/MarketUI.client.luau
--
-- 마켓: Robux 로 사는 것을 모은 창. 화면 오른쪽의 "마켓" 버튼이나 장비 창의 꾸미기 탭(V)을 열면(속성 OpenWindow == "Style") 오른쪽에 나옴
--   위의 탭으로 꾸미기(이 파일)와 아이템(BaitPage. 지금은 화려한 미끼)을 바꿔 봄. 열 때는 항상 꾸미기부터
-- 꾸미기 탭은 상점과 옷장 (표시와 요청만. 판매와 입기는 서버의 StyleService)
--   세트 카드를 누르면 내 캐릭터가 바로 그 옷을 입어 보고, 아래에 자세히 나옴. 산 세트는 한 벌 또는 한 가지씩 정말로 입을 수 있음
--   입어 보는 옷은 장비 창의 미리보기 탭에 따로 나오고, 그 탭을 보는 동안 내 화면에서만 보임(속성 TryStyle, StyleView. 클라이언트가 바꾼 속성이라 서버와 다른 사람에게는 가지 않음). "그만 입어보기"를 누르거나 창을 닫으면 끝남

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local StyleCatalog = require(ReplicatedStorage:WaitForChild("StyleCatalog"))
local WindowLayout = require(ReplicatedStorage:WaitForChild("WindowLayout"))
local StylePreview = require(script.Parent:WaitForChild("StylePreview"))
local BaitPage = require(script.Parent:WaitForChild("BaitPage")) -- 아이템 탭 (화려한 미끼)
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리
local ButtonLock = require(script.Parent:WaitForChild("ButtonLock"))
local MissionReveal = require(script.Parent:WaitForChild("MissionReveal")) -- 임무에서 아직 배우지 않은 것은 감춤

local BACKGROUND, CARD, CARD_ON = Color3.fromRGB(18, 24, 34), Color3.fromRGB(46, 56, 74), Color3.fromRGB(78, 70, 100)
local GRAY, PINK, GOLD = Color3.fromRGB(165, 180, 200), Color3.fromRGB(244, 163, 196), Color3.fromRGB(253, 224, 71)
local GREEN, BUTTON, DISABLED = Color3.fromRGB(46, 125, 80), Color3.fromRGB(62, 92, 136), Color3.fromRGB(54, 62, 76)
local SIZE = WindowLayout.BagSize
local DETAIL = 174 -- 아래의 자세히 보는 부분의 높이
local COLUMNS, GAP = 3, 8
local CARD_WIDTH = (SIZE.X - 28 - 8 - GAP * (COLUMNS - 1)) // COLUMNS
local CARD_HEIGHT = 158

local gui = Instance.new("ScreenGui")
gui.Name = "MarketUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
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
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = text
	label.Parent = parent
	return label
end
local function addButton(position: UDim2, size: UDim2, textSize: number, parent: Instance): TextButton
	local button = addText("TextButton", position, size, textSize, "", parent)
	button.BackgroundTransparency = 0
	button.BackgroundColor3 = BUTTON
	addCorner(button, 8)
	return button
end

-- 마켓 버튼: 화면 오른쪽에 항상 나옴 (가방 창이나 마켓이 그 자리를 덮는 동안만 숨김)
local openButton = addButton(UDim2.new(1, -16, 0.5, 0), UDim2.fromOffset(100, 52), 15, gui)
openButton.Name = "OpenMarket"
openButton.Text = "🛒 마켓"
openButton.AnchorPoint = Vector2.new(1, 0.5)
if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then -- 휴대폰은 화면이 낮아서 가운데에 두면 오른쪽 아래 버튼 묶음과 겹침. 그 바로 위에 한 줄로
	openButton.AnchorPoint = Vector2.new(1, 1)
	openButton.Position = UDim2.new(1, -160, 1, MenuButtons.Top - 10)
	openButton.Size = UDim2.fromOffset(150, 28)
end
openButton.BackgroundColor3 = BACKGROUND
openButton.BackgroundTransparency = 0.3
local openBorder = Instance.new("UIStroke")
openBorder.Color = GOLD
openBorder.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
openBorder.Parent = openButton
ButtonLock.Add(openButton, "OpenMarket") -- 임무 중에는 누를 수 없음
openButton.Activated:Connect(function()
	player:SetAttribute("OpenWindow", "Style")
end)
local function refreshOpenButton()
	local window = player:GetAttribute("OpenWindow")
	local isCovered = window == "Inventory" or window == "Equipment" or window == "Style"
	openButton.Visible = not isCovered and MissionReveal.IsShown("Market", "OpenMarket")
end
player:GetAttributeChangedSignal("OpenWindow"):Connect(refreshOpenButton)
ButtonLock.OnChange(refreshOpenButton)
refreshOpenButton()

local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(SIZE.X, SIZE.Y)
panel.BackgroundColor3 = BACKGROUND
panel.BackgroundTransparency = 0.1
panel.Active = true
panel.Visible = false
panel.Parent = gui
addCorner(panel, 14)
local scale = Instance.new("UIScale")
scale.Parent = panel
WindowLayout.Dock(panel, false)
local function fitScreen()
	scale.Scale = WindowLayout.GetSharedScale(gui.AbsoluteSize)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()
local heading = addText("TextLabel", UDim2.fromOffset(18, 8), UDim2.fromOffset(100, 36), 20, "🛒 마켓", panel)
heading.TextXAlignment = Enum.TextXAlignment.Left
local closeButton = addText("TextButton", UDim2.new(1, -46, 0, 8), UDim2.fromOffset(36, 36), 20, "X", panel)
closeButton.Activated:Connect(function()
	player:SetAttribute("OpenWindow", "")
end)

-- 꾸미기와 아이템 탭. 탭마다 창을 다 덮는 투명한 판(page)이 하나씩 있고 고른 것만 보임
local pages: { [string]: Frame } = {}
for _, id in { "Style", "Bait" } do
	local frame = Instance.new("Frame")
	frame.Name = id
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Visible = id == "Style"
	frame.Parent = panel
	pages[id] = frame
end
closeButton.ZIndex = 2 -- 판보다 앞
local stylePage = pages.Style
BaitPage.Build(pages.Bait)

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.fromOffset(14, 84)
list.Size = UDim2.new(1, -28, 1, -84 - DETAIL - 8)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.CanvasSize = UDim2.new()
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.Parent = stylePage
local grid = Instance.new("UIGridLayout")
grid.CellSize = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
grid.CellPadding = UDim2.fromOffset(GAP, GAP)
grid.SortOrder = Enum.SortOrder.LayoutOrder
grid.Parent = list
local empty = addText("TextLabel", UDim2.fromOffset(14, 84), UDim2.new(1, -28, 0, 120), 15, "", stylePage)
empty.TextColor3 = GRAY
empty.TextWrapped = true

type Offer = { Price: number?, CanBuy: boolean }
local offers: { [string]: Offer } = {} -- 서버가 알려 준 가격
local group = "All"
local selected = StyleCatalog.Sets[1].Id
local refresh: () -> ()

local function getPriceText(setId: string): string
	local offer = offers[setId]
	if StyleCatalog.Owns(player, setId) then
		return "보유 중"
	elseif offer and offer.CanBuy and offer.Price == 0 then
		return "무료"
	elseif offer and offer.CanBuy and offer.Price then
		return "R$ " .. offer.Price
	end
	return "준비 중"
end

local function isWearingAll(setId: string): boolean
	for _, slotId in StyleCatalog.GetSetSlots(setId) do
		if player:GetAttribute("Style_" .. slotId) ~= (if StyleCatalog.Has(setId, slotId) then setId else "Hide") then
			return false
		end
	end
	return player:GetAttribute("StyleOn") == true
end

-- 고른 세트를 미리보기 탭에서 입어 보고 있는지
local function isTryingOn(): boolean
	return player:GetAttribute("TryStyle") == selected and player:GetAttribute("StyleView") == "Try"
end
-- 내 화면의 캐릭터에만 입혀 봄. 이미 입고 있는 세트이면 그대로 보여 줌
local function tryOn(setId: string)
	StylePreview.TryOn(if StylePreview.IsReady() and not isWearingAll(setId) then setId else nil)
end

-- 세트 카드
type Card = { Button: TextButton, Picture: ViewportFrame, Price: TextLabel, Border: UIStroke, IsDrawn: boolean }
local cards: { [string]: Card } = {}
local waitingLabels: { TextLabel } = {}
for index, set in StyleCatalog.Sets do
	local button = addButton(UDim2.new(), UDim2.new(), 13, list)
	button.Name = set.Id
	button.LayoutOrder = index
	local border = Instance.new("UIStroke")
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Color = PINK
	border.Thickness = 2
	border.Parent = button
	local picture = Instance.new("ViewportFrame")
	picture.Position = UDim2.fromOffset(3, 3)
	picture.Size = UDim2.new(1, -6, 1, -42)
	picture.BackgroundTransparency = 1
	picture.Parent = button
	addText("TextLabel", UDim2.new(0, 2, 1, -39), UDim2.new(1, -4, 0, 18), 13, set.Name, button)
	local price = addText("TextLabel", UDim2.new(0, 2, 1, -21), UDim2.new(1, -4, 0, 16), 12, "", button)
	local waiting = addText("TextLabel", picture.Position, picture.Size, 40, "👗", button) -- 옷의 모델이 아직 없을 때만 보임
	waiting.TextTransparency = 0.5
	table.insert(waitingLabels, waiting)
	cards[set.Id] = { Button = button, Picture = picture, Price = price, Border = border, IsDrawn = false }
	button.Activated:Connect(function()
		selected = set.Id
		tryOn(set.Id)
		refresh()
	end)
end

-- 화면에 보이는 카드만 그림 (한 벌에 삼각형이 2만 개쯤이라 한꺼번에 그리지 않음)
local function drawVisible()
	if not panel.Visible or not stylePage.Visible or not StylePreview.IsReady() then
		return
	end
	local top, bottom = list.AbsolutePosition.Y, list.AbsolutePosition.Y + list.AbsoluteSize.Y
	for id, card in cards do
		local y, height = card.Button.AbsolutePosition.Y, card.Button.AbsoluteSize.Y
		local isNear = card.Button.Visible and height > 0 and y + height > top - height and y < bottom + height
		if isNear ~= card.IsDrawn then
			card.IsDrawn = isNear
			StylePreview.Set(card.Picture, if isNear then id else nil)
		end
	end
end
list:GetPropertyChangedSignal("CanvasPosition"):Connect(drawVisible)
grid:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	task.defer(drawVisible)
end)

-- 마켓의 탭
local pageButtons: { [string]: TextButton } = {}
local function showPage(id: string)
	for name, frame in pages do
		frame.Visible = name == id
		pageButtons[name].BackgroundColor3 = if name == id then BUTTON else DISABLED
	end
	if id == "Bait" then
		PlayerAction:FireServer("BaitShop") -- 확률표와 살 수 있는지는 열 때마다 서버에서 받음
	else
		task.defer(drawVisible)
	end
end
for index, info in { { Id = "Style", Name = "👗 꾸미기" }, { Id = "Bait", Name = "✨ 아이템" } } do
	local button = addButton(UDim2.fromOffset(130 + (index - 1) * 122, 11), UDim2.fromOffset(116, 30), 14, panel)
	button.Name = "Market" .. info.Id
	button.Text = info.Name
	button.ZIndex = 2
	pageButtons[info.Id] = button
	button.Activated:Connect(function()
		showPage(info.Id)
	end)
end

-- 묶음 탭
local groupButtons: { [string]: TextButton } = {}
local tabWidth = (SIZE.X - 28 - 6 * (#StyleCatalog.Groups - 1)) // #StyleCatalog.Groups
for index, info in StyleCatalog.Groups do
	local button = addButton(UDim2.fromOffset(14 + (index - 1) * (tabWidth + 6), 48), UDim2.fromOffset(tabWidth, 28), 13, stylePage)
	button.Text = info.Name
	groupButtons[info.Id] = button
	button.Activated:Connect(function()
		group = info.Id
		list.CanvasPosition = Vector2.zero
		refresh()
		task.defer(drawVisible)
	end)
end

-- 아래: 고른 세트
local detail = Instance.new("Frame")
detail.Position = UDim2.new(0, 14, 1, -DETAIL)
detail.Size = UDim2.new(1, -28, 0, DETAIL - 12)
detail.BackgroundColor3 = Color3.fromRGB(30, 38, 52)
detail.Parent = stylePage
addCorner(detail, 10)
local nameLabel = addText("TextLabel", UDim2.fromOffset(12, 6), UDim2.new(1, -24, 0, 22), 16, "", detail)
nameLabel.TextXAlignment = Enum.TextXAlignment.Left
local textLabel = addText("TextLabel", UDim2.fromOffset(12, 28), UDim2.new(1, -24, 0, 18), 12, "", detail)
textLabel.TextXAlignment = Enum.TextXAlignment.Left
textLabel.TextColor3 = GRAY
-- 세트에 든 옷. 산 세트이면 눌러서 한 가지씩 입고 벗음
local pieces = Instance.new("Frame")
pieces.Position = UDim2.fromOffset(12, 50)
pieces.Size = UDim2.new(1, -24, 0, 60)
pieces.BackgroundTransparency = 1
pieces.Parent = detail
local MAX_PIECES = 9
local pieceWidth = (SIZE.X - 28 - 24 - 5 * (MAX_PIECES - 1)) // MAX_PIECES
type Piece = { Button: TextButton, Picture: ViewportFrame, Border: UIStroke, SlotId: string }
local pieceButtons: { Piece } = {}
local shownPieces = ""
local tryButton = addButton(UDim2.new(0, 12, 1, -44), UDim2.new(0.5, -16, 0, 36), 14, detail)
local mainButton = addButton(UDim2.new(0.5, 4, 1, -44), UDim2.new(0.5, -16, 0, 36), 14, detail)

local function refreshPieces(isOwned: boolean)
	local key = selected .. tostring(StylePreview.IsReady())
	if shownPieces ~= key then
		shownPieces = key
		pieces:ClearAllChildren()
		table.clear(pieceButtons)
		local place = 0
		for _, slot in StyleCatalog.Slots do
			if StyleCatalog.Has(selected, slot.Id) then
				local setId = selected
				local button = addButton(UDim2.fromOffset(place * (pieceWidth + 5), 0), UDim2.fromOffset(pieceWidth, 58), 11, pieces)
				button.BackgroundColor3 = CARD
				local border = Instance.new("UIStroke")
				border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				border.Color = PINK
				border.Thickness = 2
				border.Parent = button
				local picture = Instance.new("ViewportFrame")
				picture.Position = UDim2.fromOffset(2, 1)
				picture.Size = UDim2.new(1, -4, 1, -15)
				picture.BackgroundTransparency = 1
				picture.Parent = button
				StylePreview.Set(picture, setId, slot.Id)
				addText("TextLabel", UDim2.new(0, 0, 1, -15), UDim2.new(1, 0, 0, 14), 11, slot.Name, button)
				button.Activated:Connect(function()
					if StyleCatalog.Owns(player, setId) then
						StylePreview.TryOn(nil)
						local isWorn = player:GetAttribute("Style_" .. slot.Id) == setId
						PlayerAction:FireServer("WearStyle", slot.Id, if isWorn then "" else setId)
					end
				end)
				table.insert(pieceButtons, { Button = button, Picture = picture, Border = border, SlotId = slot.Id })
				place += 1
			end
		end
	end
	for _, piece in pieceButtons do
		piece.Border.Enabled = player:GetAttribute("Style_" .. piece.SlotId) == selected
		piece.Button.AutoButtonColor = isOwned
	end
end

function refresh()
	if not panel.Visible then
		return
	end
	local count = 0
	for _, set in StyleCatalog.Sets do
		local card = cards[set.Id]
		local isOwned = StyleCatalog.Owns(player, set.Id)
		card.Button.Visible = group == "All" or group == set.Group or (group == "Mine" and isOwned)
		count += if card.Button.Visible then 1 else 0
		card.Button.BackgroundColor3 = if set.Id == selected then CARD_ON else CARD
		card.Border.Enabled = set.Id == selected
		card.Price.Text = getPriceText(set.Id)
		card.Price.TextColor3 = if isOwned then Color3.fromRGB(134, 239, 172) elseif card.Price.Text == "준비 중" then GRAY else GOLD
	end
	empty.Visible = count == 0
	empty.Text = "아직 산 옷이 없어요."
	for id, button in groupButtons do
		button.BackgroundColor3 = if id == group then BUTTON else DISABLED
	end
	local set = StyleCatalog.ById[selected]
	local isOwned = StyleCatalog.Owns(player, selected)
	local isTrying = isTryingOn()
	nameLabel.Text = set.Name
	for _, label in waitingLabels do
		label.Visible = not StylePreview.IsReady()
	end
	textLabel.Text = if not StylePreview.IsReady() then (if RunService:IsStudio() then "옷 모델이 없어요. assets/FrostStyle.glb 를 가져오세요." else "옷의 모델을 아직 불러오지 못했어요.") else set.Text
	refreshPieces(isOwned)
	tryButton.Text = if isTrying then "그만 입어보기" else "미리 입어보기"
	tryButton.BackgroundColor3 = if StylePreview.IsReady() then BUTTON else DISABLED
	-- 정말로 입고 있는 세트에는 입어보기 버튼이 필요 없음
	local isWorn = isOwned and isWearingAll(selected)
	tryButton.Visible = not isWorn
	mainButton.Position = if isWorn then UDim2.new(0, 12, 1, -44) else UDim2.new(0.5, 4, 1, -44)
	mainButton.Size = if isWorn then UDim2.new(1, -24, 0, 36) else UDim2.new(0.5, -16, 0, 36)
	local offer = offers[selected]
	if isOwned then
		mainButton.Text = if isWorn then "입고 있어요" elseif set.SlotId then "달기" else "한 벌 입기"
		mainButton.BackgroundColor3 = if isWorn then DISABLED else GREEN
	elseif offer and offer.CanBuy then
		mainButton.Text = if offer.Price == 0 then "무료로 받기" else string.format("R$ %d 구입하기", offer.Price :: number)
		mainButton.BackgroundColor3 = GREEN
	else
		mainButton.Text = "준비 중"
		mainButton.BackgroundColor3 = DISABLED
	end
end

tryButton.Activated:Connect(function()
	if isTryingOn() then
		StylePreview.TryOn(nil)
	else
		tryOn(selected)
	end
end)
mainButton.Activated:Connect(function()
	if StyleCatalog.Owns(player, selected) then
		StylePreview.TryOn(nil)
		PlayerAction:FireServer("WearStyleSet", selected)
	elseif offers[selected] and offers[selected].CanBuy then
		PlayerAction:FireServer("BuyStyle", selected)
	end
end)

player:GetAttributeChangedSignal("OpenWindow"):Connect(function()
	local window = player:GetAttribute("OpenWindow")
	local isOpen = window == "Style"
	if not isOpen and window ~= "Equipment" then -- 장비 창을 닫으면 미리 입어보기도 끝남 (일반 탭을 보는 동안은 그대로 둠)
		StylePreview.TryOn(nil)
	end
	if isOpen == panel.Visible then
		return
	end
	panel.Visible = isOpen
	if isOpen then
		showPage("Style")
		PlayerAction:FireServer("StyleShop") -- 가격은 열 때마다 서버에서 받음
		refresh()
		task.defer(drawVisible)
		task.spawn(function() -- 모델이 늦게 도착하면 그때 그림을 그림
			local wasReady = StylePreview.IsReady()
			while not wasReady and panel.Visible do
				task.wait(1)
				if panel.Visible and StylePreview.IsReady() then
					wasReady = true
					shownPieces = ""
					refresh()
					drawVisible()
				end
			end
		end)
	else
		for _, card in cards do -- 닫아 둔 동안은 그림을 지워 메모리를 아낌
			card.IsDrawn = false
			StylePreview.Set(card.Picture, nil)
		end
	end
end)
player:GetAttributeChangedSignal("TryStyle"):Connect(function()
	local try = player:GetAttribute("TryStyle")
	if try and try ~= selected and StyleCatalog.ById[try] then -- 머리 고르기에서 없는 세트의 헤어를 눌렀을 때: 그 세트를 고른 것으로 보여 줌
		selected = try
		showPage("Style")
	end
	refresh()
end)
player:GetAttributeChangedSignal("StyleOwned"):Connect(function()
	local try = player:GetAttribute("TryStyle")
	if try and StyleCatalog.Owns(player, try) then
		StylePreview.TryOn(nil) -- 샀으면 진짜로 입은 모습으로
	end
	refresh()
end)
player:GetAttributeChangedSignal("StyleOn"):Connect(refresh)
player:GetAttributeChangedSignal("StyleView"):Connect(refresh)
for _, name in { "Gender", "StyleFace", "StyleMouth" } do -- 고른 성별의 체형과 얼굴로 다시 그림
	player:GetAttributeChangedSignal(name):Connect(function()
		shownPieces = ""
		for _, card in cards do
			card.IsDrawn = false
		end
		refresh()
		drawVisible()
	end)
end
for _, slot in StyleCatalog.Slots do
	player:GetAttributeChangedSignal("Style_" .. slot.Id):Connect(refresh)
end
GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType == "StyleShop" then
		offers = payload.Items
		refresh()
	end
end)
