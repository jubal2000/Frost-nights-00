-- StarterPlayer -> StarterPlayerScripts -> GearBar (LocalScript)
-- 로컬 파일: src/client/GearBar.client.luau
--
-- 화면 중앙 아래의 장비 1·2·3 칸 (표시와 요청만). 권총 홀스터를 차면 권총만 넣는 4번 칸이 더 생김
--   낚싯대는 고른 미끼(속성 BaitChoice)의 그림과 남은 개수를 보여 줌
--   총과 활은 오른쪽 아래에 남은 탄약·화살 수, 맨 아래에 내구도 막대. 손에 든 칸은 노란 테두리
--   창문이나 가구를 두 손으로 들고 있으면 위에 안내가 나오고, G 를 다시 누르거나 칸을 누르면 바닥에 내려놓음
--   건축하는 동안(속성 BuildMode)에는 감추고, 그 자리에 건축 창(BuildUI)이 나옴
--   칸을 누르면 그 장비를 들거나 내림 (숫자 키 1~4 는 EquipmentUI 가 처리)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local ButtonLock = require(script.Parent:WaitForChild("ButtonLock")) -- 임무 중에는 필요한 장비만 누를 수 있음
local DurabilityBar = require(script.Parent:WaitForChild("DurabilityBar"))
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget")) -- 임무의 버튼 안내가 가리킬 이름표
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local SlotMark = require(script.Parent:WaitForChild("SlotMark")) -- 칸의 종류 표시와 등급 배경색
local EquipmentSlots = require(ReplicatedStorage:WaitForChild("EquipmentSlots"))
local MissionReveal = require(script.Parent:WaitForChild("MissionReveal")) -- 임무에서 아직 배우지 않은 것은 감춤

local SLOT, GAP = 84, 8
local barWidth = SLOT * 3 + GAP * 2 -- 홀스터를 차면 한 칸 넓어짐
local SIDE_SPACE = math.max(MenuButtons.Width, MenuButtons.GaugeWidth + 66) -- 양옆에 비워 둘 너비: 오른쪽 아래 버튼들, 왼쪽 아래 게이지와 단축 버튼 한 줄(SkillShortcuts)
local WHITE = Color3.new(1, 1, 1)
local RED = Color3.fromRGB(248, 113, 113)
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local gui = Instance.new("ScreenGui")
gui.Name = "GearBar"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local bar = Instance.new("Frame")
bar.Name = "Bar" -- PromptBar 가 이 위에 안내를 놓음
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Size = UDim2.fromOffset(barWidth, SLOT)
bar.BackgroundTransparency = 1
bar.Parent = gui
MissionReveal.Add(bar, "GearBar")
local function fitScreen()
	-- 화면이 좁으면 양옆 표시와 겹치지 않게 그 위로 올림 (터치 기기는 양옆 표시가 이미 위에 있음)
	local held = Inventory.Items[(Inventory.GetEquipped(player, player:GetAttribute("HeldSlot") or ""))]
	local baitSpace = if held and held.IsRod then GAP + SLOT else 0 -- 낚싯대를 들면 오른쪽에 미끼 버튼(BaitPicker)이 붙음
	local isNarrow = gui.AbsoluteSize.X / 2 - barWidth / 2 - baitSpace < SIDE_SPACE + 8
	bar.Position = UDim2.new(0.5, 0, 1, if isNarrow and not isTouch then -200 else -16)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

-- 건축하는 동안에는 이 자리에 건축 창이 나오므로 감춤. 끝내면 다시 나옴
player:GetAttributeChangedSignal("BuildMode"):Connect(function()
	gui.Enabled = player:GetAttribute("BuildMode") ~= true
end)

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function addText(position: UDim2, size: UDim2, textSize: number, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = WHITE
	label.Text = ""
	label.Parent = parent
	return label
end

-- 창문이나 가구를 들고 있을 때의 안내
local carryLabel = addText(UDim2.new(0.5, -210, 0, -38), UDim2.fromOffset(420, 30), 14, bar)
carryLabel.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
carryLabel.BackgroundTransparency = 0.3
addCorner(carryLabel, 8)
local function refreshCarry()
	local item = Inventory.Items[player:GetAttribute("Carrying") or ""]
	carryLabel.Visible = item ~= nil
	if item then
		carryLabel.Text = string.format("%s %s 드는 중 · %s 내려놓기 · 공용상자나 썰매를 열면 넣기", item.Icon, item.Name, if isTouch then "장비 칸을 누르면" else "G 키로")
	end
end
player:GetAttributeChangedSignal("Carrying"):Connect(refreshCarry)
refreshCarry()
-- G 를 다시 누르면 내려놓음. 가까운 물건의 "들기" 안내가 같은 키를 쓰므로, 이미 처리된 입력인지 대신 채팅 입력 중인지만 확인
UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.G and (player:GetAttribute("Carrying") or "") ~= "" and not player:GetAttribute("ModalOpen") and not UserInputService:GetFocusedTextBox() then
		PlayerAction:FireServer("PutDown")
	end
end)

local function addSlot(index: number, info: any): () -> ()
	local slot = Instance.new("TextButton")
	slot.Name = info.Id
	slot.Text = ""
	slot.Position = UDim2.fromOffset((index - 1) * (SLOT + GAP), 0)
	slot.Size = UDim2.fromOffset(SLOT, SLOT)
	slot.Parent = bar
	addCorner(slot, 10)
	local border = Instance.new("UIStroke")
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Parent = slot

	local number = addText(UDim2.fromOffset(7, 4), UDim2.fromOffset(20, 16), 14, slot)
	number.Text = tostring(index)
	number.TextXAlignment = Enum.TextXAlignment.Left
	number.ZIndex = 2 -- 큰 그림과 겹치면 글자가 위
	local icon = addText(UDim2.fromOffset(0, 3), UDim2.new(1, 0, 0, 56), 36, slot)
	local name = addText(UDim2.fromOffset(4, 58), UDim2.new(1, -8, 0, 14), 11, slot)
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.ZIndex = 2
	local ammo = addText(UDim2.fromOffset(0, 40), UDim2.new(1, -6, 0, 18), 15, slot)
	ammo.TextXAlignment = Enum.TextXAlignment.Right
	ammo.TextStrokeTransparency = 0.3
	ammo.ZIndex = 2
	local setWear = DurabilityBar.Add(slot, 5)

	local lock = ButtonLock.AddCover(slot, 10)
	slot.Activated:Connect(function()
		if ButtonLock.IsGearLocked((Inventory.GetEquipped(player, info.Id))) then
			return
		end
		PlayerAction:FireServer("Hold", info.Id)
	end)

	return function()
		slot.Visible = Inventory.HasSlot(player, info.Id)
		local id, durability = Inventory.GetEquipped(player, info.Id)
		local item = Inventory.Items[id]
		local isHeld = item ~= nil and player:GetAttribute("HeldSlot") == info.Id
		slot.BackgroundColor3 = if item then SlotMark.GetBackground(item, if isHeld then Color3.fromRGB(58, 74, 98) else Color3.fromRGB(40, 56, 84)) else Inventory.EmptySlotColor
		slot.BackgroundTransparency = if isHeld then 0.1 elseif item then 0.15 else Inventory.EmptySlotTransparency
		lock.Visible = ButtonLock.IsGearLocked(id)
		slot.AutoButtonColor = item ~= nil and not lock.Visible
		GuideTarget.Set(slot, if item and not isHeld then "Gear:" .. Inventory.GetKind(id) else nil)
		border.Color = if isHeld then Color3.fromRGB(253, 224, 71) else Color3.fromRGB(96, 104, 116)
		border.Thickness = if isHeld then 3 else 1.5
		-- 빈 칸은 색을 뺀 그림자 모양으로 (이모지에 검은색을 곱함)
		icon.TextTransparency = if item then 0 else 0.55
		icon.TextColor3 = if item then WHITE else Color3.new(0, 0, 0)
		ItemIcon.Set(icon, if item then id else info.Id, if item then item.Icon else info.Icon)
		number.TextTransparency = if item then 0 else 0.5
		name.Text = if item then item.Name else "비어 있음"
		name.TextTransparency = if item then 0 else 0.5
		name.TextColor3 = if item then Inventory.GetColor(item) else WHITE -- 등급 색

		local ammoId = if item and item.IsRod then player:GetAttribute("BaitChoice") or "" else item and item.Ammo -- 낚싯대는 고른 미끼
		local hasAmmo = Inventory.Items[ammoId or ""] ~= nil
		ammo.Visible = hasAmmo
		if hasAmmo then
			local count = if ammoId == "FancyBait" then player:GetAttribute("FancyBait") or 0 else Inventory.Count(player, ammoId) -- 화려한 미끼는 따로 셈
			ammo.Text = Inventory.Items[ammoId].Icon .. count
			ammo.TextColor3 = if count > 0 then WHITE else RED
		end

		setWear(id, durability)
	end
end

local updates: { () -> () } = {}
for _, info in EquipmentSlots do
	if string.match(info.Id, "^Gear") then
		table.insert(updates, addSlot(#updates + 1, info))
	end
end

local function refresh()
	for _, update in updates do
		update()
	end
	barWidth = if Inventory.HasSlot(player, "Gear4") then SLOT * 4 + GAP * 3 else SLOT * 3 + GAP * 2
	bar.Size = UDim2.fromOffset(barWidth, SLOT)
	fitScreen()
end
-- 장비, 든 칸, 가방(탄약·화살)이 바뀌면 다시 그림. 한꺼번에 여러 개 바뀌어도 한 번만
local refreshQueued = false
ButtonLock.OnChange(refresh)
player.AttributeChanged:Connect(function(attribute)
	local isRelated = attribute == "HeldSlot" or attribute == "BaitChoice" or attribute == "FancyBait" or string.match(attribute, "^Equip_Gear") or string.match(attribute, "^Equip_Waist") or string.match(attribute, "^Slot%d")
	if refreshQueued or not isRelated then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		refresh()
	end)
end)
refresh()
