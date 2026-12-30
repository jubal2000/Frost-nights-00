-- StarterPlayer -> StarterPlayerScripts -> BaitShop (LocalScript)
-- 로컬 파일: src/client/BaitShop.client.luau
--
-- 화려한 미끼 (표시와 요청만. 개수와 구입은 서버의 BaitService)
--   화면 오른쪽에 버튼이 항상 나오고(가방 창이 그 자리를 덮는 동안만 숨김), 누르면 구입 창이 열림. 개수와 구입만 맡고, 쓸 미끼는 BaitPicker 나 가방에서 고름
--   유료 무작위 아이템이라서 구입 버튼과 함께 나올 수 있는 물건과 확률을 모두 보여 줌

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리
local ButtonLock = require(script.Parent:WaitForChild("ButtonLock"))
local MissionReveal = require(script.Parent:WaitForChild("MissionReveal")) -- 임무에서 아직 배우지 않은 것은 감춤

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local ROW_COLOR = Color3.fromRGB(38, 48, 64)
local GOLD = Color3.fromRGB(253, 224, 71)
local GRAY = Color3.fromRGB(165, 180, 200)
local WHITE = Color3.new(1, 1, 1)
local GREEN = Color3.fromRGB(46, 125, 80)
local DISABLED = Color3.fromRGB(54, 62, 76)
local PANEL = Vector2.new(480, 532)
local ROW = 24
local BAIT = Inventory.Items.FancyBait

local gui = Instance.new("ScreenGui")
gui.Name = "BaitShop"
gui.ResetOnSpawn = false
gui.DisplayOrder = 7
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

local openButton = addText("TextButton", UDim2.new(1, -16, 0.5, 0), UDim2.fromOffset(100, 52), 12, "", gui)
openButton.AnchorPoint = Vector2.new(1, 0.5)
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
if isTouch then -- 휴대폰은 화면이 낮아서 가운데에 두면 오른쪽 아래 버튼 묶음과 겹침. 그 바로 위에 한 줄로
	openButton.AnchorPoint = Vector2.new(1, 1)
	openButton.Position = UDim2.new(1, -160, 1, MenuButtons.Top - 10)
	openButton.Size = UDim2.fromOffset(150, 28)
end
openButton.BackgroundColor3 = BACKGROUND
openButton.BackgroundTransparency = 0.3
addCorner(openButton, 10)
ButtonLock.Add(openButton, "OpenBaitShop") -- 임무 중에는 누를 수 없음
local border = Instance.new("UIStroke")
border.Color = GOLD
border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
border.Parent = openButton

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

local title = addText("TextLabel", UDim2.fromOffset(18, 12), UDim2.new(1, -80, 0, 28), 20, BAIT.Icon .. " " .. BAIT.Name, panel)
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = GOLD
local closeButton = addText("TextButton", UDim2.new(1, -46, 0, 8), UDim2.fromOffset(36, 36), 20, "X", panel)
local info = addText("TextLabel", UDim2.fromOffset(18, 44), UDim2.new(1, -36, 0, 166), 13, "", panel)
info.TextXAlignment = Enum.TextXAlignment.Left
info.TextYAlignment = Enum.TextYAlignment.Top
info.TextWrapped = true
info.TextColor3 = GRAY

-- 확률을 글자로. Roblox 의 유료 무작위 아이템 규정: 반올림하면 0 이 아닌 첫 자리보다 네 자리 이상 더 보여 줘야 함 (예: 0.12345%)
local function formatChance(chance: number): string
	local percent = chance * 100
	local digits = if percent > 0 then math.max(4, 4 - math.floor(math.log10(percent))) else 4
	return string.format("%." .. digits .. "f%%", percent)
end

-- 확률표의 한 줄: 이름, 종류(옷, 도구, 음식, 조리법), 확률
local function addOddsRow(parent: Instance, position: UDim2, name: string, kind: string, chance: string, color: Color3): Frame
	local row = Instance.new("Frame")
	row.Position = position
	row.Size = UDim2.new(1, -10, 0, ROW - 2)
	row.BackgroundColor3 = ROW_COLOR
	row.BackgroundTransparency = 0.3
	row.BorderSizePixel = 0
	row.Parent = parent
	local label = addText("TextLabel", UDim2.fromOffset(8, 0), UDim2.new(1, -200, 1, 0), 13, name, row)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.TextColor3 = color
	addText("TextLabel", UDim2.new(1, -190, 0, 0), UDim2.new(0, 95, 1, 0), 13, kind, row).TextColor3 = color
	addText("TextLabel", UDim2.new(1, -95, 0, 0), UDim2.new(0, 95, 1, 0), 13, chance, row).TextColor3 = color
	return row
end
addOddsRow(panel, UDim2.fromOffset(18, 214), "나올 수 있는 물건", "종류", "확률", GOLD).Size = UDim2.new(1, -46, 0, ROW)

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.fromOffset(18, 242)
list.Size = UDim2.new(1, -36, 1, -314)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.Parent = panel

local buyButton = addText("TextButton", UDim2.new(0.5, -130, 1, -60), UDim2.fromOffset(260, 44), 15, "", panel)
buyButton.BackgroundTransparency = 0
addCorner(buyButton, 10)

local canBuy = false
local amount = 0

local function refresh()
	local count = player:GetAttribute("FancyBait") or 0
	local window = player:GetAttribute("OpenWindow")
	local isCovered = window == "Inventory" or window == "Equipment" or window == "Style" -- 가방 창이 오른쪽에 나오는 동안은 겹치지 않게 숨김
	openButton.Visible = not isCovered and MissionReveal.IsShown("BaitShop", "OpenBaitShop")
	openButton.Text = string.format("%s %s%s%d개", BAIT.Icon, BAIT.Name, if isTouch then " " else "\n", count)
	buyButton.Text = if canBuy then string.format("%d개 구입하기", amount) else "구입할 수 없는 계정"
	buyButton.BackgroundColor3 = if canBuy then GREEN else DISABLED
	buyButton.AutoButtonColor = canBuy
end
player.AttributeChanged:Connect(refresh)

openButton.Activated:Connect(function()
	if panel.Visible then
		panel.Visible = false
	else
		PlayerAction:FireServer("BaitShop") -- 확률표를 받으면 창이 열림
	end
end)
closeButton.Activated:Connect(function()
	panel.Visible = false
end)
buyButton.Activated:Connect(function()
	if canBuy then
		PlayerAction:FireServer("BuyBait")
	end
end)

local hasList = false
GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType ~= "BaitShop" then
		return
	end
	canBuy, amount = payload.CanBuy, payload.Amount
	info.Text = string.format(
		"입질이 왔을 때 제때 당기면 반드시 화려한 상자가 나와요. 입질을 놓치면 미끼는 줄지 않아요.\n쓰는 동안 낚시기술이 %d레벨 높게 적용돼서 입질이 더 빨리 와요.\n상자 하나에 2등급 이상의 옷이나 도구 1개와 음식(요리 포함) 1개가 나와요. 이와 별도로 %g%% 확률로 고급요리 조리법이 1개 더 나와요. 건진 상자는 %d초 뒤에 사라져요.\n아래는 옷·도구끼리, 음식끼리, 조리법끼리 각각의 확률이에요. 확률을 반올림해서 보여 주므로, 더한 값이 정확히 100%%가 아닐 수 있어요.",
		BAIT.FishingBonus, payload.RecipeChance * 100, payload.VanishSeconds
	)
	if not hasList then
		hasList = true
		for index, entry in payload.Odds do
			local item = Inventory.Items[entry.Id]
			local name = item.Icon .. " " .. item.Name .. (if item.Tier then string.format(" (%d등급)", item.Tier) else "")
			addOddsRow(list, UDim2.fromOffset(0, (index - 1) * ROW), name, if entry.IsFood then "음식" elseif item.Teaches then "조리법" elseif item.IsGear then "도구" else "옷", formatChance(entry.Chance), WHITE)
		end
		list.CanvasSize = UDim2.fromOffset(0, #payload.Odds * ROW)
	end
	refresh()
	panel.Visible = true
end)
refresh()
