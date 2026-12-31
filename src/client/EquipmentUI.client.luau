-- StarterPlayer -> StarterPlayerScripts -> EquipmentUI (LocalScript)
-- 로컬 파일: src/client/EquipmentUI.client.luau
--
-- 장비 창: C 키 또는 오른쪽 아래 "장비" 버튼으로 열고 닫음 (표시와 요청만. 장착 상태는 서버가 관리)
--   입은 옷을 누르면 벗어서 가방에 넣고, 오른쪽 클릭하면 메뉴(EquipMenu: 해제·수리·바꾸기)가 나옴. 터치는 누르면 메뉴.
--   마우스를 올리면 정보 패널이, 맨 아래에는 능력치 합계가 나옴
--   위의 탭으로 일반 장비와 꾸미기(유료 꾸미기 옷의 전용 칸, StyleTab)를 바꿔 봄. 꾸미기에서는 가방 대신 마켓(MarketUI)이 오른쪽에 나옴
--   미리보기 탭에는 마켓에서 입어 보는 옷이 실제로 입은 꾸미기와 따로 나옴. 캐릭터도 보고 있는 탭의 옷을 입음(속성 StyleView)
--   열면 가방 창(InventoryUI)도 오른쪽에 함께 나옴
--   장비 1·2·3 칸의 것은 숫자 키 1·2·3(권총집은 4)으로 손에 들고 내림. 든 칸은 이름 옆에 ✋
--   꾸미기 탭은 창이 더 높고 캐릭터가 더 크게 나옴. 머리·눈·입을 고르는 동안(속성 StylePick)에는 얼굴을 확대하고, 가리는 모자·안경·마스크를 감춤(ClothingView 의 PICK_HIDES)
--   가운데에 내 캐릭터, 양옆에 장착 칸 (왼쪽 9개, 오른쪽 9개). 권총 홀스터를 차면 캐릭터 아래에 권총집 칸이 나옴

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local EquipMenu = require(script.Parent:WaitForChild("EquipMenu"))
local ButtonLock = require(script.Parent:WaitForChild("ButtonLock"))
local DurabilityBar = require(script.Parent:WaitForChild("DurabilityBar"))
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget"))
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local SlotMark = require(script.Parent:WaitForChild("SlotMark")) -- 칸의 종류 표시와 등급 배경색
local StyleTab = require(script.Parent:WaitForChild("StyleTab")) -- 꾸미기 탭의 칸
local ItemTooltip = require(script.Parent:WaitForChild("ItemTooltip"))
local AuraView = require(script.Parent:WaitForChild("AuraView"))
local StyleCatalog = require(ReplicatedStorage:WaitForChild("StyleCatalog"))
local WindowLayout = require(ReplicatedStorage:WaitForChild("WindowLayout"))
local EquipmentSlots = require(ReplicatedStorage:WaitForChild("EquipmentSlots"))
local MissionReveal = require(script.Parent:WaitForChild("MissionReveal")) -- 임무에서 아직 배우지 않은 것은 감춤

-- 로블록스 기본 도구 칸은 끔 (이 게임은 장비 칸으로 손에 듦)
StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local SLOT_COLOR = Color3.fromRGB(38, 48, 64)
local WORN_COLOR = Color3.fromRGB(62, 92, 136) -- 착용한 칸

local SLOT, GAP, COLUMNS = WindowLayout.Cell, WindowLayout.EquipmentGap, 3 -- 가방의 칸과 같은 크기
local SIDE_WIDTH = COLUMNS * SLOT + (COLUMNS - 1) * GAP -- 3줄의 높이도 같음
local CENTER_WIDTH, CENTER_HEIGHT = WindowLayout.PreviewWidth, WindowLayout.GetLength(4)
local SIDE_TOP = 52 + (CENTER_HEIGHT - SIDE_WIDTH) / 2 -- 양쪽의 3줄은 가운데 캐릭터의 높이 가운데에
local PANEL = WindowLayout.EquipmentSize

local gui = Instance.new("ScreenGui")
gui.Name = "EquipmentUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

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

-- 여는 버튼: 오른쪽 아래의 버튼 묶음에
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local openButton = addText("TextButton", UDim2.new(), UDim2.new(), 12, "", gui)
MenuButtons.Place(openButton, "Equip", "🧥", "장비", "C")
GuideTarget.Set(openButton, "OpenEquip")
ButtonLock.Add(openButton, "OpenEquip")
MissionReveal.Add(openButton, "Equip", "OpenEquip")

-- 창
local panel = Instance.new("Frame")
panel.Size = UDim2.fromOffset(PANEL.X, PANEL.Y)
panel.BackgroundColor3 = BACKGROUND
panel.BackgroundTransparency = 0.1
panel.Active = true -- 창 뒤쪽이 눌리지 않게
panel.Visible = false
panel.Parent = gui
addCorner(panel, 14)
local title = addText("TextLabel", UDim2.fromOffset(18, 8), UDim2.fromOffset(200, 36), 20, "장비", panel)
title.TextXAlignment = Enum.TextXAlignment.Left
local closeButton = addText("TextButton", UDim2.new(1, -46, 0, 8), UDim2.fromOffset(36, 36), 20, "X", panel)
GuideTarget.Set(closeButton, "CloseEquip")

-- 탭: 일반 장비 / 꾸미기 / 미리보기. 어느 쪽인지는 속성 OpenWindow("Equipment" 또는 "Style")로 정해지고, "Style" 가운데 미리보기는 속성 StyleView 가 "Try"
local TAB_ON, TAB_OFF = Color3.fromRGB(62, 92, 136), Color3.fromRGB(38, 48, 64)
local tabs: { [string]: TextButton } = {}
for index, info in { { "Equipment", "일반" }, { "Style", "👗 꾸미기 (V)" }, { "Try", "👀 미리보기" } } do
	local tab = addText("TextButton", UDim2.fromOffset(({ 76, 178, 308 })[index], 10), UDim2.fromOffset(if index == 1 then 96 else 124, 32), 15, info[2], panel) :: TextButton
	tab.Name = info[1]
	tab.BackgroundTransparency = 0
	addCorner(tab, 8)
	tab.Activated:Connect(function()
		player:SetAttribute("StyleView", if info[1] == "Try" then "Try" else "Worn")
		player:SetAttribute("OpenWindow", if info[1] == "Equipment" then "Equipment" else "Style")
	end)
	tab.BackgroundColor3 = if index == 1 then TAB_ON else TAB_OFF
	tabs[info[1]] = tab
end
ButtonLock.Add(tabs.Style, "OpenStyle") -- 임무 중에는 잠금
ButtonLock.Add(tabs.Try, "OpenStyle")
local tryBorder = Instance.new("UIStroke") -- 입어 보는 옷이 있으면 미리보기 탭에 분홍 테두리
tryBorder.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
tryBorder.Color = Color3.fromRGB(244, 163, 196)
tryBorder.Thickness = 2
tryBorder.Enabled = false
tryBorder.Parent = tabs.Try

-- 탭마다의 칸이 놓이는 곳 (모두 창 전체 크기)
local function addArea(name: string): Frame
	local area = Instance.new("Frame")
	area.Name = name
	area.Size = UDim2.fromScale(1, 1)
	area.BackgroundTransparency = 1
	area.Parent = panel
	return area
end
local normalArea, styleArea, tryArea = addArea("Normal"), addArea("Style"), addArea("Try")
styleArea.Visible = false
tryArea.Visible = false

-- 화면 왼쪽에 놓고 (가방 창은 오른쪽), 작은 화면에서는 함께 줄임
local scale = Instance.new("UIScale")
scale.Parent = panel
local function fitScreen()
	scale.Scale = WindowLayout.GetSharedScale(gui.AbsoluteSize)
end
WindowLayout.Dock(panel, true)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()

-- 맨 아래: 입은 옷과 손에 든 장비의 능력치 합계
local totals = addText("TextLabel", UDim2.new(0, 18, 1, -42), UDim2.new(1, -36, 0, 32), 14, "", normalArea)
totals.RichText = true
GuideTarget.Set(totals, "EquipTotals")
local function updateTotals()
	local stats = Inventory.GetStats(player)
	-- 임무에서 방한을 확인하는 동안에는 방한만 노란색으로
	local isChecking = player:GetAttribute("TutorialMission") == 3 and player:GetAttribute("TutorialStep") == 3
	local warmth = if isChecking then '<font color="#FDE047">방한 %d (%d°C까지)</font>' else "방한 %d (%d°C까지)"
	totals.Text = string.format("합계   " .. warmth .. " · 방풍 %d · 방어력 %d%% · 공격력 %d%s",
		math.round(stats.Warmth), math.round(player:GetAttribute("ColdLimit") or 0), math.round(stats.Windproof), math.round(stats.Defense), stats.Attack,
		if isTouch then "" else "    (1·2·3 키: 장비 들기)")
end

player:GetAttributeChangedSignal("ColdLimit"):Connect(updateTotals) -- 버틸 수 있는 온도는 서버가 계산
player:GetAttributeChangedSignal("TutorialMission"):Connect(updateTotals)
player:GetAttributeChangedSignal("TutorialStep"):Connect(updateTotals)

-- 마우스를 올린 칸의 옷 정보 패널
local hoveredSlot: string? = nil
local function updateTooltip()
	if hoveredSlot and panel.Visible and normalArea.Visible and not EquipMenu.IsOpen() then -- 메뉴를 가리지 않게
		ItemTooltip.Show("Equipment", Inventory.GetEquipped(player, hoveredSlot))
	else
		ItemTooltip.Hide("Equipment")
	end
end

-- 장착 칸: 앞의 절반은 왼쪽, 나머지는 오른쪽
local half = 9
local nextPlace = 0 -- 지금 쪽에서 다음 칸이 놓일 자리 (0부터)
for index, info in EquipmentSlots do
	local onRight = index > half
	if index == half + 1 then
		nextPlace = 0 -- 오른쪽은 첫 줄부터 다시
	end
	if info.NewRow then
		nextPlace = math.ceil(nextPlace / COLUMNS) * COLUMNS
	end
	local place = nextPlace
	nextPlace += 1
	local x = 16 + place % COLUMNS * (SLOT + GAP) + (if onRight then SIDE_WIDTH + CENTER_WIDTH + 32 else 0)
	local y = SIDE_TOP + place // COLUMNS * (SLOT + GAP)
	if info.NeedsHolster then -- 권총집: 가운데 캐릭터의 아래
		x, y = SIDE_WIDTH + 32 + (CENTER_WIDTH - SLOT) / 2, 52 + CENTER_HEIGHT - SLOT
	end

	local slot = Instance.new("TextButton")
	slot.Text = ""
	slot.Name = info.Id
	slot.Position = UDim2.fromOffset(x, y)
	slot.Size = UDim2.fromOffset(SLOT, SLOT)
	slot.BackgroundColor3 = SLOT_COLOR
	slot.Parent = normalArea
	addCorner(slot, 8)
	GuideTarget.Set(slot, "EquipSlot:" .. info.Id)
	local border = Instance.new("UIStroke")
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border -- 기본값은 글자의 테두리라서 칸에는 보이지 않음
	border.Parent = slot
	local title = addText("TextLabel", UDim2.fromOffset(0, 2), UDim2.new(1, 0, 0, 13), 11, info.Name, slot)
	local icon = addText("TextLabel", UDim2.fromOffset(0, 10), UDim2.new(1, 0, 0, 48), 34, info.Icon, slot)
	title.ZIndex = 2 -- 큰 그림과 겹치면 글자가 위
	title.TextStrokeTransparency = 0.5
	local setWear = DurabilityBar.Add(slot, 2)

	local lock = ButtonLock.AddCover(slot, 8)
	local attribute = "Equip_" .. info.Id
	local function refresh()
		local id, durability = Inventory.GetEquipped(player, info.Id)
		local item = Inventory.Items[id]
		local isHeld = item ~= nil and player:GetAttribute("HeldSlot") == info.Id
		slot.Visible = Inventory.HasSlot(player, info.Id)
		slot.BackgroundColor3 = if item then SlotMark.GetBackground(item, WORN_COLOR) else Inventory.EmptySlotColor
		slot.BackgroundTransparency = if item then 0 else Inventory.EmptySlotTransparency
		title.Text = if isHeld then info.Name .. " ✋" else info.Name
		setWear(id, durability)
		title.TextColor3 = if item then Color3.new(1, 1, 1) else Color3.fromRGB(165, 168, 174)
		-- 이모지는 글자색과 곱해져서 그려지므로, 검은색이면 색이 모두 빠진 그림자 모양이 됨
		icon.TextColor3 = if item then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
		icon.TextTransparency = if not item then 0.45 elseif durability <= 0 then 0.4 else 0
		ItemIcon.Set(icon, if item then id else info.Id, if item then item.Icon else info.Icon)
		-- 테두리: 다 해진 것은 빨강, 손에 든 것은 노랑, 나머지는 등급 색
		border.Thickness = if item then 2.5 else 1
		if not item then
			border.Color = Color3.fromRGB(70, 73, 78)
		elseif durability <= 0 then
			border.Color = Color3.fromRGB(248, 113, 113)
		else
			border.Color = if isHeld then Color3.fromRGB(253, 224, 71) else Inventory.GetColor(item)
		end
		-- 임무 중에는 입은 것을 벗거나 바꿀 수 없음. 점퍼를 확인하는 단계에서는 점퍼 칸을 어둡게 하지 않음
		local isLocked = ButtonLock.IsLocked("EquipSlot")
		lock.Visible = item ~= nil and isLocked and ButtonLock.IsLocked("EquipSlot:" .. info.Id)
		slot.AutoButtonColor = item ~= nil and not isLocked
		updateTotals()
		updateTooltip()
	end
	local function openMenu()
		if ButtonLock.IsLocked("EquipSlot") then
			return
		end
		EquipMenu.Open(info.Id, slot, panel)
		updateTooltip()
	end
	slot.Activated:Connect(function()
		if isTouch then
			openMenu() -- 터치에는 오른쪽 클릭이 없으므로 누르면 메뉴
		elseif not ButtonLock.IsLocked("EquipSlot") then
			PlayerAction:FireServer("Unequip", info.Id)
		end
	end)
	slot.MouseButton2Click:Connect(openMenu)
	slot.MouseEnter:Connect(function()
		hoveredSlot = info.Id
		updateTooltip()
	end)
	slot.MouseLeave:Connect(function()
		if hoveredSlot == info.Id then
			hoveredSlot = nil
			updateTooltip()
		end
	end)
	player:GetAttributeChangedSignal(attribute):Connect(refresh)
	ButtonLock.OnChange(refresh)
	if info.NeedsHolster then -- 홀스터를 차거나 풀면 나오고 사라짐
		player:GetAttributeChangedSignal("Equip_Waist1"):Connect(refresh)
		player:GetAttributeChangedSignal("Equip_Waist2"):Connect(refresh)
	end
	if string.match(info.Id, "^Gear") then
		player:GetAttributeChangedSignal("HeldSlot"):Connect(refresh)
	end
	refresh()
end

StyleTab.Build(styleArea)
StyleTab.BuildTry(tryArea)

-- 가운데: 내 캐릭터의 지금 모습. 뒤에는 고른 오로라의 빛 (입자는 ViewportFrame 에 나오지 않아서 그림으로)
local backdrop = Instance.new("Frame")
backdrop.BackgroundColor3 = SLOT_COLOR
backdrop.BackgroundTransparency = 0.4
backdrop.ClipsDescendants = true
backdrop.Parent = panel
addCorner(backdrop, 10)
local drawnAura: string? = nil
local function refreshAura()
	local aura = StyleCatalog.GetLook(player).Aura
	if aura ~= drawnAura then
		drawnAura = aura
		for _, child in backdrop:GetChildren() do
			if not child:IsA("UICorner") then
				child:Destroy()
			end
		end
		if aura then
			AuraView.Draw(backdrop, aura)
		end
	end
end
for _, name in { "Style_Aura", "StyleOn", "TryStyle", "TryStyleOff", "StyleView" } do
	player:GetAttributeChangedSignal(name):Connect(refreshAura)
end
refreshAura()
local viewport = Instance.new("ViewportFrame")
local function fitViewport() -- 권총집 칸이 나오면 그만큼 짧아지고, 꾸미기 탭에서는 창이 높아져서 더 크게 나옴
	local size, position = PANEL, Vector2.new(SIDE_WIDTH + 32, 52)
	local shown = Vector2.new(CENTER_WIDTH, if Inventory.HasSlot(player, "Gear4") then CENTER_HEIGHT - SLOT - GAP else CENTER_HEIGHT)
	if not normalArea.Visible then
		size, position, shown = StyleTab.PanelSize, StyleTab.PreviewPosition, StyleTab.PreviewSize
	end
	panel.Size = UDim2.fromOffset(size.X, size.Y)
	viewport.Position = UDim2.fromOffset(position.X, position.Y)
	viewport.Size = UDim2.fromOffset(shown.X, shown.Y)
	backdrop.Position, backdrop.Size = viewport.Position, viewport.Size
	viewport.Visible = not tryArea.Visible or player:GetAttribute("TryStyle") ~= nil -- 입어 보는 옷이 없으면 안내만
	backdrop.Visible = viewport.Visible
end
player:GetAttributeChangedSignal("Equip_Waist1"):Connect(fitViewport)
player:GetAttributeChangedSignal("Equip_Waist2"):Connect(fitViewport)
fitViewport()
viewport.BackgroundTransparency = 1
viewport.Ambient = Color3.fromRGB(170, 180, 195)
viewport.Parent = panel
local camera = Instance.new("Camera")
camera.FieldOfView = 40
camera.Parent = viewport
viewport.CurrentCamera = camera

local preview: Model? = nil
-- 카메라의 자리: 평소에는 온몸이 창에 꽉 차게, 머리·눈·입을 고르는 동안에는 얼굴 앞. 앞(-Z)에서 바라봄
local FACE_DISTANCE = { Hair = 4.6, Eyes = 3.2, Mouth = 3.2 }
local cameraTween: Tween? = nil
local function aimCamera(isSmooth: boolean)
	local spot = CFrame.lookAt(Vector3.new(0, -0.2, -7.6), Vector3.new(0, -0.6, 0))
	local distance = FACE_DISTANCE[player:GetAttribute("StylePick") or ""]
	local head = preview and preview:FindFirstChild("Head")
	if distance and head and head:IsA("BasePart") then
		spot = CFrame.lookAt(head.Position - Vector3.new(0, 0, distance), head.Position)
	end
	if isSmooth then
		local tween = TweenService:Create(camera, TweenInfo.new(0.25), { CFrame = spot })
		cameraTween = tween
		tween:Play()
	elseif not (cameraTween and cameraTween.PlaybackState == Enum.PlaybackState.Playing) then -- 움직이는 도중에 옷이 다시 그려져도 끊기지 않게
		camera.CFrame = spot
	end
end
local function refreshPreview()
	if preview then
		preview:Destroy()
		preview = nil
	end
	local character = player.Character
	if not (character and character:FindFirstChild("HumanoidRootPart")) then
		return
	end
	character.Archivable = true -- 캐릭터는 기본값으로는 복제되지 않음
	local copy = character:Clone()
	if not copy then
		return
	end
	for _, item in copy:GetDescendants() do
		if item:IsA("BaseScript") or (item:IsA("Tool") and player:GetAttribute("StylePick")) then -- 얼굴을 볼 때는 손에 든 것이 가리지 않게
			item:Destroy()
		end
	end
	copy:PivotTo(CFrame.new())
	copy.Parent = viewport
	preview = copy
	aimCamera(false)
end
local pickedPart: string? = nil
player:GetAttributeChangedSignal("StylePick"):Connect(function() -- 고르는 목록을 열고 닫을 때
	local part = player:GetAttribute("StylePick")
	if part ~= pickedPart then
		pickedPart = part
		if panel.Visible then
			local from = camera.CFrame
			refreshPreview()
			camera.CFrame = from
			aimCamera(true)
		end
	end
end)

-- 손에 든 것이나 입은 옷(ClothingView 가 붙이는 "Clothes")이 바뀌면 가운데 모습도 다시 그림
local function watchCharacter(character: Model)
	local function onChange(child: Instance)
		if not panel.Visible then
			return
		elseif child:IsA("Tool") then
			task.delay(0.2, refreshPreview) -- 손에 붙을 때까지 잠깐 기다림
		elseif child.Name == "Clothes" and child.Parent then -- 옷은 새로 그리자마자
			task.defer(refreshPreview)
		end
	end
	character.ChildAdded:Connect(onChange)
	character.ChildRemoved:Connect(onChange)
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	watchCharacter(player.Character)
end

-- 열고 닫기: OpenWindow 속성만 바꾸면 이 창과 가방 창(InventoryUI)이 함께 맞춰짐
local function toggle()
	player:SetAttribute("OpenWindow", if panel.Visible then "" else "Equipment")
end
local function refreshWindow()
	local window = player:GetAttribute("OpenWindow")
	local isTry = window == "Style" and player:GetAttribute("StyleView") == "Try"
	panel.Visible = window == "Equipment" or window == "Style"
	normalArea.Visible = window ~= "Style"
	styleArea.Visible = window == "Style" and not isTry
	tryArea.Visible = isTry
	local shown = if isTry then "Try" elseif window == "Style" then "Style" else "Equipment"
	for name, tab in tabs do
		tab.BackgroundColor3 = if name == shown then TAB_ON else TAB_OFF
	end
	fitViewport()
	EquipMenu.Close() -- 탭을 바꾸면 열어 둔 메뉴를 닫음
	if panel.Visible then
		refreshPreview()
	else
		hoveredSlot = nil
	end
	updateTooltip()
end
player:GetAttributeChangedSignal("OpenWindow"):Connect(refreshWindow)
player:GetAttributeChangedSignal("StyleView"):Connect(refreshWindow)
player:GetAttributeChangedSignal("TryStyle"):Connect(function()
	tryBorder.Enabled = player:GetAttribute("TryStyle") ~= nil
	fitViewport()
end)
openButton.Activated:Connect(toggle)
closeButton.Activated:Connect(toggle)

-- V: 꾸미기 창을 바로 열고 닫음. 썰매의 "열기"도 V 라서, 그 안내가 떠 있는 동안은 썰매가 먼저
local sledPrompts: { [ProximityPrompt]: boolean } = {}
ProximityPromptService.PromptShown:Connect(function(prompt)
	if prompt.KeyboardKeyCode == Enum.KeyCode.V then
		sledPrompts[prompt] = true
	end
end)
ProximityPromptService.PromptHidden:Connect(function(prompt)
	sledPrompts[prompt] = nil
end)
local function toggleStyle()
	if player:GetAttribute("OpenWindow") == "Style" then
		player:SetAttribute("OpenWindow", "")
	elseif not next(sledPrompts) and not ButtonLock.IsLocked("OpenStyle") then
		player:SetAttribute("OpenWindow", "Style")
	end
end

UserInputService.InputBegan:Connect(function(input, typing)
	if typing then
		return
	end
	if input.KeyCode == Enum.KeyCode.C then
		if panel.Visible or not ButtonLock.IsLocked("OpenEquip") then -- 닫는 것은 항상 됨
			toggle()
		end
	elseif input.KeyCode == Enum.KeyCode.V then
		toggleStyle()
	elseif input.KeyCode == Enum.KeyCode.One then
		PlayerAction:FireServer("Hold", "Gear1")
	elseif input.KeyCode == Enum.KeyCode.Two then
		PlayerAction:FireServer("Hold", "Gear2")
	elseif input.KeyCode == Enum.KeyCode.Three then
		PlayerAction:FireServer("Hold", "Gear3")
	elseif input.KeyCode == Enum.KeyCode.Four then
		PlayerAction:FireServer("Hold", "Gear4") -- 홀스터가 없으면 서버가 무시함
	end
end)
