-- StarterPlayer -> StarterPlayerScripts -> SurvivalHUD (LocalScript)
-- 로컬 파일: src/client/SurvivalHUD.client.luau
--
-- 생존 화면 표시 (표시만. 계산은 모두 서버)
--   위: 버틴 밤·낮밤 남은 시간·기온·날씨·바람을 한 줄로 (화살표는 지금 보는 방향 기준으로 바람이 불어 가는 쪽) / 왼쪽 아래: HP·체온·포만감·기력, 그 위에 디버프 아이콘(부상과 배고픔, 오른쪽 클릭하면 치료 아이템이나 음식 목록)
--   F 키: 가방의 음식 먹기 (버튼 없음). 오른쪽 아래의 버튼들은 SkillUI, EquipmentUI, InventoryUI 가 만듦
--   추울수록 화면 가장자리에 서리, 가운데 위에 알림

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local FoodEffects = require(ReplicatedStorage:WaitForChild("FoodEffects"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local CureMenu = require(script.Parent:WaitForChild("CureMenu"))
local MissionReveal = require(script.Parent:WaitForChild("MissionReveal")) -- 임무에서 아직 배우지 않은 것은 감춤

local BACKGROUND = Color3.fromRGB(18, 24, 34)

local gui = Instance.new("ScreenGui")
gui.Name = "SurvivalHUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function round(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function makeLabel(className: string, anchor: Vector2, position: UDim2, size: UDim2, textSize: number?, parent: Instance)
	local label = Instance.new(className)
	label.AnchorPoint = anchor
	label.Position = position
	label.Size = size
	label.BackgroundColor3 = BACKGROUND
	label.BackgroundTransparency = 0.3
	if textSize then -- 글자가 없는 Frame 은 건너뜀
		label.Font = Enum.Font.GothamBold
		label.TextSize = textSize
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Text = ""
	end
	label.Parent = parent
	round(label, 10)
	return label
end

local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local bottom = if isTouch then -190 else -16 -- 터치 기기는 이동 조이스틱을 피해 위로

local topLabel = makeLabel("TextLabel", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 8), UDim2.fromOffset(0, 40), 17, gui)
topLabel.AutomaticSize = Enum.AutomaticSize.X -- 글자 길이에 맞춰 바의 너비가 변함
local topPadding = Instance.new("UIPadding")
topPadding.PaddingLeft = UDim.new(0, 16)
topPadding.Parent = topLabel
topLabel.RichText = true -- 센 바람만 붉은 글자로
local windArrow = makeLabel("TextLabel", Vector2.new(0, 0.5), UDim2.new(1, 6, 0.5, 0), UDim2.fromOffset(26, 26), 22, topLabel) -- 글자 바로 오른쪽
windArrow.BackgroundTransparency = 1
windArrow.Text = "↑"
local statusLabel = makeLabel("TextLabel", Vector2.new(0, 1), UDim2.new(0, 16, 1, bottom - 148), UDim2.fromOffset(260, 28), 14, gui)
-- 디버프 아이콘: 상태 표시 위에 걸린 부상만 왼쪽부터 나란히. 아래 줄은 치료 도구 그림
local debuffRow = Instance.new("Frame")
debuffRow.AnchorPoint = Vector2.new(0, 1)
debuffRow.Position = UDim2.new(0, 16, 1, bottom - 182)
debuffRow.Size = UDim2.fromOffset(260, 80)
debuffRow.BackgroundTransparency = 1
debuffRow.Parent = gui
local debuffLayout = Instance.new("UIListLayout")
debuffLayout.FillDirection = Enum.FillDirection.Horizontal
debuffLayout.SortOrder = Enum.SortOrder.LayoutOrder
debuffLayout.Padding = UDim.new(0, 7)
debuffLayout.Parent = debuffRow

-- 요리의 효과: 디버프 아이콘 위에 종류마다 비율과 남은 시간
local buffLabel = makeLabel("TextLabel", Vector2.new(0, 1), UDim2.new(), UDim2.fromOffset(0, 28), 14, gui)
buffLabel.AutomaticSize = Enum.AutomaticSize.X
buffLabel.TextColor3 = Color3.fromRGB(134, 239, 172)
buffLabel.Visible = false
local buffPadding = Instance.new("UIPadding")
buffPadding.PaddingLeft, buffPadding.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
buffPadding.Parent = buffLabel

local EFFECT_WIDTH = 112 -- 효과 설명이 있는 아이콘이 더 넓어지는 너비
local debuffs = {}
for index, info in {
	{ Id = "SevereWound", Name = "심각한 상처", Icon = "☠️", Color = Color3.fromRGB(239, 68, 68), Cures = { "Disinfectant", "Moss", "Fishwort" } },
	{ Id = "Infection", Name = "상처 감염", Icon = "🦠", Color = Color3.fromRGB(163, 230, 53), Cures = { "Disinfectant", "Moss", "Fishwort" } },
	{ Id = "Bleeding", Name = "출혈", Icon = "🩸", Color = Color3.fromRGB(248, 113, 113), Cures = { "Cloth", "Bandage", "Mugwort" } },
	{ Id = "Fracture", Name = "골절", Icon = "🦴", Color = Color3.fromRGB(251, 191, 36), Cures = { "Splint", "Comfrey" } },
	{ Id = "Parasite", Name = "감염", Icon = "🐛", Color = Color3.fromRGB(216, 160, 255), Cures = { "Antibiotic", "Mushroom" } },
	{ Id = "FoodPoison", Name = "식중독", Icon = "🤢", Color = Color3.fromRGB(190, 220, 90), Cures = { "Antibiotic", "Mushroom" }, EffectWidth = 156, -- 숫자는 GameConfig.FoodPoison
		Effects = { "❤️ HP 10초당 -1", "⚡ 기력 5초당 -1" } },
	{ Id = "Scurvy", Name = "괴혈병", Icon = "🦷", Color = Color3.fromRGB(244, 63, 94), Cures = { "ScurvyGrass", "VitaminCapsule" }, EffectWidth = 156, -- 숫자는 GameConfig.Scurvy
		Effects = { "❤️ HP 10초당 -1", "⚡ 기력 10초당 -1", "🍊 비타민 50 이상: 치료" } },
	{ Id = "ScurvyRisk", Name = "괴혈병 위험", Icon = "🍋", Color = Color3.fromRGB(250, 204, 21), Cures = { "ScurvyGrass", "VitaminCapsule" }, EffectWidth = 176,
		Effects = { "🍖 고기만 먹으면 악화", "🐟 말린 생선·해초로 예방" } },
	{ Id = "Starving", Name = "배고픔", Icon = "🍗", Color = Color3.fromRGB(251, 146, 60), IsHunger = true, -- 치료 아이템 대신 가방의 음식 목록이 나옴
		Effects = { "⚡ 기력 소모 2배", "⚡ 기력 회복 절반" } }, -- 아이콘 오른쪽에 보이는 효과 설명. 배율은 GameConfig.Stamina 의 StarvingCost, StarvingRecover
} do
	local tile = makeLabel("Frame", Vector2.zero, UDim2.new(), UDim2.fromOffset(if info.Effects then 82 + (info.EffectWidth or EFFECT_WIDTH) else 82, 80), nil, debuffRow)
	tile.LayoutOrder = index
	tile.Visible = false
	local border = Instance.new("UIStroke")
	border.Thickness = 2
	border.Color = info.Color
	border.Parent = tile
	local function addText(y: number, height: number, textSize: number, text: string): TextLabel
		local label = makeLabel("TextLabel", Vector2.zero, UDim2.fromOffset(0, y), UDim2.fromOffset(82, height), textSize, tile)
		label.BackgroundTransparency = 1
		label.Text = text
		return label
	end
	addText(3, 34, 28, info.Icon)
	local nameText = addText(38, 18, 13, info.Name)
	nameText.TextColor3 = info.Color
	local cures = {}
	for _, id in info.Cures or {} do
		table.insert(cures, Inventory.Items[id].Icon)
	end
	addText(57, 18, if info.IsHunger or #cures > 2 then 11 else 13, if not info.IsHunger then "치료 " .. table.concat(cures, " ") elseif isTouch then "눌러서 먹기" else "오른클릭: 먹기")
	local lossText: TextLabel? = nil
	if info.Effects then
		-- 효과 설명: 보이는 줄만 위아래 가운데에 모임
		local effectList = Instance.new("Frame")
		effectList.Position = UDim2.fromOffset(82, 0)
		effectList.Size = UDim2.new(0, (info.EffectWidth or EFFECT_WIDTH) - 6, 1, 0)
		effectList.BackgroundTransparency = 1
		effectList.Parent = tile
		local effectLayout = Instance.new("UIListLayout")
		effectLayout.SortOrder = Enum.SortOrder.LayoutOrder
		effectLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		effectLayout.Padding = UDim.new(0, 3)
		effectLayout.Parent = effectList
		local function addEffect(order: number, text: string): TextLabel
			local label = addText(0, 20, 13, text)
			label.Size = UDim2.new(1, 0, 0, 20)
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.LayoutOrder = order
			label.Parent = effectList
			return label
		end
		for line, effect in info.Effects do
			addEffect(line, effect)
		end
		local label = addEffect(#info.Effects + 1, "") -- HP가 줄 때만 보임
		label.TextColor3 = Color3.fromRGB(248, 113, 113)
		label.Visible = false
		lossText = label
	end
	-- 오른쪽 클릭(터치 기기는 누르기): 쓸 수 있는 치료 아이템 목록
	local button = Instance.new("TextButton")
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundTransparency = 1
	button.Text = ""
	button.ZIndex = 5
	button.Parent = tile
	local function openMenu()
		CureMenu.Open(info, tile)
	end
	button.MouseButton2Click:Connect(openMenu)
	if isTouch then
		button.Activated:Connect(openMenu)
	end
	debuffs[info.Id] = { Tile = tile, Border = border, NameText = nameText, LossText = lossText }
end

-- isUrgent 이면 테두리가 깜박임
local function setDebuff(id: string, isActive: boolean, isUrgent: boolean)
	local debuff = debuffs[id]
	debuff.Tile.Visible = isActive
	if not isActive then
		CureMenu.CloseFor(id)
	end
	debuff.Border.Transparency = if isUrgent and os.clock() % 1 < 0.5 then 0.8 else 0
end

-- 막대 (HP·체온·포만감·기력). index 가 작을수록 위
local bars: { { Id: string, Back: Frame } } = {}
local function makeBar(index: number, id: string, icon: string, name: string, color: Color3)
	local back = Instance.new("Frame")
	back.AnchorPoint = Vector2.new(0, 1)
	back.Position = UDim2.new(0, 16, 1, bottom - (3 - index) * 36)
	back.Size = UDim2.fromOffset(260, 30)
	back.BackgroundColor3 = BACKGROUND
	back.BackgroundTransparency = 0.3
	back.Parent = gui
	round(back, 8)
	bars[index + 1] = { Id = id, Back = back }
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = color
	fill.BackgroundTransparency = 0.25
	fill.Parent = back
	round(fill, 8)
	-- 아이콘은 같은 너비의 자리 가운데에, 글자는 그 오른쪽에서 왼쪽 정렬. 막대끼리 세로로 줄이 맞음
	local function addText(x: number, width: UDim, align: Enum.TextXAlignment): TextLabel
		local label = Instance.new("TextLabel")
		label.Position = UDim2.fromOffset(x, 0)
		label.Size = UDim2.new(width, UDim.new(1, 0))
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 15
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0.6
		label.TextXAlignment = align
		label.Parent = back
		return label
	end
	addText(6, UDim.new(0, 26), Enum.TextXAlignment.Center).Text = icon
	local text = addText(38, UDim.new(1, -44), Enum.TextXAlignment.Left)
	return function(value: number, max: number, mark: string?)
		fill.Size = UDim2.fromScale(math.clamp(value / max, 0, 1), 1)
		text.Text = string.format("%s  %d%s", name, math.ceil(value), mark or "")
	end
end
local setHP = makeBar(0, "HP", "❤️", "HP", Color3.fromRGB(74, 222, 128))
local setWarmth = makeBar(1, "Warmth", "🌡️", "체온", Color3.fromRGB(248, 113, 113))
local setHunger = makeBar(2, "Hunger", "🍖", "포만감", Color3.fromRGB(251, 191, 36))
local setStamina = makeBar(3, "Stamina", "⚡", "기력", Color3.fromRGB(167, 139, 250))

-- 임무 중에는 배운 막대만 아래로 모아 보여 줌. 위험할 만큼 낮으면 아직 배우지 않았어도 보임
local DANGER = { Warmth = 40, Hunger = 20, Stamina = 20 }
local function layoutBars()
	local count = 0
	for index = #bars, 1, -1 do
		local bar = bars[index]
		local isShown = MissionReveal.IsShown(bar.Id) or (player:GetAttribute(bar.Id) or 100) <= (DANGER[bar.Id] or 0)
		bar.Back.Visible = isShown
		if isShown then
			bar.Back.Position = UDim2.new(0, 16, 1, bottom - count * 36)
			count += 1
		end
	end
	local gap = (#bars - count) * 36 -- 막대 위의 것들도 함께 내려옴
	statusLabel.Position = UDim2.new(0, 16, 1, bottom - 148 + gap)
	debuffRow.Position = UDim2.new(0, 16, 1, bottom - 182 + gap)
end

-- 서리: 네 가장자리에서 안쪽으로 옅어지는 푸른빛
local frostGui = Instance.new("ScreenGui")
frostGui.Name = "FrostOverlay"
frostGui.ResetOnSpawn = false
frostGui.IgnoreGuiInset = true
frostGui.DisplayOrder = -1
frostGui.Parent = player.PlayerGui
local frostEdges = {}
for _, edge in {
	{ UDim2.fromScale(1, 0.25), UDim2.fromScale(0, 0), Vector2.new(0, 0), 90 },
	{ UDim2.fromScale(1, 0.25), UDim2.fromScale(0, 1), Vector2.new(0, 1), 270 },
	{ UDim2.fromScale(0.2, 1), UDim2.fromScale(0, 0), Vector2.new(0, 0), 0 },
	{ UDim2.fromScale(0.2, 1), UDim2.fromScale(1, 0), Vector2.new(1, 0), 180 },
} do
	local frame = Instance.new("Frame")
	frame.Size, frame.Position, frame.AnchorPoint = edge[1], edge[2], edge[3]
	frame.BackgroundColor3 = Color3.fromRGB(190, 225, 255)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Parent = frostGui
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = edge[4]
	gradient.Transparency = NumberSequence.new(0, 1)
	gradient.Parent = frame
	table.insert(frostEdges, frame)
end

-- 알림: 위쪽 가운데에 하나씩
local notice = makeLabel("TextLabel", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 58), UDim2.fromOffset(560, 38), 17, gui)
notice.Visible = false
local noticeId = 0
local function showNotice(message: string, color: Color3, duration: number)
	noticeId += 1
	local id = noticeId
	notice.Text = message
	notice.TextColor3 = color
	notice.Visible = true
	task.delay(duration, function()
		if id == noticeId then
			notice.Visible = false
		end
	end)
end

-- 판이 끝났을 때 결과
local result = makeLabel("TextLabel", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.45), UDim2.fromOffset(460, 170), 26, gui)
result.Visible = false

GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if type(payload) ~= "table" then
		return
	end
	if eventType == "Notify" then
		showNotice(payload.Message, Color3.fromHex(payload.Color), 4)
	elseif eventType == "RunOver" then
		result.Text = string.format(
			"😵 모두 쓰러졌습니다\n\n버틴 밤: %d%s\n내 %d인 최고 기록: %d",
			payload.Nights,
			if payload.IsRecord then "  🏅 신기록!" else "",
			payload.Size,
			payload.Best
		)
	end
end)

local function eat()
	PlayerAction:FireServer("Eat") -- 요청만 보냄 (서버가 판단)
end
UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and input.KeyCode == Enum.KeyCode.F then
		eat()
	end
end)

-- 바람 화살표: 위 = 내가 보는 앞쪽으로 붊, 아래 = 나를 향해 불어옴
RunService.RenderStepped:Connect(function()
	local wind = workspace:GetAttribute("Wind")
	local camera = workspace.CurrentCamera
	if wind and camera then
		local offset = camera.CFrame:VectorToObjectSpace(wind)
		local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
		local forward = if look.Magnitude > 0.01 then wind:Dot(look.Unit) else -offset.Z
		windArrow.Rotation = math.deg(math.atan2(offset.X, forward))
	end
end)

-- 테스트용: Studio 에서만 위쪽 날씨 표시를 누르면 다음 날씨로 바뀜
if RunService:IsStudio() then
	local weatherButton = Instance.new("TextButton")
	weatherButton.Name = "NextWeather"
	weatherButton.BackgroundTransparency = 1
	weatherButton.Text = ""
	weatherButton.Size = UDim2.fromScale(1, 1)
	weatherButton.ZIndex = topLabel.ZIndex + 5
	weatherButton.Parent = topLabel
	weatherButton.Activated:Connect(function()
		PlayerAction:FireServer("NextWeather")
	end)
end

while true do
	local phase = workspace:GetAttribute("Phase")
	local remaining = math.max(0, math.ceil((workspace:GetAttribute("PhaseEndsAt") or 0) - workspace:GetServerTimeNow()))
	local isOver = phase == "Over"
	result.Visible = isOver
	layoutBars()
	topLabel.Visible = isOver or MissionReveal.IsShown("Weather")
	-- 불이 꺼질 만큼 센 바람은 붉게
	local windLevel = workspace:GetAttribute("WindLevel") or 1
	local windColor = if windLevel >= 3 then "#FCA5A5" else "#FFFFFF"
	windArrow.TextColor3 = Color3.fromHex(windColor)
	windArrow.Visible = not isOver
	topPadding.PaddingRight = UDim.new(0, if isOver then 16 else 40) -- 화살표 자리
	topLabel.Text = if isOver
		then string.format("새 판 시작까지 %d초", remaining)
		else string.format(
			"%s %d:%02d   버틴 밤 %d   🌡️ %d°C   %s %s   <font color=\"%s\">바람</font> %s",
			if phase == "Night" then "🌙 밤" else "☀️ 낮",
			remaining // 60,
			remaining % 60,
			workspace:GetAttribute("NightsSurvived") or 0,
			math.floor((workspace:GetAttribute("Temperature") or 0) + (player:GetAttribute("HouseWarmth") or 0)), -- 집 안이면 집 안 온도
			workspace:GetAttribute("WeatherIcon") or "",
			workspace:GetAttribute("WeatherName") or "",
			windColor,
			string.rep("💨", windLevel)
		)

	setHP(player:GetAttribute("HP") or 100, 100, if player:GetAttribute("HPDraining") then "  ▼" else "") -- ▼: 줄어드는 중
	local warmth = player:GetAttribute("Warmth") or 100
	-- ▲▼: 오르거나 줄어드는 중. 체감온도(방한과 방풍을 적용한 값)가 0도보다 낮으면 줄어듦
	local change = player:GetAttribute("WarmthChange") or 0
	setWarmth(warmth, 100, string.format("%s   체감 %d°C",
		if change < 0 and warmth > 0 then " ▼" elseif change > 0 and warmth < 100 then " ▲" else "",
		math.floor(player:GetAttribute("FeelsLike") or 0)))
	setHunger(player:GetAttribute("Hunger") or 100, 100)
	local resting = player:GetAttribute("Resting") or ""
	local stamina = player:GetAttribute("Stamina") or 100
	setStamina(stamina, 100, if resting ~= "" and stamina < 100 then "  ▲" else "") -- ▲: 쉬면서 차는 중

	local status = {}
	if player:GetAttribute("Downed") then
		local left = math.max(0, math.ceil((player:GetAttribute("DownUntil") or 0) - workspace:GetServerTimeNow()))
		table.insert(status, if left > 0
			then string.format("😵 기절 · 심폐소생술 기다리는 중 %d:%02d", left // 60, left % 60)
			elseif workspace:GetAttribute("WakeAtBed") then "🛏️ 마지막으로 잔 곳에서 깨어나는 중"
			else "🕯️ 이번 판이 끝날 때까지 깨어날 수 없음")
	else
		if resting ~= "" then
			table.insert(status, if resting == "Bed" then string.format("🛏️ 쉬는 중 +%d°C", player:GetAttribute("BedWarmth") or 0) else "😌 앉아서 쉬는 중")
		end
		if (player:GetAttribute("StaminaSlow") or 0) > 0 and resting == "" then
			table.insert(status, string.format("🥱 지침 · 속도 -%d%%", player:GetAttribute("StaminaSlow")))
		end
		if player:GetAttribute("SpringDizzy") then
			table.insert(status, "😵‍💫 어지러움 · 포만감이 빨리 줄어듦")
		end
		if (player:GetAttribute("Damp") or 0) >= 5 then
			table.insert(status, string.format("💧 옷이 젖음 %d%%", player:GetAttribute("Damp")))
		end
		if player:GetAttribute("Heated") then
			table.insert(status, "🔥 따뜻함")
		elseif (player:GetAttribute("HouseWarmth") or 0) > 0 then
			table.insert(status, string.format("🏠 집 안 +%d°C", player:GetAttribute("HouseWarmth")))
		elseif player:GetAttribute("Sheltered") then
			table.insert(status, "🛡️ 바람 막음")
		end
		if (player:GetAttribute("BodyHeat") or 0) > 0 then
			table.insert(status, string.format("🤝 동료 %d명", player:GetAttribute("BodyHeat")))
		end
	end
	statusLabel.Text = table.concat(status, "   ")
	statusLabel.Visible = #status > 0 and (player:GetAttribute("Downed") == true or MissionReveal.IsShown("Weather"))

	-- 디버프 아이콘. 기절한 동안에는 효과가 없으므로 숨김
	local isAwake = not player:GetAttribute("Downed")
	ProximityPromptService.Enabled = isAwake and not player:GetAttribute("ModalOpen") -- 기절했거나 화면을 가리는 패널이 떠 있으면 안내를 쓸 수 없음 (내 몸의 심폐소생술 안내도 숨김)
	local infectedUntil = player:GetAttribute("InfectedUntil") or 0
	local infectionLeft = math.max(0, math.ceil(infectedUntil - workspace:GetServerTimeNow()))
	debuffs.Infection.NameText.TextSize = 11 -- 남은 시간까지 한 줄에 들어가게
	debuffs.Infection.NameText.Text = string.format("상처 감염 %d:%02d", infectionLeft // 60, infectionLeft % 60) -- 심각한 상처가 되기까지
	setDebuff("Infection", isAwake and infectedUntil > 0, infectionLeft <= 20)
	setDebuff("SevereWound", isAwake and player:GetAttribute("SevereWound") == true, true)
	setDebuff("Bleeding", isAwake and player:GetAttribute("Bleeding") == true, false)
	setDebuff("Fracture", isAwake and player:GetAttribute("Fracture") == true, false)
	setDebuff("Parasite", isAwake and player:GetAttribute("Parasite") == true, false)
	local poisonUntil = player:GetAttribute("FoodPoisonUntil") or 0
	local poisonLeft = math.max(0, math.ceil(poisonUntil - workspace:GetServerTimeNow()))
	debuffs.FoodPoison.NameText.Text = string.format("식중독 %d:%02d", poisonLeft // 60, poisonLeft % 60) -- 저절로 나을 때까지
	setDebuff("FoodPoison", isAwake and poisonUntil > 0, false)
	setDebuff("Scurvy", isAwake and player:GetAttribute("Scurvy") == true, true)
	setDebuff("ScurvyRisk", isAwake and player:GetAttribute("ScurvyRisk") == true, false)
	local hungerLoss = player:GetAttribute("HungerLoss") or 0
	debuffs.Starving.LossText.Visible = hungerLoss > 0
	debuffs.Starving.LossText.Text = string.format("❤️ HP %g초당 -1", 1 / hungerLoss)
	setDebuff("Starving", isAwake and player:GetAttribute("Starving") == true, hungerLoss > 0) -- HP가 줄 만큼 굶으면 깜박임

	-- 요리의 효과. 디버프 아이콘이 없으면 그 자리로 내려옴
	local buffs = {}
	for _, kind in FoodEffects.List do
		local value = FoodEffects.Get(player, kind.Id)
		if value > 0 then
			local left = math.max(0, math.ceil((player:GetAttribute("BuffUntil_" .. kind.Id) or 0) - workspace:GetServerTimeNow()))
			table.insert(buffs, string.format("%s %s%d%% %d:%02d", kind.Icon, if kind.IsLoss then "-" else "+", math.round(value * 100), left // 60, left % 60))
		end
	end
	local hasDebuff = false
	for _, debuff in debuffs do
		hasDebuff = hasDebuff or debuff.Tile.Visible
	end
	buffLabel.Visible = isAwake and #buffs > 0
	buffLabel.Text = "🍲 " .. table.concat(buffs, "   ")
	buffLabel.Position = debuffRow.Position - UDim2.fromOffset(0, if hasDebuff then 86 else 0)

	-- 체온 50부터 서리가 끼기 시작해 0에서 가장 진함
	local frost = math.clamp(1 - warmth / 50, 0, 1) * 0.8
	for _, frame in frostEdges do
		TweenService:Create(frame, TweenInfo.new(0.25), { BackgroundTransparency = 1 - frost }):Play()
	end
	task.wait(0.25)
end
