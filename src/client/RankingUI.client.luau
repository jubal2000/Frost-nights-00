-- StarterPlayer -> StarterPlayerScripts -> RankingUI (LocalScript)
-- 로컬 파일: src/client/RankingUI.client.luau
--
-- 게임 중에 보는 랭킹 창. 화면 오른쪽의 버튼이나 L 키로 열고 닫음 (보드의 내용은 RankBoard, 로비의 랭킹은 LobbyUI)
--   열 때와 열어 둔 동안 가끔 서버에 물어보고, 서버(RecordService)는 새로 읽을 때가 되었을 때만 저장소를 읽음

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ButtonLock = require(script.Parent:WaitForChild("ButtonLock"))
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리
local RankBoard = require(script.Parent:WaitForChild("RankBoard"))

local player = Players.LocalPlayer
local LobbyEvent = ReplicatedStorage:WaitForChild("LobbyEvent")

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local PANEL = Vector2.new(600, 460)
local ASK_SECONDS = 30 -- 열어 둔 동안 새 랭킹을 물어보는 간격 (초)

local gui = Instance.new("ScreenGui")
gui.Name = "RankingUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 8
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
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

-- 설정 버튼(SettingsUI) 바로 아래. 터치 기기는 설정 버튼 바로 위
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local openButton = addText("TextButton", UDim2.new(1, -16, 0.5, 66), UDim2.fromOffset(100, 26), 12, "🏆 랭킹 (L)", gui)
openButton.AnchorPoint = Vector2.new(1, 0)
if isTouch then
	openButton.AnchorPoint = Vector2.new(1, 1)
	openButton.Position = UDim2.new(1, -318, 1, MenuButtons.Top - 44)
	openButton.Size = UDim2.fromOffset(72, 28)
	openButton.Text = "🏆 랭킹"
end
openButton.BackgroundColor3 = BACKGROUND
openButton.BackgroundTransparency = 0.3
addCorner(openButton, 10)
ButtonLock.Add(openButton, "OpenRanking") -- 임무 중에는 누를 수 없음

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

addText("TextLabel", UDim2.fromOffset(18, 12), UDim2.new(1, -80, 0, 28), 20, "🏆 랭킹", panel).TextXAlignment = Enum.TextXAlignment.Left
local closeButton = addText("TextButton", UDim2.new(1, -46, 0, 8), UDim2.fromOffset(36, 36), 20, "X", panel)
local content = Instance.new("Frame")
content.Position = UDim2.fromOffset(16, 54)
content.Size = UDim2.new(1, -32, 1, -64)
content.BackgroundTransparency = 1
content.Parent = panel
local board = RankBoard.new(content)

LobbyEvent.OnClientEvent:Connect(function(kind, value)
	if kind == "Ranking" then
		board.SetRanking(value)
	end
end)

-- 다른 창과 함께 열리지 않게 속성 OpenWindow 로 맞춤
local opened = 0 -- 연 횟수. 닫았다가 다시 열면 앞의 반복이 끝나게 함
local function refresh()
	local window = player:GetAttribute("OpenWindow")
	openButton.Visible = window ~= "Inventory" and window ~= "Equipment" and window ~= "Style" and window ~= "MapEditor" -- 그 자리를 덮는 창이 열린 동안은 숨김
	local isOpen = window == "Ranking"
	if isOpen == panel.Visible then
		return
	end
	panel.Visible = isOpen
	opened += 1
	if isOpen then
		board.Refresh() -- 그사이에 바뀐 내 최고 기록
		local mine = opened
		task.spawn(function()
			while opened == mine do
				LobbyEvent:FireServer("Ranking")
				task.wait(ASK_SECONDS)
			end
		end)
	end
end
local function toggle()
	if panel.Visible then -- 닫는 것은 항상 됨
		player:SetAttribute("OpenWindow", "")
	elseif not ButtonLock.IsLocked("OpenRanking") then
		player:SetAttribute("OpenWindow", "Ranking")
	end
end
openButton.Activated:Connect(toggle)
closeButton.Activated:Connect(toggle)
UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and input.KeyCode == Enum.KeyCode.L then
		toggle()
	end
end)
player:GetAttributeChangedSignal("OpenWindow"):Connect(refresh)
refresh()
