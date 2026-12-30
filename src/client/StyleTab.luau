-- StarterPlayer -> StarterPlayerScripts -> StyleTab (ModuleScript)
-- 로컬 파일: src/client/StyleTab.luau
--
-- 장비 창(EquipmentUI)의 꾸미기 탭: 유료 꾸미기 옷의 전용 칸 9개와 켜고 끄는 버튼 (표시와 요청만. 판단은 서버의 StyleService)
--   입은 칸을 누르면 벗고, 빈칸을 누르면 그 자리의 일반 장비를 감추거나 다시 보임. 고르고 사는 것은 오른쪽의 StyleShop

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local StyleCatalog = require(ReplicatedStorage:WaitForChild("StyleCatalog"))
local WindowLayout = require(ReplicatedStorage:WaitForChild("WindowLayout"))
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local StylePreview = require(script.Parent:WaitForChild("StylePreview"))

local StyleTab = {}

local SLOT, GAP, COLUMNS = WindowLayout.Cell, WindowLayout.EquipmentGap, 3
local PINK, GRAY = Color3.fromRGB(244, 163, 196), Color3.fromRGB(70, 73, 78)
local WORN_COLOR, BUTTON_COLOR, ON_COLOR = Color3.fromRGB(92, 62, 84), Color3.fromRGB(54, 62, 76), Color3.fromRGB(46, 125, 80)
-- 칸의 자리: 왼쪽 두 줄, 오른쪽 한 줄 (StyleCatalog.Slots 의 순서)
local LEFT_COUNT = 6
-- 빈칸에 검은 그림자로 보여 줄 일반 장비의 칸
local EMPTY_ICONS = { Hat = "Hat", Face = "Face", Neck = "Neck", Top = "Shirt", Arms = "Gloves", Bag = "Back", Bottom = "Pants", Legs = "Socks1", Shoes = "Shoes" }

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
local function addCorner(instance: Instance)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = instance
end

-- area: 칸을 놓을 곳, top: 첫 줄의 높이, right: 오른쪽 칸들이 시작되는 곳(왼쪽 여백을 뺀 거리)
function StyleTab.Build(area: Frame, top: number, right: number)
	local refreshes: { () -> () } = {}
	local wasReady = StylePreview.IsReady()
	for index, info in StyleCatalog.Slots do
		local onRight = index > LEFT_COUNT
		local place = if onRight then index - LEFT_COUNT - 1 else index - 1
		local slot = addText("TextButton", UDim2.fromOffset(16 + place % COLUMNS * (SLOT + GAP) + (if onRight then right else 0), top + place // COLUMNS * (SLOT + GAP)), UDim2.fromOffset(SLOT, SLOT), 12, "", area)
		slot.Name = info.Id
		addCorner(slot)
		local border = Instance.new("UIStroke")
		border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		border.Parent = slot
		local icon = addText("TextLabel", UDim2.fromOffset(0, 12), UDim2.new(1, 0, 0, 44), 28, info.Icon, slot)
		local picture = Instance.new("ViewportFrame")
		picture.Position = UDim2.fromOffset(2, 12)
		picture.Size = UDim2.new(1, -4, 1, -14)
		picture.BackgroundTransparency = 1
		picture.Parent = slot
		local title = addText("TextLabel", UDim2.fromOffset(0, 2), UDim2.new(1, 0, 0, 13), 11, info.Name, slot)
		title.ZIndex = 2
		title.TextStrokeTransparency = 0.5
		local shown: string? = nil
		local function refresh()
			local id = player:GetAttribute("Style_" .. info.Id) or ""
			local isWorn = id ~= "" and id ~= "Hide"
			if shown ~= id then
				shown = id
				StylePreview.Set(picture, if isWorn then id else nil, info.Id)
			end
			local isHidden = id == "Hide" and #info.Replaces > 0
			icon.Visible = not isWorn
			icon.TextColor3 = if isHidden then Color3.new(1, 1, 1) else Color3.new(0, 0, 0) -- 검은색이면 그림자 모양
			icon.TextTransparency = if isHidden then 0.3 else 0.45
			ItemIcon.Set(icon, if isHidden then "" else EMPTY_ICONS[info.Id], if isHidden then "🚫" else info.Icon) -- 빈칸은 일반 탭과 같은 검은 그림자
			slot.BackgroundColor3 = if isWorn then WORN_COLOR else Inventory.EmptySlotColor
			slot.BackgroundTransparency = if isWorn then 0 else Inventory.EmptySlotTransparency
			border.Color = if isWorn then PINK else GRAY
			border.Thickness = if isWorn then 2.5 else 1
		end
		slot.Activated:Connect(function()
			local id = player:GetAttribute("Style_" .. info.Id) or ""
			if #info.Replaces > 0 or (id ~= "" and id ~= "Hide") then
				PlayerAction:FireServer("WearStyle", info.Id, if id == "" then "Hide" else "")
			end -- 가방과 다리는 감출 일반 장비가 없음
		end)
		player:GetAttributeChangedSignal("Style_" .. info.Id):Connect(refresh)
		table.insert(refreshes, function()
			shown = nil
			refresh()
		end)
		refresh()
	end

	local width = COLUMNS * SLOT + (COLUMNS - 1) * GAP
	local hint = addText("TextLabel", UDim2.fromOffset(16 + right, top + SLOT + GAP), UDim2.fromOffset(width, 128), 12, "겉모습만 바뀌고\n방한과 방어력은 일반 장비 그대로예요.\n\n입은 칸을 누르면 벗어요.\n빈칸을 누르면 그 자리의\n일반 장비를 감춰요. (🚫)", area)
	hint.TextColor3 = Color3.fromRGB(165, 180, 200)
	hint.TextWrapped = true
	hint.TextYAlignment = Enum.TextYAlignment.Top

	local onButton = addText("TextButton", UDim2.new(0, 16, 1, -44), UDim2.fromOffset(180, 34), 14, "", area)
	onButton.BackgroundTransparency = 0
	addCorner(onButton)
	local function refreshOn()
		local isOn = player:GetAttribute("StyleOn") == true
		onButton.Text = if isOn then "꾸미기 보이기: 켜짐" else "꾸미기 보이기: 꺼짐"
		onButton.BackgroundColor3 = if isOn then ON_COLOR else BUTTON_COLOR
	end
	onButton.Activated:Connect(function()
		PlayerAction:FireServer("StyleOn", player:GetAttribute("StyleOn") ~= true)
	end)
	player:GetAttributeChangedSignal("StyleOn"):Connect(refreshOn)
	refreshOn()
	local clearButton = addText("TextButton", UDim2.new(0, 206, 1, -44), UDim2.fromOffset(110, 34), 14, "모두 벗기", area)
	clearButton.BackgroundTransparency = 0
	clearButton.BackgroundColor3 = BUTTON_COLOR
	addCorner(clearButton)
	clearButton.Activated:Connect(function()
		PlayerAction:FireServer("ClearStyle")
	end)

	-- 모델이 늦게 도착하면 그때 그림을 다시 그림
	area:GetPropertyChangedSignal("Visible"):Connect(function()
		if area.Visible and not wasReady and StylePreview.IsReady() then
			wasReady = true
			for _, refresh in refreshes do
				refresh()
			end
		end
	end)
end

return StyleTab
