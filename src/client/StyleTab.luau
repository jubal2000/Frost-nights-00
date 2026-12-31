-- StarterPlayer -> StarterPlayerScripts -> StyleTab (ModuleScript)
-- 로컬 파일: src/client/StyleTab.luau
--
-- 장비 창(EquipmentUI)의 꾸미기 탭: 꾸미기 전용 칸 11개와 켜고 끄는 버튼, 남녀 선택, 캐릭터 위쪽의 머리·눈·입 칸 (표시와 요청만. 판단은 서버의 StyleService)
--   입은 칸을 누르면 벗고, 빈칸을 누르면 그 자리의 일반 장비를 감추거나 다시 보임. 사는 것은 오른쪽의 마켓(MarketUI)
--   오른쪽 클릭하면 산 옷 가운데 그 칸에 입을 것을 고르는 목록(EquipMenu.OpenStyle)이 나옴. 터치는 누르면 목록
--   미리보기 탭(BuildTry): 마켓에서 입어 보는 옷을 같은 모양의 칸으로 따로 보여 줌
--   머리·눈·입 칸은 누르면 고르는 목록이 나옴 (EquipMenu 의 OpenHair·OpenFace·OpenMouth)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local StyleCatalog = require(ReplicatedStorage:WaitForChild("StyleCatalog"))
local WindowLayout = require(ReplicatedStorage:WaitForChild("WindowLayout"))
local AuraView = require(script.Parent:WaitForChild("AuraView"))
local EquipMenu = require(script.Parent:WaitForChild("EquipMenu"))
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local StylePreview = require(script.Parent:WaitForChild("StylePreview"))

local StyleTab = {}

local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local SLOT, GAP, COLUMNS = WindowLayout.Cell, WindowLayout.EquipmentGap, 2 -- 가운데 캐릭터를 크게 보여 주려고 양쪽에 두 칸씩만
local PINK, GRAY = Color3.fromRGB(244, 163, 196), Color3.fromRGB(70, 73, 78)
local WORN_COLOR, BUTTON_COLOR, ON_COLOR = Color3.fromRGB(92, 62, 84), Color3.fromRGB(54, 62, 76), Color3.fromRGB(46, 125, 80)
-- 칸의 자리: 앞의 6칸은 왼쪽, 나머지는 오른쪽 (StyleCatalog.Slots 의 순서)
local LEFT_COUNT = 6
-- 캐릭터 위쪽의 머리·눈·입 칸. 장비 창이 그만큼 캐릭터를 내려서 그림
local HEAD_TOP, HEAD_SIZE, HEAD_GAP = 52, Vector2.new(54, 60), 7
-- 꾸미기 탭일 때의 창 크기: 일반 탭보다 높게. 창 바로 아래에 "미리보기 중" 알림이 들어갈 자리는 남김
StyleTab.PanelSize = Vector2.new(WindowLayout.EquipmentSize.X, math.max(WindowLayout.EquipmentSize.Y, WindowLayout.BagSize.Y - 72))
-- 캐릭터를 그릴 자리: 양쪽 칸의 사이, 머리·눈·입 칸의 아래, 맨 아래 버튼의 위
local SIDE = COLUMNS * SLOT + (COLUMNS - 1) * GAP
StyleTab.PreviewPosition = Vector2.new(SIDE + 32, HEAD_TOP + HEAD_SIZE.Y + 6)
StyleTab.PreviewSize = Vector2.new(StyleTab.PanelSize.X - (SIDE + 32) * 2, StyleTab.PanelSize.Y - StyleTab.PreviewPosition.Y - 52)
-- 빈칸에 검은 그림자로 보여 줄 일반 장비의 칸
local EMPTY_ICONS = { Hat = "Hat", Face = "Face", Neck = "Neck", Top = "Shirt", Arms = "Gloves", Bag = "Back", Bottom = "Pants", Legs = "Socks1", Shoes = "Shoes", Wings = "", Aura = "" }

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

-- 꾸미기 칸 하나의 모양. index: 몇 번째 칸인지. 돌려주는 함수에 세트의 Id("" 는 빈칸, "Hide" 는 일반 장비 감춤)를 주면 그 옷을 그림. isOff: 미리보기에서 끈 옷이라 흐리게
-- 꾸미기 탭과 미리보기 탭이 함께 사용
local RIGHT = StyleTab.PanelSize.X - SIDE - 32 -- 오른쪽 칸들이 시작되는 곳(왼쪽 여백을 뺀 거리)
local function addSlot(area: Frame, info: StyleCatalog.Slot, index: number): (TextButton, UIStroke, (id: string, isForced: boolean?, isOff: boolean?) -> ())
	local onRight = index > LEFT_COUNT
	local place = if onRight then index - LEFT_COUNT - 1 else index - 1
	local slot = addText("TextButton", UDim2.fromOffset(16 + place % COLUMNS * (SLOT + GAP) + (if onRight then RIGHT else 0), HEAD_TOP + place // COLUMNS * (SLOT + GAP)), UDim2.fromOffset(SLOT, SLOT), 12, "", area)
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
	-- 긴 바지에 가려진 다리 옷은 흐리게 하고 알려 줌 (입었는데 왜 안 보이는지)
	local covered = addText("TextLabel", UDim2.new(0, 2, 1, -18), UDim2.new(1, -4, 0, 15), 10, "바지에 가려짐", slot)
	covered.ZIndex = 3
	covered.BackgroundTransparency = 0.25
	covered.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
	covered.Visible = false
	addCorner(covered)
	local shown: string? = nil
	local function draw(id: string, isForced: boolean?, isOff: boolean?)
		local isWorn = id ~= "" and id ~= "Hide"
		local shadow = info.Id == "Wings" and not isWorn -- 빈 날개 칸은 날개 모델의 검은 그림자
		if shown ~= id or isForced then
			shown = id
			StylePreview.Set(picture, if isWorn then id elseif shadow then "W01" else nil, info.Id)
			if info.Id == "Aura" and not isWorn then
				AuraView.Draw(picture, "A01", true)
			end
			picture.ImageColor3 = if shadow then Color3.new(0, 0, 0) else Color3.new(1, 1, 1)
		end
		covered.Visible = isOff or (info.Id == "Legs" and isWorn and StyleCatalog.IsLegsCovered(player))
		covered.Text = if isOff then "꺼짐" else "바지에 가려짐"
		picture.ImageTransparency = if isOff then 0.75 elseif covered.Visible then 0.6 elseif shadow then 0.45 else 0
		local isHidden = id == "Hide" and #info.Replaces > 0
		icon.Visible = not isWorn and info.Id ~= "Aura" and not (info.Id == "Wings" and StylePreview.IsReady())
		icon.TextColor3 = if isHidden then Color3.new(1, 1, 1) else Color3.new(0, 0, 0) -- 검은색이면 그림자 모양
		icon.TextTransparency = if isHidden then 0.3 else 0.45
		ItemIcon.Set(icon, if isHidden then "" else EMPTY_ICONS[info.Id] or "", if isHidden then "🚫" else info.Icon) -- 빈칸은 일반 탭과 같은 검은 그림자
		slot.BackgroundColor3 = if isWorn and not isOff then WORN_COLOR else Inventory.EmptySlotColor
		slot.BackgroundTransparency = if isWorn then 0 else Inventory.EmptySlotTransparency
		border.Color = if isWorn then PINK else GRAY
		border.Thickness = if isWorn then 2.5 else 1
	end
	return slot, border, draw
end
-- 칸 아래의 설명
local function addHint(area: Frame, x: number, text: string)
	local hint = addText("TextLabel", UDim2.fromOffset(x, HEAD_TOP + 3 * (SLOT + GAP) + 4), UDim2.fromOffset(SIDE, 110), 12, text, area)
	hint.TextColor3 = Color3.fromRGB(165, 180, 200)
	hint.TextWrapped = true
	hint.TextYAlignment = Enum.TextYAlignment.Top
end

-- area: 칸을 놓을 곳
function StyleTab.Build(area: Frame)
	local refreshes: { () -> () } = {}
	local wasReady = StylePreview.IsReady()
	local places: { StyleCatalog.Slot } = {}
	for _, info in StyleCatalog.Slots do
		if info.Id ~= "Hair" then -- 헤어는 캐릭터의 위쪽에
			table.insert(places, info)
		end
	end
	for index, info in places do
		local slot, _, draw = addSlot(area, info, index)
		local function refresh()
			draw(player:GetAttribute("Style_" .. info.Id) or "")
		end
		local function openMenu()
			EquipMenu.OpenStyle(info.Id, slot)
		end
		slot.MouseButton2Click:Connect(openMenu)
		slot.Activated:Connect(function()
			if isTouch then
				openMenu() -- 터치에는 오른쪽 클릭이 없으므로 누르면 목록
				return
			end
			local id = player:GetAttribute("Style_" .. info.Id) or ""
			if #info.Replaces > 0 or (id ~= "" and id ~= "Hide") then
				PlayerAction:FireServer("WearStyle", info.Id, if id == "" then "Hide" else "")
			end -- 가방·다리·날개·오로라는 감출 일반 장비가 없음
		end)
		for _, name in if info.Id == "Legs" then { "Style_Legs", "Style_Bottom", "StyleOn", "StyleView", "Equip_OuterPants", "Equip_Pants" } else { "Style_" .. info.Id } do
			player:GetAttributeChangedSignal(name):Connect(refresh)
		end
		table.insert(refreshes, function()
			draw(player:GetAttribute("Style_" .. info.Id) or "", true)
		end)
		refresh()
	end

	-- 캐릭터의 위쪽: 머리, 눈, 입. 눈과 입, 무료 헤어는 꾸미기를 꺼도 그대로
	local HEADS = {
		{ Id = "PickHair", Name = "머리", Open = EquipMenu.OpenHair, Draw = function(picture: ViewportFrame)
			local id = if player:GetAttribute("StyleOn") then player:GetAttribute("Style_Hair") or "" else ""
			StylePreview.SetHead(picture, "Hair", nil, nil, StyleCatalog.GetHair(player, id))
		end },
		{ Id = "PickFace", Name = "눈", Open = EquipMenu.OpenFace, Draw = function(picture: ViewportFrame)
			StylePreview.SetHead(picture, "Eyes")
		end },
		{ Id = "PickMouth", Name = "입", Open = EquipMenu.OpenMouth, Draw = function(picture: ViewportFrame)
			StylePreview.SetHead(picture, "Mouth")
		end },
	}
	local headRefreshes: { () -> () } = {}
	for index, info in HEADS do
		local button = addText("TextButton", UDim2.new(0.5, (index - 2) * (HEAD_SIZE.X + HEAD_GAP) - HEAD_SIZE.X / 2, 0, HEAD_TOP), UDim2.fromOffset(HEAD_SIZE.X, HEAD_SIZE.Y), 12, "", area)
		button.Name = info.Id
		button.BackgroundTransparency = 0
		button.BackgroundColor3 = WORN_COLOR
		addCorner(button)
		local border = Instance.new("UIStroke")
		border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		border.Color = PINK
		border.Thickness = 2
		border.Parent = button
		local picture = Instance.new("ViewportFrame")
		picture.Position = UDim2.fromOffset(3, 14)
		picture.Size = UDim2.new(1, -6, 1, -17)
		picture.BackgroundTransparency = 1
		picture.Parent = button
		local title = addText("TextLabel", UDim2.fromOffset(0, 2), UDim2.new(1, 0, 0, 13), 11, info.Name, button)
		title.ZIndex = 2
		title.TextStrokeTransparency = 0.5
		local function open()
			info.Open(button)
		end
		button.Activated:Connect(open)
		button.MouseButton2Click:Connect(open)
		local function draw()
			info.Draw(picture)
		end
		table.insert(headRefreshes, draw)
		table.insert(refreshes, draw)
		draw()
	end
	for _, name in { "StyleFace", "StyleMouth", "StyleHair", "Style_Hair", "StyleOn" } do -- 머리 칸의 그림에도 눈과 입이 나옴
		player:GetAttributeChangedSignal(name):Connect(function()
			for _, refresh in headRefreshes do
				refresh()
			end
		end)
	end

	-- 칸 아래의 설명: 왼쪽은 꾸미기의 뜻, 오른쪽은 누르는 방법 (터치는 누르면 목록이 나오므로 없음)
	addHint(area, 16, "겉모습만 바뀌고\n방한과 방어력은\n일반 장비 그대로예요.")
	if not isTouch then
		addHint(area, 16 + RIGHT, "오른쪽 클릭:\n내 옷에서 고르기\n입은 칸 클릭: 벗기\n빈칸 클릭:\n일반 장비 감추기 🚫")
	end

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

	-- 남녀 선택: 얼굴과 체형, 기본 헤어가 바뀜. 꾸미기를 꺼도 그대로
	for index, info in { { "M", "👦 남" }, { "F", "👧 여" } } do
		local button = addText("TextButton", UDim2.new(0, 326 + (index - 1) * 78, 1, -44), UDim2.fromOffset(72, 34), 14, info[2], area)
		button.Name = "Gender" .. info[1]
		button.BackgroundTransparency = 0
		addCorner(button)
		local function refreshGender()
			button.BackgroundColor3 = if StyleCatalog.GetGender(player) == info[1] then ON_COLOR else BUTTON_COLOR
		end
		button.Activated:Connect(function()
			PlayerAction:FireServer("Gender", info[1])
		end)
		player:GetAttributeChangedSignal("Gender"):Connect(refreshGender)
		refreshGender()
	end
	player:GetAttributeChangedSignal("Gender"):Connect(function() -- 칸의 그림도 그 성별의 체형으로
		for _, refresh in refreshes do
			refresh()
		end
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

-- 미리보기 탭: 마켓에서 입어 보는 세트(속성 TryStyle)를 실제로 입은 꾸미기와 따로 보여 줌
--   칸을 누르면 그 옷만 끄고 켬(속성 TryStyleOff). 입어 보는 옷을 끄면 그 자리에 원래 입은 것이 보임. 내 화면에서만 바뀌고 실제로 입은 것은 그대로
--   입어 보는 옷은 분홍 테두리, 원래 입고 있어서 그대로 보이는 것(날개 등)은 회색 테두리
function StyleTab.BuildTry(area: Frame)
	local center = Instance.new("Frame") -- 입어 보는 옷이 있을 때만 보이는 것
	center.Size = UDim2.fromScale(1, 1)
	center.BackgroundTransparency = 1
	center.Parent = area
	local name = addText("TextLabel", UDim2.fromOffset(StyleTab.PreviewPosition.X, HEAD_TOP), UDim2.fromOffset(StyleTab.PreviewSize.X, 26), 18, "", center)
	name.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 18
	limit.Parent = name
	local text = addText("TextLabel", UDim2.fromOffset(StyleTab.PreviewPosition.X, HEAD_TOP + 26), UDim2.fromOffset(StyleTab.PreviewSize.X, 34), 12, "", center)
	text.TextColor3 = Color3.fromRGB(165, 180, 200)
	text.TextWrapped = true
	addHint(center, 16, "칸을 누르면 하나씩\n끄고 켤 수 있어요.\n분홍: 입어 보는 옷\n회색: 원래 입은 것")
	addHint(center, 16 + RIGHT, "받거나 사는 것은\n오른쪽 마켓에서\n할 수 있어요.")

	-- 헤어까지 12칸이라 양쪽에 6칸씩
	local draws: { (try: string, isForced: boolean) -> () } = {}
	for index, info in StyleCatalog.Slots do
		local slot, border, draw = addSlot(center, info, index)
		slot.Activated:Connect(function()
			local off = {}
			for _, other in StyleCatalog.Slots do -- 이 칸만 뒤집음
				if StyleCatalog.IsTryOff(player, other.Id) ~= (other.Id == info.Id) then
					table.insert(off, other.Id)
				end
			end
			player:SetAttribute("TryStyleOff", table.concat(off, ","))
		end)
		table.insert(draws, function(try, isForced)
			local isInSet = table.find(StyleCatalog.GetSetSlots(try), info.Id) ~= nil
			local isPiece = isInSet and StyleCatalog.Has(try, info.Id)
			local isOff = StyleCatalog.IsTryOff(player, info.Id)
			local worn = if player:GetAttribute("StyleOn") then player:GetAttribute("Style_" .. info.Id) or "" else ""
			local isWorn = worn ~= "" and worn ~= "Hide"
			if isPiece then
				draw(try, isForced, isOff)
			elseif isInSet then -- 세트에 없는 옷의 칸: 켜면 일반 장비까지 감추고(🚫), 끄면 원래 입은 것
				draw(if isOff then worn else "Hide", isForced)
			else
				draw(worn, isForced, isOff and isWorn)
			end
			if not isPiece or isOff then
				border.Color, border.Thickness = GRAY, 1
			end
			slot.Interactable = isPiece or isWorn or (isInSet and #info.Replaces > 0) -- 꺼도 달라질 것이 없는 빈칸은 누를 수 없음
		end)
	end

	local stopButton = addText("TextButton", UDim2.new(0.5, -90, 1, -44), UDim2.fromOffset(180, 34), 14, "그만 입어보기", center)
	stopButton.BackgroundTransparency = 0
	stopButton.BackgroundColor3 = BUTTON_COLOR
	addCorner(stopButton)
	stopButton.Activated:Connect(function()
		StylePreview.TryOn(nil)
	end)

	-- 미리보기 중 알림: 창 바로 아래 가운데
	local notice = addText("TextLabel", UDim2.new(0.5, 0, 1, 10), UDim2.fromOffset(300, 36), 16, "👀 미리보기 중 · 나에게만 보여요", center)
	notice.Name = "TryNotice"
	notice.AnchorPoint = Vector2.new(0.5, 0)
	notice.BackgroundTransparency = 0.1
	notice.BackgroundColor3 = WORN_COLOR
	addCorner(notice)
	local noticeBorder = Instance.new("UIStroke")
	noticeBorder.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	noticeBorder.Color = PINK
	noticeBorder.Thickness = 2
	noticeBorder.Parent = notice

	local empty = addText("TextLabel", UDim2.new(0, 40, 0, 0), UDim2.new(1, -80, 1, 0), 16, "아직 입어 보는 옷이 없어요.\n오른쪽 마켓에서 옷을 누르면 여기에 나와요.", area)
	empty.TextColor3 = Color3.fromRGB(165, 180, 200)
	empty.TextWrapped = true

	-- 보고 있을 때만 그림. 한꺼번에 여러 속성이 바뀌어도 한 번만
	local isWaiting = false
	local drawnFace = "" -- 성별과 얼굴이 바뀌었을 때만 같은 옷도 다시 그림
	local function refresh()
		if isWaiting then
			return
		end
		isWaiting = true
		task.defer(function()
			isWaiting = false
			local try = player:GetAttribute("TryStyle")
			local set = StyleCatalog.ById[try or ""]
			center.Visible = set ~= nil
			empty.Visible = set == nil
			if not area.Visible or not set then
				return
			end
			name.Text = set.Name
			text.Text = set.Text
			local face = StyleCatalog.GetGender(player) .. StyleCatalog.GetPickedFace(player).Id .. StyleCatalog.GetPickedMouth(player).Id .. tostring(StylePreview.IsReady())
			local isForced = face ~= drawnFace
			drawnFace = face
			for _, draw in draws do
				draw(try, isForced)
			end
		end)
	end
	area:GetPropertyChangedSignal("Visible"):Connect(refresh)
	for _, attribute in { "TryStyle", "TryStyleOff", "Gender", "StyleFace", "StyleMouth", "Style_Wings", "Style_Aura", "StyleOn" } do -- 날개와 오로라는 옷을 입어 보는 동안에도 입은 것이 보임
		player:GetAttributeChangedSignal(attribute):Connect(refresh)
	end
	refresh()
end

return StyleTab
