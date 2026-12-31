-- StarterPlayer -> StarterPlayerScripts -> BaitPage (ModuleScript)
-- 로컬 파일: src/client/BaitPage.luau
--
-- 마켓(MarketUI)의 아이템 탭: 화려한 미끼의 개수와 구입 (표시와 요청만. 개수와 구입은 서버의 BaitService). 쓸 미끼는 BaitPicker 나 가방에서 고름
--   유료 무작위 아이템이라서 구입 버튼과 함께 나올 수 있는 물건과 확률을 모두 보여 줌

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))

local ROW_COLOR = Color3.fromRGB(38, 48, 64)
local GOLD = Color3.fromRGB(253, 224, 71)
local GRAY = Color3.fromRGB(165, 180, 200)
local WHITE = Color3.new(1, 1, 1)
local GREEN = Color3.fromRGB(46, 125, 80)
local DISABLED = Color3.fromRGB(54, 62, 76)
local ROW = 24
local BAIT = Inventory.Items.FancyBait

local BaitPage = {}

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

-- 마켓의 아이템 탭(parent)에 내용을 만듦. 확률표는 서버에 "BaitShop" 을 요청하면 채워짐
function BaitPage.Build(parent: Instance)
	local title = addText("TextLabel", UDim2.fromOffset(18, 48), UDim2.new(1, -36, 0, 24), 16, "", parent)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = GOLD
	local info = addText("TextLabel", UDim2.fromOffset(18, 74), UDim2.new(1, -36, 0, 118), 12, "", parent)
	info.TextXAlignment = Enum.TextXAlignment.Left
	info.TextYAlignment = Enum.TextYAlignment.Top
	info.TextWrapped = true
	info.TextColor3 = GRAY
	addOddsRow(parent, UDim2.fromOffset(18, 196), "나올 수 있는 물건", "종류", "확률", GOLD).Size = UDim2.new(1, -46, 0, ROW)

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(18, 224)
	list.Size = UDim2.new(1, -36, 1, -224 - 66)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.Parent = parent

	local buyButton = addText("TextButton", UDim2.new(0.5, -130, 1, -56), UDim2.fromOffset(260, 44), 15, "", parent)
	buyButton.Name = "BuyBait"
	buyButton.BackgroundTransparency = 0
	addCorner(buyButton, 10)

	local canBuy: boolean? = nil -- 서버가 알려 주기 전에는 nil
	local amount = 0
	local function refresh()
		title.Text = string.format("%s %s · %d개 있음", BAIT.Icon, BAIT.Name, player:GetAttribute("FancyBait") or 0)
		buyButton.Text = if canBuy then string.format("%d개 구입하기", amount) elseif canBuy == nil then "" else "구입할 수 없는 계정"
		buyButton.BackgroundColor3 = if canBuy then GREEN else DISABLED
		buyButton.AutoButtonColor = canBuy == true
	end
	player:GetAttributeChangedSignal("FancyBait"):Connect(refresh)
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
	end)
	refresh()
end

return BaitPage
