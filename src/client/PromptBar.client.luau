-- StarterPlayer -> StarterPlayerScripts -> PromptBar (LocalScript)
-- 로컬 파일: src/client/PromptBar.client.luau
--
-- 가까운 사물의 상호작용 안내(ProximityPrompt)를 사물 위 대신 화면 중앙 아래, 장비 칸 위에 가로로 늘어놓음
--   키(E, V, G, Q)를 누르는 것은 Roblox 가 처리하고, 여기서는 표시와 마우스·터치로 누르기만 맡음
--   꾹 눌러야 하는 것은 누르는 동안 아래 막대가 참
--   서버에서 Style 을 Custom 으로 만든 안내만 사물 위에 나오지 않음

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local FireTarget = require(script.Parent:WaitForChild("FireTarget"))
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget")) -- 임무의 버튼 안내가 가리킬 이름표

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local HEIGHT, GAP = 46, 8
local LIFT = 60 -- 장비 칸에서 위로 띄우는 거리 (픽셀)
local BACK_TRANSPARENCY = 0.5 -- 배경의 투명도 (0 = 불투명, 1 = 안 보임)
local KEY_ORDER = { E = 1, V = 2, G = 3, Q = 4 } -- 왼쪽부터 놓는 순서
local WHITE = Color3.new(1, 1, 1)
local YELLOW = Color3.fromRGB(253, 224, 71)

local gui = Instance.new("ScreenGui")
gui.Name = "PromptBar"
gui.ResetOnSpawn = false
gui.DisplayOrder = 1 -- 가방 같은 창보다 아래
gui.Parent = playerGui

local row = Instance.new("Frame")
row.AnchorPoint = Vector2.new(0.5, 1)
row.Size = UDim2.new(1, 0, 0, HEIGHT)
row.BackgroundTransparency = 1
row.Parent = gui
local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, GAP)
layout.Parent = row

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

-- 글자 길이에 맞춰 넓어지는 한 줄
local function addLine(y: number, textSize: number, color: Color3, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromOffset(44, y)
	label.Size = UDim2.fromOffset(0, 18)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = color
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextStrokeTransparency = 0.6 -- 배경이 비쳐도 눈 위에서 읽히게
	label.Parent = parent
	return label
end

type Card = { Button: TextButton, Fill: Frame, HeldAt: number?, Connections: { RBXScriptConnection } }
local cards: { [ProximityPrompt]: Card } = {}

local function removeCard(prompt: ProximityPrompt)
	local card = cards[prompt]
	if not card then
		return
	end
	cards[prompt] = nil
	for _, connection in card.Connections do
		connection:Disconnect()
	end
	card.Button:Destroy()
end

local function addCard(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	removeCard(prompt)
	local button = Instance.new("TextButton")
	button.Text = ""
	button.Size = UDim2.fromOffset(0, HEIGHT)
	button.AutomaticSize = Enum.AutomaticSize.X
	button.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
	button.BackgroundTransparency = BACK_TRANSPARENCY
	button.LayoutOrder = KEY_ORDER[prompt.KeyboardKeyCode.Name] or 9
	addCorner(button, 10)
	local padding = Instance.new("UIPadding")
	padding.PaddingRight = UDim.new(0, 14)
	padding.Parent = button

	local key = Instance.new("TextLabel")
	key.Position = UDim2.fromOffset(8, 9)
	key.Size = UDim2.fromOffset(28, 28)
	key.BackgroundColor3 = Color3.fromRGB(232, 238, 246)
	key.Font = Enum.Font.GothamBold
	key.TextSize = 16
	key.TextColor3 = Color3.fromRGB(18, 24, 34)
	key.Text = if inputType == Enum.ProximityPromptInputType.Touch then "👆"
		elseif inputType == Enum.ProximityPromptInputType.Gamepad then string.gsub(prompt.GamepadKeyCode.Name, "Button", "")
		else prompt.KeyboardKeyCode.Name
	key.Parent = button
	addCorner(key, 6)

	local action = addLine(5, 15, WHITE, button)
	local object = addLine(23, 12, Color3.fromRGB(214, 224, 236), button)
	local fill = Instance.new("Frame")
	fill.Position = UDim2.new(0, 44, 1, -5)
	fill.Size = UDim2.fromOffset(0, 3)
	fill.BackgroundColor3 = YELLOW
	fill.BorderSizePixel = 0
	fill.Parent = button

	local function refresh()
		action.Text = prompt.ActionText .. (if prompt.HoldDuration > 0 then " (꾹)" else "")
		object.Text = prompt.ObjectText
	end
	refresh()
	button.Parent = row
	-- 안내가 떠 있는 동안 불이 꺼지거나 켜질 수 있음
	local fire = FireTarget.FindSource(prompt.Parent)
	local function tagFire()
		GuideTarget.Set(button, if (fire :: Instance):GetAttribute("Lit") == true then "Prompt:Fire" elseif (fire :: Instance):GetAttribute("IgniteWood") then "Prompt:BurntFire" else nil)
	end

	cards[prompt] = {
		Button = button,
		Fill = fill,
		HeldAt = nil,
		Connections = {
			prompt:GetPropertyChangedSignal("ActionText"):Connect(refresh),
			prompt:GetPropertyChangedSignal("ObjectText"):Connect(refresh), -- 난로의 남은 시간처럼 바뀌는 글자
			prompt:GetPropertyChangedSignal("HoldDuration"):Connect(refresh),
			-- 안내를 마우스나 손가락으로 눌러도 됨
			button.InputBegan:Connect(function(input)
				if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
					return
				end
				player:SetAttribute("PromptPressed", true) -- 손을 뗄 때까지 (PromptFacing 의 이어서 줍기가 봄)
				prompt:InputHoldBegin()
				local ended: RBXScriptConnection
				ended = UserInputService.InputEnded:Connect(function(other)
					if other == input or (other.UserInputType == input.UserInputType and input.UserInputType == Enum.UserInputType.MouseButton1) then
						ended:Disconnect()
						player:SetAttribute("PromptPressed", nil)
						prompt:InputHoldEnd()
					end
				end)
			end),
		},
	}
	local kind = prompt.Parent and prompt.Parent:GetAttribute("Pickup")
	if kind then
		GuideTarget.Set(button, "Prompt:" .. kind) -- 바닥의 아이템
	end
	if fire then
		tagFire()
		table.insert(cards[prompt].Connections, fire:GetAttributeChangedSignal("Lit"):Connect(tagFire))
	end
end

ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
	if prompt.Style == Enum.ProximityPromptStyle.Custom then
		addCard(prompt, inputType)
	end
end)
ProximityPromptService.PromptHidden:Connect(removeCard)
ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt)
	if cards[prompt] then
		cards[prompt].HeldAt = os.clock()
	end
end)
ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt)
	if cards[prompt] then
		cards[prompt].HeldAt = nil
	end
end)

-- 놓을 높이: 건축 모드면 건축 창 위, 아니면 장비 칸에서 LIFT 만큼 위
local function getBottom(): number
	local buildUI = playerGui:FindFirstChild("BuildUI")
	local panel = buildUI and buildUI.Enabled and buildUI:FindFirstChild("Panel")
	if panel then
		return panel.AbsolutePosition.Y - 28 -- 짓는 진행 막대 자리만큼 띄움
	end
	local gearBar = playerGui:FindFirstChild("GearBar")
	local bar = gearBar and gearBar:FindFirstChild("Bar")
	if not bar then
		return gui.AbsolutePosition.Y + gui.AbsoluteSize.Y - 100 - LIFT
	end
	return bar.AbsolutePosition.Y - LIFT -- 창문·가구를 들 때의 안내(칸 위 38픽셀)보다도 위
end

RunService.RenderStepped:Connect(function()
	gui.Enabled = ProximityPromptService.Enabled -- 기절하면 숨김 (SurvivalHUD 가 끔)
	if next(cards) == nil then
		return
	end
	row.Position = UDim2.new(0.5, 0, 0, getBottom() - gui.AbsolutePosition.Y)
	for prompt, card in cards do
		if not prompt:IsDescendantOf(workspace) then -- 주워서 사라진 것
			removeCard(prompt)
			continue
		end
		local ratio = if card.HeldAt then math.clamp((os.clock() - card.HeldAt) / math.max(0.01, prompt.HoldDuration), 0, 1) else 0
		card.Fill.Size = UDim2.new(ratio, -44 * ratio, 0, 3)
	end
end)
