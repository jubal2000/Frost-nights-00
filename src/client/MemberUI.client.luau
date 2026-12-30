-- StarterPlayer -> StarterPlayerScripts -> MemberUI (LocalScript)
-- 로컬 파일: src/client/MemberUI.client.luau
--
-- 섬에서 방장에게만 나오는 멤버 관리 창 (표시와 요청만. 방장인지와 내보내기·밴은 서버의 GameRoom)
--   화면 오른쪽의 버튼이나 P 키로 열고, 버튼을 두 번 눌러야 내보내거나 밴함

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local LobbyEvent = ReplicatedStorage:WaitForChild("LobbyEvent")

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local ROW_COLOR = Color3.fromRGB(38, 48, 64)
local GRAY = Color3.fromRGB(165, 180, 200)
local WHITE = Color3.new(1, 1, 1)
local RED = Color3.fromRGB(140, 58, 58)
local DISABLED = Color3.fromRGB(54, 62, 76)
local PANEL = Vector2.new(460, 270)
local CONFIRM_SECONDS = 3 -- 두 번째로 누르기를 기다리는 시간 (초)

local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리
local MissionReveal = require(script.Parent:WaitForChild("MissionReveal")) -- 임무에서 아직 배우지 않은 것은 감춤

local gui = Instance.new("ScreenGui")
gui.Name = "MemberUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 8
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

-- 화려한 미끼 버튼(BaitShop) 바로 위
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local openButton = addText("TextButton", UDim2.new(1, -16, 0.5, -34), UDim2.fromOffset(116, 26), 12, "👥 멤버 관리 (P)", gui)
openButton.AnchorPoint = Vector2.new(1, 1)
if isTouch then
	openButton.Position = UDim2.new(1, -160, 1, MenuButtons.Top - 44)
	openButton.Size = UDim2.fromOffset(150, 28)
	openButton.Text = "👥 멤버 관리"
end
openButton.BackgroundColor3 = BACKGROUND
openButton.BackgroundTransparency = 0.3
addCorner(openButton, 10)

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

addText("TextLabel", UDim2.fromOffset(18, 12), UDim2.new(1, -80, 0, 28), 20, "👥 멤버 관리", panel).TextXAlignment = Enum.TextXAlignment.Left
local closeButton = addText("TextButton", UDim2.new(1, -46, 0, 8), UDim2.fromOffset(36, 36), 20, "X", panel)
local emptyText = addText("TextLabel", UDim2.fromOffset(0, 54), UDim2.new(1, 0, 1, -70), 16, "함께 있는 멤버가 없어요", panel)
emptyText.TextColor3 = GRAY
local list = Instance.new("ScrollingFrame")
list.Position = UDim2.fromOffset(16, 54)
list.Size = UDim2.new(1, -32, 1, -70)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 4
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.CanvasSize = UDim2.new()
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.Parent = panel
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 8)
layout.Parent = list

local function isHost(): boolean
	return workspace:GetAttribute("HostId") == player.UserId
end

-- 한 번 누르면 "정말요?" 로 바뀌고, 그동안 다시 누르면 서버에 요청함
local function addRemoveButton(row: Frame, x: number, kind: string, text: string, userId: number)
	local button = addText("TextButton", UDim2.new(1, x, 0.5, -18), UDim2.fromOffset(84, 36), 14, text, row)
	button.BackgroundTransparency = 0
	button.BackgroundColor3 = DISABLED
	addCorner(button, 8)
	local isAsked = false
	button.Activated:Connect(function()
		if isAsked then
			LobbyEvent:FireServer(kind, userId)
			return
		end
		isAsked, button.Text, button.BackgroundColor3 = true, "정말요?", RED
		task.wait(CONFIRM_SECONDS)
		isAsked, button.Text, button.BackgroundColor3 = false, text, DISABLED
	end)
end

local function refresh()
	local window = player:GetAttribute("OpenWindow")
	openButton.Visible = isHost() and MissionReveal.IsShown("Members") and window ~= "Inventory" and window ~= "Equipment" and window ~= "Style" -- 가방 창이 그 자리를 덮는 동안은 숨김
	panel.Visible = isHost() and window == "Members"
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	if not panel.Visible then
		return
	end
	emptyText.Visible = true
	for _, other in Players:GetPlayers() do
		if other ~= player then
			emptyText.Visible = false
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 52)
			row.BackgroundColor3 = ROW_COLOR
			row.BorderSizePixel = 0
			row.Parent = list
			addCorner(row, 10)
			local name = addText("TextLabel", UDim2.fromOffset(14, 0), UDim2.new(1, -212, 1, 0), 16, other.DisplayName, row)
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.TextTruncate = Enum.TextTruncate.AtEnd
			name.AutoLocalize = false -- 플레이어의 이름은 번역하지 않음
			addRemoveButton(row, -184, "Kick", "내보내기", other.UserId)
			addRemoveButton(row, -94, "Ban", "밴", other.UserId)
		end
	end
end

local function toggle()
	player:SetAttribute("OpenWindow", if panel.Visible then "" elseif isHost() then "Members" else player:GetAttribute("OpenWindow"))
end
openButton.Activated:Connect(toggle)
closeButton.Activated:Connect(toggle)
UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and input.KeyCode == Enum.KeyCode.P then
		toggle()
	end
end)
player:GetAttributeChangedSignal("OpenWindow"):Connect(refresh)
workspace:GetAttributeChangedSignal("HostId"):Connect(refresh)
player:GetAttributeChangedSignal("TutorialMission"):Connect(refresh)
Players.PlayerAdded:Connect(refresh)
Players.PlayerRemoving:Connect(function()
	task.defer(refresh) -- 나간 사람이 목록에서 빠진 뒤
end)
refresh()
